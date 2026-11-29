# The GM bank: 128 programs and the drum map

Goal: replace the starter bank (one patch per General MIDI family) with an original bank of 128 individual patches, one per GM program, plus the full GM drum map (notes 35–81) on channel 10, each made as well as GAK's engine allows. Original sounds only (GAK is Apache-2.0): no third-party patches, and Chris's converted library is not a source.

## Architecture

- **One sound model per family**, a static function in `AKGeneralMidi` (`addons/audio_kit/midi/general_midi.gd`) that builds a patch from a handful of parameters: `_organ` (tonewheel drawbars or pipe ranks), `_reed` (free reeds), `_epiano`, `_synth_bass`, `_strings`, `_brass`, `_lead`, `_pad`, `_fx`. Each program of the family is a variant: the model's parameters, plus a touch of its own where the instrument needs it (a comb, a formant filter, a grain cloud). Where one family holds two kinds of instrument (organs: tonewheels and pipes against free reeds) it has two models.
- **`AKGeneralMidi.program_patch(n)`** gives a program's patch (`_program`, its family's model). It applies `PROGRAM_TRIM_DB` (levels) and `BALANCE_DB` (the mix), names it `gm_<nnn>_<slug>` and seeds it with the program number.
- **Files.** `tools/make_bank.gd` writes each program to `addons/audio_kit/bank/programs/<nnn>_<slug>.tres`, each drum recipe to `bank/drums/<note>_<slug>.tres` and `gm_bank.tres`, an `AKBank` listing them (`families`: each family's first program). Stale files are removed. (Until batch 3 a family patch stood in under `bank/patches/` for programs not yet rebuilt.) The Sound Lab, the library browser and the loop and speech labs list `bank/programs/`.
- **Levels.** One C4 note at velocity 1, held 1.5 s (pads swell slowly), peaks near −6 dBFS (`tools/measure_levels.gd` prints the trims), then `BALANCE_DB` lowers sustained, dense patches against percussive ones at the same peak, checked by rendering the GM fixtures and a multi-part arrangement through the bank (`tests/test_midi.gd`).
- **Listening.** `addons/audio_kit/tools/gm_listen.gd` renders a demo phrase per rebuilt program to `<out>/<n>_<slug>.wav` and prints the C4 peak, the phrase's peak and loudness, CPU, and warnings (silence, clipping, a mod wheel that changes nothing).
- **Conventions.** The mod wheel does something musical on every program (a tremolo on the electric pianos, rotor speed on tonewheel organs, bellows pressure or a hand wah on reeds, vibrato on leads, brightness or vowels on pads); velocity brightens and loudens; polyphony 8 (leads, basses) to 16 (keys, organs, pads, strings); effects are part of each patch (reverb sends are not used).

## Programs

| Family | Programs | Model | Status |
| --- | --- | --- | --- |
| Piano | 0–3 acoustic, 4–5 electric, 6 harpsichord, 7 clavinet | `_piano` (0–3, 6, 7), `_epiano` (4–5) | done (4–5 batch 1, the rest batch 2) |
| Chromatic percussion | 8–15 | `_mallet` | done (batch 2) |
| Organ | 16–19 tonewheel and pipe, 20–23 free reeds | `_organ`, `_reed` | done (batch 1) |
| Guitar | 24–31 | `_string` (`_guitar`) | done (batch 2) |
| Bass | 32–37 acoustic and electric, 38–39 synth | `_string` (`_bass`) for 32–37, `_synth_bass` for 38–39 | done (38–39 batch 1, 32–37 batch 2) |
| Strings | 40–47 | `_orchestral` (`_bowed`, `_strings`, `_string`, `_timpani`) | done (batch 2) |
| Ensemble | 48–51 strings, 52–55 voices and hit | `_strings` for 48–51, `_voices` (`_choir`, `_orchestra_hit`) for 52–55 | done (48–51 batch 1, 52–55 batch 2) |
| Brass | 56–60 solo, 61 section, 62–63 synth | `_horn` (`_solo_brass`) for 56–60, `_brass` for 61–63 | done (61–63 batch 1, 56–60 batch 2) |
| Reed | 64–71 | `_woodwind` (`_reeds`) | done (batch 2) |
| Pipe | 72–79 | `_flute` (`_pipes`) | done (batch 2) |
| Synth lead | 80–87 | `_lead` | done (batch 1) |
| Synth pad | 88–95 | `_pad` | done (batch 1) |
| Synth effects | 96–103 | `_fx` | done (batch 1) |
| Ethnic | 104–111 | `_ethnic` (`_string`, `_bowed`, `_woodwind`, a modal kalimba) | done (batch 3) |
| Percussive | 112–119 | `_percussive` (modal banks, pitch drops, a noise swell) | done (batch 3) |
| Sound effects | 120–127 | `_sound_fx` (noise, grains, LFO gates, recipes) | done (batch 3) |
| Drums | channel 10, notes 35–81 | `drum_recipe` (a recipe per note: library sounds and recipes of the same voices), `DRUM_CHOKE` | done (batch 3) |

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

### Batch 2 (the acoustic families): in progress

Programs here are committed family by family; Chris listens before anything is merged.

| Program | Design |
| --- | --- |
| 0 Acoustic Grand Piano | Two banks of stretched partials (B 0.0004; 24 and 12 partials, the second 1.2 cents sharp: a note's strings beating), a decaying saw under C3 where partials run out, a low-pass opened by velocity and closing as the note decays, a hammer knock (click recipe as a sample layer, velocity-sensitive), a two-stage decay shortening up the keyboard (a stages envelope with `time_key`), a damper thud at the key-up, a soundboard (resonator) and a short room |
| 1 Bright Acoustic Piano | The same, harder hammers (brighter partials and knock), an exciter, a presence lift, less room |
| 2 Electric Grand Piano | CP-70-like: 16 partials more stretched (short strings, B 0.0016), shorter, no soundboard, a pickup mid bump, chorus |
| 3 Honky-tonk Piano | The two banks 13 cents apart at equal level (an out-of-tune upright's beating), a tinny mid, a small room |
| 6 Harpsichord | A quill's saw-and-noise burst into a note-tuned comb at 0.9985, damped little; a jack click at the key-up; a light chorus for the two 8' choirs; almost no velocity; the mod wheel couples a 4' (an octave pulse in the burst) |
| 7 Clavinet | A pulse burst into a comb at 0.996 through a bright pickup tone, high-pass tracking the key, velocity brightening the string, the yarn's thock at the key-up; the mod wheel is an envelope wah (resonant low-pass swept up per note) |
| 8 Celesta | Modal bars tuned 1:4:9.9 an octave up, mostly fundamental, a felt knock, a resonator box |
| 9 Glockenspiel | The `bar` material (untuned overtones) an octave up, hard mallet, long ring |
| 10 Music Box | A cantilever tine's modes (1, 6.27, 17.55) an octave up, a mechanism tick, a slowly wavering drum speed |
| 11 Vibraphone | Aluminium bars tuned 1:4:10, soft mallets, a damper (0.35 s release), the motor's free tremolo; the mod wheel runs the motor faster and deeper |
| 12 Marimba | Rosewood 1:3.92:9.24, soft mallets, a tube resonator, decays shortening up the keyboard |
| 13 Xylophone | Hard wood tuned to the twelfth (1:3) an octave up, hard mallets, short and dry |
| 14 Tubular Bells | A tube's modes ((2n+1)² series) placed so modes 4–6 give the key as their virtual pitch (the strike note), long and metallic |
| 15 Dulcimer | A hammer's burst into a note-tuned comb at 0.9975 plus a partials bank 7 cents off (the course's other string beating), chorus |
| 24 Acoustic Guitar (nylon) | `_string`: a triangle pluck into a comb at 0.998 damped at 2.6 kHz, a soft finger click, a fret squeak at the key-up, a warm body (resonator at 98/200/420 Hz), a room |
| 25 Acoustic Guitar (steel) | A saw pluck, comb at 0.9988 damped at 5.5 kHz (bright, long), a pick click, a bigger body with a presence lift |
| 26 Electric Guitar (jazz) | Dark neck pickup (low-pass 2.2 kHz, comb damped at 2.2 kHz), a warm tape-saturated amp |
| 27 Electric Guitar (clean) | Single coil: bright comb, chorus and a spring reverb |
| 28 Electric Guitar (muted) | Palm mute: comb at 0.993 damped at 2 kHz, a 0.8 s decay, the pick up front, a mid lift |
| 29 Overdriven Guitar | The comb at 0.9993 with a sustain into a soft-clipping tube stage, tape, a cabinet EQ |
| 30 Distortion Guitar | Comb at 0.9995 into a lopsided fuzz (chow) and a hard clipper, a scooped cabinet |
| 31 Guitar Harmonics | Touched nodes: a partials bank (1, 1.5, 2, 3) an octave up, ringing; chorus, a dotted echo, a hall |
| 32 Acoustic Bass | Upright: a triangle finger pluck into a comb at 0.996 damped at 1.1 kHz, a thump, a woody body, a sine under the string, a quick fall |
| 33 Electric Bass (finger) | Comb at 0.998 damped at 1.8 kHz, a sustaining sine under it, a little sustain |
| 34 Electric Bass (pick) | Brighter (3.8 kHz damping), a clack on each note |
| 35 Fretless Bass | Legato with glides, a 0.6-semitone slide into each note, darker and singing |
| 36 Slap Bass 1 | A thumb slap: bright comb (6 kHz), velocity much brighter, a thump, an exciter, a smile EQ |
| 37 Slap Bass 2 | Popped: a pulse pluck, brighter still (8 kHz), more click and exciter |
| 40 Violin | `_bowed`: a saw (Helmholtz motion) with a narrow pulse (bow grit), bow hair (pink noise) and a scratch at each stroke (velocity), a 24 dB low-pass swelling with the bow and opened by velocity and aftertouch, the finger landing a quarter-tone flat for 60 ms, delayed vibrato with drift and slop (the mod wheel deepens it), a body resonator (290/480 Hz and the 2.8 kHz bridge hill), a hall |
| 41 Viola | The same, darker, body 230/390/2200 Hz |
| 42 Cello | Body 110/210/1500 Hz, slower bow, slower vibrato |
| 43 Contrabass | Body 62/120/900 Hz, slowest, little vibrato |
| 44 Tremolo Strings | The ensemble model with two amp LFOs (a smooth random at 13 Hz and a triangle at 12) and bow noise: uneven fast bowing |
| 45 Pizzicato Strings | `_string`: a triangle pluck into a comb at 0.995 damped at 2.2 kHz, short, a body, a chorus for the section, slop, a hall |
| 46 Orchestral Harp | `_string`: a finger pluck into a comb at 0.9992, a 1.6 s release (strings ring on), a soundbox, a hall; polyphony 24 |
| 47 Timpani | Modal: a tuned membrane's modes (1, 1.5, 1.98, 2.44, 2.94 ...), a second bank brought by velocity (a short low thud and upper modes), a felt strike, the pitch 0.35–0.6 semitone sharp at the strike settling over 150 ms, a hall; the mod wheel is a harder mallet |
| 52 Choir Aahs | `_choir`: stacked saws through two formant filters in parallel, tenor and soprano, the source crossfading between them up the keyboard (men low, women high), breath, delayed vibrato, drift and slop, ensemble, a hall; the mod wheel moves the vowel |
| 53 Voice Oohs | The same on "oo" with pulses, softer and darker |
| 54 Synth Voice | Robotic: wide unison, no vibrato or drift, the vowel opening on an envelope, the raw carrier under the formants, a fast ensemble |
| 56 Trumpet | `_horn`: a saw and a pulse through a 24 dB low-pass swept by a stages envelope that overshoots at the attack (the blat; more and faster with velocity), the lips scooping up half a semitone, breath, a bell resonance at 1.3 kHz, delayed vibrato, a hall; aftertouch and the mod wheel blow brighter |
| 57 Trombone | Darker (520 Hz), slower attack, a wider scoop, bell at 700 Hz |
| 58 Tuba | 300 Hz, bell at 320 Hz, little vibrato |
| 59 Muted Trumpet | A harmon mute: an alto formant filter on "ee"; the mod wheel closes it toward "oo" (a wah) |
| 60 French Horn | Mellow (480 Hz), slow attack, a bigger hall (the bell faces away) |
| 64–67 Saxes | `_woodwind` with a saw-and-pulse reed: soprano, alto, tenor, baritone with bore resonances lower and darker down the family, breath, a key click, a scoop, delayed vibrato; the mod wheel brings in a growl |
| 68 Oboe | A narrow pulse (double reed), formant resonances at 1.1/2.7/4.5 kHz, a quick shallow vibrato; the mod wheel deepens it |
| 69 English Horn | The same, wider pulse, resonances lower (0.9/2.3/3.8 kHz) |
| 70 Bassoon | Resonances at 480/1150/2600 Hz, dark |
| 71 Clarinet | A square (odd harmonics) and a faint octave, played straight (no vibrato until the mod wheel adds it) |
| 72–79 Pipes | `_flute`: an edge tone (a sine, some triangle, an octave overblown with velocity and aftertouch) around the filters, breath pitched by a note-tuned comb (0.85; the comb lifts a steady input up to 1 / (1 − feedback), so breath levels are low), a chiff (a noise puff and a high blip), amplitude and pitch vibrato delayed and deepened by the mod wheel. Piccolo and whistle an octave up; recorder straight with a strong chiff; pan flute breathy with a puff and a sharp start; blown bottle all breath through a negative comb (odd harmonics, hollow); shakuhachi breathy with a slow bend up into each note and muraiki breath bursts; ocarina pure |
| 55 Orchestra Hit | Root, fifth and octaves of stacked saws through a snapping ladder, a low thump falling in pitch, a cymbal's noise (high-passed), gone in half a second into a big hall |

Shared in batch 2: every program gets a velocity-brought upper layer or a velocity → brightness row (`comb.damp` for combs, `cutoff` elsewhere); mallet percussion's mod wheel is a softer mallet (darker), except the vibraphone's motor. Comb excitations use `_burst`, a one-shot stages envelope with `time_key` 0.8, so a low string gets a pluck about as long as a fixed share of its period (full and loud) and a high string a tick; without it high comb notes came out 15 dB louder than low ones. Key-up layers are sample layers on a `trigger = "release"` envelope (`_keyup`), checked by `test_bank_key_up_layers`.

The plucked strings (`_string`) excite their comb with `_pluck`: the wave fades over about one period of the note (`time_key` 1), so the loop takes in one cycle of a saw (or triangle, pulse) and rings it as a string wave. Every plucked program's mod wheel is vibrato; velocity brightens the string (`comb.damp`). The overdriven and distortion guitars' levels are set by their amp's output stage (`output_db`) rather than `PROGRAM_TRIM_DB`, which only changes how hard they're driven (their trims stay 0; `measure_levels.gd` suggests the remainder in dB to take off `output_db`). Compressors were tried on the plucks and taken out: their attack lets the pluck's first peak through while squashing the body, which made the peak-to-loudness gap worse.

Engine fix made on the way: `AKPatch.tail_s()` multiplied a stages amp envelope's `release_s` tail by its `time_key`/`time_velocity` worst case although the engine doesn't scale `release_s`; a mallet's 1.5 s release made 42 s render tails. It now returns 5 × `release_s` there.

### Batch 2 measurements

- CPU (native, `gm_listen.gd`): acoustic pianos about 0.8% a voice (the partial banks; held still, no drift, since moving partials cost a third more), the comb instruments 0.5–0.9%, mallets 0.3–0.7%. Pianos have polyphony 24 for the sustain pedal.
- Levels: every program's C4 within the test window. Comb instruments have key levels flattening what's left of their keyboard slope. Transient-heavy sounds (harpsichord, clavinet, electric grand, honky-tonk) read quiet by loudness at the same peak and carry +3.5 to +4 balance trims; marimba +2, xylophone +3.
- Guitars and basses: 0.5–0.9% a voice (a comb, two bursts and the layers). Plucks read quiet by loudness at the same peak (and K-weighting reads bass low), so the plucked guitars carry +1 to +5 balance, the basses +3.5 to +5; a strummed six-note guitar chord peaks 7–10 dB over one note.
- Strings and voices: bowed solos 0.4% a voice, choirs about 1% (two stacked sources, unison 2, two formant filters), tremolo strings 1.1%. Formant voices lose level away from their formants; key levels even them out. The bowed solos sit loud in the chord phrase and carry −2 to −2.5 (cello, contrabass); pizzicato +5, the voices −2 to +4.
- Brass and reeds: 0.4–0.5% a voice. Solo brass reads loud in the chord phrase (−2 to −6 balance; the muted trumpet most), reeds +2 to +3.
- Pipes: 0.8–1.5% a voice (the comb and two noises); no balance trims beyond ±1.
- For Chris's ears: the flutes' breath and chiff levels, the shakuhachi bend; the brass blat and scoop, the muted trumpet's mute, the sax growl, the oboe's nasality; the bowed attack (scratch level, the flat landing), the choir's men-to-women crossfade around C4, the orchestra hit's chord (root, fifth, octaves); the fret squeaks (level), the distortion guitar's fuzz, the fretless slide, the slaps; the piano's hammer knock and damper levels, the honky-tonk's detune (13 cents), the harpsichord's brightness, the clavinet's wah range, the tubular bells' strike pitch, the music box wobble.

### Batch 3 (the last three families and the drums): done, waiting for Chris's listening

| Program | Design |
| --- | --- |
| 104 Sitar | `_string` with the comb damped hardly at all (bright, long steel strings); the jawari: a +12 dB bell (filter 2, in series) sweeping down from about 5 kHz through each note and a fold of the highs; the sympathetic strings: a `combulator` on C, G, C behind |
| 105 Banjo | A short, bright saw pluck (comb 0.996), metal picks, a drum-head body (resonator at 450/1100/2600 Hz), low cut |
| 106 Shamisen | A pulse pluck with a big plectrum click and skin thump, the sawari buzz (a bell sweeping down, a fold), a skin body |
| 107 Koto | A triangle pluck into a long comb (silk strings), picks, a long wooden body; oshide: the pitch rising 0.15 semitone after the pluck and easing back |
| 108 Kalimba | Modal tines (1 : 6.27 : 17.55), velocity bringing the upper modes, a thumb click, a box resonance; the mod wheel darkens |
| 109 Bagpipe | `_woodwind` double reed (narrow pulse) with two saw drones fixed at A2 and A1, legato, one voice |
| 110 Fiddle | `_bowed` played folk: a quicker, scratchier bow, brighter, less vibrato, a small room |
| 111 Shanai | `_woodwind`: a very narrow pulse (small double reed), nasal resonances, wide vibrato, a big scoop into each note |
| 112 Tinkle Bell | Two `bell` modal banks 23 cents apart an octave up (a few bells), a tiny click; the mod wheel shakes them (a fast random tremolo) |
| 113 Agogo | A cone bell's modes (1, 1.52, 2.71, 3.87, 5.2) through a key-tracked band-pass, a stick click; the mod wheel softens the stick |
| 114 Steel Drums | Modes 1 : 2 : 3 : 4.02, velocity bringing a brighter bank, the pitch settling 0.3 semitone at the strike, several pans (chorus) |
| 115 Woodblock | A short wood mode bank and a hard stick; the mod wheel muffles it |
| 116 Taiko Drum | `skin` modes two octaves down, a red-noise thud and a heavy strike, the pitch falling 2 semitones, a hall; the mod wheel strikes nearer the rim |
| 117 Melodic Tom | `skin` an octave down, the pitch dropping 4 semitones (the mod wheel deepens the drop) |
| 118 Synth Drum | A triangle diving 18 semitones with a noise tick, phaser; the mod wheel sharpens the filter |
| 119 Reverse Cymbal | Noise and four fixed squares (a cymbal's cluster) swelling over 1.5 s on a one-shot stages envelope and stopping dead; the mod wheel darkens |
| 120 Guitar Fret Noise | Noise grains ticking over the windings through a resonant band-pass sliding down (the hand moving), key-tracked; the mod wheel sharpens the resonance |
| 121 Breath Noise | Pink noise through tenor formants (an open-mouthed "h"), high-passed, a slow random flutter; the mod wheel moves the vowel |
| 122 Seashore | Waves (pink noise opening a low-pass on a slow random swell, the level following) and foam (a hiss of noise grains, high-passed, spread wide); the mod wheel brings the waves faster |
| 123 Bird Tweet | Sines two and three octaves up chirping: a drawn pitch shape and a square gate at 9 Hz, their rate wandering; the mod wheel makes it chatter faster |
| 124 Telephone Ring | Two FM bells a major third apart struck by a 20 Hz square, ringing two seconds in four (a 0.25 Hz gate), a phone's band-pass; the mod wheel speeds the clapper |
| 125 Helicopter | Red noise and a low pulse chopped by a saw LFO (the rotor; its rate follows the key) and a turbine whine, a slow flanger; the mod wheel opens the filter |
| 126 Applause | A cloud of claps (grains of a clap recipe, sprayed in pitch and across the field) and a little pink noise, swelling and wavering, a hall; the mod wheel thickens the crowd |
| 127 Gunshot | A noise crack, a click and a sine boom falling an octave, saturated, an outdoor echo and a hall; the mod wheel muffles it (distance) |

Sound effects are noises played from the keyboard: the key moves their pitch or rate, filtered noises carry key levels so they hold their level up and down it, and their releases are kept short enough for a song (a second or less) though the sea and the crowd swell slowly.

Shared in batch 3: the ethnic plucks reuse `_string` (the comb, a pluck, the pick's click, fret squeaks, vibrato on the mod wheel), the fiddle `_bowed`, the bagpipe and shanai `_woodwind`. Filter 2 in parallel only takes the oscillators, not the comb's output (`synth_core.gd`: route 2 feeds `mix2` before the comb), so the sitar and shamisen put their jawari bell in series. The comb's damping one-pole is clamped at 0.49 × the sample rate, and (until the fix below) linear interpolation of the period lost highs too, so even a damping of 24 kHz let a sitar's upper harmonics fade within a second: the bell and fold keep the buzz.

### The drum map

A recipe per GM note 35–81 (`AKGeneralMidi.drum_recipe`), its lane and file named after the GM drum (`drums/42_closed_hi_hat.tres`, lane `closed_hi_hat`); notes outside play `percussion` (a dry tick).

| Notes | Sounds |
| --- | --- |
| 35, 36 | Acoustic bass drum: a new kick (46 Hz, softer beater, longer, in the room); bass drum 1: the library's `kick_room` |
| 37–40 | Side stick `rim`, acoustic snare `snare_room`, hand clap `clap_room`, electric snare `snare_909` |
| 41, 43, 45, 47, 48, 50 | Six toms as the library's room toms (a head falling from a fifth above, a click, the room), 82, 98, 118, 140, 166 and 198 Hz, the floor toms with a sub |
| 42, 44, 46 | Hats: `hat_room`, `hat_pedal`, `hat_open_room`, choke group `hats` |
| 49, 51, 52, 53, 55, 57, 59 | Cymbals: `crash`, `ride`, `china`, `ride_bell`, `splash`, `crash_bright`, `ride_dry` |
| 54, 56, 70, 75, 76, 77, 81 | Tambourine, cowbell, maracas (`shaker`), claves, wood blocks, open triangle: the library's |
| 58 | Vibraslap: a fast fading ratchet ringing at 2.6 kHz, a wooden knock |
| 60–64 | Bongos and congas: the library's, plus a muted high conga (a short, high slap) |
| 65, 66 | Timbales: a head (520 / 390 Hz) and the steel shell's ring (a metal mallet layer) |
| 67, 68 | Agogo: metal cone bells at 880 and 620 Hz |
| 69 | Cabasa: a dense crackle in a bright hiss |
| 71, 72 | Whistles: a sine at 2.35 kHz trilling (vibrato at 26 Hz: the pea), short or long, breath; choke group `whistle` |
| 73, 74 | Guiros: a ratchet scraped short or long (36–60 clicks a second), a hiss; choke group `guiro` |
| 78, 79 | Cuicas: a triangle tone falling (muted) or whooping up (open); choke group `cuica` |
| 80, 81 | Triangles: a muted metal strike and the library's open one; choke group `triangle` |

Levels (`DRUM_TRIM_DB`, on recipes normalised to −3 dBFS as the library's are): a kick at velocity 1 peaks at −6 dBFS; in `groove_meter_pedal.mid` the kick reads −17.4 LUFS against the bass −21.3 and keys −14.8, the snare 4.6 LU under the kick, the hats 13 LU under. Pans (`DRUM_PAN`) as the audience hears the kit. The import (`midi.gd`) gives each hit in a choke group a fifth value, the beats until the group's next later hit in any lane or track, and the lane its `choke`; `AKLoop.from_song` keeps it as the kit piece's choke group, and `AKMidiRouter` fades a group's ringing hits live over the same 3 ms (with the native core). `test_bank_drum_map` checks the map (35–81, distinct recipes and GM-named lanes, audible and under full scale), the groups and an open hat cut by a closed one.

### Batch 3 measurements

- CPU (native, `gm_listen.gd`): ethnic 0.27–0.78% a voice (sitar and fiddle the heaviest; the sitar's fixed effects 0.5%), percussive 0.25–0.57%, effects 0.26–0.74% (telephone 0.74%, applause's clap grains 0.69%). Drums are baked recipes: no synth CPU.
- Levels: every program's C4 within the test window. Plucks read quiet for their peak and carry +3 to +5 balance (banjo and shamisen +5); the woodblock and fret noise +5, the gunshot +4; the bird tweet −4, kalimba −2. The sitar, shamisen and gunshot pass through folds or saturation, so their trims settle over a few `measure_levels` runs.
- Spectrogram pass: no silence or runaway levels; every mod-wheel row changes the sound in the demos (the effects phrase raises the wheel on short notes too). Seashore, helicopter and applause releases were cut to 0.8–1.2 s.
- For Chris's ears: the sitar's buzz (the jawari bell and fold) and sympathetic shimmer, the shamisen's slap, the bagpipe drones' level, the shanai's scoop; the taiko's depth, the steel drums' settle, the reverse cymbal's stop; the bird tweet and telephone (the most synthetic), the applause density, the gunshot echo; in the drums the whistle and cuica, the guiro's ridge rate, the timbales' ring and the kit balance (snare and hats against the kick).

### Fixed limits (branch `fix-limits`)

- **Comb strings lost their highs too fast.** The note comb read its period between samples by a straight line, a low-pass applied on every pass round the loop, so the highs died early even undamped, and by an amount set by each note's fractional period: neighbouring notes in the upper register came out unevenly dull (steel guitar at 0.5 s, highs against fundamental, C5–G5: −96, −119, −121, −108, −132, −138, −143, −146 dB), and at E6 the fundamental itself fell 35–40 dB further in 0.9 s than with the allpass. The comb now has `interp = "allpass"` (docs/synth.md, Comb), and every comb string in the bank uses it: the `_string` model (guitars 24–30, basses 32–37, pizzicato 45, harp 46, sitar, banjo, shamisen, koto 104–107), harpsichord 6, clavinet 7, dulcimer 15. Damping is unchanged: in the low register the strings sound as before (highs against fundamental within 1 dB at E2, 1–3 dB stronger after 1.5 s at E3), and from about E4 up the register is brighter, longer and even from note to note (C5–G5 as above: −57, −61, −65, −68, −72, −76, −80, −85 dB), 1–2.5 dB louder there (closer to the low notes; no key level changed). The sitar's highs now ring with the note (a spectrogram shows harmonics to 6–7 kHz through each held note, against 2–4 kHz before). Trims re-measured (7, 26, 34, 36, 46, 104 moved 0.1–0.5 dB). The other comb users (charang 84, bowed 92, atmosphere 99, the flutes' breath combs) stay linear: their combs are damped hard or fed steadily, where the straight line makes no audible difference.
- **Live hi-hat chokes stopped abruptly.** `AKMidiRouter` stopped a choked hit with `AudioStreamPolyphonic.stop_stream`: at once on the web (sample playback), and on desktop over one 512-frame mix block (about 11 ms, starting at the next block rather than at the hit). Channel 10 now plays through `AKHitStream`, a native sampler stream (rendered hits triggered at the next mix, to the sample, with choke groups and a voice limit): a choke fades the group's hits over `AK.CHOKE_FADE_S` (3 ms, 144 frames at 48 kHz) with `AK.cut`'s ramp, sample for sample the bake's tail (within 1e-8; `test_router_drum_choke_fades`), with no added latency (a first try, a GDScript mixer feeding an `AudioStreamGenerator`, needed 40 ms of lookahead and was dropped). Without the native core the router falls back to `AudioStreamPolyphonic` (no added latency, no exact fade). `AKLive`/`AKLivePlayer` already rendered each song hit with its cut (`AKSong.event_overrides`), so they fade as the bake does; their triggers have no choke groups. See docs/midi.md.

## Next

Every program and drum note is built (batch 1, five commits of batch 2, three of batch 3 on `gm-bank`), and the family-patch path is gone: `program_patch` builds every program, `make_bank()` lists all 128 (`families` name each family's first program, for code that asks by family), `bank/patches/` is removed. Left: Chris's listening, then fixes from it, then merging `gm-bank` into main.

Workflow notes (for fixes): change a model or program, render it with `gm_listen.gd` (`--drums` for the kit), run `measure_levels.gd` twice and copy the trims, read the balance phrase's loudness against the median (as `test_bank_balance`) and set `BALANCE_DB`; check peaks across the keyboard (comb and formant instruments need `key_levels`); `make_bank.gd`; the bank tests; the full suite. A song's imported `.mid` caches the bank's file paths in `.godot/imported`: when a bank file is renamed or removed, delete the stale import and run `godot --headless --import`.
