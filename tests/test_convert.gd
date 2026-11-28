# SPDX-License-Identifier: Apache-2.0
# The converters' mappings onto the engine-expansion features (docs/plans/engine-expansion.md,
# "Converter updates"), on synthetic sidecars: each mapping gives the GAK keys it should, the
# caveats say what's still approximated, and the result compiles and renders finite audio. These
# check the mapping, not the sound: the reference renders (tools/patch_convert/README.md) need the
# patch libraries and DawDreamer.
extends RefCounted

const HELM := "res://tools/patch_convert/helm.gd"
const SURGE := "res://tools/patch_convert/surge.gd"


func _finite(patch: AKPatch, frames := 9600) -> String:
	var b := AKSynth.render_events(patch.compile(), [[0, AKSynth.E_ON, 60.0, 0.8], [frames / 2, AKSynth.E_OFF, 60.0, 0.0]], frames, 48000)
	var peak := 0.0
	for x in b.l:
		if is_nan(x) or is_inf(x):
			return "renders a non-finite sample"
		peak = maxf(peak, absf(x))
	return "" if peak > 1e-5 else "renders silence"


func _rows(patch: AKPatch) -> Dictionary:
	var out := {}
	for m: Dictionary in patch.mods:
		out[String(m.source) + ">" + String(m.dest)] = float(m.amount)
	return out


## Helm's formant filter as GAK's formant type: its corners are the tenor set's vowels exactly, it goes
## in filter 2 behind Helm's filter (filter 1 when that's off), its gain (24 dB + the overall) into the
## patch gain, no peaking EQs left; rows to x/y become vowel / vowel2 rows; the caveats follow.
func test_helm_formant() -> String:
	var H = load(HELM)
	if int(H.VERSION) < 4:
		return "helm.gd VERSION should be bumped past 3"
	var base := {name = "t", params = {osc_1_volume = 0.7, formant_on = 1.0, formant_x = 0.0, formant_y = 0.0, filter_on = 1.0}, modulations = []}
	var plain := base.duplicate(true)
	plain.params.formant_on = 0.0
	var gain0: float = H.convert(plain).gain_db
	var p: AKPatch = H.convert(base)
	if p.filter2.get("type", "") != "formant" or absf(float(p.filter2.vowel)) > 1e-9 or p.filter2.get("formant_set", "") != "tenor" \
			or p.filter2.has("formant_shift"):
		return "corner A (0, 0) should be the tenor's a in filter 2: %s" % [p.filter2]
	if p.effects.any(func(e: Dictionary) -> bool: return e.type == "eq"):
		return "the peaking-EQ approximation is still there: %s" % [p.effects]
	if absf(p.gain_db - gain0 - 20.0) > 1e-6:
		return "corner A's gain should be 24 - 4 dB over the formant-less patch, got %s" % (p.gain_db - gain0)
	# The corners: O (1, 0) = o, I (0, 1) = i, E (1, 1) = e; with the filter off, in filter 1.
	for c: Array in [[1.0, 0.0, 0.75], [0.0, 1.0, 0.5], [1.0, 1.0, 0.25]]:
		var s := base.duplicate(true)
		s.params.formant_x = c[0]
		s.params.formant_y = c[1]
		s.params.filter_on = 0.0
		var q: AKPatch = H.convert(s)
		if q.filter.get("type", "") != "formant" or absf(float(q.filter.vowel) - float(c[2])) > 1e-9 or not q.filter2.is_empty():
			return "corner (%s, %s) should be vowel %s in filter 1: %s / %s" % [c[0], c[1], c[2], q.filter, q.filter2]
		if H.caveats(s).any(func(t: String) -> bool: return t.begins_with("formant")):
			return "a corner is exact, no caveat: %s" % [H.caveats(s)]
	# The i-e edge is one stretch of GAK's axis: (0.5, 1) sits between them, nearly unshifted.
	var f: Dictionary = H.formant_fit(0.5, 1.0)
	if absf(float(f.vowel) - 0.375) > 0.03 or absf(float(f.formant_shift)) > 0.1 or float(f.err) > 0.1:
		return "the i-e edge's middle: %s" % [f]
	# Inside the square: fitted, and the caveat says how far off.
	var mid := base.duplicate(true)
	mid.params.formant_x = 0.5
	mid.params.formant_y = 0.0
	if not H.caveats(mid).any(func(t: String) -> bool: return t.contains("fitted onto GAK's vowel axis")):
		return "a fitted point should say so: %s" % [H.caveats(mid)]
	# Rows to formant_y (on a smooth stretch: x = 0, y 0..0.5 runs a toward e) become vowel2 rows.
	var m := base.duplicate(true)
	m.params.formant_y = 0.25
	m.modulations = [{source = "mono_lfo_1", destination = "formant_y", amount = 0.2}, {source = "mod_wheel", destination = "formant_y", amount = 0.3}]
	var pm: AKPatch = H.convert(m)
	var rows := _rows(pm)
	var slope: Array = H.formant_slope(0.0, 0.25)
	if is_nan(float(slope[1])) or float(slope[1]) <= 0.1 or absf(rows.get("mod_wheel>vowel2", 0.0) - 0.3 * float(slope[1])) > 1e-9 \
			or rows.get("lfo1>vowel2", 0.0) == 0.0:
		return "formant_y rows should be vowel2 rows at the fit's slope %s: %s" % [slope, rows]
	var cav: Array = H.caveats(m)
	if cav.any(func(t: String) -> bool: return t.begins_with("modulation not converted") and t.contains("formant")):
		return "formant rows are converted now, not dropped: %s" % [cav]
	if not cav.any(func(t: String) -> bool: return t.contains("formant y modulation as a straight line")):
		return "the linearised x/y rows should be listed: %s" % [cav]
	# With the filter off the rows go to vowel (filter 1).
	m.params.filter_on = 0.0
	if not _rows(H.convert(m)).has("lfo1>vowel"):
		return "with Helm's filter off, formant rows should move vowel: %s" % [_rows(H.convert(m))]
	for s: Dictionary in [base, mid, m]:
		var e := _finite(H.convert(s))
		if e != "":
			return "%s: %s" % [s.params, e]
	return ""


## A Surge patch as the XML Surge saves (what the converter reads as patch_xml): params {name: value
## or [value, {attribute: value}]}, routings {name: [[source id, depth], ...]}.
func _surge(params: Dictionary, routings := {}) -> Dictionary:
	var base := {a_osc1_type = 0, a_level_o1 = 1.0, a_volume = 0.890899, volume = 0.0, a_filter1_type = 0, a_filter2_type = 0,
		a_env1_attack = -8.0, a_env1_decay = 0.0, a_env1_sustain = 1.0, a_env1_release = -5.0}
	base.merge(params, true)
	var x := "<?xml version=\"1.0\"?>\n<patch revision=\"21\"><parameters>"
	for k: String in base:
		var v: Variant = base[k]
		var attrs := {}
		if v is Array:
			attrs = v[1]
			v = v[0]
		x += "<%s type=\"2\" value=\"%s\"" % [k, str(v)]
		for a: String in attrs:
			x += " %s=\"%s\"" % [a, attrs[a]]
		var rs: Array = routings.get(k, [])
		if rs.is_empty():
			x += " />"
		else:
			x += ">"
			for r: Array in rs:
				x += "<modrouting source=\"%d\" depth=\"%s\" muted=\"0\" source_index=\"0\" source_scene=\"0\" />" % [r[0], str(r[1])]
			x += "</%s>" % k
	x += "</parameters></patch>"
	return {name = "t", patch_xml = x}


func _fx_of(p: AKPatch, type: String) -> Dictionary:
	for e: Dictionary in p.effects:
		if e.type == type:
			return e
	return {}


## Surge's string oscillator as the note-tuned comb with damping, excited by a one-period burst.
func test_surge_string() -> String:
	var S = load(SURGE)
	if int(S.VERSION) < 4:
		return "surge.gd VERSION should be bumped past 3"
	# Burst noise, decay 0.5 (feedback 0.96875), stiffness -0.5 key tracked, balance -1 (string 1 only).
	var c := _surge({a_osc1_type = 9, a_osc1_param0 = 0, a_osc1_param1 = 1.0, a_osc1_param2 = 0.5, a_osc1_param3 = 0.5,
		a_osc1_param5 = -1.0, a_osc1_param6 = [-0.5, {deform_type = "128"}]})
	var p: AKPatch = S.convert(c)
	if p.comb.is_empty() or absf(float(p.comb.feedback) - 0.96875) > 1e-6 or float(p.comb.get("damp_track", 0.0)) != 1.0 \
			or absf(float(p.comb.damp_hz) - 3520.0 * pow(2.0, -20.0 / 12.0)) > 0.01 or p.comb.has("cents"):
		return "string as a comb: %s" % [p.comb]
	var o: Dictionary = p.oscillators[0]
	if o.shape != "noise" or int(o.get("level_env", 0)) < 3:
		return "the exciter should be a noise burst on its own envelope: %s" % [o]
	var env: Dictionary = p.env3 if int(o.level_env) == 3 else p.envelopes[int(o.level_env) - 4]
	if int(env.get("sustain", 0)) != -1 or float(env.get("time_key", 0.0)) != 1.0:
		return "the burst envelope should be a key-scaled one-shot: %s" % [env]
	var cav: Array = S.caveats(c)
	if cav.any(func(t: String) -> bool: return t.contains("string approximated as a saw")):
		return "the string isn't approximated as a saw any more: %s" % [cav]
	if not cav.any(func(t: String) -> bool: return t.contains("damped note-tuned comb")):
		return "the comb approximation should be listed: %s" % [cav]
	# The comb rings past the one-period burst: still sounding 0.1 s in.
	var b := AKSynth.render_events(p.compile(), [[0, AKSynth.E_ON, 60.0, 0.8], [24000, AKSynth.E_OFF, 60.0, 0.0]], 24000, 48000)
	var late := 0.0
	for i in range(4800, 9600):
		late = maxf(late, absf(b.l[i]))
	if late < 1e-3:
		return "the string should ring after its burst (peak %s from 0.1 s)" % late
	# Fixed stiffness, decay 1 (feedback 1: held at 0.9999, listed), balance 0 (two strings: detune, listed).
	var c2 := _surge({a_osc1_type = 9, a_osc1_param2 = 1.0, a_osc1_param3 = 1.0, a_osc1_param4 = 0.1, a_osc1_param5 = 0.0,
		a_osc1_param6 = [-1.0, {deform_type = "64"}]})
	var p2: AKPatch = S.convert(c2)
	if absf(float(p2.comb.feedback) - AKPatch.COMB_FB_MAX) > 1e-9 or float(p2.comb.get("damp_track", 0.0)) != 0.0 \
			or absf(float(p2.comb.damp_hz) - 110.0 * pow(2.0, 10.0 / 12.0)) > 0.01 or absf(float(p2.comb.cents) - 5.0) > 1e-6:
		return "fixed stiffness, full decay: %s" % [p2.comb]
	var cav2: Array = S.caveats(c2)
	if not cav2.any(func(t: String) -> bool: return t.contains("held at GAK's comb feedback 0.9999")) \
			or not cav2.any(func(t: String) -> bool: return t.contains("two lines as one comb")):
		return "held feedback and two strings should be listed: %s" % [cav2]
	# Surge's default decay (0.95: feedback 0.996875) is kept as it is, not held.
	var c5 := _surge({a_osc1_type = 9, a_osc1_param0 = 0, a_osc1_param1 = 1.0, a_osc1_param5 = -1.0})
	var p5: AKPatch = S.convert(c5)
	if absf(float(p5.comb.feedback) - 0.996875) > 1e-6 or S.caveats(c5).any(func(t: String) -> bool: return t.contains("held at GAK's comb")):
		return "the default string decay should convert as it is: %s / %s" % [p5.comb, S.caveats(c5)]
	# With another oscillator into the filter it stays a saw (one comb per voice), and says why.
	var c3 := _surge({a_osc1_type = 9, a_osc2_type = 0, a_level_o2 = 0.5})
	var p3: AKPatch = S.convert(c3)
	if not p3.comb.is_empty() or not S.caveats(c3).any(func(t: String) -> bool: return t.contains("one comb per voice")):
		return "string beside another oscillator: %s / %s" % [p3.comb, S.caveats(c3)]
	# A decay row becomes a comb.feedback row.
	var c4 := _surge({a_osc1_type = 9, a_osc1_param2 = 0.5, a_osc1_param5 = -1.0}, {a_osc1_param2 = [[6, 0.2]]})
	var r4 := _rows(S.convert(c4))
	if absf(r4.get("mod_wheel>comb.feedback", 0.0) - 0.2 * 0.0625) > 1e-9:
		return "decay row: %s" % [r4]
	for cc: Dictionary in [c, c2, c4]:
		var e := _finite(S.convert(cc))
		if e != "":
			return e
	return ""


## Each Surge effect GAK lacked becomes its GAK effect, with the keys from Surge's parameter layout.
func test_surge_effects() -> String:
	var S = load(SURGE)
	# [surge type, {param index: value or [value, attrs]}, gak type, {key: expected}]
	var cases := [
		[7, {0: 5.0, 1: -1.0, 3: 0.5, 4: 1.0}, "freqshift", {shift_hz = 50.0, stereo = 1.0, feedback = 0.125}],
		[4, {0: 1.0, 3: 0.5, 7: 0.5}, "rotary", {speed = 1.0, horn_hz = 2.0, drum_hz = 1.0, dry = 0.5, wet = 0.5}],
		[8, {0: 3.0, 2: 1.5, 3: 0.2, 4: -12.0, 7: -2.0}, "conditioner", {bass_db = 3.0, width = 1.5, balance = 0.2, threshold_db = -15.0, output_db = 10.0}],
		[16, {0: 6.0, 10: -3.0, 11: 2.0}, "geq", {band1_db = 6.0, band11_db = -3.0, output_db = 2.0}],
		[17, {0: 0.0, 2: 1.0, 10: -6.0, 11: 1.0}, "resonator", {freq1_hz = 440.0, gain1_db = 0.0, output_db = -6.0}],
		[19, {0: 1.0, 1: 1.0, 4: 0.25}, "exciter", {freq_hz = 10000.0, drive = 1.0, mix = 0.25}],
		[20, {1: -1.0, 3: 2.0, 5: 4, 6: 20.0, 10: 0.5}, "ensemble", {slow_hz = 0.5, fast_hz = 4.0, center_ms = 25.6, dry = 0.5, wet = 0.5}],
		[21, {0: 0.5, 1: 0.0, 2: 7.0, 3: 12.0, 4: 0.9}, "combulator", {tune_hz = 440.0, offset2 = 7.0, offset3 = 12.0, resonance = 0.9, noise = 0.5}],
		[22, {2: 0.3, 3: 0.6, 4: 12.0, 5: 0.0, 6: 1.0, 8: 1.0, 11: 0.6}, "granular", {position = 0.3, size = 0.6, pitch = 12.0, density = 0.5, texture = 1.0, freeze = 1.0, dry = 0.4, wet = 0.5}],
		[23, {0: 0.5, 11: 0.8}, "tape", {drive_db = 6.0, wow = 0.0, flutter = 0.0, dry = 0.2, wet = 0.8}],
		[24, {0: -30.0, 4: 12.0, 7: 1.0}, "treemonster", {threshold_db = -30.0, pitch = 12.0}],
		[25, {2: 2, 3: 0.25, 4: 12.0, 7: -3.0, 8: 1.0}, "waveshaper", {curve = "hard", bias = 0.25, drive_db = 12.0, output_db = -3.0}],
		[26, {9: -6.0, 10: 3.0, 5: [12.0, {deactivated = "0"}]}, "midside", {mid_db = -6.0, side_db = 3.0, side_hp_hz = 880.0}],
		[27, {0: 1.0, 1: 1.0, 3: 1.0, 4: 1.0, 7: 0.4}, "spring", {decay_s = 0.5 * pow(9.0, 0.95), length_ms = 80.0, tone_hz = 4000.0, chirp = 0.8, dry = 0.6, wet = 0.4}],
		[28, {0: 3.0, 1: 6.0, 6: 0.5, 10: -1.0}, "bonsai", {boost_db = 6.0, drive_db = 9.0, output_db = -1.0}],
		[18, {0: -20.0, 1: 5.0, 2: 1.0, 3: 0.7}, "chow", {threshold_db = -20.0, ratio = 5.0, flip = 1.0, dry = 0.3, wet = 0.7}],
		[15, {0: 0.0, 11: 0.0}, "neuron", {drive = 0.5, dry = 0.0, wet = 1.0}],
		[13, {1: 69.0, 8: 1.0}, "ring", {freq_hz = 440.0, dry = 0.0, wet = 1.0}],
		[14, {0: 29, 1: 0.6, 4: 0.8}, "airwindows", {name = "density", a = 0.6, d = 0.8}],
		[14, {0: 46, 1: 0.3}, "airwindows", {name = "capacitor", a = 0.3}],
		[14, {0: 43}, "airwindows", {name = "air"}],
		[14, {0: 42}, "airwindows", {name = "totape6"}],
		[14, {0: 49}, "airwindows", {name = "galactic"}],
	]
	for cs: Array in cases:
		var prm := {fx1_type = cs[0]}
		for i: int in cs[1]:
			prm["fx1_p%d" % i] = cs[1][i]
		var c := _surge(prm)
		var p: AKPatch = S.convert(c)
		var e := _fx_of(p, cs[2])
		if e.is_empty():
			return "Surge fx %d should become %s: %s (caveats %s)" % [cs[0], cs[2], p.effects, S.caveats(c)]
		for k: String in cs[3]:
			var want: Variant = cs[3][k]
			if want is String:
				if String(e.get(k, "")) != want:
					return "%s.%s: %s, want %s (%s)" % [cs[2], k, e.get(k), want, e]
			elif not e.has(k) or absf(float(e[k]) - float(want)) > 1e-3 * maxf(1.0, absf(float(want))):
				return "%s.%s: %s, want %s (%s)" % [cs[2], k, e.get(k), want, e]
		var name: String = S.FX_NAMES[cs[0]]
		if S.caveats(c).any(func(t: String) -> bool: return t == "effect %s not converted" % name):
			return "%s still listed as not converted" % name
		var err := _finite(p)
		if err != "":
			return "%s: %s" % [cs[2], err]
	# The NoOp Airwindows slots pass the signal (no effect, no caveat); others are listed.
	var nop := _surge({fx1_type = 14, fx1_p0 = 57})
	if _fx_of(S.convert(nop), "airwindows").size() > 0 or S.caveats(nop).any(func(t: String) -> bool: return t.contains("airwindows")):
		return "airwindows NoOp (was Tube) should pass with no caveat"
	var other := _surge({fx1_type = 14, fx1_p0 = 3})
	if not S.caveats(other).any(func(t: String) -> bool: return t.contains("airwindows algorithm 3 not converted")):
		return "an airwindows algorithm GAK lacks should be listed: %s" % [S.caveats(other)]
	# Vocoder still not converted, and listed.
	var voc := _surge({fx1_type = 10})
	if not S.caveats(voc).any(func(t: String) -> bool: return t == "effect vocoder not converted"):
		return "vocoder should stay listed: %s" % [S.caveats(voc)]
	return ""


## Routings onto effect parameters become fxN.key rows (formerly "effect parameters" caveats).
func test_surge_effect_modulation() -> String:
	var S = load(SURGE)
	# Frequency shifter's shift (x 10 Hz) by the mod wheel, depth 2: +20 Hz on fx1.shift_hz (no low cut).
	var c := _surge({fx1_type = 7, fx1_p0 = 1.0, fx1_p4 = 1.0, a_lowcut = [-72.0, {deactivated = "1"}]}, {fx1_p0 = [[6, 2.0]]})
	var p: AKPatch = S.convert(c)
	var rows := _rows(p)
	var gi := 0
	for i in p.effects.size():
		if p.effects[i].type == "freqshift":
			gi = i + 1
	if gi == 0 or absf(rows.get("mod_wheel>fx%d.shift_hz" % gi, 0.0) - 20.0) > 1e-6:
		return "mod wheel on the shift should be a fx%d.shift_hz row of 20: %s" % [gi, rows]
	if S.caveats(c).any(func(t: String) -> bool: return t.contains("effect parameters") or t.contains("modulation of fx")):
		return "the effect modulation is converted: %s" % [S.caveats(c)]
	# A bipolar LFO on the reverb-free rotary's horn rate (log2 Hz): octaves on a log key, so 0.5 x 2 x the depth.
	var c2 := _surge({fx1_type = 4, fx1_p0 = 1.0, a_lfo0_shape = 0, a_lfo0_rate = 0.0, a_lfo0_magnitude = 1.0}, {fx1_p0 = [[17, 0.5]]})
	var r2 := _rows(S.convert(c2))
	var found := false
	for k: String in r2:
		if k.begins_with("lfo1>fx") and k.ends_with(".horn_hz") and absf(r2[k] - 0.5) < 1e-3:
			found = true
	if not found:
		return "lfo on the rotary's horn rate: %s (%s)" % [r2, S.caveats(c2)]
	# A routing to a parameter with no GAK setting is listed.
	var c3 := _surge({fx1_type = 23, fx1_p8 = 0.5, fx1_p9 = 0.5}, {fx1_p9 = [[6, 0.3]]})
	if not S.caveats(c3).any(func(t: String) -> bool: return t.contains("modulation of fx1 (tape) parameter 10 not converted")):
		return "an unmatched effect routing should be listed: %s" % [S.caveats(c3)]
	var e := _finite(p)
	return e
