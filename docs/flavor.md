# Flavor

The Sound Lab's **Flavor** page makes a synth patch from eighteen knobs and five switches named for what you hear: Lean ↔ Beefy, Silky ↔ Gritty, Polite ↔ Farty. It sits beside the Synth page, which has every setting; Flavor has a few strong ones. What it makes is an ordinary `AKPatch`, so it plays, bakes and opens in the Synth page like any other.

A step-by-step walk-through, with what each knob changes inside the patch, is tutorial 8 in `docs/tutorials/index.md` ("Flavor: dial in a funky bass"). How the controls were chosen and tuned is in `docs/plans/flavor-tab.md`.

## The page

- **Two-way knobs** (top row) rest in the middle and turn either way toward one of their two words.
- **Add knobs** (lower row) rest at zero and only turn up.
- **Switches** are beside the add knobs. Minor is greyed out until Note ↔ Chord is past 0.6, where the third it changes comes in.
- **Knobs:** drag up or right to turn one up (Shift for fine steps), roll the wheel, or use the arrow keys. Double-click returns a knob to rest. Hover for what it does.
- **Toolbar:** name the sound; choose its **Body**, the starting sound every knob acts on (see Bodies below); **Randomise** (a new sound: most knobs near rest, a few pushed far); **Mutate** (a near neighbour; the slider sets how far); **Undo**; **Reset** (the body's base sound); a menu of sounds you saved; **Save**; **Open in Synth**.
- **Play:** click the keyboard, use the computer keys (Z S X … / Q 2 W …), or tick **MIDI input** for a MIDI keyboard. The scope shows the output, and the **Limiter** light comes on when the sound reaches the limiter's ceiling.

Every move rebuilds the same patch in place, the way an edit on the Synth page does, so the sound changes as you turn. Playing live needs the native core, as on the Synth page.

When Stiff ↔ Slinky leaves zero the sound plays one note at a time, and a note by the keyboard says so.

## Bodies

The **Body** drop-down picks the sound the knobs start from. Each knob means the same thing on every body (Woody ↔ Glassy changes the material, Pluck ↔ Bloom the envelope, Lean ↔ Beefy the weight), acting on what that body is made of: each body declares which of its own settings a knob's "brighter" or "heavier" moves. Every body's base sound is levelled to the analogue's loudness.

| Body | The sound at rest |
| --- | --- |
| Analogue | A warm two-oscillator synth with a sub and a ladder filter: the neutral start |
| Plucked string | A pick on a string: bright partials whose highs die first, the pick's scratch |
| Struck bar | A marimba bar under a mallet: a round knock, quickly gone |
| Bell | A cast bell ringing on for seconds, a metal clang at the strike |
| Bowed ensemble | A string section swelling in: stacked detuned saws, an octave above, bow hiss, vibrato |
| Reed | A hollow pulse that turns nasal as it brightens, breath, a woody body |
| Pipe | A soft near-sine on a breath, a chiff of air at each note, a flute's vibrato |
| Voice | A small choir singing "oh" (brighter knobs move the vowel toward "ee", rounder toward "oo") |
| Organ | Tonewheel drawbars, a fading percussion, the scanner's chorus; no velocity |
| Electric piano | A tine piano: an FM bark mellowing as the note rings, a ping when struck hard |
| Texture | A granular cloud of saw grains over a soft tone, swelling in |

Reset and Randomise keep the body; Randomise pushes the knobs that suit a body (Struck on the string and bar, Haunted on the bell and texture, Hum ↔ Sing on the voice and pipe ...) far more often.

## What the knobs are made of

Flavor v2 (`docs/plans/flavor-v2.md`) rebuilt the knobs on the expanded engine, keeping their names and character: Woody ↔ Glassy strikes real `modal` materials (a wooden bar; glass, then a bell), Silky ↔ Gritty adds an exciter's air or saturated tape, Clean ↔ Filthy goes saturation, a lopsided `chow` fuzz with growl, then a wavefold and crush, Still ↔ Swirl is a string ensemble and then a rotary speaker spinning up, Steady ↔ Wonky drifts every oscillator on its own and adds tape wow and flutter at the top, Dry ↔ Drenched passes a spring on the way to Galactic's vast space, Sparkly's ting is a struck partial and its shimmer a frequency-shifted echo, Quack adds a mouth (a formant filter saying "wow"), and Lo-Fi is a worn tape before the crush. The plan records every value and why.

Flavor v2 also added four knobs:

- **Smooth ↔ Grainy**: pure and even (no hiss or rasp, the voices closer in tune), or broken into grains: a crackling cloud of short grains at the note, then (past half way) the granular processor breaking the whole sound up, an octave up. On the Texture body it works the body's own cloud.
- **Soft ↔ Struck**: the very start of each note: a felted swell of tens of milliseconds, or a strike (an instant onset, a 10–25 ms jump in level and brightness, a pitch blip and a click), and on bodies with a mallet, pick or hammer, a harder one.
- **Hum ↔ Sing**: a voice joins in (the mouth Quack uses: a formant filter beside the body's own): a closed-mouth hum, or an open "ah" with breath and vibrato.
- **Calm ↔ Haunted** (an add knob): a slow, uneasy waver, ghost echoes drifting off pitch, then frozen grains an octave down in a far, dark room.

- **One tape, one noise, one mouth, one granular.** Gritty, Wonky and Lo-Fi share one tape machine; their amounts add up. Gritty's roughness, Lo-Fi's hiss and Struck's click share one noise oscillator (a body's own breath or bow noise when it has one). Quack and Hum ↔ Sing share one mouth, Grainy and Haunted one granular processor.
- **Stages.** The knobs' own effects run in a fixed order, whichever knob added them: dirt, then movement, then shimmer, then polish. After the dirt, a 20 Hz high-pass takes off the offset lopsided distortion leaves.
- **A budget for heavy effects.** Of tape, rotary, granular and spring at most two run at once, in that order of priority: when Gritty, Wonky or Lo-Fi (tape) and Swirl past 0.4 (rotary) are both in, Grainy's and Haunted's granular processor and Drenched's spring give way to more room reverb.

## Saving and reopening

**Save** writes `res://audio/patches/<name>.tres`. The control positions are stored in the patch (as metadata), so choosing it from the page's menu puts every knob back.

**Macros.** A saved sound (and the copy **Open in Synth** hands over) gets two performance macros, `macro1` and `macro2`: its two most expressive moves, each a knob turned further (toward its end, "Glassy", or back toward rest when it is nearly there, "Less Glassy"). At 0 the sound is exactly as saved; at 1 it is near the knob's new position, as far as the matrix can reach (oscillator levels, the filters, the gain, the knob's own rows, effect settings; not envelope times, voice counts or drift). Save's message names them, the Synth page's Macros panel shows the names, and a game moves them as any patch's macros (`patch.macros`). `AKFlavor.add_macros(patch)` does the same from code.

**Open in Synth** hands a copy to the Synth page for fine-tuning. That is one way: once a patch is edited there, its stored positions describe the sound before those edits. It still opens on the Flavor page, with a notice, as that earlier sound rebuilt from the knobs.

## Loudness

Some combinations are much louder than others. When you save, the page measures the sound and sets one fixed gain so it lands within 3 LU of the base sound. Nothing reacts to the signal, so playing dynamics are untouched, and a quiet sound is never raised so far that its peaks hit the limiter: short plucked sounds stay a little quieter. It runs on Save only (measuring takes 0.1 to 0.3 s, which would be a hitch after every move); while you play and turn knobs, loud combinations are louder, and the limiter at the end of every patch holds their peaks at −1 dBFS.

Every Flavor patch ends in a limiter at −1 dBFS, so no combination can clip.

## MIDI controller knobs

Tick **MIDI input**, right-click a knob, choose **Learn MIDI controller**, and turn a knob on your controller. From then on that hardware knob moves it; a small dot marks a linked knob.

- A hardware knob that is somewhere else than the knob on screen does nothing until it reaches the on-screen position, so nothing jumps.
- On a two-way knob the controller's middle is rest.
- Links are kept in the editor's settings, not in the patch, and work in the editor only.

## From code

```gdscript
var patch := AKFlavor.build({lean_beefy = 0.6, shut_quack = 1.0, pump = true})
AKFlavor.level(patch)                       # even out its loudness
var settings := AKFlavor.settings_of(patch) # what it was built from
var edited := AKFlavor.is_stale(patch)      # changed since?
var next := AKFlavor.mutate(settings, 42)   # a near neighbour
```

`AKFlavor.KNOBS`, `AKFlavor.SWITCHES` and `AKFlavor.BODIES` list the controls and bodies. `body` takes a body's id (default `"analogue"`). Knobs take −1 .. 1 (two-way) or 0 .. 1; switches take `true` or `false`; anything left out is at rest.

To hear a control's range without the editor:

```
godot --headless --path . -s res://addons/audio_kit/tools/flavor_listen.gd -- --only lean_beefy --body bell --out out/flavor
```
