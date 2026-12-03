# SPDX-License-Identifier: Apache-2.0
@tool
extends AKVoice
## A synth patch as a recipe voice, so a recipe layer (and so a song lane, a
## cue, a recipe stream) can play an AKPatch:
##   {voice = &"patch", params = {patch = "res://addons/audio_kit/patches/saw_bass.tres", freq_hz = 110.0}}


## Without the native core a cluster of a thousand modes takes a minute a hit, so each is thinned to this many
## (its level and bands hold; a cymbal turns coarser).
const GDSCRIPT_MODES := 48


func version() -> int:
	return 100 + AKSynthCore.VERSION


func doc() -> String:
	return "Plays one note of an AKPatch (a resource or its path) through the synth engine: any sound the patch engine can make, in a recipe."


func schema() -> Dictionary:
	return {
		patch = param("", null, null, "The AKPatch, or its res:// path"),
		freq_hz = param(261.63, 8.0, 12000.0, "Pitch (sets the note; the sequencer retunes it)"),
		velocity = param(1.0, 0.0, 1.0, "Note velocity"),
		gate_s = param(0.3, 0.0, 30.0, "How long the note is held"),
		length_s = param(0.0, 0.0, 30.0, "Total length; 0 = gate plus five amp-release times"),
		hit = param(0, 0, 1000000, "Which take: each draws the patch's random parts (noise, phases, a strike's variation) anew; a recipe's round_robin sets it per hit"),
		stereo = param(false, null, null, "Keep the patch's stereo field (the recipe still pans the whole)"),
		controls = param([], null, null, "Controller moves during the note: [[seconds from its start, \"bend\" (-1..1) or \"mod_wheel\" (0..1), value], ...]"),
	}


func render(p: Dictionary, sr: int, _rng: RandomNumberGenerator) -> PackedFloat32Array:
	var buf := _play(p, sr)
	if buf == null:
		return PackedFloat32Array()
	# Mono: the recipe pans the layer. A panned patch keeps its balance as level.
	var patch := resolve(p.patch)
	if is_equal_approx(patch.pan, 0.0) and not _pans(patch):
		return buf.l
	var out := buf.l.duplicate()
	for i in out.size():
		out[i] = 0.5 * (buf.l[i] + buf.r[i])
	return out


func render_stereo(p: Dictionary, sr: int, _rng: RandomNumberGenerator) -> Array:
	if not bool(p.get("stereo", false)):
		return []
	var buf := _play(p, sr)
	return [buf.l, buf.r] if buf != null else []


func _play(p: Dictionary, sr: int) -> AKBuffer:
	var patch := resolve(p.patch)
	if patch == null:
		return null
	if _thins(patch):
		patch = patch.duplicate()
		patch.oscillators = patch.oscillators.duplicate(true)
		for o: Dictionary in patch.oscillators:
			if String(o.get("shape", "")) == "cluster":
				o.count = mini(int(o.get("count", 200)), GDSCRIPT_MODES)
	if int(p.get("hit", 0)) > 0:
		patch = patch.duplicate()
		patch.seed += 7919 * int(p.hit)
	var note := 69.0 + 12.0 * log(maxf(1.0, float(p.freq_hz)) / 440.0) / log(2.0)
	var gate := float(p.gate_s)
	var total: float = p.length_s if p.length_s > 0.0 else gate + patch.tail_s()
	var notes: Array = [{time_s = 0.0, note = note, velocity = float(p.velocity), length_s = gate}]
	for c in p.get("controls", []):
		var at := maxf(0.0, float(c[0]))
		if String(c[1]) == "bend":
			notes.append({time_s = at, bend = clampf(float(c[2]), -1.0, 1.0)})
		elif String(c[1]) == "mod_wheel":
			notes.append({time_s = at, mod_wheel = clampf(float(c[2]), 0.0, 1.0)})
	return AKSynth.render_notes(patch, notes, total, sr)


## Whether _play thins this patch's clusters: there is no native core and one is big.
static func _thins(patch: AKPatch) -> bool:
	if AKDsp.nat() != null:
		return false
	for o: Dictionary in patch.oscillators:
		if String(o.get("shape", "")) == "cluster" and int(o.get("count", 200)) > GDSCRIPT_MODES:
			return true
	return false


## The patch's content, so editing a patch saved in its own file re-bakes; and a mark on a thinned one, so it isn't
## taken from the cache once the native core is there.
func key_extra(params: Dictionary) -> Variant:
	var v: Variant = params.get("patch", "")
	if AKDsp.nat() == null and not (v is String and v == ""):
		var t := resolve(v)
		if t != null and _thins(t):
			return [t.describe(), "thinned"]
	if (v is String or v is StringName) and String(v) != "" and ResourceLoader.exists(String(v)):
		var p := resolve(v)
		return p.describe() if p else null
	return null


## An AKPatch from a resource or a path; no patch at all gives the default
## patch (a plain saw), anything else null with an error.
static func resolve(v: Variant) -> AKPatch:
	if v is AKPatch:
		return v
	if v == null or ((v is String or v is StringName) and String(v) == ""):
		return AKPatch.new()
	if (v is String or v is StringName) and String(v) != "":
		var r: Resource = load(String(v))
		if r is AKPatch:
			return r
	push_error("AK patch voice: '%s' is not an AKPatch" % [v])
	return null


static func _pans(patch: AKPatch) -> bool:
	for m in patch.mods:
		if String(m.get("dest", "")) == "pan":
			return true
	return false
