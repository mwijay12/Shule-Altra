'use client';

/**
 * @fileOverview Audio metering and dictation for the voice bar.
 *
 * Two zero-render readers (`getLevel`, `getSpectrum`) so the dither loop can
 * read the microphone every frame without touching React state, and a small
 * dictation controller that wraps the browser's speech recognition when it
 * exists. When it does not, the bar still opens, still waves and still says so
 * plainly rather than pretending to listen.
 */

import * as React from 'react';

export type VoiceAudio = {
  getLevel: () => number;
  getSpectrum: () => ArrayLike<number> | null;
};

const BANDS = 8;

/** Meters a microphone stream or a media element into 0..1 bands. */
export function useVoiceAudio(
  source: MediaStream | HTMLMediaElement | null,
): VoiceAudio {
  const analyserRef = React.useRef<AnalyserNode | null>(null);
  const contextRef = React.useRef<AudioContext | null>(null);
  const binsRef = React.useRef<Uint8Array | null>(null);
  const bandsRef = React.useRef<Float32Array>(new Float32Array(BANDS));

  React.useEffect(() => {
    if (!source || typeof window === 'undefined') return;
    const AudioContextCtor =
      window.AudioContext ??
      (window as unknown as { webkitAudioContext?: typeof AudioContext }).webkitAudioContext;
    if (!AudioContextCtor) return;

    let context: AudioContext | null = null;
    try {
      context = new AudioContextCtor();
      const analyser = context.createAnalyser();
      analyser.fftSize = 128;
      analyser.smoothingTimeConstant = 0.72;
      const input =
        source instanceof MediaStream
          ? context.createMediaStreamSource(source)
          : context.createMediaElementSource(source);
      input.connect(analyser);
      // A media element still has to be audible; a microphone must not be.
      if (!(source instanceof MediaStream)) analyser.connect(context.destination);
      analyserRef.current = analyser;
      contextRef.current = context;
      binsRef.current = new Uint8Array(analyser.frequencyBinCount);
      bandsRef.current = new Float32Array(BANDS);
    } catch {
      contextRef.current = null;
      analyserRef.current = null;
    }

    return () => {
      analyserRef.current = null;
      contextRef.current = null;
      binsRef.current = null;
      context?.close().catch(() => undefined);
    };
  }, [source]);

  const getSpectrum = React.useCallback((): ArrayLike<number> | null => {
    const analyser = analyserRef.current;
    const bins = binsRef.current;
    if (!analyser || !bins) return null;
    analyser.getByteFrequencyData(bins);
    const bands = bandsRef.current;
    const per = Math.max(1, Math.floor(bins.length / BANDS));
    for (let band = 0; band < BANDS; band += 1) {
      let total = 0;
      for (let index = 0; index < per; index += 1) {
        total += bins[band * per + index] ?? 0;
      }
      bands[band] = total / per / 255;
    }
    return bands;
  }, []);

  const getLevel = React.useCallback(() => {
    const analyser = analyserRef.current;
    const bins = binsRef.current;
    if (!analyser || !bins) return 0;
    analyser.getByteTimeDomainData(bins);
    let peak = 0;
    for (let index = 0; index < bins.length; index += 1) {
      peak = Math.max(peak, Math.abs((bins[index] - 128) / 128));
    }
    return Math.min(1, peak * 1.6);
  }, []);

  return React.useMemo(() => ({ getLevel, getSpectrum }), [getLevel, getSpectrum]);
}

/* --------------------------------------------------------------------------
   Microphone
   -------------------------------------------------------------------------- */

export type MicrophoneStatus = 'idle' | 'starting' | 'live';

export type Microphone = {
  status: MicrophoneStatus;
  stream: MediaStream | null;
  muted: boolean;
  error?: string;
  start: () => Promise<MediaStream | null>;
  stop: () => void;
  setMuted: (next: boolean) => void;
};

export function useMicrophone(): Microphone {
  const [status, setStatus] = React.useState<MicrophoneStatus>('idle');
  const [stream, setStream] = React.useState<MediaStream | null>(null);
  const [muted, setMutedState] = React.useState(false);
  const [error, setError] = React.useState<string>();
  const liveRef = React.useRef<MediaStream | null>(null);

  const stop = React.useCallback(() => {
    liveRef.current?.getTracks().forEach((track) => track.stop());
    liveRef.current = null;
    setStream(null);
    setMutedState(false);
    setStatus('idle');
  }, []);

  const start = React.useCallback(async () => {
    if (typeof navigator === 'undefined' || !navigator.mediaDevices?.getUserMedia) {
      setError(
        'This browser cannot open the microphone. Type your question instead.',
      );
      return null;
    }
    setError(undefined);
    setStatus('starting');
    try {
      const mic = await navigator.mediaDevices.getUserMedia({
        audio: { noiseSuppression: true, echoCancellation: true },
      });
      liveRef.current = mic;
      setStream(mic);
      setStatus('live');
      return mic;
    } catch {
      setError(
        'Microphone blocked. Allow access in your browser, or type the question.',
      );
      setStatus('idle');
      return null;
    }
  }, []);

  const setMuted = React.useCallback((next: boolean) => {
    liveRef.current?.getAudioTracks().forEach((track) => {
      track.enabled = !next;
    });
    setMutedState(next);
  }, []);

  React.useEffect(() => () => {
    liveRef.current?.getTracks().forEach((track) => track.stop());
  }, []);

  return { status, stream, muted, error, start, stop, setMuted };
}

/* --------------------------------------------------------------------------
   Speech recognition (progressive: only where the browser ships it)
   -------------------------------------------------------------------------- */

type RecognitionAlternative = { transcript: string };
type RecognitionResult = {
  isFinal: boolean;
  length: number;
  0: RecognitionAlternative;
};
type RecognitionEvent = {
  resultIndex: number;
  results: { length: number; [index: number]: RecognitionResult };
};
type Recognition = {
  lang: string;
  continuous: boolean;
  interimResults: boolean;
  maxAlternatives: number;
  start: () => void;
  stop: () => void;
  abort: () => void;
  onresult: ((event: RecognitionEvent) => void) | null;
  onerror: ((event: { error?: string }) => void) | null;
  onend: (() => void) | null;
  onstart: (() => void) | null;
};
type RecognitionCtor = new () => Recognition;

function recognitionCtor(): RecognitionCtor | null {
  if (typeof window === 'undefined') return null;
  const scope = window as unknown as {
    SpeechRecognition?: RecognitionCtor;
    webkitSpeechRecognition?: RecognitionCtor;
  };
  return scope.SpeechRecognition ?? scope.webkitSpeechRecognition ?? null;
}

export type Dictation = {
  supported: boolean;
  listening: boolean;
  finalText: string;
  interimText: string;
  error?: string;
  start: (language?: string) => boolean;
  stop: () => void;
};

/**
 * Dictates into `finalText` / `interimText` where the browser supports it.
 * Final words stay put; only the interim tail is revised in place.
 */
export function useDictation(): Dictation {
  const [supported, setSupported] = React.useState(false);
  const [listening, setListening] = React.useState(false);
  const [finalText, setFinalText] = React.useState('');
  const [interimText, setInterimText] = React.useState('');
  const [error, setError] = React.useState<string>();
  const recognitionRef = React.useRef<Recognition | null>(null);
  const finalRef = React.useRef('');

  React.useEffect(() => {
    setSupported(Boolean(recognitionCtor()));
  }, []);

  const stop = React.useCallback(() => {
    try {
      recognitionRef.current?.stop();
    } catch {
      /* already stopped */
    }
    recognitionRef.current = null;
    setListening(false);
    setInterimText('');
  }, []);

  const start = React.useCallback((language = 'en-TZ') => {
    const Ctor = recognitionCtor();
    if (!Ctor) {
      setError('Live transcription is not available in this browser.');
      return false;
    }
    setError(undefined);
    setFinalText('');
    setInterimText('');
    finalRef.current = '';

    const recognition = new Ctor();
    recognition.lang = language;
    recognition.continuous = true;
    recognition.interimResults = true;
    recognition.maxAlternatives = 1;

    recognition.onstart = () => setListening(true);
    recognition.onresult = (event) => {
      let settled = finalRef.current;
      let interim = '';
      for (let index = event.resultIndex; index < event.results.length; index += 1) {
        const result = event.results[index];
        const heard = result?.[0]?.transcript?.trim() ?? '';
        if (!heard) continue;
        if (result.isFinal) {
          settled = `${settled} ${heard}`.trim();
        } else {
          interim = `${interim} ${heard}`.trim();
        }
      }
      finalRef.current = settled;
      setFinalText(settled);
      setInterimText(interim);
    };
    recognition.onerror = (event) => {
      if (event.error === 'no-speech' || event.error === 'aborted') return;
      setError(
        event.error === 'not-allowed'
          ? 'Microphone blocked. Type the question instead.'
          : 'Live transcription stopped. Your words so far are kept.',
      );
    };
    recognition.onend = () => setListening(false);

    try {
      recognition.start();
      recognitionRef.current = recognition;
      return true;
    } catch {
      setError('Live transcription could not start. Type the question instead.');
      return false;
    }
  }, []);

  React.useEffect(() => () => {
    try {
      recognitionRef.current?.abort();
    } catch {
      /* noop */
    }
  }, []);

  return {
    supported,
    listening,
    finalText,
    interimText,
    error,
    start,
    stop,
  };
}
