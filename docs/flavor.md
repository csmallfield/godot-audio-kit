# Flavor

The Sound Lab's **Flavor** page makes a synth patch from eighteen knobs and five switches named for what you hear: Lean ↔ Beefy, Silky ↔ Gritty, Calm ↔ Haunted. It sits beside the Synth page, which has every setting; Flavor has a few strong ones. Every knob acts on a **body**, the starting sound (a plucked string, a bell, a choir ...). What it makes is an ordinary `AKPatch`, so it plays, bakes and opens in the Synth page like any other.

A step-by-step walk-through, with what each knob changes inside the patch, is tutorial 8 in `docs/tutorials/index.md` ("Flavor: dial in a funky bass"). How the controls were chosen and tuned is in `docs/plans/flavor-tab.md` (the first version) and `docs/plans/flavor-v2.md` (bodies, the rebuilt and new knobs, macros and the creative library, with every value and why).

## The page

![The Flavor page](tutorials/images/flavor_glance.png)

- **Toolbar:** name the sound; choose its **Body** (see Bodies below); **Randomise**; **Mutate** (the slider sets how far); **Undo**; **Reset**; a menu of the sounds you saved (and the creative library's); **Save**; **Promote…** (into your project's creative library); **Open in Synth**.
- **Two-way knobs** (top row, eleven) rest in the middle and turn either way toward one of their two words.
- **Add knobs** (lower row, seven) rest at zero and only turn up.
- **Switches** are beside the add knobs. Minor is greyed out until Note ↔ Chord is past 0.6, where the third it changes comes in.
- **Knobs:** drag up or right to turn one up (Shift for fine steps), roll the wheel, or use the arrow keys. Double-click returns a knob to rest. Hover for what it does.
- **Play:** click the keyboard, use the computer keys (Z S X … / Q 2 W …), or tick **MIDI input** for a MIDI keyboard. The scope shows the output, and the **Limiter** light comes on when the sound reaches the limiter's ceiling.

Every move rebuilds the same patch in place, the way an edit on the Synth page does, so the sound changes as you turn. Playing live needs the native core, as on the Synth page.

When Stiff ↔ Slinky leaves zero the sound plays one note at a time, and a note by the keyboard says so.

## The knobs

| Knob | Turned down | Turned up |
| --- | --- | --- |
| Lean ↔ Beefy | The lows cut away, one voice | Subs, lows, compression and squash |
| Silky ↔ Gritty | Rounder, clean sheen tones an octave and two up, a faint air (an exciter) | Brighter and rougher: noise bending the tone, a buzzing synced overtone, saturated tape |
| Smooth ↔ Grainy | Pure and even: no hiss or rasp, the voices closer in tune | A crackling cloud of short grains; past half way the granular processor breaks the whole sound up, an octave up |
| Woody ↔ Glassy | A struck wooden bar (`modal` wood) under every note, quickly damped | Glass two octaves up ringing on; past half way a bell joins |
| Murky ↔ Sparkly | Dark and closed, underwater | Open: beating upper octaves, a ting on every note, echoes that climb a few hertz each time round |
| Soft ↔ Struck | A felted swell of tens of milliseconds, darker | A strike: an instant onset, a 10–25 ms jump in level and brightness, a pitch blip and a click; a harder mallet, pick or hammer on bodies that have one |
| Pluck ↔ Bloom | A hard strike that dies at once | A slow swell |
| Hum ↔ Sing | A closed-mouth hum joins the body | An open, sung "ah" with breath and vibrato |
| Shut ↔ Quack | The wah parked closed and nasal | The wah rocked open on every note, with a mouth saying "wow" (a formant filter) |
| Solo ↔ Crowd | One exposed voice with vibrato | Up to seven players, spread wide, each wandering in pitch |
| Dry ↔ Drenched | No room; notes stop dead | Echoes, a spring on the way, then Galactic's vast space |
| Clean ↔ Filthy (add) | | Saturation, then a lopsided fuzz (`chow`) with a growl, then a wavefold and a crush |
| Still ↔ Swirl (add) | | A string ensemble, then a rotary speaker spinning up; each note swings across the stereo field |
| Steady ↔ Wonky (add) | | Every oscillator drifts on its own, from warmth to a failing synth; tape wow and flutter at the top |
| Calm ↔ Haunted (add) | | A slow, uneasy waver, ghost echoes drifting off pitch, then frozen grains an octave down in a far, dark room |
| Note ↔ Chord (add) | | An octave, a fifth, then a third (minor with **Minor**) |
| Polite ↔ Farty (add) | | Flap, rasp, squelch and sag |
| Stiff ↔ Slinky (add) | | One note at a time, gliding from each to the next |

| Switch | What it does |
| --- | --- |
| Bounce | Held keys play one at a time, climbing two octaves in sixteenth notes |
| Pump | The level ducks on every beat and swells back |
| Lo-Fi | A worn tape (wow, flutter, the highs gone), small and boxy, crushed, with hiss under every note |
| Wide | Voices panned hard left and right, and a ping-pong delay |
| Minor | The third Note ↔ Chord adds is minor |

**Shared parts.** Gritty, Wonky and Lo-Fi share one tape machine; their amounts add up. Gritty's roughness, Lo-Fi's hiss and Struck's click share one noise oscillator (a body's own breath or bow noise when it has one). Quack and Hum ↔ Sing share one mouth, Grainy and Haunted one granular processor.

**Stages.** The knobs' own effects run in a fixed order, whichever knob added them: dirt, then movement, then shimmer, then polish. After the dirt, a 20 Hz high-pass takes off the offset lopsided distortion leaves.

**A budget for heavy effects.** Of tape, rotary, granular and spring at most two run at once, in that order of priority: when Gritty, Wonky or Lo-Fi (tape) and Swirl past 0.4 (rotary) are both in, Grainy's and Haunted's granular processor and Drenched's spring give way to more room reverb. Note ↔ Chord's added notes take only the oscillators left: with almost everything up on a busy body, the third gives way first, then the fifth.

## Bodies

![The Body drop-down](tutorials/images/flavor_body.png)

The **Body** drop-down picks the sound the knobs start from. Each knob means the same thing on every body (Woody ↔ Glassy changes the material, Pluck ↔ Bloom the envelope, Lean ↔ Beefy the weight), acting on what that body is made of: each body declares which of its own settings a knob's "brighter", "heavier" or "harder" moves (its knob map). Every body's base sound is levelled to the analogue's loudness.

| Body | The sound at rest | What "brighter" moves |
| --- | --- | --- |
| Analogue | A warm two-oscillator synth with a sub and a ladder filter: the neutral start | The morph position, triangle toward square |
| Plucked string | A pick on a string: bright partials whose highs die first, the pick's scratch | The partials' hardness |
| Struck bar | A marimba bar under a mallet: a round knock, quickly gone | The mallet's hardness |
| Bell | A cast bell ringing on for seconds, a metal clang at the strike | The bell's hardness |
| Bowed ensemble | A string section swelling in: stacked detuned saws, an octave above, bow hiss, vibrato | The morph position |
| Reed | A hollow pulse that turns nasal as it brightens, breath, a woody body | A narrower pulse |
| Pipe | A soft near-sine on a breath, a chiff of air at each note, a flute's vibrato | Sine toward triangle |
| Voice | A small choir singing "oh" | The vowel: toward "ee" brighter, "oo" rounder |
| Organ | Tonewheel drawbars, a fading percussion, the scanner's chorus; no velocity | The upper drawbars |
| Electric piano | A tine piano: an FM bark mellowing as the note rings, a ping when struck hard | The FM depth (more bark) |
| Texture | A granular cloud of saw grains over a soft tone, swelling in | The soft tone's position; Grainy works the cloud itself |

## Randomise, Mutate, Reset

- **Randomise** makes a new sound from scratch on a **body picked at random**: most knobs land near rest, three or four are pushed far, and now and then a switch is on. Half the far pushes go to knobs that suit the body (Struck on the string and bar, Haunted on the bell, voice and texture, Hum ↔ Sing on the reed, pipe and voice, Swirl on the organ and piano ...). The message names the body it picked.
- **Mutate** makes a near neighbour **on the same body**: every knob moves a little (the slider sets how far), and a switch rarely flips.
- **Reset** puts every control at rest and **keeps the body**: that body's base sound.

Both are seeded and repeatable from code: `AKFlavor.randomise(seed)` gives the same sound, body included, for the same seed; `AKFlavor.randomise(seed, "bell")` pins the body; `AKFlavor.mutate(settings, seed, amount)` keeps the body of `settings`. **Undo** steps back through every settled change, Randomise and Mutate included.

## Saving and reopening

**Save** writes `res://audio/patches/<name>.tres`. The control positions (and the body) are stored in the patch as metadata, so choosing it from the page's menu puts every knob back.

**Macros.** A saved sound (and the copy **Open in Synth** hands over) gets two performance macros, `macro1` and `macro2`: its two most expressive moves, each a knob turned further (toward its end, "Glassy", or back toward rest when it is nearly there, "Less Glassy"). At 0 the sound is exactly as saved; at 1 it is near the knob's new position, as far as the matrix can reach (oscillator levels, the filters, the gain, the knob's own rows, effect settings; not envelope times, voice counts or drift). Save's message names them, the Synth page's Macros panel shows the names, and a game moves them as any patch's macros (`patch.macros`). `AKFlavor.add_macros(patch)` does the same from code.

**Open in Synth** hands a copy to the Synth page for fine-tuning. That is one way: once a patch is edited there, its stored positions describe the sound before those edits. It still opens on the Flavor page, with a notice, as that earlier sound rebuilt from the knobs.

## The creative library

The creative library is evocative sounds, most of them made on this page, kept in two folders and listed as one:

- **The kit's seed sounds**, in `addons/audio_kit/patches/creative/`, ship with the addon (and are replaced with it when it updates).
- **Yours**, in your project's `res://audio/patches/creative/` (`creative/` inside the folder Save writes to; `AKPatchLibrary.CREATIVE_PROJECT_DIR`), where **Promote…** puts them. Updating the addon never touches them.

**When a name is in both, yours wins:** your sound is listed and the kit's of that name is left out of every list (the Promote dialog warns before you shadow one). The kit's file stays where it is, so deleting yours brings it back.

The kit's library starts with eight made here:

| Sound | Body | Category | Macros |
| --- | --- | --- | --- |
| Cave Dweller | Voice: Hum, Haunted, Murky, Drenched, a little Beefy and Wonky | voice | Hum, Haunted |
| Haunted Choir | Voice: Sing, Haunted, Crowd, Bloom, Drenched | voice | Sing, Haunted |
| Struck Glass Marimba | Struck bar: Struck, Glassy, a little Sparkly and Drenched | perc | Struck, Glassy |
| Grainy Wind | Pipe: Grainy, Bloom, Drenched, a little Haunted and Swirl | fx | Grainy, Less Drenched |
| Soft Pipe | Pipe: Soft, Smooth, Solo, a little Sing and Drenched | woodwind | Soft, Smooth |
| Funk String | Plucked string: Quack, Struck, Gritty, a little Beefy and Slinky | pluck | Quack, Struck |
| Ghost Piano | Electric piano: Haunted, Drenched, Swirl, Wonky, a little Murky | keys | Haunted, Less Drenched |
| Drowned Bell | Bell: Drenched, Haunted, Murky, a little Beefy | bell | Haunted, Murky |

and twelve that were the General MIDI bank's first synth pads (88–95) and four of its first synth effects (rain, soundtrack, atmosphere, goblins), kept when those were rebuilt. They are ordinary patches without Flavor's knobs, so they open on the Synth page and aren't in this page's menu:

| Sound | What it is |
| --- | --- |
| Glass Sunrise | An FM bell over a wide saw pad swelling in |
| Ember Drift | Dark stacked saws and a sub through an ensemble |
| Neon Boulevard | A brassy polysynth, chorused |
| Cloister Fog | A buzzy choir drifting from "ah" toward "oh" |
| Bowed Moonlight | Bow noise ringing a long, damped comb |
| Chrome Tide | Inharmonic FM beating left against right, phased |
| Seraph Hall | A high, airy choir with a shimmer an octave up in a huge hall |
| Lighthouse Sweep | A resonant filter turning slowly, phased |
| Monsoon Window | Droplets scattered over a soft pad and a hiss |
| Iron Horizon | A dark cinematic swell with long echoes |
| Harp in the Mist | A plucked string over a breathy pad |
| Bog Mumblers | Wandering mouths, sagging and smeared |

![Promote: a name and a category](tutorials/images/flavor_promote.png)

**Promote…** copies the current sound into your project's creative library (`res://audio/patches/creative/`, made if missing). The dialog suggests a Title Case name from the sound's name ("cave_dweller" becomes "Cave Dweller") and a category from its body (voice for Voice, bell for Bell, woodwind for Reed and Pipe ...); change either. The copy is levelled as Save levels, keeps its knob positions and body (so it reopens here), gets its two named macros, and carries library metadata: source and bank `creative`, made with Flavor, its body, tags (the body and every knob end it leans toward, such as `voice, hum, haunted`), your author name, and the saved sound it came from when it is one, unchanged. A sound of the same name in your folder is replaced only when you confirm (the button says **Replace**), and keeps its file's ID, so your stars and tags on it stay.

![The creative library in the Synth page's library](tutorials/images/flavor_creative.png)

The creative library appears:
- in the Synth page's **Library** as its own source and bank, `creative` (Filters → Source; Origin tells them apart: `default` for the kit's, `created` for yours, and the details say "shipped with the kit" or "in your project"); its tags are searchable ("haunted"), and **Open in Flavor** opens a sound back on this page with its knobs;
- in this page's saved-sounds menu, under "Creative library" (the ones made here; yours marked "(yours)");
- in the Loops, Sequencer and Pseudo-Speech instrument menus, marked "creative".

A game loads either kind like any patch: `load("res://addons/audio_kit/patches/creative/Cave Dweller.tres")` for a seed, `load("res://audio/patches/creative/Deeper Cave.tres")` for yours. Editing a seed on the Synth page saves a copy into your project, as for any kit patch. `AKPatchLibrary.creative_paths()` lists the library's files with yours winning, as the menus do.

The seed sounds are written by `addons/audio_kit/tools/make_creative_seed.gd` the way Promote writes them, but into the kit's folder. When Flavor's recipes are retuned, run it again so the shipped files match what their knobs now build (`test_flavor_lab.gd` notices when they don't); sounds you promoted yourself can be refreshed by opening them here and promoting them again.

## Loudness

Some combinations are much louder than others. When you save (or promote), the page measures the sound and sets one fixed gain so it lands within 3 LU of the base sound. Nothing reacts to the signal, so playing dynamics are untouched, and a quiet sound is never raised so far that its peaks hit the limiter: short plucked sounds stay a little quieter. It runs on Save only (measuring takes 0.1 to 0.3 s, which would be a hitch after every move); while you play and turn knobs, loud combinations are louder, and the limiter at the end of every patch holds their peaks at −1 dBFS.

Every Flavor patch ends in a limiter at −1 dBFS, so no combination can clip.

## MIDI controller knobs

Tick **MIDI input**, right-click a knob, choose **Learn MIDI controller**, and turn a knob on your controller. From then on that hardware knob moves it; a small dot marks a linked knob.

- A hardware knob that is somewhere else than the knob on screen does nothing until it reaches the on-screen position, so nothing jumps.
- On a two-way knob the controller's middle is rest.
- Links are kept in the editor's settings, not in the patch, and work in the editor only.

## From code

```gdscript
var patch := AKFlavor.build({body = "voice", hum_sing = -0.8, haunted = 0.7})
AKFlavor.level(patch)                        # even out its loudness
AKFlavor.add_macros(patch)                   # two named performance macros
var settings := AKFlavor.settings_of(patch)  # what it was built from
var edited := AKFlavor.is_stale(patch)       # changed since?
var other := AKFlavor.randomise(42)          # a new sound, on a body the seed picks
var near := AKFlavor.mutate(settings, 42)    # a near neighbour, same body
```

`AKFlavor.KNOBS`, `AKFlavor.SWITCHES` and `AKFlavor.BODIES` list the controls and bodies. `body` takes a body's id (`analogue`, `pluck`, `mallet`, `bell`, `bowed`, `reed`, `pipe`, `voice`, `organ`, `epiano`, `texture`; default `analogue`). Knobs take −1 .. 1 (two-way) or 0 .. 1; switches take `true` or `false`; anything left out is at rest.

To hear a control's range without the editor:

```
godot --headless --path . -s res://addons/audio_kit/tools/flavor_listen.gd -- --only lean_beefy --body bell --out out/flavor
```
