# Engine expansion: acoustic sounds, SFX and the Surge effects

Status: in progress (started 2026-11-28). The status table at the end is the source of truth for
what's done; update it with each feature's commit.

## Why

Three things need more from the synth engine than it has:
- **The General MIDI bank**, rebuilt as 128 separate patches (it's 16 shared family patches now).
  The synth families are covered; the acoustic ones (pianos, guitars, plucked and bowed strings,
  reeds, pipes, choirs, sound effects) need string damping, attack layers, formants and inharmonic
  partials.
- **Game SFX** (the SFX page, later): material impacts, textures (rain, fire, crowds), sci-fi
  and magic sounds.
- **Conversions**: Helm's moving formant filter and Surge's string oscillator are approximated,
  and 18 of Surge's effects aren't converted at all (`tools/patch_convert/README.md`, Surge).

The aim is a robust engine: every feature below, not a minimal set.

## Rules for every feature

- **Off by default, and old patches don't move.** A new key absent means the engine runs exactly
  as before, so the presets, the GM bank, every saved patch and the 21,817 converted patches render
  as they did. `tests/test_synth.gd`'s stale-preset test and the parity tests catch a change.
- **Both engines.** Each feature goes into the C++ engine (`native/src/synth.cpp`, `fx.h`,
  parsed in `ak_synth.cpp`) and its GDScript twin (`addons/audio_kit/synth/synth_core.gd`,
  `dsp/stream_fx.gd`), the same steps in doubles, with a test holding them to the same samples.
  Effects that also run on buses get the bus class too (`ak_fx.*`).
- **Compiled once.** Patch keys are read in `AKPatch` (`synth/patch.gd`), which compiles them into
  the dictionary both engines read. Validation and clamping happen there.
- **Original code, or MIT/BSD ports with attribution.** GAK is Apache-2.0. Surge XT is GPL-3, so its
  effects are reimplemented from the idea, never ported. Airwindows (MIT) and Mutable Instruments'
  Clouds (MIT, what Surge's Nimbus is built on) can be ported, credited in `NOTICE`.
- **Documented** in `docs/synth.md` (patch keys) and, for effects, its Effects table; the Sound Lab
  panels expose the new keys where they fit (later pass if not).
- **Committed one feature at a time**, full test suite first.

## The features, in build order

### 1. Comb damping
`comb.damp_hz` (the note-tuned comb) and `comb_damp_hz` (the comb filter type): a one-pole
low-pass inside the feedback loop, so high harmonics die faster than low ones, as on a string
(Karplus-Strong). 0 = off. Plus `comb.damp_track` (0..1): the damping cutoff follows the note
(1 = proportional to the pitch, so every note decays alike). Matrix: `comb.damp` (octaves).

### 2. Release envelope
An envelope triggered by key-up instead of key-down: `{..., trigger = "release"}` on any envelope
(ADSR or stages). It runs once from the note-off, so an oscillator with `level_env` on it sounds
only on release (harpsichord jack, organ key click, piano damper). Built as a compile step: the
compiler turns it into a one-shot stages envelope flagged `trig`; the voice holds it at 0 (and again
on a mono retrigger) and starts it at release() with the stages' note-on event.

### 3. Oscillator drift
`drift = {cents, rate_hz}` on the patch (and per oscillator `drift_cents`): slow, smooth random
pitch wander, its own per voice and per oscillator, seeded, as analogue oscillators do. Distinct
from slop (fixed per voice slot) and the random LFO shapes (patch-wide sources).

### 4. Formant filter
Filter type `formant`: five resonant peaks (F1..F5) per vowel, with `vowel` 0..1 morphing through
a, e, i, o, u (interpolated frequencies, bandwidths and levels), `formant_shift` in semitones and
`formant_q`. Matrix `vowel` / `vowel2` (filter 2). Tables: the Csound manual's formant table
(bass, tenor, alto, soprano; `formant_set`). Helm's filter maps onto it (converter update pending).

### 5. Frequency shifter (effect)
`{type = "freqshift", shift_hz, mix, feedback, stereo}`: single-sideband shift by a Hilbert
transform (allpass pair network), every partial moved by the same Hz; `stereo` shifts the right
channel the other way. Also a bus effect `AKFreqShift`. Surge's frequency shifter maps onto it.
*As built:* `stereo` is continuous (right shift = shift × (1 − 2 stereo)); `echo_ms` puts a delay
in the feedback path (Surge's shifter has one), so each repeat is shifted again. The Hilbert pair
is Olli Niemitalo's published allpass design (coefficients only). Default `mix` 1.

### 6. Rotary speaker (effect)
`{type = "rotary", speed (slow|fast), horn_hz, drum_hz, accel_s, drive, mix, spread}`: a two-way
Leslie: crossover, horn and drum rotating at their own rates with acceleration between slow and
fast, Doppler (modulated delays) and amplitude modulation, a little cabinet drive. Bus effect
`AKRotary`. Surge's rotary speaker maps onto it; GM organs use it.
*As built:* `speed` is continuous 0..1 (or "slow"/"fast") so effect-parameter modulation (10) can
drive it; `horn_hz`/`drum_hz` are the fast rates, slow = 0.12 of them; `accel_s` is the horn's time
constant (drum 5×); plus `crossover_hz`, `doppler`, `tremolo` (depth scalers). Mono in (the sum),
two mics out.

### 7. Sample layer
Oscillator shape `sample`: plays an `AKSample` (a file or a recipe, rendered once) per note, pitched
by the note relative to its root (`track` 0..1: 0 plays at the root on every key, for noises), with
`start_s`, `oneshot`/`loop`, its own level envelope via `level_env`. Recipe sources keep it
licence-clean (hammers, picks, breaths, bow noise, the GM sound effects).
*As built:* the trim, loop, reverse and gain come from the `AKSample` (no oscillator `oneshot`/
`loop` keys); the oscillator has `sample`, `track`, `start_s`. A sample whose `level_env` is a
key-up envelope waits at its start until the key-up (a release layer). One play head per voice
(no unison/stack copies), mono, 4-point interpolation without band-limiting.

### 8. Modal resonators and inharmonic partials
Oscillator shape `partials`: up to 32 sine partials with their own `ratio`, `level` and
`decay_s` (and a `stretch` term for piano inharmonicity, ratio_n = n * sqrt(1 + B n^2)).
And the resonator form: shape `modal` with `material` presets (wood, metal, glass, stone, skin,
bar, plate) or explicit modes, excited by an impulse or by the oscillators routed into it
(`excite = "self" | "mix"`), for struck sounds. Bells, mallets, pianos, steel drums, impacts.
*As built:* one engine shape: `modal` compiles to `partials` with a material's modes and decays.
Each mode is a decaying phasor (a complex one-pole: no per-sample sine), recomputed when the pitch
moves; struck = the phasor starts at 1, resonating = input added with gain (1 − decay), from one
oscillator (`excite_from`, 1-based) rather than "the mix". Count form (`partials = N`, `rolloff`),
`damping` (decay × ratio^−damping), `hardness`, `normalize`. Materials: wood, bar, metal, glass,
stone, skin, plate, bell. 32 per oscillator, 64 per patch (one bank per voice, no unison copies).

### 9. Granular texture oscillator
Oscillator shape `grains`: a cloud of short windowed grains from a source (an oscillator shape,
noise, or an `AKSample`), with `density` (grains/s), `grain_ms`, `jitter` (time), `spray`
(pitch), `pan_spread`, `envelope` (hann, tri, perc), seeded. Rain, fire, crackle, water, crowds,
debris; evolving pads.
*Notes for building it (from the session that did 5-8):* reuse what's there. Source: `source` =
sine/triangle/saw/square (read through `shape_at` with the grain's increment, so band-limited),
noise, or `sample` (reuse `_compile_sample_osc`, the oscillator's `sample` index and `sample_at`;
`position` 0..1 = where grains read, so the existing `oscN.position` matrix destination scans it;
`position_jitter`). A per-voice bank of 32 grains (owner oscillator, phase or position,
increment, age, length, left and right gains), a per-oscillator countdown to the next grain
(sr / density, × (1 ± jitter)), its own voice RNG (seeded from the voice's like `drng`, so other
noise keeps its sequence). Pitch per grain: the oscillator's freq × 2^(spray × (2 rand − 1) / 12).
Level: 1 / sqrt(max(1, density × grain_s)). `pan_spread` > 0 must make the engine stereo (the
`stereo` flag in `set_patch` / `_set_extras`). Shapes hann, tri, perc (10% linear attack, then
(1 − u)²). Like noise and partials it's one bank per voice (no unison copies); restart it in
`sample_start` (rename it if it grows further).
*As built:* as sketched, plus: the source list is sine, triangle, saw, square, noise, sample
(`AKPatch.GRAIN_SOURCES`, compiled to the engine shape `gsrc`); `has_grains` in the compiled patch
seeds the voice's grain stream (`rng ^ 0x27D4EB2F`) and clears the bank only when a patch has
grains. The hann window and the sine source run as phasors (no per-sample cos/sin: 3-4x cheaper);
tonal grains start at a random phase. Four random draws per grain in a fixed order (spray, pan,
phase/position, gap), always drawn, so turning one knob doesn't reshuffle the others. Gaps are at
least one sample. A grain's pitch is fixed at its start. No density/grain-length matrix
destinations yet (add `oscN.density` with the other per-oscillator rows if wanted).

### 10. Effect-parameter modulation
Matrix rows whose destination is an effect setting: `fx2.cutoff_hz`, `fx1.mix`, `fx3.shift_hz`...
(the effect's index in `effects`, then its key; units as the key's range, octaves for frequencies).
Effects run once on the summed output, so only patch-wide sources reach them: LFOs that are
`free`, macros, the mod wheel, aftertouch, bend, and the newest voice's envelopes (as a mono synth
does). Wah, filter sweeps, a growing echo; Surge's and Helm's effect modulation.
*As built:* one destination `fx` in `DESTS` (D_FX); a row's `osc` field holds its target in the
compiled `fx_mods` ({fx: place in the running chain, key, base, lo, hi, log}, built by
`AKPatch._fx_target`; at most 32). The settings each type allows, their ranges and which are log
are `AKStreamFx.MOD_KEYS` / `mod_keys()` (mix, dry, wet, feedback added by type). Simpler than the
plan and a superset: the rows read the newest voice's sources (voice `serial` == the engine's
newest), all of them, not only patch-wide ones; it zeroes and sums the targets in its control step
and flags the engine, which applies them before the effects' next sample (`apply_fx_mods`:
set the knob through `Fx::knob(name)` / `Effect.set_knob`, then `recoef()` on each effect touched,
which recomputes coefficients without touching state). Nothing runs for patches without fx rows.
When the newest voice ends the settings hold. Moved chorus delays get a 100 ms line and moved
delay times a 2 s one (`line_ms` in the compiled effect, only when targeted). Not movable: buffer
sizes, structure keys, a synced delay's time. Also fixed on the way: `note_time_mods` (both
engines) let comb.damp / vowel / vowel2 rows (dst >= D_CDAMP) through as envelope-part rows;
only envelope-time rows reach it now (presets unaffected: the stale-preset test passes).

### 11. Stutter (effect)
`{type = "stutter", rate (note length), resample, softness, mix}` as Helm's: repeats the last slice
of audio at a tempo-synced rate, optionally resampled (pitched) and with soft edges. Glitch,
game SFX.
*As built:* `{type = "stutter", rate_hz, resample_hz, softness, pitch, mix}` (or `rate_sync` /
`resample_sync` note lengths, kept as `rate_beats` / `resample_beats` in xk and turned into Hz by
`set_tempo`). Two stereo buffers swap at each capture (one records, one holds the slice), so a
slice lives as long as it needs without copying; captures happen at a repeat's end once
1 / resample_hz has passed. "Resample (pitched)" is `pitch`: the repeat reads the slice faster or
slower, looping inside it. Slices up to 1 s (rate_hz >= 1). Bus effect `AKStutter` (no sync keys on
the bus). `fxN.rate_hz` / `resample_hz` / `softness` / `pitch` / `mix` rows move it (not the rates
of a synced one).

### 12. The Surge effects GAK lacks
Original implementations, each a patch/recipe effect and, where it suits a bus, a bus effect:

| Surge effect | GAK effect | Notes |
| --- | --- | --- |
| frequency shifter | `freqshift` (5) | |
| rotary speaker | `rotary` (6) | |
| ring modulator | `ring` (exists) | converter mapping only |
| conditioner | `conditioner` (done) | bass/treble shelves, width, balance, a soft-knee peak-hold limiter with attack/release |
| graphic eq | `geq` (done) | 11 bands (30 Hz .. 16 kHz), 12 dB each; 0 dB bands skipped |
| resonator | `resonator` (done) | 3 resonant band-passes (freq, Q, gain) in parallel or series |
| exciter | `exciter` (done) | high-passed harmonics generated and mixed back |
| ensemble | `ensemble` (done) | a 3-phase BBD string-ensemble chorus |
| combulator | `combulator` (done) | 3 tuned combs with feedback and a noise/tone mix |
| tape | `tape` (done) | saturation with hysteresis-like memory, wow and flutter, head-bump EQ, loss |
| treemonster | `treemonster` (done) | pitch-tracking ring modulation |
| waveshaper | `waveshaper` (done) | selectable curves (soft, hard, fold, sine, asym, digital), pre/post filters |
| mid-side tool | `midside` (done) | M/S gains, a side high-pass, mid pan (no M/S EQ bands yet) |
| spring reverb | `spring` (done) | dispersive (stretched) allpass chain with a chirp, decay, tone |
| bonsai | `bonsai` (done) | bass boost and saturation, tape-style |
| chow | `chow` (done) | a heavy asymmetric distortion with a threshold and a ratio |
| neuron | `neuron` (done) | a feedback network of delays and nonlinearities (an original take) |
| nimbus | `granular` (done) | a port of Clouds' granular mode (MIT) |
| airwindows | `airwindows` (groups 1, 2 done) | ports of the Airwindows algorithms Surge offers (MIT), added in groups, the ones Surge patches use first |
| vocoder, audio input | – | need live audio input; out of scope |

Then the Surge converter maps onto them (a converter run happens on the library's machine).

*As built so far (group A: conditioner, geq, resonator, exciter, waveshaper, midside):* each is an
xk table entry (`Fx::xkeys` / `AKStreamFx.XKEYS`), coefficients in `Fx::recoef_x()` /
`Effect._recoef_x()` (called by setup_x and by recoef, so every knob is matrix-movable), biquads
kept in `xb` 13 doubles each (b0 b1 b2 a1 a2, then x1 x2 y1 y2 per channel: `xbq()` / `_xbq()`),
plus RBJ `bandpass` / `highpass` helpers beside `shelf` / `peak`. Bus classes AKConditioner,
AKGraphicEQ, AKResonator, AKExciter, AKWaveshaper, AKMidSide. Tests: `test_conditioner` ...
`test_midside` in tests/test_breadth.gd. Name maps in compile: waveshaper `curve` names
(`AKStreamFx.WS_CURVES`), resonator `mode = "series"`.
*As built (group B: ensemble, combulator, tape, treemonster, spring, bonsai, chow, neuron):* types
24..31 after MIDSIDE, the same pattern; their buffers in `setup_b()` / `_setup_b()` (branch
`type >= ENSEMBLE` before the group A one), coefficients in `recoef_b()` / `_recoef_b()` (called from
`recoef_x`), lines in `xb` read with `ro_read` (one write place `xw` for every line of an effect),
`xc` grown to 24. Bus classes AKEnsemble, AKCombulator, AKTape, AKTreemonster, AKSpringReverb,
AKBonsai, AKChow, AKNeuron. Tests `test_ensemble` .. `test_neuron` in tests/test_breadth.gd (helpers
`_noise`, `_impulse`, `_centroid`). Notes: the spring uses stretched allpasses (z^-K, K = sr / 9000,
negative coefficient) so the lows lag (the drip) by ~12 ms per pass, as the published spring models;
plain first-order allpasses only disperse near Nyquist. Tape skips its wow/flutter delay when both
are 0 (no latency; turning one on from 0 by the matrix jumps 3 ms). The combulator's noise uses the
effect's `rng`. Costs (debug build, one instance): spring 0.9%, neuron 0.9%, tape 0.7%, ensemble
and bonsai 0.4%, the rest 0.1%.
*As built (granular, type 32, `AKGranular`):* a port of Clouds' granular mode in doubles, both engines
(`setup_g` / `recoef_g` / `tick_granular` / `gr_reverb` in fx.h; `_setup_g` ... in stream_fx.gd). Keys
position, size, pitch, density, texture, recycle, pan_spread, reverb, freeze, mix. Lengths scaled by
sr / 32000 (buffer 32760 sr / 32000 per channel, plus an 8-sample interpolation mirror), per-sample
one-poles rescaled (`gr_k`), per-block work (seeding probability and spacing, the free-grain list,
freeze low-pass, feedback gain, reverb amount and time; the gain normalisation at the block's end,
applied from the next block, a block later than Clouds) every round(32 sr / 32000) samples. Grains
started while fewer than 24 are free are linear and, with a smooth window, triangular (Clouds' medium
quality); the rest Hermite. The window is Clouds' 4096-step table (built once, `gr_window`). The
diffuser and reverb reproduce fx_engine (one ring each, power of two, write pointer counting down,
lines a sample apart, TAIL = length - 1, the reverb LFOs stepped every 32 samples, 0..1 cosines).
Deviations: doubles (16-bit buffer clipped at +-1 kept as a clamp; no 12-bit reverb quantisation),
feedback from the previous sample rather than the previous block, no output soft clip, `dry`/`wet`
replace the crossfade (wet still x 1.2), grain phase a double (not 16.16). xc grew to 80 in both
engines (layout and coefficients). Test `test_granular` (pitch, freeze, density 0.5 silent, reverb
tail, parity incl. a matrix freeze/thaw). Cost: about 0.6% of a core at the defaults, 1.3% with 32
grains (docs scale; this machine measures neuron at 1.23% against its documented 0.9%).
*As built (airwindows group 1, type 33, `AKAirwindows`):* xk `algo` (the index of `name` in
`AKStreamFx.AW_NAMES`; the bus class takes `algo`) and `a`..`f` (the plugin's parameters in order,
0..1); compile maps the plugin's own parameter names (`AW_PARAMS`, e.g. `density`, `dry_wet`) to the
letters and fills unset ones (-1) from `AW_DEFAULTS` / `Fx::aw_defaults` (fx_from does the same for
the bus). Done: density (Density), console7channel, console7buss, console7 (channel then buss in
series), purestdrive, tube, capacitor. State in `xb` (64 + algo doubles: sized by the algorithm so
retune never carries one algorithm's state to another), coefficients in `xc`; the plugins' per-block
preludes (Console7's gain chase, Capacitor's chase speeds) run every `AW_BLOCK` = 512 samples. Skipped:
floating-point dither and the denormal-guard noise (fpd x 1.18e-17 for near-silent input). Console7's
20 kHz filters are capped at 0.45 sr (the plugin's go unstable under 40 kHz). Test `test_airwindows`.
Costs: density up to 2.7% at a = 1 (a sine per step), console7 0.9%, the rest 0.1%.
*As built (airwindows group 2):* totape6 (ToTape6), air (Air), galactic (Galactic), algo 7..9. ToTape6
and Galactic use the plugin's fpd xorshift as a random source (ToTape6's flutter steps, Galactic's
vibrato rate): kept, seeded 2463534242 (the plugins seed at random); only the dither is skipped.
Galactic runs at its undersampled rate as the plugin (cycleEnd = clamp(floor(sr / 44100), 1, 4)),
its 13 line pairs at fixed offsets (`GA_OFF`). Test `test_airwindows_2`. Costs: totape6 1.2%, galactic
0.5%, air 0.2%. Done algorithms: density, console7channel, console7buss, console7, purestdrive, tube,
capacitor, totape6, air, galactic.
*Further Airwindows* (not planned yet): more of what Surge offers, if converted Surge patches use them;
add each to AW_NAMES / AW_PARAMS / AW_DEFAULTS, AW_N, the XKEYS `algo` range (a literal in stream_fx.gd),
the editor tip and NOTICE's list.
*Next:* the converter mappings (plan item "Converter updates" below).

### Converter updates
**UNVERIFIED**: written without the patch libraries or DawDreamer; `tests/test_convert.gd` checks only
that synthetic sidecars convert to the expected keys and render finite audio. How to score them on the
library machine: `tools/patch_convert/README.md`, "Verifying the engine-expansion mappings".
*Helm (helm.gd version 4):* Helm's formant vowels turned out to be the Csound tenor a, o, i, e, the same
table as GAK's `tenor` set, so the corners are exact; the square is fitted onto GAK's one vowel axis
(`formant_fit`: vowel + formant_shift by level-weighted semitone error, formant_q by Q ratio; up to
~1.6 st RMS inside), in `filter2` behind Helm's filter (series) or `filter` when Helm's is off, Helm's
first-formant gain + overall gain (20–22 dB) into `gain_db`. x/y rows become `vowel2`/`vowel` rows at
the fit's local slope (`formant_slope`, NAN where the fit jumps: not converted, listed).
*Surge (surge.gd version 3):* the string oscillator as the damped note-tuned comb (`string_model`) when
it is the voice's only filtered oscillator (one comb per voice), excited by a one-period burst (Surge
prefills its line with one period) or a constant exciter; decay → feedback (held at 0.99 in version 3;
since the comb cap was raised to 0.9999, version 4 keeps Surge's default 0.997 as it is), stiffness → damp_hz/damp_track; decay and
stiffness rows → comb.feedback / comb.damp. The 19 effects (`_effect_new`, layouts read from Surge XT's
and sst-effects' parameter enums) and effect-parameter routings as `fxN.key` rows, worked out by
converting the effect with the parameter moved (so every mapping, old effects too, gets rows for the
settings it moves). Found on the way: Surge XT 1.3.4's Airwindows list has Density, ToTape6, Air,
Capacitor and Galactic of GAK's ports but not Console7 or PurestDrive, and Tube is a NoOp there, so
those three ports serve recipes, not conversions. What stays unconverted: vocoder, audio input,
Airwindows algorithms GAK lacks, scene B, and the approximations each caveat names.

## Where things go (notes for whoever picks this up)

- **Patch keys** are read and compiled in `AKPatch._compile*` (`synth/patch.gd`); new exported
  properties also go in `describe()` (only when set, so bake keys don't move).
- **The compiled dictionary** is parsed for C++ in `native/src/ak_synth.cpp` (`parse_filt`, the
  patch fields) into `SynthPatch` (`synth.h`); GDScript reads it in `AKSynthCore._set_extras`
  and the voice (`synth_core.gd`).
- **Matrix destinations**: append to `AKPatch.DESTS`, the `D_*` enums in `synth_core.gd` and
  `synth.cpp` (keep the order, bump `N_DST` in `synth.h`), handle them in both control loops
  (GDScript: before the `dst >= D_FB` branch), add a range to `patch_editor.gd` `MOD_RANGES` and
  offer them in `mod_destinations()`.
- **Filters**: a type is an `F_*` enum value in both engines and an entry in `AKPatch.FILTERS`;
  `FiltState::control` / `tick` (C++) and `AKSynthCore._Filt` (GDScript). In GDScript, filter 1
  of the comb and formant types runs through the voice's `f1x`; other types run inline.
- **Effects**: `Fx::Type` and its process code in `native/src/fx.h`; `AKStreamFx` `TYPES`,
  `DEFAULTS` and process code in `dsp/stream_fx.gd`; bus classes in `native/src/ak_fx.*`
  (registered in `register_types.cpp`); `tests/test_breadth.gd` holds native to GDScript.
- **New effect types** (5 on) keep their own knobs in `Fx::xk[]`, named, defaulted and clamped by
  `Fx::xkeys()` (C++) and `AKStreamFx.XKEYS` (GDScript, same order), and their running state in
  `xb` (buffer) / `xs` (scalars) / `xw`, with coefficients in `xc`; `retune` carries `xb`/`xs`/`xw`
  when `xb`'s size matches, and `same_fx` compares `xk`. So a new effect adds a table entry, a
  `setup_x` branch and a `tick_*` function, not fields on every effect. Recipes run any type
  `AKStreamFx.handles()` (`AK.apply_fx`). Add the bus class to `ak_fx.h`, its knob table to
  `ak_fx.cpp` and register it; `tests/test_breadth.gd` `_fx_everywhere()` checks native, GDScript,
  the bus class and a patch in one go.
- **Tests**: `tests/test_synth.gd` `_parity()` renders a patch both ways (needs the native core:
  `cd native && scons platform=linux target=template_debug`).

## Status

| # | Feature | Status | Commit |
| --- | --- | --- | --- |
| 1 | Comb damping | done | 29f9088 |
| 2 | Release envelope | done | 29f9088 |
| 3 | Oscillator drift | done | 29f9088 |
| 4 | Formant filter | done | see git log |
| 5 | Frequency shifter | done | see git log ("frequency shifter, rotary speaker, sample layer, partials") |
| 6 | Rotary speaker | done | same commit |
| 7 | Sample layer | done | same commit |
| 8 | Modal resonators, partials | done | same commit |
| 9 | Granular oscillator | done | see git log ("granular oscillator") |
| 10 | Effect-parameter modulation | done | see git log ("effect-parameter modulation") |
| 11 | Stutter | done | see git log ("stutter") |
| 12 | Surge effects (16 + granular + Airwindows) | done: group A done (6, a6b4883), group B done (8, 1e06355), granular done (0221bca), Airwindows group 1 done (84c4541), group 2 done (see git log "Airwindows group 2"): feature complete | |
| – | Converter updates (Helm formant, Surge string/effects) | done, UNVERIFIED against renders: Helm formant (helm.gd v4, a719d4e), Surge string, effects, effect modulation (surge.gd v3, see git log "Surge string oscillator"; v4: the string's real decay, comb cap 0.9999) | |

Deferred UI: done (branch synth-ui). The Synth page's panels now cover the engine-expansion
settings (drift, key-up envelope triggers, the formant filter in both filters, the sample picker
reusing `AKSoundBrowser`, partials and modal lists, grains, `fxN.key` matrix destinations) and the
older ones that had none (stacks, noise color, phase, FM mode, note priority, the arpeggiator and
tempo, LFO sync, phase, free and a drawn custom shape, via2, the comb, pre-filter, diode and
saturation, voice-slot pan, slop, key levels, the quality switches, effect dry/wet, the delay's and
stutter's sync). Still without a control (inspector or text): `phase_with`, `pole_mix`, an ADSR's
two-stage release, a stages envelope's loop/start/delay/hold/curve amount/time and level scaling,
DX7 envelope key scaling and LFO mode, custom wavetable frames, an airwindows `name`; see
`docs/sound_lab.md`.
