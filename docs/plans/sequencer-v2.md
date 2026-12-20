# Sequencer v2: audio, transitions and game parameters

The Sequencer (`docs/plans/loops-sequencer.md`, phases 8 to 10) arranges loops as scenes and as a timeline, mixes them and plays them in a game. Building a whole song with it (tutorial 14) showed where it stops short, and three of the gaps are in the way of connecting music to gameplay. This plan closes them in five phases. Each phase is usable on its own and ends at a gate that a test checks.

## What's missing

- **Audio.** The timeline plays loops of notes only. A recording, a spoken line or a sound effect had to be wrapped by hand in a sample loop with a root note and one note.
- **Transitions.** A fill before a section change is a hand-made scene painted over one bar. A game that switches scenes live gets no fill: it can only ask for the switch on the next beat, bar or scene end.
- **Game control.** A game can switch scenes and set one `intensity` number. Nothing else about the music follows game state, and the editor can't rehearse what the game will do.
- **Scenes and timeline drift apart.** Paint copies a scene onto the timeline once; later edits to the scene don't reach it.
- **Smaller things.** The kit lives in each loop, so changing drum machine means editing every drum loop. Faders show no numbers. Automation lanes were deferred in the first plan.

## What the established tools do

- **Ableton Live** has the same two views (a grid of launched clips, a linear arrangement). Audio clips are first-class in both, and follow actions let one clip trigger the next.
- **Wwise** plays music as segments with entry and exit cues and keeps a table of transitions: for each source and destination, where to leave (next bar, next cue, exit cue) and an optional bridging segment. Stingers play over the music at game moments.
- **FMOD Studio** puts the logic on the timeline: loop regions, transition markers and regions with conditions on game parameters, quantised to the beat, with short transition timelines between leaving and arriving.

## Phases

### 1. Audio clips

A sound as a timeline clip or a scene cell.

- A clip's or cell's `loop` may be a sound: an `AKSample`, the path of one, a `.wav`/`.aif`/`.ogg`, or a kit-made sound's recipe.
- It plays as recorded from the clip's start: once, cut with a short fade where the clip ends, or again and again with `repeat`. Clip keys: `gain_db`, `fade_in_s`, `fade_out_s`, `start_s`, `repeat`.
- A clip placed over it stops it, and it resumes after, where it would have been. Markers don't interrupt it.
- The Sequencer page lists sounds beside loops, takes audio files dropped from the FileSystem dock, draws the waveform in the clip, and edits the clip's settings in a row above the timeline.
- Pseudo-Speech gets **Save WAV** and the Creature page **Save to sounds**, both writing among the project's sounds.
- An audio file gets an `AKSample` beside it holding the decoded sound, so a game plays the clip without the file.

Left out on purpose: time-stretching (a sound plays at its own speed and pitch) and recording from a microphone.

**Gate** (`tests/test_audio_clips.gd`): a sound plays from the clip's start at its own pitch, is cut at the clip's end with a fade, takes gain, fades and a start offset, repeats, stops under a clip over it and resumes, is unchanged by markers, saves and loads, plays live as it bakes (90 dB SNR or better), and is placed and edited through the Sequencer page's own controls.

**Status:** built on `sequencer-audio-clips`. The gate passes; live against bake measures 150.5 dB.

### 2. Transitions

A table per arrangement of what happens between scenes.

- A rule names a source scene and a destination (either may be "any"), when to leave (next beat, next bar, the scene's end, now, or as asked), and what to play on the way: a fill (a loop or a sound per track) for whole bars, and a stinger on arrival.
- The fill is a bridge between the two scenes: the scene plays to the bar line, the fill plays while the other tracks carry on in phase, then the destination starts. A switch asked mid-bar can't put the fill before the bar line it leaves on, so it goes after.
- `play_scene` follows the rule that matches. The Sequencer's scene launching does too, so the editor plays what the game will.
- **To timeline** writes a rule's fill over the bars before a change, replacing the hand-painted fill scene.

**Gate** (`tests/test_transitions.gd`): a scene switch asked for mid-bar leaves on the bar line, plays the rule's fill for its bars with the kept tracks in phase, and lands on a bar line to the sample; `leave` overrides what was asked; a switch during a bridge changes where it arrives; the stinger plays on arrival; with no rule, behaviour is as before; live matches a bake of the same sequence (90 dB SNR or better); a fill paints onto the timeline; the Sequencer page edits and plays rules through its own controls.

**Status:** built on `sequencer-transitions`. The gate passes; live against bake measures 111 dB or better. Left out: a named cue inside a scene as a leave point (scenes have no cues yet).

### 3. Game parameters

Named numbers a game sets, beyond intensity.

- An arrangement declares parameters (name, range, default). A parameter can drive a track's level, a setting of a track's insert, or which scene plays (ranges of the value mapped to scenes, switched through the phase 2 rules).
- `AKLivePlayer.set_parameter(name, value, glide_s)`.
- A **Game** view in the Sequencer: a slider per parameter, to rehearse the game's behaviour by ear.
- The native core gains `AKLiveStream.retune_bus_fx`, which gives a bus's inserts new settings while keeping their running state, so an effect setting can move without a click.

**Gate** (`tests/test_parameters.gd`): a bake is the song at the parameters' values; live at a value matches that bake, whether the value was there from the start or set by the game (90 dB SNR or better); a sweep retunes the insert in place with no restart and no dropout, and ends where the bake at the new value is; a parameter crossing into another scene's range switches on the bar through the matching transition; the Sequencer page edits parameters and rehearses them through its own controls.

**Status:** built on `sequencer-parameters`. The gate passes; live against bake measures 141 dB. Left out: links to the master chain and the shared reverb (a master chain change restarts playback, and reverb zones already move the reverb), and recording a rehearsal as a cue sheet.

### 4. Linked scenes

- A scene placed on the timeline is a linked block: editing the scene updates every place it's used. **Unlink** turns one block into ordinary clips.
- Paint remains as the unlinked form.

**Gate** (`tests/test_linked_scenes.gd`): a block sounds exactly as the painted scene does; editing a cell of the scene changes the linked timeline's song, in every block of it, and not a painted one; unlinking gives clips that sound the same and no longer follow; a clip or a transition's fill placed over a block plays there and leaves it whole; linking trims what was there; the Sequencer page links, shows, renames, deletes and unlinks blocks through its own controls; the timeline plays live as it bakes.

**Status:** built on `sequencer-linked-scenes`. The gate passes; live against bake measures 149 dB.

### 5. Automation and polish

- Automation lanes on the timeline for track level, pan, send and effect settings.
- A kit or instrument override per track, so one change moves every loop on it.
- Numbers on the mixer's faders, and mixer changes that reach sounding notes.

**Gate** (`tests/test_automation.gd`): a bake hears a level, a pan, a send and an effect-setting lane; live playback with all four matches the bake (90 dB SNR or better), sequenced and scheduled whole, from part-way in, and round a looped range; a fader and a pan moved while one long note sounds reach that note; a track's instrument plays every loop of its kind on it, on the timeline and in the scenes, without changing the loops; the Sequencer page draws, moves, removes and clears lane points, shows the faders' numbers, and its timeline with a lane plays live as it bakes.

**Status:** built on `sequencer-automation`. The gate passes; live against bake with four lanes measures 147 dB. How it's built: a track's level, pan and send moved from each note to the track's bus in the live mixer (`AKSong.group_mix`; a bake still adds them per note), which is what lets a mixer move reach sounding notes, and a lane is a curve on top of that bus, worked out per sample from the same points in the native mixer and in the bake. Effect settings change every 256 samples while they move. Left out: curved segments (lanes are straight lines), lanes on the master chain and the shared reverb, and lanes in the scenes (parameters do that job there).

## Order

Phase 1 removes the hack that prompted this plan. Phases 2 and 3 are the ones that connect music to gameplay, and 3 needs 2: a parameter that chooses scenes switches them through the transition rules. Phases 4 and 5 are workflow.
