# Voice bar

One hairline composer for the Shule Guide screen: type, or open the microphone,
and watch speech turn into words on an 8x8 Bayer dither lattice.

Adapted from **Hairline UI's Voice bar** (MIT, <https://hairlineui.com/ui/voice-bar>)
for this product. The original is a shadcn registry item (`@hairline/voice-bar`)
built for React 19, Tailwind v4 and the shadcn theme variables. This project is
on Tailwind 3 with the shadcn token set in `hsl()` form, so the component was
ported rather than installed, and the parts the registry CLI would have written
were replaced with this repository's own conventions:

| Original | Here |
| --- | --- |
| `@deepgram/sdk` streaming dictation | `useDictation` on the browser's own `SpeechRecognition`, progressive: where it is missing the bar still waves and says so |
| Tailwind v4 utilities and CSS modules | Tailwind 3 utilities; the handful of keyframes live in `src/app/globals.css` under "Voice bar" as `.vb-*` classes |
| Spectral rainbow palette | The product palette: action blue `#1F5BA6` into brand violet `#7C5AE0`, cooling to teal and lavender while thinking |
| Its own reduced-motion check | `useReducedMotion`, the hook the rest of the dashboard uses |
| `layout="card"` agent card | Kept, for surfaces that want a centred streaming transcript |

No runtime dependency was added. `lucide-react` was already a dependency.

## Files

- `voice-bar.tsx`: the bar. Owns the textarea (grows to six lines, then
  scrolls), the control geometry (one circle opens into Mute and Close), the
  comet streaks, the live region and the inline error slot.
- `dither-horizon.tsx`: mounts one canvas, sizes it in whole device pixels,
  and runs the frame loop. Sleeps when idle, off-screen or in a hidden tab.
- `dither.ts`: the lattice maths, with no DOM at all. Bayer matrix, cell
  snapping, the crest per state, word cells. Unit-testable in node.
- `paint.ts`: turns that maths into RGBA pixels. Shared by the live loop, the
  reduced-motion still frame and the PNG renderer used for review.
- `useVoiceAudio` / `useMicrophone` / `useDictation`: `src/hooks/use-voice-audio.ts`.

## Use

```tsx
import { VoiceBar } from '@/components/ai/voice-bar/voice-bar';

<VoiceBar
  value={prompt}
  onValueChange={setPrompt}
  onSubmit={(text) => ask(text)}
  onVoiceStart={startMicrophone}
  onCancel={endVoice}
  transcript={dictation.finalText}
  getLevel={audio.getLevel}
  getSpectrum={audio.getSpectrum}
/>;
```

`onSubmit` may reject: the bar keeps the prompt, settles back to idle and shows
the reason in a `role="alert"` region, so a failed request never loses the
question. Dictation is progressive and stays in the browser: nothing is sent
anywhere until the question is submitted.

## Checks

```bash
npm run demo:smoke:voice-bar        # lattice maths
npm run demo:smoke:voice-bar:ui     # the bar in jsdom, keyboard driven
npm run demo:smoke:voice-bar:page   # the real AI screen, signed in as demo admin
npm run voice-bar:render            # PNGs of each state to scripts/demo-smoke/out/
```

The render script is for looking at the field, not for CI: it writes a still
frame per state, plus a live listening frame with a word condensing, at a 6x
nearest-neighbour zoom.

## Notes

- Cells are snapped to 2 to 6 **device** pixels, so every cell is the same size
  and stays sharp at 1x, 2x and 3x.
- The surface's luminance is read from its background, so a light surface gets
  deep ink instead of washing out, and it follows a theme toggle on the next
  measure.
- Under `prefers-reduced-motion: reduce` the loop never starts: each active
  state paints one still crest, words fade in plainly and the controls switch
  in place.
- The grid is drawn in the product palette, never the full rainbow, because the
  design direction reserves saturation for primary actions and status.
