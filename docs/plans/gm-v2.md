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

## 3. Organs (16-23)

### Research and references

The leading drawbar organs are models, not sample sets (Nord C2D and Electro, GSi VB3, NI Vintage Organs, Hammond's own SK line), because a tonewheel organ is simple to describe exactly and its character is in mechanics a sample can't follow: nine sine drawbars per key at fixed footages, the mutations borrowed from other keys' wheels (so tempered), foldback at the ends of the wheel set (91 wheels, C1 to F#8), the key contacts' click (each drawbar's contact closing at its own moment, different every note, and again at the key-up), percussion that fires only on detached notes, the scanner vibrato-chorus, and a Leslie whose horn and drum speed up at their own rates. No permissively licensed Hammond recording turned up (HamOrg Lite's page is gone and its manual forbids reuse), so 16-18 are built from that description.

| Reference | What | Program |
| --- | --- | --- |
| VSCO Community Sample Library (CC0, `D:/12_library/gak/reference/vcsl`) | pipe organ, "Man3 Open", 21 notes A1-C6, loud; named an octave below concert pitch (the "open" registration then reads as a principal chorus with a quiet 16') | 19 |
| same | Hohner Special 20 harmonica in C, normal sustains, 9 notes C3-C6 | 22 |
| none found | reed organ, accordion, bandoneon (Pianobook's sets restrict reuse) | 20, 21, 23 |

### Tonewheel organs (16-18): rebuilt

`_tonewheel` replaces `_organ` for 16-18 (the church organ keeps the old pipe code until its own rebuild):
- Mutations at tempered intervals (`TONEWHEEL_SEMIS`: the 5 1/3' at 7 semitones, the 1 3/5' at 28; were the pure 7.02 and 27.86).
- Foldback: each drawbar past the top wheel (F#8) drops an octave (the 1' from G4 up, the 1 1/3' from F4, the 2' from G5, the 2 2/3' from C6); the 16' doubles the 8' below C2. Done with an octave-down copy of the drawbar and 600 dB/oct key scaling either side of the fold (one fold per drawbar: the 1' would fold again above G5).
- The contacts: a 6 ms noise burst at the key-down (random, so no two clicks alike) and half that at the key-up; a 2 ms attack, 12 ms release (were 4 and 40 ms, no key-up click).
- Percussion (17): the 2 2/3' at 0.8, decaying 0.25 s; switching it on drops the drawbars 3 dB, as the Hammond's normal-volume percussion does. Not single-trigger: the synth has no poly "only when no key is held" envelope, so it fires on every note.
- No velocity (was 0.2): the keys are switches.
- Key levels fitted flat (pure sines read quieter in the bass); role chords −16.1 to −16.5 LUFS.

The fold copies cost CPU: a voice of 18 is 1.7% of a core (was 0.8).

Demos: `out/gm_v2/organs/` (and `organs_before/`).

### Church organ (19): rebuilt

VCSL's pipe organ, read at its named pitch: the spectrum is a principal chorus (8', 4', 2 2/3', 2', a mixture: the 2nd, 3rd, 4th, 6th, 8th, 12th and 16th harmonics strong, the 9th and 11th nearly absent), where reading it an octave up would need a 16' with a quint. Its bass fundamentals sit 25-50 dB under the 4' (the recording; kept, softened). `_pipe_organ` replaces the old pipe branch of `_organ` (removed, with `DRAWBAR_SEMIS`): a partials bank at the measured chorus, the same bank 4 cents off (the ranks beating), the mixture's high ranks (7th-10th, 12th, 16th, 24th, 32nd) in a bank rising 7 dB/oct below C4 and falling 8 above, the fundamental apart (falling 10 dB/oct below C4), the chiff (pink noise and the overblown octave, 40 ms, less up the keyboard), a 120 ms rise, a big room.

| Median by register | A1-B2 | C3-B3 | C4-B4 | C5-C6 |
| --- | --- | --- | --- | --- |
| Harmonics 1-8 (dB), recording | −49 −6 −18 0 −12 −4 −9 −6 | −24 0 −20 −8 −17 −14 −20 −10 | −8 0 −9 −1 −18 −8 −17 −10 | −11 0 −14 −4 −22 −10 −44 −11 |
| Harmonics 1-8 (dB), now | −29 −10 −13 −6 −22 −14 −13 −10 | −16 0 −10 0 −19 −8 −14 −10 | −8 0 −9 −2 −18 −7 −18 −10 | −7 0 −8 −2 −19 −9 −18 −12 |
| Centroid, recording / now (Hz) | 1382 / 1125 | 1754 / 1246 | 2286 / 1748 | 3390 / 2907 |
| Onset noise over steady, recording / now (dB) | +4 / +1 | +14 / +5 | +21 / +12 | +13 / +16 |
| Amplitude movement, recording / now (dB) | 4.0 / 0.7 | 6.0 / 3.4 | 6.2 / 4.4 | 6.5 / 4.1 |

Still darker than the recording (whose room noise lifts its centroid), and the top keeps its 7th (the recording's breaks away). Key levels fitted flat; role chord −16.3 LUFS. Demo and A/B in `out/gm_v2/organs/`.

### Harmonica (22) and free reeds (20, 21, 23): rebuilt twice

VCSL's Special 20 sounds an octave above its file names (C4-C7, the instrument's range).

First attempt (a 24-harmonic template at the measured median, a breath, a 100 ms rise; the other reeds on the same template): heard as artificial, and the accordions as off. A waveform comparison showed why:
- every harmonic peaked together, one sharp spike a period (crest factor about 4 against the recording's 1.7-2.9): the recording's harmonics are scattered in phase, its period lumpy;
- a solid block of an envelope: the recording rises over 100-150 ms after 40-60 ms of breath alone, and keeps swelling by 0.3-1.8 dB;
- full brightness from the first moment: the reed starts nearly as a sine and fills in by 100-150 ms;
- dead on pitch: the reed speaks 13-21 cents flat (70 at C4) and settles in 100-150 ms;
- and the spectrum is not one shape by harmonic number: C4's strongest are the 1st-3rd, 9th, 12th and 16th, C5's the 4th-10th: a fixed resonance around 4-6 kHz (the channel and the mouth), over a source still at −25 to −35 dB past the 48th harmonic.

`_harmonica` now: a source of 64 harmonics falling as n^-0.75, phases scattered, through a fixed 5 kHz resonance (+10 dB) and a low-pass that darkens up the keyboard; a 50 ms catch then a 70 ms rise; the reed flat by 35 cents settling in 100 ms (its own envelope) and dark at the start (a filter envelope); breath at −28 dB before the tone and a little under it; a slow random swell. The mod wheel is the hands' tremolo.

| Harmonica (sounding) | C4 | C5 | C6 | C7 |
| --- | --- | --- | --- | --- |
| Harmonics 1-10 (dB), recording | 0 −3 −3 −20 −14 −20 −34 −24 −9 −14 | 0 −13 −6 −6 −4 −3 −7 0 −9 −1 | 0 −16 −13 −16 −13 −8 −16 −18 −18 −14 | 0 −5 −17 −28 −32 −32 −38 −29 −46 |
| Harmonics 1-10 (dB), now | 0 −4 −8 −11 −10 −13 −10 −11 −9 −13 | 0 −4 −9 −10 −7 −10 −6 −5 −4 −9 | 0 −3 −5 −4 −3 −9 −10 −12 −14 −21 | 0 0 −7 −16 −21 −29 −33 −39 −48 |
| Centroid at 1 s, recording / now (Hz) | 4372 / 4880 | 6265 / 4960 | 7990 / 4674 | 4870 / 4399 |

The top two octaves still differ (the recording's C6 keeps a flat run of harmonics to 15 kHz with a weak 2nd-5th; its C7 is nearly fundamental and 2nd).

`_free_reed` (reed organ, bandoneon; replaces `_reed`): the harmonica's reed without the mouth, and the organs' lessons: each rank a scattered-phase source through the reed block's resonance; ranks a few cents apart beating (the musette; a celeste on the reed organ); the valve's click; the catch, the flat start, the dark start; velocity as bellows pressure; a slow random swell; the mod wheel as bellows shake.

| | Ranks | Source | Resonance | Low-pass | Attack |
| --- | --- | --- | --- | --- | --- |
| Reed organ (20) | 8' + 8' celeste (+4 c) + 4' | n^-1.1 | 1.2 kHz +6 dB | 5 kHz | 30 + 70 ms, a 4.5 Hz tremolo |
| Bandoneon (23) | 8' + 4' (+2 c) | n^-0.9 | 1.5 kHz +8 dB | 7 kHz | 20 + 35 ms |

Key levels fitted flat; role chords −16.3 LUFS. A voice costs 1.3-1.6% of a core. Demos, the harmonica A/B and the waveform pictures in `out/gm_v2/reeds/`.

### Accordion (21): rebuilt on a recording

The `_free_reed` accordion was heard as way off. Reference: LeQuest's Giulietti "violin register" on Freesound (10 notes; CC BY-NC 3.0, measured only, `D:/12_library/gak/reference/accordian`). The files sound an octave above their names (accordion parts are written an octave low); "violin-3-c2" is C4. Measured:
- two reeds a note, one sharp: 22-31 cents apart up to G4, 15-17 to G5, 9-13 at the top, so the beat stays at 4-8 Hz, the reeds within 0-4 dB of each other (a 3-14 dB swell, ragged within each beat); the instrument sits about 20 cents sharp of A440;
- an odd-heavy reed: the 2nd harmonic 14-27 dB down while the 3rd and 5th sit within 10 dB of the fundamental; the bass brighter (its 3rd-9th about level with the fundamental), the top falling away past the 7th;
- a 90-500 ms rise, slower in the bass.

The old model had three reeds at fixed ±14-15 cents (a muddy 0.7 Hz movement), the 2nd harmonic nearly as loud as the fundamental, and too much on top. `_accordion`: two reeds centred on the pitch, 28 cents apart at C4 narrowing 7 cents an octave (key-tracked pitch on each); each reed harmonics 2-33 falling 3.5 dB/oct with the even ones 13 dB down, the fundamental apart (falling 4 dB/oct below C5); the sharp reed 3 dB quieter, a little darker and very slightly stretched, so the beat neither pinches to nothing nor repeats exactly; two 4.2 kHz low-passes in series; a 30 + 100 ms rise, slower in the bass.

| Accordion (sounding) | G3 | C4 | G4 | C5 | E5 | G5 | C6 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Harmonics 1-6 (dB), recording | 0 −15 0 −6 −3 −6 | 0 −16 −9 −21 −7 −14 | 0 −24 −4 −6 −1 −19 | 0 −27 −6 −17 −9 −18 | 0 −20 −9 −26 −29 −33 | 0 −14 −4 −14 −7 −11 | 0 −2 −3 −14 −5 −12 |
| Harmonics 1-6 (dB), now | 0 −11 0 −16 −5 −18 | 0 −13 −2 −18 −7 −19 | 0 −15 −5 −20 −9 −21 | 0 −16 −6 −22 −10 −23 | 0 −17 −6 −23 −11 −24 | 0 −17 −6 −23 −12 −26 | 0 −17 −7 −24 −16 −32 |
| Reeds apart, recording / now (cents) | 22 / 23 | 31 / 28 | 30 / 24 | 17 / 21 | 16 / 19 | 16 / 17 | 13 / 14 |
| Swell, recording / now (dB) | 3.4 / 4.3 | 6.7 / 5.3 | 3.2 / 7.2 | 6.8 / 8.6 | 9.5 / 9.2 | 5.0 / 9.4 | 5.4 / 10.1 |

Still darker overall (centroid 2.1-2.5 kHz against 2.9-5.5: the recording's air and mechanics), and the top beats deeper than recorded. Key levels flat; role chord −16.3 LUFS. A/B and waveform pictures in `out/gm_v2/reeds/`.

## 4. Guitars (24-31)

### References

| Reference | What | Program |
| --- | --- | --- |
| Karoryfer Emilyguitar (CC0, `D:/12_library/gak/reference/guitars`) | an Epiphone, flatwounds, both pickups, recorded direct; 18 notes E2-D6, four layers | 27 (and 28-30) |
| Karoryfer Shinyguitar (CC0) | an archtop, magnetic pickup (direct) and microphone; same notes; dead "mute" strokes | 26, 28 |
| Ovation Guitar (S. Christian Collins' SFZ conversion; measured only) | an electro-acoustic, 32 notes E2-B4 (mapped an octave up in its SFZ) | 25 |
| Taylor harmonics (bstateham, Freesound; measured only) | one clip of touched harmonics B4-B5 | 31 |
| none found | a nylon-string guitar, palm-muted notes | 24, 28 |

### The string model (`_eguitar`) and comb stiffness

All the guitars now run one string model (`_eguitar(c)`): a pluck (a narrow pulse, or a wider pulse or triangle for fingers and acoustics) into the note-tuned comb (allpass read), its loss per pass by key (`fb`, `fb_key`: the low strings' fundamental decays fast, 15 dB/s on the Emily's low E, 3 around C4), its damping corner following the note almost in proportion (`damp_track`: the upper partials die at about the same rate for the same frequency whatever the note), a key-timed envelope for the top notes, the low strings' weak fundamental (a high-pass), the pickups' place (a negative comb at a multiple of the note: each pulse and its reflection), their low-pass, and the pick's first cycles: the recordings open with a sharp kink in the string that smooths out in 20-40 ms (heavy damping for the first 40 ms, `burst_oct` < 0), where an open low-pass had removed it. `_body_fx` and `_amp_fx` (split out of `_string`) add an acoustic body and an amp.

The comb was missing one thing the recordings show plainly: real strings are stiff (B 0.0002-0.0004 on the Emily), so a pluck's sharp pulse spreads out as the note rings. `comb.stiffness` (new, both engines; `docs/synth.md`, `test_synth.gd::test_comb_stiffness`) is that inharmonicity B: four first-order allpasses in the loop, their coefficient solved per note from B (c = -a (1 - a) / (3 (1 + a)^3) gives B = 8 pi^2 N c / P^3), the line shortened by their delay at the note so it stays in tune (within 3 cents A2-E7); a eases off on the shortest periods.

| Clean electric (27), hard | E2 | C3 | C4 | A4 | F#5 |
| --- | --- | --- | --- | --- | --- |
| Fundamental decay, recording / old / now (dB/s) | 15 / 2 / 12 | 9 / 3 / 13 | 3 / 5 / 6 | 8 / 8 / 8 | 16 / 12 / 17 |
| Upper partials (5-10) decay, recording / old / now (dB/s) | 32 / 8 / 19 | 72 / 15 / 24 | 62 / 44 / 32 | 44 / 93 / 55 | 50 / 138 / 77 |
| To -20 dB, recording / old / now (s) | 2.4 / 3.6 / 1.3 | 0.8 / 3.6 / 1.2 | 1.8 / 3.5 / 2.1 | 1.7 / 2.6 / 1.8 | 1.1 / 1.7 / 1.0 |
| Inharmonicity B, recording / now | 0.00001 / 0.00014 | 0.00041 / 0.00014 | 0.00018 / 0.00020 | 0.00027 / 0.00024 | 0.00011 / 0.00029 |

The attack stands 9-12 dB over the note at 50 ms from C4 up (the recording 15-19).

### Each guitar

- **Clean (27)**: the Emily's string, a clean amp (chorus, spring).
- **Steel (25)**: the Ovation: far less stiff (B 0.00006), no magnetic pickups, the fundamental dying 10-22 dB/s, a round triangle pluck starting at its zero crossing (starting at the trough was a hard step, a click), pick noise, a body (resonator) and EQ (a dip near 600 Hz, a lift near 3 kHz). To -20 dB 0.55-2 s (recording 0.4-2.2; the old 3.5); centroid at 50 ms within about 20% from the middle up (the old 0.6-1.2 kHz against 1.4-3). The recording's uneven body peaks note to note aren't followed.
- **Jazz (26)**: the Shinyguitar's pickup: less stiff (B 0.0001), livelier strings than the Emily's flatwounds (the upper partials ring longer), more loss a pass; fitted raw (to -20 dB 0.9-1.7 s against 0.85-2.2), then the jazz tone is the player's: the tone rolled down (a 1.8 kHz low-pass) and the warm jazz amp. The old one was dark before its amp (0.25-0.45 kHz at 50 ms raw).
- **Muted (28)**: no palm-muted recording (the Shinyguitar's are dead strokes, 0.1 s): the clean string with the palm's loss (about 40 dB/s off the fundamental at any key), little damping corner, a wider pluck; 0.18-0.26 s to -20 dB; a limiter (-4 dB) so the thump brought to the bank's loudness doesn't peak past full scale (the old one's phrase peaked past +6 dBFS).
- **Overdriven (29), distortion (30)**: the clean string into the overdrive and distortion amps (the amps' compression gives the sustain).
- **Nylon (24)**: no recording: the steel string with nylon's changes (B 0.00002, more damping in the highs), a finger's wider pulse (which notches the 4th and 8th, a pluck a quarter along), a classical body; centroid 0.6-1.9 kHz at 50 ms.
- **Harmonics (31)**: the Taylor clip: nearly a pure tone (the 2nd -12 dB, 3rd -20, 4th -30), the fundamental and 2nd fading about 20 dB/s, the 3rd and 4th 55-85, a 12 ms rise; the old one had a 1.5x partial a harmonic doesn't have.

Key levels fitted flat for each; role phrases -16.3 LUFS. Demos: `out/gm_v2/guitars/` (and `guitars_before/`).

## 5. Basses (32-39)

Set up as IK Multimedia's MODO BASS sets its basses up (read from its reviews and launch material, not its manual: a modal string model with the player's pluck at a place on the string, two pickups at their places along it, string type, gauge and age, fret contact, and an amp), on the guitars' string model rather than a mode bank: GAK's `modal` oscillator stops at 32 partials (about 1.3 kHz on a low E), too dull for a pick or a slap.

### References

| Reference | What | Program |
| --- | --- | --- |
| Project16 Rickenbacker 4001 (sfzinstruments' conversion, CC-BY-NC-SA; measured only, `D:/12_library/gak/reference/bass/rickenbacker4001`) | fingered, picked and two slap sets (thumb, popped), recorded direct; 21 notes E1-D3 at three of five layers (its C and D files named an octave low) | 33, 34, 36, 37 (and 35) |
| Karoryfer Meatbass (CC0, `.../bass/meatbass_pizz`) | a 1958 double bass, pizzicato, 14 notes A0-C4, four layers | 32 |
| none found | a fretless | 35 |

### The bass on the string model (`_ebass`)

`_ebass(c)` is `_eguitar(c)` with two MODO ideas added: the pluck sits a fixed distance from the bridge, so on a shorter (fretted) string it is a larger share of it and its missing partials move down the series (`pluck_place_key`: the pulse widens with the key), and the pickups' notches move the same way (`pickup_mult_key` 0.4: within a string the notch frequency stays put, across the strings it rises). A finger's soft flesh is a smooth roll-off a few partials up (a low-pass that follows the key), where the bare pulse's spectrum rose again after each notch.

| Finger (33), hard | E1 | A2 | E3 |
| --- | --- | --- | --- |
| Upper partials (5-10) decay, recording / old / now (dB/s) | 18 / 9 / 4 | 12 / 53 / 13 | 39 / 107 / 22 |
| Centroid at 50 ms, recording / old / now (Hz) | 296 / 254 / 329 | 431 / 345 / 404 | 432 / 359 / 449 |
| Centroid at 500 ms, recording / old / now (Hz) | 287 / 147 / 290 | 424 / 150 / 362 | 378 / 167 / 403 |

The recording's low E has its fundamental 17-20 dB under its 3rd-4th (a thin Rickenbacker); ours keeps a fuller one, about 7 dB under. The recording rings 3-5 s to -20 dB (the renders were cut at 3.5 s).

### Each bass

Second pass: a waveform picture per bass and key (the envelope, the first 25 ms, three cycles at 60 and 600 ms, a spectrogram of the first 0.4 s), real against GAK.

- **Finger (33)**: the real cycle is one narrow, rounded bump and a flat stretch (a plucked string read near the bridge). The first build had a bump with an equal dip after it and a double top: the pickup comb (now off) and a wide pluck (now 0.1, a narrow finger the low-pass rounds: no pluck notch, as the recording has none). The tone rolls off steeply above about 300 Hz at any key (the low-pass now 480 Hz, hardly following the key), where it had followed the note: slopes now -3 to -18 dB/oct against -4 to -21, centroid 330-560 Hz against 300-540. The measured string as before (B ~0.0001, low loss, damping set by frequency more than by note).
- **Pick (34)**: a narrower pluck nearer the bridge, the pick's click, and the low E's ripple across the whole cycle (more stiffness, B 0.0003 measured, as the recording's 0.0001-0.0003; some noise in the pluck), where the first build's low notes were a clean pulse train. Partial levels within a few dB at E2, centroid 410-980 Hz at 50 ms (410-800).
- **Slap (36)**: the first build was one sharp spike a cycle (a phase-aligned pulse train, vertical stripes in the spectrogram); the recording's brightness is harmonic, with its phases scattered across the cycle. The pluck is now mostly noise spread over two cycles inside the loop (it becomes harmonics with scattered phases, no hiss) and the string is stiffer (B 0.0005-0.0008: the four-allpass stiffness gives less than B predicts high up, and the spike needs spreading within a cycle or two). A noise layer outside the loop (a rattle) was tried and dropped: the recording has none. The low E is darker and settles sooner than the middle of the neck (the fret rattle, env5 on the loop's damping, scaled by the key; the pickups' low-pass following the key): centroid at 50 ms 0.7-1.7 kHz from the low E up (recording 0.5-0.7 kHz on the low E's notes, 1.4-1.9 from F2, 1.0 at D4; the model follows a smooth curve through them), 340-790 Hz by 500 ms (380-800).
- **Pop (37)**: the same scattered pluck and stiffness, a wider pull (the recording's low notes have the fundamental strongest, its low E's partials now within a few dB), a brighter rattle. The recording's string also hits the frets once a cycle for its first 100 ms (a collision the loop can't make; the bursty pluck stands in for it). Centroid 0.6-1.6 kHz at 50 ms (0.7-1.4).
- **Fretless (35)**: no recording: the finger bass, the "mwah" (env2 opening a peakier low-pass after the pluck, from the finger's 480 Hz toward 1 kHz, settling in about a second), each note plucked and sliding in from the last (mono, a 40 ms glide: legato mode carried the pluck on through overlapping notes, so a phrase faded out on its first pluck); the top two octaves turned down (its peaky filter peaked past full scale at C6).
- **Upright (32)**: Meatbass's cycles are smooth and rounded (a miked double bass and its body) and its low notes die fast. The first build was a pulse train: the pluck lasted 9 ms where a low E-flat's cycle is 36 ms, so the string took in a step, not the pluck's shape. Now the pluck is a full cycle at every key (and a wide pulse), darker at the top, more loss low down (to -20 dB 0.6-1.2 s, recording 0.2-1.2), a short slap of the string on the fingerboard (noise outside the loop, 50 ms: the recording's attack has it, a vertical band in its spectrogram; centroid at 50 ms 360-560 Hz against 280-680), the upright body, no pickups or amp. A triangle pluck was tried (rounder) and dropped: it notched the 4th partial.
- **Synth Bass 1 (38): a Minimoog Model D bass** (chosen by the user; no recording, set up as the programming guides set one: MusicRadar's Model D and Alchemy walk-throughs). The lowest oscillator a saw and loudest, two squares an octave up 5 cents either side, all drifting; the mixer driven into the 24 dB ladder (drive 2.2, a 100 Hz bump after), cutoff low (450 Hz at C4, half keyboard tracking) and emphasis low (0.15: more thins the bass), the filter contour opening 2.6 octaves and closing in 0.45 s to nothing, the loudness contour holding. Velocity (the Model D had none) opens the filter further; the mod wheel opens it. The first try had the squares as loud as the saw (a square-ish wave), 10 cents apart (deep beating up the keyboard) and the closed filter near 100 Hz on the low E.
- **Synth Bass 2 (39): an FM bass after the TX81Z's "Lately" bass** (chosen by the user). Only its outline is published (algorithm 2, sines bar one operator on the TX81Z's wave 5; Polynominal's page), so the values are our own: the carrier at the note, a modulator at the note into it whose index falls in about 0.3 s (the woody "dow"), and feeding that modulator one at the note with feedback (grit) and one at twice the note on a 50 ms envelope (the attack's click, standing in for wave 5). Velocity squared deepens the modulation, less index up the keyboard. A chorus was tried and dropped.

Role phrases at -18.1 LUFS (the bass target); C4 at velocity 1.0 at its level. Demos: `out/gm_v2/bass/` (`bass_round1/` the first pass, `bass_before/` the old ones), the A/B `bass/ab_real_then_gak_upright_finger_pick_slap_pop.wav`, the slap's waveform pictures before and after `bass/slap_waveforms_*.png`.

## 6. Strings (40-47)

### References

| Reference | What | Program |
| --- | --- | --- |
| VSCO-2 CE (CC0, `D:/12_library/gak/reference/strings`; measured only) | solo violin, arco with vibrato, 15 notes G3-C7, loud | 40 (and 110) |
| VSCO-2 CE | viola section and cello section, sustained with vibrato, 13 notes each; solo contrabass, 13 notes | 41, 42, 43 |
| VSCO-2 CE | violin section tremolo (10 notes) and pizzicato (11 notes) | 44, 45 |
| VSCO-2 CE | concert harp, 21 notes | 46 |
| VCSL (CC0) | eight timpani at several tunings, hit hard, 34 hits | 47 |

VSCO-2's viola, cello, contrabass, tremolo and pizzicato files are named an octave below the pitch they sound (the solo violin and the harp are named at pitch); every note was keyed by its measured pitch. No solo viola or cello is in either library, so the sections stand in for them.

### The bowed strings (40-43)

Sustained notes measured with a new analysis (`sus.py` in the session scratchpad: attack time, steady harmonics, a body curve pooling the harmonics into third-octave bands by absolute frequency, vibrato rate and depth from a pitch track). Attack and vibrato were already right (violin 5-6.5 Hz, ±13-28 cents; sections about 5 Hz). Two things weren't:

- **The body.** The recordings' harmonics jump note to note (a violin body's dense modes, which the vibrato sweeps through), and the violin holds a "bridge hill" at 2-4 kHz; ours fell off smoothly. `_bowed_body`: the violin's modes from the literature (the air mode near 275 Hz, the corpus modes near 405, 460 and 540 Hz, narrower ones to 1.4 kHz) as nine narrow EQ peaks and dips, scaled for the larger instruments (viola 0.85, cello 0.4, contrabass 0.24), and the bridge hill (2.6 kHz on the violin). Three resonators in a row were tried first: a resonator crossfades the dry sound away, so above its last mode the highs fell by up to 18 dB.
- **The low fundamental.** The body hardly radiates below its air mode, so the lowest string's fundamental is weak (the violin's G3 28 dB under its 3rd, the viola's C3 and the contrabass's lowest notes similar); ours was the strongest partial. A steeper, resonant high-pass near the air mode (and a gentle second one) thins it, though the violin's G3 is still stronger than the recording's.

Body curves then matched within a few dB, but the user heard them as artificial. A second pass looked at how the sound moves rather than its average spectrum (`dyn.py`, `onset.py`, `onpic.py` in the session scratchpad):

- **The waveform.** Ours was one sharp spike per period (a saw and a narrow pulse, every harmonic in phase) with flat stretches between; the recording's energy is spread through the period in an irregular shape. A real body has hundreds of modes, which scatter the harmonics' phases.
- **Harmonic movement.** The recording's harmonics each rise and fall 3-5 dB with the vibrato, some in step with it and some against (each sits on a different slope of the body's response); ours moved 1-2 dB, all together (an amplitude LFO).
- **Vibrato.** The player's rate wanders (cycle-to-cycle spread about 5%) and the depth breathes (10-20%); ours was a steady sine (1-2%).
- **The attack** (the user: "the start of the sound is different and pretty crucial"). The recording's first 20-40 ms is a quiet, rough scratch: no settled pitch, noise within 7-9 dB of the tone, the level -9 dB at 0 ms, -4.5 at 20, -0.6 at 40; the clean Helmholtz motion grows out of it. Ours was clean and periodic from the first period, simply faded in (noise -22 dB). The sections (viola, cello) take longer (noise within 5-12 dB for 60-100 ms, the cello's pitch unsettled 40-60 ms), the contrabass rises over 100-200 ms and keeps its rosin rasp (noise about -16 dB) throughout.
- **Steady noise.** Once settled the recording is clean (-32 to -45 dB between harmonics); ours hissed at -30. Ours also brightened through the note (an envelope on the cutoff), the recording doesn't.

The engine gained a `body` effect (`docs/synth.md`): 64-96 seeded band-passes spread across the body's range, a dense irregular response, per patch. `_bowed` rebuilt on it: the body (Q 40 on the violin and viola, 25 and 20 on the cello and contrabass, whose narrow low modes would otherwise leave fundamentals in the gaps, with some dry kept), the signature EQ modes kept at a lower depth; a white-noise scratch on its own fast envelope (22-80 ms by instrument) with random pitch slips under it (a `random` LFO at 230 Hz on the pitch, faded by the same envelope), so the first periods come irregular; slower attacks; the hair hiss 8 dB lower; no amplitude LFO or cutoff swell; the vibrato's rate wandering (a smooth LFO on `lfo1.rate`), its depth breathing (a smooth LFO via the vibrato row) and a couple of cents of pitch shiver. Measured on the violin: the attack's level -10, -4.6, -1.3 dB at 0, 20, 40 ms and its noise -11, -19, -27 dB (recording -9.3, -4.5, -0.6 and -9, -20, -29); vibrato 15-16 cents with 4% rate and 13% depth spread; harmonics moving 1-4 dB each on its own. Viola, cello and contrabass take their recordings' attack timing and noise; tone curves within a few dB to about 3 kHz (somewhat darker above). Some violin notes come out brighter than the recording where a body peak lands on their upper harmonics. The fiddle (110) uses the same model.

**Note to note.** Measured chromatically after the first commit: the body's peaks made one violin note (C#4) stand out by 9 dB, and the bowed programs got 10-17 dB louder from the bottom of their range to the top where the recordings stay level. Each now has `key_levels` (a smooth curve, and a local dip for a note standing out), leaving about 1 dB of unevenness.

### The rest

- **Tremolo (44)**: unchanged: the section's level flutters 6-10 dB at irregular rates, ours 6-11 dB, the brightness alike.
- **Pizzicato (45)**: rebuilt on the guitars' string (`_PIZZ` in `_eguitar`; the user's idea). Against the recordings the old one had a rumble under the note (the pluck's DC ringing in the loop), one identical spike a period, upper partials still there at 0.6 s, and it was a single pluck, where the section's players land over 20-120 ms with left and right unrelated. Now a wide fingertip pluck with flesh noise, a lossy string (fb 0.986, damped at 1.8 kHz) with a high-pass at 190 Hz, the `body` effect (broad, Q 10, its seed the most even of 400 over the fundamentals), and two slow choruses as the other players, 4-60 ms late (one string stays dry and on time, so it still plays tightly). -20 dB in 125-310 ms (recording 100-380); brightness within a third or so of the recording from D4 up, G3 duller at the pluck. Set 2.7 dB under the bank's loudness.
- **Harp (46)**: a little less sustain in the middle (to -40 dB 2.3-3.9 s, recording 1.9-3.5).
- **Timpani (47)**: the modes at the measured ratios (1, 1.47, 1.93, 2.38, 2.65, 3.15, 3.65; ours had been 1, 1.5, 1.98, 2.44, 2.94, 3.42), a louder, brighter strike of short-lived modes and a mallet click over a quieter ring: the envelope now 9 dB down at 0.1 s, 13-15 at 0.3 s, about 42 at 2.5 s (recordings 6-13, 11-23, 42-58); it had rung 20 dB down only at 2 s.

Role phrases at -16.3 LUFS (pizzicato -19). Demos: `out/gm_v2/strings/` (and `strings_before/`), the A/B `strings/ab_real_then_gak_violin_viola_cello_bass_trem_pizz_harp_timpani.wav`.

## 7. Ensembles (48-55)

References, measured only: VSCO-2's violin section sustained (CC0, 11 notes, named an octave low; `D:/12_library/gak/reference/strings/Violin_Section_susvib`), with its viola and cello sections from section 6; VocalSet (CC BY 4.0, zenodo 1193957; 180 of its files, 20 trained singers holding and scaling ah, oh, oo; `D:/12_library/gak/reference/vocalset`). The choir datasets found are non-commercial or very large, so the group is ours and the voice is measured.

- **String Ensemble 1 and 2 (48, 49), tremolo (44): `_section`.** The old ones rolled off smoothly (no body) and dark, their sides alike (0.3-0.5 against the violins' 0.1). Three groups of three players, each group with its own vibrato, tuning, place and entry, through a broad `body`; the tone within a few dB of the violin section from 400 Hz to 8 kHz, brightness alike across the keyboard, harmonics 12-14 cents wide (recording 10-13), left and right unrelated above 2 kHz and half alike below (the viola and cello sections' way, and safe in mono). 49: slower, darker. 44 keeps its measured flutter on the new section.
- **Choir Aahs (52), Voice Oohs (53): `_singers`.** Three groups with their own vibrato (the singers': 5.2 Hz, +-28 cents held straight, +-65-75 singing out, the rate wandering 15-20%), breath, more at the start; the vowels brought to the measured ones (ah: the first two formants run together at 800-1100 Hz and fall steeply, where the old had a hole at 1 kHz; oo: 25-40 dB down from 1.3 kHz, where the old let through far more).
- **Orchestra Hit (55)**: no free recording (the famous one is sampled from a record), so an original built from the bank's parts: strings and brass over three octaves on the root and fifth, the timpani's modes, a thump, a crash, played short into a big hall.
- **50, 51, 54** copy synths and are unchanged.
- **Key levels** on all of 44, 48, 49, 52, 53 (the formants swung the voices by 10-20 dB note to note): about 1 dB of unevenness left.
- **Levels.** The bank's measure for strings and brass is a held chord at -16.3 LUFS; the bowed solos (section 6) had been set with short notes and stood about 5 dB over it. Now by the chord; 52 and 53 at -14.5 on the same chord.
- **`body` gained `wide_hz`** (1 kHz): below it both sides are alike. Without it some violin notes lost nearly all their fundamental in mono.
- **Denormals**: the native engine now flushes them to zero while it renders (`native/src/flush.h`). A `body` fading into silence cost 43% of a core, the EQs about 15 times their cost with sound.

Cost, native: 48 about 3% of a core for one note and 14% for eight, 52 and 53 about 3% and 20%. Demos `out/gm_v2/ensembles/` (and `ensembles_before/`), the A/B `ab_section_real_old_new.wav`.

## 8. Brass (56-63)

References: VSCO-2 (CC0, measured only, `D:/12_library/gak/reference/brass`, 157 files named an octave low): trumpet held, with vibrato, with harmon and straight mutes; tenor trombone, tuba, horn held; two to four loudnesses each. No free section recording.

What the recordings show (`brs.py`, `onpic.py` in the session scratchpad):

- **The wave is one narrow spike a cycle**, every harmonic in phase (the lips let through a short puff). Ours was a saw with a second step in mid-cycle.
- **Brightness is loudness.** The harmonics stay level up to a break that hardly follows the note, then fall steeply: loud trumpet about 1.4 kHz, trombone 0.9, horn and tuba 0.6; soft, an octave or more lower (trumpet C4 centroid 880 to 1,510 Hz soft to loud; ours had moved 1,070 to 1,270).
- **The attack**: a puff of breath gone in 30 ms, the pitch 30-85 cents flat and locked in by 60-90 ms, the brightness arriving 60-150 ms after the loudness. Held notes are nearly steady.
- **The harmon mute**: the fundamental, a hole to about 1.5 kHz, a buzz at 2-3 kHz and again near 5.

Built: `_horn` on a narrow pulse through a 24 dB low-pass on velocity, the bell's high-pass, a quiet unfiltered `edge` at loud velocities, the attack as measured, small wandering vibrato, a light `body` for the bell and room. Trumpet C4 centroid now 790 to 1,570 Hz soft to loud, trombone D3 460 to 910 (recording 430 to 940), horn D3 470 to 700 (390 to 630), tuba F2 240 to 530 (230 to 600). Trumpet (key 74) is still somewhat brighter than the recording. The muted trumpet (59) is the harmon mute on the same model, through EQs (centroid C4 1,630 to 3,530 Hz; recording 870 to 2,410). **Brass Section (61)**, `_brass_section`: three pairs of these players with their own tuning, place, vibrato and entry. 62 and 63 copy synths and are unchanged.

**Second pass: the players.** The user heard them as good but missing "that elusive human quality". `hum.py` (movement inside held notes, checked on synthetic signals) and `ntn.py` (note to note) measured it:

- **No two notes start alike.** Loud trumpet: 19 to 71 ms to speak, the pitch 70 cents flat to 5 sharp, 1.8 dB under full at 0.1 s and growing; the horn 39 to 110 ms, the tuba 4.7 dB under. Ours were the same within a few ms and cents, at full level at once. Now each note draws its own speed, scoop, breath and brightness (`random`, and two `random` LFOs so slow they hold one value a note), and grows into its level.
- **Held notes are plain but alive.** The players' breath moves level and brightness together (0.4-0.9 dB, 40-95 cents below 3 Hz), each harmonic drifts by 1-2.5 dB on its own, the lips' cycles differ by 0.1-0.6% in length and 0.1-0.35 dB in strength, and there is almost no vibrato. Ours had a steady vibrato and little else. Now a slow breath LFO on level and cutoff, a fast random LFO on pitch and strength (`lips`), a faint sliding reflection (a chorus) as the player moves, and only a late, small vibrato; what vibrato there is swings level and brightness with the pitch, as the trumpeter's does (7 cents, 1 dB).
- **The mod wheel** brought 0.8 octave of brightness; the demo raised it in one step, a sudden jump in the last note. Now 0.3, and the demo moves it over half a second and shapes the line's dynamics.

The section (61) takes the same: each pair its own scoop, the entries varying.

Levels by the held chord (-16.3 LUFS). Demos `out/gm_v2/brass/` (and `brass_before/`), the A/B `ab_brass_real_old_new.wav`.

## 9. Reeds (64-71)

References (all CC0, measured only, `D:/12_library/gak/reference/reeds`): VCSL's saxello (64) and tenor sax (66), Karoryfer's Weresax (alto, 65; every note soft and loud, twice) and Bear Sax (baritone, 67), VSCO-2's oboe (68), bassoon (70) and clarinet (71), held and with vibrato. The VSCO-2 and VCSL files and both Karoryfer sets are named an octave low. No free English horn (69): scaled from the oboe.

- **Saxes**: strong to a break at 600-800 Hz whatever the note, then a nearly level buzz to 5 kHz which playing louder mostly lifts, thinning out above the register break. **Oboe, bassoon**: a fixed resonance (about 1.2 kHz, 0.5 kHz) the notes pass through, the fundamental weak below it; loudness changes little. **Clarinet**: odd harmonics alone (the even 30-50 dB down) to about B4, then both. Ours had been brighter than the recordings almost everywhere (clarinet D4 1,375-1,720 Hz against 400-860).
- **The players** are steadier than the brass (the breath moves them 0.15-0.5 dB), play held notes without vibrato, and vary as much at the start: tenor 15-51 ms to speak, oboe 30-92, clarinet 41-122. Ours all started within a millisecond or two of each other.

Built on the brass model, now `_wind` (`_REED` the shared settings): the reed's pulse (a square for the clarinet, with the even harmonics coming in over the break, `even`), the buzz as the `edge` layer with its own fade up the keyboard, each note's own start. Brightness soft to loud: alto C#4 1,330 to 1,830 Hz (recording 1,390 to 1,915), tenor D4 1,065 to 1,490 (1,065 to 1,590), bassoon G3 600 to 680 (580 to 710). The baritone's lowest notes are a little less buzzy than the recording. The saxes' growl stays on the mod wheel, with less vibrato under it. Key levels on all eight (the recordings are level or rise a little up the range).

Levels by the woodwinds' short melody (-16.3 LUFS). Demos `out/gm_v2/reeds/` (and `reeds_before/`), the A/B `ab_reeds_real_old_new.wav`.

## 10. The start of a blown note (brass and reeds)

The user: the sax lacks the "honk" at the onset, and the others their own degree of it. The held recordings are blown gently, so the tongued ones were fetched too (CC0, measured only, `D:/12_library/gak/reference/winds_staccato`: VSCO-2's oboe, bassoon, clarinet, trumpet, trombone, horn, tuba; VCSL's saxello and tenor; 456 files; Bear Sax's four loudnesses of short notes were at hand). `honk2.py` compares a tongued note, moment by moment, with the held tone of the same key; `cyc.py` draws it.

- **Sax, hard**: full buzz from the first cycle, about 90 cents flat (84 at 8 ms, 50 at 20, 16 at 40), the fundamental 3 dB back and harmonics 3-7 forward (nasal), noise within 3 dB of the tone for 15 ms and the first cycles barely alike (correlation 0.7-0.8), the level 3 dB over and settled by 100 ms. **Sax, soft**: 10-25 ms of a nearly pure hum, then the reed starts to beat and the buzz snaps on (harmonics 4-7 up 17 dB in 10 ms).
- **Clarinet**: the upper harmonics 4-8 dB forward for 65 ms, 25 cents flat. **Oboe**: a spit of high harmonics and noise (13 dB over their share) before the tone. **Bassoon**: mostly roughness.
- **Trumpet**: full brightness from the first cycles. **Trombone**: the fundamental first, then past its held brightness. **Horn**: 50 cents sharp, falling. **Tuba**: the pitch wandering either way.

Ours had brought every harmonic in together, nearly in tune, the brass dull for 60 ms. `_wind` now has a honk by velocity (`honk`, `honk_st` pitch, `honk_thin` the fundamental held back, `honk_nasal` a resonance at the break, `honk_cut`, `honk_edge`, `honk_rough`, `honk_over` the level; env4 and env5), a brightness that snaps on after a hum which softer playing lengthens (`hum_s`, `hum_soft`), attack times written for a hard note with softer ones slower (`soft_slow`), and the puff of noise past the filter for the oboe, bassoon and clarinet. Hard-tongued baritone, ours: 87 cents flat at 8 ms, 53 at 25, gone by 65; noise 2 dB under, the fundamental 4.7 dB back, 4.5 dB over at the peak. Fast notes are steadier for it: the weakest 0.1 s alto note 1.5 dB under a held one.

**More of it on the saxes.** The user approved the starts but wanted more brassy honk from the saxes. Their recordings hold the forward, nasal tone to 65 ms and more, where ours let go with the pitch by 25 (`honk_tone` now follows the longer env5), and it lies at 400-1,200 Hz, where ours had pushed the fizz above. `tone.py` then compared third octaves on the same keys: the held tone was off too (baritone 7-10 dB short at 2.5-4 kHz and 7 over at 1 kHz; tenor 6-12 short at 400-500 Hz; alto 5-7 over at 1.6-2.5 kHz). Each sax has its own EQ from that, now within about 5 dB of its recording over most of its range (the baritone to 4 kHz, held and tongued), and a `bark`: a burst of the harmonics near 400-1,200 Hz over the first 100 ms, by velocity, about one and a half times the baritone recording's strength. `out/gm_v2/sax_honk2/`.

`out/gm_v2/winds_honk/`: `ab_tongued_real_previous_new.wav`, `riffs_previous_then_new.wav`, the demos.

## 11. Pipes (72-79)

References, measured only (`D:/12_library/gak/reference/pipes`): VSCO-2's flute (held, vibrato, tongued) and piccolo, VCSL's alto recorder and ocarina (CC0); ten pan flute notes (pattingthestar, OpenGameArt, CC0); a shakuhachi note (CC0) and a solo, "Shika no tone" (public domain), and three clips of whistling (two public domain, one CC BY-SA 4.0) from Wikimedia Commons. Yancharkin's Bottle & Glass (CC BY-SA 4.0) turned out to be a struck bottle, so the blown bottle (76) has no recording: it is set from the ocarina (a hollow body of air too) with more breath.

- **Tone**: soft, near a sine; a low flute blown hard has its 2nd and 3rd harmonics at or over the fundamental, gone by C5 (`cutoff` by velocity on a pulse, with a sine `core` holding the fundamental up the range). Recorder and pan flute favour the odd harmonics; an ocarina and a whistle are sines (2nd harmonic 38-50 dB down).
- **The start**: the breath comes first (the pan flute 60-100 ms of air, the tongued flute's breath ahead of its fundamental), the tone speaks out of it, sometimes through the octave (over the fundamental by up to 14 dB 10 ms in, on some notes), the ocarina from about 45 cents flat, whistled notes from 50-130 cents either way. `edge.py` follows the fundamental, the octave, the twelfth and the breath. Ours had brought tone and breath in together, the same each time.
- **`_pipe`** replaces `_flute`: the tone and the breath on separate paths with their own envelopes, the octave `jump`, a chiff, the bend and the timing each drawn afresh for every note, a breath vibrato (level and tone more than pitch).
- **The breath is at the start, not under the note.** A steady noise layer reads as static however quiet: a real pipe's held air lies close to its harmonics, which cover it (flute held, between the harmonics: 2-4 kHz -39 dB, 4-8 kHz -47; ours had 4-8 kHz at -29). `gap.py` measures the hiss between the harmonics over time. The breath now has its own envelope, down to a trace (`breath_hold`). And it must not be a puff: `puff.py` follows air and tone in 10-20 ms steps, and a real flute's air swells in with its tone (held notes have no burst at all, tongued ones reach -29 dB and stay 60 ms), where ours jumped from nothing to -20 dB in 20 ms and fell at once. Now breath and chiff rise as slowly as the tone speaks, peak 8-10 dB lower on the flute, fade over about 0.35 s, and each note draws its own amount.
- **Octave**: the piccolo and whistle had sounded an octave over the key. General MIDI puts middle C on key 60; now at pitch.

The real flute and recorder get some 25-35 dB louder across their range; ours rise 2-2.5 dB an octave. Pan flute and bottle speak slowly, so their softest fast notes are weak (0.1 s at velocity 0.45: up to 11 dB under a held note). Demos `out/gm_v2/pipes/` (and `pipes_before/`).

## 12. Synth leads (80-87)

General MIDI's leads are the solo sounds of the 1970s and 80s, several by name Roland's. References, measured only (`D:/12_library/gak/reference/leads`): Legowelt's Minimoog pack (223 samples of a 1970s Model D; free to use, no formal licence) and five demos from synthmania.com (D-50 "Living Calliope" and "Breathy Chiffer"; MT-32 "Square Wave", "Doctor Solo", "Funny Vox"; no terms stated). Charang has no recording.

- **The Model D.** Its saw is ideal to 1 dB; the character is the filter: open within 10-30 ms, closing over 250-700 ms, a 10-20 dB peak walking down to the 4th or 5th harmonic. Held pitch moves about 2 cents. `_solo` (81, 86, 87) does this; ours had moved less, and settled brighter.
- **Free oscillators.** Our detuned pairs started every note in step, so every note cancelled at the same moment (the fundamental down by up to 20 dB). Oscillators gained `free` (`docs/synth.md`): a seeded random start phase each note. The second oscillator is about half the first's level, so the beat stays a few dB.
- **Square**: two pure squares (the old one's sub and moving width gave even harmonics; now about 70 dB down, the MT-32's 50).
- **Calliope**: a fundamental and a third harmonic (-9 to -19 dB), little else, two pipes 14 cents apart beating four times a second at C5, brighter for the first 0.1 s.
- **Chiff**: noise and the octave as loud as the note for 50 ms, the pitch from half a semitone flat and in place by 70 ms, then a round saw (-9, -15, -21, -27 dB).
- **Voice**: a saw through a throat that stays put (about 1.2 and 2.6 kHz), scooped into, +-11 cents of vibrato from the start.
- **Levels**: the short phrase at -16.3 LUFS; `LEAD_KEY_LEVELS` keeps each even to about 2 dB from C2 to C7.

Demos: `out/gm_v2/leads/` (and `leads_before/`).

## 13. Synth pads (88–95)

Measured on 17 recordings of the machines the names come from (synthmania.com; D-50, MT-32, Juno-106, JD-800, Jupiter-8, M1): energy by octave, width by octave, the filter's path over time, the bells' partials, the noise floor between partials. What they show, and the old pads lacked:

- **Two or three oscillators a few cents apart, not a thick stack.** The beating is slow and deep (Fantasia's fundamental swells 5–10 dB every 1.7 s) and never the same twice: `free` oscillators.
- **Fantasia's bell is a struck bar's:** the note, and a partial at 5.35 times it that is as loud on low notes. The pad is there within 20 ms, 8 dB down, and swells under it.
- **The sweep falls:** a resonant peak from about 5 kHz down to the fundamental in 4.5 s (the old one was a slow LFO).
- **The choirs stop at 2 kHz,** with most of their energy at 250–1000 Hz.
- **Halo's reference has a steady band of breath** at 1–3 kHz, 18 dB under. Ours is about 19 dB quieter than that (halved at the user's ear) and fades to half: a static layer under held notes is what the pipes were faulted for.

Metallic and halo have no Roland sound by those names; Future Pad and Deep Breath Pad stand in. Levels: a held chord at −16.3 LUFS, each pad evened up the keyboard (`PAD_KEY_LEVELS`).

Rendering a prototype before its trim is set clips the WAV, which looks like noise between the partials: check the peak first.

The old pads live on in the creative library (`addons/audio_kit/patches/creative/`): Glass Sunrise (88), Ember Drift, Neon Boulevard, Cloister Fog, Bowed Moonlight, Chrome Tide, Seraph Hall, Lighthouse Sweep (95).

Demos: `out/gm_v2/pads/` (and `pads_before/`).

## 14. Synth effects (96–103)

Measured on eight recordings (synthmania.com; MT-32 Ice Rain, Soundtrack, Atmosphere, Warm Bell, Echo Bell, Echo Pan; D-50 Soundtrack, Nylon Atmosphere). What they show:

- **Ice Rain** is a struck, dying tone under ticks at 7.7 a second, each a burst at 6–14 kHz and a glassy ping near 1.5–2 kHz. Each of our notes brings 2.6 a second, so a chord makes the shower; at 7.7 per note a chord became a steady hiss.
- **Soundtrack** sounds a fifth on every key. It takes half a second to arrive, is brightest then, and settles within about a second.
- **Atmosphere** is a nylon pluck about 5 dB over a pad that stays.
- **Warm Bell** (the guide for crystal) is harmonics 1, 2, 3, 6, 12 and 24, the 3rd and 6th in detuned pairs.
- **Echo Pan** answers on the other side 0.28 s later, nearly as loud.

Brightness, goblins and sci-fi had no recording. A stepped random LFO on a resonant filter clicks at each jump, so sci-fi's steps are drawn with a short glide.

Levels: a held chord at −16.3 LUFS, `FX_KEY_LEVELS` up the keyboard. Four old ones are in the creative library, the user's pick: Monsoon Window (96), Iron Horizon (97), Harp in the Mist (99), Bog Mumblers (101).

Demos: `out/gm_v2/synthfx/` (and `synthfx_before/`).

## 15. Ethnic instruments (104–111)

Real instruments only, at the user's request: no synths, sampled keyboards or modelled tones. In `D:/12_library/gak/reference/ethnic/`, measured only:

| Program | Recording | Licence |
| --- | --- | --- |
| Sitar | 26 notes, Dr Narayan Raikar (Discord SFZ GM Bank) | CC0 |
| Banjo | "ganjo", a six-string guitar banjo, 60 notes (sfzinstruments) | CC0 |
| Shamisen | an amateur's session (Freesound 365262) and a street player (721267) | CC0 |
| Koto | an amateur's session (Freesound 365242); single notes of a kayageum (pack 1534) | CC0 |
| Kalimba | VCSL's Kenyan one, 15 tines | CC0 |
| Bagpipe | IowaSpaceWizard's Great Highland bagpipe, all nine chanter notes, drones, a demo (Freesound pack 29644) | CC0 |
| Shehnai | a street player, alone (Wikimedia Commons, "Indian clarinet.ogv"); Bismillah Khan's SNA-20 recital for the high notes (archive.org) | CC BY-SA; CC BY-NC |

What they show:

- **Sitar:** the centroid rises after the pluck (C4: 1.0 to 1.9 kHz by 0.3 s) and the level holds for half a second. Two banks of the same harmonics, the upper one arriving late, and a boost sweeping down. The fundamental is 5–20 dB under the 2nd to 5th.
- **Banjo:** 40–75 dB/s off every harmonic at every key, so the loop loses far more per pass on low notes; the low strings' fundamental is 30 dB under the 3rd.
- **Shamisen:** a slap centred at 1–1.7 kHz lasting 30–50 ms; a low string's first three harmonics are 20–40 dB under the 4th to 8th.
- **Koto:** B 0.0002–0.0005; h1 4–15 dB/s, h5–10 35–50; 350–500 Hz from 0.3 s on.
- **Kalimba:** one partial, 16 dB down in 0.2 s and then slow; the 6.3x mode gone in 50 ms; neighbouring tines at −25 to −35 dB.
- **Bagpipe (second try):** the first was measured on a small Belgian bagpipe (FreePats') and sounded wrong. The Highland chanter is strong from 0.5 to 3 kHz, hollow at 3.4 and strong again from 4 to 8 (the first try was 20 dB short there); each note has its own spectrum, so it is a key-zoned table (`_CHANTER`), within about 3 dB of the recording. Notes are parted by 25–30 ms flicks to high G, E or D (env5, aimed by a free step LFO). Two tenor drones at A3, 0.4 Hz apart, and the bass at A2, about 4 dB under the chanter; they ring on 0.2 s past a note.
- **Shehnai (second try):** the first leaned on a band-limited recital whose drone hid the instrument: its fundamental was far too strong. The street player's is 15–25 dB under the 3rd and 4th harmonics: one band, 1.1–2.4 kHz, whatever the note, about 12 dB an octave either side (`_SHEHNAI`, a table per key; the low end 6 dB up for a phone-like recording). Slides of 20–40 ms between notes, a 40 ms scoop on blown ones, vibrato at 7 Hz that comes and goes (10–35 cents).

Levels: the short phrase at −16.3 LUFS; `ETHNIC_KEY_LEVELS` evens each out to about 2 dB over C2–C7. The fiddle (110) was done with the strings.

Demos: `out/gm_v2/ethnic/` (and `ethnic_before/`).

## 16. Percussive (112–119), and what struck sounds needed from the engine

In `D:/12_library/gak/reference/perc/`, measured only: VCSL's agogo, woodblock, toms, suspended cymbal and Nepalese hand bells (CC0), VSCO 1's giant drum (CC0), SASS-E's tenor steel pans (120 of its 13,313 strikes; CC BY-NC), a nagado taiko (Freesound 95624, CC BY), Simmons drums (Freesound pack 26582, CC0).

What the recordings do that a bank of decaying modes can't:

- **Bloom.** A steel pan's octave peaks about 30 ms after the strike and its 4th harmonic 30–100 ms, 20 dB stronger hard than soft; a suspended cymbal's 4 kHz band peaks after half a second. → `rise_s`.
- **Density.** A third of a drum's energy is in neither its modes nor noise: a slap gone in 2–25 ms and a shell and body at 0.05–0.25 s, each band at its own rate. A cymbal is all of that. → the `cluster` oscillator, 512 modes.
- **The beater.** A soft hit loses the top at a fixed frequency, not a multiple of the note. → `contact_ms`, longer when softer.
- **No two hits alike.** → `vary_db`, and clusters start anywhere in their cycles.
- **Backwards.** A reversed cymbal's bands swell at their own rates. → `reverse_s`.

All in both engines, in the Synth page's editor, and tested (`test_strikes`, `test_cluster`). `tools/gm_ref/strike_fit.py` solves a recording for its pitch drop, modes (by least squares, together) and the two clusters. The programs' octave bands are within 2–6 dB of the recordings through the first half second. The taiko stays two octaves down, as before; the agogo is an octave up (a real one's range).

After the first listen: the steel drums' stick brought up (the first 7 ms were 3-6 dB short) and their ring shortened; the woodblock's bright tick and long upper modes taken out, its knock building over 4 ms and dropping at once (the ring was what sounded metallic); the taiko and tom given 2-5 dB more in the first 20 ms, their first 2 ms darker, and set 1.3-1.5 dB over the family; the reverse cymbal 15 dB darker at 9 kHz, its bloom reversed too, so the shimmer melts away before the end (its grain already matched the recording's: the modulation of each band's envelope is the same).

Next users: the drum kit (section 18), an impact voice for the SFX page, drum sample kits.

Demos: `out/gm_v2/perc/`.

## 17. Sound effects (120–127)

In `D:/12_library/gak/reference/sfx/`, 21 Freesound recordings, all CC0, measured only: a Teisco guitar's slides, a woman's and a smoker's breaths, waves on a beach and a storm, robins close by, a Western Electric 500 and a W48 ringing, three helicopters, three halls applauding and two people clapping alone, a 9 mm, others and a .50 at ranges.

What they show, and what it took:

- **Nearly all are noises whose bands swell and die at their own rates.** Filtered noise has one envelope; a cluster has one a band but rings. → `blur`: each mode wanders in pitch by a share of its gap to the next, so a cluster goes from metal to noise. With decays of minutes it is steady noise of any colour (`_colored`).
- **Fret noise:** the windings ticking past make a pitch that follows the hand: 600 Hz to 1 kHz and back in 0.2 s, its harmonics to 5 kHz, twice in one slide.
- **Breath:** a hump at 500–1000 Hz, a shelf to 2.7 kHz, then 25 dB down.
- **Seashore:** flat from 125 Hz to 2 kHz, −8 at 8 kHz, the bands moving together over 6–8 dB; made deeper here (about 15 dB), two sets of waves 8 and 11 s long.
- **Bird:** whistles almost pure, 2.5–8.7 kHz: slides, warbles and repeated chips. The phrase is the bank's own, drawn as two curves.
- **Telephone:** gongs at 1320 and 1612 Hz with modes at 2.6, 4.7 and 7.2 times, 10–25 strokes a second, the clapper going between them (two grain streams half a gap apart: the new `delay_s`) and the gongs ringing on for a second.
- **Helicopter:** 13–20 blade passes a second, each slap 16–18 dB over the gap, loudest at 125–500 Hz; the tail rotor's lines at 68 Hz and up.
- **Applause:** a clap is up in 4 ms, down 7 dB every 5 ms; its peak is anywhere from 600 to 3000 Hz by the hands. The hall peaks at 1.6–2.2 kHz; its envelope moves as noise's does (99th percentile 8.4 dB over the median, here 7.4).
- **Gunshot:** flat for 20–40 ms, then 20 dB down with echoes at 46 and 118 ms; the tail narrows to 500–1500 Hz.

Levels: a held C4 at −19.5 to −21.5 LUFS, as the old ones; even over C2–C7. Demos: `out/gm_v2/sfx/`.

## 18. The drum kit (notes 35–81)

In `D:/12_library/gak/reference/drumkit/`, all CC0, measured only: three sampled kits (`rusty`, `franken`, `virtuosity`), VCSL's and FreePats' percussion, and Freesound recordings for the rest.

The old kit was the library's `kick`, `snare` and `hat` recipes: one hit each, scaled. Now each drum is a patch (`AKGeneralMidi._drum_hit`: `modes` with a pitch `drop`, a `fast` cluster for the slap, a `slow` one for shell and wires, a `beater`, a little room and a `push`).

- **Pitch and snap.** The first try sat lower than the recordings and was duller: tuned by the fundamental, which a real drum hardly has after the strike. Tuned by the overtones instead, with a shorter early part and less push. A drum is nearly all spike, so the push (a saturator) is what brings the body up; past about 2.5 dB it eats the snap.
- **Cymbals.** "Robotic followed by noise": too few modes, all alike, blurred to hide it. Resolved one by one, a real cymbal's resonances are 1000–1500 lines, unequal by 6–10 dB in groups with gaps between, each ringing its own time (more alike above 1.5 kHz), and none of them wanders. → `count` to 2048, `spread_db`, `group_hz`, `decay_spread`, and no blur.
- **No two hits alike.** Velocity reaches the patch in eight steps (a third number in a `bind` range), the patch voice's `hit` redraws a strike's random parts, and `stereo` keeps the cymbals' width. The live router renders five strengths and two takes of each, ahead of time with `prepare_drums`.
- **Hand percussion.** Bongos, congas and timbales as the drums; agogos and wood blocks from the percussive programs' models; the whistle is a tone the ball flicks 200 Hz flat 35 times a second, the guiro a ridge every 5–7 ms into a gourd at 1.6 kHz, the cuica a squeal bent by the thumb, the triangle a steel rod's twenty modes.
- **Without the native core** a crash of 1400 modes took minutes, so the patch voice thins clusters to 48 modes there (1–7 s a hit, within 2 dB).

Demos: `out/gm_v2/drums/` (three hits of the recording, then three of ours).

## Revisit: the string programs with stiffness

- **Harpsichord (6): rebuilt** on the guitars' string model, measured on VCSL's French harpsichord ("Normal", 28 notes D1-C6, named an octave low; CC0, `D:/12_library/gak/reference/vcsl/harpsichord_french_normal`). The recording is bright (2-3.5 kHz at 50 ms against the old 0.7-1.3 kHz in the bass and middle) and its upper partials ring long (3-13 dB/s in the bass and middle; the old 10-55). `_HPSD`: a quill's narrow pluck of fixed length (1.1 ms: brighter in the bass, where it is a smaller share of the period), little loss a pass (fb 0.997), very light damping, B 0.0001, a high-pass for the weak low fundamentals, no pickups, the soundboard EQ, a wider chorus for the two 8' choirs, the key-up click; the top shortened by a key-timed envelope; a -3 dB limiter for long notes piling up (the demo phrase peaked past +6 dBFS without it). `_eguitar` gained `fx` (extra effects) and `coupler` (the mod wheel's 4' choir). To -20 dB 1.6-2.7 s in the bass and middle (recording 1.5-4.6; the old ran into the held key), 0.64-1.1 s at the top (0.4-0.9). Still a cleaner pulse than the recording's grainy two-choir texture. C4 at velocity 0.66 at -19.5 LUFS, as the keys family.
- **Clavinet (7): unchanged.** The D6 recording's inharmonicity measures zero (at most B 0.00002), so stiffness would make it less like it.
- **Dulcimer (15)**: stiffness 0.00008 (thin steel strings; no recording).

## Prefix: done

Files `addons/audio_kit/bank/programs/gak_gm_<nnn>_<name>.tres`, resource names `gak_gm_<nnn>_<name>` (drum recipes `gak_gm_drum_<name>`).
