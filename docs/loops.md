# Loops, samples and kits

A **loop** is a few bars of notes for one instrument: a synth patch, a sample played at pitch, or a drum kit with a row per piece. Loops compile to the kit's `AKPattern`, so they play anywhere patterns do: in songs, live through `AKLive`, in bakes and cue renders. This page covers the data (phase 6 of `docs/plans/loops-sequencer.md`). The Sound Lab's **Loops** tab (phase 7) edits loops on a grid while they play, and the **Sequencer** (phase 8) arranges them as an `AKArrangement` (below): see `docs/sound_lab.md`. The mixer (phase 9) adds track effects, and games play arrangements through `AKLivePlayer` (phase 10, In games below).

```gdscript
var beat := AKLoop.new()
beat.kind = "percussive"
beat.instrument = AKLibrary.kit("punch")          # or load("res://addons/audio_kit/library/kits/punch.tres")
beat.bars = 1
beat.notes = [[0, 24, 0, 1.0], [96, 24, 1, 0.9], [192, 24, 0, 1.0], [288, 24, 1, 0.9]]   # kick, snare, kick, snare
for i in 8:
	beat.notes.append([i * 48, 24, 3, 0.7])       # closed hats on the 8ths

var song := AKSong.new()
song.tempo = AKTempoMap.new()
song.sections = [{name = "verse", bars = 4, patterns = [beat.to_pattern(16.0)]}]
var buf: AKBuffer = song.render().mix               # or AKLive.song_play(song)
```

## AKLoop

| Property | What it is |
| --- | --- |
| `kind` | `synth` (the instrument is an `AKPatch`), `sample` (an `AKSample`) or `percussive` (an `AKKit`) |
| `bars` | Length: 1 bar or more |
| `beats_per_bar`, `beat_unit` | The meter: 4/4 by default; `beats_per_bar = 7, beat_unit = 8` is 7/8. `beat_unit` is 4 (quarter-note beats) or 8 (eighths) |
| `grouping` | How the bar's beats group, `[2, 2, 3]` for a 7/8 counted 2+2+3: where the grid draws its stronger lines. Empty = every beat in /4; in /8 threes when they fit (6/8, 9/8), else twos with a three last. Never moves a note |
| `division` | The grid's note value, as cells in a 4/4 bar: 16 (16ths), 32 (32nds), 12 (triplet 8ths) or 24 (triplet 16ths), in any meter. Only the view and the snap: it never moves or drops a note |
| `instrument` | The patch, sample or kit |
| `notes` | `[start tick, length ticks, row, velocity 0..1]`, in any order |
| `swing` | 0.5 straight; higher delays notes that start on an off-beat 16th (0.66 is a triplet shuffle) |
| `gain_db` | The loop's level |
| `category` | For the loop browser: beat, bass, chords, lead, fx ... |
| `controls` | A synth loop's controller moves: `{bend = [[tick, -1..1], ...], mod_wheel = [[tick, 0..1], ...]}`, each value holding until the next point. Recorded takes write them; each note hears the moves during it (and the value already set when it starts), through its patch, live and baked alike (`note_controls`) |

**Ticks.** Notes are stored in ticks, 96 to a beat, so every division lands on whole ticks:

| Division | One cell |
| --- | --- |
| 16 (16ths) | 24 ticks |
| 32 (32nds) | 12 ticks |
| 12 (triplet 8ths) | 32 ticks |
| 24 (triplet 16ths) | 16 ticks |

**Meters.** A beat, and `bpm`, is always a quarter note. A bar is `bar_ticks()` long (`beats_per_bar × 96 × 4 / beat_unit`): 384 in 4/4, 480 in 5/4, 336 in 7/8, 288 in 6/8 and in 3/4. `bar_beats()` gives it in quarter-note beats (3.5 for 7/8), which is what tempo maps count: `AKTempoMap.make(140.0, loop.bar_beats())`. So a bar of 7/8 in 16ths is 14 cells and a bar of 5/4 is 20. `set_meter(7, 8, [2, 2, 3])` sets it; `groups()` and `group_ticks()` give the grouping in use and where each group starts; `meter_text()` is "7/8". Triplet divisions fit meters whose bar is a whole number of triplets (5/4 yes, 7/8 no). Before meters, `division` counted cells a bar: loops in 4/4 are unchanged; a loop saved in 3/4 keeps every note but shows a different grid until you pick its division again.

A note can sit off the current grid (written at 32nds, viewed at 16ths, or typed at tick 101): it still plays where it is. `cell_ticks()`, `snap(tick)` and `on_grid(note)` work at the loop's division or one you pass. Notes that start outside the loop (before 0, or at or past its length) are kept but don't play.

**Takes.** A recording (`docs/sound_lab.md`, Sequencer → Recording) is an ordinary loop saved in `res://audio/loops/takes/`, its notes where they were played. `AKRecorder` turns frames heard into ticks (`start`, `note_on`, `note_off`, `sustain`, `control`, `stop`, `take`), going round a cycle if asked; `AKRecorder.kit_row(kit, note)` maps General MIDI drum notes to a kit's pieces. A timeline clip recorded over several times keeps them in `takes` (paths), and `loop` is the one it plays.

**Rows.** A synth or sample loop's row is a MIDI note (60 = middle C). A percussive loop's row is a piece of the kit: `instrument.pieces[row]`.

**`to_pattern(section_beats, lane)`** unrolls the notes over a section, repeating the loop to fill it (default: one pass), into `events` lanes of an `AKPattern`:

- Synth: one lane named `lane` (default: the loop's resource name, else its file name, else `loop`) with `patch = instrument`.
- Sample: one lane playing the sample through the `sample` voice.
- Percussive: one lane per piece in use, named `drums.<piece>`, as `.mid` drums import. A piece that isn't gated gets length 0 (it plays out; see Kits).

Swing is applied there, in beats; the stored ticks don't change.

`to_pattern(section_beats, lane, from_beats, at_beats, length_beats, drum_prefix)` can also place a window of the endlessly repeating loop (how arrangement clips play): the notes from `from_beats` into it, for `length_beats`, starting `at_beats` into the section, with drum lanes named `<drum_prefix>.<piece>`.

### From patterns and .mid files

Music that already exists becomes loops, its notes quantised to ticks:

```gdscript
var song := AKMidi.import_file("res://music/tune.mid")
var beat := AKLoop.from_song(song, ["drums.kick", "drums.snare", "drums.hat"], 0, 0.0, 2)   # section 0, two bars from its start
var bass := AKLoop.from_song(song, ["bass"], "verse", 4.0, 4)                               # four bars, from bar 5 of "verse"
var lead := AKLoop.from_pattern(load("res://music/p_race.tres"), ["lead"], 8)
```

- **Drum lanes** (unpitched) together become a percussive loop on a new kit made of their recipes, a piece per lane (named without the `drums.` prefix, with the lane's level).
- **One pitched lane** becomes a synth loop (a `patch` lane) or a sample loop (a recipe lane: the recipe as an `AKSample` rooted at its own pitch, gated).
- Step lanes and freely timed `events` lanes both work; velocities, lengths (gate) and swing come across as they play. `quantize` (cells a bar) snaps the starts; 0 keeps every tick.
- In the Loops tab: **From a song, pattern or .mid** (a path), **Load**, pick a lane ("drums (all)" for the whole kit) and a section, the number of bars, **Make loop**; the new loop opens unsaved.

### Importing from Auxy

`AKAuxy` (`loops/auxy.gd`) imports a song made in Auxy (iOS) from its **Export for Bitwig Studio** bundle (`.axbw`); the Sequencer's **Import Auxy…** button does the same.

```gdscript
var res := AKAuxy.import_file("/Users/me/Downloads/Song-bitwig.axbw", "res://audio/")
# res.ok, res.error, res.warnings, res.arrangement (saved at res.path), res.loops, res.kits, res.stems
var model := AKAuxy.read(path)          # the bundle as plain data, nothing written
var bars := AKAuxy.bar_map(model)       # channel -> [loop key, bar into the loop] per bar of the song
```

**Why that export.** Auxy offers six exports. The Bitwig one is Auxy's own model: a zip of `manifest.json` (title, bpm, scale, channels with preset name, colour and kind `instrument` or `drums`, and the song as a list of scenes), one MIDI file per loop (`loop_<channel>_<slot>.mid`, the whole bank, the end-of-track giving the loop's length) and a stem per channel. Checked against the stems Auxy renders, its scenes match the audio bar for bar. The others don't: the Ableton set (and the plain MIDI file) add a phantom bar of the incoming loops before a scene that starts mid-loop, Studio One drops the last bar of such scenes, and neither keeps which pattern plays where without matching notes. The native project file (`.axp`) is encrypted.

**The song.** The manifest's scenes play one after another: `{loop_locations = ["3_0", "5_2"], number_of_bars = 3, start_offset = 1}` plays those loops for 3 bars, starting 1 bar into each and repeating. A loop restarts at every scene, so a two-bar loop in five one-bar scenes plays its first bar five times.

| Auxy | Becomes |
| --- | --- |
| A channel with loops | A track named after its preset ("Fat Basset", a second one "Fat Basset 2"), in its colour. Channels without loops are left out (a warning says so) |
| An instrument channel's loop | A synth loop. The patch: `options.patches` by channel index or label, else a preset by words in the preset name (bass, pad, strings, bell, pluck, lead ...: `AKAuxy.PATCH_WORDS`), else by register |
| A drum channel's loop | A percussive loop on the channel's kit, `kits/<song>_<track>.tres`, row = note − 36. Kits in `AKAuxy.KIT_MAPS` get a library sound per pad (Battery so far: kick, snare, long kick, short kick, sub, wood, open hat, clap; levels at Auxy's balance, the two short kicks gated); `options.drum_maps` adds or overrides maps by channel or label. Other kits copy the base kit's piece n (`options.kit`, default `punch`: kick, snare, clap, closed hat ...). Edit the song's kit once and every loop follows |
| Every loop, played or not | `loops/<song>_<track>_<n>.tres`, flat so the loop browser lists them, n in Auxy's slot order |
| The scenes, in order | The timeline: a clip per stretch where one loop plays on in phase (a restart starts a new clip, `offset_bars` = the scene's `start_offset`), a marker wherever the set of loops changes, named after its scene (an empty scene: "silence"); `length_bars` = the song |
| Each distinct set of loops | A scene (`scene 1`, `scene 2` ... in order of first use, bars 0 = the longest loop) to launch from a game |
| Stems of the channels the song plays | `stems/<song>/<track>.wav`, listed in the arrangement's metadata `auxy` (with title, scale, creator). For reference: the sequencer plays the loops |

**Drums in Auxy's own sounds.** By default (`drum_samples`) each drum channel's kit is cut from the song's own stem: per pad, the cleanest hit (least still ringing just before it), then the one with the most room after it, cut to the next hit and trimmed 60 dB under its peak (`samples/auxy/<song>_<track>/`, AKSamples with the sound inside, so they play in exports). That's Auxy's sound as the song sets it: the same Auxy kit is tuned and shaped per song (Battery's kick sits half a semitone apart between two songs), and the export doesn't say how. Pads the song doesn't play take their sound from the kit it would otherwise have had. On "Not So Bad" the drums played this way land within 0.6 dB of Auxy's stem in every band (10 ms loudness envelope correlation 0.988; Auxy jitters hits by up to 0.7 ms, so waveforms don't line up sample for sample).

`AKAuxy.kit_from_pads(path, save_dir)` (the Sequencer's **Auxy pad kit…**) makes a kit from a pad test: one hit per pad, in order, with room after ringing pads (a bar for long kicks and open hats). It's saved as `kits/auxy_<kit>.tres` and is what an import uses for that Auxy kit's unplayed pads, or for all of them with `drum_samples = false`. Warnings say where a tail was cut by the next hit or another sound rang under the best hit.

Limits: samples are mono; where every hit of a pad rings into its own next one, its sample carries that tail and plays a little loud (a warning says so); the samples are Auxy's sounds, for your own project, not to redistribute.

**Mapping another Auxy kit.** In Auxy, make a one-bar loop on the kit with one hit per pad, in order, a beat apart, and export it for Bitwig. Each hit in its stem is measured (brightness, low end, noisiness, decay, pitch) against the library's sounds rendered alone; the closest in each pad's family goes in `KIT_MAPS`, with `gain_db` = the Auxy pad's peak − the sound's peak (−3 dBFS for library sounds) and `gate = true` where Auxy cuts the pad at the note's end. Battery matched within 0.7 dB of Auxy's pad-to-pad balance.

**Limits.** Auxy exports no dynamics (every velocity is 127), no mixer settings, swing or effects, and not its sounds, so an import sounds like the kit's presets, not like Auxy; the stems are the record of the original. The manifest's `format_version` is 0.1; a newer one imports with a warning. Meters other than 4/4 aren't in the format as far as we've seen.

### Scales and chords

The Loops tab's guides (`docs/sound_lab.md`) read the same data code can use. `AKNotes.SCALES` has 35 scales as semitone steps (the modes, harmonic and melodic minor and their modes, symmetric, pentatonic, blues, bebop and others); `AKNotes.scale_steps("ionian")` also takes other names. `AKChords.parse` reads chord symbols:

```gdscript
var c := AKChords.parse("Cm9")        # {ok, root = 0, tones = [0, 3, 7, 10, 14], pcs, bass = -1, ...}
AKChords.note_names(c)                # "C Eb G Bb D", spelt by interval from the root
AKChords.interval_name(c, 63)         # "b3"
AKChords.parse("D/F#").bass           # 6
```

Triads (m, dim, aug, sus2, sus4, 5), sevenths (7, maj7, m7, m(maj7), m7b5, dim7), upper extensions (6, 6/9, 9, 11, 13), alterations (b5, #5, b9, #9, #11, b13, alt), add and no tones, and slash basses; words (`C minor 9`, `B flat major 7`) work too. `tones` are semitones above the root: add `60 + root` to each to voice the chord from middle C up.

## AKArrangement

The Sequencer's document (`res://audio/arrangements/*.tres`): loops on tracks, as scenes and as a timeline, compiled to an `AKSong` by `to_song("scenes")` or `to_song("timeline")`.

```gdscript
tempo = AKTempoMap.make(120.0)
tracks = [{name = "drums"}, {name = "bass", gain_db = -2.0}, {name = "chords", send = 0.25, intensity = [0.2, 0.6]}]
scenes = [{name = "race", bars = 0.0, clips = {"drums": "res://audio/loops/beat_a.tres", "bass": "res://audio/loops/bass_a.tres"}}]
timeline = [{track = "drums", loop = "res://audio/loops/beat_a.tres", bar = 4.0, bars = 16.0, offset_bars = 0.0}]
markers = [{name = "intro", bar = 0.0}, {name = "race", bar = 4.0}]
```

| Property | What it is |
| --- | --- |
| `tempo` | Bpm, meter, tempo changes (an `AKTempoMap`) |
| `tracks` | `{name, gain_db, pan, send, mute, solo, intensity, instrument, fx, color}`; only `name` is needed. `instrument` is the track's own (Instruments, below) |
| `scenes` | `{name, bars, clips}`: `clips` maps a track name to a loop (path or resource); `bars` 0 = the longest loop's |
| `timeline` | Clips `{track, loop, bar, bars, offset_bars}`: the loop plays from `offset_bars` into it, repeating, for `bars`. `loop` may be a sound instead: an audio clip (below). An entry `{scene, bar, bars}` is a linked scene block (below) |
| `markers` | `{name, bar}`: where the timeline's sections start |
| `length_bars` | The timeline's length; 0 = to the end of the last clip |
| `transitions` | Rules for moving between scenes: when to leave, a fill on the way, a stinger on arrival (Transitions, below) |
| `parameters`, `parameter_values` | Numbers a game sets that move levels, effect settings and the scene; and their values for bakes (Parameters, below) |
| `automation` | Lanes drawn over the timeline that move a track's level, pan, send or an effect setting (Automation, below) |
| `stingers`, `reverb`, `master_fx`, `intensity` | As on `AKSong` |

**Compiling.** Scenes: one section per scene, each loop repeating to fill it. Timeline: sections cut at the markers (before the first, "start"); each clip contributes the part of its loop that falls in the section, so a clip crossing a marker carries on in phase. A track plays one clip at a time: where clips overlap, the one that starts later plays and the earlier one resumes after it (`clip_spans`). Tracks become lanes named for the track (a synth or sample loop on "bass" is lane `bass`; a drum loop on "drums" is `drums.kick`, `drums.snare` ...). A track's `gain_db`, `pan` and `send` become the song's `mix` for its lanes, its `intensity` range `intensity_lanes`; muted tracks, and with any solo the others, are left out. A track's lanes form one group (`AKSong.lane_groups`) and its `fx` become the group's insert chain (`AKSong.group_fx`): see Track effects below. Compiled songs are cached by a hash of the arrangement and its loops (`key()`), so call `to_song` freely, but don't modify what it returns: copy it.

**Transitions.** `transitions` are rules for moving from one scene to another while the scenes play: a game's `play_scene`, or the Sequencer's scene buttons.

```gdscript
transitions = [{from = "verse", to = "chorus", leave = "bar", bars = 1,
	fill = {"drums": "res://audio/loops/fill.tres"}, keep = true,
	stinger = "res://addons/audio_kit/library/cymbals/crash.tres", stinger_gain_db = -6.0}]
```

| Rule key | What it does |
| --- | --- |
| `from`, `to` | Scene names; `"*"` or `""` is any scene. For a pair of scenes the most specific rule wins: both named, then `to` named, then `from` named, then any (`transition_for(from, to)`) |
| `leave` | When the switch leaves `from`: `"bar"`, `"beat"`, `"section"` (the scene's end), `"now"`, or `""` for whatever the caller asked |
| `fill` | Track name → a loop or a sound, played between the two scenes for `bars`: the bridge |
| `bars` | The bridge's length; 0 = the longest fill's (`transition_bars(i)`). No fill, no bridge |
| `keep` | On the bridge, tracks with no fill carry on with `from`'s loops, in phase (on unless `false`) |
| `stinger`, `stinger_gain_db` | A recipe or a sound played as `to` starts |

- The order of events for a switch asked mid-bar with a one-bar fill: `from` plays to the next bar line, the fill plays for a bar while the kept tracks carry on, and `to` starts on the following bar line. A bridge always leaves on a bar line, so `beat` and `now` become `bar` when there is a fill.
- Asked during a bridge, a switch only changes where the bridge arrives.
- With no rule for a pair, a switch is as before: on the boundary the caller asked for.
- `to_song("scenes")` writes the rules into `AKSong.bridges` (`{from, to, leave, sections}`, a bridge section per bar of `from` the switch can leave at, named `verse>chorus@2`) and the stingers into `AKSong.stingers`. Bridges aren't part of the song played straight through or baked; `AKLive.song_queue` plays them. `section_started` fires for a bridge with its name, then for the scene.
- Live, a switch through a bridge matches a bake of the same sequence (111 dB SNR or better in `tests/test_transitions.gd`).
- On the timeline a change is known ahead, so the fill goes in the bars before it: `painted_transition(i, at_bar)` gives a new timeline with rule `i`'s fill over the bars before `at_bar`, touching only the fill's tracks. Stingers aren't painted.

**Automation.** A lane moves one thing on one track as the timeline plays:

```gdscript
automation = [{target = "lead.gain_db", points = [[20.0, -5.0], [24.0, -40.0]]},
              {target = "pad.fx1.cutoff_hz", points = [[4.0, 400.0], [12.0, 9000.0]]}]
```

- `target` is `<track>.gain_db` (the track's level in dB), `<track>.pan` (-1..1), `<track>.send` (0..1) or `<track>.fx<n>.<setting>` (a setting of the track's nth insert, counted from 1, as a parameter link's). `automation_targets()` lists everything the tracks offer, with each one's range and the track's own value now; `automation_target(target)` takes one apart.
- `points` are `[bar, value]`. The value runs in straight lines between them and holds before the first and after the last; a setting named `*_hz` moves evenly in ratio, so an octave takes as long wherever it is.
- A lane takes the track's own setting's place on the timeline: with a level lane the fader isn't used there, so start a fade from the fader's value. The scenes don't play lanes; they're a game's to drive (Parameters). Where a lane and a parameter link move the same effect setting, the lane wins.
- Level, pan and send are worked out for every sample. An effect setting is set every 256 samples (about 5 ms) while it moves, keeping the effect's running state.
- A bake and live playback use the same points and the same sums (`AKAutomation`), so a bake is what plays: from the top, from a marker part-way in, and round a looped range. Live automation needs the native core.

In a song the lanes are `AKSong.group_automation` (`{group, kind, points}` with points in seconds), written by `to_song("timeline")`.

**Instruments.** A track's `instrument` is the path of an `AKKit`, an `AKPatch` or an `AKSample`. Every loop of that kind on the track (a kit for drum loops, a patch for synth loops, a sample for sample loops) plays through it in place of the loop's own, on the timeline, in the scenes and in transition fills. The loops themselves aren't changed, and loops of another kind on the track play as they are. `track_instrument(name)` gives the resource and `track_loop(loop, name)` the loop as the track plays it.

**The mix on the bus.** A track's `gain_db`, `pan` and `send` compile to `AKSong.group_mix` (`{track: {gain_db, pan, send}}`), not into each note. A bake adds them to every note, as before. Live, they sit on the track's bus in the native mixer (a fader, a balance and a send level, after the notes and before the inserts), so changing one is heard at once, under notes already sounding. `pan` balances the whole track after its lanes' own pans (a kit's panned pieces keep their places within it).

**Linked scenes.** A timeline entry `{scene = "verse", bar = 4.0, bars = 8.0}` is a linked block: it plays that scene's loops and sounds on their tracks over those bars, from the scene's start, exactly as painting the scene there would. It names the scene and holds none of its loops, so it goes on following the scene when the scene is edited.

- `AKArrangement.is_block(entry)` tells a block from a clip. `clip_parts(entry)` gives what an entry plays as clips (the clip itself, or one per track for a block), and `flat_timeline()` the whole timeline that way, which is what compiles.
- `linked(scene, from_bar, to_bar)` gives a new timeline with the scene linked over that range; clips there on the scene's tracks, and other blocks, are trimmed or split around it. `unlinked(i)` turns block `i` into ordinary clips, free of the scene.
- A track still plays one thing at a time, and the one that starts later wins: a clip placed over a block (a fill from `with_clip` or `painted_transition`) plays in its place there, and the block carries on after, in phase. Placing it leaves the block whole.
- A block whose scene is gone plays nothing. The Sequencer page renames a scene's blocks with it and removes them when the scene is deleted.
- `painted()` remains the unlinked form: ordinary clips that keep what they were painted with.

**Parameters.** `parameters` are named numbers a game sets while the music plays, each moving things in the mix.

```gdscript
parameters = [{name = "speed", min = 0.0, max = 1.0, default = 0.0,
	links = [{target = "chords.fx1.cutoff_hz", at_min = 400.0, at_max = 12000.0},
		{target = "lead.gain_db", at_min = -60.0, at_max = 0.0}],
	scenes = [{above = 0.0, scene = "cruise"}, {above = 0.8, scene = "chase"}]}]
parameter_values = {"speed": 0.0}
```

| Key | What it is |
| --- | --- |
| `name`, `min`, `max`, `default` | What the game calls it, its range, and where it starts |
| `links` | `{target, at_min, at_max, curve}`: what it moves, and that thing's value at the parameter's min and max |
| `scenes` | `{above, scene}`: the scene to play while the value is at or above `above` (the highest one reached wins) |

- A link's `target` is `"<track>.gain_db"`, added to the track's level (−60 is as good as silent), or `"<track>.fx<n>.<setting>"`, a setting of the track's nth insert counted from 1. `link_targets()` lists every target the tracks offer; the settings are those an effect can change as it runs (`AKStreamFx.MOD_KEYS`).
- Between the ends a link moves along a line, or evenly in ratio for settings named `*_hz` when both ends are above 0, which is how pitch and brightness are heard. `curve = "lin"` or `"exp"` says otherwise.
- `parameter_values` are the values a bake is made at and where live playback starts (a missing one is the parameter's default). `to_song` puts them into the song's levels and inserts, and the rules into `AKSong.parameters` for live moves.
- Live, `AKLive.set_parameter(name, value, glide_s)` (or `AKLivePlayer.set_parameter`) moves the levels on the tracks' buses and retunes the inserts in place, keeping their running state, so a filter sweeps without a click or a restart. That needs a native core with `AKLiveStream.retune_bus_fx`; an older one restarts the insert instead (`AKLive.parameter_restarts` counts those).
- A parameter with `scenes` switches when its value moves into another scene's range: on the next bar, through the transitions. The scene the music was started on stays until then.
- Live at a value matches a bake at that value (141 dB SNR in `tests/test_parameters.gd`), and after a sweep the music is where the bake at the new value is.
- Not linked in this phase: the master chain and the shared reverb.

**Audio clips.** A clip's or a scene cell's `loop` can be a sound instead of a loop: an `AKSample` (or its path), a `.wav`/`.aif`/`.ogg`, or a kit-made sound's recipe. `AKArrangement.is_audio(v)` tells which, `sample_of(v)` gives the sound, and `source_bars(v)` its length in whole bars at the arrangement's tempo.

```gdscript
timeline = [{track = "voice", loop = "res://audio/samples/speech/hello.sample.tres", bar = 4.0, bars = 2.0,
	gain_db = -3.0, fade_in_s = 0.05, fade_out_s = 0.3, start_s = 0.0}]
```

| Clip key | What it does |
| --- | --- |
| `gain_db` | Level against the sound as recorded |
| `fade_in_s`, `fade_out_s` | Fades at the start, and to the clip's end or the sound's own |
| `start_s` | Skip this much of the sound |
| `repeat` | Play it again and again for the clip's length, a whole number of bars apart (the sound's length rounded up). Off: once |

- The sound plays as recorded, at its own speed and pitch: nothing stretches it to the tempo.
- Played once, it is cut where the clip ends, with a fade of at least 10 ms. Dragging the clip's left edge in (`offset_bars`) skips that much of it.
- A clip placed over it stops it, and it carries on after from where it would have been. A marker inside the clip doesn't interrupt or restart it.
- In a scene the sound starts again on every pass, and the scene is at least as long as its longest sound. Painting a scene writes its sounds as clips with `repeat`.
- It goes through the track like a loop does: the track's level, pan, send, intensity and inserts apply, and live playback matches the bake (150 dB SNR in `tests/test_audio_clips.gd`).
- For a game, keep the `AKSample` path in the clip, not the audio file's: the sample holds the decoded sound, and an exported game can't read the file. The Sequencer page does this for you, saving `hello.sample.tres` beside `hello.wav`.

It works by `audio_loop(v, clip, play_bars, at_bar)`: the sound as a loop of one note on a copy of the sample set to play once at its root, with the clip's trim, gain and fades.

`painted(scene, from_bar, to_bar)` gives a new timeline with the scene's clips across that range (clips there on its tracks are trimmed or split), which the Sequencer's Paint uses.

```gdscript
var arr: AKArrangement = load("res://audio/arrangements/race.tres")
var live := AKLive.new()
live.prepare([], cue_map, 30.0, 0.0, arr.to_song("scenes"), true)
live.song_play(arr.to_song("scenes"), &"loop", "menu")
live.song_queue("race", &"bar")      # switches on the next bar, to the sample
var wav := arr.to_song("timeline").render().mix
```

### In games

`AKLivePlayer` plays an arrangement directly (native core):

```gdscript
$Music.arrangement = load("res://audio/arrangements/race.tres")
$Music.play_scene("menu")                # starts the scenes there; each loops until the next
# later, from game state:
$Music.play_scene("race", &"bar")        # switches on the next bar ("beat", "section" = the scene's end, "now")
$Music.set_music_intensity(0.8, 1.0)     # tracks with an intensity range fade in
$Music.play_timeline("intro")            # or the fixed piece, from a marker
```

- A switch follows the arrangement's `transitions`: the rule for the two scenes sets when it leaves, plays its fill on the way and its stinger on arrival, with no extra code. `section_started` fires for the bridge (`"menu>race@1"`) and then for the scene.
- `$Music.set_parameter("speed", 0.7, 0.1)` sets one of the arrangement's `parameters` from game state: the levels and effect settings linked to it glide there over the last argument's seconds, and a parameter with scenes switches scene when its value crosses into another's range. Call it as often as you like. Values set before the music starts are kept. `get_parameter(name)` reads one back, mid-glide included.
- `play_scene` starts the scenes (`to_song("scenes")`) on the first call and queues a switch after that; `current_scene` and `arrangement_mode` say what's playing; `section_started` fires when a scene starts sounding. With `autoplay_song`, the player starts on `autoplay_scene` (or the first scene; "timeline" plays the timeline).
- While an arrangement plays, its `reverb` and `master_fx` are the mixer's; the player's `cue_map` still gives `trigger()` its sounds and the ducking.
- `audio_output = false` keeps the player silent while code pulls the stream (`live.render_playing`), as the tests do.
- A stinger with a lead-in (a negative `offset_s`, like a riser) can only play whole when the switch is known that far ahead; a game's switch is known at most a bar ahead, so give game scenes stingers that land on the downbeat (a crash), and keep risers for the timeline.
- `AKCueBridge.arrangement` scores a motion kit composition with the arrangement's timeline (it takes over from `song`), baked or LIVE; `AK.render_cues(..., arrangement)` and `AK.track_key` take one too (`AK.as_song`).

The racing demo is all of this in one scene: `demo/racing/race_demo.tscn` (see `demo/racing/README.md`).

### Track effects

`tracks = [{name = "drums", fx = [{type = "compressor", threshold_db = -24.0, ratio = 6.0}, {type = "eq", high_db = 3.0}]}]`

A track's `fx` is an insert chain of the streaming effects (chorus, flanger, phaser, eq, compressor, saturate, delay, reverb, filter, limiter and the character effects; the specs of a patch's `effects`, `docs/synth.md`). It runs on the track's lanes mixed together:

```
notes (level, pan, intensity fade) -> track sum -> inserts -> + shared reverb return -> master chain
                                   \-> reverb send (before the inserts)
```

- **Baked** (`AKSong.render`): the group's lanes are summed from song time 0 and run through `AKStreamFx` over the whole song plus a settling tail (`AKSong.INSERT_TAIL_S`, 1 s, or a delay's longer tail), so filters and compressors finish moving; the stem is `music.<track>`.
- **Live** (`AKLive`): the track's lanes share one bus (`lane_bus` follows `lane_groups`), whose insert chain (`AKLiveStream.set_bus_fx`, `ak::Fx`) runs after the bus fader (where intensity fades happen, as the bake's note levels) and before ducking. Chains restart clean when a song starts playing, so they line up with a bake; an edit restarts only the chains that changed.
- The two agree to float rounding: chorus, flanger, phaser, eq, compressor and saturate each measured live against its bake at about 141 dB SNR (`tests/test_mixer.gd`).
- Cost: 10 tracks with two effects each take about 7% of a core on the test VM (the gate is 10%).
- `AKLive.levels()` gives each track's (and the master's) peak of the last block for meters.

## AKSample

One sound to play at pitch: the instrument of a sample loop, a piece of a kit, or the `sample` voice in any recipe.

| Property | What it is |
| --- | --- |
| `source` | A `.wav`, `.aif` or `.ogg` in the project, or a recipe `.tres` path |
| `recipe` | A recipe to render as the sample (wins over `source`). Rendered once and cached by its bake key |
| `root_note` | The MIDI note it was made at: playing that note plays it as made |
| `start_s`, `end_s` | Trim (end 0 = the sound's end) |
| `mode` | `oneshot` plays to its end whatever the note's length; `gate` stops at the note's end with a `release_s` fade; `loop` repeats `loop_start_s`..`loop_end_s` while the note is held, then releases |
| `loop_start_s`, `loop_end_s` | The loop, in seconds of the trimmed sound (end 0 = the trimmed end) |
| `release_s` | Fade after the note ends (gate and loop), a time constant |
| `gain_db`, `reverse` | Level; play the trimmed sound backwards |
| `fade_in_s`, `fade_out_s` | Fades over the start and end of each note as it plays (0 = none) |
| `data`, `data_r`, `data_rate` | A file source's decoded samples, saved with the resource: `data` is the left channel (or the mono sound), `data_r` the right (empty for mono) |

```gdscript
var s := AKSample.new()
s.source = "res://audio/samples/marimba_c4.wav"
s.import_source(true)      # decode into data; true also takes a WAV smpl / AIFF INST chunk's root note and loop
s.mode = "gate"
ResourceSaver.save(s, "res://audio/samples/marimba_c4.sample.tres")
```

**How it plays.** The `sample` voice resamples by `2^((note - root_note) / 12)` (times the file's rate over 48 kHz) with 4-point Hermite interpolation, the same interpolation `AKLive` loops use. At the root note a sample made at 48 kHz plays back sample for sample. Velocity scales the level. A stereo file stays stereo (a file whose two channels are identical is kept mono): the voice plays both channels the same way (`render_stereo`, which `AK.render` uses for any voice that has one), and a layer's or recipe's `pan` is then a balance that turns the far channel down. `samples()` gives the mono mix, for anything that analyses the sound; `stereo_samples()` gives `[left, right, rate]`; `is_stereo()` says which. Recipe sources are mono. The voice is in GDScript (`AKSampler.play`) and in the native core (`AKNative.sample_play`), the same steps in doubles, so both give the same bits.

**In exported games.** Godot imports project audio into streams that can't be read back sample by sample (and often compresses them), and exports don't carry the source files. So a file source is decoded in the editor into `data`, which is saved in the `.tres` and is what plays. Recipe sources store nothing: recipes render anywhere, natively or in GDScript. Anything baked is a plain WAV, as before.

**Bake keys** hash the sample's settings and its sound (a recipe's bake key, or a hash of the data, both channels for stereo), so editing either re-bakes. A mono sample's key is what it was before stereo existed.

### Reading audio files

`AKAudioFile.read(path)` gives `data` (mono floats: the mean of the channels), `left` and `right` (a two-channel file's channels; empty otherwise), `rate`, `channels`, `bits`, `error` ("" when it read), and from a WAV `smpl` or AIFF `INST` chunk `root_note` (out-of-range values are ignored) and `loop`. The format is told by the file's first bytes, not its extension (some packs ship AIFF files named `.wav`); `AKAudioFile.is_audio_ext(ext)` lists the extensions the editor offers.

| Format | How |
| --- | --- |
| WAV | The kit's own reader: PCM at 8, 16, 24 or 32 bits; 32- or 64-bit float; WAVE_FORMAT_EXTENSIBLE; any channel count and rate. Compressed WAVs (ADPCM and the like) are refused with a message |
| AIFF, AIFF-C | The kit's own reader: PCM at 8, 16, 24 or 32 bits, big-endian or little-endian (`sowt`); 32- or 64-bit float (`fl32`, `fl64`); any channel count and rate (the 80-bit extended rate is rounded to whole Hz). Compressed AIFF-C (`ima4`, `ulaw` and the like) is refused with a message |
| OGG Vorbis | Godot's own decoder: `AudioStreamOggVorbis.load_from_file`, pulled through its playback at exactly one source sample per output sample. Measured at 136 dB SNR against a reference decode (`tests/loops/`); the playback's first 2 frames (its interpolator's history) are dropped |
| Anything else | Not read; convert to WAV, AIFF or OGG |

## The `sample` voice

```gdscript
{voice = &"sample", params = {sample = "res://audio/samples/marimba_c4.sample.tres", freq_hz = 392.0, gate_s = 0.3}}
```

| Parameter | Default | What it does |
| --- | --- | --- |
| `sample` | "" | The AKSample or its path, or an array of alternate takes; empty plays a soft mallet at C4 |
| `freq_hz` | 261.63 | Pitch to play (the sample's root pitch plays it as made; the sequencer retunes it) |
| `velocity` | 1 | Level, and which velocity layer plays |
| `gate_s` | 0.3 | How long the note is held (gate and loop modes) |
| `length_s` | 0 | Total length; 0 = to the sample's end (one-shot) or the gate plus five release times |
| `layers` | [] | Velocity layers: `[{sample, up_to}]`, each `sample` one AKSample, a path or an array of takes; empty plays `sample` |
| `hit` | 0 | Which alternate take plays (modulo their count); a recipe's `round_robin` sets it hit by hit |

**Layers and takes.** A hit plays the first layer whose `up_to` reaches its velocity (the top layer also takes anything louder). A layer given as an array (or `sample` given as one) is a set of alternate takes: take `hit % count` plays. Set the recipe's `round_robin` to the cycle length and `AK.render` gives every voice with a `hit` parameter the hit number modulo it; songs and `AKLive` count hits per lane or cue, so a lane of hits plays take 1, 2, 3, 1, 2, 3. Bake keys include the hit only when `round_robin` is set. Every take is shifted by the interval `freq_hz` gives `sample` (each from its own root), and velocity still scales its level.

`sample.to_recipe(semitones, gain_db, pan)` makes such a recipe at the sample's root, with velocity bound to intensity; loops and kits use it.

## AKKit

The instrument of a percussive loop: `pieces`, one per row.

```gdscript
pieces = [
	{name = "kick", sound = "res://addons/audio_kit/library/kicks/kick_punch.tres", gain_db = -1.0},
	{name = "closed_hat", sound = "res://addons/audio_kit/library/hats/hat_closed_tight.tres", gain_db = -9.0, pan = 0.15, choke = "hats"},
	{name = "open_hat", sound = "res://addons/audio_kit/library/hats/hat_open_short.tres", gain_db = -10.0, pan = 0.15, choke = "hats"},
]
```

| Key | What it does |
| --- | --- |
| `name` | The row's name, and the lane `drums.<name>` |
| `sound` | An AKSample, an AKRecipe, or a path to either; recipes are wrapped in a sample (rendered once). An array of them: alternate takes, played in turn (round-robin) |
| `layers` | Velocity layers instead of one `sound`: `[{sound, up_to}]`, each `sound` one sound or an array of takes, `up_to` the loudest velocity it plays (0..1; the top layer also takes louder hits) |
| `gain_db`, `pan` | Level and balance in the kit |
| `tune_semitones` | Retune the piece (by resampling) |
| `choke` | A group name. A hit cuts every piece of its group still ringing, itself included: a closed hat stops an open one, and an open hat hit again restarts. "" = no group |
| `gate` | true: the piece stops at the note's end, with its sample's release (a held open hat). false (default): it plays out, the usual drum behaviour, and the note's length is ignored |

**Layers and takes.** A drum recorded at several strengths, or several times, is one piece:

```gdscript
{name = "snare", layers = [
	{sound = "res://drums/snare_v1.sample.tres", up_to = 0.35},
	{sound = "res://drums/snare_v2.sample.tres", up_to = 0.7},
	{sound = ["res://drums/snare_v3a.sample.tres", "res://drums/snare_v3b.sample.tres"], up_to = 1.0}]}
```

`piece_recipe(i)` gives the `sample` voice the layers and takes (a gated piece gates every take) and sets `round_robin` to the least common multiple of the layers' take counts (at most 64), so each layer cycles through its own takes. `piece_layers(i)` lists them as `[{up_to, takes = [AKSample]}]`, softest first; `piece_sample(i)` is the top layer's first take (it also sets the pitch the others follow); `piece_take_count(i)` counts every take. A plain piece is one layer of one take, and plays and hashes exactly as before.

**Kit files.** `AKKit.load_json(path)` loads a kit made by the drum library tools (`tools/drum_prep/README.md`, Kits): a JSON file whose pieces name WAVs inside a collection folder, `root` giving the collection relative to the file. Pieces get `AKSample`s that decode from the WAVs on first play, shared between kits that use the same file; their other keys (`category`, `kind`, `sure`) stay on the pieces. `AKKit.from_dict(d, root)` does the same from a dictionary. The files stay outside the project, so copy a kit in to ship it. The Loops page's Drums tab browses the whole drum library and copies kits in (`docs/drums.md`).

**Choke groups, exactly.** When the loop is unrolled, each hit of a grouped piece gets the time to the next hit (strictly later) of any piece in its group in the same section, written as a fifth value on the pattern event (`[beat, length, midi, velocity, cut_beats]`). The sequencer turns it into seconds through the tempo map and renders the note with the `_cut_s` override: `AK.cut` fades the sound over 3 ms (`AK.CHOKE_FADE_S`) into the cut and stops it there. Baked and live playback render notes through the same overrides, so they cut identically. Hits at the same instant don't cut each other, and nothing cuts across a section boundary: the last open hat of a section rings into the next.

## Drum patterns

A drum pattern is a beat written by piece name instead of kit row, so it plays on any kit. The kit ships 870 of them in `addons/audio_kit/library/patterns/` (text, original, Apache-2.0); yours are saved to `res://audio/patterns/`. The Loops page's **Patterns** tab browses them (`docs/sound_lab.md`).

```json
{"name": "Boom bap", "style": "hip-hop", "bpm": 90, "swing": 0.58, "bars": 1, "division": 16,
 "tags": ["swung"], "about": "Kick, snare, kick-kick, snare: the 90s head-nod.",
 "lanes": {"kick":       "X... ...x ..X. ....",
           "snare":      ".... X... .... X...",
           "closed_hat": "x.x. x.x. x.x. x.x."}}
```

| Key | What it is |
| --- | --- |
| `name`, `style`, `tags`, `about` | For the browser: `style` is its menu, the rest is searched |
| `bpm`, `swing` | A tempo it sits well at; swing as on `AKLoop` |
| `bars`, `division` | Length and the grid's note value, as on `AKLoop` (`division` 16, 32, 12 or 24) |
| `meter`, `grouping` | `"7/8"` and `"2+2+3"`: the bar, as `AKLoop`'s `beats_per_bar` / `beat_unit` and `grouping`. 4/4 when absent |
| `lanes` | Piece name → step string, one character a grid cell (16 a bar of 4/4 in 16ths, 14 a bar of 7/8, 20 a bar of 5/4): `X` 1.0, `x` 0.75, `o` 0.5, `1`–`9` ninths (a ghost note is `2`), `.` a rest; spaces and `\|` only group. A string shorter than the pattern repeats to fill it |
| `hits` | What the grid can't say: `[tick, piece, velocity]` or `[tick, piece, velocity, length]`, 96 ticks a beat (a flam's grace note, an odd velocity) |

A file holds one pattern, or `{"patterns": [...]}` with many; keys beside `patterns` (`style`, `bpm`, `swing`, `division`, `bars`, `meter`, `grouping`, `tags`) are what its patterns start from.

```gdscript
var lib := AKDrumPatterns.new()
lib.load_all()                                        # the kit's and res://audio/patterns/
var p := lib.find("Boom bap")                         # or lib.filter("ghost notes", "breaks")
var loop := p.to_loop(AKLibrary.kit("boom"))          # an ordinary percussive AKLoop
lib.save(AKDrumPattern.from_loop(my_loop, "My beat")) # res://audio/patterns/my_beat.json
var got := lib.query({style = "jazz", meter = "3/4", sort = "tempo"})   # {items, counts}
lib.set_favourite(p, true)                            # kept in a user file, not in the pattern
```

`query(filter)` takes `query` (search words), `source`, `favourites`, `style`, `meter`, `length` ("2 bars"), `tag` and `sort` (`style`, `name`, `tempo`, `meter`, `length`), and returns the matching patterns with `counts`: for each of style, meter, length and tag, how many patterns each value would leave given the other filters.

**Piece names** are the kits' own, which follow the General MIDI drum map: `kick`, `snare`, `clap`, `rim`, `closed_hat`, `open_hat`, `pedal_hat`, `tom_low`, `tom_mid`, `tom_high`, `crash`, `ride`, `ride_bell`, `cowbell`, `shaker`, `tambourine`, `clave`, `conga`, `conga_low`, `bongo`, `bongo_low`. The drum library's kits use the same names (`docs/drums.md`).

**On a kit without a piece.** `AKDrumPattern.row_for(kit, piece)` gives the row that plays a piece: its own, else the nearest by `AKDrumPattern.FALLBACKS` (a clap on the snare, an open hat or ride on the closed hat, a cowbell on an agogo, clave or rim, congas on toms), else a numbered sibling (`snare_2`); −1 when the kit has nothing close, and those notes are left out (`pattern.missing(kit)` lists them). Where two pieces land on one row at one tick, the louder stays.

**Changing a loop's kit** goes by the same names: `AKDrumPattern.place(AKDrumPattern.loop_named_notes(loop), new_kit)` gives the loop's notes on the new kit's rows. The Loops page does this whenever a drum loop's kit changes, and keeps the beat as it was by name while you try kit after kit, so a clap that one machine lacked is back on the next that has one. Once you edit the notes, the swap goes by what's on the grid.

**The shipped patterns.** 621 grooves in 39 styles (rock, alternative, punk, metal, pop, soul, r&b, gospel, funk, disco, country, blues, jazz; hip-hop, trap, house, garage, techno, trance, hardcore, industrial, electro, synthwave, drum & bass, dubstep, downtempo, lo-fi, trip-hop, experimental; reggae, dub, dancehall, bossa nova, brazilian, afro-cuban, latin, afro, world; odd meters: 5/4, 7/8, 7/4, 9/8, 6/8, 5/8, 11/8 and 3/4), 64 breaks (funk, soul, hip-hop, trip-hop, jungle, big beat and club breaks, one and two bars), 62 fills (one beat, two beats, a bar and two bars; snare, toms, rolls, triplets, 32nds; tagged by length and feel) and 42 variations (half-time, double-time, intros, build-ups, breakdowns, endings). Eighty-one more, tagged `wipeout` and named `WO-…`, are genre archetypes for futuristic-racing soundtracks (trance, big beat, nu skool breaks, drum and bass, 140 bass music), each with a stripped intro version, plus their fills. All are written for this kit, not transcribed from records. A test fails if one doesn't fill its bars, names a piece the kits don't use or shares a name. `addons/audio_kit/tools/patterns_listen.gd` renders any of them on any kit to `out/patterns/`:

```bash
godot --headless --path . -s res://addons/audio_kit/tools/patterns_listen.gd -- --style breaks --kits punch,boom
godot --headless --path . -s res://addons/audio_kit/tools/patterns_listen.gd -- --pattern salsa --root "D:/12_library/gak/processed_drums" --machine "Linn"
```

## The kit-made library

`addons/audio_kit/library/` holds 128 one-shots made from the kit's own voices, shipped as recipes (text, original, Apache-2.0; nothing binary). Each is rendered on demand and cached by its bake key, so it behaves like a sample. Every sound ends with a DC block and a peak normalise to −3 dBFS, so sounds of one kind sit at one level; kits balance them with each piece's `gain_db`.

| Folder | Sounds |
| --- | --- |
| `kicks` (14) | round, punch, sub, boom_long, 909, tight, click, dusty, room, distorted, soft, deep, electro, thump |
| `snares` (12) | tight, fat, crack, 808, 909, room, dusty, brush, rimshot, electro, soft, long |
| `claps` (8) | classic, tight, wide, 808, room, dusty, snap, crowd |
| `hats` (14) | closed (plain, tight, soft, 808, dusty), open (plain, short, 808, dusty), pedal (plain, 808), room, open room, noise |
| `cymbals` (8) | crash (plain, bright, dark), ride (plain, dry), ride bell, splash, china |
| `toms` (9) | low, mid, high; each plain, electro (a longer pitch drop, driven) and room |
| `perc` (16) | rim, rim dry, cowbell, cowbell 808, clave, wood block high and low, conga high and low, bongo high and low, shaker, shaker long, tambourine, triangle, snap |
| `bass` (12, root C2) | sub, 808, saw, square, reese, fm, fm growl, pluck, acid, wood, soft, pulse |
| `keys` (12, root C4; glass and music box C5) | pluck bright and soft, harp, marimba, vibes, glass, kalimba, music box, epiano, fm bell, steel drum, organ hit |
| `pads` (8) | warm, bright, hollow (root C3), glass (C4), drone low (C2); textures air, vinyl, wind (unpitched) |
| `fx` (9) | riser, riser tone, downlifter, impact, zap, noise sweep, reverse crash, tape stop, glitch |
| `vox` (6, root A3) | formant hits: ah, eh, ee, oh, oo, hey |

Pitched sounds record the note they were made at as metadata `ak_root_note` (unpitched −1); `AKLibrary.sample_for(path, mode)` makes an AKSample rooted there, 3 dB down (`PITCHED_TRIM_DB`), so one note peaks near −6 dBFS as a preset patch does and chords have room:

```gdscript
var keys := AKLoop.new()
keys.kind = "sample"
keys.instrument = AKLibrary.sample_for("res://addons/audio_kit/library/keys/epiano.tres")
keys.notes = [[0, 192, 57, 0.6], [0, 192, 60, 0.6], [0, 192, 64, 0.6]]   # an A minor chord, two beats
```

### Default kits

`addons/audio_kit/library/kits/`: five `AKKit`s of 13 pieces each, in this row order: kick, snare, clap, closed_hat, open_hat, pedal_hat (the three hats choke each other, group `hats`), tom_low, tom_mid, tom_high, crash, ride, and two percussion pieces.

| Kit | Character | Its percussion |
| --- | --- | --- |
| `boom` | Long 808-style kick and snare, 808 hats | cowbell 808, rim |
| `punch` | Tight and dry | rim, shaker |
| `room` | Everything in a small room | rim, tambourine |
| `lo-fi` | Dusty: low-passed and bit-crushed | rim, shaker |
| `electro` | Bright 909-style, driven toms | cowbell 808, clave |

`tools/make_library.gd` writes the library and the kits from `AKLibrary` (as `make_patches.gd` and `make_bank.gd` do), and a test fails if a file goes stale. To change a sound, edit `loops/library.gd` and run the tool, or copy a recipe into your project and edit it there. `tools/loops_listen.gd` renders the same beat on every kit (and a bass and keys sample loop on `boom`) to `out/loops/`; `--sounds` adds every library sound.

## Limits

- Stereo is two channels at most: files with more are folded to mono when read. Recipe sources are mono.
- Notes don't carry across notes: each note is its own cached render (as for songs since phase 3), so a synth loop's glide or legato between notes doesn't carry. Nor does the loop's tempo reach the patch: its arpeggiator plays each note alone, and its tempo-synced LFOs and delay follow the patch's own `tempo_bpm`.
- Meters are /4 and /8 (no /16, so a 7/16 is written as a fast 7/8), and one meter a loop: a bar of 7 followed by a bar of 8 is a two-bar loop in 15/8. An arrangement has its own meter (whole beats in the Sequencer): a loop in another meter plays every note in time but drifts against the arrangement's bar lines, and clips are still cut by the arrangement's bars. Swing moves off-beat 16ths in any meter; in /8 meters that is rarely what you want. Recording's metronome clicks quarter notes after the count-in.
- A kit whose pieces are unnamed or numbered (`other_3`) plays only the pieces a pattern can find by name.
- Choke groups act within a loop and a section (an arrangement clip's stretch of a section), not across loops or section boundaries.
- Velocity changes the level and, with layers, the take; there's no velocity low-pass.
- The OGG path relies on Godot's Vorbis playback; it is pinned by a test against a reference decode, so a Godot change that moved it would show.
- The library's sounds are the kit's synthesis: drum-machine and synth character, not acoustic recordings.
