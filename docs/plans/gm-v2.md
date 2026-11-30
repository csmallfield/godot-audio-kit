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

## Prefix: done

Files `addons/audio_kit/bank/programs/gak_gm_<nnn>_<name>.tres`, resource names `gak_gm_<nnn>_<name>` (drum recipes `gak_gm_drum_<name>`).
