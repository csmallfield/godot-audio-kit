# Flavor v2

Status: **all six steps built** on branch `flavor-v2` (2026-11-29); not merged. Steps 1 and 2 were
approved by ear for now ("good for now", 2026-11-29); everything since is tuned by measurement and
waits for Chris's ears: the questions are gathered in "To tune by ear" at the end. Chris
(2026-11-29): "Randomize picks a body at random but mutate doesn't. Let's continue with the full
product and we can tune it after." Written 2026-11-28. Comes after the engine expansion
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
even though the body underneath is different. Decided (Chris, 2026-11-29): Randomise picks a body
at random, Mutate and Reset keep it; no toggle.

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
- **Docs and tutorial.** `docs/flavor.md` and tutorial 8 are rewritten for v2, with new
  screenshots, including what each knob changes per body (done: step 6).

## Built: step 1, the body plumbing

- `AKFlavor.BODIES` (one entry so far: `analogue`, v1's base) and `DEFAULT_BODY`; a `body` setting
  stored with the knobs (`META_VERSION` 2; `clean` reads an unknown body as the default).
  `randomise(seed, body)` and `mutate` keep the body (Randomise picks a body since step 5's
  finish: see "Built: Randomise picks a body").
- **The knob map.** A body is a base state (the keys every knob function adds to) plus `map`: the
  settings behind the handles the knobs share, as paths into that state. Knobs call
  `_move(s, handle, amount)`, so a knob means the same thing on every body; a handle a body leaves
  out is one the knobs leave alone on it. The handles so far:

  | Handle | Means | Analogue |
  | --- | --- | --- |
  | `tone` | the main voice's colour, round to bright and square (Silky/Gritty, Woody/Glassy, Sparkly, Farty) | `osc[0].position` (morph) |
  | `sub` | the weight beneath the note (Lean/Beefy) | `osc[1].level` |
  | `bite` | how far the filter envelope opens | row 0, env2 → cutoff |
  | `key_track`, `vel_track` | how far the filter follows key and velocity | rows 1 and 2 |

  Besides the map, a body names its main oscillator (`voice`: where Gritty's FM and sync go) and
  the oscillator Note/Chord's added notes copy (`chord`). Everything else the knobs touch (filter,
  envelopes, EQ, compressor, saturation, effects) is common to every body. Step 3 will show which
  handles each GM family model needs; expect `tone` to map to a modal `hardness`, a table
  position or a formant vowel on other bodies.
- The Flavor page's toolbar has a **Body** drop-down beside the name; Reset and Randomise keep the
  body, Save stores it, reopening restores it.
- With only the analogue body, every control sounded exactly as v1 (122 settings compared,
  identical fingerprints) before step 2 began.

## Built: step 2, the existing knobs on the new engine

Each knob keeps its name, ends and character; the values below are in `addons/audio_kit/synth/flavor.gd`
and pinned in `tests/test_flavor.gd` (`test_v2_ingredients`, `test_approved_end_values`). Every v2
knob was levelled against v1 on the listening phrase (`tools/flavor_listen.gd`'s two bass bars and
a chord): each step lands within 1.5 LU of v1's, except where v1 itself dipped (Swirl at full).
Tuning was by measurement (loudness, band energies, spectrograms) only: **every v2 value is
waiting for Chris's ears.**

| Control | v2 ingredients (u: how far up, d: how far down) | Why |
| --- | --- | --- |
| Woody ↔ Glassy | Woody: a `modal` **wood** bar an octave up (level 0.6 d, decay 0.35 − 0.15 d s, hardness 0.85) under v1's damped envelope. Glassy: `modal` **glass** two octaves up (level 0.45 u, hardness 1, decay 1–2.5 s); past 0.5 a `modal` **bell** an octave up joins (level up to 0.5, decay 2.5 s). v1's FM bell is gone; its envelope, filter and EQ moves stay. | Real resonances instead of FM. At the note's own pitch the glass sat at 65–600 Hz on bass notes and sounded dull, and a bell's hum (0.5 ratio) at C2 is sub-audible mud, so both moved up. The glass lines ring visibly apart in a spectrogram (inharmonic, 2.32, 4.25, 6.63 ...). Glassy's gain is trimmed 4 dB more past half way, where the bell adds level. |
| Silky ↔ Gritty | Silky: v1's sheen sines plus an `exciter` (800 Hz, drive 0.8 d, mix 0.8 d); EQ high +4 d (was +6). Gritty: v1's noise FM and synced overtone, plus the shared **tape** (drive +16 u dB, hysteresis +0.6 u, output +5 u dB). | Tape saturation's ceiling is 1 / drive, so it compresses hard: output gain makes up about a third of the drive. The exciter only works on highs that exist; above 1.8 kHz the silky sound has almost none, so at 800 Hz it adds +6–10 dB from 2 to 16 kHz, still 25 dB under the body: a faint air, not a brightening. |
| Clean ↔ Filthy | 0–0.5: v1's saturation. 0.3–0.8: `chow` (threshold −6 → −24 dB, ratio 2 → 20, mix 0.85) and a lighter growl (mix 0.5). 0.65–1: `waveshaper` **fold** (drive 3 → 15 dB, low-pass 7 kHz, output −12 dB at full, mix 0.6), then the crush (12 → 3 bits). A 20 Hz high-pass follows the dirt. | Lopsided fuzz, then folding, then falling apart. The fold alone made full Filthy 7 LU louder than v1 until its output was trimmed. The high-pass: lopsided saturation and crush left a constant offset of a quarter to a half of full scale at full tilt (in v1 as well), which held the limiter and blocked Save's levelling. |
| Still ↔ Swirl | 0–0.5: `ensemble` (dry 1 − 0.35, wet 0.75). 0.4–1: `rotary`, speed 0.1 → 0.85 (squared, so it spins up late), `accel_s` 0.8 (knob moves ease in), mix 0.5 → 0.95, drive to 0.2. Auto-pan and the position wobble stay; v1's phaser, flanger and pitch wobble are gone. Gain +1 dB, then +3.5 → +3 dB while the rotary runs. | Ensemble's crossfade lost 5 dB (its delayed taps) and a half-mixed rotary 4.5 dB (its Doppler copy combs against the dry): explicit dry/wet for the ensemble, a fixed make-up for the rotary. Rotary at 1.0 is full tremolo; the top stops short of it at 0.85 (a guess, for Chris to judge). |
| Steady ↔ Wonky | Oscillator `drift`: 3 + 37 u² cents at 0.3 + 1.2 u Hz (each oscillator of each voice on its own). Per-note random pitch 0.25 u (was 0.4), random cutoff 0.5 u. From 0.5: the shared tape's wow (to 0.8) and flutter (to 0.5). v1's lfo4 is gone (lfo4 is free). | Drift is per voice and per oscillator, so a little is warmth and 40 cents a failing synth; the shared bend v1 got from one LFO now comes from tape wow, at the top only. |
| Dry ↔ Drenched | v1's delay (0–0.6) and room reverb (0.2–1). A **spring** between 0.1 and 0.8, loudest at 0.45 (mix 0.45, decay 3 s). From 0.6: **Galactic** (`airwindows`, replace 0.5, brightness 0.4, a wet share of 0.6 at full) in place of v1's second Freeverb. Gain: v1's −2 u − 12 u², +12 dB as Galactic comes in. | Galactic's `dry_wet` takes the dry away as 1 − (1 − x)³ (0.25 already removes 58% of the dry), and its wet is about 9 dB under its input: the knob asks for the wet share it wants and makes up the level. Spring and Galactic never run together, so Drenched alone is never more than one heavy effect. |
| Murky ↔ Sparkly | Sparkly's ting: a `partials` strike three octaves up (1 and 2.76, decays 0.25 and 0.12 s, around the filter), no envelope (env3 is free). Shimmer: a `freqshift` echo (+4 Hz, the right side the other way, 110 ms, feedback 0.6 u, mix 0.3 u) in place of v1's octave-up pitch shift. Beating octaves, chorus and the rest as v1. | The echoes climb (and on the right fall) a few hertz each time round: a barber-pole sparkle, very wide (side/mid 0.47 against v1's 0.32). Murky is unchanged. |
| Shut ↔ Quack | Quack adds a mouth: a saw through a `formant` filter (filter 2, in parallel, tenor, Q 1.2) whose vowel env2 throws from 0.85 ("oo") toward "ah", while the wah's own oscillators step back to 1 − 0.4 u. Shut is unchanged. | In parallel the mouth's level is its oscillator's, so it fades in with the knob; at first it sat 7 dB under the wah and was barely there, so the wah steps back and the two now sit level. |
| Lo-Fi | The shared tape: drive +4 dB, hysteresis +0.2, wow 0.35, flutter 0.4, the highs gone above 5.5 kHz, before the crush (8 bits, hold 5). EQ high cut −8 dB (was −15: the tape takes the highs). Noise and the boxy EQ as v1. | |
| Solo ↔ Crowd | Crowd adds drift (6 u cents) to its random pitch per note. | Players wander while they hold a note. |
| Others | Lean ↔ Beefy, Pluck ↔ Bloom, Note ↔ Chord, Polite ↔ Farty, Stiff ↔ Slinky, Bounce, Pump, Wide, Minor: unchanged (Farty's growl now runs in the dirt stage). | Nothing in the engine clearly improved them. `bonsai` (bass harmonics for small speakers) is the candidate for Beefy if Chris wants it. |

**Shared and staged.** One `tape` machine serves Gritty, Wonky and Lo-Fi (drive and wow add up,
the lowest high cut wins), right after the saturation. The knobs' own effects now run in stages,
whichever knob added them: dirt (chow, growl, fold, crush), movement (chorus, ensemble, rotary),
shimmer (freqshift), polish (exciter); Filthy's and Lo-Fi's crushes merge as the choruses do.

**Heavy effects budgeted.** Of tape, rotary, spring and granular at most two run: when tape and
rotary both run and Drenched asks for its spring, the spring gives way to the room reverb (half its
mix added there). `test_combinations_stay_inside_the_engine` checks full tilt, that case and 60
random settings on every body.

**Engine limits at full tilt** (every knob at full, every switch on): 15 oscillators (v1 13), 13
merged rows (v1 16), 5 LFOs, 18 effects (v1 15). Partials: glass 5 + bell 10 + ting 2 of the 64 a
patch may have.

**CPU** (native render time over audio time, best of three, a held four-note chord, this machine):

| Setting | v1 | v2 |
| --- | --- | --- |
| Base | 2.9% | 2.8% |
| Full tilt (mono and the arpeggiator, as every knob at full plays) | 7.7% | 9.7% |
| Full tilt with Slinky and Bounce off (four voices, unison 7) | 25.7% | 25.0% |
| Gritty + Swirl + Drenched 0.45 (tape, rotary; the spring yields) | 4.9% | 4.6% |
| Glassy 1 | 4.7% | 3.8% |

Effects run once per patch, not per voice, so v2's heavier effects cost little next to v1's
per-voice oscillators; the modal banks are one per voice (unison doesn't copy them).

**Also changed.** `AKFlavor.fingerprint` rounds numbers to 1e-9 before hashing: a .tres keeps 16
digits, so a value such as the spring's 0.385714285714285**73** came back as ...**8** and a
just-saved patch read as "edited since". Full tilt is very quiet on average (about −29 LUFS
against the base's −15: the stacked tape, dirt and rotary squash it); with the offset gone Save's
levelling now raises it into the window, which v1's offset-pinned peak prevented
(`test_level_brings_full_tilt_into_the_window`).

**Listening set** (outside the repo): `/home/claude/out/flavor2/knobs/<control>_v1.wav` and
`_v2.wav` (each as `flavor_listen.gd` plays it: base, half, full, base, half down, full down, or
the add knob's quarters; switches off then on) and `/home/claude/out/flavor2/sounds/` (a funky
bass, a pad, something eerie, a gritty lead, wooden keys with Lo-Fi; v1 and v2, each levelled as
Save does).

## Built: step 3, the bodies

The plan's list, all eleven: analogue, plucked string, struck bar, bell, bowed ensemble, reed,
pipe, voice, organ, electric piano and texture. They are written in `flavor.gd` (`_pluck` ...
`_texture`), drawing on the GM bank's family models (`midi/general_midi.gd`) but each cut down to
**at most three oscillators**: at full tilt the knobs add thirteen and a patch holds sixteen
(`test_bodies_and_their_knob_maps` holds every body to three). Strings use struck `partials`, not
the note-tuned comb the GM guitars use: every filtered oscillator passes the comb, so the
sustained oscillators knobs add (Beefy's square, Sparkly's saws, Quack's mouth) would ring it up
by as much as 1 / (1 − feedback).

**What every body shares.** A body is the analogue's state with its own changes (`_with`): the
ladder filter (the knobs move its cutoff, resonance and drive), rows 0 .. 2 (env2, key and
velocity to the cutoff), the amp envelope as the body's natural envelope (so oscillators the
knobs add are plucked, struck or swelled with it), and the effects chain. Body envelopes come
first in `envelopes` (env4, env5); Farty's sag envelope takes the next number. A body LFO is lfo4
(free since step 2).

**The knob map, extended.** A map entry may now be a path (the amount added), `{path, scale}`, or
`{path, scale, oct}` (the setting multiplied by 2^(amount × scale)), or a list of them. New
handles: `strike` (the attack's hardness, for Soft ↔ Struck in step 4) and `grain` (the texture
body's grains, for Smooth ↔ Grainy). Also new: `noise`, the body's own noise oscillator, which
Gritty's roughness, Lo-Fi's hiss (and step 4's Struck click) share instead of each adding one;
`grains`, the texture body's cloud; `velocity_sens`; and `makeup`, dB at a knob's end where a knob
takes far more from this body than from the analogue (Lean on bodies whose weight is all in the
fundamental: Lean −1 measured −10 to −14 LU on pluck, bar, bell, pipe, piano against the
analogue's −2.4; Bloom on decaying bodies, whose modes have rung out before the slow attack
arrives).

| Body | Oscillators | tone (brighter) | sub | strike | Other |
| --- | --- | --- | --- | --- | --- |
| Analogue | morph 0.55, sine sub | morph position | sub level | – | unison 2 |
| Plucked string | 16 harmonic partials (decay 1.6 s, damping 0.8, stretch 0.0002, hardness 0.7), a pick's noise burst (env4, 12 ms), a sub | partials hardness × 0.9 | sub level | hardness × 0.3, pick × 0.2 | amp env the string's decay (1.8 s); chord notes 8 partials |
| Struck bar | `modal` wood (1 : 3.92 : 9.24), the upper modes as a second bank on velocity, a sub | hardness × 0.9 | sub level | upper bank × 0.3, hardness × 0.25 | amp decay 1.2 s |
| Bell | `modal` bell (decay 4 s, hardness 0.75), a `metal` clang two octaves up (0.5 s) | hardness × 0.9 | – | clang × 0.25 | amp decay 5 s, release 2.5 s |
| Bowed ensemble | morph 0.68 stacked 3 (14 cents), the octave above, bow noise | position × 0.6 | – | bow noise × 0.06 | unison 2, attack 0.18 s, lfo4 vibrato, a 1.5 kHz body |
| Reed | pulse 0.4, breath | narrower width (× −0.4): hollow to nasal | – | breath × 0.05 | resonant ladder 1.5 kHz, saturation, a 1.1 kHz body, lfo4 vibrato |
| Pipe | morph 0.15 (sine to triangle), breath, the overblown octave | position × 0.6 | – | the chiff row (env4 into the breath) × 0.4 | lfo4 vibrato in pitch and level |
| Voice | the `vowel` wavetable at 0.7 ("oh") stacked 3, breath | vowel position × −1: toward "ee"/"eh"; rounder toward "oo" | – | breath × 0.04 | unison 2, lfo4 vibrato |
| Organ | partials 16', 8', 5 1/3', 4'; a 2 2/3' percussion on env4; upper drawbars (2', 1 3/5' ...) | upper drawbars' level × 0.5 | – | percussion × 0.35 | no velocity, scanner chorus, tube saturation |
| Electric piano | an FM pair (modulator on env4: bark mellowing), a tine ping (ratio 14, env5, on velocity) | FM index × 3 | – | ping × 0.12 | velocity deepens the bark |
| Texture | `grains` of saw (45/s, 90 ms, jitter 0.6, spray 0.12, pan 0.7), a soft morph tone | the morph's position | morph level × 0.5 | – | attack 0.3 s; grain: grain length (oct × −1.5), jitter × 0.3 |

Each body's base is levelled to the analogue's on the reference notes (all within 0.5 LU;
`test_every_body_is_levelled_and_every_control_moves_it` holds 1 LU and checks every knob end
and switch changes every body). Tuned by measurement (loudness, single-note spectrograms of
each body, decay and attack times); **waiting for Chris's ears**.

Also in step 3: Glassy's glass and bell now share one `modal` bank (the two materials' modes
side by side, scaled as two oscillators would be: sample-identical), freeing an oscillator;
Gritty's noise and Lo-Fi's hiss are one oscillator; Bounce shortens a slow body's attack to
0.02 s (sixteenths on bowed, voice or texture otherwise never reached their level: −7 to −12
LU); `fingerprint` rounds packed arrays too (a merged bank's modes came back from a .tres a
digit off and read as edited).

**Engine limits at full tilt** (all knobs and switches): 12 to 14 oscillators, 13 or 14 rows,
5 LFOs; partials and modes at most 57 of 64 (the plucked string, whose chord notes therefore
carry 8 partials, not 16). Checked for every body on full tilt, the tape-rotary-spring case
and 60 random settings.

**CPU after step 3** (native, held four-note chord, best of three; this machine read the
analogue 20% higher than when step 2 was measured):

| Body | Base | Full tilt | Full tilt, Slinky and Bounce off |
| --- | --- | --- | --- |
| Analogue | 2.4% | 9.2% | 30.0% |
| Plucked string | 2.7% | 7.8% | 23.6% |
| Struck bar | 2.1% | 8.6% | 17.1% |
| Bell | 2.1% | 6.8% | 18.5% |
| Bowed ensemble | 3.7% | 15.9% | 37.9% |
| Reed | 2.1% | 7.7% | 24.3% |
| Pipe | 3.3% | 9.6% | 25.5% |
| Voice | 4.6% | 14.8% | 47.6% (before its chord notes lost their stack) |
| Organ | 2.9% | 7.5% | 24.3% |
| Electric piano | 3.8% | 11.8% | 37.2% |
| Texture | 3.0% | 9.1% | 23.1% |

## Built: step 4, the four new knobs

Eighteen knobs and five switches, as decided. On the page the three new two-way knobs sit
beside their relatives in the top row (Smooth ↔ Grainy after Silky ↔ Gritty, Soft ↔ Struck
before Pluck ↔ Bloom, Hum ↔ Sing before Shut ↔ Quack) and Calm ↔ Haunted after Steady ↔ Wonky
in the add row (screenshot: `/home/claude/out/flavor3/flavor_page.png`). Values in `flavor.gd`,
pinned in `test_new_knobs`; tuned by measurement, **waiting for Chris's ears**.

| Knob | Ingredients (u: how far up, d: how far down) | Why |
| --- | --- | --- |
| Hum ↔ Sing | Both ways: the shared **mouth** (Quack's: a formant filter in filter 2, parallel, tenor, Q 1.2, parked at 0.85 "oo", a saw through it) at 0.85 u / 0.8 d while the body steps back to 1 − 0.5 of its level. Sing: the vowel moves 0.85 u toward "ah" (0), breath noise through the mouth (0.1 u), Q +0.3 u, a delayed vibrato (lfo1, shared with Solo; 0.12 u semitones), highs +2 u dB. Hum: the vowel past "oo" (+0.3 d), the tract 3 d semitones bigger and blurrier (Q −0.4 d), the cutoff 1.5 d octaves down, highs −6 d dB, mids +2 d. Gain +4 u, +2.5 d dB. | One mouth for Quack and Sing, so the two add up (Quack's envelope still throws the vowel). The mouth's narrow formants and the body stepping back lost 3.5–5 LU at full Sing on every body until made up. |
| Soft ↔ Struck | Both ways: the body's `strike` handle (mallet hardness, pick or ping level, organ percussion, pipe chiff ...). Soft: amp attack +0.06 d s, env2 attack +0.12 d s, velocity-to-cutoff −0.3 d, cutoff −0.4 d octaves, highs −2 d dB. Struck: amp and env2 attacks × (1 − u); env3 (0 attack, 8 + 15 u ms decay) to amp (+0.8 u), cutoff (+3 u octaves), pitch (+0.7 u semitones: a blip down onto the note) and the shared noise's level (+0.6 u: a click); velocity-to-cutoff +0.4 u. | Struck is a transient, not a new oscillator: the patch has no room for one at full tilt, and env3 was free. The click is down 30 dB within 30 ms. Loudness moves under 1.5 LU either way; the transient peaks 2–8 dB over the ceiling before the limiter (full Struck), which the limiter holds: the snap. |
| Smooth ↔ Grainy | Both ways: the body's `grain` handle (the texture body's grain length and jitter). Smooth: tone −0.12 d, resonance −0.1 d, ladder drive −0.2 d, saturation mix −0.3 d, unison detune −4 d cents, the shared noise × (1 − 0.8 d), highs −1.5 d dB. Grainy, to 0.6: a **grains** oscillator (the body's `grain_source`, saw; 12 → 52 grains/s, 70 → 25 ms, jitter 0.8, spray 0.15 + 0.35 u semitones, pan 0.8, percussive window) at 0.55, the body stepping back to 1 − 0.35; on the texture body its own cloud turns percussive past 0.5 instead. From 0.5: the shared **granular** processor (Clouds): size −0.35, texture −0.25 (hard windows), density +0.15, pitch +12, pan +0.3, mix 0.45 at full. Gain +1.5 dB. | "Crackle, then a cloud, then shimmer." The grains oscillator is cheap (one bank per voice); the processor is the heavy part and only comes in on the top half. |
| Calm ↔ Haunted | A slow drift (10 u cents at 0.15 Hz, adding to Wonky's), a smooth random wobble (lfo6, 0.35 Hz) on pitch (0.2 u semitones) and level (−0.2 u); to 0.5, ghost echoes: a `freqshift` (−2.5 Hz, the right side the other way, 260 ms, feedback 0.55, mix 0.35); from 0.35, the shared granular processor: size +0.35, texture +0.35 (the diffuser smears), pitch −12, read from further back (+0.3), recycle +0.35, its reverb +0.4, mix 0.45 at full. A far, dark room: reverb mix +0.25 u, room +0.3 u, damp +0.3 u, highs −3 u dB. Gain +3.5 u dB. | The low end's name: Calm. Clouds' `freeze` stops recording, so frozen from the note's start it would play an empty buffer: long recycled grains read from far back give the frozen smear instead. Grainy's and Haunted's settings add up on the one processor (both full: pitch 0, mix 0.8). |

**Budget.** Granular joins the heavy effects: of tape, rotary, granular and spring at most two
run, in that order of priority; granular or spring giving way hands half its mix to the room.
At full tilt (tape and rotary) the granular processor yields; Grainy's grain cloud and Haunted's
ghosts and room stay.

**Randomise.** Still kept the body at this step (it picks one since: see "Built: Randomise picks a body"). Each body names the knobs that suit it (`likes`: Struck
on the string and bar, Haunted on the bell, voice and texture, Hum ↔ Sing on the reed, pipe and
voice, Swirl on the organ and piano ...); each of the three or four far pushes picks one of them
half the time. Seeded as before. Mutate is unchanged (it moves every knob, new ones included).

**Engine limits at full tilt** (every knob and switch, on every body): 14 to 16 oscillators,
20 to 23 rows (at least 9 left for the macros; `test_combinations_stay_inside_the_engine` keeps
8 free), 6 LFOs (lfo6 Haunted), at most 5 envelopes, 19 effects.

**CPU after step 4** (native, held four-note chord, best of three; this machine is noisy, ±20%):

| Body | Base | Full tilt | Full tilt, Slinky and Bounce off | Same, Swirl off (granular runs) |
| --- | --- | --- | --- | --- |
| Analogue | 2.9% | 10.1% | 24.6% | 24.1% |
| Plucked string | 2.4% | 7.5% | 19.0% | 18.6% |
| Struck bar | 2.6% | 8.5% | 19.7% | 17.8% |
| Bell | 2.0% | 6.8% | 17.1% | 19.4% |
| Bowed ensemble | 4.3% | 9.4% | 30.0% | 29.0% |
| Reed | 2.0% | 7.9% | 24.6% | 25.3% |
| Pipe | 3.2% | 10.7% | 28.2% | 33.1% |
| Voice | 4.5% | 9.6% | 27.5% | 27.8% |
| Organ | 3.0% | 8.3% | 22.1% | 21.1% |
| Electric piano | 4.1% | 11.0% | 31.0% | 32.7% |
| Texture | 2.5% | 9.6% | 23.6% | 20.2% |

## Built: step 5, macros on saved sounds

**What a macro is.** A knob turned on from where the sound has it, carried by matrix rows from
`macro1` or `macro2`: at 0 the patch is exactly the sound as saved (the rows add nothing:
`test_macros_on_save` compares samples), at 1 it is near the knob's new position.
`AKFlavor.macros_for(settings)` picks them, `AKFlavor.add_macros(patch)` writes them; the Flavor
page's **Save** and **Open in Synth** give the copy its macros (the page's own patch stays
without, so turning a knob never fights a macro), and Save's message names them.

**Which two.** The knobs furthest from rest come first (the plan's "two most expressive moves"),
then the knobs the body likes, then Murky ↔ Sparkly, Dry ↔ Drenched, Shut ↔ Quack, Woody ↔ Glassy
and Silky ↔ Gritty, so even the base sound gets two. Knobs rows can barely follow (Pluck ↔ Bloom
and Stiff ↔ Slinky change envelope times and glide, Solo ↔ Crowd the voice count, Steady ↔ Wonky
the drift: none of them reachable from the matrix on these envelopes) go last. Rather than "the
furthest knob and its partner" each macro is its own knob, which reads better in a game ("Sing",
"Haunted" beside each other).

**Which way.** Toward the knob's end in the direction it is turned ("Glassy"); when it is
already past 0.85, back toward rest instead ("Less Glassy"); a two-way knob at rest tries either
end. A row can't add an oscillator, an effect or an LFO, so the move stops where the patch would
be built differently: from the end back toward the current position in 0.05 steps until the
make-up matches (at least 0.15 of travel, or the other way, or the next knob). Glassy from 0.3
reaches 1.0; Drenched from 0.4 stops at 0.6, where Galactic would join.

**The rows**, most telling first: each oscillator's level, pitch, morph position, pulse width and
FM depth; the cutoff and resonance (in octaves); the mouth's vowel; the voice gain (as `amp`);
every row the knob changes, as the difference through `via = macroN`; the LFOs' rates; and every
effect setting the matrix can move (`_FX_ROWS`, from docs/synth.md's table; log settings in
octaves; `mix`, or `dry` and `wet` where an effect has them). Not reachable: envelope times on
ADSR envelopes, unison and detune, drift, modal and partials settings (hardness, decay). The two
macros share the rows the patch has left (32 in all; the first takes at most half): a full-tilt
sound leaves 9 to 12. Measured: macro 1 lands within 0.1–1 LU and close in brightness to a fresh
build at the target on Glassy, Murky, Sing, Haunted and Gritty moves; partly for knobs that also
change envelopes (Bloom reaches its filter move, not its slower attack).

**Names** go in the patch's metadata, `AKPatch.MACRO_NAMES_META` (`AKPatch.macro_names`,
`set_macro_names`), for any patch: the Synth page's Macros panel shows them in place of
"Macro 1" (screenshot `/home/claude/out/flavor3/synth_macros.png`). The moves (knob, from, to,
name) are kept in the Flavor metadata as `macros`; levelling again keeps them.

**Also in this step: offsets.** Rendering the demo sounds found an electric piano under Haunted
and Drenched pinned at the limiter by a constant offset two thirds of full scale: an FM pair at
one pitch has a DC term once drift moves its two oscillators apart in phase, and the delay,
spring and reverb loops build it up. The piano and the reed (a narrow pulse) now take offsets
off before the effects (`dc_block`), and a patch with tape, a frequency shifter or the granular
processor takes them off again ahead of the echoes (tape hysteresis and shifted echoes left
0.03–0.15 too, analogue included, since step 2). `test_no_offset_builds_up`; a scan of every
body on 20 settings now finds at most 0.007.

## Built: Randomise picks a body

`AKFlavor.randomise(seed)` draws the body first from the seeded generator (always, so
`randomise(seed, body)` pins the body and leaves the knobs exactly as the seed draws them), then the
knobs as before: most near rest, three or four pushed far, half of those toward the knobs the
body likes. Same seed, same sound, body included. Mutate and Reset keep the body. The page's
message names the body Randomise picked and the drop-down follows; the tooltips say so.

The new draws turned up a combination over the engine's sixteen oscillators (Silky's two sheen
tones, Sparkly's three, Sing's mouth and breath, Grainy's cloud and a full chord on the electric
piano: 17). Note ↔ Chord's added notes now take only the oscillators left, keeping one for the
shared noise that later controls may add: the third gives way first, then the fifth.
`test_combinations_stay_inside_the_engine` also checks the worst case (every knob up, Silky in
place of Gritty) on every body.

## Built: step 5, the creative library and Promote

**The library: two folders, listed as one** (Chris, 2026-11-29: promoted sounds go to a project
folder, not the addon). The kit's seed sounds ship in `addons/audio_kit/patches/creative/`
(`AKPatchLibrary.CREATIVE_DIR`); Promote writes into the project's `res://audio/patches/creative/`
(`CREATIVE_PROJECT_DIR`; on the page `creative_dir`, which is `creative/` inside the patch folder
Save writes to and follows `set_save_dir`), made if missing, so an addon update never touches a
user's sounds. One `.tres` per sound, named in Title Case ("Cave Dweller.tres"; the file name is
the display name, as for converted patches copied into a project). Both are the source and bank
`creative`; origin tells them apart (`default` the kit's, `created` yours), and the library
browser's details say "creative library, shipped with the kit" or "in your project" (which also
stops the source and bank both reading "creative"; any entry whose bank equals its source now
shows it once). **A name in both is the project's:** `AKPatchLibrary.load_all` drops the kit's
entry and `AKPatchLibrary.creative_paths(project_dir)` (the project's files, then the kit's whose
names the project lacks) feeds every menu: the Synth page's library browser (Filters → Source →
creative; tags searchable), the song-lane menus, the Loops, Sequencer and Pseudo-Speech instrument
menus ("· creative") and the Flavor page's saved-sounds menu (under a "Creative library"
separator; yours marked "(yours)"), so a creative sound reopens with its knobs. Deleting your
copy brings the kit's back. The library browser also offers **Open in Flavor** on any patch made
on the Flavor page (`flavor_requested`; the plugin switches tabs).

**Promote.** **Promote…** sits in the Flavor page's toolbar after Save. Its dialog suggests the
library name (`AKFlavorLab.library_name`: Title Case words, "cave_dweller" → "Cave Dweller") and
a category from the body (`BODY_CATEGORY`: analogue lead, pluck pluck, mallet perc, bell bell,
bowed strings, reed and pipe woodwind, voice voice, organ organ, epiano keys, texture pad); both
can be changed. `promote(title, category, overwrite)` then does what Save does (settle, level,
copy, two macros with their names) into `creative_dir`, with library metadata `{source:
"creative", bank: "creative", made_with: "flavor", body, tags, author, derived_from}`. Tags are the
body and every knob end the sound leans toward (0.3 or further) and the switches that are on
("voice, hum, haunted, drenched, lo-fi"). `derived_from` is the saved sound's library ID when the
page's sound is a saved file unchanged (saved or opened, no control moved since). An existing
name in the project folder is replaced only with `overwrite`: the dialog warns and its button
reads **Replace**; a replaced file keeps its UID, so its library ID (stars, tags) survives. A
name only the kit has is allowed, with a warning that yours will be listed in its place.
`promoted(path)` lets the plugin refresh the Synth page's library.

**The seed set:** the eight demo sounds from the step 3–5 listening round, written by
`addons/audio_kit/tools/make_creative_seed.gd` through `promote` with `creative_dir` pointed at
the kit's folder (so exactly as Promote writes them, but never into the project). Re-run it after tuning: `test_creative_seed_library` fails ("run make_creative_seed.gd")
once a seed sound no longer matches what its knobs build.

| Sound | Body | Settings | Category | Level | Macros |
| --- | --- | --- | --- | --- | --- |
| Cave Dweller | voice | Hum 0.8, Haunted 0.7, Murky 0.5, Drenched 0.6, Beefy 0.4, Wonky 0.2 | voice | −3.9 dB | Hum, Haunted |
| Haunted Choir | voice | Sing 0.8, Haunted 0.8, Crowd 0.6, Bloom 0.5, Drenched 0.5 | voice | 0 | Sing, Haunted |
| Struck Glass Marimba | mallet | Struck 0.8, Glassy 0.7, Sparkly 0.3, Drenched 0.3 | perc | 0 | Struck, Glassy |
| Grainy Wind | pipe | Grainy 0.85, Haunted 0.3, Bloom 0.6, Sparkly 0.2, Drenched 0.6, Swirl 0.3 | fx | +1.3 dB | Grainy, Less Drenched |
| Soft Pipe | pipe | Soft 0.8, Smooth 0.7, Sing 0.3, Drenched 0.4, Solo 0.6 | woodwind | 0 | Soft, Smooth |
| Funk String | pluck | Quack 0.8, Struck 0.6, Gritty 0.4, Beefy 0.3, Slinky 0.1 | pluck | 0 | Quack, Struck |
| Ghost Piano | epiano | Haunted 0.6, Swirl 0.35, Murky 0.3, Drenched 0.5, Wonky 0.3 | keys | 0 | Haunted, Less Drenched |
| Drowned Bell | bell | Haunted 0.5, Beefy 0.3, Drenched 0.7, Murky 0.4 | bell | 0 | Haunted, Murky |

Screenshots: `/home/claude/out/flavor4/` (the library filtered to creative, the Promote dialog,
the page's menu with the creative library), and in the docs (`flavor_creative.png`,
`flavor_promote.png`).

## Built: step 6, docs, tutorial, tests

- `docs/flavor.md` rewritten for v2: the knobs and switches in one table, shared parts, stages
  and the budget, the bodies (what "brighter" moves on each), Randomise / Mutate / Reset, macros,
  the creative library and Promote, code.
- Tutorial 8 (`docs/tutorials/index.md`): a body step, Randomise picking a body, macros on Save,
  a Promote step with the library browser, macros from game code; "Behind the knobs" rewritten
  for v2 (the base, a bodies table with knob maps, every knob's recipe on the Analogue, the
  switches, overlaps and the full-tilt limits); the "still describes v1" note is gone. Every
  Flavor screenshot was retaken on v2 in the same numbered style (the page at 1320 px wide: the
  toolbar no longer fits 1180), plus three new ones.
- README, `docs/sound_lab.md`, `docs/library.md`, `docs/synth.md` and `docs/HANDOFF.md`: knob
  counts, bodies, the creative library, Promote, Open in Flavor.
- Tests: `test_randomise_and_mutate` (Randomise picks every body over 120 seeds, pins a body
  without changing the knobs, Mutate keeps the body), `test_body_choice` and
  `test_undo_reset_randomise_mutate` on the page, `test_promote_to_the_creative_library`,
  `test_creative_seed_library` (every seed sound present, a Flavor sound, not stale, two named
  macros, listed under the creative source, Open in Flavor),
  `test_promote_lands_in_the_project_and_the_library` (Promote writes the project folder and
  leaves the kit's alone; yours and the seeds listed together in `creative_paths`, the page's
  menu and the browser; a shared name shows yours only), and the oscillator worst case in
  `test_combinations_stay_inside_the_engine`.

## To tune by ear

Everything since step 2 was tuned by measurement only. Listening sets: `/home/claude/out/flavor2/`
(step 2), `/home/claude/out/flavor3/` (bodies, new knobs, demo sounds). After any retune, run
`make_creative_seed.gd` so the creative library matches.

**Bodies (step 3)**
- Which bodies are not recognisable as what they're named? (`flavor3/bodies/`.)
- The plucked string is struck partials, not a Karplus-Strong comb (the comb would ring up the
  oscillators knobs add). Is it string enough?

**The new knobs (step 4)**
- Which knob ends need another round? (`flavor3/knobs/`.)
- Struck is a transient on env3 (no attack sample layer: no oscillator left at full tilt). Hard
  enough? It peaks over the ceiling and the limiter takes the snap.
- Haunted's low end is labelled "Calm". Keep the name?

**Macros (step 5)**
- Macros are each one knob, not "the furthest knob and its partner". Keep one knob per macro, or
  pair them?
- Bloom, Slinky, Crowd and Wonky only make macros when nothing else will (rows can't reach ADSR
  envelope times, glide, voices or drift); Bloom's macro reaches its filter move but not its
  slower attack. Should Flavor's ADSRs become stages envelopes so a macro can reach their times
  (`envN.time` rows)?

**Step 2, re-listen after the offset (DC) fix of step 5**
- Tape (Gritty, Wonky, Lo-Fi) and Sparkly's frequency-shifted echo left offsets of 0.03–0.15
  before the fix; the knobs were approved with those in. Re-listen to Gritty, Wonky, Lo-Fi and
  Sparkly now that they're gone.
- Step 2's own questions, still open:
  - Every step 2 value is by measurement: which knobs need another round by ear?
  - Glassy at full rings a bell under the glass, and the rings overlap across fast bass notes
    (their decays are their own, not the amp envelope's alone). Keep, shorten, or tie them to
    the release?
  - Silky's exciter is faint by design. Stronger (which brightens Silky), or drop it?
  - Swirl's top: rotary speed 0.85 (near tremolo). Should the rotor instead spin up during each
    held note (an envelope on its speed), which "accelerating" might have meant?
  - The spring (and now the granular processor) giving way when tape and rotary run is silent to
    the user; is that acceptable, or should the page say so?
  - Beefy with `bonsai`?

**Randomise and the creative library (this round)**
- Randomise now picks any of the eleven bodies with equal odds. Weight them (more analogue?), or
  keep a "keep body" option after all?
- The seed sounds' names and categories (Grainy Wind as fx, Struck Glass Marimba as perc): keep?
- A promoted sound with a seed's name hides the seed everywhere (decided as "project wins"). Should
  the browser instead show both, marked?
- Note ↔ Chord dropping its third on the busiest settings is silent; acceptable?

## Order of work

1. Body plumbing with the v1 base as the only body (no sound change). **Done.**
2. Rebuild the existing knobs on the new engine (table 1), tuned by ear in rounds with Chris. **Done** (approved for now).
3. Add bodies as the GM family models land. **Done** (waiting for ears).
4. The four new knobs (table 3). **Done** (waiting for ears).
5. Macros on save, the creative library and Promote. **Done** (waiting for ears).
6. Docs, tutorial, tests. **Done.**
7. Tuning by ear: "To tune by ear" above.
