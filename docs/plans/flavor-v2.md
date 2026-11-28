# Flavor v2

Status: planned (written 2026-11-28). Comes after the engine expansion
(`docs/plans/engine-expansion.md`) and the 128-patch General MIDI bank, before the SFX tab.

## Why

Flavor (`synth/flavor.gd`, `docs/flavor.md`, `docs/plans/flavor-tab.md`) turns fourteen knobs and five
switches named for what you hear into an ordinary patch. It was built for the engine as it was. The
engine expansion added material resonators, formants, drift, granular textures, key-up layers, tape,
spring, ensemble, rotary and more; and the GM bank will produce a set of instrument "family models".
Flavor v2 puts both under the same small, evocative surface. Flavor's value is a few strong, named
controls: v2 makes them sound better and reach further, not more numerous.

## Compatibility

None needed: Chris confirmed (2026-11-28) that every song, sound and Flavor patch made so far is
disposable. Old saves reopen with the new recipe (`META_VERSION` bumps to 2; no v1 recipe kept).
This holds until Chris says otherwise.

## 1. The existing knobs, rebuilt on the new engine

Same names and the same character, better ingredients. Each is re-tuned by ear, one knob at a time,
as v1 was (record the values and why in this file, as `flavor-tab.md` did).

| Knob / switch | v1 | v2 direction |
| --- | --- | --- |
| Woody ↔ Glassy | FM and filtering | `modal` / `partials` materials (wood, bar, glass, bell): real resonances |
| Silky ↔ Gritty | triangle vs saw, noise, a buzzing overtone | adds `tape` hysteresis and the `exciter` for sheen on the silky side |
| Clean ↔ Filthy | saturation, growl, crush | `waveshaper` curves and `chow` in the middle stages, `crush` last |
| Still ↔ Swirl | phaser, then flanger, auto-pan | `ensemble`, then `rotary` (accelerating), keeping the auto-pan |
| Steady ↔ Wonky | random pitch rows | oscillator `drift` (per voice and oscillator), plus `tape` wow and flutter at the top |
| Dry ↔ Drenched | delay and Freeverb | `spring` on the way up, `galactic` (or `granular` reverb) at the far end |
| Murky ↔ Sparkly | filter, shimmer, a ting | the ting as a key-up-free `partials` strike; shimmer from `freqshift` feedback or `granular` pitch +12 |
| Shut ↔ Quack | the wah as a filter | also the `formant` filter, for a more vocal quack |
| Lo-Fi (switch) | small, boxy, crushed, hiss | `tape` (wow, flutter, HF loss) before the crush |
| Polite ↔ Farty, Pluck ↔ Bloom, Solo ↔ Crowd, Lean ↔ Beefy, Note ↔ Chord, Stiff ↔ Slinky, Bounce, Pump, Wide, Minor | as they are | review only; adopt engine features where they clearly help |

## 2. Body: the starting point

v1 sculpts one neutral base sound, so everything it makes is related. v2 adds a **Body** selector, a
drop-down in the toolbar beside the name (decided with Chris), choosing the starting model, taken from the GM bank's
family models once they exist: analogue synth (v1's base), plucked string, struck bar or mallet,
bell, bowed ensemble, reed, pipe/flute, voice, organ, electric piano, and a texture (granular) body.
Every knob then acts on that body: Lean ↔ Beefy on a reed differs from Lean ↔ Beefy on a bell.

Design question for when the GM models are built: each body declares which of its settings the
knobs move (a "knob map"), so a knob means the same thing everywhere ("more weight", "more grit")
even though the body underneath is different. Randomise and Mutate may pick a body too (a toggle).

## 3. New knobs: exactly these four (approved by Chris, 2026-11-28; no more)

| Proposal | What it does | Engine features |
| --- | --- | --- |
| Hum ↔ Sing | from a closed hum to an open sung vowel, breath rising with it | `formant` filter, vowel morph, noise |
| Soft ↔ Struck | the attack: a gentle onset, or a hard transient (hammer, pick, mallet) | key-up/attack layers, `sample` layers from recipes, `modal` hardness |
| Smooth ↔ Grainy | continuous tone to granular cloud, crackle and shimmer | `grains` oscillator, `granular` effect |
| Calm ↔ Haunted (add knob; the low end's name can still change) | the uncanny: frequency-shifted feedback, frozen grains, a far room | `freqshift`, `granular` freeze, `spring`/`galactic` |

That makes eighteen knobs and five switches. No further knobs or switches are added in v2.

## 4. Macros on saved sounds

When Flavor saves a patch, it maps the two most expressive moves of the current settings onto
`macro1` and `macro2` (for example the knob furthest from rest and its partner), so creative-library
sounds ship with performance controls like the GAK_ presets do, and games can move them live.
Their names go in the patch metadata so the Synth page and docs can show them.

## 5. The creative library

Chris's creative library (evocative sounds like "Cave Dweller", made with Flavor) needs a home that
ships with the kit: `addons/audio_kit/patches/creative/`, a **Promote to library** action on the
Flavor page (copies the patch there with its name, category and macros), and the library browser
listing it as its own source (`creative`).

## Constraints

- **CPU and engine limits.** v1 at full tilt already uses 13 oscillators, 16 matrix rows, 5 LFOs
  and 15 effects. Budget the new effects: at most the one or two heaviest (spring, granular, rotary,
  tape) active at once, and measure the worst case per body. `test_flavor.gd`'s "combinations stay
  inside the engine" test is extended to every body.
- **Levelling.** Save's loudness evening (`AKFlavor.level`) must hold across bodies.
- **Determinism.** Randomise and Mutate stay seeded and repeatable.
- **Docs and tutorial.** `docs/flavor.md` and tutorial 8 are rewritten for v2 (new screenshots
  later), including what each knob changes per body.

## Order of work

1. Body plumbing with the v1 base as the only body (no sound change).
2. Rebuild the existing knobs on the new engine (table 1), tuned by ear in rounds with Chris.
3. Add bodies as the GM family models land.
4. The four new knobs (table 3).
5. Macros on save, the creative library and Promote.
6. Docs, tutorial, tests.
