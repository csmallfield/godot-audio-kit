# GM v2: family by family

Goal: go through the GM bank one family at a time and make each one as good as GAK's engine allows (or a small engine change allows). For each family:
1. **Research**: which synth, module or modelled instrument has the best version, and why.
2. **Local library**: do we already hold those good versions (samples or patch data) to measure against?
3. **Strategy**: how to make one excellent program, then apply that to the rest of the family.

Then build, listen, fix and commit, one family at a time, as in `gm-bank.md`.

**The rule from `gm-bank.md` still applies:** the bank ships under Apache-2.0, so it holds original sounds only. The local library (Open Samples, the converted DX7, Synth1 and other patches) is used as a **reference to measure against**: decay times, partial levels, inharmonicity, spectra and velocity response. Nothing is copied into the bank: no samples and no patch parameters. Measurements are facts about an instrument; a patch is someone's work.

**Prefix**: the bank is to be marked as the GAK GM library (format to be decided; see the end).

**Volume balance, every family.** Chris hears big level jumps between some programs. The bank now sets each program from one note (C4, velocity 1, peak −6 dBFS) plus a `BALANCE_DB` trim from a role phrase, which misses how loud a program is elsewhere on the keyboard, at softer velocities and in chords. So each family also gets:
- a **loudness map**: short-term loudness (LUFS, K-weighted) at C2, C3, C4, C5 and C6 (the program's playable range) and velocities 0.3, 0.6 and 1.0, single notes and a four-note chord, built into the measuring script;
- trims so the map's middle (C4, velocity 0.6) sits at one target for the whole bank, and `key_levels` and the velocity curve flatten the map within about ±3 LU across the range;
- a check against the families already done (the piano family is the anchor), by rendering a GM file with several of them together;
- the programs Chris names as jumping out, fixed first.

---

## 1. Piano (programs 0–7)

### Research: who does it best, and why

| Program | Best in class | Why |
| --- | --- | --- |
| 0–3 acoustic | **Pianoteq** (Modartt), a physical model rather than samples; among GM modules, the Roland SC-88 Pro and Yamaha MU-series pianos are the ones people remember, but they are samples | Pianoteq models the hammer and string together (the hammer's force depends on the string's motion, so velocity changes the *spectrum*, not just the level), strings coupled in a unison (beating, double decay), and the soundboard. It exposes hammer hardness, string length, soundboard impedance and Q, resonances and "blooming". Samples can't change hammer hardness or retune strings. In the literature, digital waveguides are the usual piano string model, with soundboard coupling shifting each string mode's frequency and decay. |
| 4 Electric Piano 1 (Rhodes-style) | **AAS Lounge Lizard**, Arturia Stage-73, Logic's Vintage Electric Piano | Lounge Lizard models the hammer, the fork (the tine with its tonebar), the damper and the pickup, built on measurements of real instruments. Most of the Rhodes sound is the pickup: the tine swings close to a magnet, and its output is a non-linear function of where the tine sits relative to the pickup (the "bark" when struck hard). The magnet also damps the tine. |
| 5 Electric Piano 2 (DX-style) | **Yamaha DX7 E.PIANO 1** (the ROM 1A patch); GM modules took this sound for program 5 | Two FM stacks: a low-index body and a high-ratio tine ping. Velocity drives the modulation index, so hard notes bark and soft notes are pure. Fast keyboard rate scaling (high notes decay sooner) and a chorus. |
| 2 Electric Grand (CP-70/80) | The Yamaha CP-70 itself, and the DX7 E.GRAND patches | Short, stiff strings (strong inharmonicity), piezo pickups under the bridge, no soundboard: a hard, bright attack and a short, honky body. Usually played through a chorus. |
| 6 Harpsichord | **Pianoteq's historical harpsichords**, Arturia/other modelled harpsichords | A plucked string (a quill pulls it and lets go: a sharp, bright start whose brightness depends on where along the string it's plucked), a soundboard ringing for a long time, the jack falling back when the key is let go. |
| 7 Clavinet | **Arturia Clavinet V**, a physical model | It models the string hitting a metal plate (the tangent stays on the string while the key is down), the yarn damping the string when the key is let go, the mute slider (changes sustain and brightness), and the two pickups and their switch (neck/bridge and phase). |

### Local library: what we hold

| Reference | What it is | Good for |
| --- | --- | --- |
| **Open Samples: Yamaha Grand Piano** (`D:\12_library\gak\processed\pianos\yamaha-grand-piano`) | 84 samples, 14 keys from A1 to A8 (every 6 semitones), 6 velocity layers, 3–5 s each, 44.1 kHz stereo; permissive licence | The main target for 0 and 1: each key's inharmonicity (B), the partial levels at each velocity (hammer hardness), each partial's decay (the two-stage decay), the strike noise |
| **Open Samples: Archive Lo-Fi Piano** | A sampled piano, lo-fi character | A reference for 3 (honky-tonk: an upright's body) |
| **Open Samples: Wurlitzer 200A** | Multisampled reed electric piano | Not a GM program on its own; a check for the pickup and drive behaviour shared with 4 |
| **DX7 ROM** (converted, plays in GAK's FM engine): E.PIANO 1–4, E.GRAND 1–2, PIANO 1–5, HARPSICH 1–3, CLAV 1–3, FUNK CLAV, PERC CLAV | Yamaha's factory patches | Rendered in GAK, they're reference *recordings* for 5 (and 2): velocity vs. brightness, the decay across the keyboard. Their parameters aren't copied. |
| Converted pianos with the closest conversions (spectral error under 0.7 dB): OB-Xf "Obie Grand", "Obie Rhodes", "Obie Wurlie" (bstageboss), "Rubber Clav", harpsichords in the KVR bank | Subtractive takes | Examples of how a subtractive synth fakes them; useful ideas, nothing better than a modelled reference |
| Korg M3R patches | Patch data only: the sounds live in the M3R's ROM, which we don't have | Little use |

No Rhodes, CP-70, harpsichord or clavinet recordings: for those, the DX7 renders and the published physics will have to do.

### What the current pianos lack

Reading `_piano`, `_epiano`, `_harpsichord` and `_clavinet` (`general_midi.gd`) against the research:
- **One inharmonicity for the whole keyboard.** `stretch` (B) is a single value per oscillator. On a real grand B changes by about 100× across the keys: low in the middle bass, higher in the short treble strings and in the wound bass strings' top partials. This is the biggest reason a synth piano sounds "the same note transposed".
- **Velocity changes brightness through one low-pass**, not the shape of the spectrum. A harder hammer raises the upper partials more than the lower ones and shortens the contact time; a filter just tilts everything above a cutoff.
- **Each partial has one decay.** Real piano partials decay in two stages (fast, while the strings of a unison are in phase, then slow, once they drift out of phase), and the knee differs per partial. The current two-stage amp envelope applies one knee to all of them.
- **Beating between strings** is one detuned bank at a fixed 1.2 cents for the whole keyboard (bass notes have 1 string, the middle 2, the treble 3).
- **No resonance with the sustain pedal**: on a piano, lifting the dampers lets every string ring along (the "halo" of a pedalled chord). GAK's sustain pedal only holds notes.
- **Bass below C3 is a saw** filling in for missing partials: this is where it sounds most synthetic.
- **Electric pianos**: the Rhodes is FM tine and body with a saturator. There's no model of the pickup (the asymmetric, velocity-dependent bark comes from where the tine sits by the magnet).

### Strategy: one excellent acoustic grand, then the family

**Step A: a measuring tool (reused by every family).** A script (`tools/gm_ref/measure.py`, building on `tools/analyze` and `tools/sample_match`) that, given a recording of one note, finds:
- each partial's frequency, giving B by a least-squares fit of f_n = n f0 √(1 + B n²);
- each partial's level at the attack and its decay (both stages: the early rate, the late rate and the knee);
- the attack noise (what's left after removing the partials) and its spectrum;
- the spectral centroid over time.
It runs on the Yamaha samples (14 keys × 6 velocities), giving a table of targets per key and velocity, and on GAK's renders of the same notes, giving the error. A single score per program (like the converters' spectral error) makes changes comparable.

**Step B: engine additions** (small, each tested and documented):
1. **B that follows the key**: `stretch_key` points (key, B) on the `partials` oscillator, interpolated, like `key_levels`. Fitted to the Yamaha's measured B.
2. **Hardness from velocity**: let velocity move the partials' `hardness`/`rolloff` (a mod destination `oscN.hardness`), so a hard strike adds upper partials instead of opening a filter.
3. **Two-stage decay per partial**: `decay2_s` and `knee` on partials (the early decay, then the slow one), scaled per partial the way `damping` already is.
4. **Sympathetic resonance with the pedal**: when the sustain pedal is down, feed the voice mix into a bank of resonators tuned to the open strings (a few combs or a modal bank at the harmonics of the held notes). This could be an effect that listens to CC 64.

**Step C: build program 0 against the targets**: the strings' unison by key range (1, 2 or 3 banks, the detune and the beating rising up the keyboard), the bass made of partials (up to 32, two oscillators for 64), the hammer noise shaped from the measured residual, the soundboard. Measure, listen, repeat until the score stops improving and it sounds right.

**Step D: the rest of the family from the same model**:
- **1 Bright**: the same strings, harder hammers (higher hardness at the same velocity), less soundboard. It's what voicing a piano bright does.
- **2 Electric Grand**: the model with short-string B (about 4× program 0's), no soundboard, a piezo pickup's response (a peaky, bright EQ), a chorus; checked against the DX7 E.GRAND renders for decay and attack.
- **3 Honky-tonk**: the unison detuned 8–15 cents and uneven by key (an untuned upright drifts by different amounts note to note), an upright's smaller body; the Archive Lo-Fi piano as the reference.
- **4 Electric Piano 1**: a tine as a two-partial modal bank (the fundamental and the high tine mode), struck by a hammer, through a **pickup stage**: an asymmetric waveshaper whose bias (where the tine sits by the magnet) shapes the bark, driven harder by velocity; then the suitcase tremolo. A possible engine addition: a `pickup` effect (asymmetric polynomial with a bias parameter).
- **5 Electric Piano 2**: keep the FM model, measured against the DX7 E.PIANO 1 render: velocity → index curve, keyboard rate scaling, the chorus.
- **6 Harpsichord** and **7 Clavinet**: the comb string with a **pluck/strike position** (a comb notch: exciting with a short delayed copy subtracted removes the harmonics with a node there, which is what gives a quill or a tangent its tone); harpsichord with a long soundboard ring; clavinet with the two pickups (two position filters mixed, or out of phase), the mute slider on the mod wheel instead of the wah or alongside it.

**Done when**: each program's score against its reference is better than now, and Chris has listened. The measuring tool and the engine additions carry over to later families (mallets, guitars, harp, strings), which need the same things: B and decay per key, velocity as hardness, and resonance.

---

### Measurements (step A done)

`tools/gm_ref/measure.py` measures single notes (partials and B, each partial's level and early/late decay, spectral slope, centroids, peak and loudness); `tools/gm_ref/render_program.gd` renders a program at given keys and velocities. Run on the Yamaha's 84 samples and on program 0 rendered at the same keys and velocities (velocity = layer / 127). Self-check: it reads program 0's B as 0.000399–0.000402 (the patch has 0.0004).

The Yamaha samples are each normalised to −3.2 dBFS, so they say nothing about level against velocity: only about the spectrum. Above about A5 (key 81) the recordings are noisy and short, so partials there sit near the noise floor and B and decay readings are rough.

| | Yamaha grand | Program 0 now |
| --- | --- | --- |
| Inharmonicity B | 0.00005–0.00006 (A0–D#2), 0.00009 (A2), 0.00015 (D#3), 0.00025 (A3), 0.0005 (D#4), 0.0007 (A4), 0.0013 (D#5), 0.002 (A5), 0.004 (D#6), 0.008 (A6) | 0.0004 everywhere: 7× too stretched in the bass, up to 20× too little in the treble |
| Velocity → spectrum (slope over partials 1–16, soft → hard) | A2: −12.9 → −6.2 dB/oct; D#3: −12.3 → −5.9; A1: −7.6 → −2.5 | A2: −6.1 → −5.2; D#3: −4.3 → −3.8. Velocity is almost only level |
| Brightness across the keys (centroid at 50 ms, velocity 63) | 380–480 Hz in the bass, 640–800 Hz around C4–A4, 1.2–1.5 kHz at the top | 250–410 Hz in the bass (dull), 850–1100 Hz mid, 2.6–6.3 kHz at the top (far too bright: real treble notes are nearly a pure fundamental, slope −10 to −25 dB/oct against GAK's −1 to −5) |
| Tuning (stretched octaves) | about −6 cents at A0, 0 around A3–A4, +25 to +40 cents at the top | straight |
| Low partials' decay (1–3), dB/s early / late | A2 −10 / −3.9, A3 −14 / −6.3, D#4 −15 / −5.8 | A2 −7 / −5.4, A3 −14 / −6.2, D#4 −16 / −5.9: close; the two-stage amp envelope works |
| Upper partials' decay (4–8), early | −9 to −10 dB/s | −36 to −40 dB/s (`damping` too high: the tone goes dull right after the strike), and in the bass too weak to measure |
| Loudness across the keys (program 0, velocity 1) | (normalised) | −8 LUFS at A2 to −16 at A7: the treble 7–8 LU down |

### Engine changes the measurements call for

1. **Per-note partials**: a `partials` oscillator's ratios and levels computed at each note from its key and velocity, in GDScript and native: `stretch_keys` (points of key → B, interpolated), `tilt_keys` (key → spectral slope in dB/oct) and `tilt_velocity` (how far velocity lifts the slope, in dB/oct). Settles the first three rows.
2. **Stretched tuning**: `tune_keys` (key → cents) on the patch, the Railsback curve.

**Built** (branch `gm-v2`): `stretch_keys`, `tilt_keys` and `tilt_velocity` on `partials` and `modal` oscillators (`_Voice.partials_note` / `SynthVoice::partials_note`, at each note and mono retrigger), and the patch's `tune_keys` (added to the pitch each control step, following glides); documented in `docs/synth.md`; `test_partials_per_note_and_tuning` checks each and native against GDScript.

Added while building program 0: `tilt_velocity` also takes key points (velocity brightens the middle most: about 12 dB/oct there, 4 in the low bass, 2 at the top), `phase_spread` (scattered start phases: aligned partials made the bass peak 5-10 dB over C4 at the same loudness and clip). First built with Schroeder phases (π k(k − 1)/N, the lowest peak), which Chris heard as "springy, a muffled sound through a slinky" on low notes, worst on program 0 (32 partials), least on the electric grand (20): those phases sweep through each period, a chirp that nearly harmonic bass notes keep ringing. Now a fixed hash per partial number (crest at the bass's slope 7.2 dB, against 8.1 Schroeder and 13.3 aligned), the same phase for partial n in every bank, so the `phase_n` added for doubling banks went again.

**Measuring correction.** The first slope readings took each partial's peak in the first 0.3 s, which on the GAK side was the hammer's knock (twice the fundamental's level) and on the Yamaha side the strike noise. `measure.py` now reads partials at 60-100 ms; the Yamaha's slopes are steeper than first reported (A2: −18.2 soft, −7.3 hard dB/oct).

### Acoustic pianos (0-3): rebuilt

| | Before | Now |
| --- | --- | --- |
| Program 0 against the Yamaha (keys up to D#5, all velocities): mean slope error | 5.4 dB/oct | 1.1 dB/oct |
| Mean brightness (50 ms centroid) error, keys up to A6 | 0.56 octave | 0.34 octave (the top octave reads high: the recordings' treble is mostly noise and room) |
| B | 0.0004 everywhere | the measured curve; reads back within the measurement's scatter |
| Upper partials' early decay, A3–D#4 | −36 to −45 dB/s (against −10 to −19) | −14 to −17 |
| Loudness across the keys at velocity 0.66 (A0–C8) | 14 LU spread | 0: within ±1.5 LU; 1–3: within ±2.5 |
| C4 at velocity 0.66, programs 0–3 | (not matched) | −19.2, −20.7, −19.8, −20.4 LUFS |
| Full-velocity peak, bass | (clipped after the first rebuild) | −2 to −5 dBFS |
| CPU per voice | 0.8% | 1.1–1.25% (32 + 16 partials) |

Model (`_piano` in `general_midi.gd`): two banks of partials (32 and 16, flat rolloff) with the measured `stretch_keys`, `tilt_keys` and per-key `tilt_velocity`, scattered start phases, 0.3 cent apart (more apart made the upper partials' beating read as a fast decay); a faint saw below C3, brought by velocity; the low-pass only for the ringing darkening and the mod wheel; `tune_keys` (−8 cents at A0 to +32 at C8); key levels fitted to the loudness map. Bright: +2.5 dB/oct from the middle up (not the bass); electric grand: B × 4, 20 + 10 partials, its own key-level fit; honky-tonk: the banks 13 cents apart. Demos: `out/gm_v2/pianos/` (and `pianos_before/`). In the demo phrase the old pianos read 3-4 LU louder and the old honky-tonk peaked past +6 dBFS.

**The "springy" low notes, found by listening.** Scattered phases helped but didn't cure it. Rendering E1 with one suspect removed per file: aligned phases worst; no stretch, one string bank, or strings alone (no saw, hammer, effects) no better. So the partials themselves: all 32 following one smooth rule (one slope, one decay law, no gaps) sound like one rigid pulse, where the Yamaha's low partials are uneven (A1: 0, −13.6, −9, −7.8, −5.9, −14.7, −20, −16.7, −29 dB). Explicit lists for E1 with the hammer's strike-position notches (1/8.5) and a fixed ±4 dB level and ±40% decay irregularity: Chris picked both together as the nicest so far. Built: `strike_keys` (per note; only the notches above the first antinode, since the measured slope already holds the rise below it: applying all of it took the fundamental down 9-14 dB in the middle and top and the treble 13 LU down) and `level_jitter_db`, `decay_jitter` (at compile, a hash of the partial's number). The pianos strike at 1/8.5 in the bass to 1/16 at the top, jitter ±4 dB and ±40%; slope error against the Yamaha 1.47 dB/oct (the notches sit in the measured range). Then a brief buzz at the start of the low E1: the hammer knock (a 2.2 kHz click starting at once, broadband at any transposition) stood apart where the strings stop at 1.3 kHz; tracking the key closer didn't help (−41.7 against −41.2 dB above 1.5 kHz in the first 10 ms); the knock now falls 6 dB an octave under C4 (−49.4 dB, as without it). Chris: "these pianos are settled".

Dropped from the earlier list: a two-stage decay per partial (the low partials already match; the upper ones need less `damping`, a setting). Sympathetic resonance with the pedal stays a later listening item: these samples have no pedal to measure.

### Programs 4-7: measurements

`render_program.gd` now also renders a patch file (as program 999), so the converted DX7 patches in the library folder render as references: E.PIANO 1, HARPSICH 1 and CLAV 1 (ROM 1A), measured at A1-A6 and velocities 0.2-1 against the current 4-7. These are Yamaha's FM imitations, not recordings: a reference for how a classic keyboard patch responds, and the real target for 5 (GM's Electric Piano 2 is this sound).

| | DX7 reference | GAK now |
| --- | --- | --- |
| E.PIANO 1 against 5, velocity 0.2 → 1 | soft nearly a sine (centroid 75 Hz at A1, 480 Hz at A4), hard bright (440 Hz, 1.6 kHz); level only 3-6 LU apart | timbre barely moves (A4: 2.3 → 2.7 kHz, bright even soft); level 8-9 LU apart |
| against 4 (Rhodes) | (no Rhodes recording) | darker than the DX, velocity again mostly level (6-7 LU), little timbre |
| HARPSICH 1 against 6 | bright and flat (slope about −1.5 dB/oct to A4; centroid follows the key: 2 kHz at A3, 7.6 kHz at A5); no velocity in timbre | darkens up the keyboard (slope −15 dB/oct at A4, centroid 1.7 kHz); a real harpsichord's treble is bright |
| CLAV 1 against 7 | velocity is everything: centroid 300 Hz → 4.6 kHz at A1, 1.4 → 9.9 kHz at A4 | centroid 490 → 620 Hz at A1, 1.6 → 2.1 kHz at A4 |
| Loudness, velocity 1, A4 | (references are differently scaled) | 5: −11, 4: −10, 6: −14, 7: −5.4 LUFS; the pianos are about −14 at C4: the clavinet stands 8 LU out |

The family's shared lesson: on these keyboards velocity is mostly timbre (a harder hit drives the tine, the FM index or the tangent into brightness) and only a little level; the current patches do it the other way round. The clavinet is also far too loud against the pianos.

### Programs 4-7: rebuilt

- **Electric Piano 2 (5)**: the DX7 measurements' velocity response: the modulators' index on velocity squared (`via` velocity; a modulator's own level and `velocity_sens` don't move its FM depth) and on key times velocity; amplitude velocity 0.35. Brightness error against E.PIANO 1 across keys and velocities 1.23 → 0.35 octaves.
- **Harpsichord (6)**: a narrow pulse (width 0.12) plucks the comb in place of a saw burst; `damp_hz` 8000 following the key (`damp_track` 1), so the treble stays bright.
- **Clavinet (7)**: velocity drives the comb's damping, the cutoff and the pulse width; amplitude velocity 0.2; a high shelf (+7 dB from 3.5 kHz) for the bridge pickup. A4 at full velocity 2.1 → 3.2 kHz (soft unchanged).
- **Levels**: C4 at velocity 0.66 → −19.5 LUFS like the pianos, key levels fitted flat. The old 4-7 played the demo phrase 5-6 LU louder than the pianos.

### Electric Piano 1 (4): a Rhodes, measured on a real one

Chris: the DX-style EP1 "doesn't sound like a Rhodes yet". Reference: **jRhodes3d** (Jeff Learman's 1977 Mark I Stage 73, recorded from the harp connector; 15 keys F1-C7, 5 velocity layers; samples CC BY 4.0, downloaded to `D:/12_library/gak/reference/jrhodes3d`, for measuring only). The layers are recorded about level, so they tell timbre against velocity, not loudness.

What it shows, against the old EP1:
- **Purely harmonic.** The tine is nearly a sine and the bark is the pickup's nonlinearity, so every partial sits on a harmonic. The old EP1's tine was a 1:14 FM pair (sidebands at 13x and 15x, −9 to −13 dB): a DX sound, not a Rhodes. A faint second tine mode (about 6.5-7x, −25 to −30 dB) shows only in the first tens of ms and around B4.
- **The bark sits at fixed frequencies.** Hard notes centre near 0.6-1 kHz from F1 to D4 whatever the pitch: at F1 partials 1-8 are near level (the fundamental under the 2nd), at D4 partials 2-3 are, above E5 the 2nd stays 15-26 dB down.
- **Velocity rises steeply.** At D4 the 2nd harmonic is −22 dB (layer 5, velocity about 40), −16, −9, −1, then partials 2-5 near level (layer 1).
- **It stays bright as it rings** (centroid at 500 ms about 0.8 of the 50 ms one) and decays about 2.5 dB/s at A2, 4 at D4, 7-9 above E5, a little faster in the first half-second.

First model (FM): one sine carrier with a 1:1 modulator in linear FM (a deviation in Hz, so the bark sat at the same frequencies across the keyboard), the index following the note's envelope. Its spectra measured close (brightness 0.34 → 0.26 oct), but Chris heard two things: a long "ow" at the start of low notes, where the recordings have a short one, and a "solid block" of a waveform where the Rhodes' has a subtle, organic shape. Measured: the low notes' FM index (10-20) fell with the note and ran each partial through its Bessel nulls (each harmonic's envelope rippled 3-5 dB, the recordings' 0.1-0.5); and FM's sidebands carry alternating phases, so each cycle was a busy, symmetric wiggle where the recordings' harmonics line up into one sharp edge a cycle (saw-like; not lopsided: peak ratios 0.86-1.17). A drifting modulator was tried for movement: it split each harmonic in two, beating 3-6 dB.

Model now (`_rhodes`): **additive partials** (32, exactly harmonic, start phases scattered 0.5 so a hard note's peaks stay under −1 dBFS), fitted to the recordings directly:
- `tilt_keys` and `tilt_velocity` from the first three partials' slope (it rises with velocity in a straight line within about 2 dB): at full velocity about 0 dB/oct in the bass, +2.5 at D4, −15 by D6; soft notes 15-35 dB/oct darker.
- Above the first partials the recordings fall away steeply (the pickup's terms shrink as powers), so a 24 dB low-pass follows the note: about 3 f0 soft to 5 f0 hard at C4, 8-10 f0 in the bass.
- The darkening as it rings: that low-pass falls about an octave on a stages envelope that runs slower down the keyboard (`time_key` 1; the partials' own decay goes by partial number, not frequency, so it would dull a low note as fast as a high one). The amp envelope carries the decay by key (`time_key` 1.1).
- ±2 dB level and ±15% decay irregularity; the tine's ping at 6.8x, −40 dB, 0.15 s.
- Key levels fitted to the mean of the loudness maps at velocity 0.66 and 1 (a soft low note is nearly a pure low fundamental that loudness weighting reads low, a hard one barks: 17 LU apart at A0 before the fit), the lowest octaves 3-5 dB under that so full velocity stays under −1 dBFS.

| | Old EP1 | FM version | Now |
| --- | --- | --- | --- |
| Brightness at 50 ms against jRhodes3d, all keys and layers | 0.34 oct | 0.23 oct | 0.23 oct |
| Harmonic envelopes' ripple, low notes (recordings: 0.1-0.5 dB) | – | 3-5 dB | under 0.5 dB |
| Hard E2: the brightness (centroid / f0) at 5, 100, 500 ms, 1.5 s (recordings: 9.5, 9.1, 7.6, 5.6) | – | 11.1, 10.6, 9.0, 7.0 | 7.1, 6.7, 5.6, 4.1 |
| Hard D4, the same (recordings: 3.8, 3.1, 2.4, 1.8) | – | 3.2, 2.8, 2.0, 1.5 | 4.3, 3.9, 2.9, 2.2 |
| A cycle's shape | DX sidebands | busy and symmetric | one sharp edge a cycle, as recorded |
| Level at E2 and D4 after 1 s, velocity 111 (recordings: −3, −6 dB) | – | – | −3, −7 |

### Clavinet (7): measured on a sampled Hohner D6

Lessons from the Rhodes, applied to 5-7: the FM ripple doesn't concern EP2 (it is the DX7's sound; its harmonics ripple 1-5 dB against the DX7's own 6-18, from its detuned operators); the harpsichord's comb string has natural phases and, rightly, no velocity response. The clavinet had both of the Rhodes' faults: dialled against an FM imitation (DX7 CLAV 1), and levelled at one velocity (at full velocity C4-G4 jumped 8-9 LU, the bass 3-4, and from C6 up velocity did nothing).

Reference: **STM D6 Clavinet** (a free SF2/Zampler set from Payhip, downloaded by Chris; 13 notes C1-C6 every 5 semitones, one velocity layer, each normalised, so tone only; in `D:/12_library/gak/reference/stm_d6_clavinet`, measured only). What it shows:
- Very bright at the strike (centroid at 50 ms 1.5 kHz at C1, 3.5-5.5 kHz from G#1 up), the upper partials gone within half a second (0.3-0.9 kHz), C1 still rich at 0.5 s while B3 is then nearly a pure fundamental.
- Notches where the pickups sit: about the 5th partial in the bass, the 3rd-4th in the middle; and a fixed resonance near 3 kHz (the strongest partial sits there whatever the note, the fundamental weak in the upper middle).
- A decay that shortens fast up the keyboard: about 3.6 s to −40 dB at C1, 1.3 s at B3, 0.6 s at D5, a tenth of a second at the top; the partials' early decay 18 dB/s (fundamental) to 47 (5th) at B3.
- Peaks 13-18 dB over the loudness.

First rebuild (additive): partials with the pickups' notches, a saw through a high-pass for the strike's bite (32 partials reach only 1 kHz at C1), a darkening low-pass. Its spectra and decays measured close (centroid at 50 ms C1 1.8 kHz, B3 4.1, A4 4.9), but Chris heard it as "not terribly close": a slinky quality and a buzz in place of a short sharp attack, the low notes worst, the waves visibly different. Drawn side by side, the recordings' first cycles carry one burst of highs a cycle (the strike's pulse passing the pickup), quiet between, and by 300 ms a smooth wave of two or three harmonics; the additive version spread its highs evenly over each cycle (the saw and the scattered phases), still jagged at 300 ms.

Model now (`_clavinet`): **a string loop** (the note-tuned `comb`, feedback 0.991 plus 0.006 an octave up), which holds the strike's pulse together and loses the highs per pass, so a high note darkens faster than a low one, as recorded.
- The strike: a pulse (width 0.35) and noise, lasting about one period at every key (a stages envelope, `time_key` 1), so the loop starts with the tangent's whole shape rather than a click (a 1 ms click made a thin spike train).
- The loop's damping: 2200 Hz at C4, following the pitch to the power 0.6 (the recordings at 0.5 s look low-passed near a fixed 300-550 Hz whatever the note), an octave up at full velocity; at the strike it opens 5 octaves and closes over 0.4 s at C4 (shorter down the keyboard, `time_key` −0.5), so the highs last the first tens of ms.
- The pickups: a resonant low-pass (4.5 kHz, Q 2.5, following the key by 0.45) rung by each edge of the strike; their place as a negative comb at about 5 f0 in the bass and 3.5 f0 in the middle (the dips at the 5th and 10th, the 3rd and 7th strongest, as measured).
- The upper notes die sooner than the loop gives (an amp envelope from 4 s at C4, `time_key` 1.8); a peak limiter at −3 dBFS for the strike's first milliseconds; key levels fitted to the mean of the maps at velocity 0.66 and 1.

| Hard notes | Recording | Additive | String (now) |
| --- | --- | --- | --- |
| Centroid at 50 ms, F1 / B3 / A4 | 2.1 / 4.3 / 5.2 kHz | 1.9 / 4.1 / 4.9 | 1.5 / 2.8 / 2.7 |
| Centroid at 0.5 s, F1 / G#1 / B3 | 330 / 470 / 550 Hz | – | 180 / 270 / 530 |
| To −40 dB, F1 / B3 / D5 | 3.2 / 1.3 / 0.6 s | 3.0 / 1.6 / – | 2.9 / 1.0 / 0.54 |

The string version measures further from the recordings' centroids than the additive one but sounds right: Chris: "This sounds good! Works for me." Still measurably off: the middle and top less bright at the strike, G#1-C#3 at 300 ms a single hump where the recordings show a double one, C7-C8 quieter (above a D6's range).

**Harpsichord's top**: C8 read 8 LU under the rest; key levels now +9 at F#7, +14 at C8 (C8 −21 LUFS, peak −2 dBFS).

## Bank loudness pass

The rebuilt programs sat about 5 LU under the rest of the bank (test_bank_balance: the harpsichord 7.2 LU under the median), so each family fixed would have sounded quieter than the ones not yet fixed. Every program outside 0-7 is now brought to the loudness the rebuilt pianos reach in their role phrase (the test's phrase: a held four-note chord for pads, strings, organs, brass and effects, a melody for the rest): −16.3 LUFS, the basses 1.8 LU under, as the earlier by-ear pass left them. The whole bank now sits within −18.7 to −15.5 LUFS in that phrase (was −22 to −8.6), median −16.3. Gain goes in before the distortion on the overdriven programs, so their peaks don't follow `BALANCE_DB`; for those (and the new Rhodes) the difference moved into `PROGRAM_TRIM_DB` (same total gain). Families still get their own per-key fitting when they're rebuilt.


## 2. Chromatic percussion (programs 8-15)

### Research: who does it best, and why

The most praised are physical models: **Pianoteq**'s chromatic percussion (two vibraphones, marimba, xylophone, celesta, glockenspiel, modelled bar by bar with resonators) and **AAS Chromaphone** (a material control morphs marimba into vibraphone). The case for them: a mallet's hardness changes the *spectrum* continuously with velocity, where sample libraries switch between a few layers. Among sampled sets, Vienna's Vital Mallets, Sonokinetic Mallets and Handcrafted Mallets lead. Struck bars and tubes are modal (a few inharmonic modes, each its own decay), which is how `_mallet` is built.

### Local library and references (measured only)

| Reference | What | Program |
| --- | --- | --- |
| VSCO 2 CE (CC0, `D:/12_library/gak/reference/vsco2ce`) | glockenspiel 6 notes, marimba 10, xylophone 8; one dynamic; named an octave below concert pitch | 9, 12, 13 |
| University of Iowa MIS (free for any use, `.../reference/iowa_mis`) | vibraphone (sustain) and xylophone (hard rubber), pp, mf, ff, chromatic, anechoic, input level fixed (level against velocity is real); split into notes and named by measured pitch (`split2.py`) | 11, 13 |
| Open Samples: Tubular Bells Wide (18 notes), Music Box Brass Bells (6) | | 14, 10 |
| none found | celesta, dulcimer | 8, 15 |

### Measurements against the current programs (strongest modes: ratio to the fundamental, level, decay)

- **Marimba (12)**: modes 1 : 4.0 : 10.1 (ours 1 : 3.92, the 10th mostly missing); a bright attack (centroid at 20 ms 1.0-2.2 kHz; ours 185 Hz at F2, 0.9 kHz at C5); the fundamental's decay grows fast up the keyboard (2 dB/s at F2 to 90 at C7; to −40 dB 3.3 s at F2, 0.44 s at C7; ours 2.5 s and 1.0 s).
- **Xylophone (13)**: 1 : 3.0 : 6.7-7; very short at the top (to −40 dB 0.15 s at C8, ours 0.34); ours twice as bright at the top (c20 9.6 against 3.5 kHz at G7). Ours plays an octave above the key.
- **Glockenspiel (9)**: 1 : 3.0 : 5.7 : 9.0 (ours the free bar's 2.76 : 5.40 : 8.9); the upper modes die fast (35-170 dB/s; ours 16-27), so ours stays bright (c300 5.4-10.6 kHz against 2.4-6). Ours plays an octave above the key.
- **Vibraphone (11)**: nearly a pure fundamental, the 4x mode at −18 to −38 dB (ours −6 to −16), the 10x only at ff and briefly; mf to ff is about +10 LU (ours pp to ff +6). (The pp notes split badly: to redo.)
- **Tubular bells (14)**: modes 1.24, 2.0, 2.92, 4.0, 5.2, 6.5, 7.9 of the strike note (ours 1.21, 2.0, 2.99, 4.17, 5.56, 7.16: spread too wide at the top); ours darker (c20 0.8-2.1 kHz against about 2.2 flat).
- **Music box (10)**: dense comb-like tine modes (2.6, 4.75, 7.4, 10.6, 14.2 × the lowest); ours the cantilever's 1 : 6.27 : 17.5; the recording decays faster (to −40 dB 0.7-1.7 s, ours about 2).

### Marimba (12): rebuilt

`_marimba`: modal banks at the measured ratios 1 : 4.0 : 10.1 (were 1 : 3.92 : 9.24). The fundamental and a quiet 4th sustain on a stages amp envelope that shortens up the keyboard (`time_key` 0.95); a strike bank of the 4th and 10th modes (short decays) brought by velocity and falling 14 dB an octave above G3; and a second strike bank for the low register's top modes near 20x and 38x, gone by the middle (−30 dB/oct above A2). The fixed-frequency tube resonator effect is gone (it didn't follow the note).

| Hard notes | F2 | C3 | G3 | F4 | C5 | B5 | C7 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Centroid at 20 ms, recording / old / now (Hz) | 1419 / 185 / 949 | 1492 / 273 / 1066 | 1397 / 370 / 1138 | 943 / 627 / 1049 | 1321 / 884 / 1032 | 1265 / 1642 / 1335 | 2154 / 3486 / 2428 |
| To −40 dB, recording / old / now (s) | 3.3 / 2.5 / 4.7 | 4.0 / 2.3 / 4.2 | 3.1 / 2.1 / 3.0 | 2.2 / 1.8 / 1.9 | 1.3 / 1.6 / 1.4 | 0.67 / 1.3 / 0.74 | 0.44 / 1.0 / 0.36 |

Key levels fitted to the mean of the maps at velocity 0.66 and 1, the bass held under −3.6 dBFS at full velocity (the lowest notes read low, as elsewhere).

### Xylophone (13): rebuilt

`_xylophone`, on the marimba's plan: still an octave above the key. Modal banks at the measured 1 : 3.0 : 6.8 (were 1 : 3 : 6.1 : 9.8). The fundamental and a quiet 3rd sustain on a stages envelope that shortens fast up the keyboard (`time_key` 1.2); a strike bank (the 3rd, 6.8x and a faint 11.4x, short decays) brought by velocity and falling 18 dB an octave above the played E4. The two references disagree on length: VSCO's far microphone carries the room, Iowa's anechoic notes stop dead (0.03 s to −40 dB at C8), so the target sits between them, with a smaller, shorter reverb than before (mix 0.12, room 0.45). Velocity sensitivity 1.0 (was 0.7): Iowa's player spans 15-20 dB from pp to ff, ours spanned 6.

| Hard notes (sounding) | G4 | C5 | G5 | C6 | G6 | C7 | C8 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Centroid at 20 ms, VSCO / Iowa / old / now (Hz) | 2973 / 860 / 828 / 1102 | 2595 / 927 / 1076 / 1437 | 2544 / 918 / 1636 / 1789 | 2349 / 1118 / 2192 / 1816 | 3120 / 1761 / 3217 / 2094 | 2748 / 2156 / 4166 / 2584 | 4447 / 1967 / 6451 / 5093 |
| To −40 dB, VSCO / Iowa / old / now (s) | 1.26 / 0.84 / 1.06 / 1.09 | 1.4 / 0.66 / 1.02 / 0.79 | 1.08 / 0.32 / 0.85 / 0.48 | 0.78 / 0.29 / 0.85 / 0.44 | 0.45 / 0.14 / 0.63 / 0.31 | 0.39 / 0.04 / 0.69 / 0.15 | 0.15 / 0.03 / 0.54 / 0.03 |

Key levels fitted flat (mean of the 0.66 and 1 maps), the top two held under −3 dBFS at full velocity (they read a little low). The role phrase sits at −15.9 LUFS, the marimba's at −16.1. Demos: `out/gm_v2/xylophone/` (and `xylophone_before/`).

### Vibraphone (11): rebuilt

Iowa's pp notes re-split (`splitpp.py`): the pp files are mostly hiss with the notes 15 dB over it, so the onsets are found per key on a narrow band at the note's pitch. `_vibraphone`, on the marimba's plan: the fundamental (3-7 dB/s, as measured) and a quiet 4th on a long stages envelope; a strike bank of the 4th brought by velocity; a second strike bank of the 10th, a flash as loud as the fundamental in the low register at full velocity, falling 30 dB an octave above G3. The motor stays (GM's habit, Iowa's is off): a gentler tremolo (0.2, was 0.3), the mod wheel faster and deeper.

| Loud notes | F3 | C4 | F4 | F5 | F6 |
| --- | --- | --- | --- | --- | --- |
| 4th, recording / old / now (dB) | −18 / −11 / −16 | −20 / −7 / −12 | −18 / −7 / −13 | −22 / −5 / −13 | under −40 / −11 / −21 |
| 10th, recording / old / now (dB) | 0 / −16 / −7 | −13 / −14 / −16 | −30 / −17 / −33 | none / −16 / none | none / −20 / none |
| Centroid at 20 ms, recording / old / now (Hz) | 1509 / 524 / 1028 | 1137 / 782 / 850 | 804 / 971 / 682 | 1063 / 2070 / 1066 | 1449 / 3763 / 1797 |

Iowa's pp to ff spans about 30 dB (20 pp to mf, 10 mf to ff); ours 12 (velocity sensitivity 1.0, the bank's linear velocity). Key levels fitted flat, the low notes' 10th held under −3.9 dBFS. Role phrase −16.3 LUFS. Demos: `out/gm_v2/vibraphone/` (and `vibraphone_before/`).

### Glockenspiel (9) and celesta (8): rebuilt

`_steel_bars`, on the marimba's plan, both an octave above the key. Steel bars tuned 1 : 3.0 : 5.7 : 9.0 (the glockenspiel was the free bar's 2.76 : 5.40 : 8.93 : 13.3); the fundamental and a quiet 3rd on a stages envelope shortening up the keyboard; a strike bank (3rd, 5.7x, 9th) brought by velocity, falling above the played G#5; a 2.72x bank for the top notes only (VSCO's C7-C8 keep just that). A modal mode's `decay_s` is a time constant (about 8.7 dB), not a time to −60 dB: the old 0.5-1.3 s strike decays gave 16-27 dB/s where the bars measure 40-170.

| Glockenspiel, hard (sounding) | G5 | C6 | G6 | C7 | G7 | C8 |
| --- | --- | --- | --- | --- | --- | --- |
| Centroid at 20 ms, VSCO / old / now (Hz) | 4664 / 3160 / 2974 | 5142 / 4265 / 3946 | 5421 / 5864 / 5756 | 6308 / 6633 / 6994 | 5891 / 7667 / 7853 | 6795 / 7069 / 6800 |
| Centroid at 300 ms, VSCO / old / now (Hz) | 3296 / 2812 / 1596 | 2443 / 3497 / 2013 | 2675 / 5446 / 3075 | 3926 / 5729 / 3340 | 3885 / 6925 / 4174 | 6004 / 5955 / 4925 |
| To −40 dB, VSCO / old / now (s) | 3.8 / 3.7 / long | 4.2 / 3.5 / 3.9 | 2.5 / 2.8 / 2.7 | 2.3 / 2.7 / 2.4 | 2.4 / 2.3 / 1.9 | 1.1 / 2.1 / 1.6 |

The celesta (no reference): the same bars under felt hammers (hardness 0.6, the strike bank a fifth as loud, faster), over the wooden box (resonator), dampers (release 0.45 s, t60 3.5 s at C5), so mostly fundamental. Key levels fitted flat for both; role phrases −16.4 and −16.3 LUFS. Demos: `out/gm_v2/steel_bars/` (and `steel_bars_before/`).

### Tubular bells (14): rebuilt; music box (10): shortened; dulcimer (15): unchanged

`_tubular`: the measured modes against the strike note, 0.65, 1.24, 2.0, 2.92, 4.0 ringing long (were 0.222 ... 7.16, the upper ones spread too wide), and a strike bank of 5.2, 6.5, 7.9, 9.4, 11.2 dying at 30-65 dB/s (were all a few dB/s), brought by velocity and falling 14 dB an octave above C4, so the brightness stays near flat up the range as recorded (the low-pass no longer tracks the key).

| Tubular bells, hard | C4 | E4 | A4 | C5 | F5 |
| --- | --- | --- | --- | --- | --- |
| Centroid at 20 ms, recording / old / now (Hz) | 2099 / 810 / 1607 | 2736 / 1005 / 1825 | 2309 / 1337 / 2070 | 2234 / 1560 / 2240 | 2395 / 2084 / 2481 |
| To −40 dB, recording / now (s); the old rang past 4 s | 7.2 / 4.4 | 4.5 / 4.8 | 4.5 / 4.8 | 3.0 / 4.6 | 4.4 / 4.3 |

Music box: the Open Samples "Music Box Brass Bells" turned out to be bells (energy 20-36x over the named pitch), not a comb, so only its length is used: the tines' modes now decay with a 0.4 s time constant and a 2.2 s envelope (were 1.4 and 4), to −40 dB in about 1 s (the recording 0.7-1.7, ours was 2-3). The dulcimer has no reference and stays as it is (a string loop). Key levels fitted flat; role phrases −16.3 LUFS. Demos: `out/gm_v2/bells/` (and `bells_before/`).

## Prefix: done

Files `addons/audio_kit/bank/programs/gak_gm_<nnn>_<name>.tres`, resource names `gak_gm_<nnn>_<name>` (drum recipes `gak_gm_drum_<name>`).
