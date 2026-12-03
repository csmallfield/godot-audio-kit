# SPDX-License-Identifier: Apache-2.0
@tool
## General MIDI: instrument, family and drum names, and the kit's GM bank: an
## original patch per GM program (built from a sound model per family) and a
## recipe per GM drum note (35-81, from the kit-made library's sounds and the
## same voices), with GM's choke groups. `tools/make_bank.gd` writes them to
## BANK_DIR; this file is their source (docs/plans/gm-bank.md).
class_name AKGeneralMidi
extends RefCounted

const BANK_DIR := "res://addons/audio_kit/bank/"
const DEFAULT_BANK := "res://addons/audio_kit/bank/gm_bank.tres"

## The 16 GM family names (family = program / 8).
const FAMILIES: Array[String] = ["piano", "chromatic_percussion", "organ", "guitar", "bass", "strings", "ensemble", "brass",
	"reed", "pipe", "synth_lead", "synth_pad", "synth_effects", "ethnic", "percussive", "sound_effects"]

## The 128 GM program names (program number = index).
const PROGRAMS: Array[String] = [
	"Acoustic Grand Piano", "Bright Acoustic Piano", "Electric Grand Piano", "Honky-tonk Piano", "Electric Piano 1", "Electric Piano 2", "Harpsichord", "Clavinet",
	"Celesta", "Glockenspiel", "Music Box", "Vibraphone", "Marimba", "Xylophone", "Tubular Bells", "Dulcimer",
	"Drawbar Organ", "Percussive Organ", "Rock Organ", "Church Organ", "Reed Organ", "Accordion", "Harmonica", "Tango Accordion",
	"Acoustic Guitar (nylon)", "Acoustic Guitar (steel)", "Electric Guitar (jazz)", "Electric Guitar (clean)", "Electric Guitar (muted)", "Overdriven Guitar", "Distortion Guitar", "Guitar Harmonics",
	"Acoustic Bass", "Electric Bass (finger)", "Electric Bass (pick)", "Fretless Bass", "Slap Bass 1", "Slap Bass 2", "Synth Bass 1", "Synth Bass 2",
	"Violin", "Viola", "Cello", "Contrabass", "Tremolo Strings", "Pizzicato Strings", "Orchestral Harp", "Timpani",
	"String Ensemble 1", "String Ensemble 2", "Synth Strings 1", "Synth Strings 2", "Choir Aahs", "Voice Oohs", "Synth Voice", "Orchestra Hit",
	"Trumpet", "Trombone", "Tuba", "Muted Trumpet", "French Horn", "Brass Section", "Synth Brass 1", "Synth Brass 2",
	"Soprano Sax", "Alto Sax", "Tenor Sax", "Baritone Sax", "Oboe", "English Horn", "Bassoon", "Clarinet",
	"Piccolo", "Flute", "Recorder", "Pan Flute", "Blown Bottle", "Shakuhachi", "Whistle", "Ocarina",
	"Lead 1 (square)", "Lead 2 (sawtooth)", "Lead 3 (calliope)", "Lead 4 (chiff)", "Lead 5 (charang)", "Lead 6 (voice)", "Lead 7 (fifths)", "Lead 8 (bass + lead)",
	"Pad 1 (new age)", "Pad 2 (warm)", "Pad 3 (polysynth)", "Pad 4 (choir)", "Pad 5 (bowed)", "Pad 6 (metallic)", "Pad 7 (halo)", "Pad 8 (sweep)",
	"FX 1 (rain)", "FX 2 (soundtrack)", "FX 3 (crystal)", "FX 4 (atmosphere)", "FX 5 (brightness)", "FX 6 (goblins)", "FX 7 (echoes)", "FX 8 (sci-fi)",
	"Sitar", "Banjo", "Shamisen", "Koto", "Kalimba", "Bagpipe", "Fiddle", "Shanai",
	"Tinkle Bell", "Agogo", "Steel Drums", "Woodblock", "Taiko Drum", "Melodic Tom", "Synth Drum", "Reverse Cymbal",
	"Guitar Fret Noise", "Breath Noise", "Seashore", "Bird Tweet", "Telephone Ring", "Helicopter", "Applause", "Gunshot"]

static func program_name(program: int) -> String:
	return PROGRAMS[clampi(program, 0, 127)]


static func family_of(program: int) -> int:
	return clampi(program, 0, 127) / 8


## The GM drum map: notes 35-81 on channel 10, by their General MIDI names.
const DRUM_NAMES := {35: "Acoustic Bass Drum", 36: "Bass Drum 1", 37: "Side Stick", 38: "Acoustic Snare", 39: "Hand Clap",
	40: "Electric Snare", 41: "Low Floor Tom", 42: "Closed Hi-Hat", 43: "High Floor Tom", 44: "Pedal Hi-Hat", 45: "Low Tom",
	46: "Open Hi-Hat", 47: "Low-Mid Tom", 48: "Hi-Mid Tom", 49: "Crash Cymbal 1", 50: "High Tom", 51: "Ride Cymbal 1",
	52: "Chinese Cymbal", 53: "Ride Bell", 54: "Tambourine", 55: "Splash Cymbal", 56: "Cowbell", 57: "Crash Cymbal 2",
	58: "Vibraslap", 59: "Ride Cymbal 2", 60: "Hi Bongo", 61: "Low Bongo", 62: "Mute Hi Conga", 63: "Open Hi Conga",
	64: "Low Conga", 65: "High Timbale", 66: "Low Timbale", 67: "High Agogo", 68: "Low Agogo", 69: "Cabasa", 70: "Maracas",
	71: "Short Whistle", 72: "Long Whistle", 73: "Short Guiro", 74: "Long Guiro", 75: "Claves", 76: "Hi Wood Block",
	77: "Low Wood Block", 78: "Mute Cuica", 79: "Open Cuica", 80: "Mute Triangle", 81: "Open Triangle"}

## Choke groups (GM's exclusive classes): a hit cuts the group's sounds still ringing. The closed
## and pedal hats stop the open hat; a short whistle or guiro, a muted cuica or triangle stop the
## open or long one.
const DRUM_CHOKE := {42: "hats", 44: "hats", 46: "hats", 71: "whistle", 72: "whistle", 73: "guiro", 74: "guiro",
	78: "cuica", 79: "cuica", 80: "triangle", 81: "triangle"}

## The lane and recipe for notes outside 35-81 (GS's extra notes and the like).
const DRUM_OTHER := "percussion"

## The kit's levels (dB on recipes normalised to -3 dBFS): a kick at velocity 1 peaks at -6 dBFS
## as a program's note does; from the library's room kit's balance, the snare, clap, toms and hats
## come up (in a GM groove the snare sits about 5 LU under the kick, the hats 13); cymbals and hand
## percussion sit under the drums, sustained or dense sounds (whistles, shakers) lower still.
const DRUM_TRIM_DB := {35: -1.0, 36: 0.0, 37: -12.0, 38: 0.0, 39: -3.0, 40: -2.0, 41: -2.5, 42: -8.0, 43: -2.5,
	44: -11.0, 45: -2.5, 46: -11.0, 47: -2.5, 48: -2.5, 49: -10.5, 50: -2.5, 51: -7.0, 52: -8.0,
	53: -8.5, 54: -12.0, 55: -14.0, 56: -11.0, 57: -13.0, 58: -17.0, 59: -14.0, 60: -7.0, 61: -8.0,
	62: -9.0, 63: -9.0, 64: -8.0, 65: -6.5, 66: -6.5, 67: -9.5, 68: -8.0, 69: -15.0, 70: -17.0,
	71: -21.5, 72: -23.0, 73: -14.0, 74: -15.0, 75: -12.0, 76: -11.0, 77: -11.0, 78: -14.5, 79: -13.0,
	80: -10.0, 81: -8.0}

## The kit across the stereo field, as the audience hears it: hats and high toms to the right, floor
## toms and the ride to the left, hand percussion spread either side.
const DRUM_PAN := {37: 0.05, 42: 0.3, 44: 0.3, 46: 0.3, 41: -0.4, 43: -0.3, 45: -0.15, 47: 0.0, 48: 0.15, 50: 0.3, 49: 0.35,
	51: -0.35, 52: -0.45, 53: -0.35, 54: 0.2, 55: 0.45, 56: -0.2, 57: -0.3, 58: 0.25, 59: -0.3, 60: 0.35, 61: 0.25, 62: -0.25,
	63: -0.25, 64: -0.35, 65: 0.3, 66: 0.2, 67: -0.3, 68: -0.2, 69: 0.4, 70: -0.4, 71: 0.15, 72: 0.15, 73: -0.3, 74: -0.3,
	75: 0.3, 76: 0.4, 77: 0.3, 78: -0.15, 79: -0.15, 80: 0.45, 81: 0.45}


## A drum's name ("Closed Hi-Hat"; notes outside the map: "Percussion").
static func drum_name(note: int) -> String:
	return DRUM_NAMES.get(note, "Percussion")


## A drum's lane name: its GM name as a slug ("closed_hi_hat").
static func drum_slug(note: int) -> String:
	if not DRUM_NAMES.has(note):
		return DRUM_OTHER
	return _slug(DRUM_NAMES[note])


## Where the bank keeps a drum's recipe.
static func drum_path(note: int) -> String:
	if not DRUM_NAMES.has(note):
		return BANK_DIR + "drums/%s.tres" % DRUM_OTHER
	return BANK_DIR + "drums/%d_%s.tres" % [note, drum_slug(note)]


## The recipe for a GM drum note: a patch struck at eight strengths in three takes (_drum_hit), levelled
## (DRUM_TRIM_DB) and placed (DRUM_PAN); for anything else on channel 10, a dry tick.
static func drum_recipe(note: int) -> AKRecipe:
	var r := _kit_drum(note)
	if r == null:
		r = _drum_rcp(&"click", {mode = &"band", freq_hz = 2500.0, q = 3.0, decay_s = 0.02})
	r.gain_db = float(DRUM_TRIM_DB.get(note, -12.0))
	r.pan = float(DRUM_PAN.get(note, 0.0))
	r.resource_name = "gak_gm_drum_" + drum_slug(note)
	return r


## A drum recipe made here, finished as the library's are: a DC block and a peak at -3 dBFS.
static func _drum_rcp(voice: StringName, params: Dictionary, fx: Array = [], layers: Array = []) -> AKRecipe:
	var f := fx.duplicate(true)
	f.append({type = &"dcblock"})
	f.append({type = &"normalize", peak_db = -3.0})
	return _rcp(voice, params, f, layers)


## The kit's drums as patches: a skin's few pitched modes, the stick's and shell's slap gone in a few milliseconds, and
## what rings after it (the shell, the snare wires, the room), each measured on recordings (Big Rusty Drums,
## Frankensnare, Virtuosity Drums, VCSL: all CC0; measured only). `o`: `hz` the pitch, `modes` [[ratio, dB, decay]...],
## `fast` and `slow` [[hz, dB an octave, decay_s, rise_s]...] with their levels, `drop` [semitones, time constant],
## `blur` of the slow part (a snare's wires are noise, a shell rings), `beater` [contact ms, octaves longer when soft].
static func _drum(o: Dictionary) -> AKPatch:
	var b: Array = o.get("beater", [0.03, 4.0])
	var oscs := []
	if o.has("modes"):
		oscs.append({shape = "modal", modes = _struck(o.modes), normalize = false, level = float(o.get("level", 1.0)), contact_ms = float(b[0]) * 3.0, contact_velocity = float(b[1]) * 0.7, vary_db = float(o.get("vary", 2.0)), drift = 0.0})
	if o.has("fast"):
		oscs.append({shape = "cluster", bands = o.fast, count = int(o.get("fast_n", 170)), spacing = 0.7, blur = float(o.get("fast_blur", 1.0)), track = 0.0, pan_spread = 0.2, level = float(o.fast_level), contact_ms = float(b[0]), contact_velocity = float(b[1]), vary_db = 2.0, seed = int(o.get("seed", 1)), drift = 0.0})
	if o.has("slow"):
		oscs.append({shape = "cluster", bands = o.slow, count = int(o.get("slow_n", 220)), spacing = float(o.get("spacing", 0.7)), blur = float(o.get("blur", 1.0)), spread_db = float(o.get("uneven", 0.0)), decay_spread = float(o.get("uneven_decay", 0.0)), group_hz = float(o.get("group", 90.0)), track = 0.0, pan_spread = float(o.get("wide", 0.5)), level = float(o.slow_level), contact_ms = float(b[0]) * 0.7, contact_velocity = float(b[1]), vary_db = 2.0, seed = int(o.get("seed", 1)) + 50, drift = 0.0})
		if o.has("slow_env"):
			oscs.back().level_env = 4
	var p := _new(oscs, {type = "off"}, {attack_s = 0.0, decay_s = 6.0, sustain = 1.0, release_s = 0.05, curve = "exp"})
	if o.has("drop"):
		p.env2 = {attack_s = 0.0, decay_s = float(o.drop[1]), sustain = 0.0, release_s = 0.1, curve = "exp"}
		p.mods = [{source = "env2", dest = "osc1.pitch", amount = float(o.drop[0]) * 0.5}, {source = "env2", via = "velocity", dest = "osc1.pitch", amount = float(o.drop[0]) * 0.5}]
	if o.has("slow_env"):
		p.envelopes = [o.slow_env]
	p.velocity_sens = 1.0
	p.polyphony = 4
	p.gain_db = float(o.get("gain", 0.0))
	p.category = "drum"
	var fx: Array[Dictionary] = []
	for e: Dictionary in o.get("fx", []):
		fx.append(e)
	p.effects = fx
	return p


## The kick, snare and tom recipes: eight strengths (a harder hit is brighter, not only louder), three takes, the room.
static func _drum_hit(o: Dictionary) -> AKRecipe:
	var r := _rcp(&"patch", {patch = _drum(o), freq_hz = float(o.get("hz", 261.6256)), gate_s = float(o.len), length_s = float(o.len) + 0.05, stereo = true}, [])
	var f: Array[Dictionary] = []
	if float(o.get("room", 0.1)) > 0.0:
		f.append({type = &"room", room = 0.42, damp = 0.4, mix = float(o.get("room", 0.1)), quality = &"small"})
	# A recorded drum is nearly all spike: kept whole, its body would sit 8-12 dB under the rest of the band. Rounded
	# off and caught, as any mixed kit's is; softer hits pass untouched.
	f.append({type = &"saturate", drive_db = float(o.get("push", 2.5)), tone_hz = 16000.0, mix = 1.0})
	f.append({type = &"gain", db = float(o.get("push", 2.5)) * 0.9})
	f.append({type = &"limit", ceiling_db = -1.0, release_s = 0.01})
	f.append({type = &"dcblock"})
	r.fx = f
	r.bind = {intensity = {velocity = [0.0, 1.0, 8]}}
	r.round_robin = 3
	return r


## A tom of `hz`: the skin's modes, its pitch settling 2-3 semitones in 40 ms, the smaller the shorter.
static func _tom(note: int, hz: float) -> AKRecipe:
	var k := pow(150.0 / hz, 0.4)
	var m := []
	for r: Array in [[1.0, 0.0, 0.032], [1.0, -6.0, 0.11], [1.0, -20.0, 0.3], [1.42, -9.0, 0.05], [1.62, -4.0, 0.032], [1.86, -3.0, 0.034], [2.2, -8.0, 0.05], [2.68, -10.0, 0.07], [3.35, -15.0, 0.1], [4.2, -18.0, 0.08], [5.5, -20.0, 0.05]]:
		m.append([r[0], r[1], snappedf(float(r[2]) * k, 0.001)])
	var s := sqrt(hz / 130.0)
	return _drum_hit({hz = hz, modes = m, level = 0.75, drop = [2.8, 0.035], len = 1.4 * k,
		fast = [[90.0 * s, -5.0, 0.016, 0.002], [200.0 * s, 0.0, 0.013, 0.0015], [450.0 * s, -1.0, 0.011, 0.001], [950.0, -4.0, 0.01, 0.0006], [2000.0, -8.0, 0.009, 0.0004], [4200.0, -12.0, 0.007, 0.0003], [9000.0, -22.0, 0.004, 0.0]], fast_level = 0.95,
		slow = [[70.0 * s, -10.0, 0.22 * k], [180.0 * s, -1.0, 0.19 * k], [360.0 * s, -3.0, 0.17 * k], [750.0, -3.0, 0.13], [1500.0, -5.0, 0.1], [3000.0, -9.0, 0.09], [6000.0, -18.0, 0.09], [12000.0, -32.0, 0.08]], slow_level = 0.42, blur = 0.8, beater = [0.025, 4.0], gain = DRUM_GAIN_DB[note], room = 0.12})


## A patch of its own as a kit drum: its pitch `hz`, `len` seconds, struck and finished as the others.
static func _patch_hit(p: AKPatch, hz: float, len: float, note: int, push := 1.0) -> AKRecipe:
	p.velocity_sens = 1.0
	p.polyphony = 4
	p.gain_db = float(DRUM_GAIN_DB[note])
	p.category = "drum"
	var r := _rcp(&"patch", {patch = p, freq_hz = hz, gate_s = len, length_s = len + 0.05, stereo = true}, [{type = &"room", room = 0.42, damp = 0.4, mix = 0.04, quality = &"small"},
		{type = &"saturate", drive_db = push, tone_hz = 16000.0, mix = 1.0}, {type = &"gain", db = push * 0.9}, {type = &"limit", ceiling_db = -1.0, release_s = 0.01}, {type = &"dcblock"}])
	r.bind = {intensity = {velocity = [0.0, 1.0, 8]}}
	r.round_robin = 3
	return r


## The agogo and wood block programs as kit drums, without their rooms and limiters.
static func _bell_hit(note: int, program: int, hz: float, len: float, clank := 1.0) -> AKRecipe:
	var p := _percussive(program)
	for o: Dictionary in p.oscillators:
		if o.shape == "cluster":
			o.level = float(o.level) * clank
	p.effects = []
	p.mods = []
	return _patch_hit(p, hz * 0.5, len, note)


## Timbales: a thin skin drawn tight on a steel shell, a light stick: crack, and the shell ringing on.
static func _timbale(note: int, k: float) -> AKRecipe:
	return _drum_hit({hz = 181.0 * k, len = 0.9, modes = [[1.0, -1.0, 0.045], [1.55, -8.0, 0.014], [1.98, -15.0, 0.14], [2.38, -14.0, 0.04], [2.575, -8.0, 0.045], [2.575, -18.0, 0.12], [2.87, -11.0, 0.045], [3.81, -25.0, 0.085], [4.15, -20.0, 0.04], [5.0, -22.0, 0.065], [5.235, -16.0, 0.036], [5.39, -24.0, 0.03], [7.23, -25.0, 0.06], [8.4, -23.0, 0.035], [11.6, -26.0, 0.03]], drop = [0.8, 0.02],
		fast = [[180.0, -6.0, 0.012], [400.0, -6.0, 0.01], [800.0, -2.0, 0.014], [1600.0, -2.0, 0.007], [3000.0, 0.0, 0.004], [6000.0, -6.0, 0.006], [12000.0, -13.0, 0.003]], fast_level = 0.4,
		slow = [[200.0, -14.0, 0.2], [400.0, -8.0, 0.14], [800.0, -7.0, 0.16], [1500.0, -1.0, 0.06], [3000.0, 0.0, 0.05], [6000.0, -9.0, 0.05], [12000.0, -19.0, 0.04]], slow_level = 0.13, blur = 0.4, uneven = 5.0, beater = [0.01, 3.5], push = 2.0, room = 0.06, gain = DRUM_GAIN_DB[note]})


## A samba whistle: a 2.7 kHz tone, and the ball inside flicking it 200 Hz flat and back some 35 times a second.
static func _whistle(note: int, len: float) -> AKRecipe:
	var p := _new([{shape = "sine", level = 0.8, drift = 0.0}, {shape = "sine", ratio = 2.0, level = 0.035, drift = 0.0}, {shape = "sine", ratio = 3.0, level = 0.02, drift = 0.0},
		_colored([[1500, -14], [2300, -2], [2800, 0], [3600, -6], [5600, -5], [9000, -14]], 0.06, {track = 0.0, count = 110})],
		{type = "off"}, {stages = [{time_s = 0.02, level = 0.55}, {time_s = 0.03, level = 1.0}], start = 0.0, sustain = 1, release_s = 0.018})
	p.env2 = {attack_s = 0.0, decay_s = 0.022, sustain = 0.0, release_s = 0.05, curve = "exp"}
	p.lfo1 = {shape = "custom", points = [0.3, 0.4, 0.4, 0.3, 0.1, -0.6, -1.0, -0.7], interp = "linear", rate_hz = 34.0}
	p.lfo2 = {shape = "smooth", rate_hz = 9.0}
	p.mods = [{source = "lfo1", dest = "pitch", amount = 0.85}, {source = "lfo1", dest = "amp", amount = 0.4}, {source = "lfo2", dest = "lfo1.rate", amount = 0.22}, {source = "lfo2", dest = "pitch", amount = 0.12}, {source = "env2", dest = "pitch", amount = -2.6}]
	var r := _patch_hit(p, 2700.0, len, note)
	r.params.length_s = len + 0.12
	return r


## A guiro: a stick drawn along a notched gourd, a ridge every 5-7 ms, the gourd answering at 1.6 kHz; the stroke leans in
## and lifts.
static func _guiro(note: int, len: float) -> AKRecipe:
	var long := len > 0.3
	var p := _new([{shape = "modal", modes = _struck([[0.23, -7.0, 0.02], [0.4, -8.0, 0.012], [0.8, -4.0, 0.006], [1.0, 0.0, 0.007], [1.13, -2.0, 0.006], [1.6, -3.0, 0.004], [2.1, -4.0, 0.004], [2.7, -4.0, 0.0035], [3.6, -6.0, 0.003], [5.0, -10.0, 0.0025]]), normalize = false, excite_from = 2, level = 16.0, drift = 0.0},
		{shape = "grains", source = "noise", density = 150.0 if long else 180.0, grain_ms = 3.0, jitter = 0.3, envelope = "perc", level = 0.5, level_env = 4, drift = 0.0}],
		{type = "lowpass", cutoff_hz = 7000.0, q = 0.5}, {attack_s = 0.0, decay_s = 6.0, sustain = 1.0, release_s = 0.06, curve = "exp"})
	p.envelopes = [{stages = [{time_s = len * 0.08, level = 0.35}, {time_s = len * 0.35, level = 0.5}, {time_s = len * 0.32, level = 1.0}, {time_s = len * 0.17, level = 0.85}, {time_s = len * 0.08, level = 0.0}] if long else [{time_s = len * 0.55, level = 1.0, curve = "power", amount = 1.5}, {time_s = len * 0.2, level = 0.8}, {time_s = len * 0.25, level = 0.0}], start = 0.12, sustain = -1}]
	p.lfo1 = {shape = "smooth", rate_hz = 22.0}
	p.mods = [{source = "lfo1", dest = "osc1.level", amount = 5.0}, {source = "velocity", dest = "cutoff", amount = 0.8}]
	var r := _patch_hit(p, 1620.0, len, note)
	r.params.length_s = len + 0.25
	return r


## A cuica: a damp cloth drawn along a stick tied inside the skin: the skin grips and slips, a squeal with the drum's body
## round it; the thumb on the skin sets the pitch: a short muffled "hoo", or a whoop that climbs.
static func _cuica(note: int, open: bool) -> AKRecipe:
	var p := _new([{shape = "saw", level = 0.5, filter = "1", drift = 0.0}, {shape = "triangle", level = 0.55, filter = "1", drift = 0.0},
		_colored([[250, -10], [550, 0], [1100, -4], [2200, -10], [4500, -20]], 0.1, {filter = "1", track = 0.5, count = 110})],
		{type = "lowpass", cutoff_hz = 1050.0 if open else 800.0, q = 1.3, slope_db = 24.0},
		{stages = [{time_s = 0.022, level = 0.9}, {time_s = 0.14, level = 1.0}, {time_s = 0.07, level = 0.0}] if open else [{time_s = 0.018, level = 1.0}, {time_s = 0.05, level = 0.6}, {time_s = 0.035, level = 0.0}], start = 0.0, sustain = -1})
	p.filter2 = {type = "highpass", cutoff_hz = 220.0, q = 0.7}
	p.lfo1 = {shape = "custom", points = [-1.0, -0.6, 0.1, 0.65, 0.95, 1.0, 0.9] if open else [-0.3, 0.3, 0.5, 0.2, -0.4, -1.0], interp = "linear", once = true, rate_hz = 4.4 if open else 9.0}
	p.lfo2 = {shape = "smooth", rate_hz = 55.0}
	p.mods = [{source = "lfo1", dest = "pitch", amount = 5.5 if open else 2.0}, {source = "lfo1", dest = "cutoff", amount = 0.5}, {source = "lfo2", dest = "pitch", amount = 0.3}, {source = "lfo2", dest = "amp", amount = 0.25}, {source = "velocity", dest = "cutoff", amount = 0.8}, {source = "random", dest = "pitch", amount = 0.4}]
	return _patch_hit(p, 385.0 if open else 400.0, 0.32 if open else 0.16, note, 2.0)


## A triangle: a steel rod's bending modes, no note among them; held in the hand (`ring` small) they stop short.
static func _triangle(note: int, ring: float) -> AKRecipe:
	var m := []
	for r: Array in [[0.357, -42.0, 1.3], [0.628, -33.0, 0.5], [0.802, -34.0, 0.3], [1.0, -17.0, 1.1], [1.289, -15.0, 0.22], [1.624, -26.0, 0.28], [1.634, -21.0, 0.24], [1.744, -31.0, 0.4], [1.875, -17.0, 0.4], [2.013, -33.0, 0.25], [2.21, -27.0, 0.22], [2.229, -17.0, 0.26], [2.48, -24.0, 0.12], [2.97, -22.0, 0.2], [3.049, -13.0, 0.2], [3.226, -15.0, 0.17], [3.6, -24.0, 0.18], [3.648, -20.0, 0.18], [3.934, -19.0, 0.12], [4.42, -30.0, 0.12]]:
		m.append([r[0], float(r[1]) + (4.0 if ring < 1.0 and float(r[0]) > 1.5 else 0.0), maxf(0.035, float(r[2]) * ring)])
	return _drum_hit({hz = 4019.0, len = 2.6 if ring >= 1.0 else 0.45, modes = m, level = 1.0, vary = 3.0,
		fast = [[2500.0, -16.0, 0.012], [5000.0, -8.0, 0.015], [9000.0, -3.0, 0.015], [13500.0, 0.0, 0.01], [18000.0, -4.0, 0.007]], fast_level = 0.35, fast_blur = 0.2, beater = [0.003, 2.5], push = 0.5, room = 0.0, gain = DRUM_GAIN_DB[note]})


## The gain that brings each drum, struck full, to a peak of -3 dBFS before it is pushed.
const DRUM_GAIN_DB := {35: -11.5, 36: -16.0, 37: -8.6, 38: -13.2, 39: -6.9, 40: -10.2, 41: -13.3, 42: -24.4, 43: -14.4, 44: -18.4, 45: -13.1, 46: -10.6, 47: -13.8, 48: -13.4, 49: -13.3, 50: -12.7, 51: -29.2, 52: -11.9, 53: -18.4, 54: -10.3, 55: -13.4, 56: -11.9, 57: -12.2, 58: -19.4, 59: -18.3, 60: -9.4, 61: -6.7, 62: -9.3, 63: -7.6, 64: -7.8, 65: -11.6, 66: -11.4, 67: -6.2, 68: -8.1, 69: -10.7, 70: -11.1, 71: -3.4, 72: -3.5, 73: -4.6, 74: -3.9, 75: -7.4, 76: -2.1, 77: -2.5, 78: -4.7, 79: -6.8, 80: -9.4, 81: -5.9}


static func _kit_drum(note: int) -> AKRecipe:
	match note:
		35:  # a 24" bass drum, open, a felt beater: the boom under jazz and orchestral tunes
			return _drum_hit({hz = 76.0, modes = [[1.0, 0.0, 0.085, 0.004], [1.0, -5.0, 0.2, 0.004], [1.26, -5.0, 0.08], [1.75, -5.0, 0.07], [2.1, -4.0, 0.08], [2.7, -8.0, 0.08], [3.7, -9.0, 0.06], [5.4, -18.0, 0.05]], drop = [2.0, 0.03], len = 1.7,
				fast = [[50.0, -6.0, 0.02, 0.004], [120.0, -1.0, 0.016, 0.003], [260.0, 0.0, 0.013, 0.002], [520.0, -4.0, 0.012, 0.0015], [1100.0, -11.0, 0.01, 0.001], [2500.0, -20.0, 0.008, 0.0005], [7000.0, -34.0, 0.005]], fast_level = 0.9,
				slow = [[70.0, -6.0, 0.16], [130.0, 0.0, 0.18], [270.0, -1.0, 0.16], [550.0, -4.0, 0.1], [1200.0, -11.0, 0.08], [2600.0, -19.0, 0.08], [6000.0, -31.0, 0.07]], slow_level = 0.4, blur = 0.9, beater = [0.1, 2.5], gain = DRUM_GAIN_DB[35], room = 0.14, push = 3.5})
		36:  # a 22" bass drum, a pillow in it, a hard beater: the thump, its click at 3.5 kHz, and out of the way
			return _drum_hit({hz = 60.0, modes = [[1.0, 0.0, 0.04], [1.0, -5.0, 0.1], [1.62, -3.0, 0.04], [1.86, -3.0, 0.045], [2.3, -6.0, 0.1], [2.7, -9.0, 0.1], [4.2, -17.0, 0.05], [5.5, -15.0, 0.02]], drop = [5.0, 0.018], len = 0.9,
				fast = [[60.0, -6.0, 0.014, 0.002], [130.0, -1.0, 0.011, 0.0015], [280.0, 0.0, 0.009, 0.001], [560.0, -3.0, 0.008, 0.0006], [1100.0, -7.0, 0.007, 0.0004], [2200.0, -8.0, 0.006, 0.0002], [3700.0, -6.0, 0.005], [7000.0, -16.0, 0.0035], [14000.0, -30.0, 0.002]], fast_level = 0.95,
				slow = [[60.0, -6.0, 0.09], [130.0, 0.0, 0.1], [280.0, -2.0, 0.1], [600.0, -4.0, 0.08], [1300.0, -8.0, 0.07], [2800.0, -11.0, 0.065], [6000.0, -20.0, 0.06]], slow_level = 0.5, blur = 1.0, beater = [0.02, 4.0], gain = DRUM_GAIN_DB[36], room = 0.08, push = 4.5})
		37:  # side stick: the stick laid across, its butt on the rim: a knock of wood near 1.7 kHz, the wires just stirred
			return _drum_hit({hz = 330.0, modes = [[0.37, -16.0, 0.05], [0.47, -16.0, 0.045], [0.9, -14.0, 0.05], [1.0, -11.0, 0.05], [1.46, -15.0, 0.04], [2.4, -14.0, 0.025], [3.2, -7.0, 0.02], [5.1, -6.0, 0.018], [5.45, -10.0, 0.025], [8.2, -14.0, 0.012], [11.0, -14.0, 0.009]], level = 0.6, len = 0.5, vary = 3.0,
				fast = [[300.0, -16.0, 0.01], [700.0, -8.0, 0.009, 0.0006], [1500.0, 0.0, 0.007, 0.0004], [3000.0, -1.0, 0.005, 0.0002], [6000.0, -6.0, 0.004], [13000.0, -18.0, 0.003]], fast_level = 0.32,
				slow = [[130.0, -12.0, 0.1], [400.0, -9.0, 0.1], [900.0, -4.0, 0.085], [1800.0, 0.0, 0.08], [3600.0, -2.0, 0.08], [7000.0, -7.0, 0.07], [13000.0, -17.0, 0.05]], slow_level = 0.34, blur = 1.5, beater = [0.02, 3.0], gain = DRUM_GAIN_DB[37]})
		38:  # a 14" steel snare: the skin's pop near 200 Hz, the stick, and the wires' hiss a moment after it
			return _drum_hit({hz = 204.0, modes = [[1.0, -1.0, 0.018, 0.003], [1.0, -18.0, 0.07], [1.46, -9.0, 0.016, 0.002], [1.6, -15.0, 0.04], [1.91, -2.0, 0.016, 0.002], [1.91, -17.0, 0.07], [2.3, -14.0, 0.03], [2.9, -18.0, 0.035], [4.1, -24.0, 0.04]], drop = [1.5, 0.02], len = 0.9,
				fast = [[170.0, -10.0, 0.014, 0.001], [350.0, -8.0, 0.012, 0.0008], [700.0, -7.0, 0.01, 0.0005], [1400.0, -6.0, 0.008, 0.0003], [2800.0, -2.0, 0.006, 0.0002], [5600.0, 0.0, 0.0045], [12000.0, -4.0, 0.003]], fast_level = 1.45,
				slow = [[180.0, -14.0, 0.09, 0.001], [350.0, -10.0, 0.11, 0.001], [700.0, -5.0, 0.09, 0.0015], [1400.0, -1.0, 0.08, 0.002], [2800.0, 0.0, 0.08, 0.002], [5600.0, -4.0, 0.075, 0.0015], [11000.0, -12.0, 0.055, 0.001], [16000.0, -23.0, 0.045]], slow_level = 0.42, slow_n = 260, blur = 2.0, wide = 0.6, beater = [0.02, 4.0], gain = DRUM_GAIN_DB[38], room = 0.12})
		39:  # claps: several hands, none together: four quick bursts and the room's answer
			return _drum_hit({hz = 261.6, len = 0.7, slow = [[350.0, -18.0, 0.2], [600.0, -11.0, 0.2], [900.0, -5.0, 0.2], [1300.0, -1.0, 0.2], [2000.0, -1.0, 0.2], [3000.0, -1.0, 0.2], [5000.0, -2.0, 0.18], [9000.0, -4.0, 0.16], [15000.0, -14.0, 0.11]], slow_level = 1.0, slow_n = 300, blur = 2.0, wide = 0.8, beater = [0.015, 3.0],
				slow_env = {stages = [{time_s = 0.0008, level = 0.8}, {time_s = 0.0085, level = 0.1, curve = "exp"}, {time_s = 0.0006, level = 0.95}, {time_s = 0.0095, level = 0.1, curve = "exp"}, {time_s = 0.0006, level = 0.75}, {time_s = 0.0075, level = 0.12, curve = "exp"}, {time_s = 0.0006, level = 1.0}, {time_s = 0.018, level = 0.2, curve = "exp"}, {time_s = 0.22, level = 0.0, curve = "exp"}], start = 0.0, sustain = -1}, gain = DRUM_GAIN_DB[39], room = 0.14})
		40:  # electric snare: two tones diving and a gate of bright noise, as the electronic kits of the 80s
			return _drum_hit({hz = 235.0, modes = [[1.0, -7.0, 0.035], [1.83, -6.0, 0.025], [2.7, -12.0, 0.015]], drop = [6.0, 0.016], len = 0.6, vary = 0.5,
				fast = [[300.0, -12.0, 0.004], [1200.0, -4.0, 0.003], [4000.0, 0.0, 0.0025], [12000.0, -6.0, 0.002]], fast_level = 0.9,
				slow = [[500.0, -14.0, 0.08], [1000.0, -5.0, 0.08], [2200.0, 0.0, 0.08], [5000.0, 0.0, 0.075], [10000.0, -4.0, 0.07], [17000.0, -14.0, 0.05]], slow_level = 0.48, slow_n = 260, blur = 2.0, wide = 0.4, beater = [0.01, 3.0], gain = DRUM_GAIN_DB[40], room = 0.1})
		41: return _tom(41, 104.0)
		43: return _tom(43, 121.0)
		45: return _tom(45, 145.0)
		47: return _tom(47, 170.0)
		48: return _tom(48, 196.0)
		50: return _tom(50, 226.0)
		# cymbals
		42:  # closed hi-hat: two 14" cymbals pressed together: the tip's tick at 9 kHz and a tenth of a second of hiss
			return _drum_hit({fast = [[200.0, -45.0, 0.0079], [280.0, -43.3, 0.0103], [400.0, -45.0, 0.0113], [560.0, -30.8, 0.0175], [800.0, -22.3, 0.0294], [1130.0, -20.2, 0.0418], [1600.0, -20.4, 0.0459], [2260.0, -22.0, 0.0296], [3200.0, -13.7, 0.0191], [4500.0, -10.1, 0.016], [6400.0, -2.5, 0.0094], [9000.0, 0.0, 0.0047], [12700.0, -2.2, 0.0055], [17000.0, -12.5, 0.0145]],
				fast_level = 6.84, fast_n = 130, fast_blur = 1.2,
				slow = [[200.0, -22.3, 0.0856, 0.006], [280.0, -15.6, 0.0813, 0.006], [400.0, -19.5, 0.0856, 0.004], [560.0, -15.5, 0.0942, 0.003], [800.0, -19.7, 0.1082, 0.004], [1130.0, -20.5, 0.1242, 0.004], [1600.0, -18.6, 0.1242, 0.004], [2260.0, -12.7, 0.1133, 0.006], [3200.0, -8.4, 0.1033, 0.014], [4500.0, -2.4, 0.0942, 0.020], [6400.0, -1.9, 0.0856, 0.016], [9000.0, -1.3, 0.0735, 0.010], [12700.0, 0.0, 0.0695, 0.011], [17000.0, -17.1, 0.0802, 0.013]],
				slow_level = 2.98, len = 0.5, slow_n = 260, blur = 0.8, wide = 0.3, beater = [0.008, 3.5], push = 1.0, room = 0.0, gain = DRUM_GAIN_DB[42]})
		44:  # pedal hi-hat: no stick: the cymbals meet, so it swells for 10 ms and is gone
			return _drum_hit({fast = [[200.0, -42.3, 0.003], [280.0, -25.9, 0.0124], [400.0, -9.4, 0.0124], [560.0, -42.3, 0.0061], [800.0, -6.6, 0.0124], [1130.0, -2.7, 0.0124], [1600.0, -4.3, 0.0061], [2260.0, -10.5, 0.0061], [3200.0, 0.0, 0.0061], [4500.0, -7.7, 0.0087], [6400.0, -6.2, 0.0061], [9000.0, -44.2, 0.0021], [12700.0, -44.7, 0.0025], [17000.0, -7.5, 0.0071]],
				fast_level = 0.32, fast_n = 130, fast_blur = 1.2,
				slow = [[200.0, -17.0, 0.1186, 0.008], [280.0, -13.8, 0.0987, 0.008], [400.0, -14.1, 0.09, 0.007], [560.0, -15.1, 0.09, 0.004], [800.0, -15.3, 0.09, 0.004], [1130.0, -13.4, 0.09, 0.007], [1600.0, -11.9, 0.09, 0.011], [2260.0, -9.9, 0.09, 0.017], [3200.0, -6.7, 0.09, 0.020], [4500.0, -3.4, 0.09, 0.020], [6400.0, -3.6, 0.0813, 0.020], [9000.0, 0.0, 0.0664, 0.020], [12700.0, -0.3, 0.06, 0.020], [17000.0, -6.0, 0.06, 0.020]],
				slow_level = 3.24, len = 0.5, slow_n = 260, blur = 0.8, wide = 0.3, beater = [0.008, 3.5], push = 1.0, room = 0.0, gain = DRUM_GAIN_DB[44]})
		46:  # open hi-hat: the pair ringing against each other: sizzling, never settling
			return _drum_hit({fast = [[200.0, -41.7, 0.0087], [280.0, -39.1, 0.0079], [400.0, -40.2, 0.0113], [560.0, -32.8, 0.0296], [800.0, -15.1, 0.0323], [1130.0, -31.7, 0.0191], [1600.0, -11.8, 0.0271], [2260.0, -8.2, 0.0384], [3200.0, -6.8, 0.035], [4500.0, -1.8, 0.0418], [6400.0, 0.0, 0.0384], [9000.0, -4.9, 0.0294], [12700.0, -9.6, 0.0384], [17000.0, -11.7, 0.05]],
				fast_level = 0.96, fast_n = 130, fast_blur = 1.2,
				slow = [[200.0, -23.4, 0.2541, 0.003], [280.0, -23.3, 0.4283, 0.005], [400.0, -9.9, 0.5422, 0.009], [560.0, -0.3, 0.6, 0.010], [800.0, -2.8, 0.664, 0.006], [1130.0, -2.7, 0.6312, 0.006], [1600.0, -3.6, 0.664, 0.007], [2260.0, -4.0, 0.7731, 0.006], [3200.0, -1.4, 0.7348, 0.006], [4500.0, 0.0, 0.5703, 0.012], [6400.0, -0.8, 0.4049, 0.014], [9000.0, -3.4, 0.2916, 0.009], [12700.0, -8.9, 0.2421, 0.007], [17000.0, -16.1, 0.2307, 0.011]],
				slow_level = 0.45, len = 2.2, slow_n = 1100, blur = 0.0, wide = 0.25, spacing = 0.35, uneven = 10.0, uneven_decay = 0.6, group = 160.0, beater = [0.008, 3.5], push = 1.0, room = 0.0, gain = DRUM_GAIN_DB[46]})
		49:  # crash cymbal 1: a 17" crash hit on the edge: dark at first, its shimmer up within 50 ms and dying from the top down
			return _drum_hit({fast = [[200.0, -17.9, 0.035], [280.0, -18.3, 0.0245], [400.0, -26.4, 0.035], [560.0, -14.4, 0.05], [800.0, -2.4, 0.05], [1130.0, -5.6, 0.035], [1600.0, -1.3, 0.0245], [2260.0, -5.4, 0.035], [3200.0, 0.0, 0.05], [4500.0, -1.5, 0.05], [6400.0, -0.6, 0.05], [9000.0, -3.8, 0.0294], [12700.0, -5.0, 0.0173], [17000.0, -16.2, 0.0294]],
				fast_level = 1.43, fast_n = 130, fast_blur = 1.2,
				slow = [[200.0, -33.8, 0.5548, 0.003], [280.0, -14.9, 0.2555, 0.003], [400.0, -7.8, 0.2796, 0.003], [560.0, -0.0, 0.4959, 0.003], [800.0, -5.4, 0.664, 0.007], [1130.0, -11.3, 0.8132, 0.012], [1600.0, -8.5, 0.9, 0.011], [2260.0, -6.1, 0.8132, 0.023], [3200.0, 0.0, 0.664, 0.035], [4500.0, -2.1, 0.6, 0.028], [6400.0, -7.5, 0.5422, 0.020], [9000.0, -8.2, 0.4049, 0.016], [12700.0, -11.7, 0.3061, 0.009], [17000.0, -20.3, 0.28, 0.007]],
				slow_level = 0.93, len = 3.6, slow_n = 1400, blur = 0.0, wide = 0.35, spacing = 0.35, uneven = 5.8, uneven_decay = 0.5, beater = [0.008, 3.5], push = 1.0, room = 0.0, gain = DRUM_GAIN_DB[49]})
		57:  # crash cymbal 2: a thinner, slower one with more middle and a longer bloom
			return _drum_hit({fast = [[200.0, -41.8, 0.0015], [280.0, -41.8, 0.0015], [400.0, -41.8, 0.0015], [560.0, -41.8, 0.0023], [800.0, -28.4, 0.0036], [1130.0, -25.3, 0.0033], [1600.0, -24.9, 0.0073], [2260.0, -7.9, 0.0296], [3200.0, -3.6, 0.05], [4500.0, 0.0, 0.05], [6400.0, -4.7, 0.0384], [9000.0, -10.5, 0.0207], [12700.0, -15.8, 0.019], [17000.0, -14.3, 0.0352]],
				fast_level = 0.25, fast_n = 130, fast_blur = 1.2,
				slow = [[200.0, -20.4, 0.3348, 0.049], [280.0, -17.6, 0.5197, 0.027], [400.0, -7.2, 0.6312, 0.022], [560.0, -4.4, 0.5422, 0.035], [800.0, -4.7, 0.5154, 0.041], [1130.0, -8.1, 0.5703, 0.042], [1600.0, -6.6, 0.6, 0.056], [2260.0, -3.3, 0.6, 0.071], [3200.0, 0.0, 0.6, 0.075], [4500.0, -1.1, 0.6, 0.071], [6400.0, -4.3, 0.6, 0.052], [9000.0, -11.4, 0.6, 0.026], [12700.0, -17.3, 0.6, 0.014], [17000.0, -21.7, 0.6, 0.014]],
				slow_level = 1.46, len = 3.6, slow_n = 1500, blur = 0.0, wide = 0.35, spacing = 0.35, uneven = 6.2, uneven_decay = 0.5, beater = [0.008, 3.5], push = 1.0, room = 0.0, gain = DRUM_GAIN_DB[57]})
		51:  # ride cymbal 1: a heavy 22" ride: the stick's ping, and a wash well under it that rings on
			return _drum_hit({fast = [[200.0, -45.0, 0.05], [280.0, -42.6, 0.042], [400.0, -43.5, 0.0354], [560.0, -36.5, 0.042], [800.0, -32.9, 0.042], [1130.0, -30.4, 0.0247], [1600.0, -29.1, 0.0144], [2260.0, -29.8, 0.0144], [3200.0, -20.6, 0.0247], [4500.0, -17.8, 0.0175], [6400.0, 0.0, 0.0087], [9000.0, -19.0, 0.0208], [12700.0, -20.6, 0.05], [17000.0, -24.4, 0.05]],
				fast_level = 9.64, fast_n = 130, fast_blur = 1.2,
				slow = [[200.0, -35.0, 0.4427, 0.020], [280.0, -22.6, 0.5422, 0.017], [400.0, -14.5, 0.4959, 0.034], [560.0, -8.9, 0.3075, 0.053], [800.0, -11.5, 0.3088, 0.027], [1130.0, -18.6, 0.6101, 0.004], [1600.0, -17.0, 0.8132, 0.005], [2260.0, -10.7, 0.6, 0.009], [3200.0, -5.9, 0.4049, 0.016], [4500.0, -2.7, 0.2778, 0.015], [6400.0, 0.0, 0.2093, 0.007], [9000.0, -4.8, 0.1728, 0.009], [12700.0, -5.7, 0.1429, 0.017], [17000.0, -13.2, 0.13, 0.020]],
				slow_level = 2.36, len = 3.2, slow_n = 1300, blur = 0.0, wide = 0.25, spacing = 0.35, uneven = 5.5, uneven_decay = 0.5, beater = [0.008, 3.5], push = 1.0, room = 0.0, gain = DRUM_GAIN_DB[51]})
		59:  # ride cymbal 2: a lighter jazz ride: more wash, a glassier tip
			return _drum_hit({fast = [[200.0, -45.0, 0.0015], [280.0, -45.0, 0.0015], [400.0, -45.0, 0.0015], [560.0, -45.0, 0.0015], [800.0, -45.0, 0.0015], [1130.0, -45.0, 0.0036], [1600.0, -45.0, 0.0208], [2260.0, -34.1, 0.0208], [3200.0, -45.0, 0.0036], [4500.0, -45.0, 0.0036], [6400.0, -21.4, 0.0208], [9000.0, -14.3, 0.05], [12700.0, -5.8, 0.05], [17000.0, 0.0, 0.05]],
				fast_level = 2.62, fast_n = 130, fast_blur = 1.2,
				slow = [[200.0, -21.3, 0.1722, 0.050], [280.0, -19.5, 0.302, 0.062], [400.0, -6.9, 0.4899, 0.068], [560.0, -11.7, 0.7348, 0.040], [800.0, -13.0, 0.9, 0.020], [1130.0, -11.5, 0.8132, 0.020], [1600.0, -9.2, 0.7348, 0.017], [2260.0, -6.9, 0.7348, 0.010], [3200.0, -2.7, 0.6, 0.004], [4500.0, -1.9, 0.4049, 0.003], [6400.0, -2.1, 0.3061, 0.003], [9000.0, -3.3, 0.2541, 0.003], [12700.0, 0.0, 0.2307, 0.007], [17000.0, -9.3, 0.2541, 0.016]],
				slow_level = 1.07, len = 3.2, slow_n = 1400, blur = 0.0, wide = 0.25, spacing = 0.35, uneven = 5.8, uneven_decay = 0.5, beater = [0.008, 3.5], push = 1.0, room = 0.0, gain = DRUM_GAIN_DB[59]})
		53:  # ride bell: struck on the cup: a clang of a few notes between 2 and 3.5 kHz over the cymbal
			return _drum_hit({hz = 2380.0, modes = [[1.0, -12.0, 0.6], [0.87, -16.0, 0.5], [1.006, -16.0, 0.65], [1.11, -20.0, 0.4], [1.245, -15.0, 0.5], [1.365, -13.0, 0.5], [1.33, -18.0, 0.45], [1.52, -19.0, 0.4], [1.97, -24.0, 0.25]], level = 1.6, fast = [[200.0, -44.2, 0.0087], [280.0, -43.5, 0.0087], [400.0, -43.4, 0.0134], [560.0, -27.8, 0.0323], [800.0, -20.3, 0.0459], [1130.0, -17.2, 0.0352], [1600.0, -15.6, 0.0321], [2260.0, -11.6, 0.0418], [3200.0, -5.7, 0.05], [4500.0, -0.7, 0.05], [6400.0, 0.0, 0.0352], [9000.0, -0.2, 0.0247], [12700.0, -5.1, 0.0352], [17000.0, -5.0, 0.05]],
				fast_level = 2.47, fast_n = 130, fast_blur = 1.2,
				slow = [[200.0, -39.1, 0.9661, 0.003], [280.0, -26.7, 0.6613, 0.003], [400.0, -18.0, 0.4714, 0.003], [560.0, -20.1, 0.5455, 0.004], [800.0, -22.5, 0.664, 0.006], [1130.0, -19.4, 0.6312, 0.008], [1600.0, -14.2, 0.5703, 0.009], [2260.0, -5.7, 0.5154, 0.008], [3200.0, -3.4, 0.4243, 0.005], [4500.0, 0.0, 0.3044, 0.005], [6400.0, -0.3, 0.2191, 0.007], [9000.0, -0.7, 0.165, 0.006], [12700.0, -3.7, 0.1429, 0.009], [17000.0, -12.2, 0.1499, 0.011]],
				slow_level = 0.52, len = 2.6, slow_n = 1000, blur = 0.0, wide = 0.25, spacing = 0.35, uneven = 6.5, uneven_decay = 0.5, beater = [0.008, 3.5], push = 1.0, room = 0.0, gain = DRUM_GAIN_DB[53]})
		52:  # Chinese cymbal: its edge turned up: trashy, loudest at 1.6-3 kHz, over sooner than a crash
			return _drum_hit({fast = [[200.0, -35.9, 0.05], [280.0, -22.7, 0.05], [400.0, -17.6, 0.05], [560.0, -17.7, 0.05], [800.0, -10.1, 0.05], [1130.0, -4.2, 0.0294], [1600.0, 0.0, 0.0173], [2260.0, -1.4, 0.0294], [3200.0, -2.5, 0.035], [4500.0, -8.4, 0.0245], [6400.0, -17.0, 0.035], [9000.0, -10.3, 0.05], [12700.0, -16.2, 0.05], [17000.0, -22.5, 0.05]],
				fast_level = 1.14, fast_n = 130, fast_blur = 1.2,
				slow = [[200.0, -21.7, 0.1905, 0.003], [280.0, -34.7, 0.453, 0.003], [400.0, -29.7, 0.7348, 0.004], [560.0, -16.9, 0.664, 0.005], [800.0, -11.9, 0.664, 0.004], [1130.0, -7.9, 0.7348, 0.007], [1600.0, -3.0, 0.664, 0.013], [2260.0, 0.0, 0.6, 0.011], [3200.0, -2.6, 0.5422, 0.007], [4500.0, -4.0, 0.4049, 0.004], [6400.0, -8.8, 0.3061, 0.003], [9000.0, -17.3, 0.28, 0.006], [12700.0, -25.0, 0.28, 0.008], [17000.0, -30.1, 0.28, 0.008]],
				slow_level = 0.98, len = 2.6, slow_n = 1300, blur = 0.0, wide = 0.35, spacing = 0.35, uneven = 5.0, uneven_decay = 0.45, beater = [0.008, 3.5], push = 1.0, room = 0.0, gain = DRUM_GAIN_DB[52]})
		55:  # splash cymbal: 6-10 inches: all top, there and gone in half a second
			return _drum_hit({fast = [[200.0, -41.5, 0.0067], [280.0, -39.7, 0.0113], [400.0, -29.3, 0.0271], [560.0, -24.5, 0.0459], [800.0, -19.1, 0.05], [1130.0, -16.3, 0.0459], [1600.0, -12.5, 0.0271], [2260.0, -6.9, 0.0134], [3200.0, -6.9, 0.0146], [4500.0, -4.9, 0.0296], [6400.0, 0.0, 0.0296], [9000.0, -4.5, 0.0208], [12700.0, -9.1, 0.0323], [17000.0, -12.4, 0.05]],
				fast_level = 1.55, fast_n = 130, fast_blur = 1.2,
				slow = [[200.0, -45.0, 0.5738, 0.006], [280.0, -38.1, 0.4111, 0.020], [400.0, -35.8, 0.4335, 0.042], [560.0, -27.5, 0.502, 0.053], [800.0, -22.4, 0.4989, 0.040], [1130.0, -20.4, 0.4714, 0.028], [1600.0, -14.4, 0.4074, 0.041], [2260.0, -11.7, 0.3521, 0.052], [3200.0, -10.7, 0.3201, 0.045], [4500.0, -5.4, 0.2789, 0.033], [6400.0, 0.0, 0.2307, 0.034], [9000.0, -2.7, 0.1902, 0.042], [12700.0, -6.1, 0.1648, 0.039], [17000.0, -11.4, 0.1572, 0.035]],
				slow_level = 1.40, len = 1.7, slow_n = 1000, blur = 0.0, wide = 0.35, spacing = 0.35, uneven = 6.0, uneven_decay = 0.45, beater = [0.008, 3.5], push = 1.0, room = 0.0, gain = DRUM_GAIN_DB[55]})
		# end cymbals
		# hand percussion
		54:  # tambourine: struck on the hand: the jingles' six or so tones between 4.5 and 12 kHz, clashing again as they settle
			return _drum_hit({hz = 6950.0, len = 0.9, modes = [[0.645, -24.0, 0.07, 0.006], [0.765, -18.0, 0.07, 0.006], [0.98, -15.0, 0.075, 0.006], [1.0, -12.0, 0.07, 0.006], [1.014, -16.0, 0.08, 0.006], [1.085, -18.0, 0.1, 0.006], [1.102, -16.0, 0.1, 0.006], [1.495, -14.0, 0.1, 0.006], [1.705, -15.0, 0.06, 0.006], [1.72, -17.0, 0.07, 0.006]], level = 1.0,
				fast = [[1500.0, -14.0, 0.004], [4000.0, -2.0, 0.003], [9000.0, 0.0, 0.003], [16000.0, -6.0, 0.002]], fast_level = 0.35,
				slow = [[1100.0, -35.0, 0.5], [2300.0, -24.0, 0.5], [3300.0, -18.0, 0.5], [4500.0, -2.0, 0.45], [6400.0, 0.0, 0.5], [9000.0, -3.0, 0.5], [12700.0, -3.0, 0.45], [17000.0, -11.0, 0.35]], slow_level = 1.0, slow_n = 420, blur = 0.5, uneven = 7.0, group = 300.0, wide = 0.3,
				slow_env = {stages = [{time_s = 0.012, level = 1.0}, {time_s = 0.045, level = 0.42, curve = "exp"}, {time_s = 0.012, level = 0.55}, {time_s = 0.07, level = 0.16, curve = "exp"}, {time_s = 0.015, level = 0.2}, {time_s = 0.35, level = 0.0, curve = "exp"}], start = 0.0, sustain = -1}, beater = [0.004, 3.0], push = 1.0, room = 0.0, gain = DRUM_GAIN_DB[54]})
		56:  # cowbell: a stick's shoulder on the mouth: two tones near 690 Hz and a clank above
			return _drum_hit({hz = 688.0, len = 0.6, modes = [[0.929, -22.0, 0.083], [0.962, -11.0, 0.08], [1.0, -3.0, 0.022], [1.0, -13.0, 0.105], [1.075, -7.0, 0.013], [1.98, -27.0, 0.042], [2.69, -14.0, 0.016], [3.21, -28.0, 0.04], [3.32, -20.0, 0.05], [4.11, -24.0, 0.03], [4.85, -12.0, 0.018], [5.02, -10.0, 0.014], [5.25, -18.0, 0.022], [6.89, -22.0, 0.022]], level = 1.0,
				fast = [[500.0, -8.0, 0.004], [1300.0, -8.0, 0.014], [2500.0, -3.0, 0.018], [5000.0, 0.0, 0.018], [10000.0, -6.0, 0.01], [16000.0, -16.0, 0.007]], fast_level = 0.62, fast_blur = 0.4, beater = [0.01, 3.0], push = 1.5, room = 0.03, gain = DRUM_GAIN_DB[56]})
		58:  # vibraslap: a ball shaking a box of loose teeth: the teeth rattle on four fixed resonances, steadily, then stop
			var p := _new([{shape = "modal", modes = _struck([[1.0, 0.0, 0.09], [2.95, 1.0, 0.012], [3.08, 2.0, 0.014], [3.25, 0.0, 0.01], [5.2, 7.0, 0.012], [5.38, 8.0, 0.013], [5.55, 6.0, 0.01], [7.7, 8.0, 0.008], [8.2, 8.0, 0.009], [9.1, 8.0, 0.008]]), normalize = false, excite_from = 2, level = 60.0, drift = 0.0},
				{shape = "grains", source = "noise", density = 105.0, grain_ms = 2.5, jitter = 0.45, envelope = "perc", level = 0.12, level_env = 4, drift = 0.0}],
				{type = "highpass", cutoff_hz = 500.0, q = 0.6}, {attack_s = 0.0, decay_s = 6.0, sustain = 1.0, release_s = 0.1, curve = "exp"})
			p.envelopes = [{stages = [{time_s = 0.004, level = 1.0}, {time_s = 0.06, level = 0.75}, {time_s = 0.9, level = 0.7}, {time_s = 0.3, level = 0.5}, {time_s = 0.06, level = 0.0}], start = 0.0, sustain = -1}]
			p.lfo1 = {shape = "custom", points = [1.0, 0.5, 0.1, -0.3, 0.2, -0.4, -0.5, -0.2], interp = "linear", rate_hz = 27.0}
			p.mods = [{source = "lfo1", dest = "osc1.level", amount = 25.0}]
			return _patch_hit(p, 940.0, 1.75, 58)
		60:  # hi bongo: the fingertips on a tight 7" skin: a pop at 315 Hz and the ring at 460 after it
			return _drum_hit({hz = 318.0, len = 0.6, modes = [[0.703, -15.0, 0.02], [1.0, -4.0, 0.016], [1.165, -14.0, 0.05], [1.261, -13.0, 0.06], [1.469, -6.0, 0.075], [1.93, -24.0, 0.05], [2.11, -25.0, 0.058], [4.04, -23.0, 0.04], [4.3, -25.0, 0.025]], drop = [0.6, 0.02],
				fast = [[180.0, -13.0, 0.016], [350.0, -5.0, 0.014], [700.0, 0.0, 0.006], [1400.0, -7.0, 0.003], [2800.0, -10.0, 0.004], [5600.0, -6.0, 0.0025], [11000.0, -15.0, 0.002]], fast_level = 0.36,
				slow = [[180.0, -14.0, 0.12], [350.0, 0.0, 0.11], [700.0, -4.0, 0.1], [1400.0, -2.0, 0.045], [3000.0, -18.0, 0.06], [7000.0, -24.0, 0.05]], slow_level = 0.08, beater = [0.02, 4.0], push = 2.0, room = 0.05, gain = DRUM_GAIN_DB[60]})
		61:  # low bongo: the 8 1/2" one, a fourth lower
			return _drum_hit({hz = 262.0, len = 0.6, modes = [[0.636, -15.0, 0.04], [0.883, -23.0, 0.1], [1.0, -2.0, 0.03], [1.0, -20.0, 0.12], [1.261, -12.0, 0.025], [1.498, -17.0, 0.1], [1.89, -25.0, 0.08], [3.6, -25.0, 0.03]], drop = [0.6, 0.02],
				fast = [[90.0, -8.0, 0.006], [180.0, -2.0, 0.008], [350.0, 0.0, 0.016], [700.0, -6.0, 0.01], [1400.0, -11.0, 0.006], [2800.0, -15.0, 0.005], [5600.0, -12.0, 0.003], [11000.0, -20.0, 0.002]], fast_level = 0.34,
				slow = [[180.0, 0.0, 0.05], [350.0, -7.0, 0.12], [700.0, -14.0, 0.1], [1400.0, -14.0, 0.045], [3000.0, -26.0, 0.05], [7000.0, -34.0, 0.05]], slow_level = 0.13, beater = [0.03, 4.0], push = 2.0, room = 0.05, gain = DRUM_GAIN_DB[61]})
		62:  # mute high conga: the palm left on the skin: a flat smack, the ring stopped in 20 ms
			return _drum_hit({hz = 182.0, len = 0.6, modes = [[0.455, -5.0, 0.03], [0.455, -13.0, 0.18], [0.636, -16.0, 0.05], [1.0, -4.0, 0.02], [1.272, -15.0, 0.025], [1.523, -7.0, 0.018], [1.95, -21.0, 0.05], [2.2, -14.0, 0.04], [3.25, -18.0, 0.035]], drop = [1.0, 0.012],
				fast = [[90.0, -6.0, 0.004], [200.0, -8.0, 0.008], [400.0, -5.0, 0.016], [800.0, 0.0, 0.012], [1600.0, -4.0, 0.005], [3200.0, -8.0, 0.005], [6400.0, -14.0, 0.004], [12000.0, -20.0, 0.003]], fast_level = 0.42,
				slow = [[90.0, -3.0, 0.15], [200.0, 0.0, 0.09], [400.0, -14.0, 0.12], [800.0, -16.0, 0.1], [1600.0, -14.0, 0.05], [5000.0, -32.0, 0.05]], slow_level = 0.2, beater = [0.03, 4.0], push = 2.5, room = 0.05, gain = DRUM_GAIN_DB[62]})
		63:  # open high conga (the quinto's place): the fingers at the edge and away: a clear note
			return _drum_hit({hz = 198.0, len = 1.0, modes = [[0.485, -14.0, 0.03], [0.485, -22.0, 0.13], [0.784, -16.0, 0.02], [1.0, -2.0, 0.1], [1.0, -17.0, 0.3], [1.238, -15.0, 0.06], [1.348, -20.0, 0.06], [1.618, -11.0, 0.016], [2.3, -18.0, 0.028], [4.14, -24.0, 0.014]], drop = [0.4, 0.02],
				fast = [[200.0, -10.0, 0.006], [700.0, 0.0, 0.004], [1400.0, -4.0, 0.003], [2800.0, -6.0, 0.003], [5600.0, -8.0, 0.003], [11000.0, -13.0, 0.0025]], fast_level = 0.24,
				slow = [[110.0, -7.0, 0.07], [220.0, 0.0, 0.07], [430.0, -11.0, 0.09], [850.0, -13.0, 0.055], [1700.0, -24.0, 0.05], [5000.0, -34.0, 0.05]], slow_level = 0.15, beater = [0.02, 4.0], push = 2.0, room = 0.06, gain = DRUM_GAIN_DB[63]})
		64:  # low conga (the tumba): deeper, longer
			return _drum_hit({hz = 141.0, len = 1.2, modes = [[0.552, -11.0, 0.09], [1.0, -5.0, 0.07], [1.0, -9.0, 0.18], [1.286, -14.0, 0.045], [1.286, -25.0, 0.16], [2.2, -21.0, 0.05], [2.43, -22.0, 0.045], [3.84, -27.0, 0.03]], drop = [0.5, 0.025],
				fast = [[180.0, 0.0, 0.006], [350.0, -8.0, 0.012], [700.0, -4.0, 0.003], [1400.0, -8.0, 0.003], [2800.0, -11.0, 0.003], [5600.0, -14.0, 0.003], [11000.0, -18.0, 0.0025]], fast_level = 0.3,
				slow = [[90.0, -2.0, 0.055], [180.0, 0.0, 0.07], [350.0, -16.0, 0.12], [700.0, -13.0, 0.045], [1400.0, -21.0, 0.04], [5000.0, -32.0, 0.05]], slow_level = 0.19, beater = [0.03, 4.0], push = 2.0, room = 0.06, gain = DRUM_GAIN_DB[64]})
		65: return _timbale(65, 1.0)
		66: return _timbale(66, 0.75)
		67: return _bell_hit(67, 113, 1485.0, 0.9, 2.2)
		68: return _bell_hit(68, 113, 1055.0, 1.1, 2.6)
		69:  # cabasa: steel beads rolled round the gourd by a tenth of a turn: hiss to the top of hearing, on and off like a tap
			return _drum_hit({hz = 261.6, len = 0.6, slow = [[700.0, -38.0, 1.0], [1300.0, -30.0, 1.0], [2000.0, -21.0, 1.0], [3200.0, -15.0, 1.0], [5000.0, -13.0, 1.0], [7500.0, -8.0, 1.0], [10500.0, -3.0, 0.9], [14500.0, 0.0, 0.8], [18000.0, -2.0, 0.7]], slow_level = 1.0, slow_n = 420, blur = 2.0, wide = 0.2,
				slow_env = {stages = [{time_s = 0.018, level = 0.75}, {time_s = 0.02, level = 1.0}, {time_s = 0.045, level = 0.75}, {time_s = 0.035, level = 0.16}, {time_s = 0.3, level = 0.0, curve = "exp"}], start = 0.0, sustain = -1}, beater = [0.003, 2.5], push = 1.0, room = 0.0, gain = DRUM_GAIN_DB[69]})
		70:  # maracas: the seeds thrown against the wall together: 2 to 8 kHz, 60 ms, a few stragglers falling back
			return _drum_hit({hz = 261.6, len = 0.45, slow = [[500.0, -32.0, 1.0], [1000.0, -24.0, 1.0], [1600.0, -11.0, 1.0], [2300.0, -1.0, 1.0], [3300.0, 0.0, 1.0], [4700.0, 0.0, 1.0], [6500.0, -5.0, 1.0], [9000.0, -8.0, 1.0], [13000.0, -14.0, 0.9], [17000.0, -21.0, 0.8]], slow_level = 1.0, slow_n = 380, blur = 2.0, wide = 0.15,
				slow_env = {stages = [{time_s = 0.014, level = 0.8}, {time_s = 0.025, level = 1.0}, {time_s = 0.025, level = 0.75}, {time_s = 0.035, level = 0.3}, {time_s = 0.02, level = 0.12}, {time_s = 0.02, level = 0.18}, {time_s = 0.16, level = 0.0, curve = "exp"}], start = 0.0, sustain = -1}, beater = [0.004, 2.5], push = 1.0, room = 0.0, gain = DRUM_GAIN_DB[70]})
		71: return _whistle(71, 0.13)
		72: return _whistle(72, 0.62)
		73: return _guiro(73, 0.15)
		74: return _guiro(74, 0.52)
		75:  # claves: one rosewood stick on another cupped in the palm: a clear 2 kHz, gone in a tenth of a second
			return _drum_hit({hz = 2000.0, len = 0.4, modes = [[0.921, -26.0, 0.06], [0.935, -16.0, 0.05], [0.969, -11.0, 0.035], [1.0, -2.0, 0.018], [1.0, -20.0, 0.07], [1.085, -28.0, 0.06], [2.64, -26.0, 0.01], [4.9, -30.0, 0.006]], level = 1.0,
				fast = [[900.0, -16.0, 0.003], [1700.0, -3.0, 0.006], [3000.0, 0.0, 0.005], [6000.0, -5.0, 0.004], [12000.0, -13.0, 0.003]], fast_level = 0.34,
				slow = [[900.0, -22.0, 0.1], [1800.0, -2.0, 0.09], [3000.0, 0.0, 0.09], [6000.0, -12.0, 0.08], [12000.0, -24.0, 0.06]], slow_level = 0.05, blur = 0.3, beater = [0.01, 2.5], push = 1.5, room = 0.05, gain = DRUM_GAIN_DB[75]})
		76: return _bell_hit(76, 115, 1360.0, 0.5)
		77: return _bell_hit(77, 115, 1010.0, 0.5)
		78: return _cuica(78, false)
		79: return _cuica(79, true)
		80: return _triangle(80, 0.16)
		81: return _triangle(81, 1.0)
		# end hand percussion
	return null


# ------------------------------------------------------------------ the per-program bank
#
# Each GM family has a sound model: a function building a patch from a handful of parameters
# (`_organ`, `_reed`, `_lead`, `_pad`, `_fx`, `_epiano`, `_moog_bass`, `_fm_bass`, `_strings`, `_brass`), and
# each program in it is a variant: the model's parameters plus, where a program needs it, a
# touch of its own (`program_patch`; docs/plans/gm-bank.md).

## Levels so one C4 note (velocity 1, held 1.5 s) of each program patch peaks near -6 dBFS
## (measured by tools/measure_levels.gd; BALANCE_DB is added on top).
const PROGRAM_TRIM_DB := {0: 5.3, 1: 4.5, 2: 6.1, 3: 2.3, 4: 1.9, 5: -5.8, 6: -2.1, 7: -7.5, 8: -5.7, 9: -14.2,
	10: -7.9, 11: -8.5, 12: -10.5, 13: -7.6, 14: -18.7, 15: 2.7, 16: -3.4, 17: -4.2, 18: -10.8, 19: -14.3,
	20: -14.0, 21: -11.5, 22: -14.6, 23: -15.1, 24: -0.2, 25: 7.4, 26: -0.8, 27: -1.7, 28: 3.5, 29: -11.1,
	30: -5.3, 31: -3.1, 32: -0.2, 33: 0.0, 34: -3.2, 35: -4.0, 36: -3.5, 37: -5.4, 38: -4.0, 39: -4.5,
	40: 0.9, 41: 1.6, 42: 3.9, 43: 1.6, 44: 1.4, 45: 12.0, 46: -2.4, 47: -8.4, 48: -0.3, 49: 2.7,
	50: -7.4, 51: -5.1, 52: 3.0, 53: 8.0, 54: 4.4, 55: -5.9, 56: -5.4, 57: -8.8, 58: -5.8, 59: -8.1,
	60: -1.3, 61: -6.6, 62: -0.9, 63: -6.2, 64: -8.3, 65: -3.9, 66: -5.6, 67: -11.1, 68: -9.1, 69: -4.8,
	70: -1.8, 71: -14.1, 72: 4.2, 73: -0.5, 74: -4.4, 75: -6.9, 76: -4.1, 77: 1.6, 78: -4.4, 79: -5.5,
	80: -2.7, 81: -4.5, 82: -3.6, 83: 0.3, 84: -0.5, 85: -8.5, 86: -5.9, 87: -5.5, 88: -2.7, 89: -1.8,
	90: -1.6, 91: 0.4, 92: -7.5, 93: -9.2, 94: -3.6, 95: -7.3, 96: -5.3, 97: -7.5, 98: -1.5, 99: -5.7,
	100: -5.4, 101: 2.8, 102: -7.5, 103: -6.8, 104: -6.2, 105: -1.6, 106: -4.7, 107: -1.4, 108: -8.7,
	109: -2.6, 110: -2.3, 111: -2.1, 112: -4.3, 113: -6.6, 114: -11.2, 115: -3.3, 116: -13.1, 117: -10.4,
	118: -7.9, 119: -5.7, 120: -2.2, 121: -12.1, 122: -10.5, 123: -2.7, 124: -13.0, 125: -10.5, 126: 2.1,
	127: -14.0}

## The balance pass, on top of the -6 dBFS peak convention. Programs 0-7 (rebuilt in GM v2,
## docs/plans/gm-v2.md) are set so C4 at velocity 0.66 reads -19.5 LUFS (momentary), with key_levels
## flattening the keyboard. Every other program is brought to the loudness the pianos then reach in
## their role phrase (a held four-note chord for pads, strings, organs, brass and effects, a melody
## for the rest; tests/test_midi.gd test_bank_balance): -16.3 LUFS, the basses 1.8 LU under (as the
## earlier by-ear pass left them against the keys in tests/midi/groove_meter_pedal.mid; loudness
## weighting under-reads bass). Families get their own per-key fitting as they are rebuilt.
const BALANCE_DB := {0: -0.8, 2: 1.2, 3: 2.2, 4: 3.4, 5: -4.5, 6: -1.4, 7: 3.0, 8: -6.4, 9: -3.2,
	10: -2.0, 11: -1.8, 12: -2.6, 13: 0.6, 14: -0.7, 15: -1.5, 16: -8.3, 17: -7.5, 18: -8.6, 19: -7.4,
	20: -6.5, 21: -5.8, 22: -8.8, 23: -8.1, 24: -2.0, 25: -2.0, 26: -2.2, 27: 0.4, 28: 2.0, 29: -4.0,
	30: -2.9, 31: -4.1, 32: -4.2, 33: -4.9, 34: -0.7, 35: -6.1, 36: -0.3, 37: -3.3, 38: -6.5, 39: -7.0,
	40: -7.3, 41: -5.2, 42: -9.5, 43: -9.3, 44: -6.7, 45: -0.1, 46: -1.6, 47: 1.7, 48: -4.5, 49: -6.3,
	50: -0.1, 51: -2.9, 52: -4.6, 53: -4.1, 54: -2.4, 55: 2.1, 56: -2.8, 57: -2.7, 58: -3.9, 59: -1.6,
	60: -4.4, 61: -2.2, 62: -6.4, 63: -7.1, 64: -1.5, 65: -2.2, 66: 0.2, 67: 5.8, 68: 1.6, 69: -0.2,
	70: -2.3, 71: -0.1, 72: -0.2, 73: 1.7, 74: -7.5, 75: -5.6, 76: -3.7, 77: 0.2, 78: -4.4, 79: -5.3,
	80: -7.5, 81: -0.4, 82: -5.9, 83: -3.9, 84: -3.2, 85: 1.5, 86: -0.3, 87: -3.3, 88: -8.4, 89: -8.4,
	90: -7.2, 91: -6.5, 92: -8.2, 93: -4.7, 94: -6.5, 95: -6.5, 96: -3.8, 97: -7.4, 98: -7.7, 99: -2.8,
	100: -4.4, 101: -6.1, 102: -2.2, 103: -7.5, 104: 1.3, 105: 3.7, 106: 3.9, 107: -1.0, 108: -0.7,
	109: 1.3, 110: -7.7, 111: 1.9, 112: -0.9, 113: 4.9, 114: 0.4, 115: 5.7, 116: 3.4, 117: 5.8,
	118: -2.3, 119: -0.9, 120: 1.1, 121: 1.7, 122: 0.9, 123: -12.1, 124: -7.1, 125: 1.8, 126: -2.4,
	127: 5.9}


## A program name as a file name: "Lead 2 (sawtooth)" -> "lead_2_sawtooth".
static func program_slug(program: int) -> String:
	return _slug(program_name(program))


## A name as a file name: lower case, runs of anything but letters and digits as one "_".
static func _slug(name: String) -> String:
	var s := name.to_lower()
	var out := ""
	for ch in s:
		out += ch if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") else "_"
	while out.contains("__"):
		out = out.replace("__", "_")
	return out.trim_prefix("_").trim_suffix("_")


## Where the bank keeps a program's patch.
static func program_path(program: int) -> String:
	return BANK_DIR + "programs/gak_gm_%03d_%s.tres" % [program, program_slug(program)]


## The patch for a GM program (0-127), levelled and named.
static func program_patch(program: int) -> AKPatch:
	program = clampi(program, 0, 127)
	var p := _program(program)
	p.gain_db += float(PROGRAM_TRIM_DB.get(program, 0.0)) + float(BALANCE_DB.get(program, 0.0))
	p.resource_name = "gak_gm_%03d_%s" % [program, program_slug(program)]
	p.seed = program
	return p


static func _program(program: int) -> AKPatch:
	match program:
		# ---- acoustic pianos, harpsichord, clavinet (family 0)
		0, 1, 2, 3, 6, 7: return _piano(program)
		# ---- chromatic percussion (family 1)
		8, 9, 10, 11, 12, 13, 14, 15: return _mallet(program)
		# ---- guitars (family 3), acoustic and electric basses (family 4)
		24, 25, 26, 27, 28, 29, 30, 31: return _guitar(program)
		32, 33, 34, 35, 36, 37: return _bass(program)
		# ---- strings (family 5), voices and the orchestra hit (family 6)
		40, 41, 42, 43, 44, 45, 46, 47: return _orchestral(program)
		52, 53, 54, 55: return _voices(program)
		# ---- solo brass (family 7), reeds (family 8)
		56, 57, 58, 59, 60: return _solo_brass(program)
		64, 65, 66, 67, 68, 69, 70, 71: return _reeds(program)
		# ---- pipes (family 9)
		72, 73, 74, 75, 76, 77, 78, 79: return _pipes(program)
		# ---- electric pianos (family 0)
		4: return _rhodes({trem = 0.35, drive = 0.15, amp_vs = 0.25,
			# Fitted to the mean of the loudness maps at velocity 0.66 and 1 (a soft low note is nearly a
			# pure low fundamental, a hard one barks), the lowest octaves 3-5 dB under that so full velocity
			# keeps under -3 dBFS.
			kl = [[21, -6.6], [24, -7.1], [28, -7.2], [31, -5.1], [36, -4.9], [40, -3.9], [43, -2.6], [48, -1.9], [55, -0.7], [60, 0.0], [67, 2.8], [72, 3.4], [84, 6.4], [96, 7.9], [108, 10.7]]})
		5: return _epiano({body_fm = 0.05, tine_fm = 0.1, tine_ratio = 14.0, bark = 1.2, tine_vel = 2.4, vel2 = true, body_key = -0.4, tine_key = -0.6,
			trem = 0.0, chorus = 0.35, drive = 0.0, decay_s = 2.4, warmth_hz = 0.0, bell = 0.2, amp_vs = 0.35,
			kl = [[21, 4.0], [24, 4.0], [28, 3.9], [31, 2.8], [36, 3.0], [40, 0.8], [43, -1.4], [48, -0.2], [55, -0.8], [60, 0.0], [67, -1.4], [72, 0.1],
				[84, -1.2], [96, -3.2], [108, -3.8]]})
		# ---- organs (family 2): tonewheels and pipes, then free reeds
		16: return _tonewheel({bars = [8, 8, 8, 0, 0, 0, 0, 0, 0], click = 0.1, vib = 0.35, rotary = 0.0, drive = 0.15, reverb = 0.12, kl = [[36, -0.7], [41, -1.0], [48, -0.7], [53, 0.0], [60, 0.0], [65, -1.9], [72, -1.8], [77, -3.1], [84, -4.6], [89, -4.5], [96, -4.8]]})
		17: return _tonewheel({bars = [8, 0, 8, 4, 0, 0, 0, 0, 0], perc = 0.8, perc_semis = 19.0, perc_decay = 0.25, click = 0.12, vib = 0.0, rotary = 0.0, drive = 0.1, reverb = 0.1, kl = [[36, 3.1], [41, 2.0], [48, 1.0], [53, 0.4], [60, 0.0], [65, -0.4], [72, -0.9], [77, -1.4], [84, -2.0], [89, -2.7], [96, -4.3]]})
		18: return _tonewheel({bars = [8, 8, 8, 8, 0, 0, 0, 0, 6], click = 0.15, vib = 0.0, rotary = 1.0, drive = 0.4, reverb = 0.08, sat_db = 7.0, kl = [[36, 2.4], [41, 1.6], [48, 1.0], [53, 0.5], [60, 0.0], [65, -0.7], [72, -1.3], [77, -1.6], [84, -2.1], [89, -2.1], [96, -4.2]]})
		19: return _pipe_organ()
		20: return _free_reed({ranks = [[0.0, 0.0, 0.6], [0.0, 4.0, 0.35], [12.0, 1.0, 0.25]], slope = 1.1, formant_hz = 1200.0, formant_db = 6.0, cutoff = 5000.0, click = 0.015, catch_s = 0.03, attack = 0.07, release = 0.12, trem = [4.5, 0.04], room = 0.16, kl = [[36, 2.3], [41, 1.5], [48, 0.9], [53, 0.5], [60, 0.0], [65, -1.2], [72, -2.2], [77, -2.7], [84, -2.7], [89, -3.2], [96, -0.1]]})
		21: return _accordion()
		22: return _harmonica()
		23: return _free_reed({ranks = [[0.0, 0.0, 0.6], [12.0, 2.0, 0.35]], slope = 0.9, formant_hz = 1500.0, formant_db = 8.0, cutoff = 7000.0, click = 0.03, catch_s = 0.02, attack = 0.035, release = 0.07, room = 0.12, kl = [[36, 2.5], [41, 1.8], [48, 1.3], [53, 0.7], [60, 0.0], [65, -0.9], [72, -2.0], [77, -2.7], [84, -2.5], [89, -3.2], [96, -1.4]]})
		# ---- synth bass (family 4)
		38: return _moog_bass()
		39: return _fm_bass()
		# ---- ensembles (family 6)
		48: return _section({attack = 0.2, release = 0.6, cutoff = 1900.0, kl = _SECTION_KL})
		49: return _section({attack = 0.5, release = 1.1, cutoff = 1300.0, hill_db = 1.0, high_db = -5.0, vib = 0.08, room = 0.32,
			kl = [[36, 8.9], [39, 7.6], [40, 4.6], [41, 2.8], [42, 6.4], [48, 4.1], [52, 2.6], [53, -1.4], [54, 1.9], [59, 0.3], [60, -3.6], [61, -0.3], [64, -1.2], [65, -4.1], [66, -1.8], [72, -3.5], [78, -5.1], [84, -6.6], [90, -8.0], [96, -9.4]]})
		50: return _strings({synth = "solina", attack_s = 0.14, release_s = 0.6, cutoff_hz = 3800.0, octave = 0.55, reverb = 0.16})
		51: return _strings({synth = "pwm", attack_s = 0.18, release_s = 0.7, cutoff_hz = 4200.0, octave = 0.3, reverb = 0.2})
		# ---- brass (family 7)
		61: return _brass_section()
		62: return _brass({kind = "synth1"})
		63: return _brass({kind = "synth2"})
		# ---- synth lead (family 10)
		80, 81, 82, 83, 84, 85, 86, 87: return _lead(program)
		# ---- synth pad (family 11)
		88, 89, 90, 91, 92, 93, 94, 95: return _pad(program)
		# ---- synth effects (family 12)
		96, 97, 98, 99, 100, 101, 102, 103: return _fx(program)
		# ---- ethnic (family 13), percussive (family 14), sound effects (family 15)
		104, 105, 106, 107, 108, 109, 110, 111: return _ethnic(program)
		112, 113, 114, 115, 116, 117, 118, 119: return _percussive(program)
		120, 121, 122, 123, 124, 125, 126, 127: return _sound_fx(program)
	return null


## Shared bits: a reverb, a tempo delay, a chorus.
static func _rev(mix: float, room := 0.75, predelay_ms := 15.0) -> Dictionary:
	return {type = "reverb", room = room, damp = 0.5, mix = mix, predelay_ms = predelay_ms, low_cut_hz = 120.0}


static func _dly(sync: String, feedback: float, mix: float, mode := "pingpong", damp_hz := 3500.0) -> Dictionary:
	return {type = "delay", time_ms = 375.0, time_sync = sync, feedback = feedback, damp_hz = damp_hz, mix = mix, mode = mode}


static func _vibrato(p: AKPatch, rate_hz: float, depth: float, delay_s: float, wheel := 0.3) -> void:
	p.lfo1 = {shape = "sine", rate_hz = rate_hz, delay_s = delay_s}
	p.mods.append({source = "lfo1", dest = "pitch", amount = depth})
	if wheel > 0.0:
		p.mods.append({source = "lfo1", via = "mod_wheel", dest = "pitch", amount = wheel})


## A tonewheel organ's drawbars as semitones: 16', 5 1/3', 8', 4', 2 2/3', 2', 1 3/5', 1 1/3', 1'.
## The mutations come from other keys' wheels, so they are tempered intervals (a fifth of 7
## semitones, a third of 28), not the pure 1.5x and 5x.
const TONEWHEEL_SEMIS := [-12.0, 7.0, 0.0, 12.0, 19.0, 24.0, 28.0, 31.0, 36.0]
## The highest wheel (F#8, 5.9 kHz) and the lowest (C1): a drawbar that would go past them folds
## back an octave.
const TONEWHEEL_TOP := 102
const TONEWHEEL_BOTTOM := 24


## Tonewheel organ (drawbar 16, percussive 17, rock 18), built from how the instrument works (no
## free recording to measure; see docs/plans/gm-v2.md). Nine sine drawbars (0-8, 3 dB a step) at
## tempered footages, each folding back an octave where it would pass the top wheel (the 1' from G4
## up, the 2' from G5) and the 16' doubling the 8' below C2; the key contacts' click at the key-down
## (a noise burst, different every note) and a smaller one at the key-up; the percussion (the 2nd or
## 3rd harmonic, decaying; switching it on drops the drawbars 3 dB, as the Hammond's normal-volume
## percussion does); the scanner vibrato-chorus; a two-rotor Leslie (slow, the mod wheel to fast) with
## its amp's drive. No velocity: the keys are switches. `o`: bars, perc, perc_semis (19 or 12),
## perc_decay, click, vib, rotary (0 slow, 1 fast), drive, sat_db, reverb.
static func _tonewheel(o: Dictionary) -> AKPatch:
	var oscs := []
	var bars: Array = o.bars
	var perc := float(o.get("perc", 0.0))
	var bar_gain := 0.3 * (db_to_linear(-3.0) if perc > 0.0 else 1.0)
	for i in 9:
		var b := int(bars[i])
		if b > 0:
			_tonewheel_bar(oscs, float(TONEWHEEL_SEMIS[i]), bar_gain * db_to_linear(3.0 * (b - 8)), 0)
	if perc > 0.0:
		_tonewheel_bar(oscs, float(o.get("perc_semis", 19.0)), 0.3 * perc, 2)
	var click := float(o.get("click", 0.1))
	oscs.append({shape = "noise", level = click, level_env = 3})
	oscs.append({shape = "noise", level = click * 0.5, level_env = 4})
	var p := _new(oscs, {type = "lowpass", cutoff_hz = 8000.0, q = 0.5},
		{attack_s = 0.002, decay_s = 0.05, sustain = 1.0, release_s = 0.012})
	p.env2 = {attack_s = 0.0, decay_s = float(o.get("perc_decay", 0.25)), sustain = 0.0, release_s = 0.05, curve = "exp"}
	p.env3 = {attack_s = 0.0, decay_s = 0.006, sustain = 0.0, release_s = 0.01, curve = "exp"}
	p.envelopes = [_keyup(0.005)]
	p.velocity_sens = 0.0
	p.polyphony = 16
	var fx: Array[Dictionary] = []
	var vib := float(o.get("vib", 0.0))
	if vib > 0.0:
		# The scanner vibrato-chorus: a fast, shallow vibrato mixed with the dry.
		fx.append({type = "chorus", rate_hz = 6.86, depth_ms = 0.6, delay_ms = 1.5, voices = 1, mix = vib})
	var rot := float(o.get("rotary", 0.0))
	fx.append({type = "rotary", speed = rot, drive = float(o.get("drive", 0.0)), accel_s = 0.8, mix = 1.0})
	# The mod wheel flips the rotors: slow to fast, or (set fast) fast to slow.
	p.mods.append({source = "mod_wheel", dest = "fx%d.speed" % fx.size(), amount = 1.0 if rot < 0.5 else -1.0})
	var sat := float(o.get("sat_db", 0.0))
	if sat > 0.0:
		fx.append({type = "saturate", drive_db = sat, tone_hz = 5000.0, asymmetry = 0.15, mix = 0.5, output_db = -sat * 0.6})
	fx.append(_rev(float(o.get("reverb", 0.1)), 0.55, 10.0))
	p.effects = fx
	p.key_levels = o.get("kl", [[36, 0.0], [108, 0.0]])
	p.category = "organ"
	return p


## One drawbar (or the percussion, on `env`) as sines: the footage where it fits under the highest
## wheel (or, the 16', over the lowest), and its octave-folded copy past that end, switched by hard
## key scaling (600 dB an octave: 50 dB a semitone).
static func _tonewheel_bar(oscs: Array, semis: float, level: float, env: int) -> void:
	var base := {shape = "sine", level = level, drift = 0.0}
	if env > 0:
		base.level_env = env
	var top := TONEWHEEL_TOP - int(semis)       # the last key this footage fits
	# The first key it fits: only the 16' runs out at the bottom of a manual's range (the others
	# would fold only below C1).
	var bottom := TONEWHEEL_BOTTOM - int(semis) if semis < 0.0 else 0
	var d := base.duplicate()
	d.semitones = semis
	if top < 108 or bottom > 0:
		d.key_scaling = {break_key = top if top < 108 else bottom, left_db_oct = -600.0 if top >= 108 else 0.0,
			right_db_oct = -600.0 if top < 108 else 0.0, left_curve = "lin", right_curve = "lin"}
	oscs.append(d)
	if top < 108:
		var f := base.duplicate()
		f.semitones = semis - 12.0
		f.key_scaling = {break_key = top + 1, left_db_oct = -600.0, right_db_oct = 0.0, left_curve = "lin", right_curve = "lin"}
		oscs.append(f)
	if bottom > 0:
		var f := base.duplicate()
		f.semitones = semis + 12.0
		f.key_scaling = {break_key = bottom - 1, left_db_oct = 0.0, right_db_oct = -600.0, left_curve = "lin", right_curve = "lin"}
		oscs.append(f)


## Church organ, measured on VCSL's pipe organ ("Man3 Open", 18 notes A1-C6, loud; measured only,
## see docs/plans/gm-v2.md): a principal chorus (8', 4', 2 2/3', 2' and a mixture), so the 4' and 2'
## harmonics as strong as the 8' fundamental, the 3rd and 6th close behind, the 9th and 11th nearly
## absent. The mixture keeps the bass bright (its upper harmonics within 10 dB) and breaks back at
## the top (nothing past the 6th from C5). The pipes' speech: a chiff of noise and an overblown
## octave in the first 40 ms, a 50 ms rise; the ranks a few cents apart, beating; a big room.
static func _pipe_organ() -> AKPatch:
	var c: Dictionary = _PIPE
	var ranks := []
	for h: Array in c.harmonics:
		ranks.append({ratio = float(h[0]), level = db_to_linear(float(h[1]))})
	var bank := {shape = "partials", partials = ranks, level = 0.5, drift = 0.0, phase_spread = 1.0, normalize = false}
	var mix := []
	for h: Array in c.mixture:
		mix.append({ratio = float(h[0]), level = db_to_linear(float(h[1]))})
	var celeste := bank.duplicate(true)
	celeste.cents = float(c.beat_cents)
	celeste.level = 0.5 * float(c.beat)
	var oscs := [bank, celeste,
		# The mixture's high ranks: as strong as the chorus in the bass, breaking back up the keyboard.
		{shape = "partials", partials = mix, level = 0.5, drift = 0.0, phase_spread = 1.0, normalize = false, cents = -1.5,
			key_scaling = {break_key = 60, left_db_oct = float(c.mix_low_db_oct), right_db_oct = float(c.mix_high_db_oct), left_curve = "lin", right_curve = "lin"}},
		# The 8' fundamental: weak in the bass in the recording, a little under the 4' in the middle.
		{shape = "sine", level = 0.5 * db_to_linear(float(c.h1_db)), drift = 0.0,
			key_scaling = {break_key = 60, left_db_oct = float(c.h1_low_db_oct), right_db_oct = 0.0, left_curve = "lin", right_curve = "lin"}},
		# The chiff: wind noise and the pipe's octave overblowing as it speaks.
		{shape = "noise", color = "pink", level = float(c.chiff), level_env = 3,
			key_scaling = {break_key = 60, left_db_oct = 0.0, right_db_oct = -12.0, left_curve = "lin", right_curve = "lin"}},
		{shape = "sine", semitones = 12.0, level = float(c.chiff) * 0.6, level_env = 3, drift = 0.0}]
	var p := _new(oscs, {type = "lowpass", cutoff_hz = float(c.cutoff), q = 0.5},
		{attack_s = float(c.attack), decay_s = 0.1, sustain = 1.0, release_s = float(c.release)})
	p.env3 = {attack_s = 0.005, decay_s = float(c.chiff_s), sustain = 0.0, release_s = 0.02, curve = "exp"}
	p.mods = [{source = "key", dest = "cutoff", amount = 0.2}]
	p.drift = {cents = 1.0, rate_hz = 0.25}
	p.velocity_sens = 0.0
	p.polyphony = 16
	p.effects = [_rev(float(c.room_mix), 0.94, 25.0)]
	p.key_levels = c.kl
	p.category = "organ"
	return p


const _PIPE := {
	# The middle register's chorus (dB from the strongest, the 4' at 2x), the fundamental apart.
	harmonics = [[2.0, 0.0], [3.0, -9.0], [4.0, -1.0], [5.0, -18.0], [6.0, -8.0], [7.0, -17.0], [8.0, -10.0], [9.0, -40.0],
		[10.0, -24.0], [11.0, -50.0]],
	# The mixture (dB at C4): the 12th, 16th, 24th and 32nd, with the bass's 7th to 10th.
	mixture = [[7.0, -20.0], [8.0, -16.0], [9.0, -22.0], [10.0, -22.0], [12.0, -9.0], [16.0, -7.0], [24.0, -16.0], [32.0, -22.0]],
	mix_low_db_oct = 7.0, mix_high_db_oct = -8.0,
	h1_db = -8.0, h1_low_db_oct = -10.0, beat = 0.6, beat_cents = 4.0, chiff = 0.12, chiff_s = 0.04,
	cutoff = 7000.0, attack = 0.12, release = 0.08, room_mix = 0.35,
	kl = [[36, -4.9], [41, -2.4], [48, -2.0], [53, -0.2], [60, 0.0], [65, 0.9], [72, -0.1], [77, 0.0], [84, -1.1], [89, 0.3], [96, 0.7]]}


## Harmonica, measured on VCSL's Hohner Special 20 in C (9 notes C4-C7, normal; measured only, see
## docs/plans/gm-v2.md; named an octave low). A brass reed chopping the air in a comb channel: a source
## of harmonics falling about 6 dB an octave out past the 48th, shaped by a fixed resonance (the
## channel and the player's mouth) around 2-5 kHz, so each note's strong harmonics are the ones that
## land there (C4's 9th-16th, C5's 4th-10th). The harmonics' phases scattered (no pulse at each
## period); a breath at the onset and under the note; the reed speaks flat and dark and settles in
## about 120 ms (12-20 cents low at the start); the breath swells by a dB or so. The mod wheel is the
## hands' tremolo (cupped hands opening and closing, about 5 Hz, a little darker).
static func _harmonica() -> AKPatch:
	var c: Dictionary = _HARMONICA
	var lo := []
	var hi := []
	for n in range(1, 65):
		(lo if n <= 32 else hi).append({ratio = float(n), level = pow(float(n), -float(c.slope))})
	var bank := {shape = "partials", partials = lo, level = 0.6, drift = 0.0, level_jitter_db = float(c.jitter_db), phase_spread = 1.0,
		normalize = false, tilt_velocity = float(c.tilt_vel)}
	var bank2 := bank.duplicate(true)
	bank2.partials = hi
	var oscs := [bank, bank2,
		# Breath: a burst as the reed starts, a little under the note while it sounds.
		{shape = "noise", color = "pink", level = float(c.breath_on), level_env = 3},
		{shape = "noise", color = "pink", level = float(c.breath)}]
	# The reed takes a moment to start swinging, then catches all at once.
	var p := _new(oscs, {type = "lowpass", cutoff_hz = float(c.cutoff), q = 0.5},
		{stages = [{time_s = float(c.catch_s), level = 0.06}, {time_s = float(c.attack), level = 1.0}], sustain = 1, release_s = float(c.release)})
	# The channel and mouth resonance, at a fixed frequency.
	p.filter2 = {type = "bandshelf", cutoff_hz = float(c.formant_hz), q = float(c.formant_q), gain_db = float(c.formant_db)}
	p.filter_routing = "series"
	p.env3 = {attack_s = 0.01, decay_s = 0.09, sustain = 0.0, release_s = 0.05, curve = "exp"}
	# The reed speaking: it starts flat and dark and settles in about 120 ms.
	p.env2 = {attack_s = 0.0, decay_s = float(c.settle_s), sustain = 0.0, release_s = 0.05, curve = "exp"}
	p.envelopes = [{attack_s = 0.0, decay_s = float(c.scoop_s), sustain = 0.0, release_s = 0.05, curve = "exp"}]
	# The breath never holds quite still: a slow random swell.
	p.lfo1 = {shape = "smooth", rate_hz = 3.0, free = true}
	p.lfo2 = {shape = "sine", rate_hz = 5.0, free = true}
	p.mods = [{source = "velocity", dest = "cutoff", amount = 0.6}, {source = "key", dest = "cutoff", amount = -0.5},
		{source = "env4", dest = "pitch", amount = float(c.scoop)},
		{source = "env2", dest = "cutoff", amount = float(c.dark)},
		{source = "lfo1", dest = "amp", amount = float(c.wobble)},
		{source = "lfo2", via = "mod_wheel", dest = "amp", amount = 0.45},
		{source = "lfo2", via = "mod_wheel", dest = "cutoff", amount = 0.4},
		{source = "lfo2", via = "mod_wheel", dest = "pitch", amount = 0.06}]
	p.drift = {cents = 2.0, rate_hz = 0.4}
	p.velocity_sens = 0.45
	p.polyphony = 8
	p.effects = [_rev(float(c.room), 0.5)]
	p.key_levels = c.kl
	p.category = "organ"
	return p


const _HARMONICA := {formant_hz = 5000.0, formant_q = 0.9, formant_db = 10.0, slope = 0.75, jitter_db = 3.0, tilt_vel = 3.0,
	breath_on = 0.15, breath = 0.02, cutoff = 16000.0, catch_s = 0.05, attack = 0.07, release = 0.12, room = 0.12,
	settle_s = 0.07, scoop_s = 0.1, scoop = -0.35, dark = -4.0, wobble = 0.25,
	kl = [[36, 4.2], [41, 2.8], [48, 1.6], [53, 0.8], [60, 0.0], [65, -0.6], [72, -0.8], [77, -0.5], [84, -0.5], [89, -0.5], [96, -1.5]]}


## Accordion, measured on LeQuest's Giulietti "violin register" (10 notes G3-E6; CC BY-NC, measured
## only, see docs/plans/gm-v2.md; named an octave low, as accordion parts are written). Two reeds a note,
## one in tune and one sharp: 22-30 cents apart in the bass, 15-20 in the middle, 9-13 at the top, so they
## beat at 4-8 Hz all along the keyboard, at nearly equal level (a 3-14 dB swell). Each reed's sound is
## odd-heavy: the 2nd harmonic 14-27 dB down while the 3rd and 5th sit within 10 dB of the fundamental,
## the even ones well under the odd ones; past about 6 kHz it falls away fast (the top notes keep little
## over their 7th). The bellows: a 90-500 ms rise (slower in the bass), harder with velocity (louder,
## brighter). Here the pair is centred on the pitch (the recording sits 20 cents sharp of A440).
static func _accordion() -> AKPatch:
	var c: Dictionary = _ACCORDION
	var hs := []
	for n in range(2, 34):
		var db := -float(c.slope_db_oct) * log(float(n)) / log(2.0) + (float(c.even_db) if n % 2 == 0 else 0.0)
		hs.append({ratio = float(n), level = db_to_linear(db)})
	var half := float(c.detune_c) * 0.5
	var reed := {shape = "partials", partials = hs, level = 0.5, drift = 0.0, level_jitter_db = 2.0, phase_spread = 1.0, normalize = false}
	var a := reed.duplicate(true)
	a.cents = -half
	# The sharp reed: a little quieter and darker than its partner, as two real reeds differ (so the
	# beat swells and dips without ever pinching to nothing).
	var b := reed.duplicate(true)
	b.cents = half
	b.level = 0.5 * float(c.reed2)
	# and not quite harmonic against it: each pair of harmonics beats on its own clock, so the swell is ragged.
	b.stretch = float(c.reed2_stretch)
	for e: Dictionary in b.partials:
		e.level = float(e.level) * pow(float(e.ratio), -0.4)
	# The fundamental apart: weaker in the bass, where the box can't carry it.
	var fund := {shape = "sine", level = 0.5, drift = 0.0,
		key_scaling = {break_key = 72, left_db_oct = float(c.fund_low_db_oct), right_db_oct = 0.0, left_curve = "lin", right_curve = "lin"}}
	var fa := fund.duplicate(true)
	fa.cents = -half
	var fb := fund.duplicate(true)
	fb.cents = half
	fb.level = 0.5 * float(c.reed2)
	var oscs := [a, b, fa, fb,
		{shape = "noise", level = float(c.click), level_env = 3},
		{shape = "noise", color = "pink", level = float(c.air)}]
	var p := _new(oscs, {type = "lowpass", cutoff_hz = float(c.cutoff), q = 0.7},
		{stages = [{time_s = float(c.catch_s), level = 0.1}, {time_s = float(c.attack), level = 1.0}], sustain = 1,
			release_s = float(c.release), time_key = float(c.attack_key), time_key_center = 72, time_key_stages = [0, 1]})
	# A second low-pass in series: the reed block's top falls away fast.
	p.filter2 = {type = "lowpass", cutoff_hz = float(c.cutoff), q = 0.7}
	p.filter_routing = "series"
	p.env3 = {attack_s = 0.0, decay_s = 0.008, sustain = 0.0, release_s = 0.01, curve = "exp"}
	p.env2 = {attack_s = 0.0, decay_s = 0.06, sustain = 0.0, release_s = 0.05, curve = "exp"}
	p.lfo1 = {shape = "smooth", rate_hz = 2.0, free = true}
	p.lfo2 = {shape = "sine", rate_hz = 5.5, free = true}
	p.mods = [{source = "velocity", dest = "cutoff", amount = 0.5}, {source = "velocity", dest = "cutoff2", amount = 0.5},
		# The reeds come closer up the keyboard: the beat stays at 4-8 Hz.
		{source = "key", dest = "osc1.pitch", amount = float(c.detune_key_c) * 0.005},
		{source = "key", dest = "osc2.pitch", amount = -float(c.detune_key_c) * 0.005},
		{source = "key", dest = "osc3.pitch", amount = float(c.detune_key_c) * 0.005},
		{source = "key", dest = "osc4.pitch", amount = -float(c.detune_key_c) * 0.005},
		{source = "env2", dest = "cutoff", amount = -2.0},
		{source = "lfo1", dest = "amp", amount = 0.12},
		{source = "lfo2", via = "mod_wheel", dest = "amp", amount = 0.5}]
	p.drift = {cents = 1.0, rate_hz = 0.3}
	p.velocity_sens = 0.45
	p.polyphony = 12
	p.effects = [_rev(float(c.room), 0.5)]
	p.key_levels = c.kl
	p.category = "organ"
	return p


const _ACCORDION := {slope_db_oct = 3.5, even_db = -13.0, fund_low_db_oct = -4.0, reed2 = 0.7, reed2_stretch = 0.00004, detune_c = 28.0, detune_key_c = 7.0, cutoff = 4200.0,
	click = 0.03, air = 0.006, catch_s = 0.03, attack = 0.1, attack_key = 0.5, release = 0.08, room = 0.1,
	kl = [[36, 1.3], [41, 0.9], [48, 0.3], [53, 0.0], [60, 0.0], [65, 0.1], [72, -0.5], [77, -0.6], [84, -0.4], [89, -0.5], [96, -0.9]]}


## Free-reed instruments without a harmonica's mouth (reed organ 20, accordion 21, bandoneon 23), built
## on what the harmonica measured (see _harmonica) and what worked for the organs: each rank of reeds a
## source of harmonics falling `slope` (a power of the harmonic number), scattered in phase, through
## the reed block's resonance (`formant_hz`, `formant_db`; a tone chamber darkens it); the ranks a few
## cents apart beat against each other (an accordion's musette, a harmonium's celeste); the valve's
## click at the key-down; each reed catches after a moment, a little flat, and settles; the bellows
## press harder with velocity (louder, brighter) and never hold quite still; the mod wheel is bellows
## shake (a tremolo). `o`: ranks ([semitones, cents, level]), slope, formant_hz, formant_q, formant_db,
## cutoff, click, catch_s, attack, release, trem (Hz, depth: a fixed tremolo, 0 none), room, kl.
static func _free_reed(o: Dictionary) -> AKPatch:
	var ranks: Array = o.ranks
	var n_h := mini(32, 64 / ranks.size())   # the patch holds 64 partials in all
	var hs := []
	for n in range(1, n_h + 1):
		hs.append({ratio = float(n), level = pow(float(n), -float(o.slope))})
	var oscs := []
	for r: Array in ranks:
		oscs.append({shape = "partials", partials = hs, semitones = float(r[0]), cents = float(r[1]), level = float(r[2]), drift = 0.0,
			level_jitter_db = 3.0, phase_spread = 1.0, normalize = false})
	# The valve opening: a short knock of noise. The air: a little hiss under the note.
	oscs.append({shape = "noise", level = float(o.get("click", 0.03)), level_env = 3})
	oscs.append({shape = "noise", color = "pink", level = float(o.get("air", 0.008))})
	var p := _new(oscs, {type = "lowpass", cutoff_hz = float(o.cutoff), q = 0.5},
		{stages = [{time_s = float(o.get("catch_s", 0.02)), level = 0.08}, {time_s = float(o.get("attack", 0.04)), level = 1.0}],
			sustain = 1, release_s = float(o.get("release", 0.08))})
	p.filter2 = {type = "bandshelf", cutoff_hz = float(o.formant_hz), q = float(o.get("formant_q", 0.7)), gain_db = float(o.formant_db)}
	p.filter_routing = "series"
	p.env2 = {attack_s = 0.0, decay_s = 0.05, sustain = 0.0, release_s = 0.05, curve = "exp"}
	p.env3 = {attack_s = 0.0, decay_s = 0.008, sustain = 0.0, release_s = 0.01, curve = "exp"}
	p.envelopes = [{attack_s = 0.0, decay_s = 0.06, sustain = 0.0, release_s = 0.05, curve = "exp"}]
	p.lfo1 = {shape = "smooth", rate_hz = 2.5, free = true}
	p.lfo2 = {shape = "sine", rate_hz = 5.5, free = true}
	p.mods = [{source = "velocity", dest = "cutoff", amount = 0.8}, {source = "key", dest = "cutoff", amount = -0.3},
		{source = "env2", dest = "cutoff", amount = -2.5}, {source = "env4", dest = "pitch", amount = -0.12},
		{source = "lfo1", dest = "amp", amount = 0.15},
		{source = "lfo2", via = "mod_wheel", dest = "amp", amount = 0.5}]
	var trem: Array = o.get("trem", [5.0, 0.0])
	if float(trem[1]) > 0.0:
		p.lfos = [{shape = "sine", rate_hz = float(trem[0]), free = true}]
		p.mods.append({source = "lfo3", dest = "amp", amount = float(trem[1])})
	p.drift = {cents = 1.5, rate_hz = 0.3}
	p.velocity_sens = 0.45
	p.polyphony = 12
	p.effects = [_rev(float(o.get("room", 0.12)), 0.5)]
	p.key_levels = o.get("kl", [[36, 0.0], [108, 0.0]])
	p.category = "organ"
	return p


## Electric piano model: an FM body (modulator fading on its own envelope, harder with velocity: the
## bark) and a tine pair pinging at the start and thinning up the keyboard; a Rhodes' preamp drive
## and suitcase autopan, or a DX's bright chorus; an optional bell partial.
static func _epiano(o: Dictionary) -> AKPatch:
	# Velocity is mostly timbre here (measured on the DX7's E.PIANO 1, tools/gm_ref): a soft note is
	# nearly a sine, a hard one barks, the level moves only a few dB. `vel2` puts velocity squared on
	# the modulators' index (a modulator's own level and velocity_sens don't change its FM depth).
	var oscs := [{shape = "sine", level = 0.6, fm_from = 2, fm_index = float(o.body_fm)},
		{shape = "sine", level = 0.0, ratio = 1.0, level_env = 2, velocity_sens = 1.0, drift = 0.0,
			key_scaling = {break_key = 60, left_db_oct = 0.0, right_db_oct = float(o.get("body_key_db", -3.0)), left_curve = "lin", right_curve = "lin"}},
		{shape = "sine", level = 0.3, cents = 3.0, fm_from = 4, fm_index = float(o.tine_fm), velocity_sens = float(o.get("tine_vs", 0.6))},
		{shape = "sine", level = 0.0, ratio = float(o.tine_ratio), level_env = 3, velocity_sens = 1.0, drift = 0.0,
			key_scaling = {break_key = 60, left_db_oct = 0.0, right_db_oct = float(o.get("tine_key_db", -4.5)), left_curve = "lin", right_curve = "lin"}}]
	var bell := float(o.get("bell", 0.0))
	if bell > 0.0:
		oscs.append({shape = "sine", ratio = 4.0, level = bell, level_env = 4, drift = 0.0, velocity_sens = 1.0})
	var p := _new(oscs, {type = "off"} if float(o.warmth_hz) <= 0.0 else {type = "lowpass", cutoff_hz = float(o.warmth_hz), q = 0.6},
		{attack_s = 0.001, decay_s = float(o.decay_s), sustain = 0.06, release_s = 0.35, curve = "exp"})
	p.env2 = {attack_s = 0.0, decay_s = 1.1, sustain = 0.18, release_s = 0.3, curve = "exp"}
	p.env3 = {attack_s = 0.0, decay_s = 0.07, sustain = 0.0, release_s = 0.1, curve = "exp"}
	if bell > 0.0:
		p.envelopes = [{attack_s = 0.0, decay_s = 0.9, sustain = 0.0, release_s = 0.4, curve = "exp"}]
	if o.get("vel2", false):
		# Less index up the keyboard, more down it (key: octaves from C4), so hard notes don't go
		# glassy at the top or dull at the bottom.
		p.mods = [{source = "velocity", via = "velocity", dest = "osc1.fm", amount = float(o.bark) * 2.0},
			{source = "velocity", via = "velocity", dest = "osc3.fm", amount = float(o.get("tine_vel", 0.6))},
			{source = "key", via = "velocity", dest = "osc1.fm", amount = float(o.get("body_key", 0.0))},
			{source = "key", via = "velocity", dest = "osc3.fm", amount = float(o.get("tine_key", 0.0))}]
	else:
		p.mods = [{source = "velocity", dest = "osc1.fm", amount = float(o.bark) * 2.0}, {source = "velocity", dest = "osc3.fm", amount = float(o.get("tine_vel", 0.6))}]
	if float(o.warmth_hz) > 0.0:
		p.mods.append({source = "key", dest = "cutoff", amount = 0.5})
		p.mods.append({source = "velocity", dest = "cutoff", amount = 0.7})
	p.velocity_sens = float(o.get("amp_vs", 0.75))
	p.key_levels = o.get("kl", [[36, 1.5], [60, 0.0], [96, -3.0]])
	p.polyphony = 16
	var fx: Array[Dictionary] = []
	if float(o.get("drive", 0.0)) > 0.0:
		fx.append({type = "saturate", drive_db = 10.0 * float(o.drive), tone_hz = 5000.0, asymmetry = 0.35, mix = 0.45})
	# The suitcase tremolo: autopan at `trem`; the mod wheel adds a level tremolo on top.
	p.lfo2 = {shape = "sine", rate_hz = 4.2, free = true}
	if float(o.get("trem", 0.0)) > 0.0:
		p.mods.append({source = "lfo2", dest = "pan", amount = float(o.trem)})
	p.mods.append({source = "lfo2", via = "mod_wheel", dest = "amp", amount = 0.45})
	if float(o.get("chorus", 0.0)) > 0.0:
		fx.append({type = "chorus", rate_hz = 0.7, depth_ms = 2.8, delay_ms = 8.0, mix = float(o.chorus)})
	fx.append({type = "eq", low_db = 1.0, low_hz = 140.0, mid_db = 1.5, mid_hz = 900.0, mid_q = 0.8})
	fx.append(_rev(0.12, 0.45))
	p.effects = fx
	p.category = "keys"
	return p


## Rhodes (tine) model, measured on jRhodes3d (a 1977 Mark I Stage 73, recorded from the harp; only
## measured, see docs/plans/gm-v2.md). The tine is close to a sine and the pickup's nonlinearity
## makes the bark, so the spectrum is exactly harmonic, with the partials in phase (a saw-like wave,
## one sharp edge a cycle). Additive partials follow the measurements directly: the slope (dB/oct)
## by key at full velocity (about 0 at A0, -13 at D4, -28 at the top) and how much darker a soft
## note is (27 dB/oct in the bass to 20 in the treble), the higher partials dying faster (measured
## about n^1.5). An earlier FM version had the right spectra but a long "ow" on the low notes (its
## high index falling with the note ran each partial through its Bessel nulls) and a busy,
## symmetric wave. A faint inharmonic ping (the tine's second mode, about 6.8x) at the strike.
static func _rhodes(o: Dictionary) -> AKPatch:
	var oscs := [{shape = "partials", partials = 32, rolloff = 0.0, level = 0.5, phase_spread = float(o.get("phase_spread", 0.5)), drift = 0.0,
			decay_s = float(o.get("p_decay", 20.0)), damping = float(o.get("damping", 1.0)),
			level_jitter_db = float(o.get("jitter_db", 2.0)), decay_jitter = 0.15,
			tilt_keys = [[29, -1.0], [45, 0.0], [50, 1.0], [55, 1.5], [62, 2.5], [65, -2.0], [71, 1.0], [76, -5.0],
				[81, -8.0], [86, -15.0], [91, -28.0], [108, -34.0]],
			tilt_velocity = [[29, 16.0], [40, 15.0], [50, 18.0], [55, 34.0], [65, 35.0], [76, 36.0], [86, 32.0], [96, 25.0]]},
		{shape = "sine", level = float(o.get("ping", 0.012)), ratio = 6.8, level_env = 3, velocity_sens = 1.0, drift = 0.0,
			key_scaling = {break_key = 60, left_db_oct = -4.0, right_db_oct = -6.0, left_curve = "lin", right_curve = "lin"}}]
	# The amp envelope carries the note's decay by key; the partials' own decay adds the darkening.
	# The tilt holds the first partials (measured: they rise with velocity, even past the fundamental
	# on hard low notes); above them the recordings fall away steeply (the pickup's terms shrink
	# as powers), so a 24 dB low-pass sits about 3 f0 (soft) to 5 f0 (hard) at C4, 8-10 f0 in the bass.
	var p := _new(oscs, {type = "lowpass", cutoff_hz = float(o.get("lp_hz", 340.0)), q = 0.5, slope_db = 24.0},
		{stages = [{time_s = 0.002, level = 1.0}, {time_s = 0.45, level = 0.7, curve = "power", amount = -1.5},
			{time_s = float(o.get("t60", 26.0)), level = 0.001, curve = "power", amount = -6.9}],
			sustain = 2, release_s = 0.12, time_key = float(o.get("time_key", 1.1)), time_key_center = 62, time_key_stages = [1, 2]})
	# The darkening: the low-pass falls as the note rings, slower down the keyboard (the partials'
	# own decay goes by partial number, not frequency, so it would dull the bass as fast as the top).
	p.env2 = {stages = [{time_s = 0.0, level = 1.0}, {time_s = float(o.get("dark_s", 2.5)), level = 0.0, curve = "power", amount = -4.0}],
		sustain = 1, release_s = 0.3, time_key = 1.0, time_key_center = 62}
	p.env3 = {attack_s = 0.0, decay_s = 0.15, sustain = 0.0, release_s = 0.05, curve = "exp"}
	p.velocity_sens = float(o.get("amp_vs", 0.45))
	p.key_levels = o.get("kl", [[36, 1.5], [60, 0.0], [96, -3.0]])
	p.polyphony = 16
	p.mods = [{source = "key", dest = "cutoff", amount = 0.45},
		{source = "key", via = "key", dest = "cutoff", amount = 0.08}, {source = "velocity", dest = "cutoff", amount = float(o.get("lp_vel", 1.1))},
		{source = "env2", dest = "cutoff", amount = float(o.get("lp_env", 1.1))}]
	var fx: Array[Dictionary] = []
	if float(o.get("drive", 0.0)) > 0.0:
		fx.append({type = "saturate", drive_db = 10.0 * float(o.drive), tone_hz = 5000.0, asymmetry = 0.35, mix = 0.45})
	# The suitcase tremolo: autopan at `trem`; the mod wheel adds a level tremolo on top.
	p.lfo2 = {shape = "sine", rate_hz = 4.2, free = true}
	if float(o.get("trem", 0.0)) > 0.0:
		p.mods.append({source = "lfo2", dest = "pan", amount = float(o.trem)})
	p.mods.append({source = "lfo2", via = "mod_wheel", dest = "amp", amount = 0.45})
	fx.append({type = "eq", low_db = 1.5, low_hz = 140.0, mid_db = 1.0, mid_hz = 900.0, mid_q = 0.8})
	fx.append(_rev(0.12, 0.45))
	p.effects = fx
	p.category = "keys"
	return p


## Synth Bass 1, a Minimoog Model D bass (as the programming guides set one up; no recording measured):
## the lowest oscillator a saw and loudest, two squares an octave up 5 cents either side, all
## drifting a little (the Model D's oscillators were never quite in step), the mixer driven into the
## 24 dB ladder (a warm bump and some grit), cutoff low and emphasis low (more emphasis thins the bass),
## half keyboard tracking, the filter contour opening a couple of octaves and closing in about
## 0.4 s to nothing, the loudness contour full on and holding. Velocity (the Model D had none) opens
## the filter and the level a little; the mod wheel opens the filter.
static func _moog_bass() -> AKPatch:
	var p := _new([{shape = "saw", level = 0.7, drift = 0.8},
			{shape = "square", semitones = 12.0, cents = 5.0, level = 0.18, drift = 0.8},
			{shape = "square", semitones = 12.0, cents = -5.0, level = 0.18, drift = 0.8}],
		{type = "ladder", cutoff_hz = 450.0, resonance = 0.15, drive = 2.2},
		{attack_s = 0.002, decay_s = 1.0, sustain = 0.9, release_s = 0.06})
	p.env2 = {attack_s = 0.006, decay_s = 0.45, sustain = 0.0, release_s = 0.1, curve = "exp"}
	p.mods = [{source = "env2", dest = "cutoff", amount = 2.6}, {source = "env2", via = "velocity", dest = "cutoff", amount = 1.2},
		{source = "key", dest = "cutoff", amount = 0.5}, {source = "mod_wheel", dest = "cutoff", amount = 2.0}]
	p.drift = {cents = 3.0, rate_hz = 0.3}
	p.velocity_sens = 0.35
	p.polyphony = 8
	# The overdriven mixer's bump near 100 Hz and a little console warmth.
	p.effects = [{type = "eq", low_db = 2.5, low_hz = 100.0, mid_db = -1.0, mid_hz = 500.0, mid_q = 0.9},
		{type = "saturate", drive_db = 4.0, tone_hz = 4000.0, asymmetry = 0.15, mix = 0.3}]
	p.category = "bass"
	return p


## Synth Bass 2, an FM bass in the manner of the TX81Z's famous "Lately" bass (its published outline:
## a four-operator stack on algorithm 2, all sines bar one bright operator; our own values, tuned by
## ear and measurement). The carrier at the note; a modulator at the note into it, its index high at
## the strike and falling in a few tenths (the woody, rubbery "dow"); feeding that modulator, a second
## at the note with feedback (grit) and a third at twice the note on a very short envelope (standing in
## for the TX81Z's half-sine wave: the bright click of the attack). Velocity squared deepens the
## modulators (a harder note barks more), the level moves only a little.
static func _fm_bass() -> AKPatch:
	var p := _new([{shape = "sine", level = 0.75, fm_from = 2, fm_index = 1.1},
			{shape = "sine", level = 0.0, ratio = 1.0, level_env = 2, drift = 0.0, fm = [{from = 3, index = 0.9}, {from = 4, index = 1.4}],
				key_scaling = {break_key = 48, left_db_oct = 0.0, right_db_oct = -3.0, left_curve = "lin", right_curve = "lin"}},
			{shape = "sine", level = 0.0, ratio = 1.0, level_env = 4, feedback = 1.2, drift = 0.0},
			{shape = "sine", level = 0.0, ratio = 2.0, level_env = 3, drift = 0.0}],
		{type = "off"},
		{attack_s = 0.001, decay_s = 1.6, sustain = 0.55, release_s = 0.08, curve = "exp"})
	p.env2 = {attack_s = 0.0, decay_s = 0.32, sustain = 0.25, release_s = 0.08, curve = "exp"}
	p.env3 = {attack_s = 0.0, decay_s = 0.05, sustain = 0.0, release_s = 0.05, curve = "exp"}
	p.envelopes = [{attack_s = 0.0, decay_s = 0.18, sustain = 0.15, release_s = 0.08, curve = "exp"}]
	p.mods = [{source = "velocity", via = "velocity", dest = "osc1.fm", amount = 1.6},
		{source = "key", dest = "osc1.fm", amount = -0.35}]
	p.velocity_sens = 0.3
	p.polyphony = 8
	p.effects = [{type = "eq", low_db = 1.5, low_hz = 90.0, mid_db = 1.0, mid_hz = 800.0, mid_q = 0.8}]
	p.category = "bass"
	return p


## String ensemble model: stacked, unison saws with an octave above, high-pass and 24 dB low-pass,
## voices placed apart with slop and drift, delayed vibrato and a hall; `synth` = "solina" (saws
## through a string-machine ensemble) or "pwm" (a swept pulse, Juno-style).
static func _strings(o: Dictionary) -> AKPatch:
	var syn := String(o.get("synth", ""))
	var p: AKPatch
	var cut := float(o.cutoff_hz)
	var amp := {attack_s = float(o.attack_s), decay_s = 0.6, sustain = 0.9, release_s = float(o.release_s)}
	if syn == "solina":
		p = _new([{shape = "saw", level = 0.5}, {shape = "saw", semitones = 12.0, level = float(o.octave) * 0.6, cents = 3.0}],
			{type = "lowpass", cutoff_hz = cut, q = 0.6, slope_db = 24.0}, amp)
		p.filter2 = {type = "highpass", cutoff_hz = 220.0, q = 0.6}
		p.effects = [{type = "ensemble", slow_hz = 0.6, slow_depth = 0.6, fast_hz = 6.0, fast_depth = 0.25, mix = 0.7},
			{type = "eq", low_db = -2.0, low_hz = 150.0, mid_db = 1.5, mid_hz = 2000.0, mid_q = 0.7}, _rev(float(o.reverb), 0.7)]
	elif syn == "pwm":
		p = _new([{shape = "pulse", width = 0.5, level = 0.5}, {shape = "pulse", width = 0.5, semitones = 12.0, level = float(o.octave) * 0.6, cents = -4.0},
			{shape = "square", semitones = -12.0, level = 0.12, drift = 0.0}],
			{type = "lowpass", cutoff_hz = cut, q = 0.8, slope_db = 24.0}, amp)
		p.unison = 2
		p.detune_cents = 9.0
		p.spread = 0.7
		p.filter2 = {type = "highpass", cutoff_hz = 200.0, q = 0.7}
		p.lfo2 = {shape = "triangle", rate_hz = 0.65, free = true}
		p.lfos = [{shape = "triangle", rate_hz = 0.91, free = true}]
		p.mods = [{source = "lfo2", dest = "osc1.width", amount = 0.27}, {source = "lfo3", dest = "osc2.width", amount = 0.25}]
		p.effects = [{type = "chorus", rate_hz = 0.5, depth_ms = 3.5, delay_ms = 10.0, mix = 0.4},
			{type = "chorus", rate_hz = 0.83, depth_ms = 2.5, delay_ms = 7.0, mix = 0.3}, _rev(float(o.reverb), 0.65)]
	_vibrato(p, 5.2, float(o.get("vib", 0.05)), 0.5, 0.15)
	p.mods.append_array([{source = "velocity", dest = "cutoff", amount = 0.8}, {source = "key", dest = "cutoff", amount = 0.3},
		{source = "aftertouch", dest = "cutoff", amount = 1.0}, {source = "mod_wheel", dest = "cutoff", amount = 1.0}])
	p.drift = {cents = 3.0, rate_hz = 0.3}
	p.velocity_sens = 0.5
	p.polyphony = 16
	p.category = "strings"
	return p


## The section's level by key, evening it out (measured on the program itself).
const _SECTION_KL := [[36, 9.7], [40, 7.7], [41, 3.9], [42, 6.8], [48, 4.2], [51, 3.1], [52, -1.3], [53, -3.5], [54, -0.6], [55, 1.6], [59, 0.3], [60, -4.5], [61, -0.3], [63, -0.9], [64, -3.7], [65, -1.5], [66, -1.8], [72, -3.3], [78, -4.8], [84, -6.2], [90, -7.6], [96, -9.0]]


## A string section (48, 49, 44), measured on VSCO-2's violin, viola and cello sections (CC0, measured
## only). Three groups of three players, each group with its own vibrato (rate wandering), tuning, place
## and entry (the second and third 20 and 45 ms behind), their levels breathing: the recordings' harmonics
## are 10-15 cents wide, left and right all but unrelated. A little scratch as they start, the bodies (`body`:
## broad, for many instruments at once; its seed the most even of 600 across the fundamentals that also
## holds up in mono), the sections' 1-4 kHz hold (`hill_db`), a hall.
static func _section(o: Dictionary) -> AKPatch:
	# Three groups of players, each its own vibrato, tuning, place and entry.
	var oscs := []
	var pans := [0.0, -0.45, 0.45]
	var cents := [0.0, -5.0, 4.0]
	for i in 3:
		oscs.append({shape = "saw", level = 0.3, cents = cents[i], pan = pans[i], level_env = [0, 2, 4][i]})
	oscs.append({shape = "noise", color = "pink", level = float(o.get("hair", 0.02))})
	oscs.append({shape = "noise", level = float(o.get("scratch", 0.12)), level_env = 3, velocity_sens = 1.0})
	for d: Dictionary in oscs:
		if int(d.get("level_env", 0)) == 0:
			d.erase("level_env")
	var att := float(o.attack)
	var rel := float(o.release)
	var p := _new(oscs, {type = "lowpass", cutoff_hz = float(o.cutoff), q = 0.6, slope_db = float(o.get("slope", 12.0))},
		{attack_s = att, decay_s = 0.6, sustain = 0.9, release_s = rel})
	p.filter2 = {type = "highpass", cutoff_hz = float(o.get("hp", 110.0)), q = 0.7}
	p.unison = int(o.get("players", 3))
	p.detune_cents = float(o.get("detune", 12.0))
	p.spread = 1.0
	# The second and third groups come in a little behind the first.
	p.env2 = {stages = [{time_s = att * 0.9, level = 1.0}], start = 0.0, delay_s = 0.02, sustain = 1, release_s = rel}
	p.env3 = {attack_s = 0.0, decay_s = 0.07, sustain = 0.0, release_s = 0.05, curve = "exp"}
	p.envelopes = [{stages = [{time_s = att * 1.2, level = 1.0}], start = 0.0, delay_s = 0.045, sustain = 1, release_s = rel}]
	var vib := float(o.get("vib", 0.1))
	p.lfo1 = {shape = "sine", rate_hz = 5.2, delay_s = 0.3, phase = 0.0}
	p.lfo2 = {shape = "smooth", rate_hz = 1.1}
	p.lfos = [{shape = "sine", rate_hz = 5.7, delay_s = 0.45, phase = 0.4}, {shape = "sine", rate_hz = 4.8, delay_s = 0.25, phase = 0.7},
		{shape = "smooth", rate_hz = 0.8}, {shape = "smooth", rate_hz = 1.7}]
	p.mods = [{source = "lfo1", dest = "osc1.pitch", amount = vib}, {source = "lfo3", dest = "osc2.pitch", amount = vib * 1.1}, {source = "lfo4", dest = "osc3.pitch", amount = vib * 0.9},
		{source = "lfo2", dest = "lfo1.rate", amount = 0.2}, {source = "lfo5", dest = "lfo3.rate", amount = 0.2}, {source = "lfo6", dest = "lfo4.rate", amount = 0.2},
		{source = "lfo2", dest = "osc3.level", amount = 0.14}, {source = "lfo5", dest = "osc1.level", amount = 0.14}, {source = "lfo6", dest = "osc2.level", amount = 0.14},
		{source = "lfo1", via = "mod_wheel", dest = "pitch", amount = 0.15},
		{source = "velocity", dest = "cutoff", amount = 0.8}, {source = "key", dest = "cutoff", amount = float(o.get("key_cut", 0.8))},
		{source = "aftertouch", dest = "cutoff", amount = 1.0}, {source = "mod_wheel", dest = "cutoff", amount = 0.6}]
	p.drift = {cents = 7.0, rate_hz = 1.0}
	p.slop = {pitch_cents = 4.0, env_time = 0.15}
	p.velocity_sens = 0.5
	p.polyphony = 16
	p.key_levels = o.get("kl", [])
	p.effects = [{type = "body", low_hz = 130.0, high_hz = 8000.0, modes = 96, q = 14.0, spread_db = 5.0, seed = 377, width = 1.0, mix = 0.8},
		{type = "eq", low_db = float(o.get("low_db", -3.0)), low_hz = 220.0, mid_db = float(o.get("hill_db", 3.0)), mid_hz = 2600.0, mid_q = 0.7, high_db = float(o.get("high_db", -3.0)), high_hz = 7000.0},
		_rev(float(o.get("room", 0.24)), 0.84, 20.0)]
	p.category = "strings"
	return p


## Brass section (61): three pairs of the solo model's players (see _wind), trumpets over trombones as the
## bell's break follows the keyboard, each pair with its own place, tuning, vibrato and entry (the second
## and third 12 and 25 ms behind), a broad body for the different bells, a hall. No free section recording.
static func _brass_section() -> AKPatch:
	var oscs := []
	for g in 3:
		var d := {shape = "pulse", width = [0.04, 0.05, 0.035][g], level = 0.5, cents = [0.0, -6.0, 5.0][g], pan = [0.0, -0.55, 0.55][g]}
		if g > 0:
			d.level_env = [0, 2, 4][g]
		oscs.append(d)
	oscs.append({shape = "noise", color = "pink", level = 0.02})
	oscs.append({shape = "noise", color = "pink", level = 0.25, level_env = 3, velocity_sens = 0.5})
	oscs.append({shape = "pulse", width = 0.04, level = 0.0, filter = "2"})
	var p := _new(oscs, {type = "lowpass", cutoff_hz = 260.0, q = 0.75, slope_db = 24.0},
		{stages = [{time_s = 0.025, level = 0.78, curve = "power", amount = 0.5}, {time_s = 0.2, level = 1.0}], sustain = 1, release_s = 0.14, time_velocity = 0.4})
	p.filter2 = {type = "highpass", cutoff_hz = 130.0, q = 0.7}
	p.unison = 2
	p.detune_cents = 13.0
	p.spread = 0.7
	p.env2 = {stages = [{time_s = 0.035, level = 1.0}], start = 0.0, delay_s = 0.012, sustain = 1, release_s = 0.14}
	p.env3 = {attack_s = 0.003, decay_s = 0.04, sustain = 0.0, release_s = 0.05, curve = "exp"}
	p.envelopes = [{stages = [{time_s = 0.035, level = 1.0}], start = 0.0, delay_s = 0.025, sustain = 1, release_s = 0.14},
		{stages = [{time_s = 0.035, level = 1.0, curve = "power", amount = 0.3}, {time_s = 0.5, level = 0.8}], start = 0.2, sustain = 1, release_s = 0.14, time_velocity = 1.4},
		{stages = [{time_s = 0.07, level = 0.0, curve = "power", amount = -1.0}], start = 1.0, sustain = 0, release_s = 0.05}]
	p.lfo1 = {shape = "sine", rate_hz = 5.4, delay_s = 0.5}
	p.lfos = [{shape = "sine", rate_hz = 5.9, delay_s = 0.6, phase = 0.4}, {shape = "sine", rate_hz = 4.9, delay_s = 0.45, phase = 0.7},
		{shape = "smooth", rate_hz = 1.3}, {shape = "smooth", rate_hz = 8.0}, {shape = "random", rate_hz = 0.02}, {shape = "random", rate_hz = 0.02}]
	p.lfo2 = {shape = "smooth", rate_hz = 0.9}
	p.mods = [{source = "env5", dest = "cutoff", amount = 1.2}, {source = "velocity", dest = "cutoff", amount = 2.2}, {source = "key", dest = "cutoff", amount = 0.35},
		{source = "aftertouch", dest = "cutoff", amount = 1.0}, {source = "mod_wheel", dest = "cutoff", amount = 0.3},
		# Each note its own entries (see _wind): speed, each pair's scoop (lfo7, lfo8: a random value a note), brightness; the breath.
		{source = "random", dest = "env1.time", amount = 0.6}, {source = "random", dest = "env2.time", amount = -0.8}, {source = "lfo7", dest = "cutoff", amount = 0.12},
		{source = "env6", via = "lfo7", dest = "osc1.pitch", amount = 0.7}, {source = "env6", via = "lfo8", dest = "osc2.pitch", amount = 0.9}, {source = "env6", via = "random", dest = "osc3.pitch", amount = 0.8},
		{source = "lfo2", dest = "amp", amount = 0.08}, {source = "lfo2", dest = "cutoff", amount = 0.2}, {source = "lfo5", dest = "osc2.level", amount = 0.05},
		{source = "env6", dest = "osc1.pitch", amount = -0.4}, {source = "env6", dest = "osc2.pitch", amount = -0.7}, {source = "env6", dest = "osc3.pitch", amount = -0.55},
		{source = "lfo1", dest = "osc1.pitch", amount = 0.04}, {source = "lfo3", dest = "osc2.pitch", amount = 0.05}, {source = "lfo4", dest = "osc3.pitch", amount = 0.035},
		{source = "lfo1", via = "mod_wheel", dest = "pitch", amount = 0.15}, {source = "lfo5", dest = "cutoff", amount = 0.1}, {source = "lfo6", dest = "pitch", amount = 0.02},
		{source = "velocity", via = "velocity", via2 = "env5", dest = "osc6.level", amount = 0.08}]
	p.drift = {cents = 5.0, rate_hz = 0.7}
	p.slop = {pitch_cents = 5.0, cutoff_octaves = 0.1, env_time = 0.12, level_db = 0.5}
	p.velocity_sens = 0.6
	p.polyphony = 12
	p.key_levels = [[36, 0.0], [54, 0.0], [88, 6.0]]
	p.effects = [{type = "body", low_hz = 130.0, high_hz = 9000.0, modes = 80, q = 8.0, spread_db = 4.0, seed = 6, width = 1.0, mix = 0.35}, _rev(0.2, 0.75, 15.0)]
	p.category = "brass"
	return p


## Brass model: `section` (stacked saw and pulse, a stages swell with the blat, a scoop, voices
## across the field, a hall), `synth1` (a snappy poly saw stab, filter envelope to sustain, chorus)
## and `synth2` (a slower, darker detuned swell with PWM).
static func _brass(o: Dictionary) -> AKPatch:
	var p: AKPatch
	match String(o.kind):
		"synth1":
			p = _new([{shape = "saw", level = 0.5, stack = 3, stack_cents = 10.0}, {shape = "saw", cents = -8.0, level = 0.35}],
				{type = "ladder", cutoff_hz = 380.0, resonance = 0.22, drive = 1.6},
				{attack_s = 0.012, decay_s = 0.5, sustain = 0.75, release_s = 0.18})
			p.env2 = {attack_s = 0.025, decay_s = 0.45, sustain = 0.35, release_s = 0.2, curve = "exp"}
			p.mods = [{source = "env2", dest = "cutoff", amount = 3.2}, {source = "env2", via = "velocity", dest = "cutoff", amount = 1.0},
				{source = "key", dest = "cutoff", amount = 0.5}, {source = "mod_wheel", dest = "cutoff", amount = 1.2}]
			p.unison = 2
			p.detune_cents = 8.0
			p.spread = 0.6
			p.drift = {cents = 3.0, rate_hz = 0.5}
			p.effects = [{type = "chorus", rate_hz = 0.6, depth_ms = 2.5, mix = 0.25}, {type = "eq", mid_db = 2.0, mid_hz = 1200.0, mid_q = 0.8}, _rev(0.14, 0.6)]
			p.velocity_sens = 0.55
		_:
			p = _new([{shape = "pulse", width = 0.4, level = 0.45}, {shape = "saw", level = 0.4, stack = 2, stack_cents = 16.0}],
				{type = "lowpass", cutoff_hz = 500.0, q = 1.1, slope_db = 24.0},
				{attack_s = 0.12, decay_s = 0.6, sustain = 0.85, release_s = 0.35})
			p.env2 = {attack_s = 0.28, decay_s = 0.8, sustain = 0.45, release_s = 0.4, curve = "exp"}
			p.lfo2 = {shape = "triangle", rate_hz = 0.4, free = true}
			p.mods = [{source = "env2", dest = "cutoff", amount = 2.4}, {source = "velocity", dest = "cutoff", amount = 0.9},
				{source = "key", dest = "cutoff", amount = 0.5}, {source = "lfo2", dest = "osc1.width", amount = 0.15},
				{source = "mod_wheel", dest = "cutoff", amount = 1.2}]
			_vibrato(p, 5.0, 0.0, 0.4, 0.25)
			p.drift = {cents = 5.0, rate_hz = 0.35}
			p.effects = [{type = "ensemble", slow_hz = 0.5, slow_depth = 0.4, fast_hz = 5.0, fast_depth = 0.1, mix = 0.35}, _rev(0.2, 0.7)]
			p.velocity_sens = 0.5
	p.polyphony = 12
	p.category = "brass"
	return p


## The leads' levels up the keyboard (80-87), so a line keeps its loudness.
const LEAD_KEY_LEVELS := [[[36, 1.1], [48, 0.4], [60, 0.0], [72, -0.6], [84, -1.2], [96, -2.8]],
	[[36, 2.3], [48, 1.2], [60, 0.0], [72, -1.3], [84, -2.4], [96, -4.1]],
	[[36, 0.9], [48, 0.7], [60, 0.0], [72, 0.3], [84, -1.5], [96, -3.4]],
	[[36, 0.5], [48, 0.1], [60, 0.0], [72, -0.4], [84, -1.8], [96, -3.4]],
	[[36, 5.9], [48, 2.5], [60, 0.0], [72, -2.4], [84, -3.9], [96, -4.8]],
	[[36, 2.8], [48, 1.4], [60, 0.0], [72, -1.2], [84, -3.8], [96, -2.8]],
	[[36, 2.0], [48, 1.0], [60, 0.0], [72, -1.2], [84, -2.4], [96, -3.2]],
	[[36, 3.7], [48, 1.4], [60, 0.0], [72, -0.4], [84, -1.1], [96, -1.8]]]


## The Minimoog's lead voice (81, 86, 87), measured on a 1970s Model D (Legowelt's pack, measured only): plain saws that
## drift against each other, pushed into the ladder, and the filter doing the talking: open within 10-30 ms, then
## closing over a quarter to three quarters of a second, its resonant peak (10-15 dB) walking down the harmonics to
## about the 5th.
static func _solo(oscs: Array, o: Dictionary) -> AKPatch:
	var p := _new(oscs, {type = "ladder", cutoff_hz = float(o.cutoff), resonance = float(o.get("res", 0.45)), drive = float(o.get("drive", 1.8))},
		{stages = [{time_s = 0.004, level = 1.0}, {time_s = 0.5, level = float(o.get("hold", 0.88))}], start = 0.0, sustain = 1, release_s = float(o.get("release", 0.1))})
	p.env2 = {attack_s = float(o.get("open_s", 0.012)), decay_s = float(o.get("close_s", 0.45)), sustain = float(o.get("sus", 0.22)), release_s = 0.15, curve = "exp"}
	p.lfo2 = {shape = "smooth", rate_hz = 0.7}
	p.lfos = [{shape = "smooth", rate_hz = 1.1}]
	p.mods = [{source = "env2", dest = "cutoff", amount = float(o.get("sweep", 2.6))}, {source = "env2", via = "velocity", dest = "cutoff", amount = 0.9},
		{source = "key", dest = "cutoff", amount = float(o.get("track", 0.65))}, {source = "velocity", dest = "cutoff", amount = 0.3},
		{source = "mod_wheel", dest = "cutoff", amount = 0.6}, {source = "aftertouch", dest = "cutoff", amount = 0.8},
		{source = "random", dest = "cutoff", amount = 0.08}, {source = "lfo2", dest = "cutoff", amount = 0.05}]
	_lead_vibrato(p, float(o.get("vib", 0.1)))
	return p


## A player's vibrato on a lead: late, its rate and depth never quite steady (lfo3), deeper on the wheel.
static func _lead_vibrato(p: AKPatch, depth: float, rate_hz := 5.4, delay_s := 0.4, wheel := 0.3) -> void:
	p.lfo1 = {shape = "sine", rate_hz = rate_hz, delay_s = delay_s}
	p.mods.append_array([{source = "lfo1", dest = "pitch", amount = depth}, {source = "lfo1", via = "lfo3", dest = "pitch", amount = depth * 0.4},
		{source = "lfo3", dest = "lfo1.rate", amount = 0.1}, {source = "lfo1", via = "mod_wheel", dest = "pitch", amount = wheel}])


## Synth leads (80-87): General MIDI's are the solo sounds of the 1970s and 80s. The square after the MT-32's, the
## calliope and the chiff after the D-50's "Living Calliope" and "Breathy Chiffer", the voice after the MT-32's "Funny
## Vox" (synthmania.com's recordings, measured only), saw, fifths and bass + lead on the Minimoog's voice (_solo).
## Poly, as GM files often voice leads in chords.
static func _lead(program: int) -> AKPatch:
	var p: AKPatch
	var fx: Array[Dictionary] = []
	var dr := 0.8
	match program:
		80:   # square: two square waves drifting against each other, hollow (no even harmonics), hardly filtered
			p = _new([{shape = "square", level = 0.5, cents = 3.0, drift = dr, free = true}, {shape = "square", level = 0.25, cents = -3.5, drift = dr, free = true}],
				{type = "ladder", cutoff_hz = 3600.0, resonance = 0.08, drive = 1.1},
				{stages = [{time_s = 0.003, level = 1.0}, {time_s = 0.35, level = 0.82}], start = 0.0, sustain = 1, release_s = 0.1})
			p.env2 = {attack_s = 0.0, decay_s = 0.25, sustain = 0.0, release_s = 0.1, curve = "exp"}
			p.mods = [{source = "env2", dest = "cutoff", amount = 0.9}, {source = "key", dest = "cutoff", amount = 0.6},
				{source = "velocity", dest = "cutoff", amount = 0.8}, {source = "mod_wheel", dest = "cutoff", amount = 0.5}]
			p.lfos = [{shape = "smooth", rate_hz = 1.1}]
			_lead_vibrato(p, 0.08)
			fx = [_dly("1/8", 0.22, 0.1), _rev(0.1, 0.5)]
		81:   # sawtooth: the Model D's three saws, one an octave down
			p = _solo([{shape = "saw", level = 0.5, cents = 4.0, drift = dr, free = true}, {shape = "saw", level = 0.26, cents = -5.0, drift = dr, free = true},
				{shape = "saw", semitones = -12.0, level = 0.2, cents = 1.5, drift = dr, free = true}], {cutoff = 800.0, sus = 0.15, close_s = 0.38, res = 0.62, drive = 1.5})
			fx = [_dly("1/8.", 0.28, 0.13), _rev(0.1, 0.6)]
		82:   # calliope: two almost pure pipes, a third harmonic and little else, 14 cents apart so they beat four times a
			# second; brighter for the first 0.1 s, a little steam as the pipe speaks
			p = _new([{shape = "square", level = 0.5, cents = 7.0, drift = 0.6, free = true, filter = "1"}, {shape = "square", level = 0.24, cents = -7.0, drift = 0.6, free = true, filter = "1"},
				{shape = "noise", color = "white", level = 0.05, level_env = 3, filter = "2"}],
				{type = "lowpass", cutoff_hz = 840.0, q = 0.7, slope_db = 24.0}, {stages = [{time_s = 0.018, level = 1.0}], start = 0.0, sustain = 0, release_s = 0.09})
			p.filter2 = {type = "bandpass", cutoff_hz = 1700.0, q = 1.2}
			p.filter_routing = "parallel"
			p.env2 = {attack_s = 0.0, decay_s = 0.1, sustain = 0.0, release_s = 0.1, curve = "exp"}
			p.env3 = {stages = [{time_s = 0.015, level = 1.0, curve = "power", amount = 1.5}, {time_s = 0.16, level = 0.04, curve = "power", amount = -1.5}], start = 0.0, sustain = 1, release_s = 0.06}
			p.envelopes = [{stages = [{time_s = 0.05, level = 0.0, curve = "power", amount = -1.5}], start = 1.0, sustain = 0, release_s = 0.05}]
			p.lfos = [{shape = "smooth", rate_hz = 1.1}]
			p.mods = [{source = "env2", dest = "cutoff", amount = 1.2}, {source = "key", dest = "cutoff", amount = 1.0}, {source = "key", dest = "cutoff2", amount = 1.0},
				{source = "velocity", dest = "cutoff", amount = 0.3}, {source = "mod_wheel", dest = "cutoff", amount = 0.6}, {source = "env4", dest = "pitch", amount = -0.2},
				{source = "random", dest = "osc3.level", amount = 0.02}]
			_lead_vibrato(p, 0.05, 5.8)
			fx = [{type = "chorus", rate_hz = 0.5, depth_ms = 2.5, mix = 0.2}, _rev(0.16, 0.65)]
		83:   # chiff: breath and an octave for the first 50 ms, the pitch sliding up into the note, then a soft round saw
			p = _new([{shape = "saw", level = 0.45, cents = 3.0, drift = dr, free = true, filter = "1"}, {shape = "saw", level = 0.22, cents = -4.0, drift = dr, free = true, filter = "1"},
				{shape = "sine", semitones = 12.0, level = 0.4, level_env = 3, filter = "none"},
				{shape = "noise", color = "white", level = 0.3, level_env = 3, filter = "2"}],
				{type = "lowpass", cutoff_hz = 900.0, q = 0.5, slope_db = 24.0},
				{stages = [{time_s = 0.025, level = 0.9}, {time_s = 0.1, level = 1.0}, {time_s = 0.6, level = 0.85}], start = 0.0, sustain = 2, release_s = 0.14})
			p.filter2 = {type = "bandpass", cutoff_hz = 1300.0, q = 0.8}
			p.filter_routing = "parallel"
			p.env3 = {stages = [{time_s = 0.012, level = 1.0, curve = "power", amount = 1.0}, {time_s = 0.02, level = 0.8}, {time_s = 0.09, level = 0.0, curve = "power", amount = -1.5}], start = 0.0, sustain = -1}
			p.envelopes = [{stages = [{time_s = 0.07, level = 0.0, curve = "power", amount = -1.0}], start = 1.0, sustain = 0, release_s = 0.05}]
			p.lfos = [{shape = "smooth", rate_hz = 1.1}]
			p.mods = [{source = "env4", dest = "pitch", amount = -0.5}, {source = "env4", dest = "cutoff", amount = 0.8}, {source = "key", dest = "cutoff", amount = 0.9}, {source = "key", dest = "cutoff2", amount = 0.6},
				{source = "velocity", dest = "cutoff", amount = 0.6}, {source = "velocity", dest = "osc4.level", amount = 0.1}, {source = "random", dest = "osc4.level", amount = 0.06},
				{source = "mod_wheel", dest = "cutoff", amount = 0.6}]
			_lead_vibrato(p, 0.1, 5.0, 0.3)
			fx = [{type = "chorus", rate_hz = 0.45, depth_ms = 2.5, mix = 0.2}, _dly("1/8.", 0.28, 0.12), _rev(0.14, 0.6)]
		84:   # charang: a plucked, overdriven lead: a saw and a narrow pulse (the Model D's, a sixth wide) struck by a pick,
			# the filter falling as a string's highs do, through an amplifier
			p = _new([{shape = "saw", level = 0.45, cents = 3.0, drift = dr, free = true}, {shape = "pulse", width = 0.17, level = 0.2, cents = -4.0, drift = dr, free = true},
				{shape = "noise", color = "white", level = 0.3, level_env = 3}],
				{type = "ladder", cutoff_hz = 900.0, resonance = 0.25, drive = 1.6},
				{stages = [{time_s = 0.002, level = 1.0}, {time_s = 0.18, level = 0.72, curve = "power", amount = -1.5}, {time_s = 5.0, level = 0.25}], start = 0.0, sustain = 2, release_s = 0.08})
			p.env2 = {attack_s = 0.0, decay_s = 0.3, sustain = 0.3, release_s = 0.2, curve = "exp"}
			p.env3 = {attack_s = 0.0, decay_s = 0.012, sustain = 0.0, release_s = 0.02, curve = "exp"}
			p.lfos = [{shape = "smooth", rate_hz = 1.1}]
			p.mods = [{source = "env2", dest = "cutoff", amount = 2.8}, {source = "env2", via = "velocity", dest = "cutoff", amount = 0.8}, {source = "key", dest = "cutoff", amount = 0.5},
				{source = "env3", dest = "pitch", amount = 0.4}, {source = "random", dest = "osc2.width", amount = 0.04}, {source = "mod_wheel", dest = "cutoff", amount = 0.6}]
			_lead_vibrato(p, 0.06, 5.6, 0.5)
			fx = [{type = "waveshaper", curve = "soft", drive_db = 14.0, pre_hp_hz = 150.0, post_lp_hz = 5200.0, output_db = -12.0, mix = 1.0},
				{type = "eq", low_db = -2.0, low_hz = 120.0, mid_db = 4.0, mid_hz = 1500.0, mid_q = 0.8}, _dly("1/8.", 0.25, 0.1), _rev(0.1, 0.5)]
		85:   # voice: a saw sung through a throat that stays put as the notes move (1.3 and 2.7 kHz), scooped into, its
			# vibrato there from the start
			p = _new([{shape = "saw", level = 0.45, cents = 4.0, drift = dr, free = true}, {shape = "saw", level = 0.2, cents = -4.0, drift = dr, free = true},
				{shape = "noise", color = "pink", level = 0.03, level_env = 3}],
				{type = "lowpass", cutoff_hz = 2900.0, q = 0.7, slope_db = 24.0}, {stages = [{time_s = 0.06, level = 0.85}, {time_s = 0.3, level = 1.0}], start = 0.0, sustain = 1, release_s = 0.16})
			p.env3 = {stages = [{time_s = 0.05, level = 1.0}, {time_s = 0.2, level = 0.1}], start = 0.0, sustain = 1, release_s = 0.1}
			p.envelopes = [{stages = [{time_s = 0.14, level = 0.0, curve = "power", amount = -1.0}], start = 1.0, sustain = 0, release_s = 0.05}]
			p.lfo2 = {shape = "smooth", rate_hz = 0.9}
			p.lfos = [{shape = "smooth", rate_hz = 1.1}]
			p.mods = [{source = "env4", dest = "pitch", amount = -0.45}, {source = "env4", via = "random", dest = "pitch", amount = -0.4}, {source = "env4", dest = "cutoff", amount = -0.5}, {source = "velocity", dest = "cutoff", amount = 0.5},
				{source = "lfo2", dest = "amp", amount = 0.05}, {source = "lfo2", dest = "cutoff", amount = 0.08}, {source = "lfo1", dest = "amp", amount = 0.05}, {source = "mod_wheel", dest = "cutoff", amount = 0.4}]
			_lead_vibrato(p, 0.11, 5.2, 0.1)
			fx = [{type = "eq", mid_db = 9.0, mid_hz = 1250.0, mid_q = 1.6}, {type = "eq", mid_db = -6.0, mid_hz = 1800.0, mid_q = 4.0}, {type = "eq", mid_db = 9.0, mid_hz = 2550.0, mid_q = 1.8},
				{type = "chorus", rate_hz = 0.4, depth_ms = 3.0, mix = 0.2}, _rev(0.2, 0.75, 20.0)]
		86:   # fifths: the same saws, the second a fifth up
			p = _solo([{shape = "saw", level = 0.48, cents = 3.0, drift = dr, free = true}, {shape = "saw", semitones = 7.0, level = 0.4, cents = -2.0, drift = dr, free = true},
				{shape = "saw", level = 0.2, cents = -6.0, drift = dr, free = true}], {cutoff = 950.0, sus = 0.16, close_s = 0.35, res = 0.55, drive = 1.5})
			fx = [_dly("1/8.", 0.28, 0.12), _rev(0.12, 0.6)]
		87:   # bass + lead: the bass two octaves deep under the lead, a lower filter and a harder blip
			p = _solo([{shape = "saw", level = 0.42, cents = 4.0, drift = dr, free = true}, {shape = "saw", semitones = -12.0, level = 0.5, cents = -2.0, drift = dr, free = true},
				{shape = "square", semitones = -12.0, level = 0.2, cents = 3.0, drift = dr, free = true}], {cutoff = 620.0, sweep = 3.0, close_s = 0.32, sus = 0.25, res = 0.35, drive = 2.2, track = 0.55, vib = 0.04})
			fx = [{type = "eq", low_db = 2.0, low_hz = 110.0}, {type = "saturate", drive_db = 5.0, tone_hz = 5000.0, asymmetry = 0.15, mix = 0.3}, _dly("1/8", 0.2, 0.08), _rev(0.08, 0.5)]
	p.drift = {cents = 2.5, rate_hz = 0.4}
	p.slop = {pitch_cents = 2.0, env_time = 0.06, level_db = 0.4, cutoff_octaves = 0.04}
	p.velocity_sens = 0.5
	p.polyphony = 8
	p.effects = fx
	p.key_levels = LEAD_KEY_LEVELS[program - 80]
	p.category = "lead"
	return p


## The pads' levels up the keyboard (88-95), so a chord stays even.
const PAD_KEY_LEVELS := [[[36, 1.7], [48, -0.2], [60, 0.0], [72, 0.2], [84, 0.6], [96, -1.9]],
	[[36, 3.0], [48, 1.4], [60, 0.0], [72, -0.1], [84, -0.2], [96, -2.1]],
	[[36, -0.7], [48, -0.2], [60, 0.0], [72, -0.2], [84, -1.5], [96, -3.0]],
	[[36, 3.3], [48, 1.0], [60, 0.0], [66, -3.7], [72, -1.9], [78, -8.2], [84, -5.5], [90, -9.4], [96, -7.3]],
	[[36, 0.9], [48, 0.3], [60, 0.0], [72, 0.6], [84, -0.7], [96, -2.8]],
	[[36, -0.3], [48, 0.2], [60, 0.0], [72, -1.2], [84, -1.7], [96, -2.6]],
	[[36, 0.5], [48, 1.0], [60, 0.0], [72, 1.4], [84, -0.4], [96, -0.9]],
	[[36, 0.7], [48, 1.4], [60, 0.0], [72, -0.8], [84, -2.3], [96, -4.1]]]


## Synth pads (88-95): Roland's own names and sounds, so measured on recordings of the D-50 (Fantasia, Stereo Polysynth,
## Choir, Glass Voices, Future Pad, Spacious Sweep), the MT-32, Juno-106 and JD-800 (synthmania.com's, measured only).
## What they share: two oscillators a few cents apart that never start in step (`free`), so the beating is slow and
## different every time; most of the energy in the first few harmonics; and something that happens over seconds.
static func _pad(program: int) -> AKPatch:
	var p: AKPatch
	var fx: Array[Dictionary] = []
	var dr := 0.8
	match program:
		88:   # new age: a struck bell (a bar's: its second voice at 5.35 times the note) over a dark pad that is there at once and
			# then swells, its two pulses beating slowly against each other
			p = _new([{shape = "pulse", width = 0.42, level = 0.45, cents = 3.5, drift = dr, free = true, level_env = 4, pan = -0.5}, {shape = "saw", level = 0.4, cents = -3.5, drift = dr, free = true, level_env = 4, pan = 0.5},
				{shape = "partials", partials = [{ratio = 1.0, level = 1.0, decay_s = 1.3}, {ratio = 2.0, level = 0.28, decay_s = 0.9}, {ratio = 3.01, level = 0.14, decay_s = 0.5},
					{ratio = 5.35, level = 0.5, decay_s = 0.55}, {ratio = 14.3, level = 0.12, decay_s = 0.1}], normalize = false, level = 0.32, filter = "none", velocity_sens = 0.6}],
				{type = "lowpass", cutoff_hz = 1000.0, q = 0.6, slope_db = 24.0}, {attack_s = 0.003, decay_s = 1.0, sustain = 1.0, release_s = 1.1})
			p.envelopes = [{stages = [{time_s = 0.03, level = 0.45}, {time_s = 1.3, level = 1.0}], start = 0.0, sustain = 1, release_s = 1.1}]
			p.lfo2 = {shape = "smooth", rate_hz = 0.25}
			p.mods = [{source = "lfo2", dest = "cutoff", amount = 0.25}, {source = "key", dest = "cutoff", amount = 0.75}, {source = "velocity", dest = "cutoff", amount = 0.4},
				{source = "mod_wheel", dest = "cutoff", amount = 1.2}]
			fx = [{type = "chorus", rate_hz = 0.35, depth_ms = 3.0, mix = 0.35}, _dly("1/4.", 0.3, 0.1), _rev(0.34, 0.88, 25.0)]
		89:   # warm: three saws wandering a few cents apart, dark, the filter opening as the sound swells
			p = _new([{shape = "saw", level = 0.42, cents = 5.0, drift = dr, free = true, pan = -0.8}, {shape = "saw", level = 0.42, cents = -5.0, drift = dr, free = true, pan = 0.8},
				{shape = "pulse", width = 0.4, semitones = -12.0, level = 0.2, drift = dr, free = true}],
				{type = "lowpass", cutoff_hz = 1000.0, q = 0.55, slope_db = 24.0}, {stages = [{time_s = 0.5, level = 1.0, curve = "power", amount = -1.0}], start = 0.0, sustain = 0, release_s = 1.0})
			p.env2 = {attack_s = 1.1, decay_s = 2.5, sustain = 0.65, release_s = 1.0}
			p.lfo2 = {shape = "smooth", rate_hz = 0.3}
			p.mods = [{source = "env2", dest = "cutoff", amount = 1.1}, {source = "key", dest = "cutoff", amount = 0.55}, {source = "velocity", dest = "cutoff", amount = 0.5},
				{source = "lfo2", dest = "cutoff", amount = 0.2}, {source = "mod_wheel", dest = "cutoff", amount = 1.3}]
			fx = [{type = "ensemble", slow_hz = 0.5, slow_depth = 0.45, fast_hz = 5.5, fast_depth = 0.1, mix = 0.4}, _rev(0.26, 0.82, 25.0)]
		90:   # polysynth: a saw and a pulse, played in at once; the filter falls through each note as a hand stab's does
			p = _new([{shape = "saw", level = 0.45, cents = 5.0, drift = dr, free = true, pan = -0.7}, {shape = "pulse", width = 0.35, level = 0.4, cents = -5.0, drift = dr, free = true, pan = 0.7},
				{shape = "saw", semitones = -12.0, level = 0.14, drift = dr, free = true}],
				{type = "ladder", cutoff_hz = 800.0, resonance = 0.2, drive = 1.2}, {attack_s = 0.012, decay_s = 1.2, sustain = 0.75, release_s = 0.35})
			p.env2 = {attack_s = 0.015, decay_s = 0.9, sustain = 0.3, release_s = 0.4, curve = "exp"}
			p.lfo2 = {shape = "smooth", rate_hz = 0.5}
			p.mods = [{source = "env2", dest = "cutoff", amount = 3.0}, {source = "env2", via = "velocity", dest = "cutoff", amount = 0.8}, {source = "key", dest = "cutoff", amount = 0.5},
				{source = "random", dest = "cutoff", amount = 0.1}, {source = "lfo2", dest = "osc2.width", amount = 0.08}, {source = "mod_wheel", dest = "cutoff", amount = 1.0}]
			fx = [{type = "chorus", rate_hz = 0.5, depth_ms = 3.0, mix = 0.4}, _rev(0.18, 0.7)]
		91:   # choir: the D-50's and MT-32's singers rather than people: a round "ah", nothing above 2 kHz, each note's two
			# voices drifting
			p = _new([{shape = "saw", level = 0.42, cents = 6.0, drift = 1.2, free = true, pan = -0.8}, {shape = "saw", level = 0.42, cents = -6.0, drift = 1.2, free = true, pan = 0.8},
				{shape = "triangle", level = 0.3, drift = 1.0, free = true, filter = "2"}],
				{type = "formant", vowel = 0.12, formant_set = "alto", formant_shift = 2.0, formant_q = 0.8},
				{stages = [{time_s = 0.22, level = 1.0, curve = "power", amount = -1.0}], start = 0.0, sustain = 0, release_s = 0.7})
			p.filter2 = {type = "lowpass", cutoff_hz = 2300.0, q = 0.7, slope_db = 24.0}
			p.lfo2 = {shape = "smooth", rate_hz = 0.4}
			p.lfos = [{shape = "smooth", rate_hz = 1.1}]
			p.mods = [{source = "lfo2", dest = "vowel", amount = 0.08}, {source = "key", dest = "cutoff2", amount = 0.3}, {source = "velocity", dest = "cutoff2", amount = 0.4},
				{source = "mod_wheel", dest = "vowel", amount = 0.5}]
			_lead_vibrato(p, 0.05, 5.0, 0.5, 0.15)
			fx = [{type = "eq", mid_db = 8.0, mid_hz = 1300.0, mid_q = 0.8}, {type = "ensemble", slow_hz = 0.4, slow_depth = 0.45, fast_hz = 5.0, fast_depth = 0.1, mix = 0.35}, _rev(0.34, 0.88, 30.0)]
		92:   # bowed: a wet finger on glass: almost pure tones swelling in, a glassy ring as each one catches, a slow pulse as the
			# finger goes round
			p = _new([{shape = "sine", level = 0.45, cents = 2.0, drift = 1.0, free = true, pan = -0.5}, {shape = "sine", level = 0.35, cents = -3.0, drift = 1.0, free = true, pan = 0.5},
				{shape = "partials", partials = [{ratio = 2.0, level = 0.5}, {ratio = 3.0, level = 0.28}, {ratio = 4.0, level = 0.12}, {ratio = 5.0, level = 0.1}, {ratio = 6.0, level = 0.08}, {ratio = 7.0, level = 0.04}, {ratio = 8.0, level = 0.05}], normalize = false, level = 0.95, cents = 1.0, drift = 1.0, level_env = 4},
				{shape = "partials", partials = [{ratio = 8.04, level = 0.6, decay_s = 0.5}, {ratio = 14.1, level = 0.25, decay_s = 0.25}], normalize = false, level = 0.09, velocity_sens = 0.6},
				{shape = "noise", color = "pink", level = 0.014, level_env = 4}],
				{type = "lowpass", cutoff_hz = 6000.0, q = 0.6}, {stages = [{time_s = 0.45, level = 1.0, curve = "power", amount = -0.5}], start = 0.0, sustain = 0, release_s = 1.0})
			p.envelopes = [{stages = [{time_s = 0.9, level = 1.0}, {time_s = 2.0, level = 0.6}], start = 0.0, sustain = 1, release_s = 0.8}]
			p.lfo2 = {shape = "sine", rate_hz = 0.8}
			p.lfos = [{shape = "smooth", rate_hz = 0.9}]
			p.mods = [{source = "lfo2", dest = "amp", amount = 0.1}, {source = "lfo2", dest = "osc3.level", amount = 0.07}, {source = "lfo3", dest = "lfo2.rate", amount = 0.3}, {source = "lfo3", dest = "osc3.level", amount = 0.08},
				{source = "random", dest = "lfo2.rate", amount = 0.3}, {source = "mod_wheel", dest = "osc3.level", amount = 0.35}]
			fx = [{type = "chorus", rate_hz = 0.25, depth_ms = 3.0, mix = 0.3}, _rev(0.36, 0.9, 30.0)]
		93:   # metallic: a struck sheet of metal's close, unrelated partials shimmering over a soft pad
			p = _new([{shape = "saw", level = 0.36, cents = 4.0, drift = dr, free = true, level_env = 4}, {shape = "pulse", width = 0.35, level = 0.3, cents = -4.0, drift = dr, free = true, level_env = 4},
				{shape = "partials", partials = [{ratio = 2.0, level = 0.5}, {ratio = 3.01, level = 0.55}, {ratio = 4.17, level = 0.45}, {ratio = 5.43, level = 0.4}, {ratio = 6.79, level = 0.25}, {ratio = 8.21, level = 0.2}], normalize = false, phase_spread = 1.0, level = 0.6, cents = 4.0, drift = 1.5, free = true, level_env = 5, filter = "none", pan = -0.6},
				{shape = "partials", partials = [{ratio = 2.0, level = 0.5}, {ratio = 3.01, level = 0.55}, {ratio = 4.17, level = 0.45}, {ratio = 5.43, level = 0.4}, {ratio = 6.79, level = 0.25}, {ratio = 8.21, level = 0.2}], normalize = false, phase_spread = 1.0, level = 0.6, cents = -4.0, drift = 1.5, free = true, level_env = 5, filter = "none", pan = 0.6},
				{shape = "noise", color = "white", level = 0.05, level_env = 3, filter = "none"}],
				{type = "lowpass", cutoff_hz = 900.0, q = 0.6, slope_db = 24.0}, {attack_s = 0.006, decay_s = 1.0, sustain = 1.0, release_s = 1.1})
			p.env3 = {stages = [{time_s = 0.008, level = 1.0}, {time_s = 0.15, level = 0.0, curve = "power", amount = -2.0}], start = 0.0, sustain = -1}
			p.envelopes = [{stages = [{time_s = 0.12, level = 0.6}, {time_s = 0.8, level = 1.0}], start = 0.0, sustain = 1, release_s = 1.0},
				{stages = [{time_s = 0.02, level = 1.0}, {time_s = 1.8, level = 0.3, curve = "power", amount = -1.0}], start = 0.0, sustain = 1, release_s = 1.1}]
			p.lfo2 = {shape = "smooth", rate_hz = 0.4}
			p.mods = [{source = "key", dest = "cutoff", amount = 0.7}, {source = "velocity", dest = "cutoff", amount = 0.5}, {source = "lfo2", dest = "osc3.level", amount = 0.05}, {source = "lfo2", dest = "osc4.level", amount = -0.05},
				{source = "mod_wheel", dest = "osc3.level", amount = 0.25}, {source = "mod_wheel", dest = "osc4.level", amount = 0.25}]
			fx = [{type = "chorus", rate_hz = 0.3, depth_ms = 3.0, mix = 0.3}, _rev(0.34, 0.88, 25.0)]
		94:   # halo: a far-off "oo" with breath sung through it, swelling and thinning
			p = _new([{shape = "saw", level = 0.4, cents = 6.0, drift = 1.2, free = true, filter = "1", pan = -0.5}, {shape = "saw", level = 0.4, cents = -6.0, drift = 1.2, free = true, filter = "1", pan = 0.5},
				{shape = "sine", semitones = 12.0, level = 0.14, drift = 1.0, free = true, filter = "1"}, {shape = "noise", color = "white", level = 0.08, level_env = 4, filter = "2"}],
				{type = "lowpass", cutoff_hz = 1700.0, q = 0.6, slope_db = 24.0}, {stages = [{time_s = 0.7, level = 1.0, curve = "power", amount = -0.7}], start = 0.0, sustain = 0, release_s = 1.5})
			p.filter2 = {type = "bandpass", cutoff_hz = 1500.0, q = 1.6}
			p.filter_routing = "parallel"
			p.envelopes = [{stages = [{time_s = 0.6, level = 1.0}, {time_s = 2.5, level = 0.45}], start = 0.0, sustain = 1, release_s = 1.0}]
			p.lfo2 = {shape = "smooth", rate_hz = 0.25}
			p.lfos = [{shape = "smooth", rate_hz = 0.5}]
			p.mods = [{source = "key", dest = "cutoff", amount = 0.6}, {source = "lfo2", dest = "cutoff", amount = 0.3}, {source = "lfo3", dest = "cutoff2", amount = 0.35}, {source = "lfo3", dest = "osc4.level", amount = 0.025},
				{source = "velocity", dest = "cutoff", amount = 0.4}, {source = "mod_wheel", dest = "cutoff", amount = 1.2}]
			fx = [{type = "pitch", semitones = 12.0, window_ms = 80.0, mix = 0.08}, {type = "chorus", rate_hz = 0.3, depth_ms = 4.0, mix = 0.35}, _rev(0.42, 0.93, 40.0)]
		95:   # sweep: the D-50's "Spacious Sweep": a resonant filter falling from 5 kHz to the fundamental over four or five
			# seconds, then rising again under a held chord
			p = _new([{shape = "saw", level = 0.36, cents = 6.0, drift = dr, free = true, pan = -0.7}, {shape = "saw", level = 0.36, cents = -6.0, drift = dr, free = true, pan = 0.7},
				{shape = "triangle", level = 0.35, drift = dr, free = true, filter = "none"}, {shape = "noise", color = "pink", level = 0.035}],
				{type = "lowpass", cutoff_hz = 260.0, q = 2.2, slope_db = 24.0}, {stages = [{time_s = 0.06, level = 1.0}], start = 0.0, sustain = 0, release_s = 1.0})
			p.env2 = {stages = [{time_s = 0.04, level = 1.0}, {time_s = 4.5, level = 0.0}, {time_s = 6.0, level = 0.75}, {time_s = 7.0, level = 0.2}], start = 0.8, sustain = 3, release_s = 2.0}
			p.lfo2 = {shape = "smooth", rate_hz = 0.4}
			p.mods = [{source = "env2", dest = "cutoff", amount = 5.1}, {source = "key", dest = "cutoff", amount = 0.4}, {source = "lfo2", dest = "cutoff", amount = 0.15}, {source = "random", dest = "cutoff", amount = 0.12},
				{source = "mod_wheel", dest = "q", amount = 1.0}]
			fx = [{type = "chorus", rate_hz = 0.4, depth_ms = 3.5, mix = 0.4}, _rev(0.28, 0.85, 25.0)]
	p.drift = {cents = 2.5, rate_hz = 0.35}
	p.slop = {pitch_cents = 2.0, env_time = 0.08, level_db = 0.5, cutoff_octaves = 0.05}
	p.velocity_sens = 0.35
	p.polyphony = 16
	p.effects = fx
	p.key_levels = PAD_KEY_LEVELS[program - 88]
	p.category = "pad"
	return p


## The effects' levels up the keyboard (96-103), so a chord stays even.
const FX_KEY_LEVELS := [[[36, 2.4], [48, 0.7], [60, 0.0], [72, 1.8], [84, -0.4], [96, -2.0]],
	[[36, 0.9], [48, 1.4], [60, 0.0], [72, 0.5], [84, -0.6], [96, -2.0]],
	[[36, 3.6], [48, 1.7], [60, 0.0], [72, -0.9], [84, -1.9], [96, -2.7]],
	[[36, -0.9], [48, 0.3], [60, 0.0], [72, 1.0], [84, 0.7], [96, -1.7]],
	[[36, 3.1], [48, 1.7], [60, 0.0], [72, -0.7], [84, -2.1], [96, -3.7]],
	[[36, 5.4], [48, 1.9], [60, 0.0], [72, -2.2], [84, 1.3], [96, -0.7]],
	[[36, 2.1], [48, 1.0], [60, 0.0], [72, -0.3], [84, 0.2], [96, -2.0]],
	[[36, -0.3], [48, -0.3], [60, 0.0], [72, -2.0], [84, -3.4], [96, -7.0]]]


## Synth effects model: 96-103, textures as much as notes. Rain, soundtrack, atmosphere and echoes after the MT-32's and
## D-50's sounds of those names ("Ice Rain", "Soundtrack", "Atmosphere", "Echo Bell" and "Echo Pan"), crystal guided by the
## MT-32's "Warm Bell" (synthmania.com's recordings, measured only); brightness, goblins and sci-fi had none to go by.
static func _fx(program: int) -> AKPatch:
	var p: AKPatch
	var fx: Array[Dictionary] = []
	var dr := 0.8
	match program:
		96:   # rain: the MT-32's "Ice Rain": a softly struck string over icy ticks falling about eight a second under a chord, each note with its
			# own share of the shower, high and glassy
			p = _new([{shape = "partials", partials = [{ratio = 1.0, level = 1.0, decay_s = 1.6}, {ratio = 2.0, level = 0.55, decay_s = 1.1}, {ratio = 3.0, level = 0.4, decay_s = 0.8}, {ratio = 4.0, level = 0.16, decay_s = 0.5}, {ratio = 5.0, level = 0.1, decay_s = 0.4}], normalize = false, level = 0.4, filter = "none", velocity_sens = 0.4},
				{shape = "triangle", level = 0.26, cents = 5.0, drift = dr, free = true, filter = "1"}, {shape = "saw", level = 0.16, cents = -5.0, drift = dr, free = true, filter = "1"},
				{shape = "grains", source = "noise", density = 2.6, grain_ms = 70.0, jitter = 0.35, pan_spread = 0.9, envelope = "perc", level = 0.34, filter = "2", level_env = 4},
				{shape = "grains", source = "sine", fixed_hz = 1780.0, density = 2.6, grain_ms = 170.0, jitter = 0.35, spray = 3.5, pan_spread = 0.8, envelope = "perc", level = 0.16, filter = "none", level_env = 4},
				{shape = "grains", source = "sine", fixed_hz = 9800.0, density = 1.8, grain_ms = 70.0, jitter = 0.6, spray = 4.0, pan_spread = 1.0, envelope = "perc", level = 0.07, filter = "none", level_env = 4}],
				{type = "lowpass", cutoff_hz = 900.0, q = 0.6, slope_db = 24.0}, {attack_s = 0.004, decay_s = 1.0, sustain = 1.0, release_s = 1.2})
			p.filter2 = {type = "bandpass", cutoff_hz = 9500.0, q = 1.2}
			p.filter_routing = "parallel"
			p.envelopes = [{stages = [{time_s = 0.25, level = 1.0}, {time_s = 5.0, level = 0.6}], start = 0.3, sustain = 1, release_s = 0.9}]
			p.lfo2 = {shape = "smooth", rate_hz = 0.3}
			p.mods = [{source = "key", dest = "cutoff", amount = 0.6}, {source = "lfo2", dest = "cutoff2", amount = 0.25}, {source = "lfo2", dest = "osc5.pitch", amount = 3.0}, {source = "velocity", dest = "cutoff", amount = 0.5},
				{source = "mod_wheel", dest = "osc4.level", amount = 0.35}, {source = "mod_wheel", dest = "osc5.level", amount = 0.15}]
			fx = [{type = "chorus", rate_hz = 0.3, depth_ms = 3.0, mix = 0.25}, _dly("1/8.", 0.25, 0.1), _rev(0.32, 0.85, 20.0)]
		97:   # soundtrack: the D-50's: every key sounds its fifth too; brightest as it arrives after half a second, then settling
			p = _new([{shape = "pulse", width = 0.4, level = 0.38, cents = 5.0, drift = dr, free = true, pan = -0.6}, {shape = "saw", level = 0.3, cents = -5.0, drift = dr, free = true, pan = 0.6},
				{shape = "pulse", width = 0.35, semitones = 7.0, level = 0.34, cents = 3.0, drift = dr, free = true, pan = 0.4}, {shape = "saw", semitones = 7.0, level = 0.2, cents = -6.0, drift = dr, free = true, pan = -0.4}],
				{type = "lowpass", cutoff_hz = 1700.0, q = 0.7, slope_db = 24.0}, {stages = [{time_s = 0.5, level = 1.0, curve = "power", amount = 0.5}, {time_s = 1.2, level = 0.85}], start = 0.0, sustain = 1, release_s = 1.0})
			p.env2 = {stages = [{time_s = 0.5, level = 1.0}, {time_s = 1.4, level = 0.45, curve = "power", amount = -1.0}], start = 0.4, sustain = 1, release_s = 1.0}
			p.lfo2 = {shape = "smooth", rate_hz = 0.4}
			p.lfos = [{shape = "sine", rate_hz = 0.6}]
			p.mods = [{source = "env2", dest = "cutoff", amount = 2.2}, {source = "key", dest = "cutoff", amount = 0.5}, {source = "velocity", dest = "cutoff", amount = 0.5}, {source = "lfo2", dest = "cutoff", amount = 0.2},
				{source = "lfo3", dest = "osc1.width", amount = 0.08}, {source = "lfo3", dest = "osc3.width", amount = -0.08}, {source = "random", dest = "lfo3.rate", amount = 0.3}, {source = "mod_wheel", dest = "cutoff", amount = 1.3}]
			fx = [{type = "chorus", rate_hz = 0.35, depth_ms = 3.0, mix = 0.3}, _dly("1/4.", 0.3, 0.1), _rev(0.36, 0.9, 30.0)]
		98:   # crystal: struck glass: the note, its third, sixth and twelfth harmonics in pairs a few cents apart so they shimmer, a
			# spark at the very top, and a faint glow left behind
			p = _new([{shape = "partials", partials = [{ratio = 1.0, level = 1.0, decay_s = 1.8}, {ratio = 2.0, level = 0.3, decay_s = 1.2}, {ratio = 3.0, level = 0.5, decay_s = 1.1}, {ratio = 6.0, level = 0.24, decay_s = 0.8}, {ratio = 8.0, level = 0.12, decay_s = 0.4}, {ratio = 12.0, level = 0.12, decay_s = 0.45}, {ratio = 24.0, level = 0.12, decay_s = 0.18}], normalize = false, level = 0.4, cents = 4.0, pan = -0.6, velocity_sens = 0.3},
				{shape = "partials", partials = [{ratio = 1.0, level = 0.7, decay_s = 1.5}, {ratio = 3.0, level = 0.5, decay_s = 1.3}, {ratio = 6.0, level = 0.24, decay_s = 0.9}, {ratio = 12.0, level = 0.12, decay_s = 0.4}, {ratio = 19.3, level = 0.08, decay_s = 0.12}], normalize = false, phase_spread = 1.0, level = 0.4, cents = -5.0, pan = 0.6, velocity_sens = 0.3},
				{shape = "triangle", level = 0.1, cents = 3.0, drift = dr, free = true, level_env = 4}, {shape = "triangle", semitones = 12.0, level = 0.05, cents = -3.0, drift = dr, free = true, level_env = 4}],
				{type = "lowpass", cutoff_hz = 9000.0, q = 0.5}, {attack_s = 0.001, decay_s = 1.0, sustain = 1.0, release_s = 1.0})
			p.envelopes = [{stages = [{time_s = 0.4, level = 1.0}, {time_s = 6.0, level = 0.5}], start = 0.0, sustain = 1, release_s = 1.0}]
			p.mods = [{source = "velocity", dest = "cutoff", amount = 0.8}, {source = "random", dest = "osc2.pitch", amount = 0.03}, {source = "mod_wheel", dest = "osc4.level", amount = 0.2}]
			fx = [{type = "chorus", rate_hz = 0.4, depth_ms = 2.0, mix = 0.2}, _dly("1/8.", 0.35, 0.17), _rev(0.3, 0.87, 20.0)]
		99:   # atmosphere: a nylon string plucked, and a soft pad that was there under it all along
			p = _new([{shape = "partials", partials = 20, rolloff = 1.15, decay_s = 1.1, damping = 0.75, stretch = 0.00006, phase_spread = 0.3, level_jitter_db = 3.0, decay_jitter = 0.25, tilt_velocity = 3.0, normalize = false, level = 0.5, filter = "none", velocity_sens = 0.5},
				{shape = "noise", color = "pink", level = 0.22, level_env = 3, filter = "1"},
				{shape = "saw", level = 0.3, cents = 6.0, drift = dr, free = true, filter = "2", level_env = 4, pan = -0.7}, {shape = "saw", level = 0.3, cents = -6.0, drift = dr, free = true, filter = "2", level_env = 4, pan = 0.7}],
				{type = "bandpass", cutoff_hz = 1600.0, q = 0.7}, {attack_s = 0.001, decay_s = 1.0, sustain = 1.0, release_s = 0.9})
			p.filter2 = {type = "lowpass", cutoff_hz = 950.0, q = 0.6, slope_db = 24.0}
			p.filter_routing = "parallel"
			p.env3 = {attack_s = 0.001, decay_s = 0.012, sustain = 0.0, release_s = 0.02, curve = "exp"}
			p.envelopes = [{stages = [{time_s = 0.25, level = 0.75}, {time_s = 1.5, level = 1.0}], start = 0.0, sustain = 1, release_s = 1.0}]
			p.lfo2 = {shape = "smooth", rate_hz = 0.35}
			p.mods = [{source = "key", dest = "cutoff2", amount = 0.6}, {source = "lfo2", dest = "cutoff2", amount = 0.25}, {source = "random", dest = "osc2.level", amount = 0.06}, {source = "mod_wheel", dest = "cutoff2", amount = 1.2}]
			fx = [{type = "chorus", rate_hz = 0.4, depth_ms = 3.0, mix = 0.28}, _dly("1/4", 0.25, 0.08), _rev(0.3, 0.87, 25.0)]
		100:  # brightness: light rather than weight: a bright pulse pair with the bottom taken off, a bell edge as each note
			# lights up, the top slowly opening and closing
			p = _new([{shape = "saw", level = 0.34, cents = 6.0, drift = dr, free = true, pan = -0.7}, {shape = "pulse", width = 0.3, level = 0.3, cents = -6.0, drift = dr, free = true, pan = 0.7},
				{shape = "saw", semitones = 12.0, level = 0.2, cents = 4.0, drift = dr, free = true},
				{shape = "partials", partials = [{ratio = 2.0, level = 0.5, decay_s = 0.9}, {ratio = 4.0, level = 0.5, decay_s = 0.7}, {ratio = 7.0, level = 0.3, decay_s = 0.45}, {ratio = 11.0, level = 0.2, decay_s = 0.25}], normalize = false, level = 0.2, filter = "none", velocity_sens = 0.6}],
				{type = "lowpass", cutoff_hz = 2600.0, q = 0.8}, {stages = [{time_s = 0.05, level = 0.7}, {time_s = 0.6, level = 1.0}], start = 0.0, sustain = 1, release_s = 1.0})
			p.filter2 = {type = "highpass", cutoff_hz = 260.0, q = 0.6}
			p.lfo2 = {shape = "smooth", rate_hz = 0.25}
			p.mods = [{source = "key", dest = "cutoff", amount = 0.4}, {source = "key", dest = "cutoff2", amount = 0.6}, {source = "lfo2", dest = "cutoff", amount = 0.5}, {source = "velocity", dest = "cutoff", amount = 0.7}, {source = "mod_wheel", dest = "cutoff", amount = 1.0}]
			fx = [{type = "chorus", rate_hz = 0.4, depth_ms = 3.0, mix = 0.35}, _dly("1/8.", 0.25, 0.08), _rev(0.34, 0.9, 25.0)]
		101:  # goblins: something muttering in the dark: a low voice whose mouth keeps moving, sagging as it swells, a whisper that
			# comes and goes over it; no two of them together
			p = _new([{shape = "saw", level = 0.4, cents = 9.0, drift = 1.5, free = true, filter = "1", pan = -0.6}, {shape = "pulse", width = 0.2, level = 0.3, cents = -9.0, drift = 1.5, free = true, filter = "1", pan = 0.6},
				{shape = "triangle", semitones = -12.0, level = 0.17, drift = 1.0, free = true, filter = "none"}, {shape = "noise", color = "pink", level = 0.032, filter = "2", level_env = 4}],
				{type = "formant", vowel = 0.5, formant_set = "bass", formant_shift = 2.0, formant_q = 1.2}, {stages = [{time_s = 0.5, level = 0.8}, {time_s = 1.0, level = 1.0}], start = 0.0, sustain = 1, release_s = 1.3})
			p.filter2 = {type = "bandpass", cutoff_hz = 1400.0, q = 3.0}
			p.filter_routing = "parallel"
			p.env2 = {attack_s = 2.0, decay_s = 1.0, sustain = 1.0, release_s = 1.0}
			p.envelopes = [{stages = [{time_s = 0.8, level = 1.0}, {time_s = 2.0, level = 0.5}], start = 0.0, sustain = 1, release_s = 0.8}]
			p.lfo2 = {shape = "smooth", rate_hz = 1.4}
			p.lfos = [{shape = "smooth", rate_hz = 0.4}, {shape = "smooth", rate_hz = 2.2}]
			p.mods = [{source = "lfo2", dest = "vowel", amount = 0.5}, {source = "lfo3", dest = "pitch", amount = 0.3}, {source = "env2", dest = "pitch", amount = -0.3}, {source = "random", dest = "lfo2.rate", amount = 0.6},
				{source = "lfo4", dest = "cutoff2", amount = 0.9}, {source = "lfo4", dest = "osc4.level", amount = 0.028}, {source = "lfo4", dest = "amp", amount = 0.2}, {source = "mod_wheel", dest = "lfo2.rate", amount = 1.5}]
			fx = [{type = "freqshift", shift_hz = -6.0, stereo = 0.6, echo_ms = 140.0, feedback = 0.3, mix = 0.3}, _rev(0.34, 0.88, 25.0)]
		102:  # echoes: the MT-32's "Echo Bell" and "Echo Pan": a drop of a note, its pitch falling into place, answered from the
			# other side a quarter of a second later, and again
			p = _new([{shape = "partials", partials = [{ratio = 1.0, level = 1.0, decay_s = 0.9}, {ratio = 2.0, level = 0.42, decay_s = 0.6}, {ratio = 3.0, level = 0.2, decay_s = 0.4}, {ratio = 4.0, level = 0.2, decay_s = 0.35}, {ratio = 10.8, level = 0.07, decay_s = 0.12}], normalize = false, level = 0.55, filter = "none", velocity_sens = 0.4},
				{shape = "saw", level = 0.2, cents = 5.0, drift = dr, free = true, level_env = 4, pan = -0.4}, {shape = "square", level = 0.16, cents = -5.0, drift = dr, free = true, level_env = 4, pan = 0.4}],
				{type = "lowpass", cutoff_hz = 1200.0, q = 0.8, slope_db = 24.0}, {attack_s = 0.002, decay_s = 1.0, sustain = 1.0, release_s = 0.6})
			p.env3 = {attack_s = 0.0, decay_s = 0.035, sustain = 0.0, release_s = 0.05, curve = "exp"}
			p.envelopes = [{stages = [{time_s = 0.02, level = 1.0}, {time_s = 0.9, level = 0.3, curve = "power", amount = -1.0}], start = 0.0, sustain = 1, release_s = 0.5}]
			p.mods = [{source = "env3", dest = "pitch", amount = 1.2}, {source = "env3", via = "random", dest = "pitch", amount = 0.5}, {source = "env4", dest = "cutoff", amount = 0.8}, {source = "key", dest = "cutoff", amount = 0.6}, {source = "velocity", dest = "cutoff", amount = 0.6},
				{source = "mod_wheel", dest = "fx1.feedback", amount = 0.25}]
			fx = [_dly("1/8", 0.55, 0.5, "pingpong", 3200.0), _rev(0.22, 0.82, 20.0)]
		103:  # sci-fi: a hollow, glassy drone with a light on it that steps at random, every note blinking at its own pace
			p = _new([{shape = "square", level = 0.32, cents = 5.0, drift = dr, free = true, filter = "1", pan = -0.5}, {shape = "triangle", level = 0.4, cents = -5.0, drift = dr, free = true, filter = "1", pan = 0.5},
				{shape = "saw", level = 0.5, drift = dr, free = true, filter = "2"},
				{shape = "partials", partials = [{ratio = 2.0, level = 0.6, decay_s = 1.6}, {ratio = 5.4, level = 0.4, decay_s = 0.9}, {ratio = 8.9, level = 0.25, decay_s = 0.5}], normalize = false, level = 0.2, filter = "none", velocity_sens = 0.6}],
				{type = "lowpass", cutoff_hz = 900.0, q = 0.6, slope_db = 24.0}, {stages = [{time_s = 0.04, level = 0.6}, {time_s = 0.8, level = 1.0}], start = 0.0, sustain = 1, release_s = 1.3})
			p.filter2 = {type = "bandpass", cutoff_hz = 1500.0, q = 7.0}
			p.filter_routing = "parallel"
			# Sixteen steps, each glided to over a fifth of its time: a resonant filter clicks at a jump.
			var pts := []
			for v: float in [0.1, -0.7, 0.6, -0.2, 1.0, -0.5, 0.3, -1.0, 0.8, -0.1, 0.5, -0.8, 0.2, 0.9, -0.4, 0.0]:
				pts.append_array([v, v, v, v, v])
			p.lfo2 = {shape = "custom", points = pts, rate_hz = 0.36, free = true}
			p.lfos = [{shape = "smooth", rate_hz = 0.3}]
			p.mods = [{source = "lfo2", dest = "cutoff2", amount = 1.3}, {source = "lfo3", dest = "cutoff2", amount = 0.6}, {source = "random", dest = "lfo2.rate", amount = 0.35}, {source = "key", dest = "cutoff", amount = 0.6}, {source = "key", dest = "cutoff2", amount = 0.4},
				{source = "velocity", dest = "cutoff", amount = 0.5}, {source = "mod_wheel", dest = "lfo2.rate", amount = 1.5}]
			fx = [{type = "phaser", rate_hz = 0.12, stages = 6, feedback = 0.4, mix = 0.35}, _dly("1/8.", 0.35, 0.16, "pingpong", 3500.0), _rev(0.34, 0.9, 25.0)]
	p.drift = {cents = 2.5, rate_hz = 0.35}
	p.slop = {pitch_cents = 2.0, env_time = 0.08, level_db = 0.5, cutoff_octaves = 0.05}
	p.velocity_sens = 0.4
	p.polyphony = 12
	p.effects = fx
	p.key_levels = FX_KEY_LEVELS[program - 96]
	p.category = "fx"
	return p


# ------------------------------------------------------------------ batch 2: the acoustic families

## A recipe made here, for a sample layer (rendered once, wherever the patch plays).
static func _rcp(voice: StringName, params: Dictionary, fx: Array = [], layers: Array = []) -> AKRecipe:
	var r := AKRecipe.new()
	r.voice = voice
	r.params = params
	var f: Array[Dictionary] = []
	for d in fx:
		f.append(d)
	r.fx = f
	var l: Array[Dictionary] = []
	for d in layers:
		l.append(d)
	r.layers = l
	return r


## A sample layer playing `r` (track 0: the same on every key; 1: transposed by the key).
static func _layer(r: AKRecipe, level: float, track := 0.0, extra := {}) -> Dictionary:
	var d := {shape = "sample", sample = r, level = level, track = track, filter = "none", drift = 0.0}
	d.merge(extra, true)
	return d


## An excitation burst for a comb string: a fall over `time_s` at middle C, longer down the keyboard
## (about a fixed share of the string's period), so low strings get a full pluck and high ones a tick.
static func _burst(time_s: float) -> Dictionary:
	return {stages = [{time_s = time_s, level = 0.0, curve = "exp"}], start = 1.0, sustain = -1, time_key = 0.8, time_key_center = 60}


## A pluck for a comb string: the excitation fades over `periods` of the note's period (time_key 1),
## so the loop takes in about one cycle of the excitation's wave and rings it (a smooth string
## wave rather than a spike train, whose crest reads far louder than it sounds); fewer periods are
## a sharper, brighter pluck.
static func _pluck(periods: float) -> Dictionary:
	return {stages = [{time_s = periods / 261.63, level = 0.0, curve = "power", amount = -1.5}], start = 1.0, sustain = -1, time_key = 1.0, time_key_center = 60}


## A key-up envelope (trigger = "release"): a one-shot from the key-up, for release noises.
static func _keyup(decay_s: float) -> Dictionary:
	return {attack_s = 0.0, decay_s = decay_s, sustain = 0.0, release_s = decay_s, curve = "exp", trigger = "release"}


## Piano model. Acoustic pianos (0-3): two banks of stretched partials (a stiff string's
## inharmonicity) a little apart in tune, as a note's strings beat; a decaying saw buzz in the bass,
## where partials run out; a low-pass opened by velocity and closing as the note decays (the hammer's
## brightness); a hammer knock (a sample layer from a click recipe, louder with velocity); a two-stage
## decay shorter up the keyboard; a damper's thud at the key-up; a soundboard (resonator) and a
## short room. Harpsichord (6): a quill's burst into a note-tuned comb near the cap, a jack click at
## the key-up. Clavinet (7): a comb pluck through pickups, the mod wheel an envelope wah.
static func _piano(program: int) -> AKPatch:
	match program:
		6: return _harpsichord()
		7: return _clavinet()
	var o: Dictionary
	match program:
		0: o = {cents = 0.3, lvl2 = 0.45, cutoff = 4000.0, vel = 0.8, decay = 14.0, res_mix = 0.3, room = 0.14}
		1: o = {cents = 0.4, lvl2 = 0.45, cutoff = 6000.0, vel = 0.8, decay = 11.0, res_mix = 0.22, room = 0.1, bright = true, bright_db = 2.5}
		2: o = {cents = 0.8, lvl2 = 0.4, cutoff = 5000.0, vel = 0.8, decay = 7.0, res_mix = 0.0, room = 0.08, electric = true, stiff = 4.0, bright_db = 1.5,
			kl_adj = [[21, 1.0], [36, 1.0], [43, 1.5], [48, 0.5], [55, 1.5], [60, -1.2], [67, 0.0], [72, -0.6], [84, -2.6], [96, -2.0], [108, 0.4]]}
		3: o = {cents = 13.0, lvl2 = 0.85, cutoff = 5000.0, vel = 0.8, decay = 8.0, res_mix = 0.15, room = 0.12, honky = true, bright_db = 1.0}
	# Inharmonicity, spectral slope and tuning by key, measured on a sampled grand (tools/gm_ref on
	# Open Samples' Yamaha Grand: the readings only, nothing of the recording is used): B rises
	# about 150 times from the bass to the top; the treble is nearly a pure fundamental; a harder
	# strike lifts the slope by about 7 dB per octave; the octaves stretch. Short strings (the
	# electric grand) are stiffer by `stiff`.
	var stiff := float(o.get("stiff", 1.0))
	var skeys := []
	for kb: Array in [[21, 0.00006], [39, 0.00006], [45, 0.00009], [51, 0.00014], [57, 0.00025], [63, 0.0005], [69, 0.0007],
			[75, 0.0013], [81, 0.0021], [87, 0.0042], [93, 0.0083], [108, 0.012]]:
		skeys.append([kb[0], float(kb[1]) * stiff])
	var bright := float(o.get("bright_db", 0.0))   # dB per octave added (a harder voicing)
	var tkeys := []
	for kt: Array in [[21, -2.5], [34, -2.7], [42, -6.0], [54, -7.5], [63, -11.0], [69, -15.0], [78, -22.0], [96, -25.0], [108, -40.0]]:
		# A brighter voicing lifts the middle and top; the bass, already rich, stays.
		tkeys.append([kt[0], float(kt[1]) + bright * clampf((float(kt[0]) - 36.0) / 24.0, 0.0, 1.0)])
	# How much darker a soft strike is (dB/oct at velocity 0): most in the middle, little at the top.
	var tv := [[21, 4.0], [33, 6.5], [40, 7.0], [45, 12.5], [57, 12.5], [63, 10.5], [69, 6.0], [78, 3.0], [108, 2.0]]
	# Where the hammers strike (a fraction of the string): about 1/8.5 in the bass, nearer the end at
	# the top; the partials with a node there are hardly excited. With the fixed jitter in level and
	# decay, the partials stop sounding like one rigid pulse (heard as "springy" on low notes).
	var strike := [[21, 1.0 / 8.5], [60, 1.0 / 9.0], [84, 1.0 / 12.0], [108, 1.0 / 16.0]]
	var np := 20 if o.has("electric") else 32
	var oscs := [
		{shape = "partials", partials = np, rolloff = 0.0, stretch_keys = skeys, tilt_keys = tkeys, tilt_velocity = tv, phase_spread = 1.0, strike_keys = strike, level_jitter_db = 4.0, decay_jitter = 0.4,
			decay_s = 9.0, damping = 0.4, level = 0.6, drift = 0.0, cents = -float(o.cents) * 0.5 if o.has("honky") else 0.0},
		# The note's other strings, a little apart in tune: they beat, and part the decay in two.
		{shape = "partials", partials = np / 2, rolloff = 0.0, stretch_keys = skeys, tilt_keys = tkeys, tilt_velocity = tv, phase_spread = 1.0, strike_keys = strike, level_jitter_db = 4.0, decay_jitter = 0.4,
			decay_s = 6.0, damping = 0.5, level = float(o.lvl2), drift = 0.0,
			cents = float(o.cents) * (0.5 if o.has("honky") else 1.0)},
		# Bass strings' upper harmonics, where 32 partials of a low note stop short: a saw fading with the
		# note, only below C3.
		{shape = "saw", level = 0.04, level_env = 4, drift = 0.0, velocity_sens = 1.0,
			key_scaling = {break_key = 48, left_db_oct = 0.0, right_db_oct = -30.0, left_curve = "lin", right_curve = "lin"}},
		# The hammer: a knock of felt on wood, louder and brighter with velocity; softer down the bass
		# (6 dB an octave under C4), where on a low note it stood apart as a brief buzz.
		_layer(_rcp(&"click", {mode = "band", freq_hz = 2200.0 if not o.has("bright") else 3200.0, q = 0.8, decay_s = 0.005, body_hz = 140.0, body = 0.5}),
			0.22, 0.35, {velocity_sens = 1.0,
				key_scaling = {break_key = 60, left_db_oct = -6.0, right_db_oct = 0.0, left_curve = "lin", right_curve = "lin"}}),
		# The damper falling back on the strings at the key-up.
		_layer(_rcp(&"click", {mode = "low", freq_hz = 700.0, q = 0.7, attack_s = 0.002, decay_s = 0.02, body_hz = 90.0, body = 0.4}),
			0.06, 0.2, {level_env = 5}),
	]
	if o.has("electric"):
		oscs[4].level = 0.05
	var dec := float(o.decay)
	var p := _new(oscs, {type = "lowpass", cutoff_hz = float(o.cutoff), q = 0.55},
		{stages = [{time_s = 0.002, level = 1.0}, {time_s = dec * 0.12, level = 0.45, curve = "exp"}, {time_s = dec, level = 0.0, curve = "exp"}],
			release_s = 0.11, time_key = 0.55, time_key_center = 60})
	# Brightness decaying after the strike; the bass buzz's envelope; the key-up envelope.
	p.env2 = {attack_s = 0.0, decay_s = 0.5, sustain = 0.25, release_s = 0.3, curve = "exp"}
	p.envelopes = [{attack_s = 0.0, decay_s = 1.2, sustain = 0.0, release_s = 0.15, curve = "exp"}, _keyup(0.03)]
	# The slope now carries brightness by key and velocity; the low-pass only darkens the note as it
	# rings (the high partials die first) and on the mod wheel (a soft pedal).
	p.mods = [{source = "velocity", dest = "cutoff", amount = float(o.vel)}, {source = "key", dest = "cutoff", amount = 0.3},
		{source = "env2", dest = "cutoff", amount = 0.35}, {source = "env2", via = "velocity", dest = "cutoff", amount = 0.25},
		{source = "mod_wheel", dest = "cutoff", amount = -1.2}]
	# Stretched octaves (Railsback): flat in the bass, sharp at the top.
	p.tune_keys = [[21, -8.0], [33, -5.0], [45, -3.0], [57, -1.0], [69, 0.0], [81, 3.0], [93, 10.0], [99, 18.0], [108, 32.0]]
	p.velocity_sens = 0.8
	p.velocity_curve = 1.4
	# Measured (tools/gm_ref loudness at velocity 0.66) to hold the keyboard within about 1 LU of a
	# gentle slope: 1 LU up in the bass, 1 down at the top.
	# The bass 0.5 dB under that: its full-velocity peaks run a little hot for their loudness.
	p.key_levels = [[21, -2.9], [33, -3.1], [39, -2.0], [45, -2.3], [51, -1.5], [57, -0.8], [63, -0.5], [69, -2.3], [75, -1.2],
		[81, 0.3], [87, -0.5], [93, -3.1], [99, -2.8], [108, -1.7]]
	if o.has("kl_adj"):
		p.key_levels = _add_key_levels(p.key_levels, o.kl_adj)
	p.polyphony = 24
	var fx: Array[Dictionary] = []
	if o.has("electric"):
		# CP-70-ish: short bright strings through pickups: no soundboard, a mid bump, chorus.
		fx.append({type = "eq", low_db = -4.0, low_hz = 160.0, mid_db = 3.0, mid_hz = 1500.0, mid_q = 0.8, high_db = 1.5, high_hz = 6000.0})
		fx.append({type = "chorus", rate_hz = 0.6, depth_ms = 2.4, delay_ms = 7.0, mix = 0.35})
	else:
		# The soundboard: three broad resonances blended in.
		fx.append({type = "resonator", freq1_hz = 110.0, freq2_hz = 420.0, freq3_hz = 1900.0, q1 = 1.4, q2 = 1.6, q3 = 1.2,
			gain1_db = 2.0, gain2_db = 0.0, gain3_db = -2.0, mix = float(o.res_mix)})
		if o.has("bright"):
			fx.append({type = "exciter", freq_hz = 3500.0, drive = 0.4, mix = 0.3})
			fx.append({type = "eq", low_db = -1.5, low_hz = 150.0, high_db = 2.5, high_hz = 5000.0})
		elif o.has("honky"):
			fx.append({type = "eq", low_db = -3.0, low_hz = 160.0, mid_db = 3.0, mid_hz = 2300.0, mid_q = 0.9})
		else:
			fx.append({type = "eq", low_db = 1.0, low_hz = 120.0, high_db = -1.0, high_hz = 7000.0})
	fx.append(_rev(float(o.room), 0.45 if not o.has("honky") else 0.35, 8.0))
	p.effects = fx
	p.category = "keys"
	return p


## Two key_levels curves added: dB by key at every point of either.
static func _add_key_levels(a: Array, b: Array) -> Array:
	var fa := PackedFloat64Array()
	var fb := PackedFloat64Array()
	var keys := {}
	for kv: Array in a:
		fa.append_array([float(kv[0]), float(kv[1])])
		keys[float(kv[0])] = true
	for kv: Array in b:
		fb.append_array([float(kv[0]), float(kv[1])])
		keys[float(kv[0])] = true
	var ks := keys.keys()
	ks.sort()
	var out := []
	for k: float in ks:
		out.append([k, snappedf(AKSynthCore.key_lerp(fa, k) + AKSynthCore.key_lerp(fb, k), 0.01)])
	return out


## Harpsichord, measured on VCSL's French harpsichord ("Normal" registration, 28 notes D1-C6, named an
## octave low; CC0, measured only, see docs/plans/gm-v2.md), on the guitars' string model (_eguitar): a
## quill plucks a thin brass or iron string near its end (a sharp, narrow pluck), the string loses
## little (the upper partials ring long: 3-13 dB/s in the bass and middle, 45-75 at the top) and is a
## little stiff; no pickups, a soundboard (a low cut and mid lift), the two 8' choirs a little apart (a
## chorus); bright (2-3.5 kHz at 50 ms). The key-up drops the damper: a quick stop and the jack's
## click. Hardly any velocity (a harpsichord has none); the mod wheel couples a 4' choir.
static func _harpsichord() -> AKPatch:
	return _eguitar(_HPSD)


const _HPSD := {stiffness = 0.0001, pick_width = 0.06, pick_noise = 0.1, click_hz = 3200.0, click = 0.05, click_key_db = 0.0, burst_s = 0.04, burst_oct = 0.0,
	pickup_mult = 7.0, pickup_comb = 0.0, periods = 0.3, pluck_key = 0.0, lift = 0.12, lift_hz = 3200.0, pickup_hz = 12000.0, pickup_q = 0.6, pickup_key = 0.0,
	hp_hz = 120.0, fb = 0.997, fb_key = 0.0015, damp_hz = 15000.0, damp_track = 1.0, vel_damp = 0.4, t60 = 20.0, t60_key = 1.4, release = 0.09, amp_vs = 0.15,
	coupler = 0.6, amp = "", room = 0.18, limit_db = -3.0,
	fx = [{type = "chorus", rate_hz = 0.3, depth_ms = 1.2, delay_ms = 6.0, voices = 2, mix = 0.35},
		{type = "eq", low_db = -2.0, low_hz = 140.0, mid_db = 1.5, mid_hz = 1200.0, mid_q = 0.8}],
	kl = [[21, 9.0], [28, 9.0], [36, 8.0], [41, 6.3], [48, 4.3], [53, 2.6], [60, 0.0], [65, -0.7], [72, -0.3], [77, -0.9], [84, 1.6], [89, 1.6], [96, 3.9], [102, 7.8], [108, 8.0]]}


## Clavinet model, measured on a sampled Hohner D6 (STM D6 Clavinet, 13 notes C1-C6, one velocity
## layer, each normalised: tone only; measured, not copied, see docs/plans/gm-v2.md). A tangent
## strikes the string and holds it; magnetic pickups read it. A string loop (a comb on the note
## with damping inside it), as the recordings' waves show a string: early on each cycle carries
## one sharp burst of highs (the strike's pulse passing the pickup) and is quiet between, and the
## highs die per pass round the loop, so faster on high notes than low ones (C1 still rich at
## 0.5 s, B3 nearly a pure fundamental). An additive model with a high saw layer matched the
## spectra but spread the highs evenly over each cycle: buzzy, and "slinky" low notes. The strike
## fills about one period (the tangent's shape, not a click); the pickups' place notches the
## partials (about the 5th in the bass, the 3rd-4th in the middle: a negative comb at that multiple
## of the note, which also lifts the partials halfway between, as measured: the 3rd and 7th
## strongest in the bass), and their resonance is a resonant low-pass near 4.5 kHz that each edge
## of the strike rings. Velocity opens the loop's damping (a soft press is dull and woody). The
## tangent's release thunk as a key-up layer; the mod wheel is a wah.
static func _clavinet() -> AKPatch:
	var p := _new([{shape = "pulse", width = float(_CLAV.width), level = 0.8, level_env = 3, drift = 0.0}, {shape = "noise", level = float(_CLAV.noise), level_env = 3},
		{shape = "sine", level = 0.0, drift = 0.0},
		_layer(_rcp(&"click", {mode = "low", freq_hz = 1100.0, q = 1.0, decay_s = 0.008, body_hz = 200.0, body = 0.5}), 0.1, 0.3, {level_env = 4})],
		# The pickups: a resonant low-pass near 3.5 kHz, rung by each edge of the strike.
		{type = "lowpass", cutoff_hz = float(_CLAV.pickup_hz), q = float(_CLAV.pickup_q)},
		# The loop sets the decay in the bass and middle; above it the strings die sooner than the loop
		# alone gives (about 0.6 s to -40 dB at D5, a tenth of a second at C6).
		{stages = [{time_s = 0.0, level = 1.0}, {time_s = 4.0, level = 0.001, curve = "power", amount = -6.9}],
			sustain = 1, release_s = 0.045, time_key = 1.8, time_key_center = 60})
	p.comb = {semitones = 0.0, feedback = float(_CLAV.fb), damp_hz = float(_CLAV.damp_hz), damp_track = float(_CLAV.damp_track), interp = "allpass"}
	p.filter2 = {type = "comb", cutoff_hz = 917.0, comb_feedback = -0.4}
	p.pre_filter = {highpass_hz = 60.0}
	p.env2 = {attack_s = 0.002, decay_s = 0.22, sustain = 0.1, release_s = 0.1, curve = "exp"}
	# The strike fills about one period at every key (the recordings' first cycles: a broad swing under
	# the sharp burst), so the loop starts with the whole tangent shape, not a click.
	p.env3 = {stages = [{time_s = 0.0, level = 1.0}, {time_s = float(_CLAV.strike_s), level = 0.0, curve = "power", amount = -2.0}],
		sustain = -1, release_s = 0.01, time_key = 1.0, time_key_center = 60}
	# The strike: the loop's damping opens wide and closes over about 0.4 s at C4 (shorter down the
	# keyboard, where fewer passes a second let the highs linger anyway), so the highs last the first
	# tens of ms (the recordings are brightest at 50 ms) and are gone by 0.5 s.
	p.envelopes = [_keyup(0.015), {stages = [{time_s = 0.0, level = 1.0}, {time_s = float(_CLAV.open_s), level = 0.0, curve = "power", amount = -2.0}],
		sustain = 1, release_s = 0.05, time_key = -0.5, time_key_center = 60}]
	p.mods = [{source = "key", dest = "comb.feedback", amount = float(_CLAV.fb_key)},
		{source = "env5", dest = "comb.damp", amount = float(_CLAV.open_oct)},
		{source = "velocity", dest = "comb.damp", amount = float(_CLAV.vel_damp)}, {source = "velocity", dest = "cutoff", amount = 0.5},
		{source = "key", dest = "cutoff", amount = 0.45}, {source = "key", dest = "cutoff2", amount = 0.83},
		# The wah: the mod wheel pulls the cutoff down, sharpens it, and lets each note's envelope sweep it up.
		{source = "mod_wheel", dest = "cutoff", amount = -1.8}, {source = "mod_wheel", dest = "q", amount = 1.8},
		{source = "env2", via = "mod_wheel", dest = "cutoff", amount = 2.6}, {source = "env2", via2 = "velocity", via = "mod_wheel", dest = "cutoff", amount = 1.0}]
	# Fitted to the mean of the loudness maps at velocity 0.66 and 1 (C4 at 0.66 to -19.5 LUFS); the
	# top octave at most +9 (the strike's click, not the string, dominates up there).
	p.key_levels = [[21, 2.4], [24, 1.2], [28, 0.2], [31, -0.7], [36, -1.8], [40, -2.3], [43, -2.3], [48, -2.6], [55, -1.7], [60, -1.5], [67, -0.5], [72, 0.7], [84, 3.6], [96, 7.1], [108, 7.5]]
	p.velocity_sens = 0.6
	p.polyphony = 16
	p.effects = [		{type = "phaser", rate_hz = 0.3, stages = 4, feedback = 0.3, mix = 0.12}, _rev(0.08, 0.4),
		{type = "limiter", ceiling_db = -3.0, release_s = 0.05}]
	p.category = "keys"
	return p


const _CLAV := {fb = 0.991, fb_key = 0.006, damp_hz = 2200.0, damp_track = 0.6, vel_damp = 1.0, open_s = 0.4, open_oct = 5.0, width = 0.35, noise = 0.6, strike_s = 0.004, pickup_hz = 4500.0, pickup_q = 2.5}


## Chromatic percussion model: a struck bank of modes (a `modal` oscillator: a material's or the
## instrument's own ratios), a second, brighter bank of the upper modes that velocity brings in (a
## harder strike), the mallet's knock (a click recipe as a sample layer), a decay that shortens up
## the keyboard, a low-pass opened by velocity; then each instrument's own: the vibraphone's motor
## tremolo (the mod wheel speeds the motor), a tubular bell's virtual pitch (modes placed so the
## strike note is the key), the dulcimer's courses of strings (a comb with a detuned partials bank).
static func _mallet(program: int) -> AKPatch:
	var o: Dictionary
	match program:
		8:   # celesta: the glockenspiel's bars, felt hammers (see _steel_bars)
			return _steel_bars(_CELESTA)
		9:   # glockenspiel: measured (see _steel_bars)
			return _steel_bars(_GLOCK)
		10:  # music box: plucked steel comb tines (a cantilever's modes), a tick of the mechanism
			o = {modes = [[1.0, 1.0], [6.267, 0.3], [17.55, 0.12]], high = [[6.267, 1.0], [17.55, 0.5], [34.39, 0.25]], decay = 0.4, damping = 0.7, semis = 12.0,
				click = [5000.0, 0.08], cutoff = 7000.0, T = 2.2, room = 0.26, wobble = true, release = 2.0,
				kl = [[36, 0.8], [41, 0.9], [48, 0.2], [53, -0.1], [60, 0.7], [65, 1.4], [72, 0.9], [77, -0.5], [84, -1.0], [89, -1.4], [96, -0.4], [103, 0.0], [108, 0.5]]}
		11:  # vibraphone: measured (see _vibraphone)
			return _vibraphone()
		12:  # marimba: measured (see _marimba)
			return _marimba()
		13:  # xylophone: measured (see _xylophone)
			return _xylophone()
		14:  # tubular bells: measured (see _tubular)
			return _tubular()
		15:  # dulcimer: hammered courses of wire strings (a comb), the courses' beating (a detuned bank)
			return _dulcimer()
	var main := {shape = "modal", level = 0.75, drift = 0.0, decay_s = float(o.decay), damping = float(o.damping), semitones = float(o.semis),
		hardness = float(o.get("hardness", 0.8))}
	if o.has("material"):
		main.material = String(o.material)
	else:
		main.modes = _modes(o.modes)
	var oscs := [main,
		# The harder strike's upper modes, brought in by velocity.
		{shape = "modal", modes = _modes(o.high), level = 0.3, velocity_sens = 1.0, decay_s = float(o.decay) * 0.5, damping = float(o.damping),
			semitones = float(o.semis), drift = 0.0},
		_layer(_rcp(&"click", {mode = "band", freq_hz = float(o.click[0]), q = 1.2, decay_s = 0.003}), float(o.click[1]), 0.4, {velocity_sens = 0.8})]
	var p := _new(oscs, {type = "lowpass", cutoff_hz = float(o.cutoff), q = 0.6},
		{stages = [{time_s = 0.001, level = 1.0}, {time_s = float(o.T), level = 0.0, curve = "exp"}], release_s = float(o.get("release", 1.5)),
			time_key = 0.5, time_key_center = 72})
	p.mods = [{source = "velocity", dest = "cutoff", amount = 1.5}, {source = "key", dest = "cutoff", amount = 0.5}]
	var fx: Array[Dictionary] = []
	if o.has("trem"):
		# The motor: a free tremolo; the mod wheel runs it faster and deeper.
		p.lfo2 = {shape = "sine", rate_hz = 4.5, free = true}
		p.mods.append({source = "lfo2", dest = "amp", amount = 0.3})
		p.mods.append({source = "mod_wheel", dest = "lfo2.rate", amount = 0.8})
		p.mods.append({source = "lfo2", via = "mod_wheel", dest = "amp", amount = 0.25})
		fx.append({type = "chorus", rate_hz = 4.5, depth_ms = 0.3, delay_ms = 2.0, voices = 1, mix = 0.15})
	else:
		# Elsewhere the mod wheel is a softer mallet (darker).
		p.mods.append({source = "mod_wheel", dest = "cutoff", amount = -1.5})
	if o.has("wobble"):
		# A worn mechanism: the drum's speed wavers.
		p.lfo1 = {shape = "smooth", rate_hz = 1.3, free = true}
		p.mods.append({source = "lfo1", dest = "pitch", amount = 0.06})
	if o.has("tube"):
		fx.append({type = "resonator", freq1_hz = 260.0, freq2_hz = 520.0, freq3_hz = 1040.0, q1 = 2.0, q2 = 2.0, q3 = 2.0, gain1_db = 2.0, mix = 0.2})
	if o.has("box"):
		fx.append({type = "resonator", freq1_hz = 600.0, freq2_hz = 1500.0, freq3_hz = 3200.0, q1 = 1.5, q2 = 1.5, q3 = 1.5, mix = 0.15})
	fx.append(_rev(float(o.room), 0.6, 12.0))
	p.effects = fx
	p.velocity_sens = 0.7
	p.key_levels = o.get("kl", [[36, 2.0], [72, 0.0], [108, -3.0]])
	p.polyphony = 16
	p.category = "bell"
	return p


## Tubular bells, measured on Open Samples' Tubular Bells Wide (18 notes C4-F5; measured only, see
## docs/plans/gm-v2.md). A tube's modes, placed against the strike note (the key, a virtual pitch, no mode
## there): 0.65, 1.24, 2.0, 2.92, 4.0 ringing long (a few dB/s), 5.2, 6.5, 7.9, 9.4, 11.2 the strike's
## brightness, dying at 15-80 dB/s. The 2.92 or 6.5 the loudest at the strike.
static func _tubular() -> AKPatch:
	var c: Dictionary = _TUB
	var oscs := [{shape = "modal", level = 0.6, drift = 0.0, hardness = 0.8,
			modes = _modes([[0.65, 0.15, 60.0], [1.24, 0.35, 60.0], [2.0, 0.55, 60.0], [2.92, 1.0, 8.0], [4.0, 0.5, 4.0]])},
		# The strike's upper modes, brought by velocity.
		{shape = "modal", level = float(c.hi), velocity_sens = 1.0, drift = 0.0, hardness = 0.8,
			modes = _modes([[5.2, 1.0, float(c.d5)], [6.5, 0.9, float(c.d5) * 0.7], [7.9, 0.9, float(c.d8)], [9.4, 0.8, float(c.d8)], [11.2, 0.7, float(c.d8) * 0.8]]),
			key_scaling = {break_key = 60, left_db_oct = 0.0, right_db_oct = float(c.hi_key_db), left_curve = "lin", right_curve = "lin"}},
		_layer(_rcp(&"click", {mode = "band", freq_hz = 2500.0, q = 1.0, decay_s = 0.003}), float(c.click), 0.4, {velocity_sens = 1.0})]
	var p := _new(oscs, {type = "lowpass", cutoff_hz = float(c.cutoff), q = 0.6},
		{stages = [{time_s = 0.001, level = 1.0}, {time_s = float(c.t60), level = 0.001, curve = "power", amount = -6.9}],
			sustain = 1, release_s = float(c.release), time_key = float(c.time_key), time_key_center = 60, time_key_stages = [1]})
	p.mods = [{source = "velocity", dest = "cutoff", amount = 1.5},
		{source = "mod_wheel", dest = "cutoff", amount = -1.5}]
	p.effects = [_rev(0.3, 0.6, 12.0)]
	p.velocity_sens = 1.0
	p.key_levels = c.kl
	p.polyphony = 16
	p.category = "bell"
	return p


const _TUB := {hi = 2.2, hi_key_db = -14.0, d5 = 0.4, d8 = 0.18, click = 0.08, cutoff = 9000.0, t60 = 10.0, time_key = 0.35, release = 4.0,
	kl = [[36, 1.6], [41, 2.3], [48, 0.8], [53, 0.9], [60, 0.0], [65, 4.0], [72, 6.0], [77, 6.6], [84, 5.3], [89, 5.5], [96, 5.4], [103, 6.2], [108, 6.9]]}


## Glockenspiel, measured on VSCO 2 CE's (6 notes G5-C8, one dynamic; measured only, see
## docs/plans/gm-v2.md), and the celesta built from it. Steel bars tuned 1 : 3.0 : 5.7 : 9.0, played an
## octave above the key. The glockenspiel's strike: the upper modes as loud as the fundamental, dying
## fast (40-170 dB/s against the fundamental's 5-30); the top notes keep only a 2.7x. The celesta: the
## same bars struck by felt hammers over wooden boxes, so a softer strike, mostly fundamental, shorter.
static func _steel_bars(c: Dictionary) -> AKPatch:
	var oscs := [{shape = "modal", level = 0.75, drift = 0.0, hardness = float(c.hard), semitones = 12.0,
			modes = _modes([[1.0, 1.0, 60.0], [3.0, float(c.m3), float(c.d3)]])},
		# The strike's upper modes: velocity and the key's height decide how much.
		{shape = "modal", level = float(c.hi), velocity_sens = 1.0, drift = 0.0, hardness = float(c.hard), semitones = 12.0,
			modes = _modes([[3.0, float(c.a3), float(c.d3s)], [5.7, float(c.a57), float(c.d57)], [9.0, float(c.a9), float(c.d9)]]),
			key_scaling = {break_key = int(c.hi_key), left_db_oct = 0.0, right_db_oct = float(c.hi_key_db), left_curve = "lin", right_curve = "lin"}},
		# The top notes' one overtone, near 2.7x.
		{shape = "modal", level = float(c.top), velocity_sens = 1.0, drift = 0.0, hardness = float(c.hard), semitones = 12.0,
			modes = _modes([[2.72, 1.0, float(c.d57)]]),
			key_scaling = {break_key = int(c.hi_key), left_db_oct = -24.0, right_db_oct = 0.0, left_curve = "lin", right_curve = "lin"}},
		_layer(_rcp(&"click", {mode = "band", freq_hz = float(c.click_hz), q = 1.0, decay_s = 0.002}), float(c.click), 0.4, {velocity_sens = 1.0})]
	var p := _new(oscs, {type = "lowpass", cutoff_hz = float(c.cutoff), q = 0.6},
		{stages = [{time_s = 0.001, level = 1.0}, {time_s = float(c.t60), level = 0.001, curve = "power", amount = -6.9}],
			sustain = 1, release_s = float(c.release), time_key = float(c.time_key), time_key_center = 72, time_key_stages = [1]})
	p.mods = [{source = "velocity", dest = "cutoff", amount = 1.5}, {source = "key", dest = "cutoff", amount = 0.3},
		{source = "mod_wheel", dest = "cutoff", amount = -1.5}]
	var fx: Array[Dictionary] = []
	if c.has("box"):
		fx.append({type = "resonator", freq1_hz = 600.0, freq2_hz = 1500.0, freq3_hz = 3200.0, q1 = 1.5, q2 = 1.5, q3 = 1.5, mix = 0.12})
	fx.append(_rev(float(c.room), 0.6, 12.0))
	p.effects = fx
	p.velocity_sens = 1.0
	p.key_levels = c.kl
	p.polyphony = 16
	p.category = "bell"
	return p


const _GLOCK := {hard = 0.9, m3 = 0.05, d3 = 1.0, d3s = 0.2, hi = 1.6, a3 = 0.6, a57 = 1.0, d57 = 0.1, a9 = 0.3, d9 = 0.15, hi_key = 80, hi_key_db = -8.0, top = 0.3,
	click_hz = 6000.0, click = 0.1, cutoff = 9000.0, t60 = 7.0, time_key = 0.8, release = 2.5, room = 0.2,
	kl = [[36, 1.4], [41, 1.3], [48, 0.7], [53, 0.3], [60, 0.0], [65, 0.5], [72, -0.5], [77, -0.8], [84, -0.1], [89, 1.0], [96, 2.2], [103, 4.0], [108, 5.3]]}
const _CELESTA := {hard = 0.6, m3 = 0.03, d3 = 0.6, d3s = 0.12, hi = 0.35, a3 = 0.5, a57 = 0.6, d57 = 0.07, a9 = 0.15, d9 = 0.1, hi_key = 72, hi_key_db = -8.0, top = 0.1,
	click_hz = 2500.0, click = 0.04, cutoff = 4500.0, t60 = 3.5, time_key = 0.6, release = 0.45, room = 0.2, box = true,
	kl = [[36, 0.8], [41, 1.0], [48, 0.5], [53, 0.4], [60, 0.0], [65, 1.5], [72, 0.5], [77, -0.8], [84, -1.0], [89, -0.9], [96, 0.0], [103, 2.0], [108, 3.0]]}


## Vibraphone, measured on Iowa's (F3-F6, pp mf ff, pedal down, motor off, anechoic; measured only, see
## docs/plans/gm-v2.md). Aluminium bars tuned 1 : 4 : 10. Nearly a pure fundamental ringing long (3-7 dB/s);
## the 4th at -12 to -25 dB at ff, -18 to -38 at mf, gone at pp; the 10th as loud as the fundamental at
## the strike in the low register at ff, gone in a tenth of a second, -13 dB at C4, gone above F4. The
## motor is GM's habit: a gentle tremolo, the mod wheel faster and deeper.
static func _vibraphone() -> AKPatch:
	var c: Dictionary = _VIBE
	var oscs := [{shape = "modal", level = 0.75, drift = 0.0, hardness = 0.7,
			modes = _modes([[1.0, 1.0, 60.0], [4.0, float(c.m4), float(c.m4_s)]])},
		# The strike's 4th: velocity decides how much.
		{shape = "modal", level = float(c.hi4), velocity_sens = 1.0, drift = 0.0, hardness = 0.7,
			modes = _modes([[4.0, 1.0, float(c.m4_s) * 0.5]]),
			key_scaling = {break_key = 72, left_db_oct = 0.0, right_db_oct = -4.0, left_curve = "lin", right_curve = "lin"}},
		# The low register's 10th, a flash at the strike, gone by the middle.
		{shape = "modal", level = float(c.m10), velocity_sens = 1.0, drift = 0.0, hardness = 0.7,
			modes = _modes([[10.0, 1.0, float(c.m10_s)]]),
			key_scaling = {break_key = int(c.m10_key), left_db_oct = 0.0, right_db_oct = -30.0, left_curve = "lin", right_curve = "lin"}},
		_layer(_rcp(&"click", {mode = "band", freq_hz = float(c.click_hz), q = 1.0, decay_s = 0.004}), float(c.click), 0.4, {velocity_sens = 1.0})]
	var p := _new(oscs, {type = "lowpass", cutoff_hz = float(c.cutoff), q = 0.6},
		{stages = [{time_s = 0.001, level = 1.0}, {time_s = float(c.t60), level = 0.001, curve = "power", amount = -6.9}],
			sustain = 1, release_s = float(c.release), time_key = float(c.time_key), time_key_center = 60, time_key_stages = [1]})
	p.mods = [{source = "velocity", dest = "cutoff", amount = 1.5}, {source = "key", dest = "cutoff", amount = float(c.cut_key)}]
	# The motor: a free tremolo; the mod wheel runs it faster and deeper.
	p.lfo2 = {shape = "sine", rate_hz = 4.5, free = true}
	p.mods.append({source = "lfo2", dest = "amp", amount = float(c.trem)})
	p.mods.append({source = "mod_wheel", dest = "lfo2.rate", amount = 0.8})
	p.mods.append({source = "lfo2", via = "mod_wheel", dest = "amp", amount = 0.25})
	p.effects = [{type = "chorus", rate_hz = 4.5, depth_ms = 0.3, delay_ms = 2.0, voices = 1, mix = 0.12}, _rev(0.2, 0.6, 12.0)]
	p.velocity_sens = float(c.amp_vs)
	p.key_levels = c.kl
	p.polyphony = 16
	p.category = "bell"
	return p


const _VIBE := {m4 = 0.02, m4_s = 3.0, hi4 = 0.15, m10 = 3.0, m10_s = 0.04, m10_key = 55, click_hz = 1800.0, click = 0.05,
	cutoff = 3500.0, cut_key = 0.2, t60 = 16.0, time_key = 0.3, release = 0.35, amp_vs = 1.0, trem = 0.2,
	kl = [[36, -1.6], [41, -3.0], [48, -3.7], [53, -4.0], [60, 0.0], [65, -0.9], [72, -1.3], [77, 1.8], [84, -0.9], [89, -3.0], [96, -3.2], [103, -3.8], [108, -3.5]]}


## Marimba, measured on VSCO 2 CE's (10 notes F2-C7, loud; measured only, see docs/plans/gm-v2.md).
## Rosewood bars tuned 1 : 4.0 : 10.1 over tube resonators. The strike: the 10th mode about as loud
## as the fundamental in the low register, with modes near 20x (as loud) and 38x (-13 dB): the bright
## "tock", gone in a tenth of a second, fading
## up the keyboard (-28 dB at B3, gone above F4); the 4th at -11 to -21 dB in the middle, gone above
## G5. The fundamental's decay grows fast up the keyboard (8 dB/s at C3, 28 at C5, 89 at C7). A
## softer mallet brings up less of the upper modes and the knock.
static func _marimba() -> AKPatch:
	var c: Dictionary = _MARIMBA
	var oscs := [{shape = "modal", level = 0.75, drift = 0.0, hardness = 0.8,
			modes = _modes([[1.0, 1.0, 60.0], [4.0, float(c.m4), float(c.m4_s)]])},
		# The strike's upper modes: velocity and the key's height decide how much.
		{shape = "modal", level = float(c.hi), velocity_sens = 1.0, drift = 0.0, hardness = 0.8,
			modes = _modes([[4.0, float(c.hi4), float(c.m4_s)], [10.1, 1.0, float(c.m10_s)]]),
			key_scaling = {break_key = int(c.hi_key), left_db_oct = 0.0, right_db_oct = float(c.hi_key_db), left_curve = "lin", right_curve = "lin"}},
		# The low register's top modes (near 20x and 38x), gone by the middle.
		{shape = "modal", level = float(c.hi) * float(c.m20), velocity_sens = 1.0, drift = 0.0, hardness = 0.8,
			modes = _modes([[20.2, 1.0, 0.07], [38.0, 0.25, 0.06]]),
			key_scaling = {break_key = 45, left_db_oct = 0.0, right_db_oct = -30.0, left_curve = "lin", right_curve = "lin"}},
		_layer(_rcp(&"click", {mode = "band", freq_hz = float(c.click_hz), q = 1.0, decay_s = 0.003}), float(c.click), 0.4, {velocity_sens = 1.0})]
	var p := _new(oscs, {type = "lowpass", cutoff_hz = float(c.cutoff), q = 0.6},
		{stages = [{time_s = 0.001, level = 1.0}, {time_s = float(c.t60), level = 0.001, curve = "power", amount = -6.9}],
			sustain = 1, release_s = float(c.release), time_key = float(c.time_key), time_key_center = 60, time_key_stages = [1]})
	p.mods = [{source = "velocity", dest = "cutoff", amount = 1.5}, {source = "key", dest = "cutoff", amount = 0.5},
		{source = "mod_wheel", dest = "cutoff", amount = -1.5}]
	p.effects = [_rev(0.14, 0.6, 12.0)]
	p.velocity_sens = float(c.amp_vs)
	p.key_levels = c.kl
	p.polyphony = 16
	p.category = "bell"
	return p


const _MARIMBA := {m4 = 0.08, m4_s = 0.25, hi = 1.6, hi4 = 0.1, m20 = 1.0, m10_s = 0.08, hi_key = 55, hi_key_db = -14.0, click_hz = 1500.0, click = 0.15,
	cutoff = 6000.0, t60 = 4.0, time_key = 0.95, release = 0.6, amp_vs = 0.6,
	# Fitted to the mean of the loudness maps at velocity 0.66 and 1, the bass held under -3 dBFS.
	kl = [[21, -1.5], [24, -1.5], [28, -1.5], [31, -1.5], [36, -1.5], [40, -1.7], [43, -1.9], [48, -0.7], [55, -1.2], [60, 0.7], [67, 2.8], [72, 3.5], [84, 5.5], [96, 5.8], [108, 7.9]]}


## Xylophone, measured on VSCO 2 CE's (8 notes G4-C8, loud, a far microphone) and Iowa's (F4-C8, pp
## mf ff, anechoic; measured only, see docs/plans/gm-v2.md). Rosewood bars tuned 1 : 3.0 : 6.7-7, played
## an octave above the key. The strike: the 3rd at -12 to -33 dB and the 7th at -9 to -29 dB below C6,
## both gone in a few tenths of a second; above C6 the fundamental alone. The fundamental dies much
## faster than a marimba's and faster still up the keyboard (about 40 dB/s at G4, 100 at C6, 300+ at C8).
static func _xylophone() -> AKPatch:
	var c: Dictionary = _XYLO
	var oscs := [{shape = "modal", level = 0.75, drift = 0.0, hardness = 0.9, semitones = 12.0,
			modes = _modes([[1.0, 1.0, 60.0], [3.0, float(c.m3), float(c.m3_s)]])},
		# The strike's upper modes: velocity and the key's height decide how much.
		{shape = "modal", level = float(c.hi), velocity_sens = 1.0, drift = 0.0, hardness = 0.9, semitones = 12.0,
			modes = _modes([[3.0, float(c.hi3), float(c.m3_s)], [6.8, 1.0, float(c.m7_s)], [11.4, float(c.m11), float(c.m7_s) * 0.6]]),
			key_scaling = {break_key = int(c.hi_key), left_db_oct = 0.0, right_db_oct = float(c.hi_key_db), left_curve = "lin", right_curve = "lin"}},
		_layer(_rcp(&"click", {mode = "band", freq_hz = float(c.click_hz), q = 1.0, decay_s = 0.002}), float(c.click), 0.4, {velocity_sens = 1.0})]
	var p := _new(oscs, {type = "lowpass", cutoff_hz = float(c.cutoff), q = 0.6},
		{stages = [{time_s = 0.001, level = 1.0}, {time_s = float(c.t60), level = 0.001, curve = "power", amount = -6.9}],
			sustain = 1, release_s = float(c.release), time_key = float(c.time_key), time_key_center = 60, time_key_stages = [1]})
	p.mods = [{source = "velocity", dest = "cutoff", amount = 1.5}, {source = "key", dest = "cutoff", amount = float(c.cut_key)},
		{source = "mod_wheel", dest = "cutoff", amount = -1.5}]
	p.effects = [_rev(float(c.room), 0.45, 10.0)]
	p.velocity_sens = float(c.amp_vs)
	p.key_levels = c.kl
	p.polyphony = 16
	p.category = "bell"
	return p


const _XYLO := {m3 = 0.1, m3_s = 0.15, hi = 0.5, hi3 = 0.5, m7_s = 0.1, m11 = 0.3, hi_key = 64, hi_key_db = -18.0, click_hz = 3000.0, click = 0.15,
	cutoff = 5000.0, cut_key = 0.3, t60 = 1.2, time_key = 1.2, release = 0.3, amp_vs = 1.0, room = 0.12,
	kl = [[36, -3.2], [41, -3.0], [48, -2.1], [53, -1.7], [60, 0.0], [65, 1.2], [72, 3.9], [77, 4.5], [84, 5.2], [89, 6.1], [96, 7.9], [103, 8.9], [108, 8.5]]}


## [[ratio, level], ...] (or [ratio, level, decay_s]) as a modal oscillator's modes.
static func _modes(list: Array) -> Array:
	var out := []
	for m: Array in list:
		var d := {ratio = float(m[0]), level = float(m[1])}
		if m.size() > 2:
			d.decay_s = float(m[2])
		out.append(d)
	return out


## Hammered dulcimer: a hammer's burst into a note-tuned comb (one string of the course), a partials
## bank a few cents off (the course's other strings, beating against it), a bright metallic body.
static func _dulcimer() -> AKPatch:
	var p := _new([{shape = "noise", level = 0.5, level_env = 3}, {shape = "triangle", level = 0.6, level_env = 3, drift = 0.0},
		{shape = "partials", partials = 12, rolloff = 1.0, stretch = 0.0003, hardness = 0.8, decay_s = 3.0, damping = 0.9, cents = 7.0, level = 0.12,
			filter = "none", drift = 0.0, velocity_sens = 0.5},
		_layer(_rcp(&"click", {mode = "band", freq_hz = 2800.0, q = 1.0, decay_s = 0.003, body_hz = 250.0, body = 0.3}), 0.08, 0.4, {velocity_sens = 0.8})],
		{type = "lowpass", cutoff_hz = 6000.0, q = 0.6}, {attack_s = 0.0, decay_s = 0.1, sustain = 1.0, release_s = 1.2})
	# Thin steel strings, a little stiff (B about 0.00008 for their gauge and tension: no recording to
	# measure): the hammer's sharp pulse spreads as the course rings.
	p.comb = {semitones = 0.0, feedback = 0.9975, damp_hz = 4500.0, damp_track = 0.8, interp = "allpass", stiffness = 0.00008}
	p.env3 = _burst(0.003)
	p.mods = [{source = "velocity", dest = "comb.damp", amount = 0.8}, {source = "mod_wheel", dest = "comb.damp", amount = -1.5}]
	p.key_levels = [[24, -1.0], [60, 0.0], [84, 3.5], [108, 6.0]]
	p.velocity_sens = 0.7
	p.polyphony = 16
	p.effects = [{type = "chorus", rate_hz = 0.4, depth_ms = 1.2, delay_ms = 6.0, mix = 0.2},
		{type = "eq", low_db = -2.0, low_hz = 150.0, mid_db = 2.0, mid_hz = 2500.0, mid_q = 0.8}, _rev(0.22, 0.6, 12.0)]
	p.category = "pluck"
	return p


## Plucked string model (guitars 24-31, basses 32-37): a pluck (a saw or triangle burst and a little
## noise, longer down the keyboard) into a comb tuned to the note, feedback near the 0.9999 cap and
## damped so the highs die first (Karplus-Strong); velocity plays harder (a brighter string); the
## pick or finger's own click (a sample layer); the fingers leaving the string at the key-up (a
## fret squeak, a key-up layer); a body (resonator) for acoustic ones, an amp (drive, cabinet,
## spring) for electric ones. The mod wheel is vibrato. `o`:
##   fb, damp (comb feedback and damping Hz), wave (the pluck: saw, triangle, pulse), burst (s at C4),
##   noise, pick ([freq, level] of the click), fret (key-up squeak level), cutoff (low-pass Hz),
##   decay (amp decay s, to `sustain`), release, body ("nylon", "steel", "upright" or ""), amp (a chain
##   name), sub (a sine under the string, basses), semis, scoop (semitones slid into each note), legato.
## The comb reads between samples with an allpass (comb.interp): a straight line would dull every
## pass by an amount that changes with the note's fractional period, so the upper register came out
## duller, shorter and uneven from note to note.
static func _string(o: Dictionary) -> AKPatch:
	var wave := String(o.get("wave", "saw"))
	var ex := {shape = wave, level = 0.8, level_env = 3, drift = 0.0}
	if wave == "pulse":
		ex.width = float(o.get("width", 0.3))
	var oscs := [ex, {shape = "noise", level = float(o.get("noise", 0.06)), level_env = 3}]
	var pick: Array = o.get("pick", [2500.0, 0.1])
	oscs.append(_layer(_rcp(&"click", {mode = "band", freq_hz = float(pick[0]), q = 1.0, decay_s = 0.003, body_hz = float(o.get("pick_body", 0.0)), body = 0.5}),
		float(pick[1]), 0.3, {velocity_sens = 0.9}))
	var fret := float(o.get("fret", 0.03))
	if fret > 0.0:
		# The fingers lifting off: a short squeak of wound string, a little pitched.
		oscs.append(_layer(_rcp(&"click", {mode = "band", freq_hz = 1400.0, q = 4.0, attack_s = 0.004, decay_s = 0.018}), fret, 0.5, {level_env = 4}))
	var sub := float(o.get("sub", 0.0))
	if sub > 0.0:
		oscs.append({shape = "sine", level = sub, level_env = 5, filter = "none", drift = 0.0})
	var semis := float(o.get("semis", 0.0))
	for d: Dictionary in oscs:
		if semis != 0.0 and d.shape != "sample":
			d.semitones = semis
	var p := _new(oscs, {type = "lowpass", cutoff_hz = float(o.get("cutoff", 6000.0)), q = 0.6},
		{attack_s = 0.0, decay_s = float(o.get("decay", 6.0)), sustain = float(o.get("sustain", 0.0)), release_s = float(o.get("release", 0.12)), curve = "exp"})
	p.comb = {semitones = semis, feedback = float(o.fb), damp_hz = float(o.damp), damp_track = float(o.get("damp_track", 0.6)), interp = "allpass"}
	p.env3 = _pluck(float(o.get("periods", 1.0)))
	p.envelopes = [_keyup(0.02), {attack_s = 0.0, decay_s = 0.8, sustain = 0.3, release_s = 0.1, curve = "exp"}]
	p.mods = [{source = "velocity", dest = "comb.damp", amount = float(o.get("vel_bright", 1.0))}, {source = "key", dest = "cutoff", amount = 0.4}]
	var scoop := float(o.get("scoop", 0.0))
	if scoop != 0.0:
		p.env2 = {attack_s = 0.0, decay_s = 0.06, sustain = 0.0, release_s = 0.05, curve = "exp"}
		p.mods.append({source = "env2", dest = "pitch", amount = scoop})
	if bool(o.get("legato", false)):
		p.mode = "legato"
		p.glide_s = 0.05
	_vibrato(p, 5.5, 0.0, 0.0, 0.35)
	p.key_levels = o.get("key_levels", [])
	p.velocity_sens = float(o.get("vel_sens", 0.7))
	p.polyphony = int(o.get("poly", 12))
	var fx: Array[Dictionary] = []
	fx.append_array(_body_fx(String(o.get("body", ""))))
	fx.append_array(_amp_fx(String(o.get("amp", ""))))
	var room := float(o.get("room", 0.12))
	if room > 0.0:
		fx.append(_rev(room, float(o.get("room_size", 0.5)), 10.0))
	p.effects = fx
	p.category = String(o.get("category", "pluck"))
	return p


## An acoustic body's resonances by name ("", nylon, steel, upright).
static func _body_fx(body: String) -> Array[Dictionary]:
	var fx: Array[Dictionary] = []
	match body:
		"nylon":
			fx.append({type = "resonator", freq1_hz = 98.0, freq2_hz = 200.0, freq3_hz = 420.0, q1 = 3.0, q2 = 2.5, q3 = 2.0, gain1_db = 2.0, mix = 0.35})
			fx.append({type = "eq", low_db = 1.0, low_hz = 120.0, high_db = -3.0, high_hz = 5000.0})
		"steel":
			fx.append({type = "resonator", freq1_hz = 105.0, freq2_hz = 220.0, freq3_hz = 2600.0, q1 = 3.0, q2 = 2.5, q3 = 1.2, gain3_db = -2.0, mix = 0.3})
			fx.append({type = "eq", low_db = -1.0, low_hz = 120.0, mid_db = -1.5, mid_hz = 500.0, mid_q = 0.8, high_db = 2.0, high_hz = 4500.0})
		"upright":
			fx.append({type = "resonator", freq1_hz = 70.0, freq2_hz = 140.0, freq3_hz = 280.0, q1 = 3.0, q2 = 2.5, q3 = 2.0, gain1_db = 1.0, mix = 0.4})
	return fx


## A guitar or bass amp's chain by name ("", jazz, clean, muted, overdrive, distortion, bass, slap).
static func _amp_fx(amp: String) -> Array[Dictionary]:
	var fx: Array[Dictionary] = []
	match amp:
		"jazz":
			fx.append({type = "tape", drive_db = 4.0, hyst = 0.2, wow = 0.0, flutter = 0.0, bump_hz = 110.0, bump_db = 2.0, hf_hz = 5000.0})
			fx.append({type = "eq", low_db = 1.0, low_hz = 150.0, mid_db = 1.5, mid_hz = 700.0, mid_q = 0.8, high_db = -4.0, high_hz = 4000.0})
		"clean":
			fx.append({type = "chorus", rate_hz = 0.7, depth_ms = 2.0, delay_ms = 7.0, mix = 0.3})
			fx.append({type = "spring", decay_s = 1.6, chirp = 0.6, length_ms = 33.0, tone_hz = 4000.0, mix = 0.18})
		"muted":
			fx.append({type = "eq", low_db = 1.5, low_hz = 130.0, mid_db = 2.0, mid_hz = 1200.0, mid_q = 0.9})
		"overdrive":
			# A tube amp pushed: soft clipping after a high-pass, the cabinet's low-pass and mid hump.
			fx.append({type = "waveshaper", curve = "soft", drive_db = 22.0, pre_hp_hz = 140.0, post_lp_hz = 6500.0, output_db = -11.2})
			fx.append({type = "tape", drive_db = 3.0, hyst = 0.3, wow = 0.0, flutter = 0.0, bump_hz = 120.0, bump_db = 2.0, hf_hz = 7000.0})
			fx.append({type = "eq", low_db = -1.0, low_hz = 100.0, mid_db = 3.0, mid_hz = 850.0, mid_q = 0.8, high_db = -5.0, high_hz = 5000.0})
		"distortion":
			# A lopsided fuzz into a hard clipper, a scooped cabinet, a short room.
			fx.append({type = "chow", threshold_db = -24.0, ratio = 14.0, drive_db = 24.0, tone_hz = 9000.0})
			fx.append({type = "waveshaper", curve = "hard", drive_db = 20.0, pre_hp_hz = 180.0, post_lp_hz = 5500.0, output_db = -7.7})
			fx.append({type = "eq", low_db = 2.0, low_hz = 110.0, mid_db = -3.5, mid_hz = 650.0, mid_q = 0.7, high_db = -6.0, high_hz = 5200.0})
			fx.append({type = "filter", mode = "lowpass", cutoff_hz = 6000.0, slope_db = 12.0})
		"bass":
			fx.append({type = "eq", low_db = 2.0, low_hz = 90.0, mid_db = -2.0, mid_hz = 450.0, mid_q = 0.9})
		"slap":
			fx.append({type = "eq", low_db = 3.0, low_hz = 90.0, mid_db = -4.0, mid_hz = 550.0, mid_q = 0.8, high_db = 3.0, high_hz = 3500.0})
	return fx


## Electric guitar, measured on Karoryfer's Emilyguitar (an Epiphone, flatwounds, both pickups, recorded
## direct; CC0, measured only, see docs/plans/gm-v2.md). A pick plucks the string into a string loop (a
## comb on the note, damping inside it); the pickups read it. Measured, and how the loop gets there:
## the low strings' fundamental decays fast (15 dB/s on the low E, 3 around C4: the loop loses more a
## pass down the keyboard, `fb_key`); the upper partials die at about the same rate for the same
## frequency whatever the note (35 dB/s near 500 Hz, 55 near 2 kHz, 150 near 8 kHz: the loop's damping
## corner follows the note almost in proportion, `damp_track`); the top notes die sooner than the loop
## alone gives (20-26 dB/s at C5-C6: a key-timed envelope); the low strings' fundamental sits 15 dB
## under their 3rd-4th (the bridge pickup reads little of it: a high-pass), the spectrum flat to the
## 10th in the bass and steep at the top (the pickups' low-pass). Velocity: a harder pick, brighter.
## The fingers lifting off: a short damped buzz at the key-up. `c.body` adds an acoustic body (see _body_fx), `c.amp`
## an amp (see _amp_fx), `c.room` a room.
static func _eguitar(c: Dictionary) -> AKPatch:
	# The pluck: a narrow pulse (a sharp pick on a bare string) or, `wave` triangle, a round one.
	var ex := {shape = String(c.get("wave", "pulse")), level = 0.8, level_env = 3, drift = 0.0}
	if ex.shape == "pulse":
		ex.width = float(c.pick_width)
	else:
		# Start at the wave's zero crossing: the pluck's envelope opens at once, and a triangle starting
		# at its trough would be a hard step into the loop.
		ex.phase = 0.25
	var oscs: Array = [ex,
			{shape = "noise", level = float(c.pick_noise), level_env = 3},
			# The pick's own click, apart from the string.
			# (louder against the string up the neck: the recordings' attack stands 11 dB over the note at
			# 50 ms in the bass, 15-19 from C4 up).
			_layer(_rcp(&"click", {mode = "band", freq_hz = float(c.click_hz), q = 1.0, decay_s = 0.003}), float(c.click), 0.4, {velocity_sens = 0.8,
				key_scaling = {break_key = 48, left_db_oct = -3.0, right_db_oct = float(c.click_key_db), left_curve = "lin", right_curve = "lin"}})]
	if float(c.lift) > 0.0:
		oscs.append(_layer(_rcp(&"click", {mode = "band", freq_hz = float(c.get("lift_hz", 1400.0)), q = 4.0, attack_s = 0.004, decay_s = 0.018}), float(c.lift), 0.5, {level_env = 4}))
	var p := _new(oscs,
		# The pickups: a resonant low-pass.
		{type = "lowpass", cutoff_hz = float(c.pickup_hz), q = float(c.pickup_q)},
		{stages = [{time_s = 0.0, level = 1.0}, {time_s = float(c.t60), level = 0.001, curve = "power", amount = -6.9}],
			sustain = 1, release_s = float(c.release), time_key = float(c.t60_key), time_key_center = 60, time_key_stages = [1]})
	# The strings' stiffness (measured B 0.0002-0.0004): the upper partials run sharp, so the pluck's
	# sharp pulse spreads out as the note rings, as a real string's does.
	p.comb = {semitones = 0.0, feedback = float(c.fb), damp_hz = float(c.damp_hz), damp_track = float(c.damp_track), interp = "allpass",
		stiffness = float(c.stiffness)}
	p.pre_filter = {highpass_hz = float(c.hp_hz)}
	# The pickups sit partway along the string: each wave passes them, then its reflection does (a
	# negative comb at a multiple of the note: the double pulse of the recordings' first cycles).
	p.filter2 = {type = "comb", cutoff_hz = 261.63 * float(c.pickup_mult), comb_feedback = float(c.pickup_comb)}
	# The pick's stroke: about half a period at C4, longer (in periods) up the neck, where the pick sits
	# nearer the middle of the shortened string and the pluck is rounder.
	p.env3 = {stages = [{time_s = float(c.periods) / 261.63, level = 0.0, curve = "power", amount = -1.5}], start = 1.0, sustain = -1,
		time_key = float(c.pluck_key), time_key_center = 60}
	# The pluck: the loop's damping opens wide and closes in about 60 ms, a bright burst the
	# recordings fall 10-15 dB from before the string settles.
	p.envelopes = [_keyup(0.02), {stages = [{time_s = 0.0, level = 1.0}, {time_s = float(c.burst_s), level = 0.0, curve = "power", amount = -2.0}],
		sustain = 1, release_s = 0.05}]
	p.mods = [{source = "key", dest = "comb.feedback", amount = float(c.fb_key)},
		{source = "env5", dest = "comb.damp", amount = float(c.burst_oct)}, {source = "key", dest = "cutoff2", amount = float(c.get("pickup_mult_key", 1.0))},
		{source = "velocity", dest = "comb.damp", amount = float(c.vel_damp)}, {source = "velocity", dest = "cutoff", amount = 0.4},
		# Up the neck the pickups hear less of the shortened string's overtones.
		{source = "key", dest = "cutoff", amount = float(c.pickup_key)}]
	if c.has("coupler"):
		# A coupled choir an octave up (the harpsichord's 4'), brought in by the mod wheel.
		p.oscillators.append({shape = "pulse", width = float(c.pick_width), semitones = 12.0, level = 0.0, level_env = 3, drift = 0.0})
		p.mods.append({source = "mod_wheel", dest = "osc5.level", amount = float(c.coupler)})
	else:
		_vibrato(p, 5.5, 0.0, 0.0, 0.25)
	p.velocity_sens = float(c.amp_vs)
	p.polyphony = 12
	var fx := _body_fx(String(c.get("body", "")))
	if c.has("eq"):
		fx.append(c.eq)
	if c.has("fx"):
		for f: Dictionary in c.fx:
			fx.append(f)
	fx.append_array(_amp_fx(String(c.get("amp", ""))))
	if float(c.get("room", 0.0)) > 0.0:
		fx.append(_rev(float(c.room), 0.5, 10.0))
	if c.has("limit_db"):
		# A short, peaky note (the muted guitar's thump) brought to the bank's loudness, or long bright
		# notes piling up (the harpsichord), would peak past full scale: a limiter catches them.
		fx.append({type = "limiter", ceiling_db = float(c.limit_db), release_s = 0.05})
	p.effects = fx
	p.key_levels = c.kl
	p.category = "pluck"
	return p


const _EGUITAR := {stiffness = 0.0003, pick_width = 0.12, pick_noise = 0.02, click_hz = 3000.0, click = 0.05, click_key_db = 5.0, burst_s = 0.04, burst_oct = -3.0, pickup_mult = 7.0, pickup_comb = -0.35, periods = 0.5, pluck_key = 0.4, lift = 0.03, pickup_hz = 7000.0, pickup_q = 1.0, pickup_key = 0.0, hp_hz = 120.0,
	fb = 0.9987, fb_key = 0.009, damp_hz = 6000.0, damp_track = 0.75, vel_damp = 1.0, t60 = 20.0, t60_key = 1.5, release = 0.08, amp_vs = 0.5,
	amp = "clean", room = 0.0, kl = [[36, 5.1], [41, 3.2], [48, 2.2], [53, 1.1], [60, 0.0], [65, -0.1], [72, 0.3], [77, 1.7], [84, 5.0], [89, 6.3], [96, 8.9]]}


## The overdriven guitar: the clean electric's string and pickups (as measured) into a pushed tube amp
## (_amp_fx "overdrive"), whose compression holds the note up as the string fades.
const _OVERDRIVE := {stiffness = 0.0003, pick_width = 0.12, pick_noise = 0.02, click_hz = 3000.0, click = 0.05, click_key_db = 5.0, burst_s = 0.04, burst_oct = -3.0, pickup_mult = 7.0, pickup_comb = -0.35, periods = 0.5, pluck_key = 0.4, lift = 0.03, pickup_hz = 7000.0, pickup_q = 1.0, pickup_key = 0.0, hp_hz = 120.0,
	fb = 0.9987, fb_key = 0.009, damp_hz = 6000.0, damp_track = 0.75, vel_damp = 1.0, t60 = 30.0, t60_key = 1.0, release = 0.08, amp_vs = 0.4,
	amp = "overdrive", room = 0.12, kl = [[36, 5.9], [41, 4.5], [48, 3.0], [53, 1.5], [60, 0.0], [65, -0.4], [72, 0.5], [77, 0.6], [84, 2.7], [89, 4.5], [96, 8.1]]}


## The distortion guitar: the same string into a fuzz and a hard clipper (_amp_fx "distortion").
const _DISTORTION := {stiffness = 0.0003, pick_width = 0.12, pick_noise = 0.02, click_hz = 3000.0, click = 0.05, click_key_db = 5.0, burst_s = 0.04, burst_oct = -3.0, pickup_mult = 7.0, pickup_comb = -0.35, periods = 0.5, pluck_key = 0.4, lift = 0.03, pickup_hz = 7000.0, pickup_q = 1.0, pickup_key = 0.0, hp_hz = 120.0,
	fb = 0.9987, fb_key = 0.009, damp_hz = 6000.0, damp_track = 0.75, vel_damp = 1.0, t60 = 30.0, t60_key = 1.0, release = 0.08, amp_vs = 0.3,
	amp = "distortion", room = 0.1, kl = [[36, 4.8], [41, 3.3], [48, 2.2], [53, 1.3], [60, 0.0], [65, -0.5], [72, 0.3], [77, 1.1], [84, 3.6], [89, 4.3], [96, 5.8]]}


## The palm-muted guitar on the same string (no recording of palm-muted notes; Shinyguitar's dead strokes
## give the attack, 0.5-1.7 kHz at the onset): the palm on the strings by the bridge takes much more
## every pass round the loop and most of the highs (about 40 dB/s off the fundamental at any key:
## `fb_key` makes up for fewer passes a second down the keyboard), so a note is a pitched thump gone in a
## few tenths of a second, the pick up front.
const _MUTED := {stiffness = 0.0003, pick_width = 0.3, pick_noise = 0.02, click_hz = 3000.0, click = 0.06, click_key_db = 5.0, burst_s = 0.04, burst_oct = 0.0, pickup_mult = 7.0, pickup_comb = -0.35, periods = 0.5, pluck_key = 0.4, lift = 0.03, pickup_hz = 4000.0, pickup_q = 1.0, pickup_key = 0.0, hp_hz = 120.0,
	fb = 0.9826, fb_key = 0.0225, damp_hz = 2000.0, damp_track = 0.8, vel_damp = 1.0, t60 = 2.0, t60_key = 0.3, release = 0.05, amp_vs = 0.5,
	amp = "muted", room = 0.08, limit_db = -4.0, kl = [[36, 2.0], [41, 2.0], [48, 1.8], [53, 1.3], [60, 0.0], [65, -1.4], [72, -3.8], [77, -4.5], [84, -5.7], [89, -6.8], [96, -8.0]]}


## The jazz guitar on the same string, measured on Karoryfer's Shinyguitar (an archtop, its magnetic pickup
## recorded direct; CC0, measured only, see docs/plans/gm-v2.md): less stiff than the Emily's strings
## (B 0.00003-0.0002). The pickup alone is bright; the jazz tone is the player's: the tone control
## rolled down (a 1.8 kHz low-pass, `eq`) and a warm amp (_amp_fx "jazz").
const _JAZZ := {stiffness = 0.0001, pick_width = 0.06, pick_noise = 0.02, click_hz = 3000.0, click = 0.05, click_key_db = 5.0, burst_s = 0.04, burst_oct = -1.5, pickup_mult = 7.0, pickup_comb = -0.35, periods = 0.5, pluck_key = 0.4, lift = 0.03, pickup_hz = 9000.0, pickup_q = 1.0, pickup_key = 0.0, hp_hz = 120.0,
	fb = 0.9943, fb_key = 0.003, damp_hz = 11000.0, damp_track = 1.1, vel_damp = 1.0, t60 = 20.0, t60_key = 0.5, release = 0.08, amp_vs = 0.5,
	eq = {type = "filter", mode = "lowpass", cutoff_hz = 1800.0, slope_db = 12.0}, amp = "jazz", room = 0.12, kl = [[36, 1.6], [41, 0.8], [48, 0.3], [53, -0.1], [60, 0.0], [65, 0.2], [72, 1.1], [77, 1.1], [84, 3.2], [89, 5.3], [96, 8.0]]}


## The steel-string acoustic on the same string, measured on the Ovation (E2-B4, one layer, an
## electro-acoustic: measured only, see docs/plans/gm-v2.md): stiffer than nothing but far less than
## the electric's strings (B 0.00002-0.0001); no magnetic pickups (an open top, no notch); the
## fundamental dying 5-25 dB/s (a body that takes energy from it: 40-80 dB/s around G3-A3); bright
## from the middle up (centroid 1.4-3 kHz at 50 ms); the body's resonances.
const _STEEL := {stiffness = 0.00006, wave = "triangle", pick_width = 0.08, pick_noise = 0.1, click_hz = 4000.0, click = 0.02, click_key_db = 3.0, burst_s = 0.04, burst_oct = 0.0,
	pickup_mult = 7.0, pickup_comb = 0.0, periods = 1.0, pluck_key = 0.4, lift = 0.03, pickup_hz = 9000.0, pickup_q = 0.7, pickup_key = -0.3, hp_hz = 80.0,
	fb = 0.9935, fb_key = 0.003, damp_hz = 8000.0, damp_track = 1.0, vel_damp = 1.0, t60 = 20.0, t60_key = 0.8, release = 0.1, amp_vs = 0.5,
	body = "steel", eq = {type = "eq", mid_db = -7.0, mid_hz = 600.0, mid_q = 0.6, high_db = 3.0, high_hz = 3000.0}, amp = "", room = 0.15,
	kl = [[36, 7.1], [41, 4.2], [48, 2.2], [53, 1.0], [60, 0.0], [65, 1.2], [72, 1.4], [77, -0.9], [84, -5.1], [89, -9.4], [96, -12.5]]}


## The nylon-string guitar on the same string (no free recording; from the steel acoustic and what nylon
## changes): far less stiff (B 0.00002), more internal damping (the highs die sooner: a warmer tone), a
## finger's soft pluck (a wide pulse) with little noise, a classical body.
const _NYLON := {stiffness = 0.00002, wave = "pulse", pick_width = 0.25, pick_noise = 0.04, click_hz = 4000.0, click = 0.01, click_key_db = 3.0, burst_s = 0.04, burst_oct = 0.0,
	pickup_mult = 7.0, pickup_comb = 0.0, periods = 0.9, pluck_key = 0.4, lift = 0.03, pickup_hz = 9000.0, pickup_q = 0.7, pickup_key = -0.3, hp_hz = 80.0,
	fb = 0.9935, fb_key = 0.003, damp_hz = 6500.0, damp_track = 1.0, vel_damp = 1.0, t60 = 20.0, t60_key = 0.8, release = 0.1, amp_vs = 0.5,
	body = "nylon", eq = {type = "eq", mid_db = -4.0, mid_hz = 700.0, mid_q = 0.6, high_db = 2.0, high_hz = 3000.0}, amp = "", room = 0.16,
	kl = [[36, 3.9], [41, 1.5], [48, 1.3], [53, -0.2], [60, 0.0], [65, -0.8], [72, -0.9], [77, -1.7], [84, -3.5], [89, -4.7], [96, -4.2]]}


static func _guitar(program: int) -> AKPatch:
	match program:
		24:  # nylon: the string with nylon's damping and a thumb (see _NYLON)
			return _eguitar(_NYLON)
		25:  # steel: measured (see _STEEL)
			return _eguitar(_STEEL)
		26:  # jazz: measured (see _JAZZ), the tone rolled down
			return _eguitar(_JAZZ)
		27:  # clean: measured (see _eguitar), a clean amp's chorus and spring
			return _eguitar(_EGUITAR)
		28:  # muted: the palm on the strings (see _MUTED)
			return _eguitar(_MUTED)
		29:  # overdriven: the clean string into a pushed amp (see _OVERDRIVE)
			return _eguitar(_OVERDRIVE)
		30:  # distortion: the clean string into fuzz and a clipper (see _DISTORTION)
			return _eguitar(_DISTORTION)
		31:  # harmonics: measured on a Taylor's touched harmonics (a short Freesound clip, measured only, see
			# docs/plans/gm-v2.md): nearly a pure tone, the 2nd at -5 to -27 dB, the 3rd -16 to -24, the 4th about
			# -30; the fundamental and 2nd dying 17-28 dB/s, the 3rd and 4th 55-95 (a modal mode's decay_s is a
			# time constant: 8.7 dB); a soft 15 ms rise (the finger leaving the node); an octave above the key.
			var p := _new([{shape = "partials", partials = [{ratio = 1.0, level = 1.0, decay_s = 0.4}, {ratio = 2.0, level = 0.25, decay_s = 0.46},
					{ratio = 3.0, level = 0.1, decay_s = 0.16}, {ratio = 4.0, level = 0.03, decay_s = 0.1}],
					semitones = 12.0, level = 0.7, drift = 0.0, stretch = 0.0003, phase_spread = 1.0},
				_layer(_rcp(&"click", {mode = "band", freq_hz = 3500.0, q = 1.5, decay_s = 0.002}), 0.03, 0.3, {velocity_sens = 0.8}),
				_layer(_rcp(&"click", {mode = "band", freq_hz = 1400.0, q = 4.0, attack_s = 0.004, decay_s = 0.018}), 0.03, 0.5, {level_env = 4})],
				{type = "lowpass", cutoff_hz = 8000.0, q = 0.5}, {attack_s = 0.012, decay_s = 4.0, sustain = 1.0, release_s = 0.6})
			p.envelopes = [_keyup(0.02)]
			p.mods = [{source = "velocity", dest = "cutoff", amount = 0.6}]
			_vibrato(p, 5.5, 0.0, 0.0, 0.3)
			p.velocity_sens = 0.6
			p.polyphony = 12
			p.key_levels = [[36, -1.2], [41, 0.8], [48, -1.0], [53, -0.6], [60, 0.0], [65, -2.0], [72, -1.3], [77, -3.0], [84, -4.2], [89, -3.5], [96, -3.7]]
			# The other strings ringing along (a faint, slow chorus) and the room.
			p.effects = [{type = "chorus", rate_hz = 0.4, depth_ms = 1.2, delay_ms = 8.0, mix = 0.15}, _rev(0.22, 0.7, 20.0)]
			p.category = "pluck"
			return p
	return null


## Electric bass on the guitar's string model (_eguitar), set up as MODO BASS sets its basses up:
## a pluck (finger or pick) at a place on the string, the string's loss and stiffness, two
## pickups at their places, and the amp. See _EBASS_FINGER.
static func _ebass(c: Dictionary) -> AKPatch:
	var p := _eguitar(c)
	# The finger plucks a fixed distance from the bridge, so on a shorter (fretted) string it sits
	# further along it: the pluck's missing partials move down the series up the neck.
	if c.has("pluck_place_key"):
		p.mods.append({source = "key", dest = "osc1.width", amount = float(c.pluck_place_key)})
	if c.has("burst_key"):
		# The fret rattle grows up the neck: env5's burst scaled by the key (octaves from C4, negative
		# below), so the low E's attack is darker and settles sooner than the middle of the neck's.
		p.mods.append({source = "env5", via = "key", dest = "comb.damp", amount = float(c.burst_key)})
	if c.has("pulse_level"):
		p.oscillators[0].level = float(c.pulse_level)
	if c.has("rattle"):
		# The string slapping the fingerboard: a short burst of noise that isn't the string's own
		# period (it bypasses the loop).
		p.oscillators.append(_layer(_rcp(&"click", {mode = "band", freq_hz = float(c.rattle_hz), q = 0.8, attack_s = 0.001, decay_s = float(c.rattle_s)}),
			float(c.rattle), 0.0, {velocity_sens = 1.0}))
	if c.get("fretless", false):
		p.filter.q = float(c.pickup_q) * 1.6
		p.env2 = {attack_s = 0.12, decay_s = 0.9, sustain = 0.25, release_s = 0.15}
		p.mods.append({source = "env2", dest = "cutoff", amount = float(c.mwah)})
		# Each note plucked again (mono: the envelopes restart, where legato carried them on and an
		# overlapping phrase faded out on one pluck), sliding in from the last one.
		p.mode = "mono"
		p.glide_s = 0.04
	p.category = "bass"
	p.polyphony = 8
	return p


## The finger bass, measured on Project16's Rickenbacker 4001 (fingered, recorded direct; CC-BY-NC-SA,
## measured only, see docs/plans/gm-v2.md). Measured, and how the string gets there: the fundamental
## falls 2-5 dB/s and the 5th-10th partials 5-40 dB/s at any key, so the low notes ring 3-5 s (low
## loss, `fb_key` making up for fewer passes a second down the neck; damping set by frequency more than
## by note); each cycle one narrow, rounded bump and a flat stretch (a narrow pluck, no pluck notch,
## rounded by the finger's flesh: a low-pass near 480 Hz at any key, the tone rolling off steeply
## above about 300 Hz, 4 dB/oct on the low E to 18 at the top); a stiffness of B ~0.0001. Centroid
## 300-550 Hz, the same at 50 ms as at 500 ms (no bright attack). The recording's low E has its fundamental 17-20 dB under
## its 3rd-4th (a thin Rickenbacker); this keeps a fuller one, about 7 dB under.
const _EBASS_FINGER := {stiffness = 0.00008, pick_width = 0.1, pluck_place_key = 0.02, pick_noise = 0.01, click_hz = 1500.0, click = 0.02, click_key_db = 3.0, burst_s = 0.05, burst_oct = -3.0,
	pickup_mult = 3.4, pickup_comb = 0.0, pickup_mult_key = 0.4, periods = 1.3, pluck_key = 0.3, lift = 0.04, lift_hz = 900.0, pickup_hz = 480.0, pickup_q = 0.75, pickup_key = 0.1,
	hp_hz = 10.0, fb = 0.9991, fb_key = 0.0028, damp_hz = 8000.0, damp_track = 0.5, vel_damp = 0.3, t60 = 30.0, t60_key = 1.0, release = 0.08, amp_vs = 0.5,
	amp = "bass", room = 0.0, kl = [[28, 0.0], [60, 0.0]]}


## The pick bass, measured on the same Rickenbacker picked: a narrower pluck nearer the bridge and the
## pick's click, brighter at the attack (centroid 400-800 Hz at 50 ms, 300-500 by 500 ms), stiffer to
## the ear (B 0.0001-0.0003 measured).
const _EBASS_PICK := {stiffness = 0.0008, pick_width = 0.19, pluck_place_key = 0.025, pick_noise = 0.15, click_hz = 2800.0, click = 0.1, click_key_db = 3.0, burst_s = 0.05, burst_oct = 0.0,
	pickup_mult = 3.4, pickup_comb = -0.35, pickup_mult_key = 0.4, periods = 0.6, pluck_key = 0.3, lift = 0.04, lift_hz = 900.0, pickup_hz = 1900.0, pickup_q = 0.8, pickup_key = 0.6,
	hp_hz = 30.0, fb = 0.9991, fb_key = 0.0028, damp_hz = 8000.0, damp_track = 0.5, vel_damp = 0.6, t60 = 30.0, t60_key = 1.0, release = 0.08, amp_vs = 0.5,
	amp = "bass", room = 0.0, kl = [[28, 0.0], [60, 0.0]]}


## The slapped bass (thumb), measured on the Rickenbacker's first slap set: the thumb strikes the
## string over the end of the neck and it slaps the frets, a bright rattle of 50-100 ms (centroid
## 1-1.9 kHz at 50 ms in the middle of the neck, darker on the low E: env5 opening the loop's damping,
## scaled by the key, `burst_key`) that settles to a darker note (400-800 Hz), shorter than a fingered
## one, a scooped amp. Its brightness is harmonic with the phases scattered across each cycle, not one
## spike a cycle: the pluck is mostly noise spread over two cycles inside the loop (`pulse_level`,
## `pick_noise`), and the string is stiff enough to spread what spike there is within a cycle or two.
const _EBASS_SLAP := {stiffness = 0.0015, pick_width = 0.12, pluck_place_key = 0.03, pick_noise = 0.4, burst_key = 1.0, pulse_level = 0.4, click_hz = 3500.0, click = 0.15, click_key_db = 3.0, burst_s = 0.1, burst_oct = 3.5,
	pickup_mult = 3.4, pickup_comb = -0.35, pickup_mult_key = 0.4, periods = 2.0, pluck_key = 1.0, lift = 0.04, lift_hz = 900.0, pickup_hz = 3600.0, pickup_q = 0.8, pickup_key = 0.6,
	hp_hz = 60.0, fb = 0.9986, fb_key = 0.0028, damp_hz = 6000.0, damp_track = 0.7, vel_damp = 1.0, t60 = 30.0, t60_key = 1.0, release = 0.08, amp_vs = 0.5,
	amp = "slap", room = 0.0, kl = [[28, 0.0], [60, 0.0]]}


## The popped bass, measured on the Rickenbacker's second slap set: the finger hooks the string and
## pulls it away from the body, a big swing with a strong fundamental, snapping back onto the frets
## (a longer, brighter rattle than the thumb's).
const _EBASS_POP := {stiffness = 0.0015, pick_width = 0.15, pluck_place_key = 0.0, pick_noise = 0.4, burst_key = 1.0, pulse_level = 0.5, click_hz = 4500.0, click = 0.15, click_key_db = 3.0, burst_s = 0.1, burst_oct = 4.0,
	pickup_mult = 3.4, pickup_comb = -0.35, pickup_mult_key = 0.4, periods = 2.0, pluck_key = 1.0, lift = 0.04, lift_hz = 900.0, pickup_hz = 4500.0, pickup_q = 0.8, pickup_key = 0.6,
	hp_hz = 30.0, fb = 0.9986, fb_key = 0.0028, damp_hz = 6000.0, damp_track = 0.7, vel_damp = 1.0, t60 = 30.0, t60_key = 1.0, release = 0.08, amp_vs = 0.5,
	amp = "slap", room = 0.0, kl = [[28, 0.0], [60, 0.0]]}


## The fretless: the finger bass with no frets. The string stops on the fingertip against the
## fingerboard's wood: it buzzes along the board as it rings, a swell of upper partials that comes
## up after the pluck and slowly settles (the "mwah": env2 opening the pickups' low-pass, peakier),
## and the note slides into the next one played legato.
const _EBASS_FRETLESS := {stiffness = 0.00008, pick_width = 0.1, pluck_place_key = 0.02, pick_noise = 0.01, click_hz = 1500.0, click = 0.02, click_key_db = 3.0, burst_s = 0.05, burst_oct = -3.0,
	pickup_mult = 3.4, pickup_comb = 0.0, pickup_mult_key = 0.4, periods = 1.3, pluck_key = 0.3, lift = 0.04, lift_hz = 900.0, pickup_hz = 480.0, pickup_q = 0.75, pickup_key = 0.1,
	hp_hz = 10.0, fb = 0.9991, fb_key = 0.0028, damp_hz = 8000.0, damp_track = 0.5, vel_damp = 0.3, t60 = 30.0, t60_key = 1.0, release = 0.08, amp_vs = 0.5,
	amp = "bass", room = 0.0, fretless = true, mwah = 1.2, kl = [[28, 0.0], [64, 0.0], [84, -5.0], [96, -8.0]]}


## The upright (acoustic) bass, plucked, measured on Karoryfer's Meatbass (a 1958 double bass, CC0,
## measured only): a fat fingertip well up the string (a wide pulse taken in for one full cycle at
## every key, so the cycles come out round rather than a step and a ramp), heavy loss (a 20 dB fall
## in 0.2-1.2 s, the upper partials gone in a few tenths), dark (centroid 130-280 Hz once settled), the
## string's short slap on the fingerboard (`rattle`: noise outside the loop), heard through its body
## and a microphone rather than pickups.
const _UPRIGHT := {stiffness = 0.00008, pick_width = 0.4, pluck_place_key = 0.0, pick_noise = 0.12, rattle = 0.05, rattle_hz = 1800.0, rattle_s = 0.05, click_hz = 1400.0, click = 0.18, click_key_db = 3.0, burst_s = 0.05, burst_oct = 0.0,
	pickup_mult = 3.4, pickup_comb = 0.0, pickup_mult_key = 0.4, periods = 1.0, pluck_key = 1.0, lift = 0.04, lift_hz = 900.0, pickup_hz = 700.0, pickup_q = 0.7, pickup_key = 0.3,
	hp_hz = 30.0, fb = 0.9912, fb_key = 0.012, damp_hz = 2600.0, damp_track = 0.45, vel_damp = 0.3, t60 = 5.0, t60_key = 1.0, release = 0.08, amp_vs = 0.5,
	body = "upright", amp = "", room = 0.0, kl = [[28, 0.0], [60, 0.0]]}


static func _bass(program: int) -> AKPatch:
	match program:
		32: return _ebass(_UPRIGHT)
		33: return _ebass(_EBASS_FINGER)
		34: return _ebass(_EBASS_PICK)
		35: return _ebass(_EBASS_FRETLESS)
		36: return _ebass(_EBASS_SLAP)
		37: return _ebass(_EBASS_POP)
	return null


## Bowed string model (violin, viola, cello, contrabass): a saw (the bowed string's Helmholtz
## motion) with a little narrow pulse (bow pressure's grit), bow hair (pink noise) and a bite of
## scratch at each stroke; a 24 dB low-pass brighter with velocity and aftertouch, swelling with the
## bow; the finger landing a touch flat; delayed vibrato with drift and slop (the mod wheel deepens
## it); a body (resonator: the instrument's air and wood modes and the bridge hill) and a hall.
## A bowed string's body (measured on VSCO-2's violin, viola section, cello section and contrabass,
## CC0, measured only): the violin's modes (its air mode A0 near 275 Hz, the wood's corpus modes near
## 405, 460 and 540 Hz, then narrower ones up to 1.4 kHz, from the violin-acoustics literature), scaled
## by `scale` for the larger instruments (viola about 0.85, cello 0.4, contrabass 0.24), as nine
## narrow EQ peaks and dips (the harmonics come out uneven note to note, and the vibrato sweeping them
## through the peaks makes each one shimmer, as a real string's does); the "bridge hill"
## lift (2.6 kHz on the violin, scaled), the air above 7 kHz cut.
static func _bowed_body(scale: float, depth: float, hill_db: float) -> Array[Dictionary]:
	# Each mode a narrow EQ peak or dip (a resonator crossfades the dry sound away, losing the highs).
	var modes := [[275.0, 6.0, 4.0], [405.0, -4.0, 6.0], [460.0, 5.0, 8.0], [540.0, 4.0, 8.0], [690.0, -5.0, 6.0],
		[830.0, 3.0, 8.0], [1020.0, -2.0, 7.0], [1180.0, 3.0, 8.0], [1420.0, -3.0, 6.0]]
	var fx: Array[Dictionary] = []
	for md: Array in modes:
		fx.append({type = "eq", mid_db = float(md[1]) * depth, mid_hz = float(md[0]) * scale, mid_q = float(md[2])})
	fx.append({type = "eq", low_db = -4.0, low_hz = 250.0 * scale, mid_db = hill_db, mid_hz = 2600.0 * scale * (1.0 + (1.0 - scale) * 0.6), mid_q = 0.9,
		high_db = -4.0, high_hz = 7000.0})
	return fx


static func _bowed(o: Dictionary) -> AKPatch:
	var scale := float(o.get("scale", 1.0))
	# The string: a saw (Helmholtz motion), the bow hair's faint hiss, and the stroke's scratch (white
	# noise, a few tens of ms: before the string locks into its motion the bow slips at random).
	var p := _new([{shape = "saw", level = 0.5}, {shape = "pulse", width = 0.12, cents = 3.0, level = 0.05},
		{shape = "noise", color = "pink", level = float(o.get("hair", 0.012))},
		{shape = "noise", level = float(o.get("scratch", 0.7)), level_env = 3, velocity_sens = 1.0}],
		{type = "lowpass", cutoff_hz = float(o.cutoff), q = 0.6, slope_db = 24.0},
		{attack_s = float(o.attack), decay_s = 0.4, sustain = 0.9, release_s = float(o.get("release", 0.25))})
	p.filter2 = {type = "highpass", cutoff_hz = float(o.hp), q = float(o.get("hp_q", 0.6))}
	if o.has("pre_hp"):
		# The body hardly radiates below its air mode: the lowest string's fundamental comes out weak.
		p.pre_filter = {highpass_hz = float(o.pre_hp)}
	p.env3 = {attack_s = 0.0, decay_s = float(o.get("scratch_s", 0.022)), sustain = 0.0, release_s = 0.05, curve = "exp"}
	p.mods = [{source = "velocity", dest = "cutoff", amount = 0.9}, {source = "key", dest = "cutoff", amount = float(o.get("key_cut", 0.5))},
		{source = "aftertouch", dest = "cutoff", amount = 0.8}, {source = "env3", dest = "pitch", amount = -0.2}]
	_vibrato(p, float(o.get("vib_hz", 5.6)), float(o.get("vib", 0.13)), float(o.get("vib_delay", 0.3)), 0.3)
	# A player's vibrato is never a steady sine: its rate wanders (lfo3, about +-8%) and its depth
	# breathes (lfo4, +-50%); the pitch shivers by a couple of cents (lfo6); at the stroke's start the
	# slips come at random (lfo5, a new pitch every few ms, fading with the scratch), so the first
	# periods are irregular, as a real note's are before the string's motion settles.
	p.lfos = [{shape = "smooth", rate_hz = 1.3}, {shape = "smooth", rate_hz = 0.8}, {shape = "random", rate_hz = 230.0},
		{shape = "smooth", rate_hz = 11.0}]
	p.mods.append({source = "lfo3", dest = "lfo1.rate", amount = 0.22})
	p.mods.append({source = "lfo1", via = "lfo4", dest = "pitch", amount = float(o.get("vib", 0.13)) * 0.5})
	p.mods.append({source = "lfo5", via = "env3", dest = "pitch", amount = float(o.get("slip", 0.9))})
	p.mods.append({source = "lfo6", dest = "pitch", amount = 0.06})
	p.drift = {cents = 4.0, rate_hz = 0.6}
	p.slop = {pitch_cents = 3.0, env_time = 0.1}
	p.velocity_sens = 0.5
	p.polyphony = 8
	p.key_levels = o.get("kl", [])
	p.effects = _bowed_body(scale, float(o.get("body_depth", 0.7)), float(o.get("hill_db", 4.0)))
	# The body's many modes above the signature ones: a dense, irregular response that scatters the
	# harmonics' phases (no spike per period) and makes each harmonic swell and dip on its own as the
	# vibrato sweeps it through the peaks.
	p.effects.push_front({type = "body", low_hz = 200.0 * scale, high_hz = float(o.get("body_hi", 7000.0)), modes = 80, q = float(o.get("body_q", 40.0)),
		spread_db = 6.0, seed = int(o.get("seed", 1)), width = 0.5, wide_hz = float(o.get("wide_hz", 1000.0)), mix = float(o.get("body_mix", 1.0))})
	p.effects.append(_rev(float(o.get("room", 0.22)), 0.8, 18.0))
	p.category = "strings"
	return p


## Pizzicato strings on the guitars' string, measured on VSCO-2's violin section pizzicato (CC0, measured
## only): a fingertip's wide pluck with some flesh noise, a short string that loses a lot every pass
## (a 20 dB fall in 0.1-0.4 s, the upper partials at 150-250 dB/s, nearly a pure tone by 0.6 s), nothing
## under the note. The recording isn't one pluck: the players land over 20-120 ms, left and right
## unrelated. One string here is dry and on time; two slow choruses add the others, 4-60 ms late and a few
## cents off, moving so no two notes line up alike; the violin's body (`body`, its sides different).
const _PIZZ := {stiffness = 0.00008, wave = "pulse", pick_width = 0.45, pick_noise = 0.15, click_hz = 1800.0, click = 0.04, click_key_db = 3.0, burst_s = 0.03, burst_oct = 0.8,
	pickup_mult = 7.0, pickup_comb = 0.0, periods = 1.0, pluck_key = 0.6, lift = 0.0, pickup_hz = 4000.0, pickup_q = 0.7, pickup_key = -0.1, hp_hz = 190.0,
	fb = 0.986, fb_key = 0.0, damp_hz = 1800.0, damp_track = 0.6, vel_damp = 1.0, t60 = 3.0, t60_key = 0.3, release = 0.12, amp_vs = 0.6,
	fx = [{type = "body", low_hz = 200.0, high_hz = 7000.0, modes = 80, q = 10.0, spread_db = 4.0, seed = 19, width = 1.0, mix = 0.7},
		{type = "chorus", rate_hz = 0.05, depth_ms = 40.0, delay_ms = 8.0, voices = 3, mix = 0.6, spread = 0.7},
		{type = "chorus", rate_hz = 0.11, depth_ms = 14.0, delay_ms = 4.0, voices = 2, mix = 0.5, spread = 1.0},
		{type = "reverb", room = 0.6, mix = 0.12, predelay_ms = 15.0}],
	amp = "", room = 0.0, kl = [[48, 4.7], [54, 1.7], [60, 0.0], [66, -0.8], [72, -1.0], [78, -1.2], [84, -1.8], [90, -3.0], [91, -3.4]]}


## Strings family (40-47): the four bowed solos, a tremolo section, pizzicato, harp, timpani.
static func _orchestral(program: int) -> AKPatch:
	match program:
		40: return _bowed({cutoff = 2400.0, hp = 200.0, hp_q = 1.0, pre_hp = 220.0, attack = 0.08, scale = 1.0, vib = 0.2, key_cut = 0.95, hill_db = 2.0, body_depth = 0.9, seed = 1, wide_hz = 2000.0,
			kl = [[55, 5.0], [56, 4.4], [57, 1.2], [60, 0.0], [61, -9.5], [62, -0.8], [67, -2.7], [68, -3.1], [69, -6.5], [70, -3.8], [72, -4.5], [73, -8.1], [74, -5.2], [79, -6.8], [85, -8.4], [91, -9.6]]})
		41: return _bowed({cutoff = 2000.0, key_cut = 0.8, hp = 160.0, pre_hp = 130.0, attack = 0.11, scale = 0.85, vib = 0.18, body_hi = 6000.0, body_mix = 0.85, scratch_s = 0.045, seed = 2,
			kl = [[48, 6.0], [54, 3.0], [55, 2.5], [56, -1.7], [57, 1.5], [60, 0.0], [66, -2.8], [72, -5.2], [78, -7.2], [84, -8.6]]})
		42: return _bowed({cutoff = 1900.0, key_cut = 0.7, hp = 60.0, attack = 0.12, scale = 0.4, vib = 0.16, vib_hz = 5.3, hill_db = 3.0, body_hi = 4500.0, body_q = 25.0, body_mix = 0.8, scratch_s = 0.06, slip = 1.5, seed = 3,
			kl = [[36, 8.9], [42, 6.2], [48, 3.9], [54, 1.9], [58, 0.6], [59, -2.2], [60, 0.0], [66, -1.9], [70, -3.3], [71, -6.9], [72, -4.1], [76, -5.7]]})
		43: return _bowed({cutoff = 1700.0, key_cut = 0.7, hp = 35.0, attack = 0.15, scale = 0.24, vib = 0.08, vib_hz = 4.6, release = 0.35, room = 0.24, hill_db = -2.0, body_hi = 3500.0, body_q = 20.0, body_mix = 0.75, scratch_s = 0.08, hair = 0.03, slip = 1.2, seed = 4,
			kl = [[28, 9.2], [29, 6.0], [30, 8.4], [34, 6.9], [35, 6.6], [36, 3.0], [37, 6.0], [40, 5.2], [46, 3.8], [47, 3.5], [48, -1.9], [49, 3.1], [52, 2.3], [55, 1.5], [56, -2.0], [57, 1.0], [58, 0.7], [60, 0.0]]})
		44:  # tremolo strings: the section, each player's bow reversing fast and unevenly
			var p := _section({attack = 0.1, release = 0.5, cutoff = 1900.0, vib = 0.05, hair = 0.05, kl = _SECTION_KL})
			p.lfos.append_array([{shape = "smooth", rate_hz = 13.0}, {shape = "triangle", rate_hz = 12.0}])
			p.mods.append({source = "lfo7", dest = "amp", amount = 0.35})
			p.mods.append({source = "lfo8", dest = "amp", amount = 0.25})
			p.mods.append({source = "lfo8", dest = "osc4.level", amount = 0.03})
			return p
		45:  # pizzicato: a section plucking the guitars' string (see _PIZZ)
			var p := _eguitar(_PIZZ)
			p.slop = {pitch_cents = 6.0, env_time = 0.15, level_db = 1.0}
			return p
		46:  # harp: finger plucks ringing long (no dampers but the hand), a soundbox, a hall
			# Measured on VSCO-2's concert harp: a 20 dB fall in 0.9-1.7 s in the middle, 0.3-0.6 s at the top.
			var p := _string({fb = 0.9982, damp = 2800.0, damp_track = 0.8, wave = "triangle", periods = 1.3, noise = 0.02, pick = [1500.0, 0.05], fret = 0.0,
				cutoff = 5000.0, decay = 8.0, release = 1.6, vel_sens = 0.7, vel_bright = 0.8, room = 0.0, category = "pluck"})
			p.effects = [{type = "resonator", freq1_hz = 150.0, freq2_hz = 320.0, freq3_hz = 900.0, q1 = 2.0, q2 = 2.0, q3 = 1.5, mix = 0.25},
				{type = "eq", low_db = 1.0, low_hz = 120.0, high_db = -2.0, high_hz = 6000.0}, _rev(0.28, 0.85, 20.0)]
			p.polyphony = 24
			return p
		47:
			return _timpani()
	return null


## Timpani: a tuned membrane's modes (the kettle's air pulls the head's modes near 1 : 1.5 : 2 :
## 2.44 : 2.94, so it has a pitch), a short low thud (the head's fundamental mode, damped by the
## kettle), a felt mallet's strike, the pitch a little sharp at the strike settling as the head
## relaxes; velocity brings the upper modes and the thud; a hall. The mod wheel is a harder mallet.
static func _timpani() -> AKPatch:
	# Measured on VCSL's timpani (eight drums at several tunings, CC0, measured only): the modes at 1,
	# 1.47, 1.93, 2.38, 2.65, 3.15 and 3.65 times the principal; a loud, bright strike (1-2.3 kHz at
	# 30 ms) falling about 15 dB in 0.2 s, then the ring fading about 10 dB/s.
	var p := _new([{shape = "modal", modes = _modes([[1.0, 1.0], [1.47, 0.55], [1.93, 0.4], [2.38, 0.28], [2.65, 0.15], [3.15, 0.12], [3.65, 0.06]]),
			decay_s = 0.9, damping = 0.9, level = 0.3, drift = 0.0},
		{shape = "modal", modes = _modes([[0.62, 1.0, 0.1], [1.47, 0.5, 0.15], [2.38, 0.5, 0.1], [3.15, 0.4, 0.06], [4.2, 0.3, 0.04], [5.3, 0.2, 0.03]]),
			level = 0.9, velocity_sens = 1.0, drift = 0.0},
		_layer(_rcp(&"click", {mode = "low", freq_hz = 1500.0, q = 0.8, attack_s = 0.001, decay_s = 0.015, body_hz = 70.0, body = 0.6}), 0.45, 0.2, {velocity_sens = 0.8})],
		{type = "lowpass", cutoff_hz = 3500.0, q = 0.6}, {attack_s = 0.001, decay_s = 4.0, sustain = 0.0, release_s = 1.2, curve = "exp"})
	p.env2 = {attack_s = 0.0, decay_s = 0.15, sustain = 0.0, release_s = 0.1, curve = "exp"}
	p.mods = [{source = "env2", dest = "pitch", amount = 0.35}, {source = "env2", via = "velocity", dest = "pitch", amount = 0.25},
		{source = "velocity", dest = "cutoff", amount = 1.3}, {source = "mod_wheel", dest = "cutoff", amount = 1.2}]
	p.velocity_sens = 0.75
	p.polyphony = 8
	p.effects = [{type = "eq", low_db = 2.0, low_hz = 90.0, mid_db = -2.0, mid_hz = 500.0, mid_q = 0.8}, _rev(0.28, 0.86, 20.0)]
	p.category = "perc"
	return p


## Voices model (52-55): a buzzy source (a stacked saw and a pulse: the glottis) through two formant
## filters in parallel, a tenor's and a soprano's, the source's level crossfading from one to the
## other up the keyboard (men low, women high); breath, delayed vibrato with drift, slop, ensemble
## and a hall. `vowel` 0 a .. 1 u; the mod wheel moves the vowel.
static func _choir(o: Dictionary) -> AKPatch:
	var stack := int(o.get("stack", 3))
	var low_ks := {break_key = 60, left_db_oct = 0.0, right_db_oct = -9.0, left_curve = "lin", right_curve = "lin"}
	var high_ks := {break_key = 60, left_db_oct = -9.0, right_db_oct = 0.0, left_curve = "lin", right_curve = "lin"}
	var wave := String(o.get("wave", "saw"))
	var p := _new([{shape = wave, level = 0.45, stack = stack, stack_cents = float(o.get("spread_cents", 14.0)), filter = "1", key_scaling = low_ks, width = 0.3},
		{shape = wave, level = 0.45, stack = stack, stack_cents = float(o.get("spread_cents", 14.0)), filter = "2", key_scaling = high_ks, width = 0.3},
		{shape = "noise", color = "pink", level = float(o.get("breath", 0.025))}],
		{type = "formant", vowel = float(o.vowel), formant_set = "tenor", formant_shift = 0.0, formant_q = float(o.get("q", 1.0))},
		{attack_s = float(o.get("attack", 0.3)), decay_s = 0.6, sustain = 0.9, release_s = float(o.get("release", 0.5))})
	p.filter2 = {type = "formant", vowel = float(o.vowel), formant_set = "soprano", formant_shift = 0.0, formant_q = float(o.get("q", 1.0))}
	p.filter_routing = "parallel"
	p.unison = int(o.get("unison", 2))
	p.detune_cents = 10.0
	p.spread = 0.8
	p.lfo2 = {shape = "smooth", rate_hz = 0.25, free = true}
	p.mods = [{source = "lfo2", dest = "vowel", amount = 0.06}, {source = "lfo2", dest = "vowel2", amount = 0.06},
		{source = "mod_wheel", dest = "vowel", amount = float(o.get("wheel", 0.5))}, {source = "mod_wheel", dest = "vowel2", amount = float(o.get("wheel", 0.5))}]
	_vibrato(p, float(o.get("vib_hz", 5.0)), float(o.get("vib", 0.1)), 0.4, 0.0)
	p.drift = {cents = 5.0, rate_hz = 0.4}
	p.slop = {pitch_cents = 6.0, env_time = 0.15, level_db = 1.0}
	p.velocity_sens = 0.4
	p.polyphony = 16
	p.key_levels = o.get("keys", [[36, 4.0], [60, 0.0], [84, 8.0], [108, 12.0]])
	var fx: Array[Dictionary] = []
	if o.has("ensemble"):
		fx.append({type = "ensemble", slow_hz = 0.5, slow_depth = 0.5, fast_hz = 5.5, fast_depth = 0.2, mix = float(o.ensemble)})
	fx.append({type = "eq", low_db = -2.0, low_hz = 140.0, high_db = float(o.get("air", 0.0)), high_hz = 7000.0})
	fx.append(_rev(float(o.get("room", 0.3)), 0.88, 25.0))
	p.effects = fx
	p.category = "voice"
	return p


## Singers (choir 52, voice 53), measured on VocalSet's 20 trained singers holding ah, oh and oo (CC BY 4.0,
## measured only). Three groups, each with its own vibrato (theirs: 5.2 Hz, +-28 cents held straight, +-65-75
## singing out, the rate wandering 15-20%; a choir's blend takes about the straight singers'), tuning, place
## and entry; the low voices through a tenor's formants, the high through a soprano's, crossing at C4. `eqs`
## bring the vowel to the measured one: on ah the first two formants run together (800-1100 Hz) with a
## steep fall to 1.6 kHz; oo is nearly all fundamental, 25-40 dB down from 1.3 kHz. Breath, more at the start.
static func _singers(o: Dictionary) -> AKPatch:
	var ks := [{break_key = 60, left_db_oct = 0.0, right_db_oct = -9.0, left_curve = "lin", right_curve = "lin"},
		{break_key = 60, left_db_oct = -9.0, right_db_oct = 0.0, left_curve = "lin", right_curve = "lin"}]
	var wave := String(o.get("wave", "saw"))
	var oscs := []
	# Three groups of singers; the low voices of each through filter 1 (tenor), the high through filter 2 (soprano).
	for g in 3:
		for r in 2:
			var d := {shape = wave, level = 0.27, cents = [0.0, -7.0, 6.0][g], pan = [0.0, -0.5, 0.5][g], filter = str(r + 1), key_scaling = ks[r], width = 0.3}
			if g > 0:
				d.level_env = [0, 2, 4][g]
			oscs.append(d)
	oscs.append({shape = "noise", color = "pink", level = float(o.get("breath", 0.03))})
	oscs.append({shape = "noise", color = "pink", level = float(o.get("onset", 0.12)), level_env = 3})
	var att := float(o.get("attack", 0.25))
	var rel := float(o.get("release", 0.5))
	var p := _new(oscs, {type = "formant", vowel = float(o.vowel), formant_set = "tenor", formant_shift = 0.0, formant_q = float(o.get("q", 1.0))},
		{attack_s = att, decay_s = 0.6, sustain = 0.9, release_s = rel})
	p.filter2 = {type = "formant", vowel = float(o.vowel), formant_set = "soprano", formant_shift = 0.0, formant_q = float(o.get("q", 1.0))}
	p.filter_routing = "parallel"
	p.unison = int(o.get("unison", 2))
	p.detune_cents = 14.0
	p.spread = 0.9
	p.env2 = {stages = [{time_s = att * 0.8, level = 1.0}], start = 0.0, delay_s = 0.03, sustain = 1, release_s = rel}
	p.env3 = {attack_s = 0.03, decay_s = 0.15, sustain = 0.0, release_s = 0.1, curve = "exp"}
	p.envelopes = [{stages = [{time_s = att * 1.1, level = 1.0}], start = 0.0, delay_s = 0.07, sustain = 1, release_s = rel}]
	var vib := float(o.get("vib", 0.25))
	p.lfo1 = {shape = "sine", rate_hz = 5.2, delay_s = 0.5}
	p.lfo2 = {shape = "smooth", rate_hz = 0.25, free = true}
	p.lfos = [{shape = "sine", rate_hz = 5.7, delay_s = 0.7, phase = 0.4}, {shape = "sine", rate_hz = 4.7, delay_s = 0.4, phase = 0.7},
		{shape = "smooth", rate_hz = 1.3}, {shape = "smooth", rate_hz = 0.9}, {shape = "smooth", rate_hz = 7.0}]
	var wheel := float(o.get("wheel", 0.5))
	p.mods = [{source = "lfo2", dest = "vowel", amount = 0.03}, {source = "lfo2", dest = "vowel2", amount = 0.03},
		{source = "mod_wheel", dest = "vowel", amount = wheel}, {source = "mod_wheel", dest = "vowel2", amount = wheel},
		{source = "lfo5", dest = "lfo1.rate", amount = 0.25}, {source = "lfo6", dest = "lfo3.rate", amount = 0.25}, {source = "lfo5", dest = "lfo4.rate", amount = -0.25},
		{source = "lfo7", dest = "pitch", amount = 0.05}]
	for g in 3:
		for r in 2:
			var n := g * 2 + r + 1
			p.mods.append({source = ["lfo1", "lfo3", "lfo4"][g], dest = "osc%d.pitch" % n, amount = vib * [1.0, 1.2, 0.8][g]})
			p.mods.append({source = ["lfo5", "lfo6", "lfo6"][g], dest = "osc%d.level" % n, amount = [0.08, 0.08, -0.08][g]})
	p.drift = {cents = 8.0, rate_hz = 0.7}
	p.slop = {pitch_cents = 6.0, env_time = 0.15, level_db = 1.0}
	p.velocity_sens = 0.4
	p.polyphony = 16
	p.key_levels = o.get("kl", [])
	var fx: Array[Dictionary] = []
	for e: Dictionary in o.get("eqs", []):
		fx.append(e)
	fx.append(_rev(float(o.get("room", 0.3)), 0.88, 25.0))
	p.effects = fx
	p.category = "voice"
	return p


static func _voices(program: int) -> AKPatch:
	match program:
		52: return _singers({vowel = 0.0, room = 0.32,
			kl = [[36, 8.8], [38, 8.7], [40, 8.4], [42, 7.2], [44, 6.7], [46, 6.2], [48, 4.7], [50, 4.8], [52, 3.8], [54, 4.4], [56, 1.2], [58, 2.9], [60, 0.0], [62, 0.1], [64, -0.4], [66, -0.7], [68, -1.3], [70, 5.4], [72, 6.5], [74, 2.0], [76, -0.7], [78, -5.6], [80, -6.6], [82, 1.8], [84, 8.4], [86, -0.0], [88, 4.8], [90, 10.6], [92, 13.5], [94, 16.1], [96, 16.1]],
			eqs = [{type = "eq", mid_db = 7.0, mid_hz = 950.0, mid_q = 1.4, low_db = -1.0, low_hz = 140.0, high_db = -2.0, high_hz = 6000.0},
			{type = "eq", mid_db = -5.0, mid_hz = 1750.0, mid_q = 1.2}]})
		53: return _singers({vowel = 0.88, wave = "pulse", q = 1.15, attack = 0.3, room = 0.32, vib = 0.22,
			kl = [[36, 3.6], [38, -0.1], [40, 2.9], [42, 2.1], [44, 5.4], [46, 5.2], [48, 3.8], [50, 2.0], [52, -3.0], [54, -9.1], [56, -5.2], [58, 0.6], [60, 0.0], [62, -3.1], [64, -7.6], [66, -13.1], [68, -10.5], [70, -3.0], [72, 2.8], [74, 7.6], [76, 11.8], [78, 3.6], [80, 6.0], [82, 11.2], [84, 15.2], [86, 18.5], [88, 19.8], [90, 21.1], [92, 21.4], [94, 21.7], [96, 22.3]],
			eqs = [{type = "filter", mode = "lowpass", cutoff_hz = 900.0, slope_db = 6.0},
			{type = "eq", mid_db = -6.0, mid_hz = 3200.0, mid_q = 1.5, low_db = -1.0, low_hz = 140.0}, {type = "eq", mid_db = -6.0, mid_hz = 1400.0, mid_q = 1.5}]})
		54:  # synth voice: a vocoder-ish robot choir: wide unison, no vibrato, a fast ensemble, the vowel on an envelope
			var p := _choir({vowel = 0.15, stack = 2, unison = 3, breath = 0.0, attack = 0.08, q = 0.9, ensemble = 0.5, room = 0.22, vib = 0.0, wheel = 0.7, air = 2.0, spread_cents = 20.0, keys = [[36, 2.0], [60, 0.0], [84, -1.0], [108, -4.0]]})
			p.drift = {}
			p.slop = {}
			# The carrier itself, under the formants: steadier across the keyboard, more machine.
			p.oscillators.append({shape = "saw", level = 0.1, filter = "none"})
			p.env2 = {attack_s = 0.0, decay_s = 0.5, sustain = 0.3, release_s = 0.3, curve = "exp"}
			p.mods.append({source = "env2", dest = "vowel", amount = 0.35})
			p.mods.append({source = "env2", dest = "vowel2", amount = 0.35})
			return p
		55:
			return _orchestra_hit()
	return null


## Orchestra hit: an original tutti stab (no free recording; the famous one is sampled from a record), built
## from this bank's own parts: strings and brass across three octaves on the root and fifth (so it fits a major
## or a minor chord), the brass opening and closing fast, a second group 12 ms behind the first as players
## are, the measured timpani's modes and a falling thump under it, a crash of noise, the sections' body, all
## played short (held 0.2 s, gone by 0.45) into a big hall.
static func _orchestra_hit() -> AKPatch:
	var oscs := []
	# semitones, level, pan, group (the second comes in late)
	for v: Array in [[0.0, 0.36, -0.3, 0], [7.0, 0.26, 0.35, 1], [12.0, 0.28, 0.2, 0], [19.0, 0.14, -0.5, 1], [-12.0, 0.36, 0.1, 1], [24.0, 0.12, -0.4, 0]]:
		var d := {shape = "saw", semitones = v[0], level = v[1], pan = v[2], filter = "1"}
		if v[3] == 1:
			d.level_env = 4
		oscs.append(d)
	oscs.append({shape = "noise", level = 0.2, level_env = 3, filter = "2"})
	oscs.append({shape = "modal", modes = _modes([[0.62, 1.0, 0.1], [1.0, 0.8, 0.35], [1.47, 0.5, 0.2], [1.93, 0.3, 0.15], [2.38, 0.4, 0.1], [3.15, 0.3, 0.06], [4.2, 0.2, 0.04]]),
		semitones = -12.0, level = 0.9, filter = "none", drift = 0.0})
	oscs.append({shape = "sine", semitones = -24.0, level = 0.35, level_env = 3, filter = "none", drift = 0.0})
	var p := _new(oscs, {type = "ladder", cutoff_hz = 900.0, resonance = 0.08, drive = 1.5},
		{stages = [{time_s = 0.012, level = 1.0}, {time_s = 0.2, level = 0.6}, {time_s = 0.25, level = 0.0, curve = "power", amount = -2.0}], sustain = -1, release_s = 0.2})
	p.filter2 = {type = "highpass", cutoff_hz = 4000.0, q = 0.7}
	p.filter_routing = "parallel"
	p.unison = 2
	p.detune_cents = 14.0
	p.spread = 0.8
	p.env2 = {attack_s = 0.018, decay_s = 0.25, sustain = 0.0, release_s = 0.2, curve = "exp"}
	p.env3 = {attack_s = 0.0, decay_s = 0.16, sustain = 0.0, release_s = 0.1, curve = "exp"}
	p.envelopes = [{stages = [{time_s = 0.02, level = 1.0}], start = 0.0, delay_s = 0.012, sustain = 1, release_s = 0.2}]
	p.mods = [{source = "env2", dest = "cutoff", amount = 2.6}, {source = "velocity", dest = "cutoff", amount = 1.0},
		{source = "env3", dest = "osc9.pitch", amount = 12.0}, {source = "key", dest = "cutoff", amount = 0.4}, {source = "mod_wheel", dest = "cutoff", amount = 1.0}]
	p.drift = {cents = 5.0, rate_hz = 2.0}
	p.slop = {pitch_cents = 4.0, env_time = 0.1}
	p.velocity_sens = 0.6
	p.polyphony = 8
	p.effects = [{type = "body", low_hz = 130.0, high_hz = 8000.0, modes = 96, q = 14.0, spread_db = 5.0, seed = 377, width = 1.0, mix = 0.6},
		{type = "eq", low_db = 2.0, low_hz = 100.0, mid_db = 2.0, mid_hz = 1500.0, mid_q = 0.8}, _rev(0.38, 0.9, 20.0),
		# A short, peaky sound: several at once would pass full scale.
		{type = "limiter", ceiling_db = -1.5, release_s = 0.05}]
	p.category = "brass"
	return p


## What the reeds share, on top of _wind's defaults: steadier than the brass (the breath moves them 0.15-0.5 dB),
## quicker to their level, the scoop smaller and either way.
const _REED := {category = "woodwind", vary = 1.0, speak = 0.85, grow_s = 0.12, scoop = 0.2, move = 0.12, bell = 0.35, bell_db = 6.0, bloom = 0.5, bright_s = 0.04, edge_wave = "saw", puff = 0.25, breath = 0.025, breath_move = 0.4, release = 0.07, room = 0.16}


## Wind instruments blown through lips or a reed (trumpet 56, trombone 57, tuba 58, harmon-muted trumpet 59,
## horn 60 on VSCO-2; the reeds 64-71 on VSCO-2, VCSL, Weresax and Bear Sax: all CC0, measured only), each soft
## to loud.
## The source and the bell: the lips let one short puff through a cycle, a narrow pulse, every harmonic alike
## (a reed's beating edge much the same; a clarinet's bore keeps the odd harmonics, a square, to its register
## break: `even`). They pass level up to a break that hardly follows the note (loud trumpet about 1.4 kHz,
## trombone 0.9, horn and tuba 0.6, saxes 0.6-0.8, oboe 1.2, bassoon 0.5) and fall off above. On brass the break rises
## with loudness; on a sax it is the buzz above it, `edge`, a level shelf to 5 kHz that thins out up the keyboard
## (`edge_key`); the double reeds hardly change.
## The player: a note starts off pitch with a puff of breath gone in 30 ms and locks in within 100; loud at once
## and bright a little later, growing into its level.
static func _wind(o: Dictionary) -> AKPatch:
	var att := float(o.attack)
	var oscs := [{shape = "pulse", width = float(o.get("width", 0.05)), level = 1.0, drift = 0.0},
		{shape = "noise", color = "pink", level = float(o.get("breath", 0.02))},
		{shape = "noise", color = String(o.get("puff_color", "pink")), level = float(o.get("puff", 0.35)), level_env = 3, velocity_sens = 0.5, filter = String(o.get("puff_path", "1"))},
		{shape = String(o.get("edge_wave", "pulse")), width = float(o.get("width", 0.05)), level = float(o.get("edge_soft", 0.0)), drift = 0.0, filter = "2"}]
	if float(o.get("hum_s", 0.0)) > 0.0:
		oscs[3].level_env = 2   # the buzz snaps on with the rest
	if o.has("edge_key"):
		# The buzz thins out above the register break.
		oscs[3].key_scaling = {break_key = int(o.edge_key[0]), left_db_oct = 0.0, right_db_oct = float(o.edge_key[1]), left_curve = "lin", right_curve = "lin"}
	if o.has("even"):
		# A clarinet's bore gives odd harmonics alone in its low register; over the break the even ones come in.
		oscs.append({shape = "saw", level = float(o.even), drift = 0.0, key_scaling = {break_key = 76, left_db_oct = -22.0, right_db_oct = 0.0, left_curve = "lin", right_curve = "lin"}})
	if o.has("bark"):
		# The brassy middle of a tongued sax: a burst of the harmonics that fall near 400-1200 Hz, over the first 100 ms.
		var ps: Array = []
		for b: Array in o.bark:
			ps.append({ratio = float(b[0]), level = float(b[1])})
		oscs.append({shape = "partials", partials = ps, level = float(o.bark_level), level_env = 5, velocity_sens = 1.0, drift = 0.0, filter = "2"})
	var p := _new(oscs,
		{type = "lowpass", cutoff_hz = float(o.cutoff), q = float(o.get("q", 0.75)), slope_db = float(o.get("slope", 24.0))},
		{stages = [{time_s = att, level = float(o.get("speak", 0.76)), curve = "power", amount = 0.5}, {time_s = float(o.get("grow_s", 0.2)), level = 1.0}], sustain = 1,
			release_s = float(o.get("release", 0.1)), time_velocity = float(o.get("soft_slow", 0.3))})
	p.filter2 = {type = "highpass", cutoff_hz = float(o.hp), q = float(o.get("hp_q", 0.7)), slope_db = float(o.get("hp_slope", 12.0))}
	# The brightness: none, then all at once. A softly blown reed hums almost a pure tone until it starts to beat
	# against its mouthpiece, and the buzz snaps on within 10 ms; tongued hard it is there from the first cycle.
	p.env2 = {stages = [{time_s = float(o.get("hum_s", 0.0)), level = float(o.get("bright_start", 0.0))}, {time_s = float(o.get("bright_s", 0.08)), level = 1.0, curve = "power", amount = 0.3}, {time_s = 0.5, level = 0.85}],
		start = float(o.get("bright_start", 0.0)), sustain = 2, release_s = 0.12, time_velocity = float(o.get("hum_soft", 0.0))}
	p.env3 = {attack_s = 0.003, decay_s = float(o.get("puff_s", 0.03)), sustain = 0.0, release_s = 0.05, curve = "exp"}
	# The honk of a tongued note (env4: held a cycle or two, gone by 60 ms), by how hard it is played: off pitch,
	# the fundamental held back and the middle pushed forward, rough (no two cycles alike); then the level runs
	# over and settles by 100 ms (env5).
	p.envelopes = [{stages = [{time_s = float(o.get("honk_hold", 0.0)), level = 1.0}, {time_s = float(o.get("scoop_s", 0.1)), level = 0.0, curve = "power", amount = float(o.get("scoop_curve", -1.0))}], start = 1.0, sustain = 1, release_s = 0.05},
		{stages = [{time_s = 0.03, level = 1.0}, {time_s = 0.08, level = 0.0}], start = 1.0, sustain = 1, release_s = 0.05}]
	var bloom := float(o.get("bloom", 1.2))
	p.mods = [{source = "env2", dest = "cutoff", amount = bloom}, {source = "velocity", dest = "cutoff", amount = float(o.get("vel_cut", 2.2))},
		{source = "key", dest = "cutoff", amount = float(o.get("key_cut", 0.35))}, {source = "aftertouch", dest = "cutoff", amount = 1.0},
		{source = "env4", dest = "pitch", amount = -float(o.get("scoop", 0.6))}]
	p.mods.append({source = "velocity", via = "velocity", via2 = "env2", dest = "osc4.level", amount = float(o.get("edge", 0.08))})
	# No two notes start alike (the recordings' trumpet: 19 to 71 ms to speak, the pitch 70 cents flat to 5
	# sharp): each note its own speed, scoop, breath and brightness (lfo7 and lfo8 hold one random value a note).
	p.lfos = [{shape = "smooth", rate_hz = 1.2}, {shape = "smooth", rate_hz = 0.8}, {shape = "smooth", rate_hz = 9.0},
		{shape = "random", rate_hz = 400.0}, {shape = "random", rate_hz = 0.02}, {shape = "random", rate_hz = 0.02}]
	p.mods.append_array([{source = "random", dest = "env1.time", amount = float(o.get("vary", 0.4))}, 
		{source = "env4", via = "lfo7", dest = "pitch", amount = float(o.get("scoop", 0.6)) * 1.7}, {source = "lfo8", dest = "osc3.level", amount = 0.2},
		{source = "lfo8", dest = "cutoff", amount = 0.12}])
	# The breath: a slow swell and ebb of level and brightness together (theirs 0.4-0.9 dB, 40-95 cents).
	var breath_move := float(o.get("breath_move", 1.0))
	p.lfo2 = {shape = "smooth", rate_hz = 0.9}
	p.mods.append_array([{source = "lfo2", dest = "amp", amount = 0.11 * breath_move}, {source = "lfo2", dest = "cutoff", amount = 0.3 * breath_move}])
	# The lips: no two cycles alike in length (0.1-0.5%) or strength (0.1-0.25 dB).
	var lips := float(o.get("lips", 1.0))
	p.mods.append_array([{source = "lfo6", dest = "pitch", amount = 0.06 * lips}, {source = "lfo6", dest = "osc1.level", amount = 0.02 * lips},
		{source = "lfo5", dest = "cutoff", amount = 0.16}])
	# Held notes are plain; vibrato comes late and small, and is a swing of level and brightness more than
	# pitch, as the players'. The wheel brings it up (and blows a little harder).
	var vib := float(o.get("vib", 0.03))
	if float(o.get("honk", 0.0)) > 0.0:
		var honk := float(o.honk)
		# On a sax the tone stays forward well after the pitch has arrived (the recordings: to 65 ms and more).
		var tone_env := String(o.get("honk_tone", "env4"))
		p.mods.append_array([{source = "env4", via = "velocity", dest = "pitch", amount = -honk * float(o.get("honk_st", 0.8))}, {source = tone_env, via = "velocity", dest = "cutoff", amount = honk * float(o.get("honk_cut", 0.4))},
			{source = tone_env, via = "velocity", dest = "cutoff2", amount = honk * float(o.get("honk_thin", 0.9))}, {source = tone_env, via = "velocity", dest = "osc4.level", amount = honk * float(o.get("honk_edge", 0.15))},
			{source = tone_env, via = "velocity", dest = "q", amount = honk * float(o.get("honk_nasal", 0.0))},
			{source = "lfo6", via = "env4", dest = "pitch", amount = honk * float(o.get("honk_rough", 0.6))}, {source = "env5", via = "velocity", dest = "amp", amount = honk * float(o.get("honk_over", 0.35))}])
	var wheel_vib := 0.4 if o.has("growl") else 1.0   # the growl is the wheel's there
	p.lfo1 = {shape = "sine", rate_hz = float(o.get("vib_hz", 5.8)), delay_s = float(o.get("vib_delay", 0.9))}
	p.mods.append_array([{source = "lfo3", dest = "lfo1.rate", amount = 0.2},
		{source = "lfo1", via = "mod_wheel", dest = "pitch", amount = 0.12 * wheel_vib}, {source = "lfo1", via = "mod_wheel", dest = "amp", amount = 0.12 * wheel_vib},
		{source = "lfo1", via = "mod_wheel", dest = "cutoff", amount = 0.2 * wheel_vib}, {source = "mod_wheel", dest = "cutoff", amount = 0.3}])
	if vib > 0.0:
		p.mods.append_array([{source = "lfo1", dest = "pitch", amount = vib}, {source = "lfo1", via = "lfo4", dest = "pitch", amount = vib * 0.6},
			{source = "lfo1", dest = "amp", amount = vib * 1.0}, {source = "lfo1", dest = "cutoff", amount = vib * 2.0}])
	p.drift = {cents = 3.0, rate_hz = 0.5}
	p.slop = {pitch_cents = 4.0, env_time = 0.15, cutoff_octaves = 0.08, level_db = 0.8}
	p.velocity_sens = 0.6
	p.polyphony = 8
	p.key_levels = o.get("kl", [])
	var fx: Array[Dictionary] = []
	if o.has("top_hz"):
		fx.append({type = "filter", mode = "lowpass", cutoff_hz = float(o.top_hz), slope_db = 12.0})
	for e: Dictionary in o.get("eqs", []):
		fx.append(e)
	fx.append({type = "body", low_hz = float(o.hp), high_hz = 9000.0, modes = 64, q = 8.0, spread_db = float(o.get("bell_db", 4.0)), seed = int(o.get("seed", 1)), width = 0.6, mix = float(o.get("bell", 0.25))})
	# The player moves a little before the microphone: a faint reflection sliding past, each harmonic rising
	# and falling on its own (theirs 1-2.5 dB).
	fx.append({type = "chorus", rate_hz = 0.11, depth_ms = 5.0, delay_ms = 6.0, voices = 2, spread = 0.5, mix = float(o.get("move", 0.22))})
	if o.has("growl"):
		# The player humming into the horn: a rasp brought in by the mod wheel.
		fx.append({type = "growl", rate_hz = 38.0, depth = 0.7, jitter = 0.5, mix = 0.0})
		p.mods.append({source = "mod_wheel", dest = "fx%d.mix" % fx.size(), amount = float(o.growl)})
	fx.append(_rev(float(o.get("room", 0.18)), 0.75, 15.0))
	p.effects = fx
	p.category = String(o.get("category", "brass"))
	return p


static func _solo_brass(program: int) -> AKPatch:
	match program:
		56: return _wind({cutoff = 270.0, attack = 0.012, speak = 0.8, vary = 0.6, lips = 1.7, hp = 150.0, width = 0.035, edge = 0.06, key_cut = 0.0, honk = 1.0, honk_st = 0.1, honk_cut = 0.4, honk_thin = 1.0, honk_edge = 0.03, honk_rough = 0.5, honk_over = 0.15, bright_s = 0.018, hum_soft = 1.8, scoop_s = 0.06, soft_slow = 0.8, puff = 0.5, scoop = 0.3, bright_start = 0.45, seed = 1, kl = [[52, 0.0], [60, 0.0], [88, 7.0]]})
		57: return _wind({cutoff = 185.0, attack = 0.026, hp = 170.0, edge = 0.015, key_cut = 0.1, scoop = 0.35, vib = 0.025, lips = 0.6, room = 0.2, honk = 1.0, honk_st = 0.15, honk_cut = 0.7, honk_thin = 0.0, honk_edge = 0.02, honk_rough = 0.6, honk_over = 0.15, bright_s = 0.04, hum_soft = 1.2, soft_slow = 0.8, puff = 0.5, seed = 2, kl = [[36, 0.0], [48, 0.0], [76, 7.0]]})
		58: return _wind({cutoff = 125.0, attack = 0.035, lips = 1.6, breath_move = 0.7, move = 0.16, hp = 55.0, edge = 0.01, key_cut = 0.25, vel_cut = 2.4, scoop = 0.3, vib = 0.0, speak = 0.58, grow_s = 0.3, release = 0.16, honk = 1.0, honk_st = 0.0, honk_cut = 0.3, honk_thin = 0.0, honk_edge = 0.01, honk_rough = 1.0, honk_over = 0.1, bright_s = 0.05, hum_soft = 1.0, soft_slow = 0.6, puff = 0.5, bright_start = 0.3, seed = 3, kl = [[26, 0.0], [40, 0.0], [64, 5.0]]})
		59:  # a harmon mute: the fundamental, a hole to 1.5 kHz, then the buzz at 2-3 kHz and 5; the wheel opens it
			return _wind({cutoff = 480.0, attack = 0.01, lips = 1.4, breath_move = 0.7, move = 0.12, hp = 150.0, width = 0.03, edge = 0.08, key_cut = 0.2, vel_cut = 2.6, bell = 0.4, honk = 1.0, honk_st = 0.1, honk_cut = 0.3, honk_thin = 0.0, honk_edge = 0.03, honk_rough = 0.5, honk_over = 0.15, bright_s = 0.015, hum_soft = 1.6, scoop_s = 0.06, soft_slow = 0.8, puff = 0.4, scoop = 0.3, bright_start = 0.4, seed = 5, eqs = [
				{type = "eq", mid_db = -22.0, mid_hz = 900.0, mid_q = 0.9, low_db = 8.0, low_hz = 350.0},
				{type = "eq", mid_db = -8.0, mid_hz = 1350.0, mid_q = 1.5},
				{type = "eq", mid_db = 11.0, mid_hz = 2300.0, mid_q = 1.6, high_db = -3.0, high_hz = 8000.0},
				{type = "eq", mid_db = 5.0, mid_hz = 5000.0, mid_q = 2.0}]})
		60: return _wind({cutoff = 145.0, attack = 0.03, hp = 270.0, hp_slope = 24.0, edge = 0.0, key_cut = 0.0, vel_cut = 1.4, bright_s = 0.05, vib = 0.0, lips = 0.4, breath_move = 0.5, move = 0.14, speak = 0.76, grow_s = 0.22, room = 0.3, release = 0.22, honk = 1.0, honk_st = -0.5, honk_cut = 0.3, honk_thin = 0.0, honk_edge = 0.0, honk_rough = 0.6, honk_over = 0.1, hum_soft = 0.8, soft_slow = 0.6, puff = 0.5, scoop = 0.1, bright_start = 0.5, seed = 4, kl = [[34, 0.0], [46, 0.0], [60, 3.5], [74, 7.0], [80, 11.0]]})
	return null


static func _reeds(program: int) -> AKPatch:
	match program:
		64: return _wind(_REED.merged({
			kl = [[54, -1.0], [60, 0.0], [66, 0.3], [72, 0.6], [78, 1.4], [84, 3.3], [88, 5.5]],
			cutoff = 820.0, slope = 12.0, vel_cut = 0.7, key_cut = 0.1, attack = 0.007, hp = 200.0, edge = 0.33, edge_soft = 0.05, edge_key = [68, -14.0], top_hz = 5500.0, vib = 0.07, vib_delay = 0.6, lips = 0.9, growl = 0.5, honk = 1.0, soft_slow = 1.7, hum_s = 0.004, hum_soft = 2.4, bright_s = 0.008, bloom = 1.4, scoop_s = 0.042, scoop_curve = -1.5, honk_hold = 0.01, puff = 0.7, honk_st = 0.55, honk_over = 0.2, honk_nasal = 0.3, honk_thin = 0.8, honk_tone = "env5", honk_edge = 0.15, honk_cut = 0.3, seed = 11,
			bark = [[2, 1.0], [3, 0.6]], bark_level = 0.25,
			eqs = [{type = "eq", mid_db = 8.0, mid_hz = 650.0, mid_q = 1.2}, {type = "eq", mid_db = 5.0, mid_hz = 1150.0, mid_q = 1.5}, {type = "eq", low_db = -6.0, low_hz = 300.0, high_db = -9.0, high_hz = 4500.0}]}, true))
		65: return _wind(_REED.merged({
			kl = [[47, -1.7], [53, -0.7], [59, -0.1], [65, 0.6], [71, 1.9], [77, 4.2], [82, 7.2]],
			cutoff = 560.0, slope = 12.0, vel_cut = 0.6, key_cut = 0.1, attack = 0.008, hp = 130.0, edge = 0.32, edge_soft = 0.08, edge_key = [61, -13.0], top_hz = 5000.0, vib = 0.07, vib_delay = 0.6, lips = 0.9, growl = 0.5, honk = 1.0, soft_slow = 1.7, hum_s = 0.004, hum_soft = 2.4, bright_s = 0.008, bloom = 1.4, scoop_s = 0.042, scoop_curve = -1.5, honk_hold = 0.01, puff = 0.7, honk_st = 0.8, honk_nasal = 0.3, honk_thin = 1.1, honk_over = 0.28, honk_tone = "env5", honk_edge = 0.15, honk_cut = 0.3, seed = 12,
			bark = [[2, 1.0], [3, 0.9], [4, 0.5]], bark_level = 0.3,
			eqs = [{type = "eq", mid_db = 6.0, mid_hz = 340.0, mid_q = 1.2}, {type = "eq", mid_db = 3.0, mid_hz = 500.0, mid_q = 1.5}, {type = "eq", mid_db = -4.5, mid_hz = 2200.0, mid_q = 0.7}]}, true))
		66: return _wind(_REED.merged({
			kl = [[42, -3.1], [48, -1.7], [54, -0.8], [60, 0.0], [66, 0.9], [72, 2.3], [78, 4.4], [80, 5.4]],
			cutoff = 440.0, slope = 12.0, vel_cut = 0.6, key_cut = 0.3, attack = 0.009, hp = 100.0, edge = 0.3, edge_soft = 0.06, edge_key = [58, -6.0], top_hz = 4800.0, vib = 0.07, vib_delay = 0.6, vib_hz = 5.2, lips = 0.9, growl = 0.5, honk = 1.0, soft_slow = 1.7, hum_s = 0.004, hum_soft = 2.4, bright_s = 0.008, bloom = 1.4, scoop_s = 0.042, scoop_curve = -1.5, honk_hold = 0.01, puff = 0.7, honk_st = 0.9, honk_nasal = 0.3, honk_thin = 1.1, honk_over = 0.28, honk_tone = "env5", honk_edge = 0.15, honk_cut = 0.3, seed = 13,
			bark = [[2, 0.5], [3, 1.0], [4, 0.9], [5, 0.5]], bark_level = 0.3,
			eqs = [{type = "eq", mid_db = 12.0, mid_hz = 470.0, mid_q = 1.3}, {type = "eq", mid_db = -9.0, mid_hz = 850.0, mid_q = 1.6}, {type = "eq", mid_db = -4.0, mid_hz = 3000.0, mid_q = 0.9}]}, true))
		67: return _wind(_REED.merged({
			kl = [[35, -1.8], [41, -2.3], [47, -1.7], [53, -0.8], [59, -0.1], [65, 0.0], [70, -0.8]],
			cutoff = 440.0, slope = 12.0, vel_cut = 0.6, key_cut = 0.15, attack = 0.008, hp = 65.0, width = 0.03, edge = 0.65, edge_soft = 0.22, edge_wave = "pulse", edge_key = [48, -6.0], top_hz = 4300.0, vib = 0.05, vib_delay = 0.7, vib_hz = 5.0, lips = 0.7, growl = 0.5, honk = 1.0, soft_slow = 1.7, hum_s = 0.004, hum_soft = 2.4, bright_s = 0.008, bloom = 1.4, scoop_s = 0.04, scoop_curve = -1.5, honk_hold = 0.01, puff = 0.7, honk_st = 1.0, honk_over = 0.32, honk_nasal = 0.3, honk_thin = 1.4, honk_tone = "env5", honk_edge = 0.15, honk_cut = 0.3, seed = 14,
			bark = [[3, 0.7], [4, 1.0], [5, 1.0], [6, 0.7]], bark_level = 0.32,
			eqs = [{type = "eq", mid_db = 4.0, mid_hz = 190.0, mid_q = 0.7}, {type = "eq", mid_db = -7.0, mid_hz = 950.0, mid_q = 1.2}, {type = "eq", mid_db = 10.0, mid_hz = 3300.0, mid_q = 1.0}]}, true))
		68: return _wind(_REED.merged({
			kl = [[56, 0.4], [62, 0.1], [68, 1.2], [74, 2.9], [80, 4.5], [84, 5.2], [85, 8.5], [86, 8.3], [87, 5.3], [92, 4.4]],
			cutoff = 980.0, q = 1.3, vel_cut = 0.15, key_cut = 0.05, attack = 0.03, hp = 380.0, edge = 0.04, edge_soft = 0.04, top_hz = 7000.0, vib = 0.04, vib_delay = 0.6, lips = 0.6, honk = 1.0, honk_st = 0.05, honk_cut = 0.15, honk_thin = 0.5, honk_edge = 0.1, honk_rough = 0.3, honk_over = 0.1, puff = 0.13, soft_slow = 1.1, puff_path = "2", puff_color = "white", puff_s = 0.014, seed = 15}, true))
		69: return _wind(_REED.merged({
			kl = [[50, -1.0], [56, -0.6], [62, 0.4], [68, 1.7], [74, 2.9], [78, 3.5], [79, 6.9], [80, 3.7], [84, 3.7]],
			cutoff = 700.0, q = 1.3, vel_cut = 0.15, key_cut = 0.05, attack = 0.033, hp = 270.0, edge = 0.04, edge_soft = 0.04, top_hz = 6000.0, vib = 0.04, vib_delay = 0.6, vib_hz = 5.4, lips = 0.5, honk = 1.0, honk_st = 0.05, honk_cut = 0.15, honk_thin = 0.5, honk_edge = 0.1, honk_rough = 0.3, honk_over = 0.1, puff = 0.13, soft_slow = 1.1, puff_path = "2", puff_color = "white", puff_s = 0.014, seed = 18}, true))
		70: return _wind(_REED.merged({
			kl = [[32, -2.4], [38, -2.7], [44, -2.5], [50, -1.8], [56, -0.8], [62, 0.4], [68, 1.9], [70, 2.4], [71, 5.7], [72, 6.7], [73, 3.1], [74, 3.4], [75, 3.6], [76, 1.4]],
			cutoff = 480.0, q = 1.2, vel_cut = 0.45, key_cut = 0.15, attack = 0.028, hp = 150.0, edge = 0.03, edge_soft = 0.03, top_hz = 4000.0, vib = 0.025, vib_delay = 0.7, vib_hz = 5.2, lips = 0.3, honk = 1.0, honk_st = 0.1, honk_cut = 0.2, honk_thin = 0.0, honk_edge = 0.1, honk_rough = 0.5, honk_over = 0.1, puff = 0.12, soft_slow = 1.1, puff_path = "2", puff_color = "white", puff_s = 0.02, seed = 16}, true))
		71: return _wind(_REED.merged({
			kl = [[48, 2.8], [54, 0.7], [60, 0.0], [63, -0.0], [64, 6.8], [65, 0.1], [66, 0.1], [69, 0.3], [70, -2.7], [71, 0.5], [72, 0.5], [74, 0.6], [75, 3.3], [76, 0.7], [78, 0.7], [83, 0.2], [84, 2.6], [85, 4.4], [86, 3.7], [87, -0.9], [90, -2.2], [92, -3.3]],
			width = 0.5, even = 1.1, cutoff = 440.0, vel_cut = 1.6, key_cut = 0.3, attack = 0.02, hp = 90.0, edge = 0.4, edge_soft = 0.03, edge_wave = "square", edge_key = [66, -8.0], top_hz = 5000.0, vib = 0.0, lips = 0.5, speak = 0.8, grow_s = 0.2, bell = 0.4, honk = 1.0, honk_st = 0.25, honk_cut = 1.2, honk_thin = 0.0, honk_edge = 0.4, honk_rough = 0.2, honk_over = 0.15, scoop_s = 0.1, puff = 0.08, hum_s = 0.004, hum_soft = 3.2, bright_s = 0.015, bloom = 1.0, soft_slow = 2.0, puff_path = "2", puff_color = "white", seed = 17,
			eqs = [{type = "eq", mid_db = 6.0, mid_hz = 1400.0, mid_q = 0.8}]}, true))
	return null


## Pipes (72-79): air blown across an edge, measured on VSCO-2's flute and piccolo, VCSL's alto recorder and ocarina,
## a pan flute from OpenGameArt, a shakuhachi and whistling from Wikimedia Commons (free recordings, measured only; the
## blown bottle, a hollow body of air as the ocarina is, has none).
## The tone: soft, almost a sine; blown hard a low flute's 2nd and 3rd harmonics pass its fundamental, so a pulse through
## a steep low-pass that velocity opens (recorder and pan flute, closed or nearly: a square, odd harmonics).
## The breath comes first and stays: its own layer past the tone's filter, leading the tone, which speaks out of it
## (`tone_s`; the pan flute after 60-100 ms of air), often jumping an octave up for 10-20 ms before it settles (`jump`, more or less
## of it every note), the pitch arriving from below or above (`bend`). Each note its own start; the breath moves the level.
static func _pipe(o: Dictionary) -> AKPatch:
	var p := _new([{shape = "pulse", width = float(o.get("width", 0.05)), level = 1.0, level_env = 2, drift = 0.0, filter = "1"},
			{shape = "sine", semitones = float(o.get("jump_st", 12.0)), level = float(o.get("jump", 0.1)), level_env = 3, drift = 0.0, filter = "2"},
			{shape = "noise", color = String(o.get("breath_color", "pink")), level = float(o.get("breath", 0.02)), level_env = 6, velocity_sens = 0.5, filter = "2"},
			{shape = "noise", color = "white", level = float(o.get("chiff", 0.05)), level_env = 4, velocity_sens = 0.7, filter = "2"},
			{shape = "sine", level = float(o.get("core", 0.0)), level_env = 2, drift = 0.0, filter = "none",   # the fundamental itself, which the low-pass would lose up the range
				key_scaling = {break_key = 76, left_db_oct = -12.0, right_db_oct = 0.0, left_curve = "lin", right_curve = "lin"}}],
		{type = "lowpass", cutoff_hz = float(o.cutoff), q = float(o.get("q", 0.7)), slope_db = 24.0},
		{stages = [{time_s = 0.006, level = 1.0}], start = 0.0, sustain = 0, release_s = float(o.get("release", 0.07))})
	p.filter2 = {type = "highpass", cutoff_hz = float(o.get("breath_hp", 300.0)), q = 0.6}
	p.filter_routing = "parallel"
	p.pre_filter = {highpass_hz = 90.0}   # the pulse's offset, which the low-pass would let through
	var tone := float(o.get("tone_s", 0.03))
	var soft := float(o.get("soft_slow", 0.8))
	p.env2 = {stages = [{time_s = float(o.get("lead_s", 0.005)), level = 0.02}, {time_s = tone, level = float(o.get("speak", 0.85)), curve = "power", amount = float(o.get("rise", 1.0))}, {time_s = float(o.get("grow_s", 0.12)), level = 1.0}],
		start = 0.0, sustain = 2, release_s = float(o.get("release", 0.07)), time_velocity = soft}
	p.env3 = {stages = [{time_s = float(o.get("lead_s", 0.005)) * 0.5, level = 0.1}, {time_s = tone * 0.5, level = 1.0}, {time_s = float(o.get("jump_s", 0.03)), level = 0.0}], start = 0.0, sustain = -1, time_velocity = soft}
	p.envelopes = [{stages = [{time_s = tone * 0.8, level = 1.0, curve = "power", amount = 1.5}, {time_s = float(o.get("chiff_s", 0.1)), level = 0.0, curve = "power", amount = -1.0}], start = 0.0, sustain = -1, time_velocity = soft},
		{stages = [{time_s = float(o.get("bend_s", 0.04)), level = 0.0, curve = "power", amount = -1.5}], start = 1.0, sustain = 0, release_s = 0.05},
		# the breath: it swells in with the tone (any faster is a hard puff), then sinks slowly under it (left at its level it is a layer of static)
		{stages = [{time_s = tone + 0.01, level = 1.0, curve = "power", amount = 1.5}, {time_s = float(o.get("breath_s", 0.35)), level = float(o.get("breath_hold", 0.12)), curve = "power", amount = -1.5}],
			start = 0.0, sustain = 1, release_s = float(o.get("release", 0.07)), time_velocity = soft}]
	var bend := float(o.get("bend", 0.1))
	var vary := float(o.get("vary", 0.7))
	p.lfo1 = {shape = "sine", rate_hz = float(o.get("vib_hz", 5.4)), delay_s = float(o.get("vib_delay", 0.45))}
	p.lfo2 = {shape = "smooth", rate_hz = 0.9}
	p.lfos = [{shape = "smooth", rate_hz = 1.2}, {shape = "smooth", rate_hz = 0.8}, {shape = "smooth", rate_hz = 11.0}, {shape = "random", rate_hz = 400.0},
		{shape = "random", rate_hz = 0.02}, {shape = "random", rate_hz = 0.02}]
	var vib := float(o.get("vib", 0.0))
	var bm := float(o.get("breath_move", 1.0))
	p.mods = [{source = "velocity", dest = "cutoff", amount = float(o.get("vel_cut", 1.5))}, {source = "key", dest = "cutoff", amount = float(o.get("key_cut", 0.5))}, {source = "aftertouch", dest = "cutoff", amount = 0.8},
		{source = "random", dest = "env2.time", amount = vary}, {source = "random", dest = "env3.time", amount = vary},
		# no two notes jump, chiff or bend alike (lfo7, lfo8: a random value a note)
		{source = "lfo7", dest = "osc2.level", amount = float(o.get("jump", 0.1)) * 0.95}, {source = "lfo8", dest = "osc4.level", amount = float(o.get("chiff", 0.05)) * 0.7}, {source = "lfo8", dest = "osc3.level", amount = float(o.get("breath", 0.02)) * 0.35},
		{source = "env5", dest = "pitch", amount = -bend}, {source = "env5", via = "lfo7", dest = "pitch", amount = float(o.get("bend_vary", 0.15))},
		# the breath: level, tone and air together
		{source = "lfo2", dest = "amp", amount = 0.07 * bm}, {source = "lfo2", dest = "cutoff", amount = 0.14 * bm}, {source = "lfo5", dest = "osc3.level", amount = float(o.get("breath", 0.02)) * float(o.get("flutter", 0.3))},
		{source = "lfo6", dest = "pitch", amount = float(o.get("rough", 0.04))}, {source = "lfo5", dest = "pitch", amount = float(o.get("wander", 0.01))},
		{source = "lfo3", dest = "lfo1.rate", amount = 0.15}, {source = "lfo1", via = "mod_wheel", dest = "pitch", amount = 0.1}, {source = "lfo1", via = "mod_wheel", dest = "amp", amount = 0.12},
		{source = "lfo1", via = "mod_wheel", dest = "cutoff", amount = 0.15}, {source = "mod_wheel", dest = "osc3.level", amount = float(o.get("breath", 0.02)) * 0.2}]
	if vib > 0.0:
		# A pipe's vibrato is the breath's: more level and tone than pitch.
		p.mods.append_array([{source = "lfo1", dest = "pitch", amount = vib}, {source = "lfo1", via = "lfo4", dest = "pitch", amount = vib * 0.5},
			{source = "lfo1", dest = "amp", amount = float(o.get("vib_amp", 0.1))}, {source = "lfo1", via = "lfo4", dest = "amp", amount = float(o.get("vib_amp", 0.1)) * 0.5}, {source = "lfo1", dest = "cutoff", amount = float(o.get("vib_amp", 0.1)) * 1.5}])
	p.drift = {cents = 2.0, rate_hz = 0.4}
	p.slop = {pitch_cents = float(o.get("pitch_slop", 3.0)), env_time = 0.12, level_db = 0.7, cutoff_octaves = 0.06}
	p.velocity_sens = 0.5
	p.polyphony = 8
	p.key_levels = o.get("kl", [])
	var fx: Array[Dictionary] = []
	if o.has("top_hz"):
		fx.append({type = "filter", mode = "lowpass", cutoff_hz = float(o.top_hz), slope_db = 12.0})
	for e: Dictionary in o.get("eqs", []):
		fx.append(e)
	fx.append({type = "chorus", rate_hz = 0.11, depth_ms = 5.0, delay_ms = 6.0, voices = 2, spread = 0.5, mix = float(o.get("move", 0.12))})
	fx.append(_rev(float(o.get("room", 0.2)), 0.75, 15.0))
	p.effects = fx
	p.category = "woodwind"
	return p


static func _pipes(program: int) -> AKPatch:
	match program:
		72: return _pipe({kl = [[72, -2.0], [78, -0.8], [84, 0.2], [90, 1.4], [96, 2.9], [102, 5.1], [108, 8.2]], cutoff = 300.0, vel_cut = 0.7, key_cut = 0.75, tone_s = 0.02, jump = 0.015, breath = 0.0063, breath_hp = 800.0, chiff = 0.011, bend = 0.25, bend_s = 0.03, vib = 0.04, vib_amp = 0.12, vib_hz = 5.6, room = 0.2, top_hz = 9000.0, core = 0.08, breath_hold = 0.14})
		73: return _pipe({kl = [[58, -2.2], [64, -2.4], [70, -1.0], [76, 1.4], [82, 4.5], [88, 7.7], [94, 10.7], [98, 12.2]], cutoff = 270.0, vel_cut = 1.9, key_cut = 0.3, tone_s = 0.03, jump = 0.04, breath = 0.0115, breath_hp = 500.0, chiff = 0.0145, bend = 0.0, vib = 0.05, vib_amp = 0.1, top_hz = 6000.0, core = 0.12, chiff_s = 0.182, breath_hold = 0.15})
		74: return _pipe({kl = [[60, -2.5], [66, -1.1], [72, 0.2], [78, 1.2], [84, 1.9], [90, 2.2], [96, 2.2]], width = 0.47, cutoff = 420.0, vel_cut = 0.4, key_cut = 0.9, tone_s = 0.016, jump = 0.1, jump_s = 0.02, breath = 0.0108, breath_hp = 500.0, chiff = 0.0147, chiff_s = 0.052, bend = 0.0, bend_vary = 0.3, wander = 0.02, top_hz = 7000.0, bend_s = 0.06, breath_hold = 0.2857})
		75: return _pipe({kl = [[50, -1.7], [56, -1.2], [62, -0.8], [68, -0.5], [74, -0.3], [75, 2.2], [76, -0.3], [80, -0.1], [86, -0.2], [90, -0.4]], width = 0.49, cutoff = 520.0, vel_cut = 0.8, key_cut = 0.8, tone_s = 0.035, lead_s = 0.014, jump = 0.0, jump_st = 19.0, breath = 0.048, breath_color = "white", breath_hp = 900.0, chiff = 0.0158, chiff_s = 0.234, bend = 0.15, rough = 0.1, flutter = 0.5, release = 0.05, vib = 0.04, vib_amp = 0.06, room = 0.25, top_hz = 7500.0, soft_slow = 1.7, vary = 0.5, breath_hold = 0.17})
		76: return _pipe({kl = [[40, 0.8], [46, 0.6], [52, 0.3], [58, 0.1], [64, -0.2], [70, -0.4], [76, -0.7], [82, -1.1], [84, -1.2]], width = 0.5, cutoff = 250.0, vel_cut = 0.2, key_cut = 1.0, tone_s = 0.035, lead_s = 0.01, jump = 0.0, breath = 0.021, breath_hp = 200.0, chiff = 0.0084, chiff_s = 0.26, bend = 0.35, bend_s = 0.08, rough = 0.08, flutter = 0.5, release = 0.12, room = 0.18, top_hz = 5000.0, soft_slow = 1.5, vary = 0.5, breath_hold = 0.1667})
		77: return _pipe({kl = [[54, -2.4], [60, -2.0], [66, -0.9], [72, 1.1], [78, 3.8], [84, 7.5], [90, 12.2], [91, 13.1], [92, 11.2]], cutoff = 270.0, vel_cut = 1.5, key_cut = 0.3, tone_s = 0.04, lead_s = 0.01, jump = 0.05, breath = 0.0084, breath_hp = 700.0, chiff = 0.0101, chiff_s = 0.156, bend = 0.5, bend_s = 0.14, bend_vary = 0.5, rough = 0.1, flutter = 0.5, vib = 0.13, vib_amp = 0.1, vib_hz = 5.6, vib_delay = 0.8, room = 0.28, top_hz = 8000.0, core = 0.1, breath_hold = 0.1667})
		78: return _pipe({kl = [[64, -1.7], [70, -1.0], [76, -0.8], [82, -1.1], [88, -1.5], [94, -2.0], [100, -2.3], [104, -2.2]], width = 0.5, cutoff = 300.0, vel_cut = 0.0, key_cut = 1.0, tone_s = 0.022, jump = 0.0, breath = 0.0147, breath_hp = 900.0, chiff = 0.0126, bend = 0.2, bend_s = 0.05, bend_vary = 0.9, wander = 0.04, vib = 0.06, vib_amp = 0.15, vib_hz = 6.2, vib_delay = 0.3, top_hz = 9000.0, breath_hold = 0.2143})
		79: return _pipe({kl = [[60, -1.0], [66, -0.3], [72, 0.0], [78, 0.0], [84, -0.3], [90, -0.8], [96, -1.5]], width = 0.49, cutoff = 330.0, vel_cut = 0.1, key_cut = 1.0, tone_s = 0.02, jump = 0.0, breath = 0.0088, breath_hp = 400.0, chiff = 0.0084, chiff_s = 0.052, bend = 0.45, bend_s = 0.055, wander = 0.03, vib = 0.05, vib_amp = 0.07, room = 0.22, rough = 0.09, breath_hold = 0.2857})
	return null


## Banjo, measured on sfzinstruments' "ganjo" (a six-string guitar banjo, 60 notes; CC0, measured only), on the guitars'
## string model: a head instead of a top takes the string's energy fast (40-75 dB/s at every key, so far more a pass
## down the keyboard), and passes little under 250 Hz (the low strings' fundamental stands 30 dB under their third).
const _BANJO := {stiffness = 0.00015, pick_width = 0.1, pick_noise = 0.06, click_hz = 2600.0, click = 0.12, click_key_db = 2.0, burst_s = 0.05, burst_oct = 0.6,
	pickup_mult = 7.0, pickup_comb = 0.0, periods = 0.5, pluck_key = 0.4, lift = 0.02, pickup_hz = 5200.0, pickup_q = 0.6, pickup_key = 0.0, hp_hz = 260.0,
	fb = 0.98, fb_key = 0.015, damp_hz = 7000.0, damp_track = 0.9, vel_damp = 0.8, t60 = 4.0, t60_key = 0.5, release = 0.07, amp_vs = 0.5, amp = "", room = 0.1,
	fx = [{type = "resonator", freq1_hz = 430.0, freq2_hz = 860.0, freq3_hz = 2300.0, q1 = 3.0, q2 = 3.0, q3 = 2.0, gain3_db = -2.0, mix = 0.35}], limit_db = -1.0, kl = []}


## Shamisen, measured on an amateur's session and a street player's (Freesound, CC0, measured only), on the same string:
## the plectrum strikes string and skin together (a slap with its weight at 1-1.7 kHz, 20 dB down in 0.2 s), and the
## small skin hardly passes a low string's first three harmonics (30-40 dB under the fourth to eighth).
const _SHAMISEN := {stiffness = 0.0001, pick_width = 0.07, pick_noise = 0.12, click_hz = 2200.0, click = 0.3, click_key_db = 0.0, burst_s = 0.09, burst_oct = 1.2,
	pickup_mult = 9.0, pickup_comb = 0.0, periods = 0.5, pluck_key = 0.3, lift = 0.02, pickup_hz = 5000.0, pickup_q = 0.6, pickup_key = 0.0, hp_hz = 680.0,
	fb = 0.984, fb_key = 0.011, damp_hz = 5800.0, damp_track = 0.8, vel_damp = 0.8, t60 = 5.0, t60_key = 0.5, release = 0.07, amp_vs = 0.5, amp = "", room = 0.14,
	fx = [{type = "resonator", freq1_hz = 620.0, freq2_hz = 1150.0, freq3_hz = 2100.0, q1 = 2.5, q2 = 3.0, q3 = 2.0, mix = 0.4}], limit_db = -1.0, kl = []}


## Koto, measured on a real one played by an amateur (Freesound, CC0) and on single notes of its Korean cousin, the
## kayageum (CC0; both measured only), on the same string: stiff silk (B 0.0003-0.0005), the fundamental ringing long
## (4-15 dB/s) and the highs soon gone (45-60 dB/s past the fifth), a round tone (350-500 Hz from 0.3 s on) after a
## bright pick, a long hollow board.
const _KOTO := {stiffness = 0.00035, pick_width = 0.16, pick_noise = 0.05, click_hz = 2200.0, click = 0.07, click_key_db = 2.0, burst_s = 0.06, burst_oct = 0.8,
	pickup_mult = 7.0, pickup_comb = 0.0, periods = 0.7, pluck_key = 0.4, lift = 0.0, pickup_hz = 6000.0, pickup_q = 0.6, pickup_key = 0.0, hp_hz = 110.0,
	fb = 0.9972, fb_key = 0.0018, damp_hz = 3600.0, damp_track = 0.55, vel_damp = 1.0, t60 = 20.0, t60_key = 0.5, release = 0.5, amp_vs = 0.5, amp = "", room = 0.2,
	fx = [{type = "body", low_hz = 110.0, high_hz = 5000.0, modes = 64, q = 9.0, spread_db = 5.0, seed = 107, width = 0.6, mix = 0.35}], limit_db = -3.0, kl = []}


## Sitar, measured on 26 single notes (Dr Narayan Raikar's, in the Discord SFZ GM Bank; CC0, measured only). The string
## grazes the wide, flat bridge (the jawari), which feeds its energy up into the high harmonics: the note grows
## brighter for half a second (its centroid from 0.5-1 to 1.3-2 kHz), a band of them starting near 6 kHz and coming
## down as it rings, the level holding before it falls. So two banks of the same harmonics, the second coming in late,
## and a boost sweeping down through both. The sympathetic strings, on a C, ring faintly behind.
static func _sitar() -> AKPatch:
	var lv := [-8.0, -3.0, 0.0, -5.0, -7.0, -10.0, -8.0, -7.0, -8.0, -9.0, -14.0, -12.0, -12.0, -12.0, -14.0, -16.0, -17.0, -18.0, -19.0, -20.0, -21.0, -22.0, -23.0, -24.0, -25.0, -26.0, -27.0, -28.0]
	var a := []
	var b := []
	for k in lv.size():
		var h := k + 1
		var rate := 14.0 if h == 1 else 10.0 if h < 5 else 8.0 if h < 11 else 15.0 if h < 17 else 26.0   # dB a second
		a.append({ratio = float(h), level = db_to_linear(lv[k]), decay_s = 8.686 / rate})
		if h > 4:
			b.append({ratio = float(h), level = db_to_linear(lv[k] + 2.0), decay_s = 8.686 / rate})
	var p := _new([{shape = "partials", partials = a, normalize = false, phase_spread = 0.35, level = 0.3, drift = 0.0, level_jitter_db = 3.0, decay_jitter = 0.3, tilt_keys = [[36, 1.0], [48, -0.5], [60, -3.0], [66, -5.5], [72, -6.5], [84, -8.0]], tilt_velocity = 3.0},
		{shape = "partials", partials = b, normalize = false, phase_spread = 0.6, level = 0.3, cents = 1.5, drift = 0.0, level_env = 4, level_jitter_db = 4.0, decay_jitter = 0.3, tilt_keys = [[36, 1.0], [60, -1.0], [66, -2.5], [72, -6.5], [84, -11.0]], tilt_velocity = 2.0},
		{shape = "noise", color = "white", level = 0.06, level_env = 3},
		_layer(_rcp(&"click", {mode = "band", freq_hz = 3000.0, q = 1.2, decay_s = 0.003, body_hz = 320.0, body = 0.3}), 0.1, 0.2, {velocity_sens = 0.8})],
		{type = "lowpass", cutoff_hz = 9000.0, q = 0.6}, {stages = [{time_s = 0.0, level = 1.0}, {time_s = 14.0, level = 0.001, curve = "power", amount = -5.0}], sustain = 1, release_s = 0.35, time_key = 0.8, time_key_center = 60, time_key_stages = [1]})
	p.filter2 = {type = "bandshelf", cutoff_hz = 1300.0, q = 1.6, gain_db = 9.0}
	p.env2 = {stages = [{time_s = 1.5, level = 0.0, curve = "power", amount = -1.5}], start = 1.0, sustain = 0, release_s = 0.3}
	p.env3 = {attack_s = 0.0, decay_s = 0.02, sustain = 0.0, release_s = 0.02, curve = "exp"}
	p.envelopes = [{stages = [{time_s = 0.35, level = 1.0, curve = "power", amount = 0.5}], start = 0.1, sustain = 0, release_s = 0.3},
		{stages = [{time_s = 0.3, level = 0.0, curve = "power", amount = -1.0}], start = 1.0, sustain = 0, release_s = 0.1}]
	# Plucked across the frets the string starts a little sharp; no two plucks graze the bridge alike.
	p.mods = [{source = "env2", dest = "cutoff2", amount = 2.2}, {source = "key", dest = "cutoff2", amount = 0.3}, {source = "random", dest = "cutoff2", amount = 0.3}, {source = "velocity", dest = "cutoff2", amount = 0.4},
		{source = "env5", dest = "pitch", amount = 0.1}, {source = "env5", via = "velocity", dest = "pitch", amount = 0.08}, {source = "random", dest = "osc2.level", amount = 0.06}]
	_vibrato(p, 5.0, 0.0, 0.0, 0.5)
	p.slop = {pitch_cents = 2.0, level_db = 0.6}
	p.velocity_sens = 0.5
	p.polyphony = 12
	p.effects = [{type = "combulator", tune_hz = 130.8, offset2 = 7.0, offset3 = 12.0, resonance = 0.97, tone_hz = 4500.0, mix = 0.1},
		{type = "eq", low_db = -3.0, low_hz = 140.0, mid_db = 1.5, mid_hz = 600.0, mid_q = 0.8}, _rev(0.14, 0.6, 12.0),
		{type = "limiter", ceiling_db = -1.5, release_s = 0.05}]
	p.category = "pluck"
	return p


## Kalimba, measured on VCSL's Kenyan one (15 tines; CC0, measured only): a thumbed steel tine is almost a pure tone
## (16 dB down in 0.2 s, then ringing on: -26 at 0.5 s, -33 at 1 s), its next mode, 6.3 times up, a tick gone in 50 ms, the
## box's knock under it, and the neighbouring tines on the same bridge humming 25-35 dB below.
static func _kalimba() -> AKPatch:
	var p := _new([{shape = "partials", partials = [{ratio = 1.0, level = 1.0, decay_s = 0.16}, {ratio = 1.0, level = 0.4, decay_s = 0.62}, {ratio = 2.0, level = 0.07, decay_s = 0.2}], normalize = false, level = 0.7, drift = 0.0},
		{shape = "partials", partials = [{ratio = 6.27, level = 0.4, decay_s = 0.03}, {ratio = 6.7, level = 0.2, decay_s = 0.045}, {ratio = 10.4, level = 0.15, decay_s = 0.02}, {ratio = 17.5, level = 0.1, decay_s = 0.012}], normalize = false, phase_spread = 1.0, level = 0.65, velocity_sens = 0.8, drift = 0.0},
		{shape = "partials", fixed_hz = 246.0, partials = [{ratio = 1.0, level = 1.0, decay_s = 0.35}, {ratio = 1.27, level = 0.8, decay_s = 0.45}, {ratio = 1.51, level = 0.7, decay_s = 0.4}, {ratio = 2.03, level = 0.6, decay_s = 0.4}, {ratio = 2.57, level = 0.35, decay_s = 0.3}], normalize = false, phase_spread = 1.0, level = 0.018, drift = 0.0},
		_layer(_rcp(&"click", {mode = "band", freq_hz = 1900.0, q = 1.0, decay_s = 0.006, body_hz = 290.0, body = 0.6}), 0.14, 0.15, {velocity_sens = 0.8})],
		{type = "lowpass", cutoff_hz = 7000.0, q = 0.6}, {attack_s = 0.0015, decay_s = 8.0, sustain = 1.0, release_s = 0.25, curve = "exp"})
	p.mods = [{source = "velocity", dest = "cutoff", amount = 0.8}, {source = "random", dest = "osc2.level", amount = 0.08}, {source = "random", dest = "osc4.level", amount = 0.03}]
	# The wheel: a thumb over the box's hole, a slow wah of level.
	p.lfo2 = {shape = "sine", rate_hz = 5.0}
	p.mods.append({source = "lfo2", via = "mod_wheel", dest = "amp", amount = 0.5})
	p.slop = {pitch_cents = 4.0, level_db = 0.8}
	p.velocity_sens = 0.7
	p.polyphony = 16
	p.effects = [{type = "eq", low_db = -2.0, low_hz = 160.0}, _rev(0.14, 0.5)]
	p.category = "bell"
	return p


## A table oscillator's wave from measured harmonic levels in dB, one set per key: [[key, [h1, h2, ...]], ...].
static func _measured(zones: Array) -> Dictionary:
	var out := []
	for z: Array in zones:
		var h := []
		for db: float in z[1]:
			h.append(snappedf(db_to_linear(db), 0.0001))
		out.append({key = float(z[0]), frames = [{harmonics = h}]})
	return {zones = out, normalize = false}


## The Highland chanter's nine notes (low G to high A), each with its own colour; past them, their average.
const _CHANTER := [[48, [-20, -11, -15, -5, -4, -9, -5, -4, -5, -7, -12, 0, -6, 3, -2, -4, -8, -1, -8, -2, -10, -9, -16, -3, -12, -13, -9, -15, -9, -16, -10, -15]],
	[55, [-11, -3, -5, -8, -6, -2, -4, 4, -7, -6, -4, -1, -5, -9, -10, -9, -5, -12, -9, -11, -8, -7, -14, -1, -8, -11, -13, -11, -10, -9, -11, -10]],
	[61, [-6, -9, -3, 0, -3, 4, -7, -4, -2, -5, -8, -4, -4, -6, -5, -9, -13, -2, -13, -3, -11, -11, -13, -10, -16, -8, -14, -16, -20, -18, -20, -14]],
	[67, [-5, -11, 7, -2, -4, -7, -6, -20, 2, -5, -10, -13, -15, -11, -7, -11, -17, -14, -14, -17, -21, -34, -37, -36, -29, -34, -31, -29, -28, -26, -26, -29]],
	[69, [-8, -6, 0, -6, 7, -11, -9, -13, -11, -14, -7, 1, -11, -7, -7, -5, -8, -10, -6, -15, -15, -14, -23, -29, -22, -26, -28, -29, -22, -26]],
	[71, [-4, 3, -4, 7, -3, -13, -5, -8, -8, -6, -24, -9, -12, -2, -19, -14, -23, -31, -23, -37, -27, -18, -23, -22, -24, -28, -34]],
	[73, [4, -1, -5, 5, -6, -17, 2, -17, -1, -14, -5, -14, -19, -12, -17, -16, -26, -28, -25, -32, -19, -21, -22, -32]],
	[74, [-4, -1, 0, 8, -17, -3, -17, -13, -20, -9, -12, -10, -11, -13, -16, -24, -26, -22, -19, -17, -28, -32]],
	[76, [-11, 0, -1, 8, -28, -6, -12, -3, -7, -13, -15, -15, -14, -16, -21, -34, -22, -27, -33, -27]],
	[78, [-3, -7, -3, -4, -3, 7, -4, -5, -4, -4, -4, -9, -21, -25, -20, -10, -22, -17]],
	[79, [-3, 2, 6, -15, 4, -1, -4, -11, -11, -14, -19, -26, -25, -18, -14, -23, -27]],
	[81, [0, -6, -3, 3, 6, -1, 1, -17, -8, -14, -18, -24, -14, -21, -24]],
	[86, [7, 2, 3, -6, -7, -2, -12, -13, -14, -19, -19, -20]],
	[92, [7, 4, 3, -3, -7, -16, -20, -22, -18]]]

## One Highland tenor drone and the bass drone, harmonic by harmonic.
const _TENOR := [-41, -37, -49, -43, -43, -59, -51, -49, -65, -67, -63, -69, -71, -68, -75, -84]
const _BASS := [-36, -46, -40, -50, -45, -55, -46, -58, -45, -58, -64, -66, -43, -60, -54, -64, -62, -70, -57, -70, -60, -72, -74]


## Great Highland bagpipe, measured on IowaSpaceWizard's (all nine chanter notes and the drones; CC0, measured only).
## The chanter: every note its own spectrum, strong from 0.5 to 3 kHz and again past a hollow at 3.4 kHz, from 4 to 8
## (the skirl), dead steady (1-2 cents). The bag never stops, so the player parts the notes with a flick of 25-30 ms to
## high G, E or D. Two tenor drones an octave under low A, beating slowly, and the bass an octave below them, about 4 dB
## under the chanter and always A; they carry on a moment when a note ends, so short gaps don't stop them.
static func _bagpipe() -> AKPatch:
	var p := _new([{shape = "table", table = _measured(_CHANTER), level = 0.6, level_env = 4, drift = 0.0, filter = "1"},
		{shape = "table", table = _measured([[57, _TENOR.map(func(v: int) -> int: return v + 36)]]), fixed_hz = 220.22, level = 0.1, filter = "none", pan = -0.3},
		{shape = "table", table = _measured([[57, _TENOR.map(func(v: int) -> int: return v + 36)]]), fixed_hz = 219.85, level = 0.1, filter = "none", pan = 0.3, phase = 0.37},
		{shape = "table", table = _measured([[45, _BASS.map(func(v: int) -> int: return v + 32)]]), fixed_hz = 110.0, level = 0.095, filter = "none"}],
		{type = "lowpass", cutoff_hz = 14000.0, q = 0.6}, {attack_s = 0.03, decay_s = 0.1, sustain = 1.0, release_s = 0.22, curve = "exp"})
	p.envelopes = [{attack_s = 0.008, decay_s = 0.1, sustain = 1.0, release_s = 0.025, curve = "exp"},
		{stages = [{time_s = 0.026, level = 1.0}, {time_s = 0.002, level = 0.0}], start = 1.0, sustain = 1, release_s = 0.01}]
	# The flick: up to high G (79) whatever the note, sometimes to E or D.
	p.lfo2 = {shape = "custom", points = [0.0, -0.6, 0.0, -1.0, 0.0, -0.6, -1.0], interp = "step", rate_hz = 0.61, free = true}
	# The arm on the bag: the pressure drifts a little.
	p.lfo1 = {shape = "smooth", rate_hz = 0.7, free = true}
	p.mods = [{source = "env5", dest = "osc1.pitch", amount = 19.0}, {source = "env5", via = "key", dest = "osc1.pitch", amount = -12.0},
		{source = "env5", via = "lfo2", dest = "osc1.pitch", amount = 5.0}, {source = "lfo1", dest = "pitch", amount = 0.02}, {source = "lfo1", dest = "osc1.level", amount = 0.02}]
	p.drift = {cents = 1.2, rate_hz = 0.25}
	p.mode = "mono"
	p.polyphony = 1
	p.velocity_sens = 0.1
	p.effects = [{type = "chorus", rate_hz = 0.13, depth_ms = 4.0, delay_ms = 6.0, voices = 2, spread = 0.5, mix = 0.1}, _rev(0.16, 0.75, 15.0)]
	p.category = "woodwind"
	return p


## The shehnai's spectrum, key by key; past the player's notes, their average.
const _SHEHNAI := [[48, [-24, -19, -18, -15, -9, -6, -6, -3, -1, -4, 0, -2, 0, 1, 1, -2, -5, -6, -5, -9, -8, -8, -9, -14, -14, -14, -18, -23, -20, -21, -23, -22]],
	[54, [-27, -9, -15, -5, -3, -3, 3, 0, 3, -4, 1, -1, -3, -4, -6, -7, -9, -16, -15, -20, -19, -20, -19, -21, -20, -23, -25, -22, -24, -25, -25, -30]],
	[60, [-13, -8, -1, 1, -1, 4, 3, -3, -1, -3, -8, -11, -13, -15, -16, -20, -20, -20, -20, -23, -24, -24, -25, -27, -30, -30, -28, -28, -29, -33, -33, -35]],
	[66, [-10, -1, 0, 7, 1, -2, -7, -5, -15, -18, -16, -16, -17, -20, -27, -33, -31, -27, -28, -31, -33, -31, -31, -32, -35, -36, -35, -38, -41, -45]],
	[67, [-11, -3, 6, 2, 4, -1, -5, -11, -18, -20, -21, -19, -24, -28, -32, -31, -30, -33, -34, -34, -31, -33, -36, -37, -38, -39, -42, -45]],
	[68, [-8, -3, 5, 3, 4, -2, -3, -11, -19, -18, -14, -18, -19, -24, -28, -26, -28, -32, -31, -30, -29, -30, -33, -34, -38, -41, -46]],
	[69, [-8, -2, 5, 6, 0, -3, -3, -14, -15, -11, -15, -18, -22, -24, -24, -27, -28, -25, -24, -26, -28, -28, -34, -39]],
	[70, [-8, -1, 5, 4, -1, 2, -5, -14, -17, -14, -16, -22, -28, -27, -28, -31, -29, -29, -30, -29, -30, -34, -39, -49]],
	[71, [-5, -1, 5, 5, 0, 1, -7, -15, -12, -11, -17, -24, -21, -23, -27, -28, -25, -26, -28, -31, -33, -36]],
	[73, [-13, -2, 8, 4, -2, -9, -16, -13, -17, -22, -28, -28, -31, -37, -36, -36, -37, -40, -45]],
	[78, [5, 6, 3, -4, -13, -15, -19, -25, -26, -30, -29, -33, -36, -35, -40, -41, -45, -45, -46, -47]],
	[83, [8, 5, -4, -12, -15, -26, -26, -26, -31, -34, -37, -42, -42, -41, -41]],
	[90, [10, -4, -15, -24, -27, -33, -37, -40, -42, -47]]]

## Shehnai, measured on a street player in India, alone (Wikimedia Commons, CC BY-SA), with Bismillah Khan's SNA-20
## recital for the high notes and the phrasing (both measured only). The tone sits in one band, 1.1-2.4 kHz, whatever
## the note, the fundamental 15-25 dB under it. A blown note scoops up most of a semitone in 40 ms; the next ones are
## slid to in 20-40 ms. The vibrato is the breath's and lips', 7 a second and never even, growing into a long note.
static func _shehnai() -> AKPatch:
	var p := _wind({kl = [], cutoff = 5200.0, q = 0.6, slope = 12.0, vel_cut = 0.6, key_cut = 0.0, attack = 0.02, speak = 0.9, grow_s = 0.12, hp = 180.0, edge = 0.0,
		top_hz = 12000.0, vib = 0.16, vib_hz = 6.8, vib_delay = 0.35, lips = 0.9, breath = 0.01, breath_move = 1.3, puff = 0.06, puff_s = 0.012, scoop = 0.7, scoop_s = 0.045, vary = 0.5, move = 0.16,
		bell = 0.15, bell_db = 4.0, bloom = 0.5, bright_start = 0.4, bright_s = 0.03, release = 0.035, seed = 111, room = 0.16, category = "woodwind"})
	p.oscillators[0] = {shape = "table", table = _measured(_SHEHNAI), level = 0.9, drift = 0.0}
	p.glide_s = 0.012
	# The pitch wanders under the vibrato, and the vibrato comes and goes.
	p.mods.append_array([{source = "lfo3", dest = "pitch", amount = 0.2}, {source = "lfo1", via = "lfo3", dest = "pitch", amount = 0.25}, {source = "lfo1", via = "lfo2", dest = "pitch", amount = 0.13}])
	p.lfos[0].rate_hz = 1.8
	return p


## Plucked, blown and bowed instruments from around the world (104-111), each measured on recordings of a real one.
static func _ethnic(program: int) -> AKPatch:
	var p := _ethnic_patch(program)
	if ETHNIC_KEY_LEVELS.has(program):
		p.key_levels = ETHNIC_KEY_LEVELS[program]
	return p


## Their levels up the keyboard, so a line keeps its loudness past the real instrument's range.
const ETHNIC_KEY_LEVELS := {104: [[36, -2.6], [44, -2.0], [52, -1.1], [60, 0.0], [68, 5.6], [76, 8.4], [84, 9.0], [92, 8.9]],
	105: [[36, 6.4], [44, 4.2], [52, 1.5], [60, 0.0], [68, -2.0], [76, -3.1], [84, -2.9], [92, -1.0]],
	106: [[36, 9.0], [44, 6.6], [52, 3.2], [60, 0.0], [68, -1.4], [76, -2.0], [84, -2.3], [92, -2.9]],
	107: [[36, 3.7], [44, 1.2], [52, 1.2], [60, 0.0], [68, 1.2], [76, -0.9], [84, -1.8], [92, -5.4]],
	108: [[36, 3.3], [44, 1.7], [52, 0.7], [60, 0.0], [68, -1.1], [76, -0.9], [84, -1.6], [92, -3.5]],
	109: [[36, 1.1], [44, 0.3], [52, -0.1], [60, 0.0], [68, 0.2], [76, -0.6], [84, -0.2], [92, -0.8]],
	111: [[36, 0.4], [44, 0.2], [52, -0.5], [60, 0.0], [68, 0.2], [76, 0.0], [84, 0.9], [92, -0.5]]}


static func _ethnic_patch(program: int) -> AKPatch:
	match program:
		104: return _sitar()
		105:
			var p := _eguitar(_BANJO)
			# The head's own plunk as the string is let go.
			p.oscillators.append(_layer(_rcp(&"click", {mode = "band", freq_hz = 750.0, q = 0.8, decay_s = 0.011}), 0.22, 0.15, {velocity_sens = 0.8}))
			p.mods.append_array([{source = "random", dest = "comb.damp", amount = 0.25}, {source = "random", dest = "osc%d.level" % p.oscillators.size(), amount = 0.05}])
			return p
		106:
			var p := _eguitar(_SHAMISEN)
			# The plectrum's slap on the skin, 30 ms of it.
			p.oscillators.append(_layer(_rcp(&"click", {mode = "band", freq_hz = 1500.0, q = 0.7, decay_s = 0.022, body_hz = 240.0, body = 0.25}), 0.45, 0.1, {velocity_sens = 0.9}))
			# The sawari: the lowest string's buzz against the neck, a boost coming down through each note.
			p.filter2 = {type = "bandshelf", cutoff_hz = 1100.0, q = 1.8, gain_db = 6.0}
			p.env2 = {attack_s = 0.0, decay_s = 0.3, sustain = 0.2, release_s = 0.2, curve = "exp"}
			p.mods = p.mods.filter(func(m: Dictionary) -> bool: return m.dest != "cutoff2")
			p.mods.append_array([{source = "env2", dest = "cutoff2", amount = 1.2}, {source = "random", dest = "comb.damp", amount = 0.3}, {source = "random", dest = "osc%d.level" % p.oscillators.size(), amount = 0.12}])
			return p
		107:
			var p := _eguitar(_KOTO)
			p.mods.append_array([{source = "random", dest = "comb.damp", amount = 0.25}, {source = "random", dest = "osc3.level", amount = 0.02}])
			return p
		108: return _kalimba()
		109: return _bagpipe()
		110:  # fiddle: the violin played folk: quicker bow, scratchier, less vibrato, brighter
			return _bowed({cutoff = 4800.0, hp = 190.0, attack = 0.035, vib = 0.07, vib_delay = 0.5, hair = 0.02, room = 0.14, seed = 5, wide_hz = 2000.0,
				kl = [[55, 1.7], [61, -0.3], [67, -2.0], [71, -3.1], [72, -6.5], [73, -3.6], [79, -5.0], [83, -6.0], [84, -8.8], [85, -6.5], [88, -7.2]]})
		111: return _shehnai()
	return null


## Modes from a recording: [[ratio, dB, decay time constant (s), rise time constant (s)], ...].
static func _struck(rows: Array) -> Array:
	var out := []
	for r: Array in rows:
		var m := {ratio = float(r[0]), level = snappedf(db_to_linear(float(r[1])), 0.0001), decay_s = float(r[2])}
		if r.size() > 3:
			m.rise_s = float(r[3])
		out.append(m)
	return out


## Percussive family (112-119), each measured on recordings of real ones (VCSL, SASS-E's steel pans, Freesound; measured
## only). What they share: a bank of the instrument's own modes, levels and decays; a `cluster` of hundreds more too
## close to hear apart (the shell, the slap, the cymbal); the beater's contact, which takes off the top by how hard and
## how soft it is; and no two hits alike (`vary_db`).
static func _percussive(program: int) -> AKPatch:
	var p: AKPatch
	match program:
		112:  # tinkle bell: a small brass hand bell, its clapper falling back for a second, fainter strike
			var bell := _struck([[1.0, -18, 0.42], [2.697, -15, 0.24], [3.837, -19, 0.17], [3.86, -24, 0.17], [4.034, -19, 0.08], [4.869, -10, 0.1], [4.908, -16, 0.085], [5.852, -18, 0.08], [7.437, -22, 0.05], [7.684, -24, 0.045], [8.665, -25, 0.035], [10.6, -31, 0.028]])
			p = _new([{shape = "modal", modes = bell, normalize = false, semitones = 12.0, level = 1.0, phase_spread = 1.0, contact_ms = 0.012, contact_velocity = 3.0, vary_db = 3.0, drift = 0.0},
				{shape = "modal", modes = bell, semitones = 12.0, cents = 4.0, normalize = false, level = 0.4, phase_spread = 1.0, contact_ms = 0.03, vary_db = 5.0, level_env = 4, drift = 0.0},
				{shape = "cluster", bands = [[683.0, -14.0, 0.005], [1366.0, -2.0, 0.003], [2731.0, 0.0, 0.005], [5365.0, -8.0, 0.009]], count = 90, track = 0.5, level = 0.28, semitones = 12.0, contact_ms = 0.008, contact_velocity = 3.0, velocity_sens = 0.4, drift = 0.0}],
				{type = "highpass", cutoff_hz = 400.0, q = 0.6}, {attack_s = 0.0003, decay_s = 6.0, sustain = 1.0, release_s = 0.35, curve = "exp"})
			p.envelopes = [{stages = [{time_s = 0.085, level = 0.0, curve = "hold"}, {time_s = 0.0006, level = 1.0}], start = 0.0, sustain = 1, release_s = 0.35}]
			# The mod wheel shakes it: a jingle of fast random tremolo.
			p.lfo2 = {shape = "smooth", rate_hz = 16.0}
			p.mods = [{source = "lfo2", via = "mod_wheel", dest = "amp", amount = 0.6}]
			p.effects = [_rev(0.16, 0.6, 10.0)]
		113:  # agogo: a hand-hammered iron cone, its mouth's modes close together, struck by a wooden stick
			p = _new([{shape = "modal", modes = _struck([[0.475, -29, 0.03], [0.83, -27, 0.06], [0.866, -23, 0.05], [0.866, -32, 0.1], [0.889, -24, 0.07], [0.938, -18, 0.04], [0.938, -28, 0.12], [1.0, -12, 0.1], [1.018, -19, 0.085], [2.21, -30, 0.1], [3.225, -28, 0.065], [4.02, -26, 0.06], [4.58, -22, 0.045], [4.6, -18, 0.05], [4.6, -29, 0.1], [5.23, -26, 0.075], [7.15, -21, 0.032], [7.42, -26, 0.03], [7.57, -24, 0.015]]),
				normalize = false, semitones = 12.0, level = 1.4, phase_spread = 1.0, contact_ms = 0.012, contact_velocity = 3.0, vary_db = 2.5, drift = 0.0},
				{shape = "cluster", bands = [[175.0, -17.0, 0.01], [349.0, -9.0, 0.025], [698.0, -11.0, 0.02], [1396.0, -4.0, 0.02], [2743.0, 0.0, 0.007]], count = 90, track = 0.8, level = 0.22, semitones = 12.0, contact_ms = 0.008, contact_velocity = 3.0, vary_db = 3.0, velocity_sens = 0.3, drift = 0.0},
				{shape = "cluster", bands = [[349.0, -12.0, 0.12], [698.0, -17.0, 0.1], [1396.0, -2.0, 0.07], [2743.0, 0.0, 0.035]], count = 110, track = 0.8, level = 0.09, semitones = 12.0, contact_ms = 0.008, contact_velocity = 3.0, velocity_sens = 0.3, seed = 2, drift = 0.0}],
				{type = "lowpass", cutoff_hz = 15000.0, q = 0.6}, {attack_s = 0.0002, decay_s = 5.0, sustain = 1.0, release_s = 0.12, curve = "exp"})
			# The mod wheel is a hand on the bell.
			p.mods = [{source = "mod_wheel", dest = "cutoff", amount = -3.0}]
			p.effects = [_rev(0.1, 0.45), {type = "limiter", ceiling_db = -1.5, release_s = 0.05}]
		114:  # steel drums: the octave, twelfth and double octave hammered into the note take up the fundamental's energy
			# over 15-30 ms, the harder the hit the more; the neighbouring notes hum; rubber-tipped sticks
			p = _new([{shape = "modal", modes = _struck([[1.0, 0.0, 0.17], [1.997, -2.0, 0.14, 0.012], [2.004, -9.0, 0.2, 0.008], [2.0, -14.0, 0.03], [3.006, -16.0, 0.1, 0.01], [3.994, 1.0, 0.075, 0.03], [4.012, -9.0, 0.1, 0.03], [4.0, -13.0, 0.02], [5.0, -13.0, 0.06, 0.018], [5.99, -11.0, 0.055, 0.025], [6.0, -16.0, 0.015], [7.02, -21.0, 0.05, 0.022], [8.0, -18.0, 0.045, 0.03], [8.0, -20.0, 0.01], [10.0, -30.0, 0.035, 0.024]]),
				level = 0.85, normalize = false, phase_spread = 1.0, tilt_velocity = 6.0, vary_db = 2.5, decay_jitter = 0.1, drift = 0.0},
				{shape = "cluster", bands = [[260.0, -2.0, 0.11], [700.0, 0.0, 0.1], [1800.0, -8.0, 0.06], [5000.0, -18.0, 0.03]], count = 90, spacing = 0.7, track = 0.25, pan_spread = 0.5, level = 0.07, tilt_velocity = 3.0, velocity_sens = 0.5, drift = 0.0},
				{shape = "cluster", bands = [[250.0, -5.0, 0.007], [800.0, 0.0, 0.0045], [2500.0, -4.0, 0.003], [6000.0, -14.0, 0.0025], [13000.0, -27.0, 0.0015]], count = 140, track = 0.25, level = 0.55, contact_ms = 0.02, contact_velocity = 3.0, velocity_sens = 0.5, seed = 4, drift = 0.0}],
				{type = "lowpass", cutoff_hz = 12000.0, q = 0.6}, {attack_s = 0.0005, decay_s = 3.0, sustain = 0.2, release_s = 0.3, curve = "exp", time_key = 0.3})
			p.env2 = {attack_s = 0.0, decay_s = 0.05, sustain = 0.0, release_s = 0.05, curve = "exp"}
			# The skin is stretched at the strike: a hard hit starts a few cents sharp. The mod wheel rolls.
			p.lfo2 = {shape = "sine", rate_hz = 13.0}
			p.mods = [{source = "env2", via = "velocity", dest = "pitch", amount = 0.12}, {source = "lfo2", via = "mod_wheel", dest = "amp", amount = 0.5}]
			p.effects = [_rev(0.14, 0.55, 10.0)]
		115:  # woodblock: a slotted block, a ring of modes round the cavity's note and a crack of a few milliseconds
			p = _new([{shape = "modal", modes = _struck([[0.93, -25, 0.03], [0.964, -11, 0.016, 0.003], [1.0, 0, 0.009, 0.0035], [1.0, -17, 0.055], [1.018, -11, 0.018, 0.003], [1.05, -22, 0.035], [1.075, -16, 0.016, 0.003], [1.6, -24, 0.012], [2.256, -20, 0.009, 0.002], [2.35, -24, 0.008]]),
				normalize = false, semitones = 12.0, level = 1.0, phase_spread = 1.0, contact_ms = 0.06, contact_velocity = 2.5, vary_db = 2.5, drift = 0.0},
				{shape = "cluster", bands = [[174.0, -10.0, 0.006, 0.002], [348.0, 0.0, 0.0055, 0.003], [615.0, -6.0, 0.0045, 0.0025], [1123.0, -14.0, 0.0035, 0.002], [2407.0, -30.0, 0.002]], count = 130, spacing = 0.7, track = 0.8, semitones = 12.0, level = 0.9, contact_ms = 0.03, contact_velocity = 3.0, vary_db = 2.0, velocity_sens = 0.3, drift = 0.0}],
				{type = "lowpass", cutoff_hz = 12000.0, q = 0.6}, {attack_s = 0.0002, decay_s = 3.0, sustain = 1.0, release_s = 0.1, curve = "exp"})
			# The mod wheel muffles it (a hand on the block).
			p.mods = [{source = "mod_wheel", dest = "cutoff", amount = -3.0}]
			p.effects = [_rev(0.1, 0.4), {type = "limiter", ceiling_db = -0.3, release_s = 0.03}]
		116:  # taiko: a big nagado: a thick skin a semitone sharp at the strike, a heavy stick that stays on it for a
			# millisecond or two, the wooden body, a hall
			p = _new([{shape = "modal", modes = _struck([[1.0, 0, 0.15], [1.0, -5, 0.4], [1.5, -26, 0.3], [2.15, -6, 0.18], [2.6, -25, 0.2], [3.0, -15, 0.06], [3.02, -17, 0.19], [3.6, -25, 0.2], [4.26, -17, 0.05], [5.03, -15, 0.07], [5.9, -22, 0.09], [6.87, -22, 0.07], [8.5, -19, 0.05], [8.8, -25, 0.09]]),
				normalize = false, semitones = -24.0, level = 0.7, contact_ms = 0.1, contact_velocity = 3.5, vary_db = 3.0, drift = 0.0},
				{shape = "cluster", bands = [[126.0, -5.0, 0.018, 0.002], [252.0, -1.0, 0.014, 0.002], [490.0, 0.0, 0.01, 0.002], [980.0, -4.0, 0.008, 0.002], [1960.0, -8.0, 0.012, 0.0015], [3921.0, -13.0, 0.01, 0.0015], [7841.0, -19.0, 0.005, 0.0015], [15402.0, -28.0, 0.003, 0.0015]], count = 130, track = 0.35, level = 0.75, contact_ms = 0.03, contact_velocity = 4.5, vary_db = 3.0, pan_spread = 0.3, velocity_sens = 0.3, drift = 0.0},
				{shape = "cluster", bands = [[126.0, -9.0, 0.25], [252.0, -2.0, 0.22], [490.0, -2.0, 0.18], [980.0, -6.0, 0.15], [1960.0, -11.0, 0.14], [3921.0, -18.0, 0.13], [7841.0, -26.0, 0.12], [15402.0, -37.0, 0.1]], count = 170, track = 0.35, level = 0.2, contact_ms = 0.03, contact_velocity = 4.5, pan_spread = 0.5, velocity_sens = 0.3, seed = 2, drift = 0.0}],
				{type = "lowpass", cutoff_hz = 9000.0, q = 0.6}, {attack_s = 0.0005, decay_s = 5.0, sustain = 1.0, release_s = 0.5, curve = "exp"})
			p.env2 = {attack_s = 0.0, decay_s = 0.09, sustain = 0.0, release_s = 0.1, curve = "exp"}
			# The mod wheel strikes nearer the rim: less of the boom, more of the rest.
			p.mods = [{source = "env2", via = "velocity", dest = "osc1.pitch", amount = 1.6}, {source = "mod_wheel", dest = "osc1.level", amount = -0.6}, {source = "mod_wheel", dest = "osc2.level", amount = 0.4}]
			p.effects = [{type = "eq", low_db = 2.0, low_hz = 80.0}, _rev(0.26, 0.85, 18.0)]
		117:  # melodic tom: a concert tom, its two skins a couple of semitones sharp at the strike and settling in 50 ms
			p = _new([{shape = "modal", modes = _struck([[1.0, -5, 0.12], [1.0, -12, 0.28], [1.33, -27, 0.16], [1.69, -5, 0.04], [2.1, -5, 0.035], [2.24, -15, 0.08], [2.52, -6, 0.032], [2.52, -30, 0.14], [2.75, -22, 0.09], [2.95, -17, 0.11], [3.3, -11, 0.055], [3.3, -23, 0.13], [5.38, -22, 0.04], [5.6, -20, 0.045], [6.0, -22, 0.045]]),
				normalize = false, semitones = -12.0, level = 0.7, contact_ms = 0.08, contact_velocity = 3.0, vary_db = 3.0, drift = 0.0},
				{shape = "cluster", bands = [[176.0, -4.0, 0.018, 0.003], [339.0, 0.0, 0.015, 0.003], [677.0, -1.0, 0.012, 0.002], [1354.0, -6.0, 0.009, 0.0015], [2709.0, -11.0, 0.012, 0.0015], [5417.0, -15.0, 0.011, 0.0012], [10834.0, -20.0, 0.008, 0.001], [18960.0, -30.0, 0.004, 0.001]], count = 140, track = 0.35, level = 1.15, contact_ms = 0.015, contact_velocity = 4.5, vary_db = 3.0, pan_spread = 0.25, velocity_sens = 0.3, drift = 0.0},
				{shape = "cluster", bands = [[122.0, -14.0, 0.2], [244.0, -3.0, 0.055], [474.0, -6.0, 0.13], [948.0, -10.0, 0.12], [1896.0, -13.0, 0.09], [3792.0, -18.0, 0.08], [7584.0, -28.0, 0.08], [14897.0, -34.0, 0.05]], count = 170, track = 0.35, level = 0.13, contact_ms = 0.015, contact_velocity = 4.5, pan_spread = 0.4, velocity_sens = 0.3, seed = 2, drift = 0.0}],
				{type = "lowpass", cutoff_hz = 14000.0, q = 0.6}, {attack_s = 0.0004, decay_s = 5.0, sustain = 1.0, release_s = 0.35, curve = "exp"})
			p.env2 = {attack_s = 0.0, decay_s = 0.045, sustain = 0.0, release_s = 0.1, curve = "exp"}
			# The mod wheel deepens the drop (a slacker head).
			p.mods = [{source = "env2", via = "velocity", dest = "osc1.pitch", amount = 3.0}, {source = "env2", via = "mod_wheel", dest = "osc1.pitch", amount = 6.0}]
			p.effects = [_rev(0.14, 0.6, 10.0), {type = "limiter", ceiling_db = -0.3, release_s = 0.03}]
		118:  # synth drum: the hexagonal pads' voice: a click, a breath of noise and a triangle diving an octave
			p = _new([{shape = "triangle", semitones = -12.0, level = 0.8, phase = 0.25, drift = 0.0}, {shape = "noise", level = 0.3, level_env = 3, velocity_sens = 0.7},
				{shape = "cluster", bands = [[1500.0, 0.0, 0.002], [5000.0, 0.0, 0.0015], [12000.0, -10.0, 0.001]], count = 60, track = 0.0, level = 0.3, velocity_sens = 0.8, drift = 0.0}],
				{type = "lowpass", cutoff_hz = 2600.0, q = 1.1}, {attack_s = 0.0005, decay_s = 0.32, sustain = 0.0, release_s = 0.25, curve = "exp"})
			p.env2 = {attack_s = 0.0, decay_s = 0.13, sustain = 0.0, release_s = 0.2, curve = "exp"}
			p.env3 = {attack_s = 0.0, decay_s = 0.07, sustain = 0.0, release_s = 0.05, curve = "exp"}
			# The mod wheel is the bend knob.
			p.mods = [{source = "env2", dest = "osc1.pitch", amount = 12.0}, {source = "env2", via = "mod_wheel", dest = "osc1.pitch", amount = 14.0}, {source = "env2", dest = "cutoff", amount = 1.8}, {source = "velocity", dest = "cutoff", amount = 0.8}]
			p.effects = [{type = "saturate", drive_db = 4.0, mix = 0.5}, _rev(0.12, 0.5)]
		119:  # reverse cymbal: a suspended cymbal hit played backwards: each band swells as fast as it would have died, the
			# shimmer highest a third of a second before the end and melting away, then the strike's low tone and a stop
			p = _new([{shape = "cluster", bands = [[260.0, -12.0, 0.5], [430.0, -3.0, 0.5], [650.0, -2.0, 0.45], [1000.0, -9.0, 0.5, 0.05], [2000.0, -8.0, 0.5, 0.12], [3300.0, -3.0, 0.45, 0.2], [5000.0, -8.0, 0.4, 0.2], [8000.0, -22.0, 0.32, 0.17], [12000.0, -40.0, 0.25, 0.15]],
				count = 420, spacing = 0.4, level_jitter_db = 7.0, track = 0.5, pan_spread = 0.8, level = 0.6, reverse_s = 1.7, vary_db = 3.0, tilt_velocity = 4.0, drift = 0.0}],
				{type = "highpass", cutoff_hz = 220.0, q = 0.6}, {stages = [{time_s = 0.4, level = 1.0}, {time_s = 1.27, level = 1.0}, {time_s = 0.028, level = 0.0}], start = 0.0, sustain = -1})
			# Softer is darker, as a softer hit was; the mod wheel takes the lows away.
			p.mods = [{source = "mod_wheel", dest = "cutoff", amount = 3.0}]
			p.effects = [_rev(0.16, 0.7)]
	p.velocity_sens = 0.75
	p.polyphony = 12
	p.category = "perc"
	return p


## A steady noise of any colour: a blurred cluster, its bands [[hz, dB an octave], ...].
static func _colored(bands: Array, level: float, extra := {}) -> Dictionary:
	var b := []
	for r: Array in bands:
		b.append([float(r[0]), float(r[1]), 600.0, 0.0])
	var d := {shape = "cluster", bands = b, count = 120, spacing = 0.7, blur = 1.5, track = 0.5, level_jitter_db = 1.0, level = level, drift = 0.0}
	d.merge(extra, true)
	return d


## One person's clap, measured on two people clapping alone: up in a few ms, 7 dB down every 5 ms, then a faint tail
## of the palms; each has its own pitch and colour.
static func _clap(bands: Array, seed_: int) -> AKRecipe:
	var slow := []
	var fast := []
	for r: Array in bands:
		fast.append([float(r[0]), float(r[1]), 0.005, 0.0015])
		slow.append([float(r[0]), float(r[1]), 0.022, 0.001])
	var p := _new([{shape = "cluster", bands = fast, count = 110, spacing = 0.7, blur = 1.0, level = 1.0, seed = seed_, drift = 0.0},
		{shape = "cluster", bands = slow, count = 70, spacing = 0.7, blur = 1.0, level = 0.16, seed = seed_ + 1, drift = 0.0}],
		{type = "off"}, {attack_s = 0.0, decay_s = 2.0, sustain = 1.0, release_s = 0.02})
	return _rcp(&"patch", {patch = p, gate_s = 0.12, length_s = 0.16})


## A bird's phrase as two drawn curves, pitch (semitones / `span`) and level, `secs` long, from whistles
## [start, length, from, to, bend, warble (semitones), warble rate, level].
static func _bird_phrase(song: Array, secs: float, span: float) -> Array:
	var pitch := []
	var level := []
	for i in 256:
		var t := secs * i / 255.0
		var pv: float = pitch.back() if not pitch.is_empty() else float(song[0][2]) / span
		var lv := 0.0
		for w: Array in song:
			# Between whistles the pitch waits where the next one starts.
			if t < float(w[0]):
				pv = (float(w[2]) + 0.0) / span
				break
			var u := (t - float(w[0])) / float(w[1])
			if u >= 0.0 and u < 1.0:
				pv = (lerpf(float(w[2]), float(w[3]), u) + float(w[4]) * sin(PI * u) + float(w[5]) * sin(TAU * float(w[6]) * (t - float(w[0])))) / span
				lv = float(w[7]) * minf(1.0, minf(u, 1.0 - u) * float(w[1]) / 0.014) * (0.75 + 0.25 * sin(PI * u))
		pitch.append(snappedf(clampf(pv, -1.0, 1.0), 0.001))
		level.append(snappedf(lv, 0.001))
	level[255] = 0.0
	return [pitch, level]


## Sound effects family (120-127), each measured on recordings of the real thing (Freesound, all CC0; measured only).
## Most are noises whose bands swell and die at their own rates: blurred clusters. The key moves their pitch or size.
static func _sound_fx(program: int) -> AKPatch:
	var p: AKPatch
	match program:
		120:  # guitar fret noise: fingertips sliding on a wound string: each winding passed is a tick, so the squeal is a
			# pitch that follows the hand, up as it speeds away and down as it arrives, with its harmonics to 5 kHz
			p = _new([{shape = "saw", semitones = 13.0, level = 0.3, filter = "1"}, {shape = "pulse", width = 0.2, semitones = 13.3, level = 0.16, filter = "1"},
				_colored([[500, -12], [1100, 0], [2300, -2], [4500, -9], [8000, -24]], 0.18, {level_env = 4, filter = "none", track = 0.4}),
				{shape = "cluster", bands = [[250.0, -4.0, 0.02], [900.0, 0.0, 0.012], [3500.0, -10.0, 0.006]], count = 80, blur = 0.6, track = 0.3, level = 0.16, filter = "none", drift = 0.0}],
				{type = "bandpass", cutoff_hz = 1900.0, q = 0.7}, {stages = [{time_s = 0.03, level = 0.8}, {time_s = 0.14, level = 1.0}, {time_s = 0.16, level = 0.45}, {time_s = 0.08, level = 0.0}], sustain = -1})
			p.filter2 = {type = "highpass", cutoff_hz = 450.0, q = 0.7}
			p.filter_routing = "series"
			p.lfo1 = {shape = "custom", points = [-0.2, 0.3, 0.7, 0.95, 1.0, 0.9, 0.65, 0.35, 0.15, 0.2, 0.45, 0.6, 0.5, 0.2, -0.1], interp = "linear", once = true, rate_hz = 2.5}
			# The hand is never smooth: the windings come by unevenly.
			p.lfo2 = {shape = "smooth", rate_hz = 45.0}
			p.lfos = [{shape = "random", rate_hz = 700.0}]
			p.envelopes = [{stages = [{time_s = 0.05, level = 1.0}, {time_s = 0.2, level = 0.8}, {time_s = 0.12, level = 0.2}], start = 0.4, sustain = -1}]
			p.mods = [{source = "lfo1", dest = "osc1.pitch", amount = 10.0}, {source = "lfo1", dest = "osc2.pitch", amount = 10.0}, {source = "lfo2", dest = "osc1.pitch", amount = 0.7}, {source = "lfo2", dest = "osc2.pitch", amount = 0.6}, {source = "lfo3", dest = "osc1.pitch", amount = 0.5}, {source = "lfo3", dest = "osc2.pitch", amount = 0.5}, {source = "lfo2", dest = "amp", amount = 0.25},
				{source = "random", dest = "lfo1.rate", amount = 0.25}, {source = "random", dest = "pitch", amount = 1.5}, {source = "key", dest = "cutoff", amount = 0.6}, {source = "mod_wheel", dest = "lfo1.rate", amount = -1.2}]
			p.effects = [_rev(0.1, 0.45, 8.0)]
		121:  # breath noise: one breath let go through an open mouth, its formants, the air never steady, dying away
			p = _new([_colored([[160, -20], [300, -8], [520, 0], [800, -5], [1200, -8], [1700, -8], [2700, -11], [4200, -19], [8000, -30], [12000, -42]], 0.8, {count = 200}),
				_colored([[1500, -8], [3000, 0], [7000, -8], [13000, -20]], 0.1, {seed = 2})],
				{type = "lowpass", cutoff_hz = 4500.0, q = 0.6}, {stages = [{time_s = 0.16, level = 1.0, curve = "power", amount = 1.0}, {time_s = 0.5, level = 0.75}, {time_s = 1.5, level = 0.25, curve = "power", amount = -1.5}], sustain = 2, release_s = 0.25})
			p.env2 = {stages = [{time_s = 0.2, level = 1.0}, {time_s = 1.2, level = 0.0}], sustain = 1, release_s = 0.2}
			p.lfo2 = {shape = "smooth", rate_hz = 7.0}
			p.lfos = [{shape = "smooth", rate_hz = 23.0}]
			p.mods = [{source = "env2", dest = "cutoff", amount = 0.9}, {source = "lfo2", dest = "amp", amount = 0.14}, {source = "lfo3", dest = "amp", amount = 0.1}, {source = "lfo2", dest = "cutoff", amount = 0.25},
				{source = "velocity", dest = "cutoff", amount = 0.8}, {source = "mod_wheel", dest = "cutoff", amount = 1.2}]
			p.effects = [_rev(0.08, 0.35)]
		122:  # seashore: two sets of waves, each swelling, breaking and hissing back down the beach at its own pace, over
			# the sea's low roar, the foam ticking as it drains
			var wave := [-1.0, -0.98, -0.94, -0.86, -0.72, -0.45, 0.0, 0.6, 1.0, 0.82, 0.5, 0.2, -0.05, -0.25, -0.4, -0.52, -0.62, -0.7, -0.76, -0.82, -0.87, -0.91, -0.94, -0.97]
			var surf := [[180, -12], [400, -3], [800, 0], [1600, -2], [3200, -3], [6500, -4], [14000, -8]]
			p = _new([_colored([[45, -10], [110, -2], [250, 0], [600, -7], [1500, -16]], 0.26, {pan_spread = 0.9}),
				_colored(surf, 0.26, {count = 130, pan_spread = 0.7, pan = -0.35, seed = 2}), _colored(surf, 0.22, {count = 130, pan_spread = 0.7, pan = 0.4, seed = 3}),
				{shape = "grains", source = "noise", density = 260.0, grain_ms = 3.0, jitter = 1.0, pan_spread = 1.0, envelope = "perc", level = 0.05, filter = "2"}],
				{type = "lowpass", cutoff_hz = 9500.0, q = 0.5}, {attack_s = 0.7, decay_s = 1.0, sustain = 1.0, release_s = 1.5})
			p.filter2 = {type = "highpass", cutoff_hz = 3500.0, q = 0.6}
			p.filter_routing = "parallel"
			for o: Dictionary in p.oscillators.slice(0, 3):
				o.filter = "1"
			p.lfo1 = {shape = "custom", points = wave, interp = "linear", rate_hz = 0.125, phase = 0.2}
			p.lfo2 = {shape = "custom", points = wave, interp = "linear", rate_hz = 0.093, phase = 0.83}
			p.lfos = [{shape = "smooth", rate_hz = 0.5}, {shape = "custom", points = wave, interp = "linear", rate_hz = 0.125, phase = 0.06}]
			p.mods = [{source = "lfo1", dest = "osc2.level", amount = 0.2}, {source = "lfo2", dest = "osc3.level", amount = 0.17}, {source = "lfo1", dest = "osc1.level", amount = 0.12}, {source = "lfo2", dest = "osc1.level", amount = 0.08},
				{source = "lfo1", dest = "cutoff", amount = 0.5}, {source = "lfo4", dest = "osc4.level", amount = 0.045}, {source = "lfo3", dest = "amp", amount = 0.1}, {source = "lfo3", dest = "lfo2.rate", amount = 0.3},
				{source = "mod_wheel", dest = "lfo1.rate", amount = 1.2}, {source = "mod_wheel", dest = "lfo2.rate", amount = 1.2}, {source = "mod_wheel", dest = "lfo4.rate", amount = 1.2}]
			p.effects = [_rev(0.12, 0.7)]
		123:  # bird tweet: a small songbird, a whistle almost pure, phrases of slides, warbles and a trill between 2.5 and
			# 8 kHz (the robins'; the tune is its own), a garden round it
			var ph := _bird_phrase([[0.0, 0.11, 4, 9, 3, 0, 0, 0.8], [0.15, 0.09, 10, 6, 2, 0, 0, 0.9], [0.27, 0.16, 7, 1, 0, 1.2, 28, 1.0], [0.5, 0.05, 13, 11, 0, 0, 0, 0.6], [0.57, 0.05, 13, 11, 0, 0, 0, 0.7], [0.64, 0.05, 13, 11, 0, 0, 0, 0.8], [0.71, 0.05, 13, 11, 0, 0, 0, 0.8],
				[0.83, 0.22, 2, -4, -2, 0, 0, 1.0], [1.35, 0.13, 8, 12, 2, 0, 0, 0.7], [1.51, 0.2, 12, 3, 0, 2.2, 22, 1.0], [1.76, 0.1, -2, 4, 0, 0, 0, 0.9], [1.9, 0.045, 6, 9, 0, 0, 0, 0.7], [1.965, 0.045, 6, 9, 0, 0, 0, 0.8], [2.03, 0.045, 6, 9, 0, 0, 0, 0.8], [2.095, 0.045, 6, 9, 0, 0, 0, 0.7], [2.2, 0.26, 5, -5, -1, 0.5, 30, 1.0]], 3.4, 16.0)
			p = _new([{shape = "sine", semitones = 43.0, level = 0.0, drift = 0.0}, {shape = "sine", semitones = 55.0, level = 0.0, drift = 0.0}],
				{type = "off"}, {attack_s = 0.004, decay_s = 0.3, sustain = 1.0, release_s = 0.06})
			p.lfo1 = {shape = "custom", points = ph[0], interp = "linear", rate_hz = 1.0 / 3.4}
			p.lfo2 = {shape = "custom", points = ph[1], interp = "linear", rate_hz = 1.0 / 3.4}
			p.lfos = [{shape = "smooth", rate_hz = 60.0}, {shape = "smooth", rate_hz = 0.4}]
			p.mods = [{source = "lfo1", dest = "pitch", amount = 16.0}, {source = "lfo2", dest = "osc1.level", amount = 0.6}, {source = "lfo2", dest = "osc2.level", amount = 0.02}, {source = "key", dest = "pitch", amount = -5.0},
				{source = "lfo3", dest = "pitch", amount = 0.12}, {source = "lfo4", dest = "lfo1.rate", amount = 0.22}, {source = "lfo4", dest = "lfo2.rate", amount = 0.22}, {source = "lfo4", dest = "pitch", amount = 0.8}, {source = "mod_wheel", dest = "lfo1.rate", amount = 0.8}, {source = "mod_wheel", dest = "lfo2.rate", amount = 0.8}]
			p.effects = [_rev(0.2, 0.65, 25.0)]
		124:  # telephone ring: a 1950s desk set: a clapper between two brass gongs a third apart, twenty strokes a second on
			# each, two seconds on, two off, the gongs ringing on after
			var gong := func(f: float, d: float) -> Array:
				return _struck([[f, -5.0, 0.4 * d], [f * 2.607, -7.0, 0.5 * d], [f * 4.683, 0.0, 0.55 * d], [f * 5.6, -14.0, 0.3 * d], [f * 7.157, -3.0, 0.12 * d], [f * 9.4, -8.0, 0.06 * d]])
			p = _new([{shape = "modal", modes = gong.call(1.0, 1.0), normalize = false, excite_from = 3, semitones = 28.0, level = 1200.0, pan = -0.15, drift = 0.0},
				{shape = "modal", modes = gong.call(1.221, 0.9), normalize = false, excite_from = 4, semitones = 28.0, level = 1200.0, pan = 0.15, drift = 0.0},
				{shape = "grains", source = "noise", density = 20.0, grain_ms = 1.5, jitter = 0.04, envelope = "perc", level = 0.2, level_env = 4, drift = 0.0},
				{shape = "grains", source = "noise", density = 20.0, grain_ms = 1.5, jitter = 0.04, envelope = "perc", delay_s = 0.025, level = 0.2, level_env = 4, drift = 0.0}],
				{type = "highpass", cutoff_hz = 350.0, q = 0.6}, {attack_s = 0.001, decay_s = 0.1, sustain = 1.0, release_s = 0.5, curve = "exp"})
			p.envelopes = [{stages = [{time_s = 0.005, level = 1.0}, {time_s = 1.99, level = 1.0}, {time_s = 0.005, level = 0.0}, {time_s = 2.0, level = 0.0}], loop = [0, 3], sustain = 3, release_s = 0.01}]
			p.key_levels = [[72, 0.0], [84, 8.0], [96, 11.0]]   # the gongs' upper modes pass hearing
			p.mods = [{source = "mod_wheel", dest = "cutoff", amount = 2.0}]
			p.effects = [_rev(0.1, 0.45, 8.0)]
		125:  # helicopter: each blade slaps the air, a thump of 100-600 Hz gone before the next; the tail rotor drones, the
			# turbine hisses, and the ground's echo slides through it all as it moves
			var slap := [1.0, 0.72, 0.5, 0.34, 0.23, 0.15, 0.09, 0.05, 0.02, 0.0, 0.0, 0.0, 0.0, 0.0, 0.05, 0.35]
			p = _new([_colored([[50, -13], [110, -3], [230, 0], [450, -2], [900, -9], [1800, -20], [4000, -36]], 0.15, {count = 170, pan_spread = 0.5, track = 0.2}),
				_colored([[700, -2], [1500, 0], [3500, -7], [9000, -20]], 0.035, {pan_spread = 0.6, track = 0.2, seed = 2}),
				{shape = "partials", partials = [{ratio = 1.0, level = 0.5}, {ratio = 2.0, level = 1.0}, {ratio = 3.0, level = 0.8}, {ratio = 4.0, level = 0.3}, {ratio = 5.0, level = 0.2}, {ratio = 7.0, level = 0.1}], fixed_hz = 68.0, level = 0.035, filter = "none"}],
				{type = "lowpass", cutoff_hz = 2600.0, q = 0.6}, {attack_s = 0.9, decay_s = 0.5, sustain = 1.0, release_s = 0.9})
			p.lfo2 = {shape = "custom", points = slap, interp = "linear", rate_hz = 12.5}
			p.lfo1 = {shape = "smooth", rate_hz = 0.22}
			p.lfos = [{shape = "smooth", rate_hz = 9.0}]
			p.mods = [{source = "lfo2", dest = "osc1.level", amount = 0.85}, {source = "lfo2", via = "lfo3", dest = "osc1.level", amount = 0.2}, {source = "lfo2", dest = "osc2.level", amount = 0.09}, {source = "lfo1", dest = "amp", amount = 0.22}, {source = "lfo1", dest = "cutoff", amount = 0.6},
				{source = "lfo1", dest = "osc3.pitch", amount = 0.35}, {source = "key", dest = "lfo2.rate", amount = 0.5}, {source = "key", dest = "osc3.pitch", amount = 6.0}, {source = "mod_wheel", dest = "cutoff", amount = 1.2}, {source = "mod_wheel", dest = "lfo2.rate", amount = 0.4}]
			p.effects = [{type = "flanger", rate_hz = 0.07, depth_ms = 4.0, feedback = 0.15, mix = 0.35}, _rev(0.1, 0.6)]
		126:  # applause: some sixty people, each clapping with their own hands a few times a second, and the hall they fill
			var crowd := [[110, -24], [300, -16], [600, -11], [1000, -4], [1600, 0], [2300, -1], [3200, -8], [5000, -14], [9000, -20]]
			p = _new([{shape = "grains", source = "sample", sample = _clap([[300, -14], [650, -9], [1000, -3], [1700, 0], [2300, -3], [3000, -13], [9000, -24]], 1), density = 52.0, grain_ms = 110.0, jitter = 1.0, spray = 3.0, pan_spread = 1.0, envelope = "perc", track = 0.4, level = 0.9},
				{shape = "grains", source = "sample", sample = _clap([[250, -10], [550, 0], [1000, -5], [2000, -8], [4500, -18], [9000, -26]], 5), density = 26.0, grain_ms = 110.0, jitter = 1.0, spray = 3.5, pan_spread = 1.0, envelope = "perc", track = 0.4, level = 0.6},
				{shape = "grains", source = "sample", sample = _clap([[500, -16], [1200, -5], [2800, 0], [5000, -7], [11000, -18]], 9), density = 30.0, grain_ms = 100.0, jitter = 1.0, spray = 3.0, pan_spread = 1.0, envelope = "perc", track = 0.4, level = 0.5},
				_colored(crowd, 0.05, {count = 160, pan_spread = 1.0})],
				{type = "lowpass", cutoff_hz = 9000.0, q = 0.5}, {attack_s = 0.6, decay_s = 1.0, sustain = 1.0, release_s = 1.1})
			p.lfo2 = {shape = "smooth", rate_hz = 0.5}
			p.mods = [{source = "lfo2", dest = "amp", amount = 0.14}, {source = "velocity", dest = "cutoff", amount = 0.5}, {source = "mod_wheel", dest = "osc4.level", amount = 0.15}]
			p.effects = [_rev(0.22, 0.8, 18.0)]
		127:  # gunshot: a blast of 15 ms, flat to the top; the ground's and the hills' echoes of it, and a long tail that
			# narrows to 500-1500 Hz as it dies
			p = _new([{shape = "cluster", bands = [[70.0, -6.0, 0.03], [180.0, -5.0, 0.028], [350.0, -3.0, 0.03], [700.0, 0.0, 0.032], [1400.0, 0.0, 0.034], [2800.0, -2.0, 0.032], [5600.0, -4.0, 0.028], [17000.0, -12.0, 0.018]], count = 230, spacing = 0.7, blur = 1.5, track = 0.3, level = 2.4, contact_ms = 0.01, contact_velocity = 4.0, drift = 0.0},
				{shape = "cluster", bands = [[90.0, -14.0, 0.2, 0.01], [350.0, -5.0, 0.3, 0.012], [700.0, 0.0, 0.42, 0.015], [1400.0, -1.0, 0.36, 0.015], [2800.0, -6.0, 0.22, 0.01], [5600.0, -10.0, 0.14, 0.008], [12000.0, -20.0, 0.08, 0.005]], count = 280, spacing = 0.7, blur = 1.5, track = 0.3, pan_spread = 1.0, level = 0.28, seed = 2, drift = 0.0},
				{shape = "sine", semitones = -26.0, level = 0.6, filter = "none", level_env = 3, drift = 0.0}],
				{type = "lowpass", cutoff_hz = 15000.0, q = 0.5}, {attack_s = 0.0, decay_s = 3.0, sustain = 1.0, release_s = 1.2, curve = "exp"})
			p.env2 = {attack_s = 0.0, decay_s = 0.035, sustain = 0.0, release_s = 0.05, curve = "exp"}
			p.env3 = {attack_s = 0.001, decay_s = 0.05, sustain = 0.0, release_s = 0.05, curve = "exp"}
			p.mods = [{source = "env2", dest = "osc3.pitch", amount = 17.0}, {source = "mod_wheel", dest = "cutoff", amount = -4.0}]
			p.effects = [{type = "saturate", drive_db = 7.0, tone_hz = 9000.0, mix = 0.6}, {type = "delay", time_ms = 46.0, feedback = 0.0, mix = 0.22, damp_hz = 7000.0}, {type = "delay", time_ms = 118.0, feedback = 0.2, mix = 0.2, damp_hz = 2200.0, mode = "pingpong"}, _rev(0.16, 0.88, 46.0), {type = "limiter", ceiling_db = -0.5, release_s = 0.08}]
	p.velocity_sens = 0.5
	p.polyphony = 8
	p.category = "fx"
	return p


## The bank as built here, referring to files under BANK_DIR: a patch per program (`programs`;
## `families` names each family's first program, for code that asks by family), a recipe per drum
## note 35-81 (`drums`, each with its lane, the GM name as a slug, and its choke group) and one for
## the notes around them (`drum_default`).
static func make_bank() -> AKBank:
	var b := AKBank.new()
	var fams := []
	for i in 16:
		fams.append(program_path(i * 8))
	b.families = fams
	var progs := {}
	for n in 128:
		progs[n] = program_path(n)
	b.programs = progs
	var drums := {}
	for note in DRUM_NAMES:
		var d := {lane = drum_slug(note), recipe = drum_path(note)}
		if DRUM_CHOKE.has(note):
			d["choke"] = DRUM_CHOKE[note]
		drums[int(note)] = d
	b.drums = drums
	b.drum_default = {lane = DRUM_OTHER, recipe = drum_path(0)}
	b.resource_name = "General MIDI bank"
	return b


## Load the shipped bank (null if its files are missing).
static func default_bank() -> AKBank:
	return load(DEFAULT_BANK) if ResourceLoader.exists(DEFAULT_BANK) else null


static func _new(oscs: Array, filt: Dictionary, amp: Dictionary) -> AKPatch:
	var p := AKPatch.new()
	var o: Array[Dictionary] = []
	for d in oscs:
		o.append(d)
	p.oscillators = o
	p.filter = filt
	p.amp_env = amp
	p.mods = []
	return p
