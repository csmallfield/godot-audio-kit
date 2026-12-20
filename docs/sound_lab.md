# The Sound Lab

The **Sound Lab** is a main screen in the Godot editor, beside 2D, 3D and Script, with six pages: **SFX** for quick game sounds, **Synth** for building and playing instruments, **Flavor** for a patch from a few knobs named for what you hear, **Loops** for writing loops on a grid while they play, **Sequencer** for arranging loops as scenes and on a timeline, and **Pseudo-Speech** for gibberish voices that follow a line of dialogue. Everything it makes is an ordinary resource or WAV in your project.

## SFX

Press a category (pickup, jump, laser, hit, explosion, power-up, UI click, confirm, cancel, blip, or random) to hear a new sound of that kind; type a seed to get one back; **Mutate** nudges it. Edit any number in the inspector on the right and it replays. **Bake WAV** writes it into the project (`res://audio/sfx/` unless changed), **Save recipe** keeps it as text, **Save stream** keeps it as an `AKRecipeStream` that varies a little on each play. In code: `AKSfxGen.generate(&"jump", 42)`.

## Synth

What the synth can do, in one list: `docs/synth.md`, What it can do. Tutorial 10 builds a pad with LFOs, the matrix, macros and effects; tutorial 11 finds patches in the library.

```
┌ Library ───────┐┌ name   New  [save name]  Save  category  Inspector ┐
│ search  [all]  ││ ┌ Oscillator 1 ┐┌ Oscillator 2 ┐ + Oscillator ┌Scope──┐│
│ acid_bass bass ││ │ shape level  ││ ...          │              │ wave  ││
│ brass   brass  ││ └──────────────┘└──────────────┘              │Spectrum│
│ ...            ││ ┌ Voice ┐┌ Filter ┐┌ Amp envelope ┐ ...       │Preview │
├ Song ──────────┤│ ┌ Modulation matrix ──────────┐┌ Effect 1 ┐  │ note   │
│ open play save ││ └─────────────────────────────┘└──────────┘  └────────┘│
│ lanes          ││ Oct- Oct+ Velocity Sustain  All off  MIDI input        │
└────────────────┘│ [ keyboard ]                                           ┘
```

**Library.** Every patch in the kit (`addons/audio_kit/patches/`), the creative library (Flavor sounds: the kit's in `addons/audio_kit/patches/creative/`, yours in `res://audio/patches/creative/`, yours winning a shared name; **Open in Flavor** reopens one with its knobs), the General MIDI bank, your own folder (`res://audio/patches/`) and any library folders of converted patches (`docs/plans/patch-library.md`).
- **Library folders…** adds a folder holding a `gak_library.json` (written by `tools/patch_library/index.py`; the folders are kept in the editor setting `audio_kit/library/roots`). **Rebuild indexes** reruns the indexer from there.
- **Search** matches words in the name, bank, creator and tags. The menu beside it sorts: A-Z, stars, surest category, closest to its source (the conversion's spectral error), or shuffled.
- **Filters** opens the filter menus: category (bass, lead, pad, keys, pluck, bell, strings, brass, organ, woodwind, arp, perc, fx, voice, other), source (the converter or tool that made it, `kit`, `sound-lab`, `flavor`, or `creative` for the creative library), origin (`default`: ships with the kit; `ingested`: a library folder; `created`: yours), maker and model of the synth a patch emulates, creator, bank, minimum stars, **Favourites**, **Sure category** (hides guessed categories) and **Show hidden**. Each choice shows how many patches it leaves. **Clear** resets them all.
- **The list** shows 300 patches at a time (**More** adds more). A category with "?" is a guess. Click to pick, double-click to hear it.
- **The picked patch**: its source, bank, creator, what it emulates, where its category came from, and other banks holding the same sound. Below that are the stars (click the current rating to clear it), ♥ to make it a favourite, **Hide**, your own category for it, **Use in project** (copies it into your folder with its category and where it came from), and your tags (comma separated, Enter to keep).
- **Ratings stay outside the patches.** Stars, favourites, hidden patches, your categories and your tags go in one file per machine, in the editor's data folder (`audio_kit/library_user.json`). They never go into a patch file.

A kit, bank or library patch opens as a copy, so the files it came from never change; **Save** writes your version to `res://audio/patches/<name>.tres` and from then on you're editing that file. **New** starts from a blank patch (one saw, an open filter, a plain envelope). The category menu in the toolbar sets the patch's own category.

**Panels.** Every part of the patch, in panels that flow to fit the width:

| Panel | What's in it |
| --- | --- |
| Oscillator 1–16 | Shape (sine, triangle, saw, square, pulse, noise, morph, table, pd, sample, partials, modal, grains), level, semitones, cents, pan, filter (through it or around it; with filter 2: filter 1, filter 2, both or none); color for noise (white, pink, red); width for pulse; position for morph and table; the wavetable for table; for pd the wave, second wave, window, amount and noise modulation. For the plain shapes, **Stack** (copies of this oscillator alone) and its spread once above 1, and **Start phase** (a box: unticked, notes start at 0 or at seeded random phases). FM from (another oscillator, or itself for feedback) with its depth and the **FM mode** (phase, pitch or linear), sync to and ring from (these once there are two oscillators). **Drift share** once the patch drifts. **sample**: the sound (**Pick…** opens the sound browser, the kit-made library and the project's sounds, with **Other file…** for any .wav, .aif, .ogg or an AKSample or AKRecipe `.tres`), key track and start. **partials**: a count and rolloff, or with **Edit as a list** each partial's ratio, level and decay (**+ partial**, **x**, **Use a count**); decay, damping, stretch, hardness, normalize. **modal**: the same, with the material, what excites it (struck, or another oscillator) and **Edit modes** (the material's modes written out to edit). **grains**: source, window, density, grain length, jitter, spray, pan spread, and for a sample source the sound, key track, position and position jitter. **Op** shows the operator fields (shown anyway when any is set): its own level, shape and pitch envelopes, ratio, fixed frequency, feedback, velocity, a list of FM modulators (**+ FM modulator**), key scaling (**+ Key scaling**), and a DX7 operator's raw frequency when the patch has one. **x** removes one (links to it are cleared, later ones renumbered); **+ Oscillator** adds one, up to 16 |
| Voice | Mode (poly, mono, legato), note priority and **Retrigger from zero** (mono and legato), polyphony, unison, detune, side voices (the unison voices' level), the interval on every other unison voice (with unison above 1), spread, glide, bend range, velocity sensitivity, velocity curve, gain, pan, seed (**New** rolls one); quality switches: **Nyquist clamp**, **Band-limited sync**, **Sinc BLEP** |
| Tempo and arpeggiator | The patch's tempo; the arpeggiator off or on, and once on its mode (up, down, up-down, random), octaves, rate (a note length) and gate. Off keeps its settings (`on = false`) to turn it back on |
| Analogue and keys | Drift (cents, and its rate once set); slop per voice slot (pitch, cutoff, envelope times, level); voice-slot pan (**+ slot**, one slider per slot, **x**); a level by key (**+ key point**: a key and dB per point, joined by lines) |
| Filter, Filter 2 | Type (including allpass, comb and formant); cutoff; Q and slope for the state-variable types, resonance, drive and poles for the ladder, the low, band and high mix for `mix`, gain for the shelves, feedback and damping for the comb; for formant the vowel, voice (bass, tenor, alto, soprano), shift and formant Q in place of cutoff and Q. Filter 1 has **Diode** (the 2-pole types and `mix`; then an optional damping in place of Q), **Loop gain** (the filter block's output back into its input, through tanh), the saturation (a box: gain, then its ceiling and curve) and the pre-filter's **Low-pass** and **High-pass** (a box each). Filter 2 is off until you pick a type; then its routing (series or parallel) |
| Comb (tuned to the note) | Off or on; once on, semitones, cents, feedback, damping (a box) and its key tracking |
| Amp envelope (env1), Envelope 2 ... 8 | Mode: ADSR (attack, decay, sustain, release, decay curve), stages (each stage's time, level and curve; the sustain stage; **+ stage**, **- stage**), DX7 (four rates and levels, output level, rate scaling, velocity), DX7 pitch, or CZ (what it drives, each step's rate and level, the sustain and end steps; **+ step**, **- step**). ADSR and stages envelopes have a **Trigger**: key down, or key up (a release layer: it waits for the key-up, then runs once). A picture of the shape: drawn for an ADSR, rendered by the engine for the others (a note held, then released). Switching mode starts from a template of that mode. **+ Envelope** adds env4 .. env8; **x** removes one (oscillators and matrix rows using it let go, later ones renumbered) |
| LFO 1 ... 8 | Shape (sine, triangle, saw, square, random, smooth, custom), sync (a note length at the tempo, or off for the rate in Hz), rate, delay, phase, **Free-running**; width for square. A custom shape gets a strip to draw on (drag across it; each stroke is one undo step), the number of points, joined or stepped, and **Once** (a drawn envelope). **+ LFO** adds lfo3 .. lfo8; **x** removes one (matrix rows using it go, later ones renumbered) |
| Macros | Four knobs, 0..1: the sources macro1 .. macro4 |
| Modulation matrix | Rows of source → destination × amount, and **×**: a second source multiplying the row (× 1 for none), then once that is set a second **×** for a third source (`via2`). The amount slider's range follows the destination (±24 semitones for pitch, ±8 octaves for cutoff, ±6 octaves for an LFO's rate ...); besides pitch, cutoff, q, amp, pan, the LFO rates, feedback and each oscillator's pitch, level, fm, width and position (osc1.pitch ..., or osc.pitch for all), cutoff2 and q2 appear with filter 2, comb.feedback, comb.pitch and comb.damp with a comb, vowel and vowel2 with a formant filter, envN.time, .attack, .decay and .release for stages envelopes, and fxN.key for each effect's settings the matrix can move (fx1.rate_hz ...). **+ Row** adds one (up to 32), **x** removes it |
| Effect 1 ... | Each effect's settings; for an effect with a mix, **Dry** and **Wet** (dimmed while they follow the mix; moving one gives it a gain of its own, and **mix** goes back); for the delay, its sync (a note length, which hides the time), mode (stereo, cross, ping-pong) and spread; for the stutter, rate and resample sync. **↑ ↓** reorder, **x** removes. **Add effect** offers every effect type |

**Boxes beside sliders.** Some settings are off until set (a start phase, saturation, the pre-filter, a comb's damping). Their slider has a box: ticking it writes the slider's value, clearing it removes the key; moving the slider sets it too. Everywhere else an unset key shows the engine's default, and nothing is written to the patch until you change its control, so patches stay as small as they were.

**Not in the panels yet.** A few finer settings still have no control; set them in the **Inspector** or the `.tres`, and the panels keep them as they are: an oscillator's `phase_with`; a ladder's `pole_mix`; an ADSR's two-stage release (`release_knee`, `release2_s`); a stages envelope's `loop`, `start`, `delay_s`, `hold_s`, a stage's power-curve `amount`, and its time and level scaling (`time_key` ..., `level_velocity`); a DX7 envelope's `key_scaling`, `amp_mod_sens` and `key_offset`; a DX7 LFO (`mode = "dx7"`); a wavetable's own frames; and an airwindows effect's `name` (without one, its **algo** slider picks the plugin). All of them are in `docs/synth.md`.

Sliders for frequencies and times are logarithmic. Click a value to type one (typed values can go past the slider's range). Every change is heard at once (the next note, and a playing note's stream picks it up), and every change is undoable: in the editor it joins the editor's history, so **Ctrl+Z** works; a slider drag counts as one step. The panels are an editor over the same text the `.tres` holds (see `docs/synth.md`), so a patch made here reads and diffs like any other.

**Scope.** The wave and spectrum show what the keyboard is playing (with the native core). **Preview note** renders middle C held 0.6 s and draws the whole note, its attack, decay and release; with the native core it re-renders a moment after each edit, without it press **Render**. When nothing is playing the spectrum shows the preview note's held part. **Play** plays a short phrase (or the preview note without the native core).

**Keyboard.** Click or drag (lower on a key is louder), or the computer keys (`Z S X D C V G B H N J M`, `Q 2 W 3 E R 5 T 6 Y 7 U`; `[` `]` change octave). Tick **MIDI input** for a connected keyboard: velocity, pitch bend, mod wheel, aftertouch and the sustain pedal reach the patch.

**Song.** Open a `.mid` file or a song `.tres`, play it, give any lane another patch from its menu, and save it as text (`res://audio/songs/`). See `docs/midi.md`.

**Match a recording.** Turns an instrument you can play in Auxy (iOS) into two patches that sound like it. **Scale MIDI** writes the three loops to play (`scale_1_run.mid`, `scale_2_holds.mid`, `scale_3_velocity.mid`); in Auxy, give one instrument a scene per loop at 60 BPM and export it with **Export for Bitwig Studio**. **Pick export** takes the `.axbw`, **Match** makes the patches (20–60 seconds with the native core; **Stop** cancels). Then pick a passage (the run, the holds, the velocity pair) and play it as the **Original**, the **Full** patch or the **Lite** one. **Edit full** and **Edit lite** open them in the panels, with the save name filled in; **Save both** writes `<name>.tres` and `<name>_lite.tres` to your patches.

- **Full** keeps a table of the instrument's own waveforms every 3 semitones, taken at points through the note (16 or 24 frames, whichever matches better), so its tone, decay and level across the keyboard are the recording's. 0.1–2.3 MB as text for the nine sounds tried.
- **Lite** keeps one of those tables (at C5) for the whole keyboard, and three fitted curves for how the sound changes away from it: a low-pass that follows the key and moves through the note, two EQs, and a level by key (`key_levels`). Exact at C5, drifting a few dB by the far ends; 6–100 kB, and the filter and EQ are there to edit.
- The status shows each patch's score against the recording (in dB; lower is closer) and the original's score against itself (the same passage played twice), which is as close as a copy of a sound whose voices run free can get.

The match needs the native core. Noise bursts and effects that move (a chorus, a tremolo) aren't matched: the patch holds one moment of them. How it works: `docs/plans/sample-matching.md`.

**Inspector** shows the patch in Godot's own inspector, where the Audio Kit dock plays notes, chords and arpeggios and saves WAVs; the dock's **Open in Sound Lab** comes back here.

## Flavor

A patch from eighteen knobs and five switches named for what you hear (Lean ↔ Beefy, Shut ↔ Quack, Calm ↔ Haunted), acting on a **body**, the starting sound (analogue, plucked string, struck bar, bell, bowed ensemble, reed, pipe, voice, organ, electric piano or texture). Eleven two-way knobs rest in the middle and turn either way; seven add knobs rest at zero and only turn up; the switches sit beside them. Every move rebuilds the patch, so it's heard at once. The toolbar names the sound and has the **Body** drop-down, **Randomise** (a new sound on a body picked at random), **Mutate** (a near neighbour on the same body, with how far), **Undo**, **Reset** (the body's base sound), a menu of the sounds saved here and the creative library's, **Save** (`res://audio/patches/<name>.tres`, its loudness evened out, the knob positions and two named macros kept in it), **Promote…** (a copy into your project's creative library, `res://audio/patches/creative/`, with a name and category; listed with the kit's creative sounds) and **Open in Synth** (a copy for the Synth page's panels; the knobs can't follow edits made there). Below are the scope, a **Limiter** light and the keyboard with **MIDI input**; right-click a knob to link it to a MIDI controller knob. Details: `docs/flavor.md`.

## Loops

```
[Loops|Sounds|Drums|Patterns] [name] New Type Instrument Open ◀ ▶ Rnd  Bars Meter Division Swing  Play 120bpm category Save
search  [all]  Oct- Oct+  -1st +1st  Duplicate Double Halve  Ramp up/down Humanize  Undo Redo  Context
               Guides: Scale Root Fold | [x] Chord Root Type [Cm9      ] C Eb G Bb D
beat_a · perc  +----+------------------------------------------------+
bass_a · synth |kick|#     #           #     #                       |
...            |snr |   #     #           #     #                    |
               |hat |# # # # # # # # # # # # # # # #                 |
               |Velocity  | | | | | |                                |
               Sample or kit settings (root note, mode, trim; or each piece's sound, level, pan, tune, choke, gate)
```

A loop is a few bars of notes for one instrument: a patch (**synth**), a sample played at pitch (**sample**) or a drum kit with a row per piece (**percussive**). The data and the sound library are described in `docs/loops.md`.

**Toolbar.** Type a name; **New** offers synth, sample or percussive (a new loop starts with the pluck preset, the library's epiano, or the punch kit). **Type** changes the kind of the open loop. **Instrument** lists patches (the kit's presets, the bank and yours) for a synth loop, sounds (the kit-made library and the project's own files) for a sample loop, and kits for a percussive loop; **Open** takes a patch to the Synth page. **Bars** (1, 2, 4, 8), **Meter** (below), **Division** (the grid's note: 16ths, 32nds, triplet 8ths or triplet 16ths; only the grid and the snap, never the notes), **Swing**, **Play**/Stop, **Tempo**, a category for the browser, and **Save** (to `res://audio/loops/<name>.tres`).

**Meter.** Three controls set the bar: the number of beats, what a beat is (**/4** quarter notes or **/8** eighths), and a grouping. 5 and /4 is 5/4; 7 and /8 is 7/8. The grid becomes as wide as the bar (14 sixteenths for 7/8) and the notes stay where they are: those past a shorter bar's end are kept but don't play. Tempo always counts quarter notes, so 7/8 at 140 bpm has eighths at 280 a minute. **Grouping** (type `2+2+3`, Enter) says how the beats are counted: the grid draws a stronger line where each group starts, so a 7/8 reads as 2+2+3 or 3+2+2 at a glance. Leave it empty for the usual one (every beat in /4; threes in 6/8, 9/8 and 12/8; twos with a three last otherwise). The Patterns tab's **odd meters** style has beats in 5/4, 7/8, 7/4, 9/8, 6/8, 5/8, 11/8 and 3/4, and a pattern opens in its own meter. The count-in clicks the meter's beats.

**Drum patterns.** The **Patterns** tab on the left lists the kit's 870 drum patterns and your own (`docs/loops.md`, Drum patterns): grooves by style, breaks, fills, and variations such as half-time, intros and build-ups. Finding one:

- **Search** matches words in names, styles, tags, pieces and descriptions (`ghost notes`, `cowbell`, `1 beat`); **all / kit / yours** picks whose.
- Four menus filter: **Style**, **Meter** (4/4, 3/4, 7/8 ...), **Length** (1 bar, 2 bars) and **Tag** (the feel, the length of a fill, the instruments: swung, half-time, four on the floor, ride, congas ...). Each choice shows how many patterns it leaves, given the search and the other menus, so you never pick an empty one.
- **Sort**: by style then name, A-Z, tempo (slowest first), meter (shortest bar first) or length.
- **♡ Favourite** under the details marks the selected pattern; favourites show a ♥ in the list, and the **♥** box lists only them. They're kept in the Godot editor's data folder (`audio_kit/drum_patterns_user.json`), not in the patterns, so they hold across projects for the kit's patterns.
- **Clear** resets the search and every menu.
 A click opens a pattern as a new, unsaved beat on the kit in use (the open drum loop's, else punch) at the pattern's tempo (untick **Tempo** to keep yours); a double-click also plays it. It's then an ordinary loop: edit it and **Save**. **Save loop as pattern** keeps the open drum loop as one of yours in `res://audio/patterns/`, under the loop's name and the tab's tempo, in the style of the pattern selected; **Delete** removes one of yours.

**Trying kits.** A drum loop keeps its beat when its kit changes: every note moves to the piece of the same name, wherever that is in the new kit, and a piece the kit lacks plays on the nearest it has (a clap on the snare) or drops out, the status line saying which. Nothing is lost while you compare: a kit that has the piece plays it again. Three ways to change kit:

- **Instrument** lists the shipped kits and the project's.
- **◀ ▶ Rnd** beside it put the previous, the next or a random kit of the drum library on the loop, from the kits the **Drums** tab's search and filters leave (set Machine to "Roland TR-808" and step through its kits; clear it and **Rnd** picks from all 2,431).
- With the loop playing, a **click on a kit in the Drums tab** puts the loop on it, heard on the next notes. (Stopped, a click plays the kit's own short beat, as before.)

Library kits play straight from the library folder: nothing is copied while you try them. **Save** copies the kit in use into the project (as **Use in project** does) so the saved loop plays without the library; a double-click in the Drums tab copies it at once. Each change of kit is one undo step.

**Guides.** Two tints on the piano rows help you stay in key; neither changes the notes, and neither is saved with the loop.

- **Scale** and **Root** tint the rows in the scale a cool blue (the root a little stronger) and mark them on the key's edge; **Fold** hides the rest. All the common scales are there: major and minor, the modes (dorian, phrygian, lydian, mixolydian, locrian), harmonic and melodic minor with lydian dominant, phrygian dominant and altered, the pentatonics and blues, whole tone, both diminished scales, bebop, and others (double harmonic, hungarian minor, hirajoshi, in sen...).
- **Chord** tints a chord's rows warm (its root stronger) and writes each tone's interval by the key (R, b3, 5, b7, 9). Pick a root and a type from the menus, or type a symbol and press Enter: `Cm9`, `G7b9`, `Fmaj7#11`, `Bbm7b5`, `D/F#`, `C9sus4`, or words such as `C minor 9`. The notes, spelt from the root (C Eb G Bb D), show beside it. A sus chord replaces the third, so `C minor sus 9` shows C9sus4 (C F G Bb D); for a minor chord with a 9th, use `Cm9` or `Cmadd9`. Scale and chord can be on together: a chord tone outside the scale stands out as warm without the blue mark.

**The grid.** Rows are a piano (C3 to C5 for a new loop; **Oct-** / **Oct+** move it, and it opens wherever an existing loop's notes are) or the kit's pieces. Bars are strong lines, beats lighter ones; triplet divisions put three cells on a beat-pair.

| Do | To |
| --- | --- |
| Click an empty cell | Add a note one cell long (drag right to make it longer) |
| Click a note | Delete it |
| Drag a note's body | Move it in time and pitch (a selected group moves together) |
| Drag a note's right edge | Resize it |
| Hold Shift while dragging | Snap to the next finer division |
| Right-drag | Select the notes in a box |
| Arrows (Shift: an octave) | Move the selection by a cell or a row |
| Ctrl+D, Delete, Ctrl+A, Esc | Duplicate the selection after itself, delete it, select all, select none |
| Drag in the velocity strip | Set a note's velocity (the selection's, if there is one) |
| Click a key or a piece name | Hear the row; a kit row's **M** mutes it while you work (not saved) |

Drum hits are a cell whatever their length, unless the piece is gated. A small yellow corner marks a note that sits off the current grid (it still plays where it is). Every edit is undoable and joins the editor's history (Ctrl+Z), and a drag is one step.

**Recording.** Tick **MIDI in** to play the loop's instrument from a MIDI keyboard while you write (kit pads by their General MIDI names, as in the Sequencer). **● Record** counts in (**count-in**) and plays the loop, with its context, round and round, taking down what you play: **overdub** adds every pass to the loop's notes (heard on the next pass), **replace** makes the loop's notes the last pass you played in. Stop (or **● Record** again) keeps it as one undoable edit; notes land where you played them, off the grid if that's how you played, so tidy them with **Quantize**. On a synth loop, pitch bend and the mod wheel are recorded too and play back through the patch, live and baked alike: they show in a **Bend** and **Mod wheel** strip under the velocities (to see, not to draw), and **Clear bends** removes them. Tick **Computer keys** to play from the computer keyboard as on the Synth page (`Z S X D C V G B H N J M` from C3, `Q 2 W 3 E R 5 T 6 Y 7 U` from C4, `[` and `]` an octave; not while a text box has focus); it works in the Sequencer too while a track is armed.

**Tools.** **Quantize** pulls the selection's starts (or every note's) toward the grid's division by the strength beside it (100% onto the grid, 50% halfway; lengths stay), **-1 st** / **+1 st** transpose the selection (or every note), **Duplicate** makes a copy of the loop to save under a new name, **Double** makes it twice as long with the notes copied, **Halve** keeps the first half, **Ramp up/down** spreads velocities across the selection in time order, **Humanize** nudges them at random.

**Playing.** With the native core the loop plays live, and an edit reaches every note that hasn't sounded yet: add a note just behind the playhead and you hear it on the next pass, without stopping. Without the native core **Play** renders one pass and loops the bake (and re-renders after each edit). Tick **Context** and click other loops in the browser to play them with this one (a bass line against the drums); **Clear context** empties it. The tempo is the tab's own for now; with arrangements (the Sequencer, next) it follows the open one.

**Sounds.** The library browser beside the loops: the kit-made library by folder, and the project's `.wav`, `.aif`, `.ogg` and `.sample.tres` files under `res://audio/` (the folder menu's **project**), with a search and a waveform; click to hear one, double-click to make it the sample loop's instrument. Picking a project file makes an `AKSample` beside it (`kick_01.wav` → `kick_01.sample.tres`) holding the decoded sound, so an exported game plays it; its root note comes from the file's `smpl` or `INST` chunk, or else is detected by the harmonic pitch test (check it by ear; the Root box changes it). The list follows the editor's file system: files added, removed or renamed under `res://audio/` (by hand, by the Drums tab, or a `.sample.tres` saved by picking a file) show up as soon as Godot notices them, keeping the search and the selection. A pitched library sound plays gated, so a note's length is heard; drums play out. Formats, root notes and kits from your own files: `docs/samples.md`.

**Drums.** The drum library browser (`docs/drums.md`): every kit and drum sound in the drum library folders you add with **Library folders…** (the editor setting `audio_kit/drum_library/roots`). **Kits / Sounds** switches the list; **Search** and **Filters** (machine and kit type for kits; category, kind, machine and descriptive words for sounds; sure category, favourites, hidden) narrow it, each choice showing how many it leaves; sort A-Z, by machine, by stars or shuffled. A click plays a sound, or a kit as a two-bar beat; a double-click (or **Use in project**) copies it into the project (WAVs to `res://audio/samples/drums/<machine>/` with an `AKSample` beside each, a kit to `res://audio/kits/`) and makes it the loop's instrument when the loop takes it. Stars, ♥, **Hide** and your tags are kept per machine in the editor's data folder, never in the files.

**Sample and kit panels.** Under the grid: for a sample loop the sample's root note (**Detect** measures it), mode (oneshot, gate, loop), start and end, loop points, release, gain and reverse; for a percussive loop a row per piece with its name, sound (**Use selected** takes the sound selected in Sounds), level, pan, tune, choke group, gate and ▶. **+ Piece** adds the selected sound as a piece. A shipped kit is edited as a copy kept in the loop; **Save kit** writes it to `res://audio/kits/`.

## Sequencer

```
[loops]        name New (open) Save "Import Auxy…" "Auxy pad kit…"  Play Stop  Loop bars 1 to 4  120 bpm 4/4  race bar 3.2  next bar
beat_a · perc  Bake Stems "Save as song" "Cue sheet" Undo Redo
bass_a · synth [Scenes | Timeline]
...            Scenes:   +Scene name bars | Paint into bars 1 to 8 | Paint scene
                         ▶ intro  ▶ race   ▶ final
               drums       -      beat_a   beat_b
               bass        -      bass_a   bass_a
               chords   chords_a chords_a chords_a
               Timeline: snap Zoom marker name
                 intro      race                        final
               drums       [beat_a==================][beat_b========]
               Tracks: drums ↑ ↓ x  bass ↑ ↓ x  chords ↑ ↓ x  + Track
```

The Sequencer arranges loops on tracks in two linked views over the same tracks: **Scenes** (a game switches between them) and **Timeline** (a fixed piece). Both compile to an `AKSong` (`AKArrangement.to_song`), so either plays live or bakes; see `docs/loops.md`.

**Automation.** In the Timeline view, the **automation** menu lists everything a lane can move: each track's level, pan and reverb send, and every setting of its inserts that can move while it plays (add the effect on the Mixer first). Pick one and its lane appears under the tracks, with its range at the left and, while it has no points, a dashed line at the track's own setting. Click to add a point, drag a point to move it (bars snap as clips do; the value follows the mouse), right-click one to remove it. A first point clicked on the dashed line takes the track's setting exactly, so a fade starts from where the fader is. **Clear lane** removes the lane shown; lanes that have points are marked with a dot in the menu. The timeline plays lanes; the scenes play the tracks' own settings. On the timeline a level lane takes the fader's place (the Mixer marks that fader **lane**).

**Track instruments.** In the **Tracks** row under the views, each track has a menu beside its name: **loops' own**, then the kits and patches. Choosing a drum kit plays every drum loop on the track with that kit, and choosing a patch every synth loop with that patch, without changing the loops: one choice changes the drum machine for the whole song. Recording on the track plays that instrument too.

**Linked scenes.** **Link scene** (beside **Paint scene**) puts the selected scene on the timeline over the bars set there as a linked block: change a cell of the scene later and every block of it plays the change. In the Timeline view a block is drawn as a clip on each track the scene plays, with a pale stripe along the top and the scene's name before the loop's; the parts select, move and resize together, and a block always plays from the scene's start. Click one and a row above the timeline names its scene, with **Unlink** (turn this block into ordinary clips, which stop following the scene) and **Go to scene**; double-clicking a block goes to its scene too. A clip placed over a block, such as a transition's fill, plays in its place there and leaves the block whole. Renaming a scene keeps its blocks; deleting it removes them. **Paint scene** still copies the scene as ordinary clips, for when the timeline should not follow.

**Transitions.** The fourth view lists the rules for moving between scenes, a row each; **+ Transition** adds one. **From** and **to** pick the scenes it applies to (**any scene** for either; the most specific rule wins), and **leave** when the switch leaves the first: **as asked** (the menu at the end of the transport, or what a game passes), **next bar**, **end of scene**, **next beat** or **now**. **Fill** has a button per track: pick a loop or a sound on the left, then click the track's button to make it what plays on that track between the two scenes; right-click clears it. **bars** is how long the fill lasts (0 = as long as the longest fill), and with **Keep** ticked the tracks without a fill carry on with the scene's own loops, in time. **Stinger** takes a sound the same way (pick in the Sounds tab, click the button) and plays it as the new scene starts; the box beside it is its level. Launching scenes in the Scenes view plays the rules, exactly as a game's `play_scene` will: asked mid-bar with a one-bar fill, the scene plays to the bar line, the fill plays for a bar, and the new scene starts with the stinger. **To timeline** writes a rule's fill onto the timeline over the bars before the bar number set beside **+ Transition**, since on a fixed timeline the change is known ahead. Transitions need the native core; baked playback switches scenes without them. Details: `docs/loops.md`, Transitions.

**Game.** The fifth view holds the arrangement's parameters: numbers a game sets while the music plays (`docs/loops.md`, Parameters). **+ Parameter** adds one; its row has its name (what the game calls it), its range (**from**, **to**), where it **starts at**, and a **Try it** slider. Under it, **+ Link** adds a row saying what the parameter **moves** (a track's level, or a setting of one of a track's inserts, from a menu of everything the tracks offer) and that thing's value at the parameter's lowest (**from**) and highest (**to**). **+ Scene** adds a rule: **at or above** a value, it **plays** a scene. Drag **Try it** while the music plays to rehearse what the game will do: the linked levels and settings follow at once, and crossing a scene rule switches scene on the next bar, through the transitions. Where the slider is left is the value a bake uses. Add the effect on the Mixer first if the menu doesn't offer the setting you want. Live moves need the native core.

**Audio clips.** The **Sounds** tab beside **Loops** lists the project's audio files and samples and the kit-made sounds. Click one to hear it and pick it, then click a scene cell or a track, exactly as with a loop; or drag audio files from Godot's FileSystem dock onto a track or a cell. The clip is as long as the sound, in whole bars, and shows its waveform. The sound plays as recorded: once, cut where the clip ends, so drag the clip's right edge to shorten it and its left edge to skip into it. With an audio clip selected, a row above the timeline sets its **Gain**, **Fade in**, **Fade out**, **Start** (skip into the sound) and **Repeat** (again and again for the clip's length, a whole number of bars apart). A file you place gets an `AKSample` saved beside it (`hello.wav` → `hello.sample.tres`), which is what the clip holds, so a game plays it without the file. Double-clicking an audio clip does nothing: it has no notes to edit. Pseudo-Speech's **Save WAV** and the Creature page's **Save to sounds** write a spoken line to `res://audio/samples/speech/` and `res://audio/samples/creature/`, where this list finds them. Details: `docs/loops.md`, Audio clips.

**Placing loops.** Click a loop in the list on the left: it's what the next click places ("placing: bass_a"). Click a scene cell to put it there, or an empty stretch of a track in the timeline to place a clip as long as the loop. Right-click a cell or a clip to clear it. Any loop can go on any track, since each loop carries its own instrument; a drum loop on a track called "drums" plays as lanes `drums.kick`, `drums.snare` ...

**Scenes.** A column per scene, a cell per track. Click a scene's name to launch it; while scenes are playing, a launch switches on the next bar (or beat, or the end of the scene: the menu at the end of the transport), exactly as `AKLive.song_queue` does for a game, and the scene waits highlighted in yellow until it starts. Right-click a scene's name to select it without launching: then the toolbar renames it, sets its length (0 = its longest loop), deletes it, or **Paint**s its clips across a bar range of the timeline (what was there on those tracks is trimmed around it), so a sketch made in scenes becomes a timeline quickly.

**Timeline.** Bars across, tracks down. Drag a clip's body to move it (to another track, too); drag its right edge to make it longer (more repeats) or shorter; drag its left edge to start part-way into the loop; Alt-drag copies; Delete removes the selected clip. Thin lines inside a clip mark where its loop repeats. Snap to the bar, the beat or off; zoom in and out. Where clips overlap on a track, the one that starts later plays and the earlier one resumes after it, in phase. **Markers**: click the strip above the bars to add one, drag to move, right-click to remove; select one and type its name in the toolbar. Markers cut the timeline into the sections a song (and a game) knows by name; before the first marker the section is called "start". A clip that crosses a marker carries on in phase. Click the bar numbers to move the playhead.

**Transport.** **Play** plays the selected scene (Scenes view) or the timeline from the marker at or before the playhead (Timeline view); **Loop bars** plays a bar range round and round instead. Tempo and meter are the arrangement's; the Loops tab follows the tempo of the arrangement last opened here. With the native core everything plays live and edits reach the notes not yet sounding; without it, Play bakes and plays the bake. Live loudness (the master's loudness step) is measured once when Play starts, over the timeline or over every scene in order.

**Tracks.** Add, rename (the clips and cells follow), move up or down, delete (with its clips).

**Import Auxy…** opens a song made in Auxy (iOS). In Auxy: Settings → Export Project → **Export for Bitwig Studio**, and pick the `.axbw` it makes. Its loops land in the loop list (named after the song), each drum channel gets a kit in `kits/`, the song's stems go to `stems/<song>/`, and the arrangement opens: a track per Auxy instrument, the song on the timeline (a marker wherever the loops change) and a scene per distinct set of loops. Instruments play on a preset guessed from Auxy's preset name. Drums play Auxy's own sounds, cut from the song's drum stem (`samples/auxy/`); pads the song doesn't play come from a pad kit made with **Auxy pad kit…** (pick an export of a loop hitting every pad once, in order), else from a library kit. Swap sounds in the song's kit and every loop follows. The status line lists what was imported and any warnings. Details and why that export: `docs/loops.md`, Importing from Auxy.

**Mixer.** The third view: a strip per track and a master strip.

| Track strip | What it does |
| --- | --- |
| Meter | The track's level as it plays live (after its fader and inserts) |
| Fader | Level in dB (−48 to +12), with its number under it. Heard at once while playing, under notes already sounding. Marked **lane** when the track's level has an automation lane, which plays in its place on the timeline |
| M, S | Mute; solo (when any track is soloed, only soloed tracks play) |
| Pan, Send | Balance; how much feeds the shared reverb (taken before the inserts). Both heard at once while playing |
| Intensity | Tick it to fade the track in with the music's intensity, between **from** and **to** (a game sets the intensity; see `AKLive.set_music_intensity`) |
| FX | Show the track's insert chain below the strips: chorus, flanger, phaser, eq, compressor, saturate, in order, with the same settings as a patch's effects; ↑ ↓ reorder, x removes |

The **master strip** has the output meter, the arrangement's intensity (what bakes use; moving it while playing also moves the live music intensity), the shared reverb (room, damp, width, return) and **FX**: the master chain (gain, filters, dcblock, loudness, limit and the six effects). A track's inserts run on its lanes mixed together, after its notes' levels and its intensity fade, live on the track's bus and baked on its stem through the same code, so what you hear arranging is what bakes. Every change is undoable; a slider drag is one step. While playing, level, pan, send and mute reach the notes not yet sounding (after the lookahead, about 0.3 s), an insert's settings restart that insert, and a master chain change restarts playback.

**Recording.** Play along on a MIDI keyboard (or pads) and keep what you played as a take. Click the **●** beside a track's name in **Tracks** to arm it: the keyboard now plays that track's instrument (the loop of its clip at the playhead; a track named like drums with no clips gets the punch kit, others the pluck preset), or what **with** picks (any drum kit or patch). **● Record** counts in (**count-in**, 0 to 4 bars of clicks), plays the timeline from the playhead's section and takes down every note with its velocity, the sustain pedal holding notes as you heard them; **Click** keeps a metronome going. Press **● Record** again or **Stop** to finish: the take is saved as a loop in `res://audio/loops/takes/` (`<arrangement>_<track>_take<n>.tres`) and placed on the armed track from the bar of its first note to the end of the bar of its last, trimming what was there (one undoable step). Record again later in the song to continue; a take is an ordinary loop, so double-click it to fix notes on the Loops grid with the music around it. Pads and drum keys play a kit's pieces by their General MIDI names (36 kick, 38 snare, 42 closed hat, 46 open hat, 49 crash ...), others by pad order. Notes go where you heard the music when you played them (the mixer's position less the audio output's latency); if your takes still come out late, raise **latency** (ms). Notes before the section's first bar are dropped, except a pickup just before it.

**Going round, and takes.** With **Loop bars** on, **● Record** goes round that range instead: with **overdub** every pass is added to the take, and what you've played joins the music on the next pass, so you build a part layer by layer; with **replace**, a pass you play in clears the passes before it, so you keep trying until one is right. The take covers exactly the range. Recording over exactly the span of an earlier take keeps both: the clip's **take** menu (in the Timeline toolbar, for the selected clip) picks which one plays, and **Delete take** drops the one playing (the clip goes with its last take; the files stay in `loops/takes/`).

**Editing a loop in place.** Double-click a cell or a clip: its loop opens in the Loops tab with the rest of the scene (or the clips overlapping it) as context, at the arrangement's tempo.

**Export.** **Bake** writes the timeline (or, in the Scenes view, the selected scene) to `res://audio/renders/<name>.wav`; **Stems** a WAV per track (and the shared reverb) to `res://audio/renders/<name>_stems/`; **Save as song** the compiled timeline as an `AKSong` (`res://audio/songs/`) for projects that want only songs; **Cue sheet** the timeline's notes and sections as motion-kit cues (`res://audio/cues/<name>.json`). **Save** keeps the arrangement as text in `res://audio/arrangements/<name>.tres`; the menu beside New opens saved ones.

## Pseudo-Speech

```
Pseudo-Speech
[ Hey! Where did you come from? Get out of here with that stupid stupid haircut! ]
Voice [blip v]  Play  Stop  [x] Replay when edited  [ ] Live
Sound [speech_blip · kit v]  Edit sound  Consonants ---o--- 0 dB  Name [my_blip]  Save as new  Inspect
Effects [Demon v]  Amount ------o 1.00  Size ---o--- +3 st
15 words, 18 syllables   3.15 s   peak -3.4 dBFS
Hey! Where did you come from? ...        <- the subtitle: the spoken word lights up
[ waveform ]
[ curves: words, syllables, accents; pitch, intensity ... ]   <- click a word to hear it
Curves [x] pitch [x] intensity [ ] brightness [ ] formant [ ] noise
Analysis  HEY! | WHERE did you COME from? | GET OUT of HERE with that STU·pid STU·pid HAIR·cut!
```

Type a line and pick a voice (the kit's, and yours from `res://audio/speech/voices/`); it replays a moment after each edit, unless the voice took more than 1.5 s to bake (Drone Priest without the native core takes about 10 s): then the status line says so and **Play** is yours to press. **Play** bakes the line and plays it while the subtitle lights each word as it's spoken; an unchanged line plays its bake again. Tick **Live** to play it on the live synth instead, as a game's `AKSpeaker` does: it starts at once, and the line is baked straight after for the waveform and curves. Live needs the native core and a patch voice; Scratch King always bakes. **Making a voice.** The page edits a copy of the picked voice, so nothing changes on disk until you save. **Sound** is what the voice is made of, and changes it the most: a synth patch (the speech patches first, then the kit's, the GM bank's and yours from `res://audio/patches/`) or `scratch`, sung vowel records scrubbed like Scratch King. Any patch works: one that isn't mono is played as a mono copy with a 12-semitone bend range, as speech needs, and that copy is kept inside the voice. **Edit sound** opens the voice's patch on the Synth page (a kit patch is copied into the voice first, so what you change there is what it speaks with); come back to hear it. **Consonants** sets how loud the consonants are (the clicks of p, t, k and the hiss of s, f, h; the voice's `onset_gain_db`); it's dimmed for voices without them (Blip). **Effects** gives the voice a character for the whole line, consonants included: Demon (an octave-down double, a growl, grit, a dark hall), Angel (a three-voice chorus, a faint octave up, a bright hall), Alien (a swept ring modulator, phaser, echo, lost bits), Beast (a big body, a ragged growl, a fifth below), Sprite (a tiny body with a warble), Ghost (thin, flanged, echoing, far away), Robot (a low ring modulator, crushed samples, a tin can) and Radio (a narrow crunchy band). **Amount** scales the effects (0 is dry), and **Size** makes the body bigger (up) or smaller (down) at the same pitch, which is most of what makes a creature sound large or small. A preset is a starting point: its effects land in the voice, where **Inspect** edits them one by one (the menu then says Custom). **Inspect** shows every setting in the Inspector (pitch, range, tempo, syllable length, melody, the consonant recipes, the effects); changes there replay too. **Save** writes `res://audio/speech/voices/<Name>.tres`: a kit voice is never overwritten, so saving one makes a new voice (with the name as its salt, so its words get their own melodies), and saving your own writes over it; the button shows • while there are unsaved changes. New voice files, yours or ones you copy in, appear in **Voice** as soon as the editor sees them. Under the waveform, on the same time axis, the **curves**: each word as a band with its text, a tick per syllable and a dot on accented ones (bigger for stronger), and the curves the voice hears (pitch around the voice's base note with its range dashed, intensity, brightness, formant, noise; the checkboxes pick which). **Click a word** to hear it alone, cut from the line as rendered so it keeps its place in the melody; a playhead follows playback. **Analysis** shows how the text was read: syllables split with `·`, stressed syllables in capitals, function words never stressed, each clause with its end mark (which sets its melody). How it works, the voices and how to make a patch speak: `docs/speech.md`.

## Building an instrument: an example

A resonant bass, from nothing:

1. **New**. Oscillator 1: shape *square*, semitones −12. **+ Oscillator**; oscillator 2: *saw*, cents 7.
2. Filter: type *ladder*, cutoff 300 Hz, resonance 0.55.
3. Envelope 2: decay 0.25 s. Matrix: **+ Row**, *env2 → cutoff*, amount 4 (a pluck of the filter four octaves up); **+ Row**, *velocity → cutoff*, 1 (harder notes brighter).
4. Amp envelope: sustain 0.6, release 0.3 s. Voice: unison 2, detune 12 c, spread 0.8.
5. **Add effect** → chorus, mix 0.35.
6. Type a name, **Save**. It's `res://audio/patches/<name>.tres`: play it with an `AKSynthStream`, an `AKMidiRouter`, a song lane or the `patch` voice in a recipe.

This is the phase 5 gate, and `tests/test_patch_editor.gd` does exactly these steps through the lab's own controls, then checks the saved file and measures the sound (the attack brighter than the held note, harder notes brighter, stereo from the spread and chorus).

## Demo scenes

In `demo/sound_lab/`, each a runnable scene:

| Scene | Shows |
| --- | --- |
| `keyboard_demo.tscn` | Presets played in a game from an on-screen, computer or MIDI keyboard, with mod wheel and bend sliders and a scope, through a Godot bus carrying the kit's `AKChorus` (native core) |
| `sfx_demo.tscn` | A button per SFX category, each an `AKRecipeStream` that varies per play; **New sounds** rolls seeds (no native core needed) |
| `midi_song_demo.tscn` | `minuet.mid` imported as a song through the GM bank and played live (baked without the native core, which takes a while) |

## Limits

- Live loop play, live play, the scope and the automatic preview need the native core; without it the panels, library browser, preview **Render**, saving and baking all work (GDScript rendering is about 100× slower).
- Custom wavetables (`{frames = ...}`) show as "(custom)" in the table menu and are kept as they are; author them in text (`docs/synth.md`).
- In the Loops tab, row mutes aren't saved. The import row (**From a song, pattern or .mid**) makes a loop from one lane or all the drums at a time, quantised to the grid you pick; a drum import makes a kit with a piece per lane. Context plays loops picked by hand, or the scene or clips around a loop opened from the Sequencer.
- In the Sequencer, dragging loops from the list isn't supported: pick, then click (audio files can be dragged in from the FileSystem dock). An audio clip plays at its own speed and pitch: there is no time-stretching, so a recorded loop only stays in time at the tempo it was made at. While playing, a fader, pan or send move is heard at once, under notes already sounding, and changing an insert's settings keeps it running; adding, removing or reordering inserts restarts that track's chain (its delay lines empty). Automation lanes are straight lines between points: there are no curves, and no lanes on the master, the reverb or the scenes.
