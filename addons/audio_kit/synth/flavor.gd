# SPDX-License-Identifier: Apache-2.0
@tool
## Flavor: a synth patch from a few knobs named for what you hear.
##
##   var patch := AKFlavor.build({lean_beefy = 0.6, shut_quack = 1.0, pump = true})
##
## Eighteen knobs and five switches (KNOBS, SWITCHES) sculpt a starting sound,
## the body (BODIES), into an ordinary AKPatch: oscillators, filter, envelopes,
## LFOs, matrix rows and effects, ending in a limiter. Eleven knobs are two-way (-1 .. 1, 0 is
## the base); seven only add (0 .. 1). A knob moves many settings at once, and
## knobs that move the same setting add up. The values at each end were tuned by
## ear, one control at a time: docs/plans/flavor-tab.md records them and why, and
## docs/plans/flavor-v2.md what Flavor v2 rebuilt on the expanded engine (modal
## materials, tape, drift, the formant filter, ensemble, rotary, spring, Galactic).
##
## The patch remembers the settings it came from (`settings_of`), with a
## fingerprint, so a patch edited afterwards can be told apart (`is_stale`).
## `level` evens out loudness with one fixed gain; `add_macros` gives a saved
## sound two performance macros; `randomise` (a new body too) and `mutate` (the
## same body) make new settings.
class_name AKFlavor
extends RefCounted

## The knobs, in display order. `two_way`: rests in the middle and turns
## either way toward `low` or `high`; otherwise it rests at 0 and only turns up.
const KNOBS: Array[Dictionary] = [
	{id = "lean_beefy", low = "Lean", high = "Beefy", two_way = true,
		hint = "Low-end weight: sub oscillators, lows and compression, or the lows cut away."},
	{id = "silky_gritty", low = "Silky", high = "Gritty", two_way = true,
		hint = "A smooth triangle with a clean sheen and air, or a rough saw with noise, a buzzing overtone and saturated tape."},
	{id = "smooth_grainy", low = "Smooth", high = "Grainy", two_way = true,
		hint = "Pure and even (no hiss, no rasp, the voices in tune), or broken into grains: a crackling cloud, then a granular shimmer an octave up."},
	{id = "woody_glassy", low = "Woody", high = "Glassy", two_way = true,
		hint = "The material: a struck wooden bar, quickly damped, or glass and then a bell ringing on."},
	{id = "murky_sparkly", low = "Murky", high = "Sparkly", two_way = true,
		hint = "Dark, closed and underwater, or open with a ting on every note and echoes that climb as they shimmer."},
	{id = "soft_struck", low = "Soft", high = "Struck", two_way = true,
		hint = "The very start of each note: a soft, felted swell, or a hard strike with a click and a snap of brightness."},
	{id = "pluck_bloom", low = "Pluck", high = "Bloom", two_way = true,
		hint = "How a note moves: a hard strike that dies at once, or a slow swell."},
	{id = "hum_sing", low = "Hum", high = "Sing", two_way = true,
		hint = "A voice joins in: a closed-mouth hum, or an open, sung \"ah\" with breath and vibrato."},
	{id = "shut_quack", low = "Shut", high = "Quack", two_way = true,
		hint = "A wah pedal: parked closed and nasal, or rocked open on every note with a mouth saying \"wow\"."},
	{id = "solo_crowd", low = "Solo", high = "Crowd", two_way = true,
		hint = "One exposed voice with vibrato, or many players spread wide."},
	{id = "dry_drenched", low = "Dry", high = "Drenched", two_way = true,
		hint = "No room and notes that stop dead, or echoes, a spring, and at the top a vast space that barely fades."},
	{id = "clean_filthy", low = "Clean", high = "Filthy", two_way = false,
		hint = "Dirt in stages: saturation, then a lopsided fuzz with a growl, then it folds over and crushes."},
	{id = "still_swirl", low = "Still", high = "Swirl", two_way = false,
		hint = "Movement: a string ensemble, then a rotary speaker spinning up, while each note swings across the stereo field."},
	{id = "steady_wonky", low = "Steady", high = "Wonky", two_way = false,
		hint = "Every oscillator drifts on its own, from analog warmth to a failing synth; at the top, tape wow and flutter."},
	{id = "haunted", low = "Calm", high = "Haunted", two_way = false,
		hint = "The uncanny: a slow, uneasy waver, ghost copies drifting off pitch, then frozen grains an octave down in a far, dark room."},
	{id = "note_chord", low = "Note", high = "Chord", two_way = false,
		hint = "Adds an octave, then a fifth, then a third, until one key plays a chord."},
	{id = "polite_farty", low = "Polite", high = "Farty", two_way = false,
		hint = "Flap, rasp, squelch and sag."},
	{id = "stiff_slinky", low = "Stiff", high = "Slinky", two_way = false,
		hint = "One note at a time, gliding from each note to the next."},
]
## The bodies: the starting sound every knob acts on, chosen from the page's
## toolbar. Each builds its own base state and declares its knob map: which of
## its settings the knobs' shared handles move (see _move), so a knob means the
## same thing on every body ("brighter", "more weight") whatever is underneath.
## `likes`: knobs Randomise pushes far on this body more often.
const BODIES: Array[Dictionary] = [
	{id = "analogue", name = "Analogue",
		hint = "A warm two-oscillator synth with a sub and a ladder filter: the neutral start.", likes = []},
	{id = "pluck", name = "Plucked string",
		hint = "A string plucked with a pick: bright partials whose highs die first, and the pick's scratch.", likes = ["soft_struck", "woody_glassy", "dry_drenched"]},
	{id = "mallet", name = "Struck bar",
		hint = "A marimba's wooden bar under a mallet: a round knock, quickly gone.", likes = ["soft_struck", "woody_glassy", "murky_sparkly"]},
	{id = "bell", name = "Bell",
		hint = "A cast bell: hum, prime and tierce ringing on for seconds, with a metal clang at the strike.", likes = ["haunted", "dry_drenched", "woody_glassy"]},
	{id = "bowed", name = "Bowed ensemble",
		hint = "A string section: stacked, detuned saws that swell in, an octave above, bow hiss and vibrato.", likes = ["solo_crowd", "pluck_bloom", "still_swirl"]},
	{id = "reed", name = "Reed",
		hint = "A single reed: a hollow pulse that turns nasal as it brightens, breath, a woody body.", likes = ["shut_quack", "hum_sing", "silky_gritty"]},
	{id = "pipe", name = "Pipe",
		hint = "A flute or open pipe: a soft near-sine tone on a breath, a chiff of air at the start, gentle vibrato.", likes = ["hum_sing", "smooth_grainy", "haunted"]},
	{id = "voice", name = "Voice",
		hint = "A small choir singing \"oh\": sung vowels on detuned voices, a breath, slow vibrato.", likes = ["hum_sing", "haunted", "solo_crowd"]},
	{id = "organ", name = "Organ",
		hint = "Tonewheel drawbars (16', 8', 5 1/3', 4'), a fading third-harmonic percussion, the scanner's chorus.", likes = ["still_swirl", "clean_filthy", "note_chord"]},
	{id = "epiano", name = "Electric piano",
		hint = "A tine piano: an FM bark that mellows as the note rings, a metal ping when struck hard.", likes = ["still_swirl", "soft_struck", "murky_sparkly"]},
	{id = "texture", name = "Texture",
		hint = "A granular cloud of short saw grains, scattered in pitch and across the stereo field, over a soft tone.", likes = ["smooth_grainy", "haunted", "dry_drenched"]},
]
const DEFAULT_BODY := "analogue"
## The switches, in display order.
const SWITCHES: Array[Dictionary] = [
	{id = "bounce", name = "Bounce", hint = "Held keys play one at a time, climbing two octaves in sixteenth notes."},
	{id = "pump", name = "Pump", hint = "The level ducks on every beat and swells back."},
	{id = "lofi", name = "Lo-Fi", hint = "A worn tape (wow, flutter, the highs gone), small and boxy, crushed, with hiss under every note."},
	{id = "wide", name = "Wide", hint = "Voices panned hard left and right, and a ping-pong delay."},
	{id = "minor", name = "Minor", hint = "The third that Note/Chord adds is minor, not major."},
]
## Where the settings are kept on a patch (Resource metadata, saved in its .tres).
const META_KEY := &"flavor"
const META_VERSION := 2
## The limiter that ends every Flavor patch.
const CEILING_DB := -1.0
## `level` leaves a patch alone within this many LU of the base sound.
const LOUDNESS_WINDOW := 3.0
## Ceilings for settings several knobs add to.
const MAX_RESONANCE := 0.8
const MAX_ENV_CUTOFF_OCT := 5.0
## The stages the knobs' own effects run in, in chain order.
const SLOTS: Array[String] = ["dirt", "move", "shimmer", "polish"]

## How many macros a saved sound gets (macro1, macro2).
const MACRO_COUNT := 2
## Knobs whose moves rows can barely follow (envelope times, glide, voice counts,
## drift): macros for them only when nothing else will do.
const MACRO_LAST := ["pluck_bloom", "stiff_slinky", "solo_crowd", "steady_wonky"]
## Effect settings a macro's rows can move (docs/synth.md, Effect settings), true where the row
## moves it in octaves.
const _FX_ROWS := {
	chorus = {rate_hz = true, depth_ms = false, delay_ms = true, spread = false, feedback = false},
	eq = {low_db = false, mid_db = false, high_db = false, low_hz = true, mid_hz = true, high_hz = true, mid_q = true},
	compressor = {threshold_db = false, ratio = false, knee_db = false, makeup_db = false},
	saturate = {drive_db = false, tone_hz = true, asymmetry = false, output_db = false},
	growl = {rate_hz = true, depth = false, jitter = false},
	crush = {bits = false},
	delay = {damp_hz = true, feedback = false},
	reverb = {room = false, damp = false, width = false},
	filter = {cutoff_hz = true},
	freqshift = {shift_hz = false, stereo = false, feedback = false},
	rotary = {speed = false, drive = false},
	exciter = {freq_hz = true, drive = false},
	waveshaper = {drive_db = false, output_db = false},
	ensemble = {slow_hz = false, fast_hz = false, slow_depth = false, fast_depth = false, width = false},
	tape = {hf_hz = true, drive_db = false, hyst = false, wow = false, flutter = false, output_db = false},
	spring = {decay_s = false, tone_hz = true, chirp = false},
	chow = {ratio = false, threshold_db = false, drive_db = false, tone_hz = true},
	granular = {position = false, size = false, pitch = false, density = false, texture = false, recycle = false, pan_spread = false, reverb = false},
}

static var _base_lufs := NAN


## Every control at rest: the base sound (of the default body).
static func defaults() -> Dictionary:
	var d := {body = DEFAULT_BODY}
	for k: Dictionary in KNOBS:
		d[k.id] = 0.0
	for sw: Dictionary in SWITCHES:
		d[sw.id] = false
	return d


## `settings` with every control present and in range (unknown keys dropped,
## an unknown body read as the default).
static func clean(settings: Dictionary) -> Dictionary:
	var d := defaults()
	if has_body(String(settings.get("body", ""))):
		d.body = String(settings.body)
	for k: Dictionary in KNOBS:
		if settings.has(k.id):
			d[k.id] = clampf(float(settings[k.id]), -1.0 if k.two_way else 0.0, 1.0)
	for sw: Dictionary in SWITCHES:
		if settings.has(sw.id):
			var v: Variant = settings[sw.id]
			d[sw.id] = v if v is bool else float(v) > 0.5
	return d


## True when `id` names a body in BODIES.
static func has_body(id: String) -> bool:
	for b: Dictionary in BODIES:
		if b.id == id:
			return true
	return false


## The patch for `settings` ({body: id, knob id: -1 .. 1 or 0 .. 1, switch id:
## bool}; missing controls are at rest, a missing body is the default). Controls
## apply in a fixed order, so the result does not depend on the order of the keys.
static func build(settings: Dictionary = {}) -> AKPatch:
	var v := clean(settings)
	var s := _body(v.body)
	s.minor = v.minor
	_lean_beefy(s, v.lean_beefy)
	_silky_gritty(s, v.silky_gritty)
	_woody_glassy(s, v.woody_glassy)
	_murky_sparkly(s, v.murky_sparkly)
	_solo_crowd(s, v.solo_crowd)
	_clean_filthy(s, v.clean_filthy)
	_shut_quack(s, v.shut_quack)
	_hum_sing(s, v.hum_sing)
	_smooth_grainy(s, v.smooth_grainy)
	_still_swirl(s, v.still_swirl)
	_note_chord(s, v.note_chord)
	_polite_farty(s, v.polite_farty)
	_steady_wonky(s, v.steady_wonky)
	_haunted(s, v.haunted)
	_stiff_slinky(s, v.stiff_slinky)
	_soft_struck(s, v.soft_struck)
	if v.bounce:
		_bounce(s)
	if v.pump:
		_pump(s)
	if v.lofi:
		_lofi(s)
	if v.wide:
		_wide(s)
	# The two that scale times other controls add to go last.
	_pluck_bloom(s, v.pluck_bloom)
	_dry_drenched(s, v.dry_drenched)
	for key: String in s.makeup:
		var x: float = v[key.left(-1)]
		s.gain_db += float(s.makeup[key]) * (maxf(x, 0.0) if key.ends_with("+") else maxf(-x, 0.0))
	var p := _assemble(s)
	p.category = "other"
	_stamp(p, v, 0.0)
	return p


## Rebuild `patch` in place from `settings`: the same object, so a synth that
## is playing it hears the change as an edit (its `changed` signal fires once).
## Its name and path stay; the level gain is dropped until `level` runs again.
static func apply_to(patch: AKPatch, settings: Dictionary) -> void:
	var built := build(settings)
	for prop: Dictionary in built.get_property_list():
		var usage: int = prop.usage
		if usage & PROPERTY_USAGE_SCRIPT_VARIABLE and usage & PROPERTY_USAGE_STORAGE:
			patch.set(prop.name, built.get(prop.name))
	patch.set_meta(META_KEY, built.get_meta(META_KEY))
	patch.emit_changed()


## The settings a Flavor patch was built from, or {} for any other patch.
static func settings_of(patch: AKPatch) -> Dictionary:
	if patch == null or not patch.has_meta(META_KEY):
		return {}
	var m: Variant = patch.get_meta(META_KEY)
	if not (m is Dictionary) or not ((m as Dictionary).get("settings") is Dictionary):
		return {}
	return clean((m as Dictionary).settings)


## True when a Flavor patch has been edited since it was built, so its stored
## settings no longer describe it. False for a patch that isn't a Flavor patch.
static func is_stale(patch: AKPatch) -> bool:
	if patch == null or not patch.has_meta(META_KEY):
		return false
	var m: Variant = patch.get_meta(META_KEY)
	return not (m is Dictionary) or String((m as Dictionary).get("fingerprint", "")) != fingerprint(patch)


## A hash of everything in the patch that makes sound. Numbers are rounded to
## 1e-9 first, so the last digit a .tres loses on the way back doesn't count as
## an edit.
static func fingerprint(patch: AKPatch) -> String:
	return var_to_str(_rounded(patch.compile())).md5_text()


static func _rounded(v: Variant) -> Variant:
	if v is float:
		return snappedf(v, 1e-9)
	if v is Dictionary:
		var d := {}
		for k: Variant in v:
			d[k] = _rounded(v[k])
		return d
	if v is Array or v is PackedFloat64Array or v is PackedFloat32Array:
		return Array(v).map(_rounded)
	return v


## The notes `level` measures a patch with: two bass notes and a chord.
static func reference_notes() -> Array:
	var n: Array = [
		{time_s = 0.0, note = "C2", velocity = 0.85, length_s = 0.4},
		{time_s = 0.5, note = "G2", velocity = 0.85, length_s = 0.4},
	]
	for k: String in ["A3", "C4", "E4", "G4"]:
		n.append({time_s = 1.0, note = k, velocity = 0.7, length_s = 0.8})
	return n


## A patch's loudness and peak on the reference notes: {lufs, peak_db}, measured
## ahead of its final gain and limiter.
static func measure(patch: AKPatch) -> Dictionary:
	var q: AKPatch = patch.duplicate(true)
	var fx: Array[Dictionary] = []
	for e: Dictionary in q.effects:
		if String(e.get("type", "")) != "limiter" and not e.get("flavor_gain", false):
			fx.append(e)
	q.effects = fx
	var b := AKSynth.render_notes(q, reference_notes(), 2.6)
	return {lufs = AKDynamics.lufs(b), peak_db = linear_to_db(maxf(b.peak(), 1e-9))}


## The base sound's loudness on the reference notes (measured once).
static func base_lufs() -> float:
	if is_nan(_base_lufs):
		_base_lufs = float(measure(build()).lufs)
	return _base_lufs


## The fixed gain that brings a sound measuring `m` ({lufs, peak_db}) to within
## LOUDNESS_WINDOW of the base: down to the window's top when it is louder, up
## to its bottom when it is quieter, but never so far up that its peaks pass the
## limiter's ceiling. 0 inside the window.
static func gain_for(m: Dictionary, base := NAN) -> float:
	var b := base_lufs() if is_nan(base) else base
	var over := float(m.lufs) - b
	if over > LOUDNESS_WINDOW:
		return LOUDNESS_WINDOW - over
	if over < -LOUDNESS_WINDOW:
		return clampf(-LOUDNESS_WINDOW - over, 0.0, maxf(0.0, CEILING_DB - float(m.peak_db)))
	return 0.0


## Even out loudness: measure `patch` and set its one fixed gain (a gain stage
## just ahead of the limiter; nothing that reacts to the signal). Returns the
## gain in dB. The stored fingerprint is refreshed.
static func level(patch: AKPatch) -> float:
	var g := gain_for(measure(patch))
	_set_gain(patch, g)
	if patch.has_meta(META_KEY):
		_stamp(patch, settings_of(patch), g)
	return g


## The macros a sound made from `settings` gets when saved: its MACRO_COUNT most
## expressive moves, as [{knob, from, to, name, rows}]. Each is a knob turned on
## from where it is (toward its end, or back toward rest when it is nearly
## there) as far as the patch's make-up allows, expressed as matrix rows from
## the macro (oscillator levels and pitch, the filters, the gain, the rows
## the knob changes, effect settings): at 0 the sound is as saved, at 1 near
## the knob's new position. Knobs furthest from rest come first; then the ones
## the body likes, then a few that read well on anything.
static func macros_for(settings: Dictionary) -> Array:
	var v := clean(settings)
	var a := build(v)
	var order: Array = []
	for k: Dictionary in KNOBS:
		if absf(float(v[k.id])) >= 0.05:
			order.append(k)
	order.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return absf(float(v[x.id])) > absf(float(v[y.id])))
	var more: Array = []
	for b: Dictionary in BODIES:
		if b.id == v.body:
			more.append_array(b.likes)
	more.append_array(["murky_sparkly", "dry_drenched", "shut_quack", "woody_glassy", "silky_gritty"])
	for id: String in more:
		for k: Dictionary in KNOBS:
			if k.id == id and not order.has(k):
				order.append(k)
	var last := order.filter(func(k: Dictionary) -> bool: return MACRO_LAST.has(k.id))
	order = order.filter(func(k: Dictionary) -> bool: return not MACRO_LAST.has(k.id))
	order.append_array(last)
	var out: Array = []
	var room := AKPatch.MAX_MODS - a.mods.size()
	var fx_room := AKPatch.MAX_FX_MODS
	for k: Dictionary in order:
		if out.size() >= MACRO_COUNT:
			break
		var m := _macro_move(v, a, k, out.size() + 1)
		if m.is_empty():
			continue
		# Share what rows are left: the first macro takes at most its half.
		var cap: int = room if out.size() == MACRO_COUNT - 1 else room / 2
		var rows: Array = []
		for r: Dictionary in m.rows:
			var is_fx := String(r.dest).begins_with("fx")
			if rows.size() < cap and (not is_fx or fx_room > 0):
				rows.append(r)
				fx_room -= int(is_fx)
		if rows.is_empty():
			continue
		m.rows = rows
		room -= rows.size()
		out.append(m)
	return out


## Give a Flavor patch its macros (macros_for its settings): rows from macro1 and
## macro2, the macros at 0 (the sound as it is), their names in the patch
## (AKPatch.macro_names). Returns the macros' names. The stored fingerprint is
## refreshed.
static func add_macros(patch: AKPatch) -> PackedStringArray:
	var st := settings_of(patch)
	var names := PackedStringArray()
	if st.is_empty():
		return names
	var mods: Array[Dictionary] = []
	for m: Dictionary in patch.mods:
		if not String(m.source).begins_with("macro") and not String(m.get("via", "")).begins_with("macro"):
			mods.append(m)
	var info: Array = []
	for m: Dictionary in macros_for(st):
		for r: Dictionary in m.rows:
			mods.append(r)
		names.append(m.name)
		info.append({knob = m.knob, from = m.from, to = m.to, name = m.name})
	patch.mods = mods
	patch.macros = [0.0, 0.0, 0.0, 0.0]
	AKPatch.set_macro_names(patch, Array(names))
	var meta: Dictionary = patch.get_meta(META_KEY)
	_stamp(patch, st, float(meta.get("level_gain_db", 0.0)), info)
	return names


# One knob's macro: from its position `x` toward a target as far as the patch
# keeps the same make-up (the same oscillators, effects, LFOs and envelopes),
# at least 0.15 of travel. {} when no such move exists.
static func _macro_move(v: Dictionary, a: AKPatch, k: Dictionary, n: int) -> Dictionary:
	var x := float(v[k.id])
	var targets: Array = []
	if absf(x) <= 0.85:
		targets.append((1.0 if x >= 0.0 else -1.0) if k.two_way else 1.0)
	if k.two_way and absf(x) < 0.05:
		targets.append(-1.0)
	if absf(x) >= 0.15:
		targets.append(0.0)
	for t: float in targets:
		var y := t
		while absf(y - x) >= 0.149:
			var st := v.duplicate()
			st[k.id] = y
			var rows: Variant = _macro_rows(a, build(st), "macro%d" % n)
			if rows != null and not (rows as Array).is_empty():
				var name: String = (k.high if x > 0.0 else k.low) if t == 0.0 else (k.high if y > 0.0 else k.low)
				return {knob = k.id, from = x, to = y, name = ("Less " + name) if t == 0.0 else name, rows = rows}
			y += 0.05 * signf(x - t)
	return {}


# Rows from `src` that carry patch `a` toward patch `b`, most telling first; null
# when the two are made differently (a row can't add an oscillator or effect).
static func _macro_rows(a: AKPatch, b: AKPatch, src: String) -> Variant:
	if a.oscillators.size() != b.oscillators.size() or a.effects.size() != b.effects.size() or a.lfos.size() != b.lfos.size() \
			or a.envelopes.size() != b.envelopes.size() or a.filter.get("type") != b.filter.get("type") \
			or a.filter2.get("type", "") != b.filter2.get("type", "") or a.filter_routing != b.filter_routing:
		return null
	for i in a.oscillators.size():
		if a.oscillators[i].shape != b.oscillators[i].shape or a.oscillators[i].get("filter", "") != b.oscillators[i].get("filter", ""):
			return null
	for i in a.effects.size():
		if a.effects[i].type != b.effects[i].type or a.effects[i].get("name", "") != b.effects[i].get("name", ""):
			return null
	var rows: Array = []
	var add := func(dest: String, amount: float, tol := 1e-4) -> void:
		if absf(amount) > tol:
			rows.append({source = src, dest = dest, amount = amount})
	for i in a.oscillators.size():
		var oa: Dictionary = a.oscillators[i]
		var ob: Dictionary = b.oscillators[i]
		var o := "osc%d." % (i + 1)
		add.call(o + "level", float(ob.get("level", 1.0)) - float(oa.get("level", 1.0)), 2e-3)
		add.call(o + "pitch", float(ob.get("semitones", 0.0)) - float(oa.get("semitones", 0.0))
			+ (float(ob.get("cents", 0.0)) - float(oa.get("cents", 0.0))) / 100.0, 1e-3)
		for key: String in ["position", "width"]:
			if oa.has(key) and ob.has(key):
				add.call(o + key, float(ob[key]) - float(oa[key]), 2e-3)
		if oa.has("fm_index") and ob.has("fm_index"):
			add.call(o + "fm", float(ob.fm_index) - float(oa.fm_index), 2e-3)
	add.call("cutoff", log(float(b.filter.cutoff_hz) / float(a.filter.cutoff_hz)) / log(2.0), 0.01)
	var ra := float(a.filter.get("resonance", 0.0))
	var rb := float(b.filter.get("resonance", 0.0))
	if ra > 0.02 and rb > 0.02:
		add.call("q", log(rb / ra) / log(2.0), 0.01)
	if a.filter2.has("vowel") and b.filter2.has("vowel"):
		add.call("vowel2", float(b.filter2.vowel) - float(a.filter2.vowel), 2e-3)
	add.call("amp", db_to_linear(b.gain_db - a.gain_db) - 1.0, 5e-3)
	# The rows the knob changes: the difference, scaled by the macro.
	var ma := {}
	for m: Dictionary in a.mods:
		ma["%s>%s" % [m.source, m.dest]] = m
	var mb := {}
	for m: Dictionary in b.mods:
		mb["%s>%s" % [m.source, m.dest]] = m
	for key: String in mb:
		var d := float(mb[key].amount) - (float(ma[key].amount) if ma.has(key) else 0.0)
		if absf(d) > 1e-4:
			rows.append({source = mb[key].source, dest = mb[key].dest, via = src, amount = d})
	for key: String in ma:
		if not mb.has(key) and absf(float(ma[key].amount)) > 1e-4:
			rows.append({source = ma[key].source, dest = ma[key].dest, via = src, amount = -float(ma[key].amount)})
	for pair: Array in [[a.lfo1, b.lfo1, "lfo1"], [a.lfo2, b.lfo2, "lfo2"]]:
		_lfo_rate_row(pair[0], pair[1], pair[2] + ".rate", add)
	for i in a.lfos.size():
		_lfo_rate_row(a.lfos[i], b.lfos[i], "lfo%d.rate" % (i + 3), add)
	# Effect settings, by their place in the chain.
	for i in a.effects.size():
		var ea: Dictionary = a.effects[i]
		var eb: Dictionary = b.effects[i]
		var keys: Dictionary = _FX_ROWS.get(String(ea.type), {}).duplicate()
		if ea.has("dry") or ea.has("wet"):
			keys.merge({dry = false, wet = false})
		elif ea.has("mix") and String(ea.type) != "airwindows":
			keys.mix = false
		for key: String in keys:
			if not ea.has(key) or not eb.has(key) or not (ea[key] is float or ea[key] is int):
				continue
			var fa := float(ea[key])
			var fb := float(eb[key])
			if keys[key]:
				if fa > 0.0 and fb > 0.0:
					add.call("fx%d.%s" % [i + 1, key], log(fb / fa) / log(2.0), 0.01)
			else:
				add.call("fx%d.%s" % [i + 1, key], fb - fa, 1e-3)
	return rows


static func _lfo_rate_row(la: Dictionary, lb: Dictionary, dest: String, add: Callable) -> void:
	if la.has("rate_hz") and lb.has("rate_hz") and not la.has("rate_sync") and float(la.rate_hz) > 0.0 and float(lb.rate_hz) > 0.0:
		add.call(dest, log(float(lb.rate_hz) / float(la.rate_hz)) / log(2.0), 0.01)


## New settings from scratch: a body picked at random (or `body`, when it names
## one), most knobs near rest, a few pushed far, and now and then a switch. The
## same seed gives the same sound, body included.
static func randomise(seed: int, body := "") -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var d := defaults()
	# The body is drawn first and always, so pinning it leaves the knobs as they were.
	var drawn: String = BODIES[rng.randi_range(0, BODIES.size() - 1)].id
	d.body = body if has_body(body) else drawn
	for k: Dictionary in KNOBS:
		var x := rng.randfn(0.0, 0.12)
		d[k.id] = clampf(x if k.two_way else absf(x) - 0.08, -1.0 if k.two_way else 0.0, 1.0)
	var far := rng.randi_range(3, 4)
	var order := range(KNOBS.size())
	var likes: Array = []
	for b: Dictionary in BODIES:
		if b.id == d.body:
			likes = b.likes
	for i in far:
		var j := rng.randi_range(i, order.size() - 1)
		# Half the time, one of the knobs this body likes (if not pushed already).
		if rng.randf() < 0.5 and not likes.is_empty():
			var want: int = KNOBS.map(func(kn: Dictionary) -> String: return kn.id).find(likes[rng.randi_range(0, likes.size() - 1)])
			var at := order.find(want)
			if at >= i:
				j = at
		var t: int = order[i]
		order[i] = order[j]
		order[j] = t
		var k: Dictionary = KNOBS[order[i]]
		var amount := rng.randf_range(0.5, 1.0)
		d[k.id] = amount * (-1.0 if k.two_way and rng.randf() < 0.5 else 1.0)
	for sw: Dictionary in SWITCHES:
		d[sw.id] = rng.randf() < 0.12
	return d


## A near neighbour of `settings`: each knob moves a little (`amount` 0 .. 1 is
## how far), and a switch rarely flips. The body stays.
static func mutate(settings: Dictionary, seed: int, amount := 0.15) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var d := clean(settings)
	for k: Dictionary in KNOBS:
		d[k.id] = clampf(float(d[k.id]) + rng.randfn(0.0, amount * 0.6), -1.0 if k.two_way else 0.0, 1.0)
	for sw: Dictionary in SWITCHES:
		if rng.randf() < amount * 0.15:
			d[sw.id] = not d[sw.id]
	return d


# --- the bodies -------------------------------------------------------------
#
# A body is a base state: the keys every knob function reads and adds to (osc,
# filter, the envelopes, mods, the effects' slots ...), plus its knob map. The
# map names the settings behind the handles knobs share, as paths into the
# state; a handle a body leaves out is one the knobs leave alone on it.
#
#   tone        the main voice's colour, 0 round .. 1 bright and square
#               (Silky/Gritty, Woody/Glassy, Murky/Sparkly, Polite/Farty)
#   sub         the weight beneath the note (Lean/Beefy)
#   bite        how far the filter envelope opens (env2 -> cutoff)
#   key_track   how far the filter follows the key
#   vel_track   how far the filter follows velocity
#
# `voice` is the main oscillator's index (what FM is sent into), and `chord`
# the oscillator Note/Chord's added notes copy (taking the main voice's tone).

static func _body(id: String) -> Dictionary:
	match id:
		"pluck": return _pluck()
		"mallet": return _mallet()
		"bell": return _bell()
		"bowed": return _bowed()
		"reed": return _reed()
		"pipe": return _pipe()
		"voice": return _voice()
		"organ": return _organ()
		"epiano": return _epiano()
		"texture": return _texture()
		_: return _analogue()


# A map entry is a path into the state (the knob's amount is added), a
# dictionary {path, scale, oct} (the amount times `scale` is added, or with `oct`
# the setting is multiplied by 2^(amount × scale)), or a list of dictionaries.
static func _move(s: Dictionary, handle: String, amount: float) -> void:
	var m: Variant = s.map.get(handle, [])
	var list: Array = m if m is Array and not (m as Array).is_empty() and m[0] is Dictionary else [m]
	for e: Variant in list:
		var path: Array = e.path if e is Dictionary else e
		if path.is_empty():
			continue
		var scale: float = float(e.get("scale", 1.0)) if e is Dictionary else 1.0
		var at: Variant = s
		for i in path.size() - 1:
			at = at[path[i]]
		if e is Dictionary and e.get("oct", false):
			at[path.back()] = float(at[path.back()]) * pow(2.0, amount * scale)
		else:
			at[path.back()] = float(at[path.back()]) + amount * scale


# The one noise oscillator several controls share (Gritty's roughness, Lo-Fi's
# hiss, Struck's click): the body's own breath or bow noise when it has one,
# otherwise added silent on first use. Returns its index.
static func _noise(s: Dictionary) -> int:
	if int(s.noise) < 0:
		s.osc.append({shape = "noise", level = 0.0})
		s.noise = s.osc.size() - 1
	return int(s.noise)


# The mouth Quack and Hum/Sing share: a formant filter (filter 2, in parallel
# with the body's) parked at "oo", and a saw through it, silent until they raise
# it. Returns the saw.
static func _mouth(s: Dictionary) -> Dictionary:
	if (s.filter2 as Dictionary).is_empty():
		s.filter2 = {type = "formant", vowel = 0.85, formant_set = "tenor", formant_q = 1.2}
		s.filter_routing = "parallel"
		s.osc.append({shape = "saw", level = 0.0, filter = "2"})
		s.mouth = s.osc.size() - 1
	return s.osc[s.mouth]


# The granular processor Grainy and Haunted share (Clouds): neutral until they
# move its settings, which add up from Clouds' defaults.
static func _granular(s: Dictionary) -> Dictionary:
	if (s.granular as Dictionary).is_empty():
		s.granular = {type = "granular", position = 0.5, size = 0.5, pitch = 0.0, density = 0.7, texture = 0.5, recycle = 0.0,
			pan_spread = 0.5, reverb = 0.0, freeze = 0.0, mix = 0.0}
	return s.granular


# The one tape machine several controls share (Gritty's saturation, Wonky's wow,
# Lo-Fi's wear): created on first use, neutral until they add to it.
static func _tape(s: Dictionary) -> Dictionary:
	if (s.tape as Dictionary).is_empty():
		s.tape = {type = "tape", drive_db = 0.0, hyst = 0.0, wow = 0.0, flutter = 0.0, bump_db = 0.0, hf_hz = 18000.0, output_db = 0.0, mix = 1.0}
	return s.tape


# Oscillator drift: cents add up; the rate is the fastest asked for.
static func _drift(s: Dictionary, cents: float, rate_hz: float) -> void:
	if (s.drift as Dictionary).is_empty():
		s.drift = {cents = 0.0, rate_hz = 0.0}
	s.drift.cents += cents
	s.drift.rate_hz = maxf(float(s.drift.rate_hz), rate_hz)


# What every body starts from (the analogue's settings); a body replaces what it
# needs. Every body keeps the ladder filter (the knobs move its cutoff,
# resonance and drive) and rows 0 .. 2 (env2, key and velocity to the cutoff;
# the bite, key_track and vel_track handles), so the knobs find them everywhere.
# Bodies keep to three oscillators: at full tilt the knobs add thirteen, and a
# patch holds sixteen.
static func _base() -> Dictionary:
	return {
		map = {bite = ["mods", 0, "amount"], key_track = ["mods", 1, "amount"], vel_track = ["mods", 2, "amount"]},
		voice = 0, noise = -1, grains = -1, grain_source = "saw",
		# Level make-up (dB at a knob's end, "id+" up, "id-" down) where a knob takes far
		# more from this body than from the analogue (Lean on a body whose weight is all
		# in its fundamental).
		makeup = {},
		# A body whose voices carry a constant offset (an FM pair at one pitch once its
		# two oscillators drift apart in phase, a narrow pulse) has it taken off before
		# the effects: in the echoes' and reverbs' loops it builds up.
		dc_block = false,
		chord = {shape = "morph", position = 0.55},
		osc = [],
		unison = 1, detune_cents = 0.0, spread = 0.3, crowd = false, force_one = false,
		filter = {type = "ladder", cutoff_hz = 2500.0, resonance = 0.2, drive = 1.2},
		cutoff_oct = 0.0,
		amp_env = {attack_s = 0.01, decay_s = 0.5, sustain = 0.6, release_s = 0.25},
		env2 = {attack_s = 0.0, decay_s = 0.35, sustain = 0.15, release_s = 0.25, curve = "exp"},
		env3 = {}, envelopes = [], lfos = {},
		# Rows 0 .. 2 are the base's; knobs change their amounts by index.
		mods = [
			{source = "env2", dest = "cutoff", amount = 1.0},
			{source = "key", dest = "cutoff", amount = 0.4},
			{source = "velocity", dest = "cutoff", amount = 0.5},
		],
		gain_db = -6.0, pitch_cents = 0.0, minor = false, mode = "poly", glide_s = 0.0, arp = {}, velocity_sens = 0.5,
		eq = {type = "eq", low_db = 0.0, low_hz = 150.0, mid_db = 0.0, mid_hz = 300.0, mid_q = 0.8, high_db = 0.0, high_hz = 5000.0},
		comp = {type = "compressor", threshold_db = -20.0, ratio = 1.0, makeup_db = 0.0},
		sat = {type = "saturate", drive_db = 4.0, tone_hz = 8000.0, mix = 0.5, output_db = 0.0, asymmetry = 0.0},
		filter2 = {}, filter_routing = "series", drift = {},
		tape = {}, mid_fx = [], spring = {}, granular = {},
		delay = {type = "delay", time_sync = "1/8.", feedback = 0.2, damp_hz = 3500.0, mix = 0.08},
		reverb = {type = "reverb", room = 0.45, damp = 0.5, width = 1.0, mix = 0.12},
		post_fx = [],
	}


# Merge `over` into the base state (dictionaries one level deep: `filter = {cutoff_hz = ...}`
# changes only the cutoff; `map` adds handles to the base's).
static func _with(over: Dictionary) -> Dictionary:
	var s := _base()
	for k: String in over:
		if over[k] is Dictionary and s.get(k) is Dictionary and not (s[k] as Dictionary).is_empty() and k != "lfos":
			(s[k] as Dictionary).merge(over[k], true)
		else:
			s[k] = over[k]
	return s


# A material's modes (AKPatch.MATERIALS) as an explicit list, `ratio` times up,
# scaled as a modal oscillator of that material, `hardness`, `decay_s` and
# `level` would scale them (normalised, softened, damped), so two materials can
# share one bank and sound as two oscillators did.
static func _material_modes(material: String, ratio: float, hardness: float, decay_s: float, level: float) -> Array:
	var m: Dictionary = AKPatch.MATERIALS[material]
	var lv := []
	var norm := 0.0
	for k in (m.ratios as Array).size():
		var l := float(m.levels[k]) * pow(float(m.ratios[k]), -2.0 * (1.0 - hardness))
		lv.append(l)
		norm += l * l
	var out := []
	for k in lv.size():
		var r := float(m.ratios[k])
		out.append({ratio = r * ratio, level = level * float(lv[k]) / sqrt(norm), decay_s = decay_s * pow(r, -float(m.damping))})
	return out


static func _analogue() -> Dictionary:
	return _with({
		map = {tone = ["osc", 0, "position"], sub = ["osc", 1, "level"]},
		osc = [
			{shape = "morph", position = 0.55, level = 0.6},
			{shape = "sine", semitones = -12.0, level = 0.25},
		],
		unison = 2, detune_cents = 8.0,
	})


# Plucked string: a harmonic series struck at once, its highs dying first (as
# a string's do), slightly stretched; the pick's scratch (a burst of noise on
# env4); a sub the Beefy side brings in. The amp envelope is the string's decay,
# so whatever the knobs add is plucked with it.
static func _pluck() -> Dictionary:
	return _with({
		map = {tone = {path = ["osc", 0, "hardness"], scale = 0.9}, sub = ["osc", 2, "level"],
			strike = [{path = ["osc", 0, "hardness"], scale = 0.3}, {path = ["osc", 1, "level"], scale = 0.2}]},
		chord = {shape = "partials", partials = 8, rolloff = 1.0, hardness = 0.7, decay_s = 1.6, damping = 0.8, stretch = 0.0002},
		osc = [
			{shape = "partials", partials = 16, rolloff = 1.0, hardness = 0.7, decay_s = 1.6, damping = 0.8, stretch = 0.0002, level = 0.75},
			{shape = "noise", level = 0.2, level_env = 4},
			{shape = "sine", semitones = -12.0, level = 0.0},
		],
		noise = 1,
		envelopes = [{attack_s = 0.0, decay_s = 0.012, sustain = 0.0, release_s = 0.01, curve = "exp"}],
		filter = {cutoff_hz = 4500.0, resonance = 0.1, drive = 1.0},
		amp_env = {attack_s = 0.001, decay_s = 1.8, sustain = 0.0, release_s = 0.2, curve = "exp"},
		env2 = {attack_s = 0.0, decay_s = 0.25, sustain = 0.25, release_s = 0.2, curve = "exp"},
		mods = [{source = "env2", dest = "cutoff", amount = 1.2}, {source = "key", dest = "cutoff", amount = 0.5},
			{source = "velocity", dest = "cutoff", amount = 0.8}],
		velocity_sens = 0.7,
		sat = {drive_db = 3.0, mix = 0.2},
		eq = {low_db = 1.5, low_hz = 160.0, mid_db = -2.0, mid_hz = 500.0},
		reverb = {mix = 0.15, room = 0.5},
		gain_db = -7.8,
		makeup = {"lean_beefy-": 7.0, "pluck_bloom+": 4.0},
	})


# Struck bar: a marimba bar's modes (1 : 3.92 : 9.24, damped fast) under a
# medium mallet, a second bank of the upper modes that velocity brings in (a
# harder hit), a sub for the Beefy side.
static func _mallet() -> Dictionary:
	return _with({
		map = {tone = {path = ["osc", 0, "hardness"], scale = 0.9}, sub = ["osc", 2, "level"],
			strike = [{path = ["osc", 1, "level"], scale = 0.3}, {path = ["osc", 0, "hardness"], scale = 0.25}]},
		chord = {shape = "modal", material = "wood", decay_s = 1.0, hardness = 0.6},
		osc = [
			{shape = "modal", material = "wood", decay_s = 1.0, hardness = 0.6, level = 0.8},
			{shape = "modal", modes = [{ratio = 3.92, level = 1.0}, {ratio = 9.24, level = 0.6}, {ratio = 16.2, level = 0.3}],
				decay_s = 0.35, damping = 1.0, velocity_sens = 1.0, level = 0.18},
			{shape = "sine", semitones = -12.0, level = 0.0},
		],
		filter = {cutoff_hz = 5000.0, resonance = 0.05, drive = 1.0},
		amp_env = {attack_s = 0.001, decay_s = 1.2, sustain = 0.0, release_s = 0.6, curve = "exp"},
		env2 = {attack_s = 0.0, decay_s = 0.2, sustain = 0.3, release_s = 0.3, curve = "exp"},
		mods = [{source = "env2", dest = "cutoff", amount = 0.8}, {source = "key", dest = "cutoff", amount = 0.5},
			{source = "velocity", dest = "cutoff", amount = 1.0}],
		velocity_sens = 0.7,
		sat = {drive_db = 2.0, mix = 0.2},
		eq = {mid_db = 2.0, mid_hz = 260.0},
		reverb = {mix = 0.16, room = 0.55},
		gain_db = -9.2,
		makeup = {"lean_beefy-": 8.0, "pluck_bloom+": 4.0},
	})


# Bell: a church bell's partials (hum, prime, tierce, quint, nominal ...) ringing
# for seconds, and a short metallic clang two octaves up at the strike.
static func _bell() -> Dictionary:
	return _with({
		map = {tone = {path = ["osc", 0, "hardness"], scale = 0.9}, strike = {path = ["osc", 1, "level"], scale = 0.25}},
		chord = {shape = "modal", material = "bell", decay_s = 4.0, hardness = 0.75},
		osc = [
			{shape = "modal", material = "bell", decay_s = 4.0, hardness = 0.75, level = 0.8},
			{shape = "modal", material = "metal", semitones = 24.0, decay_s = 0.5, hardness = 0.9, level = 0.18},
		],
		filter = {cutoff_hz = 7000.0, resonance = 0.0, drive = 1.0},
		amp_env = {attack_s = 0.001, decay_s = 5.0, sustain = 0.0, release_s = 2.5, curve = "exp"},
		env2 = {attack_s = 0.0, decay_s = 0.6, sustain = 0.4, release_s = 1.0, curve = "exp"},
		mods = [{source = "env2", dest = "cutoff", amount = 0.6}, {source = "key", dest = "cutoff", amount = 0.4},
			{source = "velocity", dest = "cutoff", amount = 0.8}],
		velocity_sens = 0.7,
		sat = {drive_db = 2.0, mix = 0.15},
		reverb = {mix = 0.2, room = 0.65},
		gain_db = -12.8,
		makeup = {"lean_beefy-": 6.5},
	})


# Bowed ensemble: a stacked, detuned saw section swelling in, an octave section
# above, bow hiss, delayed vibrato (lfo4), a body formant around 1.5 kHz.
static func _bowed() -> Dictionary:
	return _with({
		map = {tone = {path = ["osc", 0, "position"], scale = 0.6}, strike = {path = ["osc", 2, "level"], scale = 0.06}},
		chord = {shape = "morph", position = 0.68},
		osc = [
			{shape = "morph", position = 0.68, stack = 3, stack_cents = 14.0, level = 0.55},
			{shape = "morph", position = 0.68, semitones = 12.0, level = 0.16},
			{shape = "noise", level = 0.025},
		],
		noise = 2,
		unison = 2, detune_cents = 10.0, spread = 0.6,
		filter = {cutoff_hz = 2200.0, resonance = 0.1, drive = 1.0},
		amp_env = {attack_s = 0.18, decay_s = 0.6, sustain = 0.85, release_s = 0.5},
		env2 = {attack_s = 0.25, decay_s = 0.8, sustain = 0.6, release_s = 0.5, curve = "exp"},
		mods = [{source = "env2", dest = "cutoff", amount = 0.8}, {source = "key", dest = "cutoff", amount = 0.4},
			{source = "velocity", dest = "cutoff", amount = 0.5}, {source = "lfo4", dest = "pitch", amount = 0.1}],
		lfos = {4: {shape = "sine", rate_hz = 5.2, delay_s = 0.35}},
		sat = {drive_db = 2.0, mix = 0.3},
		eq = {low_db = -3.0, low_hz = 120.0, mid_db = 2.5, mid_hz = 1500.0},
		reverb = {mix = 0.22, room = 0.6},
		gain_db = -7.3,
	})


# Reed: a pulse (hollow at 0.4, nasal and sax-like as it narrows), breath, a
# filter that opens as the breath comes in, a woody body around 1.1 kHz, delayed
# vibrato (lfo4).
static func _reed() -> Dictionary:
	return _with({
		map = {tone = {path = ["osc", 0, "width"], scale = -0.4}, strike = {path = ["osc", 1, "level"], scale = 0.05}},
		chord = {shape = "pulse", width = 0.4},
		osc = [
			{shape = "pulse", width = 0.4, level = 0.6},
			{shape = "noise", level = 0.035},
		],
		noise = 1,
		filter = {cutoff_hz = 1500.0, resonance = 0.3, drive = 1.3},
		amp_env = {attack_s = 0.035, decay_s = 0.3, sustain = 0.85, release_s = 0.1},
		env2 = {attack_s = 0.04, decay_s = 0.3, sustain = 0.6, release_s = 0.15, curve = "exp"},
		mods = [{source = "env2", dest = "cutoff", amount = 1.0}, {source = "key", dest = "cutoff", amount = 0.6},
			{source = "velocity", dest = "cutoff", amount = 0.8}, {source = "lfo4", dest = "pitch", amount = 0.08}],
		lfos = {4: {shape = "sine", rate_hz = 5.0, delay_s = 0.5}},
		dc_block = true,
		sat = {drive_db = 6.0, mix = 0.4},
		eq = {low_db = -2.0, low_hz = 150.0, mid_db = 3.0, mid_hz = 1100.0},
		reverb = {mix = 0.14},
		gain_db = -13.4,
	})


# Pipe: a near-sine (between sine and triangle) on a breath, the overblown octave
# faint above, a chiff of air at each note (env4 into the breath's level), and a
# flute's vibrato, more in level than in pitch (lfo4).
static func _pipe() -> Dictionary:
	return _with({
		map = {tone = {path = ["osc", 0, "position"], scale = 0.6}, strike = {path = ["mods", 3, "amount"], scale = 0.4}},
		chord = {shape = "morph", position = 0.15},
		osc = [
			{shape = "morph", position = 0.15, level = 0.6},
			{shape = "noise", level = 0.03},
			{shape = "sine", semitones = 12.0, level = 0.1},
		],
		noise = 1,
		envelopes = [{attack_s = 0.005, decay_s = 0.05, sustain = 0.0, release_s = 0.02, curve = "exp"}],
		filter = {cutoff_hz = 2400.0, resonance = 0.1, drive = 1.0},
		amp_env = {attack_s = 0.05, decay_s = 0.2, sustain = 0.9, release_s = 0.15},
		env2 = {attack_s = 0.05, decay_s = 0.3, sustain = 0.7, release_s = 0.15, curve = "exp"},
		mods = [{source = "env2", dest = "cutoff", amount = 0.6}, {source = "key", dest = "cutoff", amount = 0.6},
			{source = "velocity", dest = "cutoff", amount = 0.5}, {source = "env4", dest = "osc2.level", amount = 0.3},
			{source = "lfo4", dest = "pitch", amount = 0.06}, {source = "lfo4", dest = "amp", amount = 0.08}],
		lfos = {4: {shape = "sine", rate_hz = 4.6, delay_s = 0.4}},
		sat = {drive_db = 2.0, mix = 0.2},
		eq = {high_db = 2.0, high_hz = 6000.0},
		reverb = {mix = 0.2, room = 0.55},
		gain_db = -5.8,
		makeup = {"lean_beefy-": 10.0},
	})


# Voice: the vowel wavetable (a e i o u on a saw) parked at "oh", stacked and
# detuned into a few singers, a breath, delayed vibrato (lfo4). Brighter moves
# toward "ee" and "eh", rounder toward "oo".
static func _voice() -> Dictionary:
	return _with({
		map = {tone = {path = ["osc", 0, "position"], scale = -1.0}, strike = {path = ["osc", 1, "level"], scale = 0.04}},
		chord = {shape = "table", table = "vowel", position = 0.7},
		osc = [
			{shape = "table", table = "vowel", position = 0.7, stack = 3, stack_cents = 16.0, level = 0.6},
			{shape = "noise", level = 0.02},
		],
		noise = 1,
		unison = 2, detune_cents = 8.0, spread = 0.7,
		filter = {cutoff_hz = 4000.0, resonance = 0.0, drive = 1.0},
		amp_env = {attack_s = 0.12, decay_s = 0.4, sustain = 0.9, release_s = 0.45},
		env2 = {attack_s = 0.1, decay_s = 0.5, sustain = 0.6, release_s = 0.4, curve = "exp"},
		mods = [{source = "env2", dest = "cutoff", amount = 0.3}, {source = "key", dest = "cutoff", amount = 0.3},
			{source = "velocity", dest = "cutoff", amount = 0.4}, {source = "lfo4", dest = "pitch", amount = 0.12}],
		lfos = {4: {shape = "sine", rate_hz = 5.3, delay_s = 0.3}},
		sat = {drive_db = 2.0, mix = 0.2},
		reverb = {mix = 0.24, room = 0.65},
		gain_db = -5.1,
	})


# Organ: sine drawbars (16', 8', 5 1/3', 4') as one sustained bank, the upper
# drawbars as another (the tone handle pulls them out), a percussion of the
# third harmonic fading on env4, no velocity, the scanner's vibrato-chorus.
static func _organ() -> Dictionary:
	var low := [{ratio = 0.5, level = 0.7}, {ratio = 1.0, level = 1.0}, {ratio = 1.5, level = 0.55}, {ratio = 2.0, level = 0.75}]
	return _with({
		map = {tone = {path = ["osc", 2, "level"], scale = 0.5}, strike = {path = ["osc", 1, "level"], scale = 0.35}},
		chord = {shape = "partials", partials = low},
		osc = [
			{shape = "partials", partials = low, level = 0.6},
			{shape = "sine", semitones = 19.02, level = 0.15, level_env = 4},
			{shape = "partials", partials = [{ratio = 3.0, level = 0.5}, {ratio = 4.0, level = 0.6}, {ratio = 5.0, level = 0.3},
				{ratio = 6.0, level = 0.35}, {ratio = 8.0, level = 0.3}], level = 0.12},
		],
		envelopes = [{attack_s = 0.0, decay_s = 0.3, sustain = 0.0, release_s = 0.05, curve = "exp"}],
		filter = {cutoff_hz = 9000.0, resonance = 0.0, drive = 1.0},
		amp_env = {attack_s = 0.004, decay_s = 0.1, sustain = 1.0, release_s = 0.06},
		env2 = {attack_s = 0.0, decay_s = 0.3, sustain = 1.0, release_s = 0.1, curve = "exp"},
		mods = [{source = "env2", dest = "cutoff", amount = 0.0}, {source = "key", dest = "cutoff", amount = 0.2},
			{source = "velocity", dest = "cutoff", amount = 0.0}],
		velocity_sens = 0.0,
		sat = {drive_db = 6.0, mix = 0.5},
		mid_fx = [{type = "chorus", rate_hz = 6.8, depth_ms = 0.7, delay_ms = 2.0, voices = 1, mix = 0.3, slot = "move"}],
		reverb = {mix = 0.16, room = 0.6},
		gain_db = -12.4,
		makeup = {"lean_beefy-": 2.0, "pluck_bloom+": 4.0},
	})


# Electric piano: an FM pair (a sine carrier, a modulator at the same pitch whose
# depth falls on env4: the bark mellowing), velocity deepening the bark, and a
# tine's ping (a short, high sine, louder when struck hard).
static func _epiano() -> Dictionary:
	return _with({
		map = {tone = {path = ["osc", 0, "fm_index"], scale = 3.0}, strike = {path = ["osc", 1, "level"], scale = 0.12}},
		chord = {shape = "sine", fm_from = 3, fm_index = 1.2},
		osc = [
			{shape = "sine", fm_from = 3, fm_index = 1.2, level = 0.7},
			{shape = "sine", semitones = 45.7, level = 0.06, level_env = 5, velocity_sens = 1.0, drift = 0.0},
			{shape = "sine", level = 0.0, level_env = 4, drift = 0.0},
		],
		envelopes = [{attack_s = 0.0, decay_s = 0.8, sustain = 0.25, release_s = 0.3, curve = "exp"},
			{attack_s = 0.0, decay_s = 0.15, sustain = 0.0, release_s = 0.05, curve = "exp"}],
		filter = {cutoff_hz = 6000.0, resonance = 0.0, drive = 1.0},
		amp_env = {attack_s = 0.001, decay_s = 3.0, sustain = 0.0, release_s = 0.35, curve = "exp"},
		env2 = {attack_s = 0.0, decay_s = 0.4, sustain = 0.4, release_s = 0.3, curve = "exp"},
		mods = [{source = "env2", dest = "cutoff", amount = 0.5}, {source = "key", dest = "cutoff", amount = 0.3},
			{source = "velocity", dest = "cutoff", amount = 0.6}, {source = "velocity", dest = "osc1.fm", amount = 1.2}],
		velocity_sens = 0.7, dc_block = true,
		sat = {drive_db = 3.0, mix = 0.3},
		mid_fx = [{type = "chorus", rate_hz = 0.8, depth_ms = 2.0, delay_ms = 8.0, voices = 2, mix = 0.2, slot = "move"}],
		reverb = {mix = 0.14},
		gain_db = -7.8,
		makeup = {"lean_beefy-": 5.5},
	})


# Texture: a cloud of saw grains at the note (scattered a little in pitch,
# timing and across the stereo field) over a soft morph tone, swelling in.
static func _texture() -> Dictionary:
	return _with({
		map = {tone = ["osc", 1, "position"], sub = {path = ["osc", 1, "level"], scale = 0.5},
			grain = [{path = ["osc", 0, "grain_ms"], scale = -1.5, oct = true}, {path = ["osc", 0, "jitter"], scale = 0.3}]},
		voice = 1, grains = 0,
		chord = {shape = "morph", position = 0.3},
		osc = [
			{shape = "grains", source = "saw", density = 45.0, grain_ms = 90.0, jitter = 0.6, spray = 0.12, pan_spread = 0.7, level = 0.8},
			{shape = "morph", position = 0.3, level = 0.2},
		],
		spread = 0.5,
		filter = {cutoff_hz = 3500.0, resonance = 0.1, drive = 1.0},
		amp_env = {attack_s = 0.3, decay_s = 0.5, sustain = 0.85, release_s = 0.9},
		env2 = {attack_s = 0.2, decay_s = 0.8, sustain = 0.5, release_s = 0.8, curve = "exp"},
		mods = [{source = "env2", dest = "cutoff", amount = 0.6}, {source = "key", dest = "cutoff", amount = 0.4},
			{source = "velocity", dest = "cutoff", amount = 0.4}],
		reverb = {mix = 0.25, room = 0.7},
		delay = {mix = 0.12},
		gain_db = -8.6,
	})


# --- the knobs (u: how far up, d: how far down, each 0 .. 1) ---------------

static func _lean_beefy(s: Dictionary, k: float) -> void:
	var u := maxf(k, 0.0)
	var d := maxf(-k, 0.0)
	_move(s, "sub", 0.35 * u - 0.25 * d)
	if u > 0.0:
		s.osc.append({shape = "square", semitones = -12.0, level = 0.6 * u})
	s.eq.low_hz += 100.0 * u + 550.0 * d
	s.eq.low_db += 9.0 * u - 24.0 * d
	s.eq.mid_hz += 100.0 * d + 200.0 * u
	s.eq.mid_db += 10.0 * u - 8.0 * d
	s.eq.high_db += 6.0 * d + 4.0 * u
	s.comp.ratio += 3.0 * u
	s.comp.attack_s = 0.01 + 0.02 * u
	s.comp.makeup_db += 5.0 * u
	s.sat.drive_db += 8.0 * u
	s.sat.mix += 0.4 * u
	s.sat.output_db += -5.0 * u + 2.5 * u * u
	if d >= 0.75:
		s.force_one = true
	s.gain_db += -8.0 * u + 8.0 * d


static func _silky_gritty(s: Dictionary, k: float) -> void:
	var u := maxf(k, 0.0)
	var d := maxf(-k, 0.0)
	_move(s, "tone", 0.17 * u - 0.19 * d)
	if d > 0.0:
		# Sheen: pure tones one and two octaves up, and an exciter adding air above 4 kHz.
		s.osc.append({shape = "sine", semitones = 12.0, level = 0.3 * d})
		s.osc.append({shape = "sine", semitones = 24.0, level = 0.12 * d})
		s.mid_fx.append({type = "exciter", freq_hz = 800.0, drive = 0.8 * d, mix = 0.8 * d, slot = "polish"})
	if u > 0.0:
		# Roughness at the source: noise bending the main oscillator's phase, and a
		# hard-synced overtone. (Ladder drive and oscillator feedback dull the tone.)
		var n := _noise(s)
		var fm: Array = s.osc[s.voice].get("fm", [])
		fm.append({from = n + 1, index = 0.8 * u})
		s.osc[s.voice].fm = fm
		s.osc.append({shape = "saw", semitones = 19.0, sync_to = s.voice + 1, level = 0.35 * u})
		# And tape pushed into saturation, its hysteresis smearing the edges.
		var t := _tape(s)
		t.drive_db += 16.0 * u
		t.hyst += 0.6 * u
		t.output_db += 5.0 * u
	s.filter.drive += 1.8 * u - 0.6 * d
	s.filter.resonance += 0.25 * u - 0.15 * d
	s.cutoff_oct += 1.0 * u + 0.5 * d
	_move(s, "bite", 0.5 * u - 0.7 * d)
	s.sat.mix -= 0.4 * d
	s.eq.high_db += 4.0 * d
	s.amp_env.attack_s += 0.025 * d
	s.gain_db += 2.0 * u - 1.0 * d


static func _woody_glassy(s: Dictionary, k: float) -> void:
	var u := maxf(k, 0.0)
	var d := maxf(-k, 0.0)
	_move(s, "tone", 0.35 * d - 0.40 * u)
	if d > 0.0:
		# A struck wooden bar under every note: a marimba's modes, quickly damped.
		s.osc.append({shape = "modal", material = "wood", semitones = 12.0, decay_s = 0.35 - 0.15 * d, hardness = 0.85, level = 0.6 * d})
	if u > 0.0:
		# Glass two octaves up, ringing; past half way a bell joins an octave up (in
		# the same bank, the two materials' modes side by side: one oscillator).
		if u <= 0.5:
			s.osc.append({shape = "modal", material = "glass", semitones = 24.0, hardness = 1.0, decay_s = 1.0 + 1.5 * u, level = 0.45 * u})
		else:
			var modes := _material_modes("glass", 2.0, 1.0, 1.0 + 1.5 * u, 0.45 * u)
			modes.append_array(_material_modes("bell", 1.0, 0.8, 2.5, 0.5 * (u - 0.5) * 2.0))
			s.osc.append({shape = "modal", modes = modes, normalize = false, semitones = 12.0, level = 1.0})
	s.cutoff_oct += 1.5 * u - 1.0 * d
	s.filter.resonance += 0.15 * d - 0.10 * u
	_move(s, "bite", 1.5 * d)
	s.env2.decay_s += -0.27 * d + 0.4 * u
	s.env2.sustain += -0.15 * d
	s.amp_env.decay_s += -0.25 * d + 1.0 * u
	s.amp_env.sustain += -0.45 * d - 0.25 * u
	s.amp_env.release_s += -0.13 * d + 1.25 * u
	s.eq.mid_hz += 150.0 * d
	s.eq.mid_db += 6.0 * d
	s.eq.high_db += -4.0 * d + 5.0 * u
	s.sat.mix -= 0.3 * u
	s.gain_db += -1.5 * u - 0.5 * d - 4.0 * maxf(0.0, u - 0.5) * 2.0


static func _murky_sparkly(s: Dictionary, k: float) -> void:
	var u := maxf(k, 0.0)
	var d := maxf(-k, 0.0)
	s.cutoff_oct += 2.5 * u - 3.0 * d
	_move(s, "bite", -0.7 * d)
	_move(s, "key_track", 0.6 * u - 0.4 * d)
	_move(s, "vel_track", 0.5 * u - 0.3 * d)
	_move(s, "tone", 0.10 * u)
	if u > 0.0:
		# Shimmer: beating upper octaves; a ting on every note, struck partials three
		# octaves up that die on their own; chorus; and a frequency-shifted echo whose
		# repeats climb a few hertz each time round.
		s.osc.append({shape = "saw", semitones = 12.0, stack = 2, stack_cents = 18.0, level = 0.30 * u})
		s.osc.append({shape = "saw", semitones = 24.0, cents = -6.0, level = 0.15 * u})
		s.osc.append({shape = "partials", semitones = 36.0, filter = "none", level = 0.22 * u,
			partials = [{ratio = 1.0, level = 1.0, decay_s = 0.25}, {ratio = 2.76, level = 0.4, decay_s = 0.12}]})
		s.mid_fx.append({type = "chorus", rate_hz = 1.2, depth_ms = 3.0, delay_ms = 10.0, voices = 3, mix = 0.4 * u, slot = "move"})
		s.mid_fx.append({type = "freqshift", shift_hz = 4.0, stereo = 1.0, echo_ms = 110.0, feedback = 0.6 * u, mix = 0.3 * u, slot = "shimmer"})
		s.reverb.mix += 0.08 * u
		s.eq.high_hz -= 2000.0 * u
	s.eq.high_db += 10.0 * u - 12.0 * d
	s.eq.mid_hz += -50.0 * d
	s.eq.mid_db += 4.0 * d
	s.reverb.mix += 0.10 * d
	s.reverb.damp += 0.4 * d
	s.gain_db += 1.5 * u + 2.5 * d


static func _pluck_bloom(s: Dictionary, k: float) -> void:
	var u := maxf(k, 0.0)
	var d := maxf(-k, 0.0)
	s.amp_env.attack_s = s.amp_env.attack_s * pow(0.1, d) + 0.5 * u + 0.7 * u * u
	s.amp_env.decay_s += -0.32 * d
	s.amp_env.sustain += 0.4 * u - 0.55 * d
	s.amp_env.release_s = s.amp_env.release_s * pow(6.0, u) * pow(0.6, d)
	s.env2.attack_s += 1.0 * u
	s.env2.decay_s += -0.23 * d
	s.env2.sustain += 0.85 * u - 0.15 * d
	s.env2.release_s += 1.0 * u
	_move(s, "bite", 0.5 * u + 2.0 * d)
	s.cutoff_oct += -1.0 * u
	s.gain_db += -0.5 * u + 3.5 * d


static func _solo_crowd(s: Dictionary, k: float) -> void:
	var u := maxf(k, 0.0)
	var d := maxf(-k, 0.0)
	if u > 0.0:
		s.unison = int(floor(2.0 + 5.0 * u + 0.5))
		s.crowd = true
		s.mods.append({source = "random", dest = "pitch", amount = 0.12 * u})
		# No two players hold a pitch the same way: each voice wanders on its own.
		_drift(s, 6.0 * u, 0.4)
		if u > 0.5:
			s.mid_fx.append({type = "chorus", rate_hz = 0.6, depth_ms = 4.0, delay_ms = 14.0, voices = 3, mix = 0.5 * (u - 0.5) * 2.0, slot = "move"})
	if d >= 0.5:
		s.force_one = true
	if d > 0.0:
		# A soloist's delayed vibrato (lfo1).
		s.lfos[1] = {shape = "sine", rate_hz = 5.5, delay_s = 0.25}
		s.mods.append({source = "lfo1", dest = "pitch", amount = 0.3 * d})
	s.detune_cents += 37.0 * u - 8.0 * d
	s.spread += 0.7 * u - 0.3 * d
	s.reverb.width += -1.0 * d
	# Seven detuned voices partly cancel, and the chorus crossfades the dry away.
	s.gain_db += 5.0 * maxf(u - 0.5, 0.0) * 2.0


static func _clean_filthy(s: Dictionary, u: float) -> void:
	if u <= 0.0:
		return
	var t1 := clampf(u / 0.5, 0.0, 1.0)
	var t2 := clampf((u - 0.3) / 0.5, 0.0, 1.0)
	var t3 := clampf((u - 0.65) / 0.35, 0.0, 1.0)
	s.sat.drive_db += 20.0 * t1
	s.sat.mix += 0.5 * t1
	s.sat.asymmetry += 0.4 * t1
	s.sat.output_db += -11.0 * t1
	# A mid boost ahead of the saturation, so the dirt bites in the midrange.
	s.eq.mid_db += 8.0 * t1
	s.eq.mid_hz += 500.0 * t1
	if t2 > 0.0:
		# A lopsided fuzz (one side crushed, strong even harmonics), with a growl's rasp.
		s.mid_fx.append({type = "chow", threshold_db = -6.0 - 18.0 * t2, ratio = 2.0 + 18.0 * t2, drive_db = 6.0 + 6.0 * t2,
			tone_hz = 9000.0, mix = 0.85 * t2, slot = "dirt"})
		s.mid_fx.append({type = "growl", rate_hz = 45.0, depth = 0.3 + 0.4 * t2, jitter = 0.5 + 0.5 * t3, mix = 0.5 * t2, slot = "dirt"})
	if t3 > 0.0:
		# Then it folds over on itself and falls apart.
		s.mid_fx.append({type = "waveshaper", curve = "fold", drive_db = 3.0 + 12.0 * t3, post_lp_hz = 7000.0, output_db = -12.0 * t3, mix = 0.6 * t3, slot = "dirt"})
		s.mid_fx.append({type = "crush", bits = 12.0 - 9.0 * t3, hold = 1 + int(round(13.0 * t3)), mix = t3, slot = "dirt"})


static func _shut_quack(s: Dictionary, k: float) -> void:
	var u := maxf(k, 0.0)
	var d := maxf(-k, 0.0)
	s.cutoff_oct += -2.0 * u - 2.0 * d
	s.filter.resonance += 0.55 * u + 0.40 * d
	_move(s, "bite", 4.0 * u - 1.0 * d)
	_move(s, "vel_track", 1.5 * u - 0.5 * d)
	s.env2.attack_s += 0.04 * u
	s.env2.decay_s += -0.13 * u
	s.env2.sustain += -0.15 * u
	if u > 0.0:
		# A mouth beside the wah: a buzz through a vocal tract (filter 2, in parallel),
		# its vowel thrown from "oo" to "ah" by the same envelope. "Wow."
		# The wah steps back a little to let the mouth through.
		for o: Dictionary in s.osc:
			o.level = float(o.level) * (1.0 - 0.4 * u)
		_mouth(s).level += 1.0 * u
		s.mods.append({source = "env2", dest = "vowel2", amount = -0.85 * u})
	s.gain_db += 1.0 * u


static func _dry_drenched(s: Dictionary, k: float) -> void:
	var u := maxf(k, 0.0)
	var d := maxf(-k, 0.0)
	var t1 := clampf(u / 0.6, 0.0, 1.0)
	var t2 := clampf((u - 0.2) / 0.8, 0.0, 1.0)
	var t3 := clampf((u - 0.6) / 0.4, 0.0, 1.0)
	# A spring on the way up: in from 0.1, loudest at 0.45, gone by 0.8, where the
	# big reverb takes over (so the two heavy ones never run together).
	var ts := clampf(1.0 - absf(u - 0.45) / 0.35, 0.0, 1.0)
	s.delay.mix += 0.62 * t1 - 0.08 * d
	s.delay.feedback += 0.60 * t1
	s.delay.damp_hz += -1700.0 * t1
	if ts > 0.0:
		s.spring = {type = "spring", decay_s = 1.5 + 1.5 * ts, chirp = 0.6, length_ms = 35.0, tone_hz = 4500.0, width = 1.0, mix = 0.45 * ts}
	s.reverb.mix += 0.88 * t2 - 0.12 * d
	s.reverb.room += 0.53 * t2
	s.reverb.damp += 0.1 * t2
	if t3 > 0.0:
		# Galactic, a huge modulated space, after the room: the notes dissolve.
		# (Its dry_wet takes the dry away as 1 - (1 - x)^3: this asks for a wet share
		# of up to 0.6.)
		s.post_fx.append({type = "airwindows", name = "galactic", replace = 0.5, brightness = 0.4, detune = 0.5, bigness = 1.0,
			dry_wet = 1.0 - pow(1.0 - 0.6 * t3, 1.0 / 3.0)})
	s.amp_env.release_s *= pow(0.25, d)
	# Galactic hands back much less than it takes from the dry.
	s.gain_db += -2.0 * u - 12.0 * u * u + 12.0 * t3


static func _still_swirl(s: Dictionary, u: float) -> void:
	if u <= 0.0:
		return
	var t1 := clampf(u / 0.5, 0.0, 1.0)
	var t2 := clampf((u - 0.4) / 0.6, 0.0, 1.0)
	# A string ensemble's shimmering chorus first ...
	s.mid_fx.append({type = "ensemble", slow_hz = 0.5 + 0.3 * t1, slow_depth = 0.4 + 0.3 * t1, fast_hz = 6.0, fast_depth = 0.2 + 0.1 * t1,
		width = 1.0, dry = 1.0 - 0.35 * t1, wet = 0.75 * t1, slot = "move"})
	# ... then a rotary speaker that spins up from a slow chorale toward tremolo
	# (a knob move eases in, as a real cabinet's rotors do).
	if t2 > 0.0:
		s.mid_fx.append({type = "rotary", speed = 0.1 + 0.75 * t2 * t2, accel_s = 0.8, drive = 0.2 * t2, mix = 0.5 + 0.45 * t2, slot = "move"})
	s.lfos[2] = {shape = "sine", rate_hz = 0.4 + 3.1 * u * u, delay_s = 0.0}
	s.mods.append({source = "lfo2", dest = "pan", amount = 0.8 * u})
	s.mods.append({source = "lfo2", dest = "osc.position", amount = 0.2 * u})
	# The rotary's Doppler copy partly cancels the dry it is mixed with.
	s.gain_db += 1.0 * minf(u / 0.25, 1.0) + (3.5 - 0.5 * t2 if t2 > 0.0 else 0.0)


static func _note_chord(s: Dictionary, u: float) -> void:
	if u <= 0.0:
		return
	var t1 := clampf(u / 0.35, 0.0, 1.0)
	var t2 := clampf((u - 0.25) / 0.4, 0.0, 1.0)
	var t3 := clampf((u - 0.6) / 0.4, 0.0, 1.0)
	# `follow`: these take the main oscillator's final shape. The added notes take
	# only the oscillators left (keeping one for the shared noise, which controls
	# after this one may add): with Silky, Sparkly, Sing and the rest all up on a
	# three-oscillator body, the third gives way first, then the fifth.
	var room := AKPatch.MAX_OSC - (s.osc as Array).size() - (1 if int(s.noise) < 0 else 0)
	if room >= 1:
		s.osc.append(_chord_note(s, 12.0, 0.6 * t1))
	if t2 > 0.0 and room >= 2:
		s.osc.append(_chord_note(s, 7.0, 0.6 * t2))
	if t3 > 0.0 and room >= 3:
		s.osc.append(_chord_note(s, 15.0 if s.minor else 16.0, 0.55 * t3))
	s.gain_db += -4.5 * u


# An added note: a copy of the body's chord oscillator, taking the main voice's
# final tone (`follow`).
static func _chord_note(s: Dictionary, semitones: float, level: float) -> Dictionary:
	var o: Dictionary = (s.chord as Dictionary).duplicate(true)
	o.semitones = semitones
	o.level = level
	o.follow = true
	return o


static func _polite_farty(s: Dictionary, u: float) -> void:
	if u <= 0.0:
		return
	# Flap: a ramp LFO (lfo3) chopping level and filter, slower as the knob rises.
	s.lfos[3] = {shape = "saw", rate_hz = 40.0 - 18.0 * u, delay_s = 0.0}
	s.mods.append({source = "lfo3", dest = "amp", amount = -0.9 * u})
	s.mods.append({source = "lfo3", dest = "cutoff", amount = 2.5 * u})
	s.mods.append({source = "random", dest = "lfo3.rate", amount = 0.4 * u})
	# Rasp: a square-leaning, brassy shape and a growl. (A narrow pulse carries a
	# constant offset, which the growl turns into a sub-bass thump.)
	_move(s, "tone", 0.4 * u)
	s.mid_fx.append({type = "growl", rate_hz = 28.0, depth = 0.7 * u, jitter = 0.8, mix = 0.6 * u, slot = "dirt"})
	# Squelch: a lower, more resonant filter for the flap to open.
	s.cutoff_oct += -1.2 * u
	s.filter.resonance += 0.45 * u
	# Sag: every oscillator is tuned flat and env4 adds it back while the key is
	# held, so notes scoop up from flat and droop when released.
	s.envelopes.append({attack_s = 0.04, decay_s = 0.0, sustain = 1.0, release_s = 0.3})
	s.mods.append({source = "env%d" % (3 + s.envelopes.size()), dest = "pitch", amount = 1.5 * u})
	s.pitch_cents += -150.0 * u
	s.mods.append({source = "random", dest = "pitch", amount = 0.3 * u})
	s.amp_env.release_s += 0.15 * u
	# The morph shape is quietest around 0.75 and loudest near square.
	s.gain_db += 3.0 * maxf(0.0, 1.0 - absf(u - 0.5) / 0.5) - 2.0 * clampf((u - 0.75) / 0.25, 0.0, 1.0)


static func _steady_wonky(s: Dictionary, u: float) -> void:
	if u <= 0.0:
		return
	# Every oscillator of every voice wanders on its own: a few cents is an old
	# polysynth's warmth, forty a failing one.
	_drift(s, 3.0 + 37.0 * u * u, 0.3 + 1.2 * u)
	s.mods.append({source = "random", dest = "pitch", amount = 0.25 * u})
	s.mods.append({source = "random", dest = "cutoff", amount = 0.5 * u})
	# At the top the whole sound warps together: tape wow and flutter.
	var t3 := clampf((u - 0.5) / 0.5, 0.0, 1.0)
	if t3 > 0.0:
		var t := _tape(s)
		t.wow += 0.8 * t3
		t.flutter += 0.5 * t3


static func _stiff_slinky(s: Dictionary, u: float) -> void:
	if u <= 0.0:
		return
	# Mono, not legato: every note re-strikes, so Pluck, Quack and Farty are heard.
	s.mode = "mono"
	s.glide_s = 0.02 + 0.48 * u * u


static func _hum_sing(s: Dictionary, k: float) -> void:
	var u := maxf(k, 0.0)
	var d := maxf(-k, 0.0)
	if u <= 0.0 and d <= 0.0:
		return
	# A voice beside the body: the shared mouth (a saw through a formant filter in
	# parallel), opened toward "ah" or closed past "oo", while the body steps back.
	var m := _mouth(s)
	for o: Dictionary in s.osc:
		if String(o.get("filter", "")) != "2":
			o.level = float(o.level) * (1.0 - 0.5 * maxf(u, d))
	m.level += 0.85 * u + 0.8 * d
	s.filter2.vowel += -0.85 * u + 0.3 * d
	if u > 0.0:
		# Sung: breath through the same mouth, a brighter, sharper tract, a singer's
		# delayed vibrato (lfo1, shared with Solo).
		s.osc.append({shape = "noise", level = 0.1 * u, filter = "2"})
		s.filter2.formant_q += 0.3 * u
		if not s.lfos.has(1):
			s.lfos[1] = {shape = "sine", rate_hz = 5.5, delay_s = 0.25}
		s.mods.append({source = "lfo1", dest = "pitch", amount = 0.12 * u})
		s.eq.high_db += 2.0 * u
	if d > 0.0:
		# Hummed: the lips closed: a bigger, blurrier tract and everything above the
		# murmur taken away.
		s.filter2.formant_shift = float(s.filter2.get("formant_shift", 0.0)) - 3.0 * d
		s.filter2.formant_q -= 0.4 * d
		s.cutoff_oct += -1.5 * d
		s.eq.high_db += -6.0 * d
		s.eq.mid_db += 2.0 * d
	# The body stepping back and the mouth's narrow formants lose level: made up.
	s.gain_db += 4.0 * u + 2.5 * d


static func _soft_struck(s: Dictionary, k: float) -> void:
	var u := maxf(k, 0.0)
	var d := maxf(-k, 0.0)
	_move(s, "strike", u - d)
	if d > 0.0:
		# A felted swell: the level and the filter ease in over tens of milliseconds,
		# softer notes darker.
		s.amp_env.attack_s += 0.06 * d
		s.env2.attack_s += 0.12 * d
		_move(s, "vel_track", -0.3 * d)
		s.cutoff_oct += -0.4 * d
		s.eq.high_db += -2.0 * d
	if u > 0.0:
		# A strike: the onset made instant, and a 10-25 ms transient on env3: a jump in
		# level and brightness, a pitch blip down onto the note, and a click of the
		# shared noise.
		s.amp_env.attack_s *= 1.0 - u
		s.env2.attack_s *= 1.0 - u
		s.env3 = {attack_s = 0.0, decay_s = 0.008 + 0.015 * u, sustain = 0.0, release_s = 0.01, curve = "exp"}
		s.mods.append({source = "env3", dest = "amp", amount = 0.8 * u})
		s.mods.append({source = "env3", dest = "cutoff", amount = 3.0 * u})
		s.mods.append({source = "env3", dest = "pitch", amount = 0.7 * u})
		s.mods.append({source = "env3", dest = "osc%d.level" % (_noise(s) + 1), amount = 0.6 * u})
		_move(s, "vel_track", 0.4 * u)


static func _smooth_grainy(s: Dictionary, k: float) -> void:
	var u := maxf(k, 0.0)
	var d := maxf(-k, 0.0)
	_move(s, "grain", u - d)
	if d > 0.0:
		# Pure: rounder, no resonance or rasp, the voices closer in tune, the hiss gone.
		_move(s, "tone", -0.12 * d)
		s.filter.resonance += -0.1 * d
		s.filter.drive += -0.2 * d
		s.sat.mix += -0.3 * d
		s.detune_cents += -4.0 * d
		if int(s.noise) >= 0:
			s.osc[s.noise].level = float(s.osc[s.noise].level) * (1.0 - 0.8 * d)
		s.eq.high_db += -1.5 * d
	if u <= 0.0:
		return
	var t1 := clampf(u / 0.6, 0.0, 1.0)
	var t2 := clampf((u - 0.5) / 0.5, 0.0, 1.0)
	if int(s.grains) < 0:
		# A crackling cloud of short, percussive grains at the note, scattered in pitch
		# and across the field, while the body steps back.
		for o: Dictionary in s.osc:
			if String(o.get("filter", "")) != "2":
				o.level = float(o.level) * (1.0 - 0.35 * t1)
		s.osc.append({shape = "grains", source = s.grain_source, density = 12.0 + 40.0 * t1, grain_ms = 70.0 - 45.0 * t1, jitter = 0.8,
			spray = 0.15 + 0.35 * u, pan_spread = 0.8, envelope = "perc", level = 0.55 * t1})
	elif u > 0.5:
		s.osc[s.grains].envelope = "perc"
	if t2 > 0.0:
		# Past half way the whole sound is broken into grains as well: short, hard-edged,
		# many and at random, an octave up for a shimmer.
		var g := _granular(s)
		g.size += -0.35 * t2
		g.texture += -0.25 * t2
		g.density += 0.15 * t2
		g.pitch += 12.0 * t2
		g.pan_spread += 0.3 * t2
		g.mix += 0.45 * t2
	s.gain_db += 1.5 * t1


static func _haunted(s: Dictionary, u: float) -> void:
	if u <= 0.0:
		return
	var t1 := clampf(u / 0.5, 0.0, 1.0)
	var t2 := clampf((u - 0.35) / 0.65, 0.0, 1.0)
	# An uneasy waver: a slow, wide drift and a smooth random wobble (lfo6) in pitch
	# and level.
	_drift(s, 10.0 * u, 0.15)
	s.lfos[6] = {shape = "smooth", rate_hz = 0.35, delay_s = 0.0}
	s.mods.append({source = "lfo6", dest = "pitch", amount = 0.2 * u})
	s.mods.append({source = "lfo6", dest = "amp", amount = -0.2 * u})
	# Ghosts: echoes shifted down on the left and up on the right a few hertz each
	# time round, so the copies drift apart and off pitch.
	s.mid_fx.append({type = "freqshift", shift_hz = -2.5, stereo = 1.0, echo_ms = 260.0, feedback = 0.55 * t1, mix = 0.35 * t1, slot = "shimmer"})
	if t2 > 0.0:
		# Frozen grains an octave down: long, smeared grains read from far back,
		# feeding on themselves, in the granular processor's own reverb.
		var g := _granular(s)
		g.size += 0.35 * t2
		g.texture += 0.35 * t2
		g.pitch += -12.0 * t2
		g.position += 0.3 * t2
		g.recycle += 0.35 * t2
		g.reverb += 0.4 * t2
		g.mix += 0.45 * t2
	# A far, dark room.
	s.reverb.mix += 0.25 * u
	s.reverb.room += 0.3 * u
	s.reverb.damp += 0.3 * u
	s.eq.high_db += -3.0 * u
	# The ghosts' crossfade and the far room take level from the dry.
	s.gain_db += 3.5 * u


# --- the switches ----------------------------------------------------------

static func _bounce(s: Dictionary) -> void:
	s.arp = {mode = "up", octaves = 2, rate = "1/16", gate = 0.5, on = true}
	# Sixteenths are short: a body that swells in (bowed, voice, texture) plays them
	# spiccato. (Bloom, applied after, still slows them.)
	s.amp_env.attack_s = minf(s.amp_env.attack_s, 0.02)
	s.env2.attack_s = minf(s.env2.attack_s, 0.02)


static func _pump(s: Dictionary) -> void:
	# lfo5, free-running, so the duck stays on the beat whenever a note starts.
	s.lfos[5] = {shape = "saw", rate_sync = "1/4", delay_s = 0.0, free = true}
	s.mods.append({source = "lfo5", dest = "amp", amount = 0.8})
	s.gain_db += -2.0


static func _lofi(s: Dictionary) -> void:
	s.eq.low_hz += 100.0
	s.eq.low_db += -10.0
	s.eq.mid_hz += 700.0
	s.eq.mid_db += 5.0
	s.eq.high_hz += -1500.0
	s.eq.high_db += -8.0
	s.osc[_noise(s)].level += 0.06
	# A worn tape (wow, flutter, the highs gone) before the crush.
	var t := _tape(s)
	t.drive_db += 4.0
	t.hyst += 0.2
	t.wow += 0.35
	t.flutter += 0.4
	t.output_db += 1.5
	t.hf_hz = minf(t.hf_hz, 5500.0)
	s.mid_fx.append({type = "crush", bits = 8.0, hold = 5, mix = 1.0, slot = "dirt"})


static func _wide(s: Dictionary) -> void:
	s.spread += 0.7
	s.detune_cents += 6.0
	s.delay.mode = "pingpong"
	s.delay.mix += 0.17
	s.delay.feedback += 0.2


# --- from the summed state to a patch ---------------------------------------

static func _assemble(s: Dictionary) -> AKPatch:
	var p := AKPatch.new()
	# Silent oscillators stay, so the numbers FM and sync refer to never shift.
	var oscs: Array[Dictionary] = []
	var main_pos := clampf(float(s.osc[s.voice].get("position", 0.0)), 0.0, 1.0)
	for o: Dictionary in s.osc:
		o.level = clampf(float(o.level), 0.0, 1.0)
		if o.has("position"):
			o.position = main_pos if o.get("follow", false) else clampf(float(o.position), 0.0, 1.0)
		o.erase("follow")
		# The settings bodies' tone handles move, held in range.
		if o.has("width"):
			o.width = clampf(float(o.width), 0.05, 0.95)
		if o.has("hardness"):
			o.hardness = clampf(float(o.hardness), 0.05, 1.0)
		if o.has("fm_index"):
			o.fm_index = maxf(0.0, float(o.fm_index))
		if o.shape == "grains":
			o.grain_ms = clampf(float(o.grain_ms), 5.0, 400.0)
			o.jitter = clampf(float(o.jitter), 0.0, 1.0)
		if s.pitch_cents != 0.0:
			o.cents = float(o.get("cents", 0.0)) + s.pitch_cents
		# With a second filter in parallel, the body's own oscillators take the first.
		if not (s.filter2 as Dictionary).is_empty() and s.filter_routing == "parallel" and not o.has("filter"):
			o.filter = "1"
		oscs.append(o)
	p.oscillators = oscs
	if not (s.filter2 as Dictionary).is_empty():
		s.filter2.vowel = clampf(float(s.filter2.vowel), 0.0, 1.0)
		s.filter2.formant_q = maxf(0.3, float(s.filter2.formant_q))
		p.filter2 = s.filter2
		p.filter_routing = s.filter_routing
	if not (s.drift as Dictionary).is_empty():
		p.drift = {cents = clampf(float(s.drift.cents), 0.0, 60.0), rate_hz = float(s.drift.rate_hz)}
	# Crowd sets the voice count; full Lean or half Solo force one voice otherwise.
	p.unison = s.unison if s.crowd else (1 if s.force_one else s.unison)
	p.detune_cents = maxf(0.0, s.detune_cents)
	p.spread = clampf(s.spread, 0.0, 1.0)
	s.filter.cutoff_hz = clampf(s.filter.cutoff_hz * pow(2.0, s.cutoff_oct), 60.0, 18000.0)
	s.filter.resonance = clampf(s.filter.resonance, 0.0, MAX_RESONANCE)
	s.filter.drive = maxf(0.1, s.filter.drive)
	p.filter = s.filter
	for e: Dictionary in [s.amp_env, s.env2]:
		e.attack_s = maxf(0.0, e.attack_s)
		e.decay_s = maxf(0.01, e.decay_s)
		e.sustain = clampf(e.sustain, 0.0, 1.0)
		e.release_s = maxf(0.01, e.release_s)
	p.amp_env = s.amp_env
	p.env2 = s.env2
	if not s.env3.is_empty():
		p.env3 = s.env3
	if not s.envelopes.is_empty():
		var envs: Array[Dictionary] = []
		envs.assign(s.envelopes)
		p.envelopes = envs
	# Rows with the same source and destination merge; their amounts add.
	var merged := {}
	var mods: Array[Dictionary] = []
	for m: Dictionary in s.mods:
		var key := "%s>%s" % [m.source, m.dest]
		if merged.has(key):
			merged[key].amount += float(m.amount)
		else:
			merged[key] = m
			mods.append(m)
	merged["env2>cutoff"].amount = clampf(merged["env2>cutoff"].amount, 0.0, MAX_ENV_CUTOFF_OCT)
	p.mods = mods
	# lfo1 Solo, lfo2 Swirl, lfo3 Farty, lfo4 Wonky, lfo5 Pump. An LFO nothing
	# reads changes nothing, so gaps are filled with plain ones.
	if s.lfos.has(1):
		p.lfo1 = s.lfos[1]
	if s.lfos.has(2):
		p.lfo2 = s.lfos[2]
	var last := 2
	for i: int in s.lfos:
		last = maxi(last, i)
	var extra: Array[Dictionary] = []
	for i in range(3, last + 1):
		extra.append(s.lfos.get(i, {shape = "sine", rate_hz = 1.0, delay_s = 0.0}))
	p.lfos = extra
	p.velocity_sens = s.velocity_sens
	p.mode = s.mode
	p.glide_s = s.glide_s
	if not s.arp.is_empty():
		p.arp = s.arp
	p.gain_db = s.gain_db
	# The chain: eq, compressor, saturate, the knobs' effects, delay, reverb,
	# (second reverb), limiter.
	var fx: Array[Dictionary] = []
	if s.dc_block:
		fx.append(_dc_block())
	var eq: Dictionary = s.eq
	if absf(eq.low_db) + absf(eq.mid_db) + absf(eq.high_db) > 0.01:
		eq.low_hz = clampf(eq.low_hz, 40.0, 2000.0)
		eq.mid_hz = clampf(eq.mid_hz, 100.0, 6000.0)
		eq.high_hz = clampf(eq.high_hz, 1000.0, 12000.0)
		fx.append(eq)
	if float(s.comp.ratio) > 1.01:
		fx.append(s.comp)
	s.sat.mix = clampf(s.sat.mix, 0.0, 1.0)
	fx.append(s.sat)
	var tape: Dictionary = s.tape
	if not tape.is_empty():
		tape.drive_db = clampf(tape.drive_db, -12.0, 36.0)
		tape.hyst = clampf(tape.hyst, 0.0, 1.0)
		tape.wow = clampf(tape.wow, 0.0, 1.0)
		tape.flutter = clampf(tape.flutter, 0.0, 1.0)
		fx.append(tape)
	# The knobs' effects in stages, whichever knob added them: dirt, then movement,
	# then shimmer, then polish. Sparkly's and Crowd's choruses become one, and so
	# do Filthy's and Lo-Fi's crushes.
	var staged: Array = []
	for i in s.mid_fx.size():
		staged.append([SLOTS.find(String(s.mid_fx[i].get("slot", "move"))), i, s.mid_fx[i]])
	staged.sort()
	var once := {}
	var dirty := float(s.sat.asymmetry) > 0.0
	for e: Array in staged:
		var f: Dictionary = e[2]
		if dirty and int(e[0]) > 0:
			fx.append(_dc_block())
			dirty = false
		dirty = dirty or int(e[0]) == 0
		f.erase("slot")
		if f.type == "chorus" and once.has("chorus"):
			once.chorus.mix = minf(0.7, float(once.chorus.mix) + float(f.mix))
			once.chorus.depth_ms = maxf(float(once.chorus.depth_ms), float(f.depth_ms))
		elif f.type == "crush" and once.has("crush"):
			once.crush.bits = minf(float(once.crush.bits), float(f.bits))
			once.crush.hold = maxi(int(once.crush.hold), int(f.hold))
			once.crush.mix = maxf(float(once.crush.mix), float(f.mix))
		else:
			if f.type == "chorus" or f.type == "crush" or f.type == "rotary":
				once[f.type] = f
			fx.append(f)
	if dirty:
		fx.append(_dc_block())
	s.delay.mix = clampf(s.delay.mix, 0.0, 1.0)
	s.delay.feedback = clampf(s.delay.feedback, 0.0, 0.85)
	s.delay.damp_hz = maxf(800.0, s.delay.damp_hz)
	s.reverb.mix = clampf(s.reverb.mix, 0.0, 1.0)
	s.reverb.room = clampf(s.reverb.room, 0.0, 0.98)
	s.reverb.damp = clampf(s.reverb.damp, 0.0, 1.0)
	s.reverb.width = clampf(s.reverb.width, 0.0, 1.0)
	# The heavy effects are budgeted: at most two of tape, rotary, granular and
	# spring run, in that order of priority. Granular or spring giving way hands
	# half its mix to the room reverb.
	var heavy := int(not tape.is_empty()) + int(once.has("rotary"))
	var gran: Dictionary = s.granular
	if not gran.is_empty():
		if heavy >= 2:
			s.reverb.mix = clampf(float(s.reverb.mix) + 0.5 * float(gran.mix), 0.0, 1.0)
		else:
			heavy += 1
			for key: String in ["position", "size", "density", "texture", "recycle", "pan_spread", "reverb", "freeze"]:
				gran[key] = clampf(float(gran[key]), 0.0, 1.0)
			gran.pitch = clampf(float(gran.pitch), -24.0, 24.0)
			gran.mix = clampf(float(gran.mix), 0.0, 0.8)
			fx.append(gran)
	# Tape hysteresis, frequency shifting (whose echoes shift the lowest partials
	# through 0 Hz) and Clouds' recycled grains leave an offset too, and the echoes
	# and reverbs after them build it up: taken off ahead of them.
	var offsets := not tape.is_empty() or fx.any(func(e: Dictionary) -> bool: return e.type in ["freqshift", "granular"])
	if offsets and fx.back().get("mode", "") != "highpass":
		fx.append(_dc_block())
	fx.append(s.delay)
	var spring: Dictionary = s.spring
	if not spring.is_empty() and heavy >= 2:
		s.reverb.mix = clampf(float(s.reverb.mix) + 0.5 * float(spring.mix), 0.0, 1.0)
		spring = {}
	if not spring.is_empty():
		fx.append(spring)
	fx.append(s.reverb)
	fx.append_array(s.post_fx)
	fx.append({type = "limiter", ceiling_db = CEILING_DB, release_s = 0.08})
	p.effects = fx
	return p


# After the dirt: lopsided saturation, crushing and growling leave a constant
# offset (a quarter or more of full scale at full tilt) that eats the limiter's
# headroom and thumps through the reverbs.
static func _dc_block() -> Dictionary:
	return {type = "filter", mode = "highpass", cutoff_hz = 20.0, q = 0.707, slope_db = 12}


## Set the one fixed gain: a ratio-1 compressor (so it never reacts to the
## signal) with makeup, just ahead of the limiter. 0 removes the stage.
static func _set_gain(patch: AKPatch, gain_db: float) -> void:
	var fx: Array[Dictionary] = []
	for e: Dictionary in patch.effects:
		if e.get("flavor_gain", false):
			continue
		if String(e.get("type", "")) == "limiter" and absf(gain_db) > 0.005:
			fx.append({type = "compressor", threshold_db = 0.0, ratio = 1.0, knee_db = 0.0, makeup_db = gain_db, flavor_gain = true})
		fx.append(e)
	patch.effects = fx


# Store the settings, the level gain and the fingerprint (and the macros' moves,
# kept from an earlier stamp unless given).
static func _stamp(patch: AKPatch, settings: Dictionary, gain_db: float, macros: Variant = null) -> void:
	var m := {version = META_VERSION, settings = settings, level_gain_db = gain_db, fingerprint = fingerprint(patch)}
	if macros == null and patch.has_meta(META_KEY) and patch.get_meta(META_KEY) is Dictionary:
		macros = (patch.get_meta(META_KEY) as Dictionary).get("macros", null)
	if macros is Array and not (macros as Array).is_empty():
		m.macros = macros
	patch.set_meta(META_KEY, m)
