'use client';

import * as React from 'react';
import Link from 'next/link';
import { ArrowRight, Bot, Sparkles, Zap } from 'lucide-react';
import { Button } from '@/components/ui/button';
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from '@/components/ui/card';
import { VoiceBar, type VoiceBarState } from '@/components/ai/voice-bar/voice-bar';
import { useAuth } from '@/hooks/use-auth';
import { useDictation, useMicrophone, useVoiceAudio } from '@/hooks/use-voice-audio';
import { answerGuide, GUIDE_PROMPTS, type GuideAnswer } from '@/lib/assistant/guide';

const MAX_QUESTION = 500;

export default function AiToolsPage() {
  const { canAccess } = useAuth();
  const [question, setQuestion] = React.useState('');
  const [answer, setAnswer] = React.useState<GuideAnswer | null>(null);
  const [aiAnswer, setAiAnswer] = React.useState<string | null>(null);
  const [asked, setAsked] = React.useState('');
  const [isLoadingAi, setIsLoadingAi] = React.useState(false);
  const [useOnlineAi, setUseOnlineAi] = React.useState(false);
  const [aiMeta, setAiMeta] = React.useState<{ model?: string; key?: string } | null>(null);

  const [voiceState, setVoiceState] = React.useState<VoiceBarState>('idle');
  const mic = useMicrophone();
  const dictation = useDictation();
  const audio = useVoiceAudio(mic.stream);

  const startVoice = async () => {
    const stream = await mic.start();
    if (!stream) {
      // Nothing to listen to: return the bar to idle so the error is the only
      // thing asking for attention.
      setVoiceState('idle');
      return;
    }
    // The wave runs on the real microphone even where the browser cannot
    // transcribe; the hint below the bar says which of the two you have.
    if (dictation.supported) dictation.start('en-TZ');
  };

  /** Releases the microphone and dictation; optionally keeps what was heard. */
  const stopCapture = (keepDictation: boolean) => {
    const dictated = [dictation.finalText, dictation.interimText].filter(Boolean).join(' ').trim();
    dictation.stop();
    mic.stop();
    if (!keepDictation || !dictated) return;
    // What was dictated becomes the prompt, to edit and send.
    setQuestion((current) => `${current}${current ? ' ' : ''}${dictated}`.trim().slice(0, MAX_QUESTION));
  };

  const endVoice = () => stopCapture(true);

  const ask = async (value: string) => {
    const text = value.trim().slice(0, MAX_QUESTION);
    if (!text) return;
    // Sending always releases the microphone; nothing keeps listening behind a
    // prompt that has already gone.
    if (voiceState !== 'idle') stopCapture(false);
    setAsked(text);
    setQuestion('');
    setAiAnswer(null);
    setAiMeta(null);

    const localResult = answerGuide(text, canAccess);
    setAnswer(localResult);

    if (!useOnlineAi) return;

    setIsLoadingAi(true);
    try {
      const res = await fetch('/api/ai/chat', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ messages: [{ role: 'user', content: text }] }),
      });

      const data = await res.json();
      if (res.ok && data.success && data.content) {
        setAiAnswer(data.content);
        setAiMeta({ model: data.model });
        return;
      }
      throw new Error(
        typeof data?.error === 'string' && data.error.trim()
          ? data.error
          : 'Unable to generate an answer at the moment. Please try again.',
      );
    } catch (error) {
      // The bar keeps the prompt and shows the reason inline; put it back so the
      // question is never lost.
      setQuestion((current) => current || text);
      throw error;
    } finally {
      setIsLoadingAi(false);
    }
  };

  const voiceError = mic.error ?? (dictation.supported ? dictation.error : undefined);
  const dictationUnavailable = voiceState === 'listening' && !dictation.supported;

  return (
    <div className="mx-auto max-w-4xl space-y-6 pb-12">
      <header className="space-y-2">
        <h1 className="flex items-center gap-3 text-3xl font-headline font-semibold">
          <Bot className="h-7 w-7 text-primary" /> Shule Guide &amp; High-Speed AI
        </h1>
        <p className="max-w-2xl text-sm text-muted-foreground">
          Use the local guide for predefined answers. Optional online AI sends your question to Groq and requires a live signed-in school.
        </p>
      </header>

      <Card>
        <CardHeader>
          <div className="flex flex-col gap-2 sm:flex-row sm:items-center sm:justify-between">
            <div>
              <CardTitle>Ask a question</CardTitle>
              <CardDescription>
                English or Kiswahili keywords · Instant response across school systems &amp; education guidance.
              </CardDescription>
            </div>
            <div className="flex items-center gap-2 text-xs">
              <span className="flex items-center gap-1 rounded-full bg-emerald-500/10 px-2.5 py-1 font-medium text-emerald-600 dark:text-emerald-400">
                <Zap className="h-3 w-3" /> Optional online AI
              </span>
            </div>
          </div>
        </CardHeader>

        <CardContent className="space-y-4">
          <VoiceBar
            state={voiceState}
            onStateChange={setVoiceState}
            value={question}
            onValueChange={(next) => setQuestion(next.slice(0, MAX_QUESTION))}
            onSubmit={ask}
            onVoiceStart={startVoice}
            onCancel={endVoice}
            muted={mic.muted}
            onMutedChange={mic.setMuted}
            transcript={
              dictation.finalText
                ? [dictation.finalText, dictation.interimText].filter(Boolean).join(' ')
                : dictation.interimText
            }
            getLevel={audio.getLevel}
            getSpectrum={audio.getSpectrum}
            error={voiceError}
            placeholder="How do I calculate NECTA division scores, or mark attendance?"
            labels={{
              listeningHint: dictation.supported
                ? 'Speak, then close voice mode. Your words land in the prompt to edit before sending.'
                : 'The wave follows your microphone. This browser cannot transcribe speech, so type the question instead.',
            }}
            className="bg-background"
          />

          <p className="text-xs text-muted-foreground">
            Press the microphone to speak, or type. Enter sends, Shift+Enter adds a line
            {dictation.supported ? ' · dictation stays in this browser until you send.' : '.'}
          </p>
          {dictationUnavailable ? (
            <p className="text-xs text-muted-foreground" role="status">
              Live dictation needs a browser with speech recognition. The wave still follows your voice.
            </p>
          ) : null}

          <div className="flex flex-wrap gap-2" aria-label="Suggested questions">
            {GUIDE_PROMPTS.map((prompt) => (
              <Button
                key={prompt}
                type="button"
                variant="outline"
                size="sm"
                className="h-auto whitespace-normal text-left"
                onClick={() => {
                  setQuestion(prompt);
                  void ask(prompt);
                }}
              >
                {prompt}
              </Button>
            ))}
          </div>

          <label className="flex items-start gap-2 text-sm text-muted-foreground">
            <input
              type="checkbox"
              checked={useOnlineAi}
              onChange={(event) => setUseOnlineAi(event.target.checked)}
              className="mt-1"
            />
            Use online Groq AI for this question. Do not include student records or sensitive information.
          </label>

          <div aria-live="polite" aria-atomic="true">
            {(answer || aiAnswer || isLoadingAi) && (
              <div className="space-y-4 rounded-2xl border bg-muted/30 p-5">
                <p className="text-xs font-semibold text-muted-foreground">You asked: {asked}</p>

                {answer && (
                  <div className="space-y-3">
                    <p className="text-xs font-bold uppercase tracking-wider text-primary">System Guide</p>
                    <p className="text-sm leading-relaxed">{answer.text}</p>
                    {answer.actions.length > 0 && (
                      <div className="flex flex-wrap gap-2 pt-1">
                        {answer.actions.map((action) =>
                          action.external ? (
                            <Button key={action.href} variant="outline" size="sm" asChild>
                              <a
                                href={action.href}
                                {...(action.href.startsWith('https:')
                                  ? { target: '_blank', rel: 'noopener noreferrer' }
                                  : {})}
                              >
                                {action.label}
                                <ArrowRight className="ml-2 h-3 w-3" />
                              </a>
                            </Button>
                          ) : (
                            <Button key={action.href} variant="outline" size="sm" asChild>
                              <Link href={action.href}>
                                {action.label}
                                <ArrowRight className="ml-2 h-3 w-3" />
                              </Link>
                            </Button>
                          )
                        )}
                      </div>
                    )}
                  </div>
                )}

                {isLoadingAi && (
                  <div className="flex items-center gap-2 pt-2 text-sm text-muted-foreground">
                    <span className="institutional-loader-dot h-2 w-2 rounded-full bg-primary" aria-hidden="true" />
                    <span>Consulting Shule Altra AI via Groq high-speed engine...</span>
                  </div>
                )}

                {aiAnswer && (
                  <div className="space-y-2 border-t pt-3">
                    <div className="flex items-center justify-between">
                      <span className="flex items-center gap-1.5 text-xs font-bold uppercase tracking-wider text-primary">
                        <Sparkles className="h-3.5 w-3.5" /> High-Speed AI Insight
                      </span>
                      {aiMeta?.model && (
                        <span className="text-[11px] text-muted-foreground">Model: {aiMeta.model}</span>
                      )}
                    </div>
                    <div className="prose prose-sm dark:prose-invert max-w-none whitespace-pre-wrap text-sm leading-relaxed">
                      {aiAnswer}
                    </div>
                  </div>
                )}
              </div>
            )}
          </div>

          <p className="text-xs text-muted-foreground">
            Online responses can be incorrect and require a connection. Never share sensitive student data or credentials.
          </p>
        </CardContent>
      </Card>
    </div>
  );
}
