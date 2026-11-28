# The GM bank: 128 programs and the drum map

Goal: replace the starter bank (one patch per General MIDI family) with an original bank of 128 individual patches, one per GM program, plus the full GM drum map (notes 35–81) on channel 10, each made as well as GAK's engine allows. Original sounds only (GAK is Apache-2.0): no third-party patches, and Chris's converted library is not a source.

## Architecture

- **One sound model per family**, a static function in `AKGeneralMidi` (`addons/audio_kit/midi/general_midi.gd`) that builds a patch from a handful of parameters: `_organ` (tonewheel drawbars or pipe ranks), `_reed` (free reeds), `_epiano`, `_synth_bass`, `_strings`, `_brass`, `_lead`, `_pad`, `_fx`. Each program of the family is a variant: the model's parameters, plus a touch of its own where the instrument needs it (a comb, a formant filter, a grain cloud). Where one family holds two kinds of instrument (organs: tonewheels and pipes against free reeds) it has two models.
- **`AKGeneralMidi.program_patch(n)`** gives a program's patch: its own for programs in `REBUILT`, else its family's (`family_patch`). It applies `PROGRAM_TRIM_DB` (levels) and `BALANCE_DB` (the mix), names it `gm_<nnn>_<slug>` and seeds it with the program number.
- **Files.** `tools/make_bank.gd` writes each rebuilt program to `addons/audio_kit/bank/programs/<nnn>_<slug>.tres`, a family patch to `bank/patches/gm_<family>.tres` only while the family has programs left to rebuild (a fully rebuilt family's `families` entry is its first program), the drum recipes to `bank/drums/`, and `gm_bank.tres`, an `AKBank` whose `programs` lists the rebuilt programs. Stale files are removed. The Sound Lab, the library browser and the loop and speech labs list `bank/programs/` beside `bank/patches/`.
- **Levels.** One C4 note at velocity 1, held 1.5 s (pads swell slowly), peaks near −6 dBFS (`tools/measure_levels.gd` prints the trims), then `BALANCE_DB` lowers sustained, dense patches against percussive ones at the same peak, checked by rendering the GM fixtures and a multi-part arrangement through the bank (`tests/test_midi.gd`).
- **Listening.** `addons/audio_kit/tools/gm_listen.gd` renders a demo phrase per rebuilt program to `<out>/<n>_<slug>.wav` and prints the C4 peak, the phrase's peak and loudness, CPU, and warnings (silence, clipping, a mod wheel that changes nothing).
- **Conventions.** The mod wheel does something musical on every program (a tremolo on the electric pianos, rotor speed on tonewheel organs, bellows pressure or a hand wah on reeds, vibrato on leads, brightness or vowels on pads); velocity brightens and loudens; polyphony 8 (leads, basses) to 16 (keys, organs, pads, strings); effects are part of each patch (reverb sends are not used).

## Programs

| Family | Programs | Model | Status |
| --- | --- | --- | --- |
| Piano | 0–3 acoustic, 4–5 electric, 6 harpsichord, 7 clavinet | `_epiano` for 4–5 | 4, 5 done (batch 1); 0–3, 6, 7 next |
| Chromatic percussion | 8–15 | – | next (modal and partials oscillators) |
| Organ | 16–19 tonewheel and pipe, 20–23 free reeds | `_organ`, `_reed` | done (batch 1) |
| Guitar | 24–31 | – | next (the comb, now up to 0.9999) |
| Bass | 32–37 acoustic and electric, 38–39 synth | `_synth_bass` for 38–39 | 38, 39 done (batch 1); 32–37 next |
| Strings | 40–47 | – | next |
| Ensemble | 48–51 strings, 52–55 voices and hit | `_strings` for 48–51 | 48–51 done (batch 1); 52–55 next |
| Brass | 56–60 solo, 61 section, 62–63 synth | `_brass` for 61–63 | 61–63 done (batch 1); 56–60 next |
| Reed | 64–71 | – | next |
| Pipe | 72–79 | – | next |
| Synth lead | 80–87 | `_lead` | done (batch 1) |
| Synth pad | 88–95 | `_pad` | done (batch 1) |
| Synth effects | 96–103 | `_fx` | done (batch 1) |
| Ethnic | 104–111 | – | next |
| Percussive | 112–119 | – | next |
| Sound effects | 120–127 | – | next |
| Drums | channel 10, notes 35–81 | `drum_recipe` (17 lanes + `perc`) | lanes from the starter bank; the full per-note map is next |

### Batch 1 (the families synthesis does best): done, waiting for Chris's listening

| Program | Design |
| --- | --- |
| 4 Electric Piano 1 | Rhodes-like: FM body and tine (ratio 14), velocity bark, preamp drive, suitcase autopan, warm low-pass |
| 5 Electric Piano 2 | DX-style: brighter FM body and tine, a bell partial at ratio 4, chorus |
| 16 Drawbar Organ | 888000000 tonewheels, key click, scanner vibrato-chorus, slow rotary (mod wheel: fast), light tube drive |
| 17 Percussive Organ | 808400000 with a fading 2 2/3' percussion, click, slow rotary |
| 18 Rock Organ | 888800006, fast rotary (mod wheel: slow) with tube drive, saturation |
| 19 Church Organ | Pipe ranks: stopped 16' flute, saw principals 8' and 4' with a celeste, 2' and mixture sines, chiff, slow speech, a cathedral hall |
| 20 Reed Organ | Harmonium: two soft pulse reeds (8' and 4'), dark low-pass, bellows tremolo, breath |
| 21 Accordion | Musette: three reeds −14/0/+15 cents, body resonance, bellows tremolo |
| 22 Harmonica | One reed, breathy, scoop into each note, delayed vibrato; the mod wheel cups the hands (a formant wah) |
| 23 Tango Accordion | Bandoneon: reeds at 8' and 16', no musette, nasal body |
| 38 Synth Bass 1 | Saw, detuned saw and sub square through a driven 24 dB ladder with a velocity-deepened blip |
| 39 Synth Bass 2 | Rubbery: swept pulse through a resonant 12 dB ladder, saturation |
| 48 String Ensemble 1 | Stacked unison saws with an octave, high-pass and 24 dB low-pass, slop, drift, vibrato, hall |
| 49 String Ensemble 2 | The same, slow and dark (slow strings) |
| 50 Synth Strings 1 | String machine: saw and octave saw through the ensemble effect |
| 51 Synth Strings 2 | Juno-style PWM strings with octave, two choruses |
| 61 Brass Section | Stacked saw and pulse, a stages swell with blat, scoop, voices across the field, hall |
| 62 Synth Brass 1 | Snappy poly saw stab: filter envelope to sustain, unison, chorus |
| 63 Synth Brass 2 | Slower, darker detuned swell with PWM, ensemble |
| 80 Lead 1 (square) | Two squares (one width-swept) and a sub, mellow low-pass, delayed vibrato |
| 81 Lead 2 (sawtooth) | Stacked and detuned saws with a sub, driven ladder, chorus, dotted echo |
| 82 Lead 3 (calliope) | Triangle and octave sine with breath pitched by a note-tuned comb, wide wobbling vibrato |
| 83 Lead 4 (chiff) | Soft square with a breath chiff and a pitch blip at each note |
| 84 Lead 5 (charang) | Plucked, overdriven saws: a comb for the pick, waveshaper, mid boost |
| 85 Lead 6 (voice) | Buzzy stack through the formant filter, the vowel opening with each note and on the mod wheel |
| 86 Lead 7 (fifths) | Two saws a fifth apart through a ladder |
| 87 Lead 8 (bass + lead) | Saw with a saw and a sine an octave down, punchy filter blip, drive |
| 88 Pad 1 (new age) | An FM bell strike over a pad swelling in beneath it |
| 89 Pad 2 (warm) | Detuned saws and a sub, a dark low-pass swelling open, drift, ensemble |
| 90 Pad 3 (polysynth) | Brassy poly saw and pulse with a filter envelope, slop, chorus |
| 91 Pad 4 (choir) | Alto formants on a buzzy stack, the vowel drifting, ensemble, hall |
| 92 Pad 5 (bowed) | Bow noise ringing a long damped comb (bowed glass) over a soft triangle |
| 93 Pad 6 (metallic) | Inharmonic FM pairs swept slowly, a frequency shifter beating left against right, phaser |
| 94 Pad 7 (halo) | High soprano "ee" formants, a shimmer octave, a huge hall |
| 95 Pad 8 (sweep) | Resonant saw pad with a slow free filter sweep, phaser |
| 96 FX 1 (rain) | A grain cloud of falling pings (perc grains, pitch spray, stereo) over a soft pad and hiss |
| 97 FX 2 (soundtrack) | Dark cinematic swell: low saws and a digital table, slow filter, long echoes |
| 98 FX 3 (crystal) | High inharmonic FM bell with a sparkle of grains, ping-pong echoes |
| 99 FX 4 (atmosphere) | A plucked comb string over a breathy pad (parallel filters) |
| 100 FX 5 (brightness) | Bright, airy stack, high-pass, exciter, shimmer octave |
| 101 FX 6 (goblins) | Eerie swell: random wandering formants, sagging pitch, a frequency shifter with feedback |
| 102 FX 7 (echoes) | Soft plucky saw drowned in ping-pong and cross echoes |
| 103 FX 8 (sci-fi) | FM voice with random index and filter jumps, a swept frequency shifter with feedback, a stutter on the mod wheel |

### Batch 1 measurements

- Levels: every rebuilt program's C4 note within 1.5 dB of −6 dBFS plus its balance trim; in the role phrases of `test_bank_balance` all 43 sit within 7 LU of the median (most within 2). In `groove_meter_pedal.mid` the synth bass (38) sits about 6 LU under the electric piano (4) by loudness, which weights bass down; the kick, still a starter drum, is the loudest part.
- CPU (native, `gm_listen.gd`): 0.2–1.8% of a core per voice, 0.1–2.2% fixed per playing patch (its effects). Heaviest voices: FX 2 soundtrack 1.8%, rock organ 1.6%, FX 7 echoes 1.3%, new age pad 1.3%. The string ensembles were cut from stack 3 × unison 4 to stack 2 × unison 3 (about 0.7–0.8% a voice) since GM files hold big string chords.
- Spectrogram pass over the demos: no silence, no runaway levels; every mod-wheel routing changes the sound. Single notes sit at −6 dBFS, so four-note chords pass full scale before a song's master: the demo WAVs are brought under −1 dBFS.
- For Chris's ears: the harmonica's wah and scoop, the church organ's chiff and ranks, the bowed pad's comb noise (it may want less hiss), the charang's drive, and whether the balance trims suit real GM files.

## Next

Batch 2, the acoustic families: pianos (0–3, 6, 7), chromatic percussion (8–15), guitars (24–31), basses (32–37), solo strings (40–47), voices and hit (52–55), solo brass (56–60), reeds (64–71), pipes (72–79), ethnic (104–111), percussive (112–119), sound effects (120–127), and the drums (a recipe per note 35–81 rather than 17 lanes). These lean on the modal and partials oscillators, sample layers, key-up envelopes and the comb (whose feedback now reaches 0.9999, long enough for guitar and harp notes). Each family that becomes fully rebuilt loses its family patch.
