# Godot Audio Kit

Procedural sound for Godot 4.5+: sounds written as recipes, baked deterministically to audio, placed exactly on the cues a [Godot Motion Kit](https://github.com/csmallfield/godot-motion-kit) composition fires, and checked by measurement rather than by ear.

No samples, no licences: everything is synthesised from code.

```gdscript
var hit := AK.bake(load("res://sfx/hit.tres"))          # AudioStreamWAV, cached
$Player.stream = hit

var sheet := AK.load_cue_sheet("res://cues/ident.json")  # from MotionComposition.export_cue_sheet()
var out := AK.render_cues(sheet.cues, load("res://sfx/ident_map.tres"), sheet.fps)
out.mix.save_wav("res://out/ident.wav")
```

## Status

Everything below is built and tested (368 headless tests, run with and without the native core):

- **Recipes and voices.** Sounds as text, baked deterministically and cached; 20 synthesis voices; palettes and a vocabulary of words to parameter moves.
- **Cue sheets and the Motion Kit.** Sounds placed on a motion kit composition's cues, baked into one track locked to the picture or mixed live; review renders that measure loudness, peaks, placement and clutter.
- **Music.** Tempo maps, step patterns, chords and 35 scales, songs of sections with automation, intensity layers and stingers.
- **Native core and live mixer.** A C++ GDExtension, about 14× faster, with a live mixer for games. It schedules cues to the frame, plays one-shots and voices that follow game state, and sequences music that changes section on the bar. Positional audio, Doppler, occlusion and reverb zones.
- **Synth.** A polyphonic engine whose patches play live and bake identically, and take edits while notes are held. Up to sixteen oscillators (shapes, wavetables including key-zoned tables taken from a recording, FM operator graphs, Casio CZ phase distortion, sync, ring modulation, detuned stacks), two filters (state-variable, ladder, comb, allpass, shelves), up to eight envelopes (ADSR, stages, DX7, CZ), eight LFOs, a 32-row modulation matrix with macros, tempo sync, an arpeggiator, a level by key, and effects that also run on Godot buses. 21 presets, and converters for DX7, Casio CZ, Synth1, TAL-NoiseMaker, Helm, OB-Xd/OB-Xf and Surge XT patches.
- **MIDI.** Keyboards played live, `.mid` files imported as songs, a General MIDI bank (being rebuilt as an original patch per program).
- **Loops, samples and kits.** Loops in ticks for a patch, a sample or a drum kit; your own WAV, AIFF and OGG files as instruments and kit pieces, stereo, with velocity layers and round-robin; a kit-made library of 128 sounds and five kits; arrangements of scenes and a timeline that games switch between.
- **Libraries.** A patch library of 21,817 converted patches and a drum library of 48,245 sounds and 2,431 kits from 470 sampled drum machines, both kept outside the project, browsed with search, filters, stars and tags, and copied in with **Use in project** (`docs/library.md`, `docs/drums.md`).
- **Pseudo-speech.** Gibberish dialogue whose rhythm, stress and melody follow the text, timed for subtitles. Five voices, markup, an English stress dictionary, and `AKSpeaker` for games, live or baked.
- **Auxy import.** An Auxy (iOS) song becomes loops, kits cut from its own drums, and an arrangement.
- **Sample matching.** An instrument recorded in Auxy, or a WAV of held notes, becomes two patches that sound like it: an exact one, and a light one made of curves. Detuned layers, vibrato, chorus-like movement, a delay, a reverb and a second pitch are found and copied.
- **The Sound Lab.** An editor tab for all of it, with pages for SFX, Synth, Flavor, Loops (with Sounds and Drums browsers), Sequencer and Pseudo-Speech.

See `docs/HANDOFF.md` for what's built, measured performance and the plan. Step-by-step Sound Lab tutorials: https://csmallfield.github.io/godot-audio-kit/ (source in `docs/tutorials/`, published to the `gh-pages` branch by `.github/workflows/tutorials.yml` on every push to main that changes it). For an LLM working with the kit: `skills/godot-audio-kit/SKILL.md`.

## Guides

| Guide | Covers |
| --- | --- |
| `docs/tutorials/index.md` | Twelve step-by-step Sound Lab tutorials: SFX, Synth, Loops, Sequencer, Recording, Pseudo-Speech, a speech voice, Flavor, Match a recording, the synth's toolbox, the libraries, your own samples |
| `docs/sound_lab.md` | Every page and control of the Sound Lab |
| `docs/synth.md` | The synth: what it can do, then every patch setting |
| `docs/flavor.md` | The Flavor page and `AKFlavor` |
| `docs/library.md` | The patch library |
| `docs/drums.md` | The drum library, and adding your own collection |
| `docs/samples.md` | Your own WAV, AIFF and OGG files: formats, root notes, kits, sample matching, the drum tools |
| `docs/loops.md` | Loops, samples, kits, arrangements, the kit-made library, Auxy import |
| `docs/midi.md` | MIDI keyboards, `.mid` files, the General MIDI bank |
| `docs/speech.md` | Pseudo-speech |
| `docs/sample_matching.md` | Matching a recording as a patch |
| `docs/voices.md` | Every recipe voice's parameters |

## Pieces

| Piece | What it is |
| --- | --- |
| `AKRecipe` | A sound as data: voice layers, effects, transforms, seed, and `bind` rules mapping a cue's intensity and data onto parameters |
| `AKVoice` | A synthesis voice with a documented parameter schema: `whoosh`, `tone`, `boing`, `click`, `pluck`, `mallet`, `ratchet`, `static`, `follow`, `fm`, `wavetable`, `reed`, `vowel`, `kick`, `snare`, `clap`, `hat`, `sample` (plays an AKSample at pitch), `speech` (says a line in a speech voice) and `patch` (plays an AKPatch) |
| `AKTempoMap`, `AKPattern`, `AKSong`, `AKNotes`, `AKChords` | Music: note names and 35 scales; chord symbols read into notes (`AKChords.parse("Cm9")`); tempo and meter; step-string patterns with notes, degrees, chords, swing, polymeter and probability; songs of sections with automation, lane mixing, and notes emitted as cues |
| `AK` | Render and bake recipes, render cue sheets into a mix plus stems with a shared reverb send, effects and transforms |
| `AKCueMap` | Cue names to recipes (exact, `prefix*`, `*`, as in the motion kit's `MotionCuePlayer`), master effects, shared reverb |
| `AKCueBridge` | Scores a Motion Kit composition: bakes its cue sheet into one track locked to the picture, mixes the same timeline live, or plays cues as events. The motion kit stays optional |
| `AKLive` | The live mixer (native): cues scheduled at exact frames, game-event one-shots, continuous voices with gliding parameters, buses with faders and ducking, a play-time music sequencer, shared reverb and master chain |
| `AKLivePlayer`, `AKLiveVoice` | Scene nodes: a live mixer for game code (triggers, positional triggers, music sections, an arrangement's scenes with `play_scene`, lane fades), and continuous voices (oscillators or recipe loops) whose parameters follow node properties and whose level and pan follow their position |
| `AKLiveLayers` | Several recipe loops crossfaded by one value (an engine across rpm, wind across speed) |
| `AKSpatial` | Distance attenuation, pan and air absorption from the 2D or 3D listener |
| `AKReverbZone2D`, `AKReverbZone3D` | Areas with their own reverb: the live reverb glides to the zone the listener is in |
| Sound Lab | An editor main screen beside 2D, 3D and Script. **SFX**: generate game sounds by category (pickup, jump, laser, hit, explosion, power-up, UI click, confirm and cancel, blip) or at random, mutate them, edit the recipe in place, and bake a WAV or save the recipe into the project. **Synth**: build instruments in panels (oscillators and their FM operator fields, two filters, envelopes as ADSR, stages, DX7 or CZ, LFOs, macros, modulation matrix, effects; undoable), browse the patch library (the kit's presets, the creative library, your patches and 21,817 converted patches, with filters by category, source, maker and model, creator and bank, stars and favourites; `docs/library.md`), watch a scope and spectrum, play from an on-screen or MIDI keyboard; open `.mid` files and songs, re-voice their lanes, save them; **Match a recording** turns an Auxy export of an instrument into a full and a lite patch, played against the original. **Flavor**: make a patch from eighteen knobs and five switches named for what you hear (Lean ↔ Beefy, Shut ↔ Quack, Calm ↔ Haunted) on one of eleven bodies (analogue, plucked string, struck bar, bell, bowed ensemble, reed, pipe, voice, organ, electric piano, texture), with Randomise (a random body too), Mutate, loudness evened out and two named macros on Save, MIDI learn, and **Promote** into a creative library of evocative sounds (eight ship with the kit; yours go in the project) (`docs/flavor.md`). **Loops**: write a loop for a patch, a sample or a drum kit on a grid (notes with length and velocity, undoable) while it plays, with scale and chord guides tinting the rows (35 scales; any chord symbol, such as Cm9 or G7b9), with a loop browser, the sound library and your own WAV, AIFF and OGG files (`docs/samples.md`), and the drum library browser (`docs/drums.md`). **Sequencer**: arrange loops on tracks as scenes (launched on the bar) and on a timeline with named sections; record takes from a MIDI keyboard (or the computer keys) onto an armed track, with a count-in and click, going round a range to overdub or replace, with pitch bend and mod wheel, and quantize them on the Loops grid; a mixer (levels, pan, sends, mute, solo, intensity, insert effects, master); bake, stems, cue sheets; **Import Auxy** opens an Auxy song as an arrangement. **Pseudo-Speech**: type a line and hear it in a voice, with subtitles lit word by word and the curves it was sung with; make and save your own voices (any patch as the sound, consonants, character effects). Guide: `docs/sound_lab.md`; tutorials: `docs/tutorials/` |
| `AKSfxGen` | The lab's generator in code: `generate(&"jump", 42)` always gives the same editable recipe; `mutate(recipe, seed)` a near neighbour |
| `AKFlavor` | A patch from eighteen knobs and five switches on a body (`build`, `level`, `add_macros`, `randomise`, `mutate`, `settings_of`): the Flavor page in code. Guide: `docs/flavor.md` |
| `AKRecipeStream` | A recipe as an `AudioStream`: plays in any AudioStreamPlayer (2D, 3D) or AudioStreamRandomizer, a new variant each play, rendered once and cached; "Bake to WAV" in the inspector |
| `AKPatch`, `AKSynthStream`, `AKSynth` | Synth patches, played live as an AudioStream or baked with the same engine; an edit is heard at once, held notes and effect tails carrying on. Up to sixteen oscillators: shapes and wavetables (key-zoned too), FM (phase, pitch or linear; several modulators per operator, DX7 frequencies), Casio CZ phase distortion, sync, ring modulation, a pan each, and per-oscillator stacks; stereo unison up to 16 voices. Two filters in series or parallel (state-variable, ladder with pole mixes, diode, comb, allpass, shelves; saturation and feedback), plus a tuned comb and a pre-filter. Up to eight envelopes (ADSR, stages with loops and curves, DX7, CZ), eight LFOs (custom shapes, free-running, tempo-synced), and a 32-row modulation matrix with `via` sources and four macros. Poly, mono and legato with note priority, glide, an arpeggiator, a velocity curve, a level by key (`key_levels`), voice slots with slop, and effects. 21 presets in `addons/audio_kit/patches/`. Reference: `docs/synth.md`; converters from other synths' patches: `tools/patch_convert/README.md`; the library of converted patches: `docs/library.md` |
| Effects: `AKChorus`, `AKFlanger`, `AKPhaser`, `AKEQ3`, `AKCompressor`, `AKSaturate`, `AKLimiter` | Chorus, flanger, phaser, three-band EQ, compressor, saturation and a peak limiter: in a patch's `effects`, a recipe's `fx`, or on a Godot bus (Audio panel → Add Effect; native core), the same code in all three. Pitch, ring, growl, crush, delay, reverb and a filter work in patches and recipes only |
| `AKMidi`, `AKMidiRouter`, `AKBank` | `.mid` files into songs (tempo and meter maps, a lane per instrument, a lane per GM drum with choke groups; .mid files import as songs in the editor), a router from MIDI keyboards to live patches, and a General MIDI bank of original sounds (a patch per program, a recipe per drum note 35–81). Reference: `docs/midi.md` |
| `AKArrangement` | Loops on tracks as scenes and a timeline (clips, markers), compiled to an `AKSong` (`to_song("scenes")` / `"timeline"`), so it plays live or bakes. Reference: `docs/loops.md` |
| `AKPatchLibrary`, `AKDrumLibrary` | The patch library and the drum library from code: their folders' indexes, filters, ratings and copying into the project. Guides: `docs/library.md`, `docs/drums.md` |
| `AKAudioFile` | Reads WAV (PCM and float, `smpl` root and loop), AIFF/AIFF-C (`INST`) and OGG sample by sample, for samples. Guide: `docs/samples.md` |
| `AKLoop`, `AKSample`, `AKKit`, `AKLibrary` | Loops of notes in ticks (96 a beat) for one instrument, compiled to patterns and made from pattern lanes or `.mid` tracks (`from_pattern`, `from_song`); samples (a `.wav`, `.ogg` or recipe) played at pitch by the `sample` voice, one-shot, gated or looped; drum kits with choke groups; 128 kit-made one-shots as recipes and five kits (boom, punch, room, lo-fi, electro) in `addons/audio_kit/library/`. Reference: `docs/loops.md` |
| `AKSpeech`, `AKSpeechLine`, `AKSpeechVoice`, `AKSpeaker` | Pseudo-speech: text read into syllables, stress and clause melody (rules plus a 50,000-word stress dictionary), sung by a voice (a patch with consonant recipes and effects, or scratched vowel records). Five voices: Blip, Critter, Hollow, Drone Priest and Scratch King. Markup for emphasis, pauses and voice states. `AKSpeaker` says lines in a scene, live or baked, with signals per word for subtitles and mouths, and follows motion kit speech cues. Reference: `docs/speech.md` |
| `AKAuxy` | Reads Auxy's "Export for Bitwig Studio" (`.axbw`): loops, scenes and stems become loops, kits cut from the song's own drum stem, and an arrangement that plays what Auxy plays, bar for bar. Reference: `docs/loops.md` |
| `AKSampleMatch`, `AKFit` | Matching a recording as a patch: an `.axbw` of one instrument playing the scale MIDI becomes a full patch (key-zoned tables of the recording's own waveforms) and a lite one (one zone plus a fitted filter, EQ and level by key), each scored against the original. Native core only. Guide: `docs/sample_matching.md`; process and results: `docs/plans/sample-matching.md` |
| Audio Kit dock | In the editor, under the inspector: play the selected recipe or recipe stream (once or looped, replaying as you edit, with length, peak, loudness and a waveform), song (live, sections, intensity), pattern (with a step grid to edit hits and notes while it plays, undoable) or cue map; save any of them as a WAV |
| `AKPalette` | Named values recipes reference as `"$name"`; shipped: supergraphic, print, signal |
| `AKVocab` | Words to parameter moves ("brighter", "drier", "punchier"...) from `vocabulary.json` |
| `AKDsp`, `AKOsc`, `AKNoise`, `AKEnv`, `AKFilter`, `AKDelay`, `AKShape`, `AKReverb`, `AKDynamics` | The DSP building blocks |

Voice parameters: `docs/voices.md` (generated from the code).

## Sound Lab

Open the **Sound Lab** tab at the top of the editor. Press a category to hear a new sound of that kind; type a seed to get one back; Mutate to nudge it; edit any number in the inspector on the right and it replays. **Bake WAV** writes it into the project (default `res://audio/sfx/`) as an ordinary WAV that needs nothing from the kit to play; **Save recipe** keeps it as text to edit later; **Save stream** keeps it as an `AKRecipeStream`, an AudioStream that varies a little on each play.

```gdscript
var jump := AKSfxGen.generate(&"jump", 42)               # an ordinary AKRecipe, the same every time
$Player.stream = AKRecipeStream.of(jump)                 # plays anywhere a stream goes, varying per play
AK.bake_wav(jump, "res://audio/sfx/jump_42.wav")         # or bake it once and forget the kit
```

The **Synth** page builds instruments: pick a patch from the library (or **New**), shape it in panels for oscillators (with their operator fields), voice, the two filters, envelopes, LFOs, macros, the modulation matrix and effects, watch it on the scope and spectrum, play it from the keyboard, and **Save** it as a patch. The full guide, with a worked example: `docs/sound_lab.md`. Runnable examples: `demo/sound_lab/` (a playable keyboard, generated sound effects, a `.mid` song).

`tools/sfx_listen.gd` renders a few seeds of every category to WAVs and prints what they measure like (length, loudness, attack, brightness, tonality, pitch direction).

## Synth patches

```gdscript
var s := AKSynthStream.new()                                   # live (native core)
s.patch = load("res://addons/audio_kit/patches/fm_epiano.tres")
$Player.stream = s                                              # any player, any bus
$Player.play()
s.note_on(60, 0.8)
s.note_off(60, 0.4)                                             # 0.4 s from now, to the sample

var phrase := AKSynth.render_notes(s.patch, [{time_s = 0.0, note = "C4", length_s = 0.3},
	{time_s = 0.3, note = "E4", length_s = 0.3}])                 # the same samples, baked
```

A patch is text: oscillators (including wavetables, FM operators, phase distortion, sync and ring modulation), two filters, envelopes, LFOs, a modulation matrix, an arpeggiator and effects (`docs/synth.md`). The effects also go in a recipe's `fx`, and, with the native core, chorus, flanger, phaser, EQ, compressor, saturation and the limiter go on Godot buses as `AKChorus`, `AKPhaser`, `AKLimiter` and so on, sounding the same everywhere. Build and edit them in Sound Lab → Synth (`docs/sound_lab.md`), or select one in the editor and play it from the Audio Kit dock. In a recipe, the `patch` voice plays one, so patches work in songs, cue maps and recipe streams too. `AKPatchLib.from_voice` rebuilds the `tone`, `wavetable` and `fm` voices as patches.

`tools/patch_convert/` converts patches from DX7, Casio CZ, Synth1, TAL-NoiseMaker, Helm, OB-Xd/OB-Xf and Surge XT into AKPatches, each with a report of what it only approximates and how close it comes to a render of the original (or, for the CZ, of its chip's emulation). See `tools/patch_convert/README.md`.

## MIDI

Drop a `.mid` file into the project and it imports as an `AKSong`, played by the General MIDI bank (original synth patches: one per program for the rebuilt families, one per family for the rest, plus a drum kit from the kit's drum voices). Open it in Sound Lab → Synth to play it, swap any lane's patch, and save it as an editable song. A MIDI keyboard plays patches live through `AKMidiRouter` (notes, velocity, bend, mod wheel, sustain):

```gdscript
var song := AKMidi.import_file("res://music/tune.mid")      # or load("res://music/tune.mid")
var r := AKMidiRouter.new()
r.patch = load("res://addons/audio_kit/patches/fm_epiano.tres")
add_child(r)                                                  # listens to connected MIDI keyboards
```

See `docs/midi.md`.

## Loops, samples and kits

A loop is a few bars of notes for one instrument, stored in ticks so the grid's division never moves a note, and compiled to a pattern so it plays in songs, live and in bakes:

```gdscript
var beat := AKLoop.new()
beat.kind = "percussive"
beat.instrument = AKLibrary.kit("punch")     # rows: kick, snare, clap, closed_hat, open_hat ...
beat.notes = [[0, 24, 0, 1.0], [96, 24, 1, 0.9], [192, 24, 0, 1.0], [288, 24, 1, 0.9]]
var song := AKSong.new()
song.tempo = AKTempoMap.new()
song.sections = [{name = "verse", bars = 4, patterns = [beat.to_pattern(16.0)]}]
```

Samples come from WAV, AIFF and OGG files in the project (decoded into the resource, so exported games don't need the files) or from recipes, including the 128 in the kit's own library; the drum library adds thousands of sampled drum machines (`docs/drums.md`). Bringing in your own files: `docs/samples.md`. Write loops by hand in **Sound Lab → Loops** and arrange them in **Sound Lab → Sequencer** (`docs/sound_lab.md`): an `AKArrangement` compiles to a song, with its scenes as sections a game can switch between on the bar. See `docs/loops.md`.

## Pseudo-speech

```gdscript
var voice: AKSpeechVoice = load("res://addons/audio_kit/speech/voices/blip.tres")
var line := AKSpeechLine.make("Hey! Where did you come from?", voice)
$Player.stream = AKSpeech.render(line).to_stream()        # or an AKSpeaker node: say("..."), live where it can
```

A word always sounds the same in a voice, so the gibberish reads as a language. Stress, clause endings and markup (`*word*`, `{whisper}`, `/` for a pause) shape the melody, and the line knows which word is being spoken at any moment for subtitles. Try it on Sound Lab → Pseudo-Speech. See `docs/speech.md`; demo: `demo/speech/`.

## From Auxy

Auxy (iOS) songs come in through Sound Lab → Sequencer → **Import Auxy** (`AKAuxy.import_file` in code). The loops land in the loop list, each drum channel gets a kit cut from the song's own drum stem, and the arrangement opens with Auxy's scenes and timeline. See `docs/loops.md`, Importing from Auxy.

An Auxy instrument can also be matched as a synth patch. On Sound Lab → Synth → **Match a recording**, write the scale MIDI, play it in Auxy, export it, and pick the export. In 20–60 seconds you get a full patch (the instrument's own waveforms every 3 semitones, with its decay and level across the keyboard) and a lite one (one of those waveforms with a fitted filter, EQ and level by key, a tenth of the size). You can play both against the original before saving. A plain WAV of held notes (a multisample, say) goes through `AKSampleMatch.run_wav` or `tools/sample_match/match_wav.gd` instead. See `docs/sample_matching.md`.

```gdscript
var res := AKSampleMatch.new().run("/path/to/Stack-ScaleExport.axbw")   # native core; a few seconds to a minute
ResourceSaver.save(res.lite, "res://audio/patches/stack_lite.tres")
print(AKSampleMatch.summary(res.report))
```

## Native core and live playback

The native core (`native/`, a C++ GDExtension) makes renders about 14× faster and adds a live mixer. It's optional: without it everything bakes in GDScript and sounds the same. Live synth playback (`AKSynthStream`), the live mixer, the bus effects and sample matching need it. Build it with SCons (`native/README.md`) or take the `audio-kit-native` artifact from CI.

```gdscript
var live := AKLive.new()
live.prepare(sheet.cues, cue_map, sheet.fps, length_s, song)   # exact frames, no WAV bake
$Player.stream = live.stream
$Player.play()
live.trigger(&"go")                                          # a game event, into the same mix
var hum := live.voice_start({shape = "saw", freq_hz = 80.0, cutoff_hz = 400.0, send = 0.2})
live.voice_set(hum, "freq_hz", 120.0, 0.3)                   # glides while it plays
```

Music can also be sequenced as it plays, so it loops, changes section on the bar and takes edits mid-play:

```gdscript
live.song_play(song, &"loop", "intro")     # each note rendered just before it's due; call live.update() every frame
live.song_queue("drop", &"bar")            # on the next bar line
live.set_lane_gain(&"drums", -12.0, 1.0)   # lanes are buses with faders
```

Set `duck` on the cue map to sidechain the music under the effects (baked and live alike).

Songs can also fade lanes in and out with an intensity value (`AKSong.intensity_lanes`; live, `set_music_intensity(0.8)`), the usual vertical remix for games, and carry stingers (`AKSong.stingers`: a riser into the drop, a hit on any change), which play on section changes, baked and live alike.

In a scene, `AKLivePlayer` holds the mixer (`trigger_at(&"hit", position)` places a one-shot by distance and direction; `pools = {"swing": 8, "hit": {variants = 6, intensity_steps = 3}}` renders a few takes of each game cue at setup, so triggers render nothing on the event's frame and never repeat the last take) and `AKLiveVoice` binds voice parameters to game state (`{param = "freq_hz", node = ^"../Car", property = "speed", from = [0, 60], to = [60, 240], curve = "exp"}`). An `AKLiveVoice` can loop a recipe instead of an oscillator (an engine, wind, a crowd: rendered once, made seamless, its `rate` bound to rpm), and with `spatial = "on"` its level, pan and brightness follow its parent's position, with optional Doppler and occlusion (a physics ray from the listener). `AKCueBridge.mode = LIVE` scores a motion kit composition live; `live_song` sequences its music as it plays.

Live and baked renders of the same timeline match to float rounding, master effects, ducking and play-time sequencing included. `demo/live/live_demo.tscn`: the E1 bed playing live with bar-quantised section changes and stingers, a mouse-driven drone, positional ducked one-shots, music intensity on Up/Down, and a car whose two-layer engine follows its speed and position.

## Review renders

One command renders a cue sheet and measures it: loudness (BS.1770), true peak, clipping, cue placement, perceived onsets, clutter, a clean ending, plus a spectrogram with cue markers and a strip of per-cue spectrograms.

```
godot --headless --path . -s res://addons/audio_kit/tools/review.gd -- \
    --cues demo/cues/race_ident.json --map res://demo/recipes/race_ident_map.tres \
    --out out/review/race_ident
```

Output in `out/review/race_ident/`: `mix.wav`, `stems/`, `report.md`, `report.json`, `spectrogram.png`, `cues.png`. The analysis needs Python 3 with numpy, scipy and matplotlib.

## Music

```
godot --headless --path . -s res://addons/audio_kit/tools/review.gd -- \
    --cues demo/cues/e1_supergraphic.json --map res://demo/recipes/supergraphic/e1_map.tres \
    --song res://demo/music/e1/e1_song.tres --out out/review/e1_full
```

`--song` alone renders the song by itself. The E1 bed (`demo/music/e1/make.py`) is a worked example: five instruments, three patterns, three sections that follow the picture.

## Comparing with a reference

```
python3 tools/compare/compare.py out/review/e1/mix.wav reference.wav demo/cues/e1_supergraphic.json out/compare/e1
```

Hit agreement per cue, band balance and side-by-side spectrograms. The E1 Supergraphic port (`demo/cues/e1_supergraphic.json`, `demo/recipes/supergraphic/`) is the worked example.

## A whole song: Last Ferry

`demo/song/last_ferry/make.py` writes an original late-night ballad (F minor, 80 bpm, 2:48): a saxophone-like `reed` lead over FM electric piano, pad, bass and a drum machine with a gated snare; intro, verse, chorus, verse, chorus, a solo over new changes, a last chorus a semitone up, outro; crash and riser stingers. `demo/with_motion_kit/last_ferry_video.tscn` is its music video, made with the motion kit: a night harbour where the lead writes a glowing ribbon across the sky, windows answer the piano, the water pulses on the kick, a lighthouse flashes on the snare and a ferry crosses the bay. The picture reads the song's own notes (`AKSong.events()`), and an `AKCueBridge` bakes the soundtrack and locks the clock to it.

## Motion kit demos

`tools/link_motion_kit.sh` links a local motion kit checkout into `addons/motion_kit` (git-ignored) for the bridge tests and `demo/with_motion_kit/bridge_demo.tscn`.

## Tests

```
godot --headless --path . --script res://tests/run_tests.gd    # correctness, determinism
godot --headless --path . --script res://tests/perf.gd         # bake timings
```

368 tests. Native tests compare the C++ path with GDScript and the live mixer with the bake; they skip when the core isn't built.

## Licence

Apache-2.0. See `LICENSE` and `NOTICE`.
