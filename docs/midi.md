# MIDI: files, keyboards and the GM bank

## Playing patches from a keyboard

```gdscript
var r := AKMidiRouter.new()
r.patch = load("res://addons/audio_kit/patches/saw_lead.tres")
add_child(r)              # opens the OS's MIDI inputs and listens for InputEventMIDI
```

Each channel gets an `AKSynthStream` on its own `AudioStreamPlayer` (on `bus`), so the sound goes through Godot's mixer. The router passes on:

| MIDI | Engine |
| --- | --- |
| Note on / off (on with velocity 0 counts as off) | `note_on` / `note_off`, velocity 0..1 through `velocity_curve` |
| Pitch bend | `set_bend` (the patch's `bend_range` in semitones at full bend) |
| CC 1 (mod wheel) | `set_mod_wheel` (the `mod_wheel` matrix source) |
| CC 64 (sustain pedal) | `set_sustain`: released notes keep sounding until the pedal lifts |
| Channel pressure | `set_aftertouch` |
| CC 120 / 123 | all notes off |
| CC 7 | the channel player's volume |
| Program change | the bank's patch for that program (with `follow_program_changes`) |

`omni` (on by default) plays every channel through `patch`; turn it off to give channels their own patches (`channel_patches`) and to play channel 10 as drums. `note_on(note, velocity, channel)` plays from code or an on-screen keyboard. Melodic channels need the native core; drums are recipes rendered once. With the native core they play through an `AKHitStream` (`router.drum_stream`; native/README.md): each hit sounds at the next mix, to the sample, with no latency beyond Godot's own, and a hit in a choke group fades the group's ringing hits over `AK.CHOKE_FADE_S` (3 ms) with the bake's ramp (`AK.cut`), starting at the new hit (a bake's ends there), so the live tail is the baked one sample for sample. `drum_polyphony` (32) hits sound at once; past it the oldest fades out the same way. Without the native core (or with `AKDsp.native_enabled` off when the first drum plays) the drums still play, through an `AudioStreamPolyphonic`, also with no added latency, but a choke stops the group's hits without the exact fade: at once on the web, over one 512-frame mix block (about 11 ms, from the next block) elsewhere. The router sends no tempo, so a patch's tempo-synced LFOs, delay and arpeggiator follow its own `tempo_bpm`.

Latency is Godot's mix buffer (about 15–30 ms by default). For playing in, a smaller buffer helps: Project Settings → Audio → Driver → Output Latency.

## The Sound Lab's Synth page

In the **Sound Lab** tab, **Synth**: pick a patch (presets, the bank's programs and your own), edit it in the panels (or the inspector) while playing, and save a copy (`res://audio/patches/`). Play it from the on-screen keyboard (click, drag; lower on a key is louder) or the computer keyboard (`Z S X D C V G B H N J M` for one octave, `Q 2 W 3 E R 5 T 6 Y 7 U` for the next, `[` and `]` to move an octave), or tick **MIDI input** for a connected keyboard. **Sustain** and **All off** do what they say.

Under **Song**, open a `.mid` file or a song `.tres`, play it (live with the native core), pick another patch for any lane from its menu, and save the song as text (`res://audio/songs/`).

## Importing .mid files

Drop a `.mid` or `.midi` file into the project: it imports as an `AKSong` (the Import dock has the options), so it can go anywhere a song goes: the dock, `AKLive.song_play`, an `AKCueBridge`, `AK.render_cues(..., song)`. In code:

```gdscript
var song := AKMidi.import_file("res://music/tune.mid", {quantize = 4})
ResourceSaver.save(song, "res://music/tune_song.tres")      # editable text from here on
print(AKMidi.summary(song))
```

| In the file | In the song |
| --- | --- |
| Tempo and time-signature changes | The song's `AKTempoMap`, exactly: changes mid-bar sit at fractional bars; 7/8 is 3.5 beats a bar |
| Each track, channel and program | A lane playing the bank's patch for the program (`patch` key); a program change mid-track starts a new lane |
| Channel 10 | A lane per GM drum, named after it (`drums.bass_drum_1`, `drums.acoustic_snare`, `drums.closed_hi_hat` ...), playing the bank's drum recipes; in a choke group (the hats; whistles, guiros, cuicas, triangles) each hit carries a fifth value, the beats until the group's next hit, where it is cut (a closed or pedal hat stops the open hat), and the lane its `choke` group |
| Notes | The lane's `events`: `[beat, length_beats, midi, velocity]`, beats from the section start; drum events are unpitched (`-1`) |
| Overlapping notes on one key | Closed first in, first out |
| Sustain pedal (CC 64) | Notes held on until the pedal lifts |
| CC 7, CC 10, CC 91 at a lane's first note | The lane's `gain_db` (40·log10(v/127)), `pan`, `send` |
| Marker meta events | Sections (named after the markers; before the first marker, "intro"); otherwise one section, "song" |

Options: `bank` (an `AKBank` or path), `quantize` (steps per beat to snap note starts to; 0 = off), `velocity_curve`, `min_length_beats`, `reverb_send` (when the file sets none), `sections`.

Not carried into songs: pitch bend, the mod wheel and aftertouch. Songs render note by note (each note a cached bake, so live and baked playback match exactly), which also means a song lane doesn't glide between notes the way a mono patch played live does. For the same reason a patch's arpeggiator plays only the note it is given (and its octaves), free-running LFOs restart with each note, and tempo-synced LFOs, delays and arpeggios follow the patch's own `tempo_bpm`, not the song's tempo.

The reader handles formats 0, 1 and 2, running status, note-on with velocity 0 as note-off, SysEx, SMPTE time (turned into ticks of a 120 bpm quarter note) and RIFF-wrapped files; a file that is cut off reports an error and imports what was readable.

## The GM bank

`addons/audio_kit/bank/gm_bank.tres` (`AKBank`) has an original patch for each of the 128 General MIDI programs and a recipe for each GM drum note (`docs/plans/gm-bank.md` has the designs and measurements). Each family has a sound model in `AKGeneralMidi` (`addons/audio_kit/midi/general_midi.gd`), and each program is a variant of it; `tools/make_bank.gd` writes them:

- `bank/programs/gak_gm_<nnn>_<name>.tres`: the programs, listed in the bank's `programs` (its `families` name each family's first program);
- `bank/drums/<note>_<name>.tres`: a recipe per drum note 35–81 (`bank/drums/percussion.tres` for the notes around them), listed in the bank's `drums`.

`AKGeneralMidi.program_patch(n)` builds a program's patch from code and `bank.patch_for(n)` loads it from the bank; `AKGeneralMidi.drum_recipe(note)` and `bank.drum_for(note)` do the same for drums. Every sound is original and synthesised: no samples, no third-party patches.

**The programs:**

| Programs | What they are |
| --- | --- |
| 0–3 | Acoustic pianos: two banks of stretched (inharmonic) partials beating a little, a hammer knock and brightness from velocity, a decay shortening up the keyboard, a damper thud at the key-up, a soundboard; bright, electric grand (CP-70-like: shorter strings, pickups, chorus) and honky-tonk (the banks 13 cents apart) |
| 6–7 | Harpsichord (a quill burst into a note-tuned comb, the jack's click at the key-up; the mod wheel couples a 4') and clavinet (a comb pluck through pickups, a thock at the key-up; the mod wheel is an envelope wah) |
| 8–15 | Chromatic percussion from modal oscillators: celesta, glockenspiel, music box, vibraphone (motor tremolo; the mod wheel speeds it), marimba, xylophone, tubular bells (modes placed for the strike note), and a hammered dulcimer (comb and a detuned partials bank) |
| 24–31 | Guitars from a pluck into a note-tuned comb (Karplus-Strong, feedback up to 0.9995): nylon and steel acoustics (bodies, fret squeaks at the key-up), jazz, clean (chorus, spring), muted, overdriven and distortion (amp chains), harmonics (a partials bank). The mod wheel is vibrato |
| 32–37 | Basses on the same model: upright, finger, pick, fretless (slides, legato glides), slap 1 and 2 |
| 40–47 | Strings: violin, viola, cello, contrabass (a bowed saw with bow hair and scratch, a flat finger landing, delayed vibrato with drift; the mod wheel deepens it; bodies), tremolo strings, pizzicato and harp (combs), timpani (a membrane's modes, the pitch sharp at the strike) |
| 52–55 | Voices: choir aahs and voice oohs (tenor and soprano formants crossfading up the keyboard; the mod wheel moves the vowel), a robotic synth voice, an orchestra hit |
| 56–60 | Solo brass: trumpet, trombone, tuba, muted trumpet (a harmon mute's formants; the mod wheel is a wah), French horn: a blat at the attack, a scoop, a bell resonance; the mod wheel blows brighter |
| 64–71 | Reeds: four saxes (the mod wheel growls), oboe, English horn, bassoon (double-reed formants), clarinet (odd harmonics, straight until the mod wheel adds vibrato) |
| 72–79 | Pipes: piccolo, flute, recorder, pan flute, blown bottle, shakuhachi, whistle, ocarina: a breath that comes before the tone and stays under it, a tone that gains harmonics as it is blown harder, every note starting its own way; the mod wheel deepens the vibrato |
| 4–5 | Electric pianos: a Rhodes-like FM tine piano with bark, drive and suitcase autopan; a bright DX-style one with a bell partial and chorus |
| 16–19 | Organs: drawbar (888000000, slow rotary), percussive (fading 2 2/3' percussion), rock (fast rotary, tube drive), church (pipe ranks, chiff, cathedral hall). The mod wheel switches the rotor speed |
| 20–23 | Free reeds: reed organ, musette accordion (three detuned reeds), harmonica (scoop, vibrato; the mod wheel is a hand wah), tango accordion (bandoneon). The mod wheel is the bellows (brighter) |
| 38–39 | Synth basses: a punchy saw through a 24 dB ladder; a rubbery resonant pulse through a 12 dB ladder |
| 48–51 | String ensembles: a full one and a slow dark one (stacked unison saws, slop, drift, hall); a string machine (ensemble effect) and Juno-style PWM strings |
| 61–63 | Brass section (a stages swell with blat, scoop, voices across the field); a snappy synth brass stab; a slower, darker detuned synth brass |
| 80–87 | Synth leads after the solo sounds of the 1970s and 80s: square (the MT-32's, hollow), sawtooth, fifths and bass + lead (a Minimoog's saws and closing filter), calliope and chiff (the D-50's), charang (plucked and overdriven), voice (a saw through a fixed throat); their oscillators run free, so no two notes beat alike |
| 88–95 | Synth pads, after the Roland sounds they're named for: new age (a struck bell over a dark, slowly beating pad), warm, polysynth, choir (a synth's singers), bowed (a finger on glass), metallic (a struck sheet's partials over a soft pad), halo (a far-off voice with breath in it), sweep (a resonant filter falling over about five seconds, then rising) |
| 96–103 | Synth effects: rain (a soft string under a shower of icy ticks), soundtrack (every key sounds its fifth too, brightest as it arrives), crystal (struck glass), atmosphere (a nylon string over a soft pad), brightness, goblins (a muttering voice and a whisper), echoes (a drop answered from the other side), sci-fi (a hollow drone with a light stepping at random) |
| 104–111 | Ethnic, each after recordings of a real one: sitar (a note that brightens for half a second as the string grazes its bridge, sympathetic strings on a C), banjo (a head that takes the string's energy fast), shamisen (the plectrum slapping the skin), koto (stiff silk, a long hollow board), kalimba (nearly pure tines, a tick, the neighbours humming), bagpipe (the Highland pipes: each chanter note its own measured colour, a flick of a grace note between notes, three drones always on A, one voice), fiddle (the violin played folk), shanai (nasal, its tone in one band round 1.5 kHz, notes slid into, an uneven vibrato that grows) |
| 112–119 | Percussive, each after recordings of a real one: tinkle bell (a brass hand bell, its clapper falling back once; the mod wheel shakes it), agogo, steel drums (the octaves hammered into a note bloom after the strike; the wheel rolls), woodblock, taiko (a nagado two octaves down), melodic tom, synth drum (a diving triangle; the wheel bends it further), reverse cymbal (each band swelling as fast as it would have died). Harder is brighter, and no two hits are alike |
| 120–127 | Sound effects, each after recordings of the real thing: guitar fret noise (a squeal that follows the sliding hand), breath noise (one breath let go), seashore (two sets of waves over the roar; the wheel hurries them), bird tweet (a songbird's phrases; the wheel hurries it), telephone ring (a 1950s set: a clapper between two gongs, two seconds on, two off), helicopter (blades, tail rotor, turbine; higher keys turn faster), applause (some sixty people clapping), gunshot (the blast, its echoes, the tail) |

**Playing them.** The mod wheel does something on every program: a tremolo on the electric pianos, rotor speed on the tonewheel organs, bellows or a hand wah on the reeds, vibrato on leads and strings, brightness or the vowel on pads, and so on. Velocity brightens as well as loudens. Effects (chorus, rotary, echoes, reverb) are part of each patch.

**Levels.** One C4 note (velocity 1, held 1.5 s) of each program patch peaks near −6 dBFS, plus a balance trim (`AKGeneralMidi.BALANCE_DB`, −6 to +3.5 dB) that brings each program, played in a phrase for its role, toward the same loudness: reeds and formant voices come down, basses and thin strings come up. `tools/measure_levels.gd` prints the trims; `tests/test_midi.gd` holds the levels, the loudness window and the GM fixtures' parts.

**CPU** (native, one core of the test machine): a voice costs 0.2–1.8% of a core (the heaviest: FX 2 soundtrack 1.8%, rock organ 1.6%, FX 7 echoes 1.3%, new age pad 1.3%; the acoustic families 0.3–0.9%, pianos about 0.8% for their partial banks; the ethnic, percussive and effects programs 0.25–0.8%, the sitar and fiddle the heaviest of those), and each playing patch has a fixed 0.1–2.2% for its effects (halo's shimmer and hall 2.2%, rain and the drawbar organ about 1.6%). Polyphony is 8 for leads and basses, 12 for reeds, brass and effects, 16 for keys, organs, pads and strings. A dense GM file (16 channels with pads and strings holding chords) can reach 30–60% of a core live; songs bake note by note, so they cost only render time. `addons/audio_kit/tools/gm_listen.gd` prints each program's figures and renders a demo phrase per program for listening.

**Drums** (channel 10): every GM note 35–81 has its own recipe and lane, named after the GM drum (`acoustic_bass_drum`, `bass_drum_1`, `side_stick`, ... `open_triangle`). Each is an `AKPatch` in the `patch` voice, built on measurements of a real one (`docs/plans/gm-v2.md`, section 18): the skin's modes with the strike's pitch drop, a slap and a ringing shell as clusters, wires for the snares, 1000–1500 uneven modes for the cymbals. Harder is brighter as well as louder, at eight strengths (`bind = {intensity = {velocity = [0.0, 1.0, 8]}}`), and three takes go round (`round_robin = 3`), so a fast roll doesn't repeat one hit. They are levelled as a kit (`AKGeneralMidi.DRUM_TRIM_DB`) and placed across the field (`DRUM_PAN`). GM's choke groups (`DRUM_CHOKE`): the closed and pedal hats stop the open hat, and the short whistle, short guiro, muted cuica and muted triangle stop their long or open partners, in imported songs (a cut on each hit, faded over 3 ms) and live through `AKMidiRouter` (the same 3 ms fade, with the native core). Notes outside 35–81 play `percussion`, a dry tick. `gm_listen.gd -- --drums` renders each drum, the kit in note order and a groove.

Played live, the router renders a drum at five strengths and two takes, each the first time it is needed: 35–100 ms for most, 0.3–0.6 s for a cymbal. Call `router.prepare_drums()` while loading (or `prepare_drums([36, 38, 42])` for the notes a tune uses) and nothing is rendered during play; after that a hit costs only mixing. Without the native core (the web) the clusters are thinned to 48 modes, a hit takes 1–7 s to render and the router keeps two strengths and one take: the cymbals are coarser there, and songs are better baked beforehand.

To change a sound, edit its patch or recipe, or copy the bank and point `programs`, `families` or `drums` at your own files.

## Patch lanes in patterns

Any pattern lane can play a patch instead of a recipe, and hold freely timed notes instead of steps:

```gdscript
{name = "lead", patch = "res://addons/audio_kit/patches/pluck.tres", steps = "x.x.x.x.", notes = ["C4", "E4", "G4", "C5"]}
{name = "line", patch = some_patch, events = [[0.0, 0.5, 60, 0.9], [0.75, 0.25, 64, 0.6]]}
```

Velocity reaches the patch (its `velocity` source and level). The step grid edits step lanes as before, now with patches.
