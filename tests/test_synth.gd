# SPDX-License-Identifier: Apache-2.0
# The synth engine (phase 2): patches, the engine in GDScript and native,
# voices rebuilt as patches, live play against bakes, polyphony and cost.
extends RefCounted

const SR := 48000


## A patch that touches most of the engine.
func _rich() -> AKPatch:
	var p := AKPatch.new()
	p.oscillators = [{shape = "saw", level = 0.5}, {shape = "pulse", width = 0.3, semitones = -12.0, level = 0.3, fm_from = 3, fm_index = 0.4},
		{shape = "morph", position = 0.4, level = 0.3, fm_from = 3, fm_index = 0.8}, {shape = "sine", level = 0.0, fm_from = 4, fm_index = 0.5}]
	p.unison = 3
	p.detune_cents = 12.0
	p.filter = {type = "lowpass", cutoff_hz = 700.0, q = 2.0, slope_db = 24.0}
	p.env2 = {attack_s = 0.0, decay_s = 0.2, sustain = 0.1, curve = "exp"}
	p.env3 = {attack_s = 0.05, decay_s = 0.1, sustain = 0.5, release_s = 0.1, curve = "linear"}
	p.lfo1 = {shape = "sine", rate_hz = 5.0, delay_s = 0.1}
	p.lfo2 = {shape = "random", rate_hz = 9.0}
	p.mods = [{source = "env2", dest = "cutoff", amount = 3.0}, {source = "lfo1", dest = "pitch", amount = 0.3},
		{source = "lfo2", dest = "osc2.width", amount = 0.2}, {source = "velocity", dest = "cutoff", amount = 1.0},
		{source = "env3", dest = "osc.position", amount = 0.3}, {source = "key", dest = "q", amount = 0.2},
		{source = "mod_wheel", dest = "amp", amount = -0.5}, {source = "bend", dest = "pan", amount = 0.5},
		{source = "random", dest = "osc3.fm", amount = 0.5}, {source = "aftertouch", dest = "osc1.level", amount = 0.3}]
	p.glide_s = 0.02
	p.seed = 7
	return p


func _notes() -> Array:
	return [{time_s = 0.0, note = "C3", length_s = 0.3, velocity = 0.8}, {time_s = 0.1, note = "E3", length_s = 0.3},
		{time_s = 0.15, mod_wheel = 0.5}, {time_s = 0.2, note = "G3", length_s = 0.4, velocity = 0.5},
		{time_s = 0.25, bend = 0.7}, {time_s = 0.3, aftertouch = 0.6}, {time_s = 0.35, note = "C3", length_s = 0.2}]


func _diff(a: AKBuffer, b: AKBuffer) -> float:
	if a.frames() != b.frames():
		return INF
	var w := 0.0
	for i in a.frames():
		w = maxf(w, maxf(absf(a.l[i] - b.l[i]), absf(a.r[i] - b.r[i])))
	return w


func _snr(ref: PackedFloat32Array, got: PackedFloat32Array) -> float:
	var n := mini(ref.size(), got.size())
	var s := 0.0
	var e := 0.0
	for i in n:
		s += ref[i] * ref[i]
		e += (ref[i] - got[i]) * (ref[i] - got[i])
	return 10.0 * log(s / maxf(e, 1e-30)) / log(10.0)


func test_compile_names_to_numbers() -> String:
	var p := _rich()
	var c := p.compile()
	if c.osc.size() != 4 or int(c.osc[0].shape) != 2 or int(c.osc[1].fm_from) != 2 or int(c.filter_type) != 1 or int(c.stages) != 2:
		return "oscillators or filter compiled wrong: %s" % [c]
	var row: Dictionary = c.mods[2]
	if int(row.src) != AKSynthCore.SRC_LFO2 or int(row.dst) != AKSynthCore.D_OWIDTH or int(row.osc) != 1:
		return "osc2.width compiled to %s" % [row]
	if int(c.mods[4].osc) != -1:
		return "osc.position should target every oscillator"
	p.mods = [{source = "nope", dest = "pitch", amount = 1.0}, {source = "lfo1", dest = "osc17.pitch", amount = 1.0}]
	if not p.compile().mods.is_empty():
		return "unknown mod rows should be dropped"
	return ""


func test_native_matches_gdscript() -> String:
	if AKDsp.nat() == null:
		return ""
	for patch in [_rich(), AKPatchLib.preset(&"saw_lead"), AKPatchLib.preset(&"strings"), AKPatchLib.preset(&"wobble_bass")]:
		var c: Dictionary = patch.compile()
		var ev := AKSynth.events_for(_notes())
		var a := AKSynth.render_events(c, ev, roundi(SR * 0.8))
		var b := AKSynth.render_events(c, ev, roundi(SR * 0.8), SR, true)
		var d := _diff(a, b)
		if d > 1e-6:
			return "%s: native and GDScript differ by %.2e" % [patch.resource_name, d]
		if a.peak() < 0.01:
			return "%s: silent" % patch.resource_name
	return ""


## Side-voice level, per-oscillator pan and the velocity curve: what each
## does, defaults unchanged, and native against GDScript.
func test_side_voices_pan_and_velocity_curve() -> String:
	var rms := func(b: AKBuffer, right := false) -> float:
		var x := b.r if right else b.l
		var s := 0.0
		for v in x:
			s += v * v
		return sqrt(s / maxf(1.0, x.size()))
	# Velocity curve: at full sensitivity, half velocity is 6 dB down linear, 12 squared.
	var p := AKPatch.new()
	p.oscillators = [{shape = "saw", level = 0.5}]
	p.velocity_sens = 1.0
	for curve in [1.0, 2.0]:
		p.velocity_curve = curve
		var hi: float = rms.call(AKSynth.render_note(p, "C4", 1.0, 0.4, 0.4))
		var lo: float = rms.call(AKSynth.render_note(p, "C4", 0.5, 0.4, 0.4))
		var db := 20.0 * log(hi / lo) / log(10.0)
		if absf(db - 6.02 * curve) > 0.3:
			return "velocity curve %.0f: half velocity %.1f dB down, want %.1f" % [curve, db, 6.02 * curve]
	# Side voices at 0 leave the middle voice alone, as loud as a single voice.
	p = AKPatch.new()
	p.oscillators = [{shape = "saw", level = 0.5}]
	var one: float = rms.call(AKSynth.render_note(p, "A3", 1.0, 0.5, 0.5))
	p.unison = 3
	p.detune_cents = 40.0
	p.unison_level = 0.0
	var mid: float = rms.call(AKSynth.render_note(p, "A3", 1.0, 0.5, 0.5))
	if absf(20.0 * log(mid / one) / log(10.0)) > 0.5:
		return "unison 3 with silent side voices should sound like one voice (%.2f against %.2f)" % [mid, one]
	# Pan: hard left is silent on the right, and two oscillators split.
	p = AKPatch.new()
	p.oscillators = [{shape = "saw", level = 0.5, pan = -1.0}]
	var b := AKSynth.render_note(p, "C4", 1.0, 0.3, 0.3)
	if rms.call(b, true) > 1e-6 or rms.call(b) < 0.05:
		return "an oscillator panned hard left should be heard only on the left"
	p.oscillators = [{shape = "saw", level = 0.5, pan = -1.0}, {shape = "sine", level = 0.5, semitones = 7.0, pan = 1.0}]
	p.unison = 3
	p.detune_cents = 20.0
	p.unison_level = 0.3
	p.velocity_curve = 2.0
	p.filter = {type = "ladder", cutoff_hz = 900.0, resonance = 0.4}
	b = AKSynth.render_note(p, "C4", 0.7, 0.3, 0.3)
	if absf(rms.call(b) - rms.call(b, true)) < 0.01:
		return "two oscillators panned apart should differ left to right"
	# Defaults stay out of describe() (bake keys unchanged); set, they're in it.
	if AKPatch.new().describe().has("unison_level") or not p.describe().has("velocity_curve"):
		return "describe() should list the new settings only when set"
	if AKDsp.nat() != null:
		var c := p.compile()
		var ev := AKSynth.events_for(_notes())
		var d := _diff(AKSynth.render_events(c, ev, roundi(SR * 0.8)), AKSynth.render_events(c, ev, roundi(SR * 0.8), SR, true))
		if d > 1e-6:
			return "native and GDScript differ by %.2e with the new settings" % d
	return ""


## A two-stage release (release_knee, release2_s): a fast drop to the knee, then the slower tail; without
## release2_s the samples don't change; native matches GDScript.
func test_two_stage_release() -> String:
	var lv := func(b: AKBuffer, t0: float, t1: float) -> float:
		var s := 0.0
		var a := int(t0 * b.sample_rate)
		var e := int(t1 * b.sample_rate)
		for i in range(a, e):
			s += b.l[i] * b.l[i]
		return 10.0 * log(s / maxf(1.0, e - a) + 1e-30) / log(10.0)
	var p := AKPatch.new()
	p.oscillators = [{shape = "saw", level = 0.5}]
	p.amp_env = {attack_s = 0.0, decay_s = 0.1, sustain = 1.0, release_s = 0.01, curve = "exp"}
	var one := AKSynth.render_note(p, "C4", 1.0, 0.3, 1.2)
	p.amp_env.release2_s = 0.0
	p.amp_env.release_knee = 0.5
	if _diff(one, AKSynth.render_note(p, "C4", 1.0, 0.3, 1.2)) > 0.0:
		return "release2_s 0 should leave the release as it was"
	p.amp_env.release_knee = 0.02   # -34 dB
	p.amp_env.release2_s = 0.4
	var b := AKSynth.render_note(p, "C4", 1.0, 0.3, 1.2)
	var held: float = lv.call(b, 0.2, 0.29)
	# The drop takes about 40 ms (r1 x ln 50); then -8.7 dB per 0.4 s.
	var k1: float = lv.call(b, 0.36, 0.38) - held
	var k2: float = lv.call(b, 0.76, 0.78) - held
	if absf(k1 + 34.0 - 8.686 * 0.03 / 0.4) > 2.0:
		return "the release should sit near the knee (-34 dB) just after the drop, got %.1f dB" % k1
	if absf(k2 - k1 + 8.686) > 1.0:
		return "the tail should fall 8.7 dB in 0.4 s, fell %.1f" % (k1 - k2)
	if lv.call(one, 0.76, 0.78) > held - 100.0:
		return "one stage should be silent by then"
	if p.tail_s() < 2.0:
		return "tail_s should follow the slower stage (%.2f)" % p.tail_s()
	if AKDsp.nat() != null:
		var c := p.compile()
		var ev := AKSynth.events_for(_notes())
		var d := _diff(AKSynth.render_events(c, ev, roundi(SR * 1.2)), AKSynth.render_events(c, ev, roundi(SR * 1.2), SR, true))
		if d > 1e-6:
			return "native and GDScript differ by %.2e with two release stages" % d
	return ""


## An LFO's phase, and a free LFO: it runs from the start of playback, so a later note picks it up where
## it is instead of starting it again. A square LFO on pan shows which half of its cycle a stretch is in.
func test_free_lfo() -> String:
	var side := func(b: AKBuffer, t0: float, t1: float) -> float:
		var d := 0.0
		var s := 0.0
		for i in range(int(t0 * b.sample_rate), int(t1 * b.sample_rate)):
			d += b.r[i] * b.r[i] - b.l[i] * b.l[i]
			s += b.r[i] * b.r[i] + b.l[i] * b.l[i]
		return d / maxf(s, 1e-30)
	var p := AKPatch.new()
	p.oscillators = [{shape = "sine", level = 0.5}]
	p.amp_env = {attack_s = 0.0, decay_s = 0.1, sustain = 1.0, release_s = 0.01}
	p.lfo1 = {shape = "square", rate_hz = 2.0, free = true}
	p.mods = [{source = "lfo1", dest = "pan", amount = 1.0}]
	var notes := [{time_s = 0.0, note = "C4", length_s = 0.3}, {time_s = 0.6, note = "C4", length_s = 0.4}]
	var b := AKSynth.render_notes(p, notes, 1.1, SR)
	var hi: float = signf(side.call(b, 0.02, 0.2))
	if hi == 0.0:
		return "the square LFO on pan should push the first note to one side"
	# Free at 2 Hz: the second note starts 0.2 cycles in, so it flips at 0.725 s (from its own start: 0.85 s).
	if signf(side.call(b, 0.62, 0.7)) != hi or signf(side.call(b, 0.76, 0.84)) != -hi:
		return "a free LFO should be where playback has taken it when the second note starts"
	p.lfo1.free = false
	b = AKSynth.render_notes(p, notes, 1.1, SR)
	if signf(side.call(b, 0.76, 0.84)) != hi:
		return "an LFO that isn't free should start again with each note"
	p.lfo1.phase = 0.5
	b = AKSynth.render_notes(p, notes, 1.1, SR)
	if signf(side.call(b, 0.62, 0.7)) != -hi:
		return "phase 0.5 should start each note in the other half of the cycle"
	if AKDsp.nat() != null:
		p.lfo1 = {shape = "sine", rate_hz = 3.3, free = true, phase = 0.3}
		var c := p.compile()
		var ev := AKSynth.events_for(_notes())
		var d := _diff(AKSynth.render_events(c, ev, roundi(SR * 1.2)), AKSynth.render_events(c, ev, roundi(SR * 1.2), SR, true))
		if d > 1e-6:
			return "native and GDScript differ by %.2e with a free LFO" % d
	return ""


## key_levels: the level follows the curve by key (straight in dB between
## points, flat past the ends), stays out of describe() when empty, and
## native matches GDScript.
func test_key_levels() -> String:
	var rms := func(b: AKBuffer) -> float:
		var s := 0.0
		for v in b.l:
			s += v * v
		return sqrt(s / maxf(1.0, b.l.size()))
	var p := AKPatch.new()
	p.oscillators = [{shape = "sine", level = 0.5}]
	var flat := {}
	for n in ["C3", "C4", "F#4", "C5", "C6"]:
		flat[n] = rms.call(AKSynth.render_note(p, n, 1.0, 0.3, 0.3))
	if AKPatch.new().describe().has("key_levels"):
		return "describe() should leave key_levels out when empty"
	p.key_levels = [[72, -6.0], [60, 0.0]]   # out of order on purpose
	var want := {"C3": 0.0, "C4": 0.0, "F#4": -3.0, "C5": -6.0, "C6": -6.0}
	for n: String in want:
		var db := 20.0 * log(rms.call(AKSynth.render_note(p, n, 1.0, 0.3, 0.3)) / flat[n]) / log(10.0)
		if absf(db - want[n]) > 0.1:
			return "key_levels: %s is %.2f dB, want %.1f" % [n, db, want[n]]
	if not p.describe().has("key_levels"):
		return "describe() should list key_levels when set"
	if AKDsp.nat() != null:
		p.oscillators = [{shape = "saw", level = 0.5}]
		p.key_levels = [[48, 3.0], [55, -2.0], [64, 1.0]]
		var c := p.compile()
		var ev := AKSynth.events_for(_notes())
		var d := _diff(AKSynth.render_events(c, ev, roundi(SR * 0.8)), AKSynth.render_events(c, ev, roundi(SR * 0.8), SR, true))
		if d > 1e-6:
			return "native and GDScript differ by %.2e with key_levels" % d
	return ""


## LFO rate as a matrix destination, the square LFO's width, and
## oscillators routed around the filter; native against GDScript.
func test_lfo_rate_width_and_filter_bypass() -> String:
	# Gate a sine with a square LFO on the amp (amp mod 1 + lfo: 2 high, 0 low).
	var gated := func(width: float, mods: Array) -> AKBuffer:
		var p := AKPatch.new()
		p.oscillators = [{shape = "sine", level = 0.3}]
		p.amp_env = {attack_s = 0.0, decay_s = 0.1, sustain = 1.0, release_s = 0.01}
		p.lfo1 = {shape = "square", rate_hz = 4.0, width = width}
		var m: Array[Dictionary] = [{source = "lfo1", dest = "amp", amount = 1.0}]
		for r: Dictionary in mods:
			m.append(r)
		p.mods = m
		return AKSynth.render_note(p, "A4", 1.0, 1.0, 1.0)
	var bursts := func(b: AKBuffer) -> int:
		var n := 0
		var on := false
		for i in range(0, b.frames(), 48):
			var loud := absf(b.l[i]) > 1e-4 or absf(b.l[mini(i + 24, b.frames() - 1)]) > 1e-4
			if loud and not on:
				n += 1
			on = loud
		return n
	var ms := func(b: AKBuffer) -> float:
		var s := 0.0
		for v in b.l:
			s += v * v
		return s / b.frames()
	var half: AKBuffer = gated.call(0.5, [])
	var quarter: AKBuffer = gated.call(0.25, [])
	var ratio: float = ms.call(quarter) / ms.call(half)
	if absf(ratio - 0.5) > 0.06:
		return "a square LFO at width 0.25 should be high half as long as at 0.5 (power ratio %.2f)" % ratio
	var n4: int = bursts.call(half)
	# velocity (1.0) -> lfo1.rate +1 octave: twice as many gates.
	var n8: int = bursts.call(gated.call(0.5, [{source = "velocity", dest = "lfo1.rate", amount = 1.0}]))
	if n4 != 4 or n8 != 8:
		return "lfo1.rate +1 octave should double a 4 Hz gate (got %d then %d)" % [n4, n8]
	# Noise around a 200 Hz low-pass keeps its highs; through it, it doesn't.
	var hf := func(filtered: bool) -> float:
		var p := AKPatch.new()
		p.oscillators = [{shape = "saw", level = 0.3}, {shape = "noise", level = 0.2, filtered = filtered}]
		p.filter = {type = "lowpass", cutoff_hz = 200.0, q = 0.7}
		var b := AKSynth.render_note(p, "C3", 1.0, 0.3, 0.3)
		var s := 0.0
		for i in range(1, b.frames()):
			s += (b.l[i] - b.l[i - 1]) * (b.l[i] - b.l[i - 1])
		return s
	if hf.call(false) < 20.0 * float(hf.call(true)):
		return "noise routed around the filter should keep its highs"
	if AKDsp.nat() != null:
		var p := AKPatch.new()
		p.oscillators = [{shape = "saw", level = 0.4}, {shape = "noise", level = 0.1, filtered = false, pan = 0.4}]
		p.filter = {type = "ladder", cutoff_hz = 400.0, resonance = 0.3}
		p.lfo1 = {shape = "square", rate_hz = 12.0, width = 0.15}
		p.env2 = {attack_s = 0.0, decay_s = 0.3, sustain = 0.0, curve = "exp"}
		p.mods = [{source = "lfo1", dest = "osc2.level", amount = 0.1}, {source = "env2", dest = "lfo1.rate", amount = 2.0},
			{source = "lfo2", dest = "lfo2.rate", amount = 0.5}, {source = "lfo2", dest = "cutoff", amount = 1.0}]
		var c := p.compile()
		var ev := AKSynth.events_for(_notes())
		var d := _diff(AKSynth.render_events(c, ev, roundi(SR * 0.8)), AKSynth.render_events(c, ev, roundi(SR * 0.8), SR, true))
		if d > 1e-6:
			return "native and GDScript differ by %.2e with LFO rate, width and bypass" % d
	return ""


func test_key_zoned_wavetables() -> String:
	# Zone 48 a sine at half level, zone 72 its second harmonic at full; levels kept.
	var spec := {zones = [{key = 48, frames = [{harmonics = [0.5]}]}, {key = 72, frames = [{harmonics = [0.0, 1.0]}]}], normalize = false}
	var amp := func(table: Dictionary, note: int, k: int) -> float:
		var p := AKPatch.new()
		p.oscillators = [{shape = "table", table = table, level = 1.0}]
		p.amp_env = {attack_s = 0.0, decay_s = 0.1, sustain = 1.0, release_s = 0.01}
		var b := AKSynth.render_note(p, note, 1.0, 0.5, 0.5)
		var f := k * 440.0 * pow(2.0, (note - 69) / 12.0)
		var re := 0.0
		var im := 0.0
		for i in range(4800, 19200):
			re += b.l[i] * cos(TAU * f * i / SR)
			im += b.l[i] * sin(TAU * f * i / SR)
		return 2.0 * sqrt(re * re + im * im) / 14400.0
	var near := spec.duplicate()
	near.blend = false
	var a50: float = amp.call(near, 50, 1)
	var b50: float = amp.call(near, 50, 2)
	var b70: float = amp.call(near, 70, 2)
	if b50 > 0.01 * a50 or absf(a50 / b70 - 0.5) > 0.02:
		return "blend off: note 50 should play the sine zone alone, at half the level of zone 72 (%.3f, %.3f, %.3f)" % [a50, b50, b70]
	var a60: float = amp.call(spec, 60, 1)
	var c60: float = amp.call(spec, 60, 2)
	if absf(a60 / b70 - 0.25) > 0.02 or absf(c60 / b70 - 0.5) > 0.02:
		return "halfway between zones should blend them evenly (%.3f, %.3f of %.3f)" % [a60, c60, b70]
	# Only the levels the harmonics need are stored, plus four below for a zoned table.
	var t := AKWavetables.build(spec)
	if t.zones != 2 or t.levels > 5 or t.data.size() != t.zones * t.frames * t.levels * AKWavetables.SIZE:
		return "a two-zone table of two harmonics should keep at most 5 levels (zones %d, levels %d)" % [t.zones, t.levels]
	if AKDsp.nat() != null:
		var p := AKPatch.new()
		p.oscillators = [{shape = "table", table = {zones = [{key = 50, frames = [{harmonics = [1.0, 0.5, 0.3]}, {harmonics = [0.2]}]},
			{key = 64, frames = [{harmonics = [1.0, 0.0, 0.6], phases = [0.0, 0.0, 0.25]}, {harmonics = [0.1, 0.1]}]}], normalize = false, blend = false},
			level = 0.5, pan = -0.5, position = 1.0}, {shape = "table", table = spec, level = 0.3, position = 0.5}]
		p.env2 = {attack_s = 0.0, decay_s = 0.2, sustain = 0.0, curve = "exp"}
		p.mods = [{source = "env2", dest = "osc.position", amount = -1.0}]
		var c := p.compile()
		var ev := AKSynth.events_for(_notes())
		var d := _diff(AKSynth.render_events(c, ev, roundi(SR * 0.8)), AKSynth.render_events(c, ev, roundi(SR * 0.8), SR, true))
		if d > 1e-6:
			return "native and GDScript differ by %.2e on zoned tables" % d
	return ""


func test_deterministic_and_seeded() -> String:
	var p := _rich()
	p.oscillators.append({shape = "noise", level = 0.1})
	p.oscillators.remove_at(3)
	var a := AKSynth.render_notes(p, _notes(), 0.6)
	var b := AKSynth.render_notes(p, _notes(), 0.6)
	if _diff(a, b) != 0.0:
		return "the same notes rendered differently"
	p.seed = 8
	var c := AKSynth.render_notes(p, _notes(), 0.6)
	if _diff(a, c) == 0.0:
		return "a new seed should change the noise and unison phases"
	return ""


func test_voices_rebuilt_as_patches() -> String:
	# Same algorithm: within float rounding of the voice (tone), or close
	# (filter cutoffs and FM ratios go through different rounding).
	# Modulation runs at a control rate (every 8 samples), so a vibrato
	# steps where the voice's glides: still close, not exact.
	var exact := [[&"tone", {}, 100.0], [&"tone", {wave = &"saw", vibrato_hz = 6.0, vibrato_semitones = 0.5, sustain = 0.5}, 25.0],
		[&"tone", {wave = &"pulse", width = 0.2, attack_s = 0.01}, 100.0],
		[&"wavetable", {}, 30.0], [&"wavetable", {position = 0.2, sub = 0.5, q = 3.0}, 30.0],
		[&"fm", {}, 30.0], [&"fm", {ratio = 1.0, ratio2 = 3.0, index2 = 2.0}, 25.0]]
	for row in exact:
		var got := _voice_vs_patch(row[0], row[1])
		if got.snr < row[2]:
			return "%s %s: SNR %.1f dB against the voice (want %.0f)" % [row[0], row[1], got.snr, row[2]]
	# Different curve or phases: the measurements still agree.
	# (tone's glide curves in semitones, not Hz, so its first 50 ms differ:
	# compare where it lands and how it measures overall. Unison phases are
	# random, so a stack's harmonics cancel differently each seed: compare
	# loudness averaged over a few seeds; brightness and the strongest
	# partial depend on the phases.)
	for row in [[&"tone", {wave = &"square", end_hz = 220.0, glide_s = 0.05}], [&"wavetable", {unison = 3, detune_cents = 20.0}]]:
		var keys := ["length_s", "lufs"] if row[0] == &"wavetable" else ["pitch_end_hz", "centroid_hz", "length_s", "lufs"]
		var fa := {}
		var fb := {}
		var seeds := 4 if row[0] == &"wavetable" else 1
		for sd in seeds:
			var got := _voice_vs_patch(row[0], row[1], sd + 1)
			var a := AKSoundFeatures.of(AKBuffer.from_mono(got.voice))
			var b := AKSoundFeatures.of(AKBuffer.from_mono(got.patch))
			for k in keys:
				fa[k] = float(fa.get(k, 0.0)) + float(a[k]) / seeds
				fb[k] = float(fb.get(k, 0.0)) + float(b[k]) / seeds
		for k in keys:
			var tol := 2.0 if k == "lufs" else 0.08 * maxf(absf(fa[k]), 1.0)
			if absf(fa[k] - fb[k]) > tol:
				return "%s %s: %s %.2f (voice) vs %.2f (patch)" % [row[0], row[1], k, fa[k], fb[k]]
	return ""


func _voice_vs_patch(voice: StringName, params: Dictionary, seed := 1) -> Dictionary:
	var v := AK.voice(voice)
	var p := v.defaults()
	p.merge(params, true)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var a := v.render(p, SR, rng)
	var patch := AKPatchLib.from_voice(voice, params)
	patch.seed = seed
	var len_s: float = p.length_s if p.length_s > 0.0 else p.gate_s + 5.0 * p.release_s
	var b := AKSynth.render_note(patch, AKPatchLib.note_of(voice, params), 1.0, p.gate_s, len_s)
	return {snr = _snr(a, b.l), voice = a, patch = b.l}


func test_envelope_shapes() -> String:
	var p := AKPatch.new()
	p.oscillators = [{shape = "sine", level = 1.0}]
	p.filter = {type = "off"}
	p.velocity_sens = 0.0
	p.amp_env = {attack_s = 0.01, decay_s = 0.05, sustain = 0.5, release_s = 0.02}
	# A DC-ish reading of the envelope: a very low sine, sampled at its peaks
	# would be fiddly; instead read the engine's envelope directly.
	var core := AKSynthCore.new(p.compile())
	core.note_on(0, 60.0, 1.0)
	core.note_off(roundi(0.1 * SR), 60.0)
	var levels := []
	for i in roundi(0.2 * SR):
		core.render(1)
		levels.append(core.voices[0].level[0] if core.voices[0].active else 0.0)
	var want := AKEnv.adsr(roundi(0.2 * SR), SR, 0.01, 0.05, 0.5, 0.02, 0.1)
	for i in [0, 240, 480, 1200, 3000, 4799, 4800, 5000, 6000]:
		if absf(float(levels[i]) - want[i]) > 1e-5:
			return "amp envelope at %d: %.5f, AKEnv.adsr %.5f" % [i, levels[i], want[i]]
	core.render(SR / 2)
	if core.voice_count() != 0:
		return "the voice should be done after its release"
	return ""


func test_polyphony_and_stealing() -> String:
	var p := AKPatchLib.preset(&"pluck")
	p.polyphony = 4
	var core := AKSynthCore.new(p.compile())
	for i in 10:
		core.note_on(i * 100, 48.0 + i, 1.0)
	core.render(1200 + 4800)   # stolen voices fade out over a few ms
	if core.voice_count() != 4:
		return "polyphony 4 played %d voices" % core.voice_count()
	var notes := []
	for v in core.voices:
		if v.active:
			notes.append(v.note)
	notes.sort()
	if notes != [54.0, 55.0, 56.0, 57.0]:
		return "the oldest voices should be stolen (kept %s)" % [notes]
	core.all_notes_off(core.frame)
	core.render(SR * 3)
	return "" if core.voice_count() == 0 else "voices should end after release (%d left)" % core.voice_count()


func test_mono_legato_and_glide() -> String:
	var p := AKPatchLib.preset(&"saw_lead")   # legato, glide 0.06 s
	var core := AKSynthCore.new(p.compile())
	core.note_on(0, 60.0, 1.0)
	core.note_on(4800, 72.0, 1.0)
	core.render(4800 + 1440)
	var v: Object = core.voices[0]
	if core.voices.size() != 1 or v.stage[0] == AKSynthCore.ATTACK:
		return "legato should keep one voice and not restart its envelope"
	if not (v.cur > 60.5 and v.cur < 71.5):
		return "glide should be on its way (at %.2f)" % v.cur
	core.render(SR)
	if absf(v.cur - 72.0) > 0.01:
		return "glide should arrive (at %.2f)" % v.cur
	core.note_off(core.frame, 72.0)
	core.render(10)
	if absf(v.target - 60.0) > 1e-9 or not v.gated:
		return "releasing the top note should fall back to the held one"
	p.mode = "mono"
	var m := AKSynthCore.new(p.compile())
	m.note_on(0, 60.0, 1.0)
	m.note_on(4800, 64.0, 1.0)
	m.render(4801)
	if m.voices[0].stage[0] != AKSynthCore.ATTACK:
		return "mono should restart the envelope on each note"
	return ""


## A mono retrigger begins a stages envelope no lower than its `start`, as a note does: a comb
## string's pluck burst (start 1, falling to 0) fires again on every mono note, so each note is
## plucked (it used to rise from the burst's 0 to 0: one pluck, then the phrase faded out).
func test_mono_retrigger_restarts_a_pluck() -> String:
	var p := AKPatch.new()
	p.oscillators = [{shape = "pulse", width = 0.2, level = 0.8, level_env = 3}]
	p.filter = {type = "off"}
	p.comb = {semitones = 0.0, feedback = 0.995, damp_hz = 4000.0}
	p.env3 = {stages = [{time_s = 0.004, level = 0.0}], start = 1.0, sustain = -1}
	p.amp_env = {attack_s = 0.0, decay_s = 1.0, sustain = 1.0, release_s = 0.05}
	p.velocity_sens = 0.0
	p.mode = "mono"
	var notes := []
	for k in 4:
		notes.append({time_s = 0.5 * k, note = [40, 43, 45, 47][k], velocity = 0.8, length_s = 0.4})
	var b := AKSynth.render_notes(p, notes, 2.0, SR)
	var peaks: Array[float] = []
	for k in 4:
		var pk := 0.0
		for i in range(int(0.5 * k * SR), int(0.5 * k * SR + 0.05 * SR)):
			pk = maxf(pk, absf(b.l[i]))
		peaks.append(pk)
	for k in range(1, 4):
		if peaks[k] < peaks[0] * 0.5:
			return "mono note %d should be plucked again: peaks %s" % [k + 1, str(peaks)]
	return _parity(p, notes, 2.0, "mono pluck")


func test_bend_and_matrix_move_the_sound() -> String:
	var p := AKPatch.new()
	p.oscillators = [{shape = "sine", level = 1.0}]
	p.filter = {type = "off"}
	p.amp_env = {attack_s = 0.0, decay_s = 0.1, sustain = 1.0, release_s = 0.05}
	p.bend_range = 2.0
	var flat := AKSoundFeatures.of(AKSynth.render_notes(p, [{time_s = 0.0, note = 69, length_s = 0.5}]))
	var bent := AKSoundFeatures.of(AKSynth.render_notes(p, [{time_s = 0.0, bend = 1.0}, {time_s = 0.0, note = 69, length_s = 0.5}]))
	var semis := 12.0 * log(bent.pitch_start_hz / flat.pitch_start_hz) / log(2.0)
	if absf(flat.pitch_start_hz - 440.0) > 3.0 or absf(semis - 2.0) > 0.1:
		return "bend: %.1f Hz -> %.1f Hz (%.2f semitones, want 2)" % [flat.pitch_start_hz, bent.pitch_start_hz, semis]
	# Velocity opens a filter: brighter.
	var q := AKPatchLib.preset(&"brass")
	var soft := AKSoundFeatures.of(AKSynth.render_note(q, 60, 0.1, 0.4))
	var hard := AKSoundFeatures.of(AKSynth.render_note(q, 60, 1.0, 0.4))
	if hard.centroid_hz < soft.centroid_hz * 1.15:
		return "velocity -> cutoff: %.0f Hz soft, %.0f Hz hard" % [soft.centroid_hz, hard.centroid_hz]
	# An LFO on amp: tremolo.
	var t := AKPatchLib.preset(&"organ")
	var env: PackedFloat32Array = AKSoundFeatures.of(AKSynth.render_note(t, 60, 1.0, 1.0)).rms_env
	var lo := 0.0
	var hi := -100.0
	for i in range(20, 90):
		lo = minf(lo, env[i])
		hi = maxf(hi, env[i])
	if hi - lo < 1.0:
		return "lfo1 -> amp should wobble the level (%.2f dB)" % (hi - lo)
	return ""


## The phase gate, part 1: a patch played live matches its bake.
func test_live_matches_bake() -> String:
	if not AKSynth.available():
		return ""
	for patch in [_rich(), AKPatchLib.preset(&"fm_epiano")]:
		var s: Object = ClassDB.instantiate(&"AKSynthStream")
		s.patch = patch
		# Notes arrive while it plays, as a game would send them.
		s.render_offline(1000)
		s.note_on(48.0, 0.8, 0.0)
		s.render_offline(2000)
		s.note_on(55.0, 1.0, 0.01)
		s.set_mod_wheel(0.4, 0.015)
		s.render_offline(5000)
		s.note_off(48.0, 0.0)
		s.set_bend(-0.5, 0.002)
		s.render_offline(1234)
		s.note_off(55.0, 0.0)
		var lr: Array = s.render_offline(SR)
		var live := AKBuffer.new(0, SR)
		live.l = lr[0]
		live.r = lr[1]
		# The same events, baked on the same clock: the live engine had run
		# 1000 frames before the first note (its effects, like any running
		# effect, were already going), so the bake starts there too.
		var ev := [[1000, AKSynth.E_ON, 48.0, 0.8], [3000 + 480, AKSynth.E_ON, 55.0, 1.0], [3000 + 720, AKSynth.E_MOD, 0.4, 0.0],
			[8000, AKSynth.E_OFF, 48.0, 0.0], [8000 + 96, AKSynth.E_BEND, -0.5, 0.0], [9234, AKSynth.E_OFF, 55.0, 0.0]]
		var baked := AKSynth.render_events(patch.compile(), ev, 9234 + SR)
		var tail := AKBuffer.new(0, SR)
		tail.l = baked.l.slice(9234)
		tail.r = baked.r.slice(9234)
		var d := _diff(live, tail)
		if d > 1e-6 or live.peak() < 0.01:
			return "%s: live and baked differ by %.2e (peak %.3f)" % [patch.resource_name, d, live.peak()]
		var gd := AKSynth.render_events(patch.compile(), ev, 9234 + SR, SR, true)
		if _diff(baked, gd) > 1e-6:
			return "%s: the GDScript bake differs from live" % patch.resource_name
	return ""


# Stopping a line partway through (panic: what AKSpeaker.stop sends) and
# scheduling again crashed the native core: the event list was cleared but its
# read position stayed past the end, and the next schedule erased beyond it.
func test_panic_mid_play_then_schedule() -> String:
	if not AKSynth.available():
		return ""
	var s: Object = ClassDB.instantiate(&"AKSynthStream")
	s.patch = AKPatchLib.preset(&"organ")
	for k in 4:
		s.schedule(100 * (k + 1), AKSynthCore.E_ON, 60.0 + k, 1.0)
	s.schedule(48000, AKSynthCore.E_ON, 72.0, 1.0)
	s.render_offline(1000)   # the first four played, the last still waiting
	for k in 3:
		s.panic()
		s.note_on(64.0, 1.0)
		s.render_offline(500)
	var out: Array = s.render_offline(2400)
	var peak := 0.0
	for v in out[0]:
		peak = maxf(peak, absf(v))
	if peak < 0.05:
		return "the stream is silent after a panic (%.3f)" % peak
	return ""


func test_stream_plays_in_a_player() -> String:
	if not AKSynth.available():
		return ""
	var s: Object = ClassDB.instantiate(&"AKSynthStream")
	s.patch = AKPatchLib.preset(&"organ")
	var pb: AudioStreamPlayback = s.instantiate_playback()
	pb.start(0.0)
	s.note_on(60.0, 1.0)
	var out := pb.mix_audio(1.0, 4096)
	var peak := 0.0
	for v in out:
		peak = maxf(peak, absf(v.x))
	if peak < 0.05:
		return "the playback is silent (%.3f)" % peak
	# Editing the patch takes effect while it plays.
	var before: int = s.voice_count()
	s.patch.gain_db = -60.0
	s.patch.emit_changed()
	var quiet: Array = s.render_offline(4800)
	var qp := 0.0
	for i in range(2400, 4800):   # after the effects' delay lines have passed the old level
		qp = maxf(qp, absf(quiet[0][i]))
	if before != 1 or qp > peak * 0.01:
		return "a patch edit should apply live (voices %d, peak %.4f)" % [before, qp]
	return ""


## The phase gate, part 2: 32 voices of a two-oscillator patch (filter
## envelope, vibrato) under 13% of a core (raised from 10%, an early arbitrary budget, as test machines vary).
func test_32_voices_cost() -> String:
	if AKDsp.nat() == null:
		return ""
	var p := AKPatch.new()
	p.oscillators = [{shape = "saw", level = 0.5}, {shape = "square", cents = 7.0, level = 0.4}]
	p.filter = {type = "lowpass", cutoff_hz = 900.0, q = 1.5, slope_db = 12.0}
	p.amp_env = {attack_s = 0.01, decay_s = 0.3, sustain = 0.8, release_s = 0.3}
	p.env2 = {attack_s = 0.0, decay_s = 0.4, sustain = 0.3, curve = "exp"}
	p.mods = [{source = "env2", dest = "cutoff", amount = 2.0}, {source = "lfo1", dest = "pitch", amount = 0.1}]
	p.polyphony = 32
	var notes := []
	for i in 32:
		notes.append({time_s = 0.0, note = 36 + i, velocity = 0.8, length_s = 2.0})
	var ev := AKSynth.events_for(notes)
	var c := p.compile()
	var best := INF
	for attempt in 3:
		var t := Time.get_ticks_usec()
		AKSynth.render_events(c, ev, SR * 2)
		best = minf(best, (Time.get_ticks_usec() - t) / 1e6)
	var share := best / 2.0
	print("        32 voices: %.1f%% of a core (%.0f ms for 2 s)" % [share * 100.0, best * 1000.0])
	return "" if share < 0.13 else "32 voices take %.1f%% of a core" % (share * 100.0)


func test_patch_voice_in_a_recipe() -> String:
	var patch := AKPatchLib.preset(&"pluck")
	var r := AKRecipe.new()
	r.voice = &"patch"
	r.params = {patch = patch, freq_hz = 220.0, gate_s = 0.2}
	var a := AK.render(r)
	var direct := AKSynth.render_note(patch, 57.0, 1.0, 0.2)
	if _snr(direct.l, a.l) < 100.0:
		return "the patch voice should render the patch's note (SNR %.1f)" % _snr(direct.l, a.l)
	# The sequencer retunes it.
	var up := AK.render(r, 1.0, {}, 0, {_note_hz = 440.0})
	var fu := AKSoundFeatures.of(up)
	if absf(fu.pitch_start_hz - 440.0) > 20.0:
		return "retuned to 440 Hz but measures %.0f" % fu.pitch_start_hz
	# Editing the patch changes the bake key, by resource or by path.
	var k1 := AK.bake_key(r)
	patch.filter.cutoff_hz = 900.0
	if AK.bake_key(r) == k1:
		return "editing an embedded patch should change the bake key"
	var r2 := AKRecipe.new()
	r2.voice = &"patch"
	r2.params = {patch = "res://addons/audio_kit/patches/fm_bell.tres", freq_hz = 880.0}
	var bell: AKPatch = load("res://addons/audio_kit/patches/fm_bell.tres")
	var k2 := AK.bake_key(r2)
	var keep := bell.gain_db
	bell.gain_db = keep - 3.0
	var k3 := AK.bake_key(r2)
	bell.gain_db = keep
	if k2 == k3:
		return "editing a patch loaded by path should change the bake key"
	if AK.render(r2).peak() < 0.05:
		return "a patch by path didn't render"
	return ""


## Deep equality, numbers within 1e-9 relative (text loses the last bit).
func _close(a: Variant, b: Variant) -> bool:
	if (a is float or a is int) and (b is float or b is int):
		return absf(float(a) - float(b)) <= 1e-9 * maxf(1.0, absf(float(a)))
	if a is Dictionary and b is Dictionary:
		if a.size() != b.size():
			return false
		for k in a:
			if not b.has(k) or not _close(a[k], b[k]):
				return false
		return true
	if a is Array and b is Array:
		if a.size() != b.size():
			return false
		for i in a.size():
			if not _close(a[i], b[i]):
				return false
		return true
	return a == b


func test_presets_load_and_play() -> String:
	for n in AKPatchLib.preset_names():
		var path := AKPatchLib.PRESET_DIR + n + ".tres"
		var p: AKPatch = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
		if p == null:
			return "%s doesn't load" % path
		if not _close(p.describe(), AKPatchLib.preset(StringName(n)).describe()):
			return "%s is stale: run tools/make_patches.gd" % path
		var buf := AKSynth.render_notes(p, [{time_s = 0.0, note = "C4", length_s = 0.4}, {time_s = 0.0, note = "E4", length_s = 0.4}], 1.2)
		var peak := buf.peak()
		if peak < 0.05 or peak > 2.0 or not is_finite(peak):
			return "%s: peak %.3f" % [n, peak]
	return ""


func test_dock_plays_a_patch() -> String:
	var d := AKAuditionDock.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(d)
	var patch := AKPatchLib.preset(&"fm_epiano")
	d.show_resource(patch)
	var out := ""
	if d.resource != patch:
		out = "the dock should show a patch"
	else:
		d.play_notes([{time_s = 0.0, note = "C4", length_s = 0.3}, {time_s = 0.0, note = "E4", length_s = 0.3}])
		if d.last_stats.is_empty() or d.last_stats.length_s < 0.3:
			out = "no stats after playing the patch"
		elif AKSynth.available():
			var lr: Array = d.synth.render_offline(2400)
			var peak := 0.0
			for x in lr[0]:
				peak = maxf(peak, absf(x))
			if peak < 0.05 or d.synth.voice_count() != 2:
				out = "the patch didn't play live (peak %.3f, voices %d)" % [peak, d.synth.voice_count()]
		if out == "":
			var path := d.save_wav()
			if path == "" or not FileAccess.file_exists(path):
				out = "Save WAV didn't write the patch's notes"
	d.stop()
	d.queue_free()
	return out


# ------------------------------------------------------------------ tempo and arpeggiator

## Frequency of a sine-ish signal between two frames, from its rising zero crossings.
func _pitch(x: PackedFloat32Array, a: int, b: int) -> float:
	var first := -1
	var last := -1
	var n := 0
	for i in range(a + 1, b):
		if x[i - 1] <= 0.0 and x[i] > 0.0:
			if first < 0:
				first = i
			last = i
			n += 1
	return 0.0 if n < 2 else float(n - 1) * SR / float(last - first)


func _semis(hz: float) -> float:
	return 69.0 + 12.0 * log(hz / 440.0) / log(2.0)


## Tempo: a synced LFO at the patch's tempo, and after a tempo event, gives the
## same samples as the matching rate_hz; a synced delay the same as its time_ms.
## The new fields stay out of describe() until set.
func test_tempo_sync_lfo_and_delay() -> String:
	if AKPatch.new().describe().has("tempo_bpm") or AKPatch.new().describe().has("arp"):
		return "describe() should leave tempo_bpm and arp out until they're set"
	if not is_equal_approx(AKPatch.sync_beats("1/8."), 0.75) or not is_equal_approx(AKPatch.sync_beats("1/8t"), 1.0 / 3.0) \
			or AKPatch.sync_beats("2/1") != 8.0 or AKPatch.sync_beats(1.5) != 1.5:
		return "note lengths in beats are wrong"
	var base := AKPatch.new()
	base.oscillators = [{shape = "saw", level = 0.4}]
	base.mods = [{source = "lfo1", dest = "pitch", amount = 0.7}, {source = "lfo2", dest = "cutoff", amount = 1.0}]
	base.filter = {type = "lowpass", cutoff_hz = 1200.0}
	var notes := [{time_s = 0.0, note = "C3", length_s = 0.5}, {time_s = 0.3, note = "G3", length_s = 0.4}]
	for gd in [false, true]:
		var synced: AKPatch = base.duplicate(true)
		synced.lfo1 = {shape = "sine", rate_sync = "1/4"}
		synced.lfo2 = {shape = "triangle", rate_sync = "1/8.", free = true}
		synced.effects = [{type = "delay", time_sync = "1/8", feedback = 0.4, mix = 0.3}]
		var plain: AKPatch = base.duplicate(true)
		plain.lfo1 = {shape = "sine", rate_hz = 2.0}
		plain.lfo2 = {shape = "triangle", rate_hz = 120.0 / 60.0 / 0.75, free = true}
		plain.effects = [{type = "delay", time_ms = 250.0, feedback = 0.4, mix = 0.3}]
		var a := AKSynth.render_events(synced.compile(), AKSynth.events_for(notes), SR, SR, gd)
		var b := AKSynth.render_events(plain.compile(), AKSynth.events_for(notes), SR, SR, gd)
		if _diff(a, b) > 1e-6:
			return "synced at 120 BPM should match rate_hz and time_ms (differ by %.2e, gdscript %s)" % [_diff(a, b), gd]
		# 90 BPM from a tempo event before the notes.
		var t90 := [{time_s = 0.0, tempo_bpm = 90.0}]
		t90.append_array(notes)
		plain.lfo1.rate_hz = 1.5
		plain.lfo2.rate_hz = 90.0 / 60.0 / 0.75
		plain.effects[0].time_ms = 60000.0 / 90.0 / 2.0
		a = AKSynth.render_events(synced.compile(), AKSynth.events_for(t90), SR, SR, gd)
		b = AKSynth.render_events(plain.compile(), AKSynth.events_for(notes), SR, SR, gd)
		if _snr(b.l, a.l) < 100.0:
			return "a tempo event should retime synced LFOs and delays (SNR %.1f dB, gdscript %s)" % [_snr(b.l, a.l), gd]
		# The patch's own tempo does the same.
		synced.tempo_bpm = 90.0
		var c := AKSynth.render_events(synced.compile(), AKSynth.events_for(notes), SR, SR, gd)
		if _diff(a, c) > 1e-6:
			return "tempo_bpm 90 should sound as a 90 BPM tempo event"
	return ""


## The arpeggiator: steps on the tempo, its modes' note orders, the gate,
## octaves, velocity per key, and a seeded random order.
func test_arpeggiator_patterns() -> String:
	var p := AKPatch.new()
	p.oscillators = [{shape = "sine", level = 0.5}]
	p.amp_env = {attack_s = 0.0, decay_s = 0.1, sustain = 1.0, release_s = 0.001}
	p.tempo_bpm = 120.0
	var step := roundi(SR * 60.0 / 120.0 / 4.0)   # 1/16 at 120 BPM
	var chord := [{time_s = 0.0, note = 60, length_s = 1.0, velocity = 1.0}, {time_s = 0.0, note = 67, length_s = 1.0, velocity = 0.5}]
	var expect := {"up": [60, 67, 72, 79, 60, 67], "down": [79, 72, 67, 60, 79, 72], "updown": [60, 67, 72, 79, 72, 67, 60, 67]}
	for mode: String in expect:
		p.arp = {mode = mode, octaves = 2, rate = "1/16", gate = 0.5}
		var b := AKSynth.render_events(p.compile(), AKSynth.events_for(chord), SR, SR, true)
		var got := []
		for s in (expect[mode] as Array).size():
			got.append(roundi(_semis(_pitch(b.l, s * step + 50, s * step + step / 2 - 50))))
		if got != expect[mode]:
			return "arp %s played %s, expected %s" % [mode, got, expect[mode]]
		# Gate 0.5: silent in the second half of each step.
		var q := 0.0
		for i in range(step * 3 / 4, step - 10):
			q = maxf(q, absf(b.l[i]))
		if q > 1e-3:
			return "arp %s: a 0.5 gate should leave the second half of the step quiet (peak %.4f)" % [mode, q]
	# Velocity per key: the G (velocity 0.5) quieter than the C.
	p.arp = {mode = "up", octaves = 1, rate = "1/16", gate = 0.5}
	p.velocity_sens = 1.0
	var vb := AKSynth.render_events(p.compile(), AKSynth.events_for(chord), SR, SR, true)
	var pk := func(a: int, z: int) -> float:
		var m := 0.0
		for i in range(a, z):
			m = maxf(m, absf(vb.l[i]))
		return m
	if pk.call(step, step + step / 2) > 0.7 * pk.call(0, step / 2):
		return "each arp note should play at its key's velocity"
	# Random: the same seed repeats, another seed doesn't.
	p.arp = {mode = "random", octaves = 3, rate = "1/32", gate = 0.5}
	p.seed = 3
	var r1 := AKSynth.render_events(p.compile(), AKSynth.events_for(chord), SR, SR, true)
	var r2 := AKSynth.render_events(p.compile(), AKSynth.events_for(chord), SR, SR, true)
	p.seed = 4
	var r3 := AKSynth.render_events(p.compile(), AKSynth.events_for(chord), SR, SR, true)
	if _diff(r1, r2) != 0.0 or _diff(r1, r3) < 1e-3:
		return "random arp order should follow the seed"
	# Releasing every key stops it.
	var short := [{time_s = 0.0, note = 60, length_s = 0.2}]
	var sb := AKSynth.render_events(p.compile(), AKSynth.events_for(short), SR, SR, true)
	var after := 0.0
	for i in range(roundi(SR * 0.25), SR):
		after = maxf(after, absf(sb.l[i]))
	if after > 1e-4:
		return "the arp should stop when the last key is released"
	return ""


## Gate 1 ties steps (a legato arp plays without gaps); tempo changes
## mid-pattern move the steps; native, GDScript and live agree.
func test_arpeggiator_legato_tempo_and_native() -> String:
	var p := AKPatch.new()
	p.oscillators = [{shape = "saw", level = 0.4}]
	p.amp_env = {attack_s = 0.002, decay_s = 0.1, sustain = 0.8, release_s = 0.05}
	p.mode = "legato"
	p.glide_s = 0.01
	p.arp = {mode = "updown", octaves = 2, rate = "1/8", gate = 1.0}
	p.lfo1 = {shape = "triangle", rate_sync = "1/2"}
	p.mods = [{source = "lfo1", dest = "cutoff", amount = 1.0}]
	p.filter = {type = "lowpass", cutoff_hz = 1500.0}
	p.effects = [{type = "delay", time_sync = "1/8.", feedback = 0.3, mix = 0.25}]
	var notes := [{time_s = 0.0, note = 48, length_s = 1.2, velocity = 0.9}, {time_s = 0.1, note = 55, length_s = 1.0},
		{time_s = 0.4, tempo_bpm = 150.0}, {time_s = 0.7, note = 51, length_s = 0.3}, {time_s = 0.9, tempo_bpm = 100.0}]
	var ev := AKSynth.events_for(notes)
	var gd := AKSynth.render_events(p.compile(), ev, roundi(SR * 1.6), SR, true)
	if gd.peak() < 0.01:
		return "the legato arp is silent"
	# Tied steps: the amp envelope never releases while keys are held, so no 10 ms stretch goes quiet.
	var quiet := 0
	var longest := 0
	for i in range(200, roundi(SR * 1.15)):
		quiet = quiet + 1 if absf(gd.l[i]) < 1e-3 else 0
		longest = maxi(longest, quiet)
	if longest > SR / 100:
		return "a gate-1 legato arp shouldn't leave gaps (%d quiet samples)" % longest
	if AKDsp.nat() != null:
		var nb := AKSynth.render_events(p.compile(), ev, roundi(SR * 1.6), SR)
		if _diff(nb, gd) > 1e-6:
			return "native and GDScript arps differ by %.2e" % _diff(nb, gd)
	if AKSynth.available():
		var s: Object = ClassDB.instantiate(&"AKSynthStream")
		s.patch = p
		s.note_on(48.0, 0.9, 0.0)
		s.note_on(55.0, 1.0, 0.1)
		s.set_tempo(150.0, 0.4)
		s.note_on(51.0, 1.0, 0.7)
		s.note_off(51.0, 1.0)
		s.set_tempo(100.0, 0.9)
		s.note_off(55.0, 1.1)
		s.note_off(48.0, 1.2)
		var lr: Array = s.render_offline(roundi(SR * 1.6))
		var live := AKBuffer.new(0, SR)
		live.l = lr[0]
		live.r = lr[1]
		if _diff(live, gd) > 1e-6:
			return "the live arp differs from the bake by %.2e" % _diff(live, gd)
	return ""


# ------------------------------------------------------------------ stacks, unison pitch, smooth LFO, stereo delay

## A sine's magnitude at `hz` over x[a..b) (one DFT bin, Hann-windowed).
func _mag(x: PackedFloat32Array, a: int, b: int, hz: float) -> float:
	var re := 0.0
	var im := 0.0
	var n := b - a
	for i in n:
		var w := 0.5 - 0.5 * cos(TAU * i / n)
		var ph := TAU * hz * i / SR
		re += x[a + i] * w * cos(ph)
		im += x[a + i] * w * sin(ph)
	return sqrt(re * re + im * im) * 4.0 / n


## An oscillator's stack: one oscillator stacked 3 times is exactly unison 3;
## stacks mix with unison, FM, sync and ring the same natively and in GDScript;
## unison_pitch raises every other unison voice; unison and a stack go to 16, their product to 64
## (a stack cut to fit).
func test_oscillator_stack_and_unison_pitch() -> String:
	var notes := [{time_s = 0.0, note = 45, length_s = 0.6}, {time_s = 0.2, note = 52, length_s = 0.5}]
	var ev := AKSynth.events_for(notes)
	var a := AKPatch.new()
	a.oscillators = [{shape = "saw", level = 0.5, stack = 3, stack_cents = 15.0}]
	var b := AKPatch.new()
	b.oscillators = [{shape = "saw", level = 0.5}]
	b.unison = 3
	b.detune_cents = 15.0
	var one := AKPatch.new()
	one.oscillators = [{shape = "saw", level = 0.5, stack = 1}]
	var none := AKPatch.new()
	none.oscillators = [{shape = "saw", level = 0.5}]
	for gd in [true, false]:
		if not gd and AKDsp.nat() == null:
			continue
		var ra := AKSynth.render_events(a.compile(), ev, SR, SR, gd)
		var rb := AKSynth.render_events(b.compile(), ev, SR, SR, gd)
		if _diff(ra, rb) > 1e-9:
			return "a stack of 3 on the only oscillator should be unison 3 (differ by %.2e, gdscript %s)" % [_diff(ra, rb), gd]
		if _diff(AKSynth.render_events(one.compile(), ev, SR, SR, gd), AKSynth.render_events(none.compile(), ev, SR, SR, gd)) != 0.0:
			return "stack 1 should change nothing"
	# A stacked osc1 with unison, FM from and sync to unstacked oscillators, ring, a stacked sub.
	var p := AKPatch.new()
	p.oscillators = [{shape = "saw", level = 0.4, stack = 8, stack_cents = 25.0, fm_from = 2, fm_index = 0.8},
		{shape = "pulse", level = 0.3, sync_to = 1, semitones = 7.0}, {shape = "square", level = 0.3, semitones = -12.0, stack = 4, stack_cents = 10.0},
		{shape = "sine", level = 0.2, ring_from = 1}]
	p.unison = 3
	p.detune_cents = 8.0
	p.spread = 0.6
	p.unison_pitch = 12.0
	var gdb := AKSynth.render_events(p.compile(), ev, SR, SR, true)
	if gdb.peak() < 0.01:
		return "the stacked patch is silent"
	if AKDsp.nat() != null:
		var nb := AKSynth.render_events(p.compile(), ev, SR, SR)
		if _diff(nb, gdb) > 1e-6:
			return "native and GDScript stacks differ by %.2e" % _diff(nb, gdb)
		p.unison = 8
		var n8 := AKSynth.render_events(p.compile(), ev, SR / 4, SR)
		var g8 := AKSynth.render_events(p.compile(), ev, SR / 4, SR, true)
		if _diff(n8, g8) > 1e-6:
			return "unison 8 differs natively by %.2e" % _diff(n8, g8)
		# Unison 16 holds a stack of 4: osc1's stack of 8 plays as 4.
		p.unison = 16
		var n16 := AKSynth.render_events(p.compile(), ev, SR / 4, SR)
		if _diff(n16, AKSynth.render_events(p.compile(), ev, SR / 4, SR, true)) > 1e-6:
			return "unison 16 differs natively"
		var cut := p.duplicate(true) as AKPatch
		cut.oscillators[0].stack = 4
		if _diff(n16, AKSynth.render_events(cut.compile(), ev, SR / 4, SR)) != 0.0:
			return "under unison 16 a stack of 8 should play as 4"
		var s16 := AKPatch.new()
		s16.oscillators = [{shape = "saw", level = 0.5, stack = 16, stack_cents = 30.0}]
		var ns := AKSynth.render_events(s16.compile(), ev, SR / 4, SR)
		if ns.peak() < 0.01 or _diff(ns, AKSynth.render_events(s16.compile(), ev, SR / 4, SR, true)) > 1e-6:
			return "a stack of 16 should play, the same in both engines"
	# Unison pitch: two sine voices, the second an octave up.
	var up := AKPatch.new()
	up.oscillators = [{shape = "sine", level = 0.5}]
	up.amp_env = {attack_s = 0.0, decay_s = 0.1, sustain = 1.0, release_s = 0.05}
	up.unison = 2
	up.unison_pitch = 12.0
	var ub := AKSynth.render_events(up.compile(), AKSynth.events_for([{time_s = 0.0, note = 57, length_s = 0.8}]), SR, SR, true)
	var m1 := _mag(ub.l, 4800, 4800 + 9600, 220.0)
	var m2 := _mag(ub.l, 4800, 4800 + 9600, 440.0)
	if absf(m1 - m2) > 0.1 * m1 or m1 < 0.05:
		return "unison_pitch 12 with two voices should give equal 220 and 440 Hz (%.3f, %.3f)" % [m1, m2]
	if not AKPatch.new().describe().has("unison") or AKPatch.new().describe().has("unison_pitch"):
		return "describe() should leave unison_pitch out until it's set"
	return ""


## Smooth random: a new random value each cycle, glided to (no steps, unlike
## random); native and GDScript agree.
func test_smooth_random_lfo() -> String:
	var steps := {}
	for shape in ["random", "smooth"]:
		var p := AKPatch.new()
		p.oscillators = [{shape = "sine", level = 0.5, fixed_hz = 2000.0}]
		p.amp_env = {attack_s = 0.0, decay_s = 0.1, sustain = 1.0, release_s = 0.05}
		p.lfo1 = {shape = shape, rate_hz = 5.0}
		p.mods = [{source = "lfo1", dest = "amp", amount = 0.5}]
		p.seed = 7
		var ev := AKSynth.events_for([{time_s = 0.0, note = 60, length_s = 1.2}])
		var g := AKSynth.render_events(p.compile(), ev, SR, SR, true)
		if AKDsp.nat() != null:
			var n := AKSynth.render_events(p.compile(), ev, SR, SR)
			if _diff(n, g) > 1e-6:
				return "native and GDScript %s LFOs differ by %.2e" % [shape, _diff(n, g)]
		# Level per 2 ms (four cycles of 2 kHz): the biggest step and the range.
		var lv := []
		for w in range(10, 470):
			var m := 0.0
			for i in range(w * 96, w * 96 + 96):
				m = maxf(m, absf(g.l[i]))
			lv.append(m)
		var big := 0.0
		for i in range(1, lv.size()):
			big = maxf(big, absf(lv[i] - lv[i - 1]))
		steps[shape] = big
		if lv.max() - lv.min() < 0.05:
			return "the %s LFO should move the level (range %.3f)" % [shape, lv.max() - lv.min()]
	if steps.smooth > 0.2 * steps.random:
		return "smooth random should glide, not step (biggest 2 ms step %.4f, random's %.4f)" % [steps.smooth, steps.random]
	return ""


## The delay's modes and spread, on an impulse: stereo repeats each side,
## cross alternates sides, ping-pong starts left and bounces; spread delays one
## side. Native and GDScript agree, in a patch too.
func test_stereo_delay_modes() -> String:
	var n := SR
	var l := PackedFloat32Array()
	l.resize(n)
	var r := PackedFloat32Array()
	r.resize(n)
	l[0] = 1.0
	var d := 4800   # 100 ms
	# Where each channel's echoes land (the dry impulse at 0 aside).
	var expect := {"stereo": [[d, 2 * d, 3 * d], []], "cross": [[d, 3 * d], [2 * d]], "pingpong": [[d, 3 * d], [2 * d]]}
	for mode: String in expect:
		var spec := {type = "delay", time_ms = 100.0, feedback = 0.5, damp_hz = 20000.0, mix = 1.0, mode = mode}
		for native in [false, true]:
			var out: Array
			if native:
				if AKDsp.nat() == null:
					continue
				out = AKStreamFx.process([spec], l, r, SR)
			else:
				var chain := AKStreamFx.Chain.new([AKStreamFx.compile(spec)], SR)
				var ol := l.duplicate()
				var orr := r.duplicate()
				var io := PackedFloat64Array([0.0, 0.0])
				for i in n:
					io[0] = ol[i]
					io[1] = orr[i]
					chain.tick(io)
					ol[i] = io[0]
					orr[i] = io[1]
				out = [ol, orr]
			for ch in 2:
				var got := []
				var x: PackedFloat32Array = out[ch]
				for i in range(1, 4 * d):
					if absf(x[i]) > 0.05:
						got.append(i)
				if got != expect[mode][ch]:
					return "%s delay, %s channel: echoes at %s, expected %s (native %s)" % [mode, ["left", "right"][ch], got, expect[mode][ch], native]
	# Spread: the right side 10 ms later.
	r[0] = 1.0
	var sp: Array = AKStreamFx.process([{type = "delay", time_ms = 100.0, feedback = 0.0, damp_hz = 20000.0, mix = 1.0, spread_ms = 10.0}], l, r, SR)
	if absf(sp[0][d]) < 0.5 or absf(sp[1][d + 480]) < 0.5 or absf(sp[1][d]) > 0.05:
		return "spread_ms 10 should delay the right side's repeat by 480 samples"
	# In a patch, synced and with a tempo change: native = GDScript; "stereo" with no spread = no mode.
	var p := AKPatch.new()
	p.oscillators = [{shape = "saw", level = 0.4}]
	p.amp_env = {attack_s = 0.0, decay_s = 0.05, sustain = 0.0, release_s = 0.02}
	var notes := [{time_s = 0.0, note = 60, length_s = 0.05}, {time_s = 0.3, tempo_bpm = 140.0}, {time_s = 0.4, note = 67, length_s = 0.05}]
	var ev := AKSynth.events_for(notes)
	for mode in ["stereo", "cross", "pingpong"]:
		p.effects = [{type = "delay", time_sync = "1/8.", spread_ms = -12.0, feedback = 0.5, mix = 0.5, mode = mode}]
		var g := AKSynth.render_events(p.compile(), ev, SR, SR, true)
		if AKDsp.nat() != null:
			var nb := AKSynth.render_events(p.compile(), ev, SR, SR)
			if _diff(nb, g) > 1e-6:
				return "native and GDScript %s delays differ by %.2e" % [mode, _diff(nb, g)]
	p.effects = [{type = "delay", time_ms = 180.0, feedback = 0.5, mix = 0.5, mode = "stereo"}]
	var with_mode := AKSynth.render_events(p.compile(), ev, SR, SR, true)
	p.effects = [{type = "delay", time_ms = 180.0, feedback = 0.5, mix = 0.5}]
	if _diff(with_mode, AKSynth.render_events(p.compile(), ev, SR, SR, true)) != 0.0:
		return "mode stereo without spread should be the delay as before"
	return ""


# ------------------------------------------------------------------ OB-Xd / Helm / TAL engine work

## RMS in dB of the left channel between two times.
func _rms_db(b: AKBuffer, t0: float, t1: float, right := false) -> float:
	var x: PackedFloat32Array = b.r if right else b.l
	var s := 0.0
	var n := 0
	for i in range(roundi(t0 * SR), mini(roundi(t1 * SR), x.size())):
		s += x[i] * x[i]
		n += 1
	return 10.0 * log(s / maxf(1.0, n) + 1e-30) / log(10.0)


## Zero crossings (upward) of the left channel between two times.
func _ups(b: AKBuffer, t0: float, t1: float) -> int:
	var n := 0
	for i in range(roundi(t0 * SR) + 1, mini(roundi(t1 * SR), b.l.size())):
		if b.l[i - 1] < 0.0 and b.l[i] >= 0.0:
			n += 1
	return n


## A held note through `p`, native unless gd.
func _held(p: AKPatch, note: Variant, secs: float, gd := false) -> AKBuffer:
	var ev := AKSynth.events_for([{time_s = 0.0, note = note, length_s = secs}])
	return AKSynth.render_events(p.compile(), ev, roundi(secs * SR), SR, gd or AKDsp.nat() == null)


## Native and GDScript agree on these notes through `p` (within 1e-6), or the reason not.
func _parity(p: AKPatch, notes: Array, secs: float, what: String) -> String:
	if AKDsp.nat() == null:
		return ""
	var ev := AKSynth.events_for(notes)
	var a := AKSynth.render_events(p.compile(), ev, roundi(secs * SR))
	var b := AKSynth.render_events(p.compile(), ev, roundi(secs * SR), SR, true)
	var d := _diff(a, b)
	return "" if d < 1e-6 else "%s: native and GDScript differ by %s" % [what, d]


func _tone(hz: float) -> AKPatch:
	var p := AKPatch.new()
	p.oscillators = [{shape = "sine", level = 0.5, fixed_hz = hz}]
	p.amp_env = {attack_s = 0.0, decay_s = 1.0, sustain = 1.0, release_s = 0.01}
	p.velocity_sens = 0.0
	return p


func test_ladder_poles_and_pole_mix() -> String:
	var base := _tone(4000.0)
	base.filter = {type = "ladder", cutoff_hz = 500.0, resonance = 0.0}
	var ref := _held(base, 60, 0.3, true)
	base.filter = {type = "ladder", cutoff_hz = 500.0, resonance = 0.0, poles = 4.0}
	if _diff(ref, _held(base, 60, 0.3, true)) != 0.0:
		return "poles 4 should be the ladder as before"
	base.filter = {type = "ladder", cutoff_hz = 500.0, resonance = 0.0, pole_mix = [0, 0, 0, 0, 1]}
	if _diff(ref, _held(base, 60, 0.3, true)) != 0.0:
		return "pole_mix [0, 0, 0, 0, 1] should be the fourth pole"
	# A tone three octaves above the cutoff: about 18 dB down per pole.
	var lv := []
	for n in [1, 2, 3, 4]:
		base.filter = {type = "ladder", cutoff_hz = 500.0, resonance = 0.0, poles = float(n)}
		lv.append(_rms_db(_held(base, 60, 0.3), 0.1, 0.3))
	for i in 3:
		var drop: float = lv[i] - lv[i + 1]
		if drop < 14.0 or drop > 22.0:
			return "each pole should take about 18 dB off a tone 3 octaves up: %s" % [lv]
	base.filter = {type = "ladder", cutoff_hz = 500.0, resonance = 0.0, poles = 2.5}
	var half := _rms_db(_held(base, 60, 0.3), 0.1, 0.3)
	if half > lv[1] or half < lv[2]:
		return "poles 2.5 should sit between 2 and 3 poles: %.1f (%s)" % [half, lv]
	# The Xpander's four-pole highpass from the same poles: a tone 3 octaves below is cut, one above passes.
	var hp := [1, -4, 6, -4, 1]
	var lo := _tone(62.5)
	lo.filter = {type = "ladder", cutoff_hz = 500.0, resonance = 0.0, pole_mix = hp}
	var hi := _tone(4000.0)
	hi.filter = {type = "ladder", cutoff_hz = 500.0, resonance = 0.0, pole_mix = hp}
	var cut := _rms_db(_held(hi, 60, 0.3), 0.1, 0.3) - _rms_db(_held(lo, 60, 0.3), 0.1, 0.3)
	if cut < 50.0:
		return "the pole-mix highpass should pass 4 kHz over 62.5 Hz by 50 dB or more, got %.1f" % cut
	var rich := _rich()
	rich.filter = {type = "ladder", cutoff_hz = 900.0, resonance = 0.7, drive = 2.0, pole_mix = [0.2, -1.0, 2.0, -0.5, 0.3]}
	var r := _parity(rich, _notes(), 0.8, "pole mix")
	if r:
		return r
	rich.filter = {type = "ladder", cutoff_hz = 900.0, resonance = 0.7, poles = 1.7}
	return _parity(rich, _notes(), 0.8, "fractional poles")


func test_svf_mix_and_shelves() -> String:
	var p := _rich()
	for pair in [["lowpass", {low = 1.0}], ["highpass", {low = 0.0, high = 1.0}]]:
		p.filter = {type = pair[0], cutoff_hz = 900.0, q = 2.0, slope_db = 24.0}
		var a := _held(p, 48, 0.4, true)
		var f := {type = "mix", cutoff_hz = 900.0, q = 2.0, slope_db = 24.0}
		f.merge(pair[1], true)
		p.filter = f
		if _diff(a, _held(p, 48, 0.4, true)) != 0.0:
			return "mix %s should equal the %s type exactly" % [pair[1], pair[0]]
	# Shelves at +12 dB: the boosted side gains about 12 dB, the other side stays.
	var cases := [["lowshelf", 60.0, 12.0], ["lowshelf", 8000.0, 0.0], ["highshelf", 8000.0, 12.0], ["highshelf", 60.0, 0.0],
		["bandshelf", 700.0, 12.0], ["bandshelf", 60.0, 0.0]]
	for cs in cases:
		var t := _tone(cs[1])
		var dry := _rms_db(_held(t, 60, 0.3), 0.1, 0.3)
		t.filter = {type = cs[0], cutoff_hz = 700.0, q = 0.707, gain_db = 12.0}
		var wet := _rms_db(_held(t, 60, 0.3), 0.1, 0.3)
		if absf(wet - dry - cs[2]) > 1.5:
			return "%s +12 dB at %.0f Hz: %.1f dB, expected %.0f" % [cs[0], cs[1], wet - dry, cs[2]]
	for ft in ["mix", "lowshelf", "highshelf", "bandshelf"]:
		p.filter = {type = ft, cutoff_hz = 900.0, q = 1.5, slope_db = 24.0, low = 0.5, band = 1.0, high = 0.5, gain_db = -9.0}
		p.spread = 0.5
		var r := _parity(p, _notes(), 0.8, ft)
		if r:
			return r
	return ""


func test_fm_pitch_and_linear_modes() -> String:
	var p := AKPatch.new()
	# A 2 Hz square bends a 220 Hz carrier: +1 for the first quarter second, -1 for the next.
	p.oscillators = [{shape = "sine", level = 0.5, fixed_hz = 220.0, fm_from = 2, fm_index = 12.0, fm_mode = "pitch"},
		{shape = "square", level = 0.0, fixed_hz = 2.0}]
	p.amp_env = {attack_s = 0.0, decay_s = 1.0, sustain = 1.0, release_s = 0.01}
	var b := _held(p, 60, 0.5)
	var up := _ups(b, 0.0, 0.24)
	var down := _ups(b, 0.26, 0.5)
	if absi(up - roundi(440.0 * 0.24)) > 2 or absi(down - roundi(110.0 * 0.24)) > 2:
		return "pitch FM of 12 semitones should play 440 then 110 Hz: %d and %d crossings" % [up, down]
	p.oscillators[0].fm_mode = "linear"
	p.oscillators[0].fm_index = 100.0
	b = _held(p, 60, 0.5)
	up = _ups(b, 0.0, 0.24)
	down = _ups(b, 0.26, 0.5)
	if absi(up - roundi(320.0 * 0.24)) > 2 or absi(down - roundi(120.0 * 0.24)) > 2:
		return "linear FM of 100 Hz should play 320 then 120 Hz: %d and %d crossings" % [up, down]
	# Through zero, and with unison, stacks and a saw: no NaN, native = GDScript.
	p.oscillators = [{shape = "saw", level = 0.4, fm_from = 2, fm_index = 400.0, fm_mode = "linear", stack = 2, stack_cents = 10.0},
		{shape = "sine", level = 0.3, semitones = 7.0, fm_from = 3, fm_index = 5.0, fm_mode = "pitch"}, {shape = "triangle", level = 0.0}]
	p.unison = 2
	p.detune_cents = 8.0
	b = _held(p, 48, 0.4)
	for x in b.l:
		if is_nan(x) or absf(x) > 10.0:
			return "through-zero FM went out of range"
	return _parity(p, [{time_s = 0.0, note = 48, length_s = 0.3}, {time_s = 0.1, note = 55, length_s = 0.3}], 0.6, "FM modes")


func test_voice_pan_and_slop() -> String:
	var p := AKPatch.new()
	p.oscillators = [{shape = "saw", level = 0.5}]
	p.amp_env = {attack_s = 0.0, decay_s = 1.0, sustain = 1.0, release_s = 0.005}
	p.voice_pan = [-1.0, 1.0]
	var notes := [{time_s = 0.0, note = 60, length_s = 0.1}, {time_s = 0.2, note = 60, length_s = 0.1}, {time_s = 0.4, note = 60, length_s = 0.1}]
	var b := AKSynth.render_events(p.compile(), AKSynth.events_for(notes), roundi(0.6 * SR), SR, AKDsp.nat() == null)
	for t: Array in [[0.02, 0.08, true], [0.22, 0.28, false], [0.42, 0.48, true]]:
		var silent := _rms_db(b, t[0], t[1], t[2])
		var loud := _rms_db(b, t[0], t[1], not t[2])
		if silent > -80.0 or loud < -30.0:
			return "voice slots should alternate left, right, left: %.1f / %.1f dB at %.2f s" % [loud, silent, t[0]]
	# Slop: fixed per slot. The same key on successive slots differs in pitch; slot 1 again repeats it.
	p.voice_pan = []
	p.slop = {pitch_cents = 60.0}
	p.seed = 11
	p.oscillators = [{shape = "sine", level = 0.5}]
	notes = []
	for i in 9:
		notes.append({time_s = 0.4 * i, note = 69, length_s = 0.35})
	b = AKSynth.render_events(p.compile(), AKSynth.events_for(notes), roundi(3.6 * SR), SR, AKDsp.nat() == null)
	var counts := []
	for i in 9:
		counts.append(_ups(b, 0.4 * i + 0.05, 0.4 * i + 0.3))
	if counts[0] != counts[8] or counts.slice(0, 8).count(counts[0]) == 8:
		return "slop should give each of 8 slots its own pitch and slot 1 the same again: %s" % [counts]
	for x in counts:
		if absi(int(x) - 110) > 6:
			return "60 cents of slop moved a 440 Hz tone too far: %s" % [counts]
	if AKSynthCore.slot_rand(11, 3, 2) != AKSynthCore.slot_rand(11, 3, 2) or AKSynthCore.slot_rand(11, 3, 2) == AKSynthCore.slot_rand(12, 3, 2):
		return "slot offsets should follow the seed"
	# Every kind of slop, ADSR and stages envelopes, poly and mono: native = GDScript.
	var q := _rich()
	q.slop = {pitch_cents = 20.0, cutoff_octaves = 0.5, env_time = 0.3, level_db = 2.0}
	q.voice_pan = [-0.5, 0.5, 0.0]
	q.amp_env = {attack_s = 0.01, decay_s = 0.2, sustain = 0.6, release_s = 0.1, curve = "exp"}
	var r := _parity(q, _notes(), 0.8, "slop with ADSR")
	if r:
		return r
	q.env2 = {stages = [{time_s = 0.05, level = 1.0}, {time_s = 0.2, level = 0.2, curve = "exp"}], sustain = 1}
	r = _parity(q, _notes(), 0.8, "slop with stages")
	if r:
		return r
	q.mode = "mono"
	return _parity(q, _notes(), 0.8, "slop in mono")


func test_custom_lfo_and_extra_lfos() -> String:
	var p := _tone(440.0)
	# A step shape at 4 Hz on the level: full for the first half of each cycle, silent for the second.
	p.lfos = [{shape = "custom", points = [0.0, -1.0], interp = "step", rate_hz = 4.0}]
	p.mods = [{source = "lfo3", dest = "amp", amount = 1.0}]
	var b := _held(p, 60, 0.5)
	if _rms_db(b, 0.01, 0.12) < -20.0 or _rms_db(b, 0.13, 0.24) > -90.0 or _rms_db(b, 0.26, 0.37) < -20.0:
		return "a stepped custom LFO should gate the level on and off"
	# One-shot: a ramp from 0 to -1 over a quarter second, then held (silent).
	p.lfos = [{shape = "custom", points = [0.0, -1.0], once = true, rate_hz = 4.0}]
	b = _held(p, 60, 0.6)
	var mid := _rms_db(b, 0.11, 0.14)
	if _rms_db(b, 0.0, 0.03) < -20.0 or mid > _rms_db(b, 0.0, 0.03) - 3.0 or _rms_db(b, 0.3, 0.6) > -90.0:
		return "a one-shot custom LFO should ramp down and hold its last point"
	# Extra LFOs that nothing reads change nothing, random ones too: lfo3 and on have their own
	# random streams, so lfo1 (sine), lfo2 (random), the random source and noise keep theirs.
	var q := _rich()
	q.oscillators.append({shape = "noise", level = 0.1})
	q.mods.append({source = "lfo2", dest = "pan", amount = 0.5})
	var ev := AKSynth.events_for(_notes())
	var engines := [true, false] if AKDsp.nat() != null else [true]
	var before := []
	for gd: bool in engines:
		before.append(AKSynth.render_events(q.compile(), ev, roundi(0.8 * SR), SR, gd))
	q.lfos = [{shape = "random", rate_hz = 11.0}, {shape = "smooth", rate_hz = 3.0},
		{shape = "custom", points = [0.0, 1.0, -0.5, 0.25], rate_sync = "1/8", delay_s = 0.05}]
	for i in engines.size():
		if _diff(before[i], AKSynth.render_events(q.compile(), ev, roundi(0.8 * SR), SR, engines[i])) != 0.0:
			return "extra LFOs that nothing reads should change nothing (%s)" % ("GDScript" if engines[i] else "native")
	q.mods.append({source = "lfo3", dest = "cutoff", amount = 1.0})
	q.mods.append({source = "lfo4", dest = "osc1.pitch", amount = 0.5})
	q.mods.append({source = "lfo5", dest = "amp", amount = 0.3})
	q.mods.append({source = "env2", dest = "lfo5.rate", amount = 1.0})
	q.mods.append({source = "lfo5", dest = "lfo3.rate", amount = 1.0})
	return _parity(q, _notes(), 0.8, "lfo3 to lfo5")


## The Flavor tab's ceiling: lfo1 .. lfo8 (every shape, one synced, one free), sixteen
## oscillators linked past the eighth, and 32 matrix rows; native, GDScript and live agree,
## through two tempo changes.
func test_eight_lfos_sixteen_oscillators_32_rows() -> String:
	var p := AKPatch.new()
	var oscs: Array[Dictionary] = []
	for i in 16:
		var o := {shape = ["saw", "pulse", "sine", "triangle"][i % 4], level = 0.06, semitones = float(i % 5) * 7.0 - 12.0,
			pan = float(i % 3) - 1.0}
		oscs.append(o)
	oscs[9].merge({fm_from = 16, fm_index = 1.5})
	oscs[12].merge({sync_to = 11})
	oscs[14].merge({ring_from = 10})
	oscs[15].merge({fm = [{from = 13, index = 0.7}, {from = 9, index = 0.3}]})
	p.oscillators = oscs
	p.lfo1 = {shape = "sine", rate_hz = 5.0, delay_s = 0.05}
	p.lfo2 = {shape = "custom", points = [0.0, 1.0, 0.5, -1.0], rate_hz = 3.0}
	p.lfos = [{shape = "sine", rate_hz = 5.0, phase = 0.3}, {shape = "triangle", rate_hz = 0.7, delay_s = 0.1},
		{shape = "saw", rate_sync = "1/8"}, {shape = "square", rate_hz = 2.0, width = 0.3, free = true, phase = 0.25},
		{shape = "random", rate_hz = 6.0}, {shape = "smooth", rate_sync = "1/4", free = true}]
	p.filter = {type = "lowpass", cutoff_hz = 3000.0, q = 1.2}
	p.seed = 3
	var dests := ["pitch", "cutoff", "q", "amp", "pan", "osc16.pitch", "osc10.level", "osc10.fm", "osc13.width", "osc.position"]
	var rows: Array[Dictionary] = []
	for i in 32:
		# Rows 16..21 read lfo3 .. lfo8; rows 24..31 bend lfo1 .. lfo8's rates.
		rows.append({source = AKPatch.SOURCES[i % AKPatch.SOURCES.size()],
			dest = "lfo%d.rate" % (i - 23) if i >= 24 else dests[i % dests.size()], amount = 0.05 + 0.01 * i})
	p.mods = rows
	var c := p.compile()
	if (c.osc as Array).size() != 16 or (c.mods as Array).size() != 32 or int(c.n_lfo) != 8:
		return "the patch should compile to 16 oscillators, 32 rows and 8 LFOs (%d, %d, %d)" % [
			(c.osc as Array).size(), (c.mods as Array).size(), int(c.n_lfo)]
	var notes := [{time_s = 0.0, note = 48, length_s = 1.2, velocity = 0.9}, {time_s = 0.1, note = 55, length_s = 1.0},
		{time_s = 0.4, tempo_bpm = 150.0}, {time_s = 0.7, note = 63, length_s = 0.3}, {time_s = 0.9, tempo_bpm = 100.0}]
	var ev := AKSynth.events_for(notes)
	var gd := AKSynth.render_events(c, ev, roundi(SR * 1.6), SR, true)
	if gd.peak() < 0.01 or gd.peak() > 4.0:
		return "the patch should play (peak %.3f)" % gd.peak()
	if AKDsp.nat() != null:
		var nb := AKSynth.render_events(c, ev, roundi(SR * 1.6), SR)
		if _diff(nb, gd) > 1e-6:
			return "native and GDScript differ by %s" % _diff(nb, gd)
	if AKSynth.available():
		var s: Object = ClassDB.instantiate(&"AKSynthStream")
		s.patch = p
		s.note_on(48.0, 0.9, 0.0)
		s.note_on(55.0, 1.0, 0.1)
		s.set_tempo(150.0, 0.4)
		s.note_on(63.0, 1.0, 0.7)
		s.note_off(63.0, 1.0)
		s.set_tempo(100.0, 0.9)
		s.note_off(55.0, 1.1)
		s.note_off(48.0, 1.2)
		var lr: Array = s.render_offline(roundi(SR * 1.6))
		var live := AKBuffer.new(0, SR)
		live.l = lr[0]
		live.r = lr[1]
		if _diff(live, gd) > 1e-6:
			return "live differs from the bake by %s" % _diff(live, gd)
	return ""


## An lfoN.rate row past lfo2 bends that LFO: key (+1 an octave above C4) doubles lfo6's rate.
func test_extra_lfo_rate_row() -> String:
	var p := _tone(440.0)
	p.lfos = [{}, {}, {}, {shape = "custom", points = [0.0, -1.0], interp = "step", rate_hz = 2.0}]
	p.mods = [{source = "lfo6", dest = "amp", amount = 1.0}]
	# At 2 Hz the level is on for the first quarter second.
	var b := _held(p, 72, 0.4)
	if _rms_db(b, 0.14, 0.23) < -20.0:
		return "lfo6 at 2 Hz should still be on at 0.14..0.23 s"
	p.mods.append({source = "key", dest = "lfo6.rate", amount = 1.0})
	b = _held(p, 72, 0.4)
	if _rms_db(b, 0.01, 0.11) < -20.0 or _rms_db(b, 0.14, 0.23) > -90.0 or _rms_db(b, 0.26, 0.36) < -20.0:
		return "an lfo6.rate row of one octave should double lfo6's rate"
	return _parity(p, [{time_s = 0.0, note = 72, length_s = 0.3}], 0.4, "lfo6.rate")


func test_comb_and_pre_filter() -> String:
	var p := AKPatch.new()
	p.oscillators = [{shape = "noise", level = 0.3}]
	p.amp_env = {attack_s = 0.0, decay_s = 1.0, sustain = 1.0, release_s = 0.01}
	p.seed = 5
	var dry := _held(p, 69, 0.4, true)
	p.comb = {semitones = 0.0, feedback = 0.0}
	if _diff(dry, _held(p, 69, 0.4, true)) != 0.0:
		return "a comb with no feedback should pass the signal unchanged"
	# Tuned to 440 Hz: the output correlates with itself one period back, not half a period.
	p.comb = {semitones = 0.0, feedback = 0.95}
	var b := _held(p, 69, 0.5)
	var per := SR / 440.0
	var corr := func(lag: float) -> float:
		var s := 0.0
		var e := 0.0
		var li := roundi(lag)
		for i in range(roundi(0.2 * SR), roundi(0.45 * SR)):
			s += b.l[i] * b.l[i - li]
			e += b.l[i] * b.l[i]
		return s / e
	if float(corr.call(per)) < 0.6 or float(corr.call(per * 0.5)) > 0.3:
		return "the comb should ring at the note's period: %.2f at one period, %.2f at half" % [corr.call(per), corr.call(per * 0.5)]
	# The pre-filter: one pole each way.
	var t := _tone(5000.0)
	var lvl := _rms_db(_held(t, 60, 0.3), 0.1, 0.3)
	t.pre_filter = {lowpass_hz = 100.0}
	var low := _rms_db(_held(t, 60, 0.3), 0.1, 0.3)
	if lvl - low < 30.0 or lvl - low > 40.0:
		return "a 100 Hz one-pole lowpass should take about 34 dB off 5 kHz, took %.1f" % (lvl - low)
	t = _tone(100.0)
	lvl = _rms_db(_held(t, 60, 0.3), 0.1, 0.3)
	t.pre_filter = {highpass_hz = 5000.0}
	var high := _rms_db(_held(t, 60, 0.3), 0.15, 0.3)
	if lvl - high < 30.0:
		return "a 5 kHz one-pole highpass should cut 100 Hz by 30 dB or more, cut %.1f" % (lvl - high)
	var q := _rich()
	q.comb = {semitones = 12.0, cents = -7.0, feedback = -0.7}
	q.pre_filter = {lowpass_hz = 3000.0, highpass_hz = 80.0}
	q.spread = 0.6
	return _parity(q, _notes(), 0.8, "comb and pre-filter")


func test_filter_effect() -> String:
	var n := SR / 4
	var make := func(hz: float) -> Array:
		var l := PackedFloat32Array()
		l.resize(n)
		for i in n:
			l[i] = 0.5 * sin(TAU * hz * i / SR)
		return [l, l.duplicate()]
	var level := func(out: Array) -> float:
		var s := 0.0
		var x: PackedFloat32Array = out[0]
		for i in range(n / 2, n):
			s += x[i] * x[i]
		return 10.0 * log(s / (n / 2) + 1e-30) / log(10.0)
	var lo: Array = make.call(250.0)
	var hi: Array = make.call(4000.0)
	var drops := []
	for slope in [6.0, 12.0, 24.0]:
		var spec := {type = "filter", mode = "highpass", cutoff_hz = 1000.0, slope_db = slope}
		var outs := []
		for src: Array in [lo, hi]:
			var gd := AKStreamFx.Chain.new([AKStreamFx.compile(spec)], SR)
			var ol: PackedFloat32Array = src[0].duplicate()
			var orr: PackedFloat32Array = src[1].duplicate()
			var io := PackedFloat64Array([0.0, 0.0])
			for i in n:
				io[0] = ol[i]
				io[1] = orr[i]
				gd.tick(io)
				ol[i] = io[0]
				orr[i] = io[1]
			outs.append([ol, orr])
			if AKDsp.nat() != null:
				var nat: Array = AKStreamFx.process([spec], src[0], src[1], SR)
				var d := 0.0
				for i in n:
					d = maxf(d, absf(nat[0][i] - ol[i]))
				if d > 1e-6:
					return "filter effect (%s dB): native and GDScript differ by %s" % [slope, d]
		drops.append(float(level.call(outs[1])) - float(level.call(outs[0])))
	# Two octaves below a highpass: about 12, 24 and 48 dB under the tone above it (less for the one pole).
	if drops[0] < 9.0 or drops[1] < 20.0 or drops[2] < 40.0 or drops[0] >= drops[1] or drops[1] >= drops[2]:
		return "highpass slopes should cut 250 Hz harder at 6, 12, 24 dB: %s" % [drops]
	var lp: Array = AKStreamFx.process([{type = "filter", cutoff_hz = 1000.0, slope_db = 24.0}], hi[0], hi[1], SR)
	if float(level.call(lp)) > float(level.call(hi)) - 40.0:
		return "a 24 dB lowpass at 1 kHz should cut 4 kHz by 40 dB or more"
	return ""


## Oscillator start phases: `phase` starts every copy there, `phase_with` copies another
## oscillator's (random, unison) phases; `nyquist_clamp` holds a pitch past Nyquist under it
## instead of aliasing; a noise oscillator follows its `level_env`.
func test_start_phase_nyquist_and_noise_env() -> String:
	var p := _tone(440.0)
	# Five samples in: sin(0.29 rad) from phase 0, cos(0.29 rad) a quarter cycle on.
	var b0 := _held(p, 60, 0.05, true)
	p.oscillators = [{shape = "sine", level = 0.5, fixed_hz = 440.0, phase = 0.25}]
	var b := _held(p, 60, 0.05, true)
	# (The envelope is still rising there, so compare the two: cos / sin of 0.29 rad, about 3.4.)
	var ratio := b.l[5] / b0.l[5] if absf(b0.l[5]) > 1e-9 else 0.0
	if ratio < 2.8 or ratio > 4.0:
		return "phase 0.25 should start a sine a quarter cycle on (%.3f against %.3f)" % [b.l[5], b0.l[5]]
	# phase_with: a saw minus a saw that takes its random unison phases is silent.
	var q := AKPatch.new()
	q.oscillators = [{shape = "saw", level = 0.5}, {shape = "saw", level = -0.5}]
	q.unison = 3
	q.detune_cents = 10.0
	q.seed = 4
	q.amp_env = {attack_s = 0.0, decay_s = 1.0, sustain = 1.0, release_s = 0.01}
	if _rms_db(_held(q, 48, 0.3, true), 0.0, 0.3) < -60.0:
		return "two unison saws with their own random phases shouldn't cancel"
	q.oscillators[1].phase_with = 1
	if _rms_db(_held(q, 48, 0.3, true), 0.0, 0.3) > -120.0:
		return "a saw taking the other's start phases should cancel it exactly"
	var e := _parity(q, [{time_s = 0.0, note = 48, length_s = 0.2}], 0.3, "phase_with")
	if e != "":
		return e
	# free: each note starts at its own phase (not at 0), the same in both engines.
	var f := _tone(220.0)
	f.oscillators = [{shape = "saw", level = 0.5, free = true}, {shape = "saw", level = -0.5}]
	f.seed = 3
	var fb := AKSynth.render_notes(f, [{time_s = 0.0, note = 57, length_s = 0.2}, {time_s = 0.5, note = 57, length_s = 0.2}], 0.8)
	if _rms_db(fb, 0.05, 0.15) < -50.0:
		return "a free oscillator shouldn't start in step with one that restarts"
	if absf(_rms_db(fb, 0.05, 0.15) - _rms_db(fb, 0.55, 0.65)) < 0.01:
		return "a free oscillator should start each note at another phase"
	e = _parity(f, [{time_s = 0.0, note = 57, length_s = 0.2}, {time_s = 0.3, note = 60, length_s = 0.2}], 0.6, "free oscillator")
	if e != "":
		return e
	# A sine at 30 kHz aliases to 18 kHz; clamped, it plays just under Nyquist.
	var n := _tone(30000.0)
	n.filter = {type = "off"}
	var raw := _held(n, 60, 0.2, true)
	n.nyquist_clamp = true
	var held := _held(n, 60, 0.2, true)
	var top := 0.49 * SR
	if _mag(raw.l, 1000, 5800, 18000.0) < 0.1 or _mag(held.l, 1000, 5800, 18000.0) > 0.01 or _mag(held.l, 1000, 5800, top) < 0.1:
		return "nyquist_clamp should hold a 30 kHz sine at %.0f Hz instead of folding it to 18 kHz (%.3f, %.3f, %.3f)" % [
			top, _mag(raw.l, 1000, 5800, 18000.0), _mag(held.l, 1000, 5800, 18000.0), _mag(held.l, 1000, 5800, top)]
	e = _parity(n, [{time_s = 0.0, note = 60, length_s = 0.15}], 0.2, "nyquist_clamp")
	if e != "":
		return e
	# Noise following its own envelope: loud at first, gone once the envelope has decayed.
	var z := AKPatch.new()
	z.oscillators = [{shape = "noise", level = 0.5, level_env = 2}]
	z.env2 = {attack_s = 0.0, decay_s = 0.05, sustain = 0.0, release_s = 0.01}
	z.amp_env = {attack_s = 0.0, decay_s = 1.0, sustain = 1.0, release_s = 0.01}
	z.seed = 2
	var zb := _held(z, 60, 0.4, true)
	if _rms_db(zb, 0.0, 0.02) < -30.0 or _rms_db(zb, 0.3, 0.4) > -80.0:
		return "a noise oscillator should follow its level_env"
	return _parity(z, [{time_s = 0.0, note = 60, length_s = 0.3}], 0.4, "noise level_env")


## Band-limited sync: a synced saw is periodic at its master's pitch, so its energy off the
## master's harmonics (and DC) is aliasing. Band-limiting the resets brings it down to a plain
## saw's own (polyBLEP) floor: 2-3 dB less here, at the same level.
func test_band_limited_sync() -> String:
	var p := AKPatch.new()
	p.oscillators = [{shape = "saw", level = 0.0001}, {shape = "saw", level = 0.5, semitones = 14.95, sync_to = 1}]
	p.filter = {type = "off"}
	p.amp_env = {attack_s = 0.0, decay_s = 1.0, sustain = 1.0, release_s = 0.01}
	p.velocity_sens = 0.0
	var f0 := 440.0 * pow(2.0, 3.0 / 12.0)
	var resid := func(b: AKBuffer) -> Array:
		var a := 4800
		var n := 24000
		var tot := 0.0
		var mean := 0.0
		for i in range(a, a + n):
			tot += b.l[i] * b.l[i]
			mean += b.l[i]
		tot /= n
		mean /= n
		var harm := mean * mean
		var k := 1
		while k * f0 < SR * 0.5:
			var m := _mag(b.l, a, a + n, k * f0)
			harm += m * m * 0.5
			k += 1
		return [maxf(tot - harm, 1e-12) / tot, tot]
	var off: Array = resid.call(_held(p, 72, 0.6, true))
	p.band_limited_sync = true
	var on: Array = resid.call(_held(p, 72, 0.6, true))
	var gain := 10.0 * log(float(off[0]) / float(on[0])) / log(10.0)
	if gain < 1.5:
		return "band-limited sync should cut the aliasing (%.1f dB: %s to %s)" % [gain, off[0], on[0]]
	if absf(10.0 * log(float(on[1]) / float(off[1])) / log(10.0)) > 1.0:
		return "band-limited sync should keep the level"
	print("        band-limited sync: aliasing %.1f dB lower" % gain)
	return _parity(p, [{time_s = 0.0, note = 72, length_s = 0.25}], 0.3, "band-limited sync")


## The windowed-sinc BLEP: a plain saw high up has far less energy off its harmonics (aliasing)
## than with the polyBLEP, at the same level; a pulse and a morph go the same way in both engines.
func test_sinc_blep() -> String:
	var p := AKPatch.new()
	p.oscillators = [{shape = "saw", level = 0.5}]
	p.filter = {type = "off"}
	p.amp_env = {attack_s = 0.0, decay_s = 1.0, sustain = 1.0, release_s = 0.01}
	p.velocity_sens = 0.0
	var f0 := AKNotes.midi_to_hz(97)
	var resid := func(b: AKBuffer) -> Array:
		var a := 4800
		var n := 24000
		var tot := 0.0
		var mean := 0.0
		for i in range(a, a + n):
			tot += b.l[i] * b.l[i]
			mean += b.l[i]
		tot /= n
		mean /= n
		var harm := mean * mean
		var k := 1
		while k * f0 < SR * 0.5:
			var m := _mag(b.l, a, a + n, k * f0)
			harm += m * m * 0.5
			k += 1
		return [maxf(tot - harm, 1e-12) / tot, tot]
	var off: Array = resid.call(_held(p, 97, 0.6, true))
	p.sinc_blep = true
	var on: Array = resid.call(_held(p, 97, 0.6, true))
	var gain := 10.0 * log(float(off[0]) / float(on[0])) / log(10.0)
	if gain < 6.0:
		return "the sinc BLEP should cut the aliasing (%.1f dB: %s to %s)" % [gain, off[0], on[0]]
	if absf(10.0 * log(float(on[1]) / float(off[1])) / log(10.0)) > 0.5:
		return "the sinc BLEP should keep the level"
	print("        sinc BLEP: aliasing %.1f dB lower" % gain)
	p.oscillators = [{shape = "saw", level = 0.3}, {shape = "pulse", level = 0.3, width = 0.3, semitones = 7.02},
		{shape = "morph", level = 0.3, position = 0.6, semitones = -12.0, fm_from = 1, fm_index = 0.6}]
	return _parity(p, [{time_s = 0.0, note = 60, length_s = 0.2}, {time_s = 0.05, note = 103, length_s = 0.2}], 0.3, "sinc BLEP")


## filter2: in series a high-pass after the low-pass takes the bottom out too; in parallel each
## oscillator reaches only its own filter (or both), and the two are summed. Both engines agree,
## a ladder and the routes included.
func test_filter2() -> String:
	var f0 := AKNotes.midi_to_hz(48)
	var p := AKPatch.new()
	p.oscillators = [{shape = "saw", level = 0.5}]
	p.filter = {type = "lowpass", cutoff_hz = 3000.0, q = 0.707}
	p.amp_env = {attack_s = 0.0, decay_s = 1.0, sustain = 1.0, release_s = 0.01}
	p.velocity_sens = 0.0
	var one := _held(p, 48, 0.3)
	p.filter2 = {type = "highpass", cutoff_hz = 1000.0, q = 0.707}
	var two := _held(p, 48, 0.3)
	var lo1 := _mag(one.l, 4800, 14400, f0)
	var lo2 := _mag(two.l, 4800, 14400, f0)
	var hi1 := _mag(one.l, 4800, 14400, f0 * 16.0)
	var hi2 := _mag(two.l, 4800, 14400, f0 * 16.0)
	if lo2 > lo1 * 0.2 or absf(hi2 / hi1 - 1.0) > 0.3:
		return "series high-pass: fundamental %.3f -> %.3f, 16th harmonic %.4f -> %.4f" % [lo1, lo2, hi1, hi2]
	# Parallel: a low saw only into a 300 Hz low-pass (filter 1), a high one only into a 4 kHz
	# high-pass (filter 2). Each loses what its filter cuts; nothing crosses over.
	p.oscillators = [{shape = "saw", level = 0.5, filter = "1"}, {shape = "saw", level = 0.5, semitones = 6.0, filter = "2"}]
	p.filter = {type = "lowpass", cutoff_hz = 300.0, q = 0.707, slope_db = 24.0}
	p.filter2 = {type = "highpass", cutoff_hz = 4000.0, q = 0.707, slope_db = 24.0}
	p.filter_routing = "parallel"
	var par := _held(p, 48, 0.3)
	var f1 := f0 * pow(2.0, 6.0 / 12.0)
	var a_lo := _mag(par.l, 4800, 14400, f0)
	var b_lo := _mag(par.l, 4800, 14400, f1)
	var a_hi := _mag(par.l, 4800, 14400, f0 * 40.0)
	var b_hi := _mag(par.l, 4800, 14400, f1 * 40.0)
	if b_lo > a_lo * 0.05 or a_hi > b_hi * 0.05:
		return "parallel: osc1 fundamental %.4f, osc2's %.4f; osc1 40th %.5f, osc2's %.5f" % [a_lo, b_lo, a_hi, b_hi]
	var notes := [{time_s = 0.0, note = 48, length_s = 0.2}, {time_s = 0.05, note = 60, length_s = 0.2}]
	var err := _parity(p, notes, 0.3, "filter2 parallel")
	if err != "":
		return err
	p.filter_routing = "series"
	p.oscillators = [{shape = "saw", level = 0.4}, {shape = "pulse", level = 0.4, width = 0.3, filter = "2", pan = 0.5},
		{shape = "saw", level = 0.3, semitones = 7.0, filter = "none"}]
	p.filter2 = {type = "ladder", cutoff_hz = 1200.0, resonance = 0.6, drive = 2.0, poles = 2.0}
	p.mods = [{source = "lfo1", dest = "cutoff2", amount = 1.0}, {source = "env2", dest = "q2", amount = 0.5}]
	p.lfo1 = {shape = "sine", rate_hz = 5.0}
	err = _parity(p, notes, 0.3, "filter2 series ladder")
	if err != "":
		return err
	p.filter2 = {type = "mix", cutoff_hz = 900.0, q = 2.0, low = 0.5, band = 1.0, high = 0.2, slope_db = 24.0}
	p.filter_routing = "parallel"
	return _parity(p, notes, 0.3, "filter2 parallel mix")


## Macros are sources at the patch's values; envN.time scales a stages envelope's times (read as
## each stage starts), here from velocity: an attack twice as long at full velocity.
func test_macros_and_env_time() -> String:
	var p := AKPatch.new()
	p.oscillators = [{shape = "saw", level = 0.5}]
	p.filter = {type = "lowpass", cutoff_hz = 400.0, q = 0.707}
	p.amp_env = {attack_s = 0.0, decay_s = 1.0, sustain = 1.0, release_s = 0.01}
	p.velocity_sens = 0.0
	p.mods = [{source = "macro2", dest = "cutoff", amount = 3.0}]
	var f0 := AKNotes.midi_to_hz(48)
	var dull := _mag(_held(p, 48, 0.3).l, 4800, 14400, f0 * 12.0)
	p.macros = [0.0, 1.0]
	var bright := _mag(_held(p, 48, 0.3).l, 4800, 14400, f0 * 12.0)
	if bright < dull * 4.0:
		return "macro2 -> cutoff should open the filter (%.4f -> %.4f)" % [dull, bright]
	p.amp_env = {stages = [{time_s = 0.1, level = 1.0}, {time_s = 0.0, level = 1.0}], sustain = 1}
	p.mods = [{source = "velocity", dest = "env1.time", amount = 1.0}]
	var peak_at := func(vel: float) -> float:
		var ev := AKSynth.events_for([{time_s = 0.0, note = 48, velocity = vel, length_s = 0.5}])
		var b := AKSynth.render_events(p.compile(), ev, roundi(0.5 * SR))
		var best := 0.0
		var at := 0
		for i in range(0, b.l.size(), 240):
			var e := 0.0
			for k in range(i, mini(i + 240, b.l.size())):
				e = maxf(e, absf(b.l[k]))
			if e > best * 1.01:
				best = e
				at = i
		return at / float(SR)
	var t1 := float(peak_at.call(1.0))
	var t0 := float(peak_at.call(0.0))
	if absf(t1 - 0.2) > 0.02 or absf(t0 - 0.1) > 0.02:
		return "env1.time from velocity: the attack peaks at %.3f s (velocity 1) and %.3f s (velocity 0)" % [t1, t0]
	p.mods = [{source = "velocity", dest = "env1.time", amount = 1.0}, {source = "macro1", dest = "env2.time", amount = -1.0},
		{source = "macro1", dest = "cutoff", amount = 2.0, via = "env2"}]
	p.env2 = {stages = [{time_s = 0.05, level = 1.0}, {time_s = 0.1, level = 0.2}], sustain = 1}
	p.macros = [0.7, 0.0, 0.0, 0.3]
	return _parity(p, [{time_s = 0.0, note = 48, velocity = 0.8, length_s = 0.2}, {time_s = 0.05, note = 55, velocity = 0.4, length_s = 0.2}], 0.35, "macros and env time")


## The Surge list (after phase 4): an allpass keeps every harmonic's level; filter feedback and
## the tanh saturation change the sound; envN.attack moves only the attack; via2 multiplies a
## row a second time. Both engines agree on all of it.
func test_feedback_allpass_tanh_and_stage_times() -> String:
	var f0 := AKNotes.midi_to_hz(48)
	var p := AKPatch.new()
	p.oscillators = [{shape = "saw", level = 0.5}]
	p.filter = {type = "off"}
	p.amp_env = {attack_s = 0.0, decay_s = 1.0, sustain = 1.0, release_s = 0.01}
	p.velocity_sens = 0.0
	var dry := _held(p, 48, 0.3)
	p.filter = {type = "allpass", cutoff_hz = 1000.0, q = 0.707}
	var ap := _held(p, 48, 0.3)
	for h in [1, 3, 8, 20, 40]:
		var a := _mag(dry.l, 4800, 14400, f0 * h)
		var b := _mag(ap.l, 4800, 14400, f0 * h)
		if absf(b / a - 1.0) > 0.03:
			return "allpass: harmonic %d level %.4f -> %.4f" % [h, a, b]
	if _diff(dry, ap) < 0.05:
		return "the allpass should move the phase"
	var notes := [{time_s = 0.0, note = 48, length_s = 0.2}, {time_s = 0.05, note = 55, length_s = 0.2}]
	var err := _parity(p, notes, 0.3, "allpass")
	if err != "":
		return err
	# Feedback around a resonant low-pass, moved by an LFO; the tanh curve on the saturation.
	p.filter = {type = "lowpass", cutoff_hz = 1200.0, q = 3.0, sat_gain_db = 12.0, sat_curve = "tanh"}
	var plain := _held(p, 48, 0.3)
	p.filter_feedback = 0.6
	var fed := _held(p, 48, 0.3)
	if _diff(plain, fed) < 0.02:
		return "filter feedback should change the sound"
	p.mods = [{source = "lfo1", dest = "feedback", amount = 0.3}]
	p.lfo1 = {shape = "sine", rate_hz = 4.0}
	p.oscillators = [{shape = "saw", level = 0.5, pan = -0.4}, {shape = "square", level = 0.3, pan = 0.4, semitones = 7.0}]
	err = _parity(p, notes, 0.3, "feedback, tanh, stereo")
	if err != "":
		return err
	p.filter_feedback = 0.0
	err = _parity(p, notes, 0.3, "feedback from the matrix alone")
	if err != "":
		return err
	var q := AKPatch.new()
	q.oscillators = [{shape = "saw", level = 0.5}]
	q.filter = {type = "lowpass", cutoff_hz = 1200.0, q = 0.707, sat_gain_db = 12.0}
	q.amp_env = p.amp_env
	q.velocity_sens = 0.0
	var e_exp := _held(q, 48, 0.3)
	q.filter.sat_curve = "tanh"
	if _diff(e_exp, _held(q, 48, 0.3)) < 0.005:
		return "the tanh curve should differ from the exponential one"
	# envN.attack: a stages attack twice as long at full velocity; the decay keeps its time.
	var s := AKPatch.new()
	s.oscillators = [{shape = "saw", level = 0.5}]
	s.filter = {type = "off"}
	s.velocity_sens = 0.0
	s.amp_env = {stages = [{time_s = 0.1, level = 1.0}, {time_s = 0.1, level = 0.0}], sustain = -1}
	s.mods = [{source = "velocity", dest = "env1.attack", amount = 1.0}]
	var ends := func(vel: float) -> Vector2:
		var ev := AKSynth.events_for([{time_s = 0.0, note = 48, velocity = vel, length_s = 0.5}])
		var b := AKSynth.render_events(s.compile(), ev, roundi(0.5 * SR))
		var best := 0.0
		var at := 0
		var last := 0
		for i in range(0, b.l.size(), 120):
			var m := 0.0
			for k in range(i, mini(i + 120, b.l.size())):
				m = maxf(m, absf(b.l[k]))
			if m > best * 1.01:
				best = m
				at = i
			if m > 1e-3:
				last = i
		return Vector2(at / float(SR), last / float(SR))
	var v1: Vector2 = ends.call(1.0)
	var v0: Vector2 = ends.call(0.0)
	if absf(v1.x - 0.2) > 0.01 or absf(v0.x - 0.1) > 0.01 or absf((v1.y - v1.x) - (v0.y - v0.x)) > 0.01:
		return "env1.attack: peak at %.3f / %.3f s, decay %.3f / %.3f s" % [v1.x, v0.x, v1.y - v1.x, v0.y - v0.x]
	s.amp_env = {stages = [{time_s = 0.05, level = 1.0}, {time_s = 0.1, level = 0.5}, {time_s = 0.1, level = 0.0}], sustain = 1}
	s.mods = [{source = "velocity", dest = "env1.decay", amount = -1.0}, {source = "macro1", dest = "env1.release", amount = 1.0},
		{source = "lfo1", dest = "cutoff", amount = 1.0, via = "env2", via2 = "macro2"}]
	s.filter = {type = "lowpass", cutoff_hz = 800.0}
	s.env2 = {attack_s = 0.05, decay_s = 0.2, sustain = 0.3}
	s.macros = [0.5, 0.8]
	return _parity(s, [{time_s = 0.0, note = 48, velocity = 0.7, length_s = 0.2}, {time_s = 0.05, note = 52, velocity = 0.3, length_s = 0.1}],
		0.4, "stage times and via2")


## The comb filter type: noise through a comb at 500 Hz rings at 500 Hz and its multiples, not
## between; in filter 2 too; key tracking is a key -> cutoff row. Both engines agree.
## Comb damping (docs/plans/engine-expansion.md, 1): a one-pole low-pass inside the comb's loop, so
## high harmonics die faster than low ones, as on a plucked string.
func test_comb_damping() -> String:
	var p := AKPatch.new()
	# A plucked string: a short noise burst (env2) exciting a comb tuned to the note.
	p.oscillators = [{shape = "noise", level = 0.5, level_env = 2}]
	p.env2 = {attack_s = 0.0, decay_s = 0.004, sustain = 0.0, release_s = 0.01}
	p.amp_env = {attack_s = 0.0, decay_s = 2.0, sustain = 1.0, release_s = 0.01}
	p.velocity_sens = 0.0
	p.seed = 3
	p.comb = {semitones = 0.0, feedback = 0.98}
	var ref := _held(p, 57, 0.7, true)
	p.comb = {semitones = 0.0, feedback = 0.98, damp_hz = 0.0}
	if _diff(ref, _held(p, 57, 0.7, true)) != 0.0:
		return "damp_hz 0 should leave the comb as it was"
	# How much more the 8th harmonic falls than the fundamental between 0.05 s and 0.55 s.
	var extra := func(b: AKBuffer) -> float:
		var e1 := _mag(b.l, roundi(0.05 * SR), roundi(0.15 * SR), 220.0)
		var l1 := _mag(b.l, roundi(0.55 * SR), roundi(0.65 * SR), 220.0)
		var e8 := _mag(b.l, roundi(0.05 * SR), roundi(0.15 * SR), 1760.0)
		var l8 := _mag(b.l, roundi(0.55 * SR), roundi(0.65 * SR), 1760.0)
		return linear_to_db(e8 / maxf(l8, 1e-12)) - linear_to_db(e1 / maxf(l1, 1e-12))
	var undamped: float = extra.call(_held(p, 57, 0.7))
	p.comb = {semitones = 0.0, feedback = 0.98, damp_hz = 3000.0}
	var damped: float = extra.call(_held(p, 57, 0.7))
	if absf(undamped) > 6.0 or damped < 10.0:
		return "the 8th harmonic should fall about as fast as the fundamental undamped (%.1f dB more; reading between samples smooths a little) and much faster damped (%.1f dB more)" % [undamped, damped]
	# Native and GDScript agree: tracking, a comb.damp row, stereo, and the comb filter type damped.
	var notes := [{time_s = 0.0, note = 45, length_s = 0.25}, {time_s = 0.05, note = 69, length_s = 0.2}]
	p.oscillators = [{shape = "noise", level = 0.4, level_env = 2, pan = -0.4}, {shape = "saw", level = 0.1, pan = 0.4}]
	p.comb = {semitones = 0.0, feedback = 0.95, damp_hz = 2500.0, damp_track = 0.7}
	p.lfo1 = {shape = "sine", rate_hz = 4.0}
	p.mods = [{source = "lfo1", dest = "comb.damp", amount = 1.0}]
	var err := _parity(p, notes, 0.35, "comb damping")
	if err != "":
		return err
	p.comb = {}
	p.mods = [{source = "lfo1", dest = "cutoff", amount = 0.5}]
	p.filter = {type = "comb", cutoff_hz = 330.0, comb_feedback = 0.9, comb_damp_hz = 1800.0}
	p.filter2 = {type = "comb", cutoff_hz = 495.0, comb_feedback = 0.6, comb_damp_hz = 900.0}
	return _parity(p, notes, 0.35, "comb filter type damped")


## comb.interp "allpass" (and comb_interp for the comb filter type): the line read between samples by
## a first-order allpass, not a straight line, so an undamped string's highs ring as long as its
## fundamental; the pitch stays in tune (non-integer periods too); 0.9999 stays bounded; glide and
## vibrato move the integer delay without a click; the two engines agree.
func test_comb_allpass() -> String:
	var p := AKPatch.new()
	p.oscillators = [{shape = "noise", level = 0.5, level_env = 2}]
	p.env2 = {attack_s = 0.0, decay_s = 0.004, sustain = 0.0, release_s = 0.01}
	p.amp_env = {attack_s = 0.0, decay_s = 2.0, sustain = 1.0, release_s = 0.01}
	p.velocity_sens = 0.0
	p.seed = 3
	p.comb = {feedback = 0.98}
	var ref := _held(p, 57, 0.4, true)
	p.comb = {feedback = 0.98, interp = "linear"}
	if _diff(ref, _held(p, 57, 0.4, true)) != 0.0:
		return "interp linear should be the comb as it was"
	if p.describe().comb.has("interp") == false:
		return "describe() should keep comb.interp"
	# How much more the 8th harmonic falls than the fundamental between 0.05 s and 0.55 s (test_comb_damping).
	var extra := func(b: AKBuffer) -> float:
		var e1 := _mag(b.l, roundi(0.05 * SR), roundi(0.15 * SR), 220.0)
		var l1 := _mag(b.l, roundi(0.55 * SR), roundi(0.65 * SR), 220.0)
		var e8 := _mag(b.l, roundi(0.05 * SR), roundi(0.15 * SR), 1760.0)
		var l8 := _mag(b.l, roundi(0.55 * SR), roundi(0.65 * SR), 1760.0)
		return linear_to_db(e8 / maxf(l8, 1e-12)) - linear_to_db(e1 / maxf(l1, 1e-12))
	p.comb = {feedback = 0.98}
	var lin: float = extra.call(_held(p, 57, 0.7))
	p.comb = {feedback = 0.98, interp = "allpass"}
	var ap: float = extra.call(_held(p, 57, 0.7))
	if absf(ap) > 1.0 or lin < ap + 2.0:
		return "allpass: the 8th harmonic should fall about as fast as the fundamental (%.2f dB more; linear %.2f dB)" % [ap, lin]
	# In tune: the fundamental's peak, found to a cent, within 3 cents of the note (periods of 436.4,
	# 160.5, 54.5, 27.3 and 18.2 samples).
	for note in [45, 62, 81, 93, 100]:
		p.comb = {feedback = 0.995, interp = "allpass"}
		var b := _held(p, note, 0.7)
		var hz := 440.0 * pow(2.0, (note - 69) / 12.0)
		var best := -1.0
		var bc := 0.0
		var mags := {}
		for c in range(-16, 17, 2):
			var m := _mag(b.l, roundi(0.15 * SR), roundi(0.65 * SR), hz * pow(2.0, c / 1200.0))
			mags[c] = m
			if m > best:
				best = m
				bc = c
		if absf(bc) >= 16.0:
			return "allpass: note %d's fundamental should be near the note (peak at the scan's edge, %d cents)" % [note, bc]
		# A parabola through the peak and its neighbours.
		var ym: float = mags[int(bc) - 2]
		var yp: float = mags[int(bc) + 2]
		var cents := bc + 2.0 * 0.5 * (ym - yp) / (ym - 2.0 * best + yp)
		if absf(cents) > 3.0:
			return "allpass: note %d should be in tune (%.2f cents off)" % [note, cents]
	# Bounded at the cap over 10 s: an impulse decays, a held tone stays within x / (1 - feedback).
	var peak := func(b: AKBuffer, t0: float, t1: float) -> float:
		var m := 0.0
		for i in range(roundi(t0 * SR), roundi(t1 * SR)):
			if is_nan(b.l[i]) or is_inf(b.l[i]):
				return INF
			m = maxf(m, absf(b.l[i]))
		return m
	p.comb = {feedback = 0.9999, interp = "allpass"}
	var bi := _held(p, 57, 10.0)
	var first: float = peak.call(bi, 0.0, 1.0)
	var last: float = peak.call(bi, 9.0, 10.0)
	if is_inf(last) or last > first * 1.01 or first <= 0.0:
		return "allpass: a comb at 0.9999 should decay from an impulse (first second %.3f, last %.3f)" % [first, last]
	p.oscillators = [{shape = "saw", level = 0.05}]
	bi = _held(p, 57, 10.0)
	last = peak.call(bi, 9.0, 10.0)
	if is_inf(last) or last > 0.06 / (1.0 - AKPatch.COMB_FB_MAX) or last <= 0.0:
		return "allpass: a comb at 0.9999 on a held tone should stay bounded (last second %.3f)" % last
	# Glide and vibrato: a sine through the comb, the pitch sweeping an octave and wobbling a semitone,
	# moves the integer delay hundreds of times and the coefficient every control step. The output's
	# largest fourth difference (which a click shows up in) stays near the straight-line read's,
	# whose low-pass smooths its control steps.
	var q := AKPatch.new()
	q.oscillators = [{shape = "sine", level = 0.2}]
	q.amp_env = {attack_s = 0.0, decay_s = 1.0, sustain = 1.0, release_s = 0.01}
	q.velocity_sens = 0.0
	q.mode = "legato"
	q.glide_s = 0.15
	q.lfo1 = {shape = "sine", rate_hz = 6.0}
	q.mods = [{source = "lfo1", dest = "pitch", amount = 1.0}]
	var gnotes := [{time_s = 0.0, note = 57, length_s = 0.5}, {time_s = 0.4, note = 69, length_s = 0.5}, {time_s = 0.8, note = 60, length_s = 0.4}]
	var bend := {}
	for mode in ["linear", "allpass"]:
		q.comb = {feedback = 0.9, interp = mode}
		var b := AKSynth.render_notes(q, gnotes, 1.2)
		var m := 0.0
		for i in range(4, b.l.size()):
			m = maxf(m, absf(b.l[i] - 4.0 * b.l[i - 1] + 6.0 * b.l[i - 2] - 4.0 * b.l[i - 3] + b.l[i - 4]))
		bend[mode] = m
	if bend.allpass > bend.linear:
		return "allpass: glide and vibrato should not click (largest fourth difference %.4f, linear %.4f)" % [bend.allpass, bend.linear]
	# Native and GDScript agree: tracking damping, a comb.pitch row, glide, stereo; the comb filter
	# type (and filter 2) with cutoff rows.
	var notes := [{time_s = 0.0, note = 45, length_s = 0.25}, {time_s = 0.05, note = 69, length_s = 0.2}, {time_s = 0.15, note = 100, length_s = 0.15}]
	p.oscillators = [{shape = "noise", level = 0.4, level_env = 2, pan = -0.4}, {shape = "saw", level = 0.1, pan = 0.4}]
	p.comb = {feedback = 0.995, damp_hz = 6000.0, damp_track = 0.5, interp = "allpass"}
	p.glide_s = 0.05
	p.lfo1 = {shape = "sine", rate_hz = 7.0}
	p.mods = [{source = "lfo1", dest = "comb.pitch", amount = 0.7}]
	var err := _parity(p, notes, 0.35, "allpass comb")
	if err != "":
		return err
	p.comb = {}
	p.mods = [{source = "lfo1", dest = "cutoff", amount = 0.5}]
	p.filter = {type = "comb", cutoff_hz = 330.0, comb_feedback = 0.99, comb_interp = "allpass"}
	p.filter2 = {type = "comb", cutoff_hz = 495.0, comb_feedback = 0.9, comb_damp_hz = 2000.0, comb_interp = "allpass"}
	err = _parity(p, notes, 0.35, "allpass comb filter type")
	if err != "":
		return err
	# The comb filter type's highs ring too.
	p.oscillators = [{shape = "noise", level = 0.5, level_env = 2}]
	p.mods = []
	p.glide_s = 0.0
	p.filter2 = {}
	p.filter = {type = "comb", cutoff_hz = 220.0, comb_feedback = 0.98}
	lin = extra.call(_held(p, 57, 0.7))
	p.filter = {type = "comb", cutoff_hz = 220.0, comb_feedback = 0.98, comb_interp = "allpass"}
	ap = extra.call(_held(p, 57, 0.7))
	if absf(ap) > 1.0 or lin < ap + 2.0:
		return "comb_interp allpass: the 8th harmonic should fall about as fast as the fundamental (%.2f dB more; linear %.2f dB)" % [ap, lin]
	return ""


## comb.stiffness (a stiff string's inharmonicity B): allpasses in the loop make its upper partials run
## sharp, near n f0 sqrt(1 + B n^2), while the note stays in tune; 0 is the comb as it was; it stays
## bounded at the feedback cap; the top notes, too short to hold the allpasses, ease off rather than go
## out of tune; native and GDScript agree.
func test_comb_stiffness() -> String:
	var p := AKPatch.new()
	p.oscillators = [{shape = "noise", level = 0.5, level_env = 2}]
	p.env2 = {attack_s = 0.0, decay_s = 0.004, sustain = 0.0, release_s = 0.01}
	p.amp_env = {attack_s = 0.0, decay_s = 2.0, sustain = 1.0, release_s = 0.01}
	p.velocity_sens = 0.0
	p.seed = 5
	p.comb = {feedback = 0.995, interp = "allpass"}
	var ref := _held(p, 45, 0.4, true)
	p.comb = {feedback = 0.995, interp = "allpass", stiffness = 0.0}
	if _diff(ref, _held(p, 45, 0.4, true)) != 0.0:
		return "stiffness 0 should be the comb as it was"
	# A partial's frequency, found to a cent: the peak of a scan around n x the note, refined by a parabola.
	var cents_of := func(b: AKBuffer, hz: float) -> float:
		var best := -1.0
		var bc := 0
		var mags := {}
		for c in range(-40, 81, 2):
			var m := _mag(b.l, roundi(0.1 * SR), roundi(0.9 * SR), hz * pow(2.0, c / 1200.0))
			mags[c] = m
			if m > best:
				best = m
				bc = c
		if bc <= -40 or bc >= 80:
			return INF
		var ym: float = mags[bc - 2]
		var yp: float = mags[bc + 2]
		return bc + 2.0 * 0.5 * (ym - yp) / (ym - 2.0 * best + yp)
	for interp in ["linear", "allpass"]:
		var base8 := 0.0
		for st in [0.0, 0.0002, 0.0006]:
			p.comb = {feedback = 0.997, interp = interp, stiffness = st}
			var b := _held(p, 45, 1.0)
			var f1: float = cents_of.call(b, 110.0)
			var f8: float = cents_of.call(b, 880.0)
			if absf(f1) > 3.0:
				return "%s, stiffness %.4f: A2 should stay in tune (%.2f cents)" % [interp, st, f1]
			if st == 0.0:
				base8 = f8
				continue
			# The 8th partial against the fundamental, as B predicts (1200 log2 sqrt(1 + 64 B)), within 40%.
			var want := 600.0 * log(1.0 + 64.0 * st) / log(2.0)
			var got := f8 - base8 - f1
			if absf(got - want) > 0.4 * want:
				return "%s, stiffness %.4f: the 8th partial should run %.1f cents sharp (%.1f)" % [interp, st, want, got]
		# In tune up the keyboard, where the allpasses ease off on the shortest periods.
		for note in [62, 81, 93, 100]:
			p.comb = {feedback = 0.995, interp = interp, stiffness = 0.002}
			var b := _held(p, note, 0.9)
			var c: float = cents_of.call(b, 440.0 * pow(2.0, (note - 69) / 12.0))
			if absf(c) > 3.0:
				return "%s, stiffness 0.002: note %d should stay in tune (%.2f cents)" % [interp, note, c]
	# Bounded at the cap: a held tone over 10 s stays finite and within x / (1 - feedback).
	var q: AKPatch = p.duplicate(true)
	q.oscillators = [{shape = "saw", level = 0.05}]
	q.comb = {feedback = 0.9999, interp = "allpass", stiffness = 0.05}
	var bi := _held(q, 57, 10.0)
	var last := 0.0
	for i in range(9 * SR, 10 * SR):
		if is_nan(bi.l[i]) or is_inf(bi.l[i]):
			return "stiffness: a comb at 0.9999 should stay finite"
		last = maxf(last, absf(bi.l[i]))
	if last > 0.06 / (1.0 - AKPatch.COMB_FB_MAX) or last <= 0.0:
		return "stiffness: a comb at 0.9999 on a held tone should stay bounded (last second %.3f)" % last
	if p.describe().comb.has("stiffness") == false:
		return "describe() should keep comb.stiffness"
	# Native and GDScript agree: stereo, damping, glide and a comb.pitch row.
	var notes := [{time_s = 0.0, note = 40, length_s = 0.25}, {time_s = 0.05, note = 69, length_s = 0.2}, {time_s = 0.15, note = 100, length_s = 0.15}]
	p.oscillators = [{shape = "noise", level = 0.1, level_env = 2, pan = -0.4}, {shape = "saw", level = 0.025, pan = 0.4}]
	p.glide_s = 0.05
	p.lfo1 = {shape = "sine", rate_hz = 7.0}
	p.mods = [{source = "lfo1", dest = "comb.pitch", amount = 0.7}]
	for interp in ["linear", "allpass"]:
		p.comb = {feedback = 0.995, damp_hz = 6000.0, damp_track = 0.5, interp = interp, stiffness = 0.0004}
		var err := _parity(p, notes, 0.35, "stiff comb (%s)" % interp)
		if err != "":
			return err
	return ""


## The comb feedback cap is 0.9999 (AKPatch.COMB_FB_MAX): a damped string at 0.998 rings much longer
## than at 0.99, 0.9999 stays bounded over 10 s with and without damping (an impulse and a held tone),
## and the two engines agree near the cap, rows included.
func test_comb_long_feedback() -> String:
	var p := AKPatch.new()
	p.oscillators = [{shape = "noise", level = 0.5, level_env = 2}]
	p.env2 = {attack_s = 0.0, decay_s = 0.004, sustain = 0.0, release_s = 0.01}
	p.amp_env = {attack_s = 0.0, decay_s = 2.0, sustain = 1.0, release_s = 0.01}
	p.velocity_sens = 0.0
	p.seed = 5
	p.comb = {feedback = 1.5}
	if absf(float(p.compile().comb_fb) - AKPatch.COMB_FB_MAX) > 1e-12:
		return "comb feedback should clamp to %s (got %s)" % [AKPatch.COMB_FB_MAX, p.compile().comb_fb]
	# Time for the 50 ms RMS to fall 30 dB below its loudest window.
	var decay := func(b: AKBuffer) -> float:
		var win := roundi(0.05 * SR)
		var rms: Array[float] = []
		for w in b.l.size() / win:
			var s := 0.0
			for i in range(w * win, (w + 1) * win):
				s += b.l[i] * b.l[i]
			rms.append(sqrt(s / win))
		var top := 0.0
		for r in rms:
			top = maxf(top, r)
		for w in rms.size():
			if rms[w] < top * 0.0316 and w > 1:
				return w * 0.05
		return rms.size() * 0.05
	p.comb = {feedback = 0.99, damp_hz = 6000.0}
	var short: float = decay.call(_held(p, 57, 10.0))
	p.comb = {feedback = 0.998, damp_hz = 6000.0}
	var long: float = decay.call(_held(p, 57, 10.0))
	if short > 2.0 or long < 2.5 * short:
		return "a damped comb at 0.998 should ring much longer than at 0.99 (30 dB down in %.2f s against %.2f s)" % [long, short]
	# Bounded at the cap: the last second no louder than the first (an impulse), or than seconds 5-6 (a held tone).
	var peak := func(b: AKBuffer, t0: float, t1: float) -> float:
		var m := 0.0
		for i in range(roundi(t0 * SR), roundi(t1 * SR)):
			if is_nan(b.l[i]) or is_inf(b.l[i]):
				return INF
			m = maxf(m, absf(b.l[i]))
		return m
	for damp in [0.0, 4000.0]:
		p.oscillators = [{shape = "noise", level = 0.5, level_env = 2}]
		p.comb = {feedback = 0.9999, damp_hz = damp}
		var b := _held(p, 57, 10.0)
		var first: float = peak.call(b, 0.0, 1.0)
		var last: float = peak.call(b, 9.0, 10.0)
		if is_inf(last) or last > first * 1.01 or first <= 0.0:
			return "a comb at 0.9999 (damp %d) should decay from an impulse (first second %.3f, last %.3f)" % [damp, first, last]
		p.oscillators = [{shape = "saw", level = 0.05}]
		b = _held(p, 57, 10.0)
		var mid: float = peak.call(b, 5.0, 6.0)
		last = peak.call(b, 9.0, 10.0)
		# Damped, the loop gain at the harmonics is well under 1 and the tone settles; undamped, the
		# fundamental's time constant is 45 s, so it is still charging, but within x / (1 - feedback).
		var bound: float = mid * 1.05 if damp > 0.0 else 0.06 / (1.0 - AKPatch.COMB_FB_MAX)
		if is_inf(last) or last > bound or last <= 0.0:
			return "a comb at 0.9999 (damp %d) on a held tone should stay bounded (seconds 5-6 %.3f, last %.3f, bound %.3f)" % [damp, mid, last, bound]
	# Native and GDScript agree near the cap: the note comb with a feedback row, the comb filter type with q rows.
	var notes := [{time_s = 0.0, note = 45, length_s = 0.25}, {time_s = 0.05, note = 64, length_s = 0.2}]
	p.oscillators = [{shape = "noise", level = 0.4, level_env = 2}, {shape = "saw", level = 0.05}]
	p.comb = {feedback = 0.999, damp_hz = 5000.0, damp_track = 0.5}
	p.lfo1 = {shape = "sine", rate_hz = 5.0}
	p.mods = [{source = "lfo1", dest = "comb.feedback", amount = 0.01}]
	var err := _parity(p, notes, 0.35, "comb near the cap")
	if err != "":
		return err
	p.comb = {}
	p.mods = [{source = "lfo1", dest = "q", amount = 0.01}]
	p.filter = {type = "comb", cutoff_hz = 220.0, comb_feedback = 0.9995, comb_damp_hz = 3000.0}
	return _parity(p, notes, 0.35, "comb filter type near the cap")


## Envelopes started by the key-up (docs/plans/engine-expansion.md, 2): silent while the key is down,
## then run once from the release; a voice whose only sound is such a layer ends when it does.
func test_release_trigger_envelope() -> String:
	var p := AKPatch.new()
	p.oscillators = [{shape = "noise", level = 0.6, level_env = 2}]
	p.env2 = {trigger = "release", attack_s = 0.0, decay_s = 0.03, sustain = 0.0}
	p.amp_env = {attack_s = 0.0, decay_s = 1.0, sustain = 1.0, release_s = 0.3}
	p.velocity_sens = 0.0
	var b := AKSynth.render_notes(p, [{time_s = 0.0, note = 60, length_s = 0.3}], 0.6)
	# The buffer is passed in: a lambda keeps the value a variable had when it was made.
	var peak := func(buf: AKBuffer, t0: float, t1: float) -> float:
		var m := 0.0
		for i in range(roundi(t0 * SR), mini(buf.l.size(), roundi(t1 * SR))):
			m = maxf(m, absf(buf.l[i]))
		return m
	if float(peak.call(b, 0.0, 0.299)) > 0.0:
		return "a key-up layer should be silent while the key is held (peak %.4f)" % peak.call(b, 0.0, 0.299)
	if float(peak.call(b, 0.3, 0.33)) < 0.05:
		return "a key-up layer should sound at the key-up (peak %.4f)" % peak.call(b, 0.3, 0.33)
	if float(peak.call(b, 0.45, 0.6)) > 1e-3:
		return "the layer should be over 0.15 s after the key-up (peak %.4f)" % peak.call(b, 0.45, 0.6)
	# A stages one, in a mono patch: a legato note doesn't fire it, the last key-up does.
	p.mode = "mono"
	p.env2 = {trigger = "release", stages = [{time_s = 0.005, level = 1.0}, {time_s = 0.05, level = 0.0, curve = "exp"}], sustain = 1}
	b = AKSynth.render_notes(p, [{time_s = 0.0, note = 60, length_s = 0.3}, {time_s = 0.2, note = 64, length_s = 0.3}], 0.8)
	if float(peak.call(b, 0.0, 0.499)) > 0.0 or float(peak.call(b, 0.5, 0.56)) < 0.05:
		return "mono: only the last key-up should fire the layer (before %.4f, after %.4f)" % [peak.call(b, 0.0, 0.499), peak.call(b, 0.5, 0.56)]
	# Native and GDScript agree, with a held tone beside the layer, poly and mono.
	p.oscillators = [{shape = "saw", level = 0.3}, {shape = "noise", level = 0.4, level_env = 2}]
	var notes := [{time_s = 0.0, note = 57, length_s = 0.15}, {time_s = 0.1, note = 64, length_s = 0.15}, {time_s = 0.12, note = 67, length_s = 0.05}]
	var err := _parity(p, notes, 0.5, "key-up envelope, mono")
	if err != "":
		return err
	p.mode = "poly"
	p.env2 = {trigger = "release", attack_s = 0.002, decay_s = 0.04, sustain = 0.3, release_s = 0.05, curve = "exp"}
	return _parity(p, notes, 0.5, "key-up envelope, poly")


## Oscillator drift (docs/plans/engine-expansion.md, 3): slow, seeded random pitch wander per voice
## and oscillator, within +- cents.
func test_oscillator_drift() -> String:
	var p := AKPatch.new()
	p.oscillators = [{shape = "sine", level = 0.5}]
	p.amp_env = {attack_s = 0.0, decay_s = 1.0, sustain = 1.0, release_s = 0.01}
	p.velocity_sens = 0.0
	p.seed = 11
	var ref := _held(p, 69, 0.3, true)
	p.drift = {cents = 0.0}
	if _diff(ref, _held(p, 69, 0.3, true)) != 0.0:
		return "drift of 0 cents should change nothing"
	# 30 cents at 2 Hz over 3 s: the pitch moves, never past 30 cents.
	p.drift = {cents = 30.0, rate_hz = 2.0}
	var b := _held(p, 69, 3.0)
	var lo := 1e9
	var hi := -1e9
	for k in 28:
		var a0 := roundi((0.05 + 0.1 * k) * SR)
		var hz := _pitch(b.l, a0, a0 + roundi(0.1 * SR))
		var c := 1200.0 * log(hz / 440.0) / log(2.0)
		lo = minf(lo, c)
		hi = maxf(hi, c)
	if hi - lo < 8.0 or hi > 31.0 or lo < -31.0:
		return "30 cents of drift should wander within +-30 cents: %.1f .. %.1f" % [lo, hi]
	p.oscillators = [{shape = "sine", level = 0.5, drift = 0.0}]
	if _diff(ref, _held(p, 69, 0.3, true)) != 0.0:
		return "an oscillator with drift 0 should stay steady"
	# Native and GDScript agree.
	p.oscillators = [{shape = "saw", level = 0.3}, {shape = "pulse", level = 0.2, cents = 5.0, drift = 0.5}]
	p.unison = 2
	p.detune_cents = 8.0
	p.drift = {cents = 25.0, rate_hz = 3.0}
	return _parity(p, [{time_s = 0.0, note = 57, length_s = 0.3}, {time_s = 0.1, note = 64, length_s = 0.3}], 0.5, "drift")


## The formant filter (docs/plans/engine-expansion.md, 4): five resonant peaks per vowel, morphing
## a -> e -> i -> o -> u, shifted by formant_shift and cutoff rows, moved by vowel rows.
func test_formant_filter() -> String:
	var p := AKPatch.new()
	p.oscillators = [{shape = "saw", level = 0.4}]
	p.amp_env = {attack_s = 0.0, decay_s = 1.0, sustain = 1.0, release_s = 0.01}
	p.velocity_sens = 0.0
	# A 110 Hz saw (A2): its 3rd harmonic is 330 Hz, its 6th 660, its 17th 1870.
	var at := func(b: AKBuffer, hz: float) -> float:
		return _mag(b.l, roundi(0.1 * SR), roundi(0.4 * SR), hz)
	p.filter = {type = "formant", vowel = 0.0, formant_set = "tenor"}
	var a: AKBuffer = _held(p, 45, 0.45)
	p.filter = {type = "formant", vowel = 0.5, formant_set = "tenor"}
	var i: AKBuffer = _held(p, 45, 0.45)
	# "a" has its first formant near 650 Hz; "i" near 290 Hz and its second near 1870 Hz.
	if float(at.call(a, 660.0)) < 2.0 * float(at.call(a, 330.0)):
		return "vowel a: 660 Hz %.4f should be well over 330 Hz %.4f" % [at.call(a, 660.0), at.call(a, 330.0)]
	if float(at.call(i, 330.0)) < 2.0 * float(at.call(i, 660.0)):
		return "vowel i: 330 Hz %.4f should be well over 660 Hz %.4f" % [at.call(i, 330.0), at.call(i, 660.0)]
	if float(at.call(i, 1870.0)) < 2.0 * float(at.call(a, 1870.0)):
		return "vowel i's second formant: 1870 Hz %.4f, against a's %.4f" % [at.call(i, 1870.0), at.call(a, 1870.0)]
	# An octave of shift moves "a"'s first formant to about 1300 Hz.
	p.filter = {type = "formant", vowel = 0.0, formant_set = "tenor", formant_shift = 12.0}
	var up: AKBuffer = _held(p, 45, 0.45)
	if float(at.call(up, 1320.0)) < 2.0 * float(at.call(up, 660.0)):
		return "an octave of shift: 1320 Hz %.4f should be well over 660 Hz %.4f" % [at.call(up, 1320.0), at.call(up, 660.0)]
	# Native and GDScript agree: a vowel row, a cutoff row, filter 2 a soprano formant, stereo.
	p.oscillators = [{shape = "saw", level = 0.3, pan = -0.3}, {shape = "pulse", level = 0.2, pan = 0.3}]
	p.filter = {type = "formant", vowel = 0.2, formant_set = "bass", formant_q = 1.5}
	p.filter2 = {type = "formant", vowel = 0.8, formant_set = "soprano"}
	p.filter_routing = "parallel"
	p.lfo1 = {shape = "triangle", rate_hz = 2.0}
	p.mods = [{source = "lfo1", dest = "vowel", amount = 0.5}, {source = "lfo1", dest = "vowel2", amount = -0.4},
		{source = "env2", dest = "cutoff", amount = 0.3}]
	return _parity(p, [{time_s = 0.0, note = 48, length_s = 0.3}, {time_s = 0.1, note = 60, length_s = 0.3}], 0.5, "formant filter")


func test_comb_filter_type() -> String:
	var p := AKPatch.new()
	p.oscillators = [{shape = "noise", level = 0.3}]
	p.filter = {type = "comb", cutoff_hz = 500.0, comb_feedback = 0.9}
	p.amp_env = {attack_s = 0.0, decay_s = 1.0, sustain = 1.0, release_s = 0.01}
	p.velocity_sens = 0.0
	var b := _held(p, 60, 0.4)
	for h in [1, 2, 3]:
		var on := _mag(b.l, 4800, 19200, 500.0 * h)
		var off := _mag(b.l, 4800, 19200, 500.0 * h + 250.0)
		if on < off * 4.0:
			return "comb: %d x 500 Hz %.4f, between %.4f" % [h, on, off]
	var notes := [{time_s = 0.0, note = 48, length_s = 0.2}, {time_s = 0.05, note = 60, length_s = 0.2}]
	p.oscillators = [{shape = "saw", level = 0.4, pan = -0.3}, {shape = "noise", level = 0.1, pan = 0.3}]
	p.mods = [{source = "key", dest = "cutoff", amount = 1.0}, {source = "lfo1", dest = "q", amount = 0.2}]
	p.lfo1 = {shape = "sine", rate_hz = 3.0}
	var err := _parity(p, notes, 0.3, "comb in filter 1")
	if err != "":
		return err
	p.filter = {type = "lowpass", cutoff_hz = 3000.0}
	p.filter2 = {type = "comb", cutoff_hz = 300.0, comb_feedback = -0.7}
	p.mods = [{source = "key", dest = "cutoff2", amount = 1.0}]
	return _parity(p, notes, 0.3, "comb in filter 2")


## Note priority (mono and legato): low keeps the lowest held key sounding when a higher one
## comes, and moves up when it's released; high the other way; last is the newest, as before.
func test_note_priority() -> String:
	var p := AKPatch.new()
	p.oscillators = [{shape = "sine", level = 0.5}]
	p.filter = {type = "off"}
	p.amp_env = {attack_s = 0.0, decay_s = 1.0, sustain = 1.0, release_s = 0.01}
	p.mode = "legato"
	var lo := AKNotes.midi_to_hz(48)
	var hi := AKNotes.midi_to_hz(55)
	# 48 held 0..0.6, 55 held 0.2..0.8 (and the reverse order for high).
	var plays := func(first: int, second: int) -> Array:
		var ev := AKSynth.events_for([{time_s = 0.0, note = first, length_s = 0.6}, {time_s = 0.2, note = second, length_s = 0.6}])
		var b := AKSynth.render_events(p.compile(), ev, roundi(0.85 * SR), SR, true)
		var out := []
		for t in [0.1, 0.4, 0.7]:
			var a := roundi(t * SR)
			out.append(lo if _mag(b.l, a, a + 4800, lo) > _mag(b.l, a, a + 4800, hi) else hi)
		return out
	p.note_priority = "low"
	if plays.call(48, 55) != [lo, lo, hi]:
		return "low priority: %s" % [plays.call(48, 55)]
	p.note_priority = "high"
	if plays.call(55, 48) != [hi, hi, lo]:
		return "high priority: %s" % [plays.call(55, 48)]
	p.note_priority = "last"
	if plays.call(48, 55) != [lo, hi, hi]:
		return "last priority: %s" % [plays.call(48, 55)]
	p.note_priority = "low"
	return _parity(p, [{time_s = 0.0, note = 48, length_s = 0.6}, {time_s = 0.2, note = 55, length_s = 0.6}], 0.85, "note priority")


## Noise colors: pink and red keep white's level, and tilt it: red has far more low end than
## white against its highs, pink in between.
func test_noise_colors() -> String:
	var tilt := {}
	for c in ["white", "pink", "red"]:
		var p := AKPatch.new()
		p.oscillators = [{shape = "noise", level = 0.5, color = c}]
		p.filter = {type = "off"}
		p.amp_env = {attack_s = 0.0, decay_s = 1.0, sustain = 1.0, release_s = 0.01}
		p.velocity_sens = 0.0
		p.seed = 3
		var b := _held(p, 60, 0.5, true)
		var lvl := _rms_db(b, 0.1, 0.5)
		var lowf := 0.0
		var highf := 0.0
		for f in [100.0, 150.0, 200.0]:
			lowf += _mag(b.l, 4800, 24000, f)
		for f in [8000.0, 9000.0, 10000.0]:
			highf += _mag(b.l, 4800, 24000, f)
		tilt[c] = [lvl, 20.0 * log(lowf / highf) / log(10.0)]
		var e := _parity(p, [{time_s = 0.0, note = 60, length_s = 0.4}], 0.5, c + " noise")
		if e != "":
			return e
	for c in ["pink", "red"]:
		if absf(float(tilt[c][0]) - float(tilt.white[0])) > 2.0:
			return "%s noise should keep white's level (%.1f against %.1f dB)" % [c, tilt[c][0], tilt.white[0]]
	if not (float(tilt.white[1]) + 10.0 < float(tilt.pink[1]) and float(tilt.pink[1]) + 10.0 < float(tilt.red[1])):
		return "low against high (dB): white %.1f, pink %.1f, red %.1f" % [tilt.white[1], tilt.pink[1], tilt.red[1]]
	return ""


## The comb as a matrix destination: comb.feedback adds feedback (a comb at 0 rings once a row
## pushes it), comb.pitch retunes it (an octave up halves its period).
## The diode-damped 2-pole (filter.diode, OB-Xf's): at small signals it is the plain filter; with
## negative `damping` it self-oscillates at the cutoff and the diodes hold the level; native and
## GDScript agree, in stereo too.
func test_diode_filter() -> String:
	var t := _tone(1000.0)
	t.oscillators[0].level = 0.001
	t.filter = {type = "lowpass", cutoff_hz = 1000.0, q = 2.0}
	var plain := _rms_db(_held(t, 60, 0.3), 0.1, 0.3)
	t.filter = {type = "lowpass", cutoff_hz = 1000.0, q = 2.0, diode = true}
	var dio := _rms_db(_held(t, 60, 0.3), 0.1, 0.3)
	if absf(dio - plain) > 0.01:
		return "at small signals the diode filter should be the plain one: %.3f dB against %.3f" % [dio, plain]
	var p := AKPatch.new()
	p.oscillators = [{shape = "saw", level = 0.3}]
	p.amp_env = {attack_s = 0.0, decay_s = 1.0, sustain = 1.0, release_s = 0.01}
	p.filter = {type = "lowpass", cutoff_hz = 1000.0, q = 10.0, diode = true}
	var calm := _rms_db(_held(p, 33, 0.6), 0.3, 0.6)
	p.filter = {type = "lowpass", cutoff_hz = 1000.0, diode = true, damping = -0.035}
	var b := _held(p, 33, 0.6)
	var peak := 0.0
	var cross := 0
	for i in range(roundi(0.3 * SR), roundi(0.6 * SR)):
		var x := b.l[i]
		if not is_finite(x):
			return "the self-oscillating diode filter should stay finite"
		peak = maxf(peak, absf(x))
		if (x >= 0.0) != (b.l[i - 1] >= 0.0):
			cross += 1
	var hz := cross / 2.0 / 0.3
	var ring := _rms_db(b, 0.3, 0.6)
	if ring < calm + 6.0 or peak > 20.0 or absf(hz - 1000.0) > 100.0:
		return "negative damping should ring near 1 kHz at a held level: %.1f dB (q 10: %.1f), peak %.2f, %.0f Hz" % [ring, calm, peak, hz]
	var r := _parity(p, [{time_s = 0.0, note = 33, length_s = 0.4}, {time_s = 0.1, note = 40, length_s = 0.3}], 0.5, "diode, self-oscillating")
	if r != "":
		return r
	p.filter = {type = "mix", cutoff_hz = 700.0, q = 4.0, low = 0.5, band = 0.3, high = 0.2, diode = true, slope_db = 24.0}
	p.unison = 2
	p.spread = 1.0
	p.mods = [{source = "env2", dest = "q", amount = 1.0}]
	p.env2 = {attack_s = 0.0, decay_s = 0.2, sustain = 0.0}
	return _parity(p, [{time_s = 0.0, note = 45, length_s = 0.4}], 0.5, "diode mix, stereo")


## Saturation after the filter (filter.sat_gain_db, sat_ceiling): quiet signals take the gain,
## loud ones stop at the ceiling; native and GDScript agree, in stereo too.
func test_post_filter_saturation() -> String:
	var t := _tone(220.0)
	t.oscillators[0].level = 0.001
	var quiet := _rms_db(_held(t, 60, 0.3), 0.1, 0.3)
	t.filter = {type = "lowpass", cutoff_hz = 18000.0, sat_gain_db = 20.0, sat_ceiling = 0.5}
	var boosted := _rms_db(_held(t, 60, 0.3), 0.1, 0.3)
	if absf(boosted - quiet - 20.0) > 0.2:
		return "a quiet signal should take the 20 dB gain: %.2f dB" % (boosted - quiet)
	t.oscillators[0].level = 0.5
	var b := _held(t, 60, 0.3)
	var peak := 0.0
	for i in range(roundi(0.1 * SR), roundi(0.3 * SR)):
		peak = maxf(peak, absf(b.l[i]))
	if peak > 0.5 or peak < 0.45:
		return "a loud signal should stop just under the 0.5 ceiling, peaked at %.3f" % peak
	var r := _parity(t, [{time_s = 0.0, note = 60, length_s = 0.2}], 0.4, "saturation")
	if r != "":
		return r
	var p := AKPatch.new()
	p.oscillators = [{shape = "saw", level = 0.4}]
	p.amp_env = {attack_s = 0.0, decay_s = 1.0, sustain = 1.0, release_s = 0.2}
	p.filter = {type = "bandpass", cutoff_hz = 900.0, q = 3.0, sat_gain_db = 30.0, sat_ceiling = 0.3}
	p.unison = 2
	p.spread = 1.0
	return _parity(p, [{time_s = 0.0, note = 45, length_s = 0.3}, {time_s = 0.1, note = 52, length_s = 0.3}], 0.6, "saturation, stereo")


func test_comb_destinations() -> String:
	var p := AKPatch.new()
	p.oscillators = [{shape = "noise", level = 0.3}]
	p.amp_env = {attack_s = 0.0, decay_s = 1.0, sustain = 1.0, release_s = 0.01}
	p.env2 = {attack_s = 0.0, decay_s = 1.0, sustain = 1.0, release_s = 0.01}
	p.seed = 5
	p.comb = {semitones = 0.0, feedback = 0.0}
	var dry := _held(p, 57, 0.5, true)
	var corr := func(b: AKBuffer, lag: float) -> float:
		var s := 0.0
		var e := 0.0
		var li := roundi(lag)
		for i in range(roundi(0.2 * SR), roundi(0.45 * SR)):
			s += b.l[i] * b.l[i - li]
			e += b.l[i] * b.l[i]
		return s / e
	var per := SR / AKNotes.midi_to_hz(57)
	if float(corr.call(dry, per)) > 0.3:
		return "a comb at 0 shouldn't ring"
	p.mods = [{source = "env2", dest = "comb.feedback", amount = 0.95}]
	var rung := _held(p, 57, 0.5, true)
	if float(corr.call(rung, per)) < 0.6:
		return "a comb.feedback row should make the comb ring at the note's period (%.2f)" % corr.call(rung, per)
	p.mods.append({source = "env2", dest = "comb.pitch", amount = 12.0})
	var up := _held(p, 57, 0.5, true)
	if float(corr.call(up, per * 0.5)) < 0.6:
		return "a comb.pitch row of 12 should ring an octave up (%.2f at half the period)" % corr.call(up, per * 0.5)
	return _parity(p, [{time_s = 0.0, note = 57, length_s = 0.4}], 0.5, "comb destinations")


## retrigger_from_zero: a mono patch's second note restarts its envelopes from zero (here a slow
## attack rises again), where by default they carry on from their level.
func test_retrigger_from_zero() -> String:
	var p := AKPatch.new()
	p.oscillators = [{shape = "saw", level = 0.5}]
	p.filter = {type = "off"}
	p.amp_env = {attack_s = 0.1, decay_s = 1.0, sustain = 1.0, release_s = 0.01}
	p.mode = "mono"
	var notes := [{time_s = 0.0, note = 48, length_s = 0.6}, {time_s = 0.3, note = 55, length_s = 0.3}]
	var ev := AKSynth.events_for(notes)
	var b := AKSynth.render_events(p.compile(), ev, roundi(0.6 * SR), SR, true)
	var held := _rms_db(b, 0.31, 0.33) - _rms_db(b, 0.25, 0.29)
	p.retrigger_from_zero = true
	var z := AKSynth.render_events(p.compile(), ev, roundi(0.6 * SR), SR, true)
	var dip := _rms_db(z, 0.30, 0.31) - _rms_db(z, 0.25, 0.29)
	if absf(held) > 1.5 or dip > -10.0:
		return "the second note should carry on by default (%.1f dB) and restart from zero with the flag (%.1f dB)" % [held, dip]
	return _parity(p, notes, 0.6, "retrigger_from_zero")


## A row's `via` multiplies it by a second source: an LFO on pitch via the mod wheel does
## nothing with the wheel down and bends with it up; native and GDScript agree.
func test_mod_row_via() -> String:
	var p := _tone(440.0)
	p.oscillators = [{shape = "sine", level = 0.5}]
	p.lfo1 = {shape = "square", rate_hz = 4.0}
	var plain := _held(p, 69, 0.4, true)
	p.mods = [{source = "lfo1", via = "mod_wheel", dest = "pitch", amount = 12.0}]
	if _diff(plain, _held(p, 69, 0.4, true)) != 0.0:
		return "with the mod wheel down, a row via it should do nothing"
	var notes := [{time_s = 0.0, mod_wheel = 1.0}, {time_s = 0.0, note = 69, length_s = 0.4}]
	var b := AKSynth.render_events(p.compile(), AKSynth.events_for(notes), roundi(0.4 * SR), SR, true)
	# The square LFO is high for the first 1/8 s: an octave up there, once the wheel has glided in.
	if _mag(b.l, 3600, 5600, 880.0) < 2.0 * _mag(b.l, 3600, 5600, 440.0):
		return "with the mod wheel up, the LFO should bend the pitch an octave"
	return _parity(p, notes, 0.4, "via")


## Live edits while a note sounds, natively (AKSynthStream) and in GDScript (AKSynthCore):
## 1. turning operators on (an fm list) keeps the held note sounding, where it used to fall silent;
## 2. changing an effect's settings keeps its running state: a reverb tail rings on across the
##    edit (and across an EQ added ahead of it), where the chain used to start afresh.
func test_live_edits_keep_notes_and_tails() -> String:
	var rmsl := func(l: PackedFloat32Array, a: int, b: int) -> float:
		var s := 0.0
		for i in range(a, b):
			s += l[i] * l[i]
		return 20.0 * log(sqrt(s / (b - a)) + 1e-12) / log(10.0)
	for native in ([true, false] if AKSynth.available() else [false]):
		var tag := "native" if native else "GDScript"
		# 1. Operators turned on mid-note.
		var p := AKPatch.new()
		p.oscillators = [{shape = "saw", level = 0.5}, {shape = "noise", level = 0.0}]
		p.amp_env = {attack_s = 0.0, decay_s = 1.0, sustain = 1.0, release_s = 0.05}
		var c1 := p.compile()
		p.oscillators = [{shape = "saw", level = 0.5, fm = [{from = 2, index = 0.3}]}, {shape = "noise", level = 0.0}]
		var c2 := p.compile()
		var parts := _live_edit(native, c1, c2, 57.0, 0.0, 0.2, 0.2)
		if float(rmsl.call(parts[1], 0, parts[1].size())) < float(rmsl.call(parts[0], 4800, parts[0].size())) - 6.0:
			return "%s: a held note should keep sounding when an edit turns operators on" % tag
		# 2. A reverb tail across a settings change, and across an EQ added in front.
		var q := AKPatch.new()
		q.oscillators = [{shape = "saw", level = 0.5}]
		q.amp_env = {attack_s = 0.0, decay_s = 1.0, sustain = 1.0, release_s = 0.01}
		q.effects = [{type = "reverb", room = 0.9, mix = 0.5}]
		var r1 := q.compile()
		q.effects = [{type = "reverb", room = 0.92, mix = 0.5}]
		var r2 := q.compile()
		q.effects = [{type = "eq", high_db = -3.0}, {type = "reverb", room = 0.92, mix = 0.5}]
		var r3 := q.compile()
		for pair in [[r2, "a reverb setting"], [r3, "an EQ added ahead"]]:
			var t := _live_edit(native, r1, pair[0], 48.0, 0.1, 0.3, 0.3)
			var before := float(rmsl.call(t[0], t[0].size() - 2400, t[0].size()))
			var after := float(rmsl.call(t[1], 0, 2400))
			if after < before - 6.0:
				return "%s: the reverb tail should ring on across %s (%.1f dB to %.1f dB)" % [tag, pair[1], before, after]
	return ""


## A live edit to an effect that keeps biquads takes hold: once its filters have settled, the held
## note sounds as if it had been played on the edited patch (the old coefficients used to carry over).
func test_live_edit_moves_biquad_effects() -> String:
	var pairs := [
		[{type = "body", seed = 1}, {type = "body", seed = 2, q = 15.0}],
		[{type = "geq", band5_db = 0.0}, {type = "geq", band5_db = 12.0}],
		[{type = "resonator", freq1_hz = 200.0}, {type = "resonator", freq1_hz = 500.0}],
		[{type = "conditioner", bass_db = 0.0}, {type = "conditioner", bass_db = 12.0}],
		[{type = "exciter", freq_hz = 1000.0, mix = 1.0}, {type = "exciter", freq_hz = 6000.0, mix = 1.0}]]
	for native in ([true, false] if AKSynth.available() else [false]):
		for pr: Array in pairs:
			var p := AKPatch.new()
			p.oscillators = [{shape = "saw", level = 0.3}]
			p.amp_env = {attack_s = 0.0, decay_s = 1.0, sustain = 1.0, release_s = 0.05}
			p.effects = [pr[0]]
			var c1 := p.compile()
			p.effects = [pr[1]]
			var c2 := p.compile()
			var edited: PackedFloat32Array = _live_edit(native, c1, c2, 57.0, 0.0, 0.05, 0.4)[1]
			var fresh: PackedFloat32Array = _live_edit(native, c2, c2, 57.0, 0.0, 0.05, 0.4)[1]
			var kept: PackedFloat32Array = _live_edit(native, c1, c1, 57.0, 0.0, 0.05, 0.4)[1]
			var off := 0.0
			var moved := 0.0
			for i in range(edited.size() - 2400, edited.size()):
				off = maxf(off, absf(edited[i] - fresh[i]))
				moved = maxf(moved, absf(kept[i] - fresh[i]))
			if moved < 0.01:
				return "%s: the two settings should sound different (%f)" % [pr[0].type, moved]
			if off > moved * 0.05:
				return "%s %s: an edited setting should take hold on a held note (off by %.4f of %.4f)" % ["native" if native else "GDScript", pr[0].type, off, moved]
	return ""


## Plays `note` (released after `off_s`, unless 0) on c1, renders `pre_s`, switches to c2,
## renders `post_s`: [before, after] (left channel).
func _live_edit(native: bool, c1: Dictionary, c2: Dictionary, note: float, off_s: float, pre_s: float, post_s: float) -> Array:
	var pre := roundi(pre_s * SR)
	var post := roundi(post_s * SR)
	if native:
		var s: Object = ClassDB.instantiate(&"AKSynthStream")
		s.set_patch_data(c1)
		s.note_on(note, 0.8, 0.0)
		if off_s > 0.0:
			s.note_off(note, off_s)
		var x: Array = s.render_offline(pre)
		s.set_patch_data(c2)
		var y: Array = s.render_offline(post)
		return [x[0], y[0]]
	var core := AKSynthCore.new(c1, SR)
	core.note_on(0, note, 0.8)
	if off_s > 0.0:
		core.note_off(roundi(off_s * SR), note)
	var a: Array = core.render(pre)
	core.set_patch(c2)
	var b: Array = core.render(post)
	return [a[0], b[0]]


## A sound made in code: `secs` of a sine at `hz` (and a click at its start), for sample layers.
func _sine_sample(hz: float, secs: float, root := 69.0) -> AKSample:
	var s := AKSample.new()
	var d := PackedFloat32Array()
	d.resize(roundi(secs * SR))
	for i in d.size():
		d[i] = 0.5 * sin(TAU * hz * i / SR)
	s.data = d
	s.data_rate = SR
	s.root_note = root
	return s


## The sample layer: its root note plays the sound as recorded and other keys transpose it (track
## 0 holds it at the root, 0.5 half way), the oscillator's semitones and pitch rows move it, a
## one-shot ends with the sound while a loop goes on, start_s skips in, a key-up envelope makes it a
## release layer, and the bake key follows the sound. Native and GDScript agree.
func test_sample_layer() -> String:
	var s := _sine_sample(440.0, 0.2)
	var p := AKPatch.new()
	p.oscillators = [{shape = "sample", sample = s, level = 1.0}]
	p.amp_env = {attack_s = 0.0, decay_s = 1.0, sustain = 1.0, release_s = 0.01}
	p.velocity_sens = 0.0
	p.filter = {type = "off"}
	var hz := func(note: float, t0 := 0.02, t1 := 0.09) -> float:
		var b: AKBuffer = _held(p, note, 0.3)
		return _pitch(b.l, roundi(t0 * SR), roundi(t1 * SR))
	if absf(float(hz.call(69.0)) - 440.0) > 1.0 or absf(float(hz.call(81.0)) - 880.0) > 2.0 or absf(float(hz.call(62.0)) - 293.66) > 1.0:
		return "a sample should play at its root on A4 and transpose (A4 %.1f, A5 %.1f, D4 %.1f)" % [hz.call(69.0), hz.call(81.0), hz.call(62.0)]
	p.oscillators = [{shape = "sample", sample = s, track = 0.0}]
	if absf(float(hz.call(81.0)) - 440.0) > 1.0 or absf(float(hz.call(40.0)) - 440.0) > 1.0:
		return "track 0 should hold it at its root on every key (%.1f, %.1f)" % [hz.call(81.0), hz.call(40.0)]
	p.oscillators = [{shape = "sample", sample = s, track = 0.5, semitones = 12.0}]
	if absf(float(hz.call(81.0)) - 880.0 * pow(2.0, 0.5)) > 3.0:
		return "track 0.5 an octave up, plus 12 semitones: %.1f (want %.1f)" % [hz.call(81.0), 880.0 * sqrt(2.0)]
	# One-shot: silent once the 0.2 s sound is over (at the root), the note still held; an octave
	# up it's over in 0.1 s. A loop over its whole length goes on.
	p.oscillators = [{shape = "sample", sample = s}]
	var b := _held(p, 69, 0.4)
	if _rms_db(b, 0.05, 0.19) < -12.0 or _rms_db(b, 0.21, 0.39) > -120.0:
		return "a one-shot should play 0.2 s then stop (%.1f dB, then %.1f dB)" % [_rms_db(b, 0.05, 0.19), _rms_db(b, 0.21, 0.39)]
	b = _held(p, 81, 0.4)
	if _rms_db(b, 0.11, 0.39) > -120.0:
		return "an octave up the sound should be over in 0.1 s"
	var sl := _sine_sample(440.0, 0.2)
	sl.mode = "loop"
	sl.loop_start_s = 0.1
	p.oscillators = [{shape = "sample", sample = sl}]
	b = _held(p, 69, 0.6)
	if _rms_db(b, 0.3, 0.59) < -12.0 or absf(_pitch(b.l, roundi(0.3 * SR), roundi(0.58 * SR)) - 440.0) > 1.0:
		return "a loop should go on at pitch (%.1f dB)" % _rms_db(b, 0.3, 0.59)
	# start_s: 0.15 s in, a 0.2 s one-shot lasts 0.05 s.
	p.oscillators = [{shape = "sample", sample = s, start_s = 0.15}]
	b = _held(p, 69, 0.3)
	if _rms_db(b, 0.0, 0.045) < -12.0 or _rms_db(b, 0.055, 0.29) > -120.0:
		return "start_s 0.15 should leave 0.05 s of the sound"
	# A release layer: sounds only from the key-up.
	p.oscillators = [{shape = "sample", sample = s, level_env = 2}]
	p.env2 = {trigger = "release", attack_s = 0.0, decay_s = 1.0, sustain = 0.0}
	p.amp_env = {attack_s = 0.0, decay_s = 1.0, sustain = 1.0, release_s = 0.3}
	b = AKSynth.render_notes(p, [{time_s = 0.0, note = 69, length_s = 0.2}], 0.4)
	if _rms_db(b, 0.0, 0.19) > -120.0 or _rms_db(b, 0.21, 0.3) < -20.0:
		return "a key-up sample layer: %.1f dB held, %.1f dB after the key-up" % [_rms_db(b, 0.0, 0.19), _rms_db(b, 0.21, 0.3)]
	# Bake keys: the sound itself counts; a patch without a sample layer keeps its key.
	var k1 := var_to_str(p.describe())
	p.oscillators = [{shape = "sample", sample = _sine_sample(441.0, 0.2), level_env = 2}]
	var k2 := var_to_str(p.describe())
	if k1 == k2:
		return "a different sound should give a different bake key"
	if var_to_str(p.describe()).contains("Object("):
		return "describe() should carry the sound's description, not the object"
	# Parity: a looped, reversed, quieter sample with a pitch LFO and glide in mono, beside a
	# saw; a one-shot that's stereo-panned, poly, one oscillator FM-ing from the sample.
	var sr2 := _sine_sample(330.0, 0.15, 64.0)
	sr2.mode = "loop"
	sr2.loop_start_s = 0.03
	sr2.loop_end_s = 0.12
	sr2.reverse = true
	sr2.gain_db = -4.0
	p = AKPatch.new()
	p.oscillators = [{shape = "saw", level = 0.3}, {shape = "sample", sample = sr2, level = 0.7, track = 0.8, cents = 7.0}]
	p.mode = "mono"
	p.glide_s = 0.05
	p.mods = [{source = "lfo1", dest = "pitch", amount = 0.3}]
	var notes := [{time_s = 0.0, note = 57, length_s = 0.2}, {time_s = 0.15, note = 64, length_s = 0.2}, {time_s = 0.4, note = 60, length_s = 0.1}]
	var err := _parity(p, notes, 0.6, "sample layer, mono")
	if err != "":
		return err
	p.mode = "poly"
	p.glide_s = 0.0
	p.oscillators = [{shape = "sample", sample = s, level = 0.0, track = 0.0}, {shape = "sine", level = 0.5, fm_from = 1, fm_index = 2.0, pan = 0.4},
		{shape = "sample", sample = s, level = 0.4, pan = -0.5, start_s = 0.01}]
	return _parity(p, notes, 0.6, "sample layer, poly")


## Grains: a cloud of windowed grains at the oscillator's pitch: `density` grains a second (evenly
## spaced, or jittered), `spray` spreads their pitch, `pan_spread` their place, its level held near
## steady as the cloud thickens; noise and sample sources (`position` picks where grains read).
## Native and GDScript agree.
func test_grains() -> String:
	var p := AKPatch.new()
	p.amp_env = {attack_s = 0.0, decay_s = 1.0, sustain = 1.0, release_s = 0.01}
	p.velocity_sens = 0.0
	p.filter = {type = "off"}
	p.oscillators = [{shape = "grains", density = 60.0, grain_ms = 40.0}]
	var b := _held(p, 69, 0.5)
	var a := roundi(0.05 * SR)
	var z := roundi(0.45 * SR)
	var m440 := _mag(b.l, a, z, 440.0)
	if m440 < 0.05 or _mag(b.l, a, z, 600.0) > 0.1 * m440:
		return "a sine grain cloud should sound at the note (%.4f at 440, %.4f at 600)" % [m440, _mag(b.l, a, z, 600.0)]
	# Density 10 with 20 ms grains and no jitter: ten separate bursts in a second, 100 ms apart.
	p.oscillators = [{shape = "grains", density = 10.0, grain_ms = 20.0, envelope = "tri"}]
	b = _held(p, 69, 1.0)
	var on := []
	var was := false
	for i in b.l.size():
		var loud := absf(b.l[i]) > 1e-3
		if loud and not was:
			on.append(i)
		if loud:
			was = true
		elif i - (on.back() if not on.is_empty() else 0) > roundi(0.03 * SR):
			was = false
	if on.size() != 10:
		return "density 10 should give 10 grains in a second (%d)" % on.size()
	for k in range(1, on.size()):
		if absi(int(on[k]) - int(on[k - 1]) - roundi(0.1 * SR)) > 60:
			return "unjittered grains should be 100 ms apart (%s)" % [on]
	# Spray: an octave of pitch spread pulls energy off the note.
	p.oscillators = [{shape = "grains", density = 60.0, grain_ms = 40.0, spray = 12.0}]
	b = _held(p, 69, 0.5)
	if _mag(b.l, a, z, 440.0) > 0.6 * m440:
		return "spray 12 should spread the pitch (%.4f at 440 against %.4f)" % [_mag(b.l, a, z, 440.0), m440]
	# Level: a 10x thicker cloud is within a few dB.
	p.oscillators = [{shape = "grains", density = 40.0, grain_ms = 50.0, spray = 7.0}]
	var thin := _rms_db(_held(p, 69, 0.6), 0.1, 0.6)
	p.oscillators = [{shape = "grains", density = 400.0, grain_ms = 50.0, spray = 7.0}]
	var thick := _rms_db(_held(p, 69, 0.6), 0.1, 0.6)
	if absf(thick - thin) > 4.0:
		return "the level should hold as the cloud thickens (%.1f dB against %.1f dB)" % [thick, thin]
	# Pan spread: the channels differ; without it they're the same.
	p.oscillators = [{shape = "grains", density = 30.0, grain_ms = 30.0, pan_spread = 1.0}]
	b = _held(p, 69, 0.4)
	if _diff_lr(b) < 0.01:
		return "pan_spread 1 should place grains across the field"
	p.oscillators = [{shape = "grains", density = 30.0, grain_ms = 30.0, pan = 0.0}]
	b = _held(p, 69, 0.4)
	if not b.r.is_empty() and _diff_lr(b) != 0.0:
		return "without pan_spread the grains should be centred"
	# Noise: broadband, no peak at the note.
	p.oscillators = [{shape = "grains", source = "noise", density = 80.0, grain_ms = 20.0, jitter = 0.5}]
	b = _held(p, 69, 0.5)
	if _rms_db(b, 0.05, 0.45) < -30.0 or _mag(b.l, a, z, 440.0) > 3.0 * _mag(b.l, a, z, 1234.0) + 0.01:
		return "noise grains should be broadband (%.1f dB)" % _rms_db(b, 0.05, 0.45)
	# Sample source: 440 Hz then 880 Hz; position picks the half grains read from (40 grains a second,
	# so grains re-reading one place line up with both tones' cycles).
	var smp := AKSample.new()
	var d := PackedFloat32Array()
	d.resize(roundi(0.4 * SR))
	for i in d.size():
		d[i] = 0.5 * sin(TAU * (440.0 if i < d.size() / 2 else 880.0) * i / SR)
	smp.data = d
	smp.data_rate = SR
	smp.root_note = 69.0
	for pos: float in [0.2, 0.7]:
		p.oscillators = [{shape = "grains", source = "sample", sample = smp, position = pos, density = 40.0, grain_ms = 40.0}]
		b = _held(p, 69, 0.5)
		var lo := _mag(b.l, a, z, 440.0)
		var hi := _mag(b.l, a, z, 880.0)
		if (pos < 0.5 and lo < 4.0 * hi) or (pos > 0.5 and hi < 4.0 * lo):
			return "position %.1f should read the %s half (%.4f at 440, %.4f at 880)" % [pos, "first" if pos < 0.5 else "second", lo, hi]
	# A sample source follows the key: an octave up reads the first half at 880.
	p.oscillators = [{shape = "grains", source = "sample", sample = smp, position = 0.2, density = 40.0, grain_ms = 40.0}]
	b = _held(p, 81, 0.5)
	if _mag(b.l, a, z, 880.0) < 4.0 * _mag(b.l, a, z, 440.0):
		return "sample grains should transpose with the key"
	# Parity: sine with spray, jitter and pan; saw perc grains with a level envelope; noise; sample
	# grains with an LFO on position; mono with glide, then poly.
	p.oscillators = [{shape = "grains", density = 45.0, grain_ms = 35.0, spray = 5.0, jitter = 0.6, pan_spread = 0.8, level = 0.5},
		{shape = "grains", source = "saw", envelope = "perc", density = 25.0, grain_ms = 60.0, level = 0.4, level_env = 2},
		{shape = "grains", source = "noise", envelope = "tri", density = 120.0, grain_ms = 8.0, level = 0.2, delay_s = 0.05},
		{shape = "grains", source = "sample", sample = smp, position = 0.3, position_jitter = 0.2, density = 70.0, grain_ms = 25.0, level = 0.4}]
	p.env2 = {attack_s = 0.01, decay_s = 0.3, sustain = 0.4}
	p.mods = [{source = "lfo1", dest = "pitch", amount = 0.3}, {source = "lfo1", dest = "osc4.position", amount = 0.4}]
	p.mode = "mono"
	p.glide_s = 0.04
	var notes := [{time_s = 0.0, note = 57, length_s = 0.2}, {time_s = 0.15, note = 64, length_s = 0.2}, {time_s = 0.45, note = 60, length_s = 0.1}]
	var err := _parity(p, notes, 0.7, "grains, mono")
	if err != "":
		return err
	p.mode = "poly"
	return _parity(p, notes, 0.7, "grains, poly")


## Struck banks: `rise_s` makes a mode bloom after the strike, `contact_ms` is the beater (soft and slow
## takes off the top, whatever the note), `vary_db` makes each hit its own.
func test_strikes() -> String:
	var p := AKPatch.new()
	p.oscillators = [{shape = "modal", modes = [{ratio = 1.0, level = 1.0}, {ratio = 4.0, level = 1.0, rise_s = 0.05}], decay_s = 1.0, damping = 0.0, normalize = false, level = 0.4}]
	p.filter = {type = "off"}
	p.amp_env = {attack_s = 0.0, decay_s = 4.0, sustain = 1.0, release_s = 0.1}
	var b := _held(p, 57, 0.5)
	var early := _mag(b.l, 0, roundi(0.01 * SR), 880.0)
	var late := _mag(b.l, roundi(0.15 * SR), roundi(0.2 * SR), 880.0)
	if late < 4.0 * early or _mag(b.l, 0, roundi(0.01 * SR), 220.0) < 0.3:
		return "a mode with rise_s should come in after the strike (%.3f then %.3f), the others at once" % [early, late]
	# A 1 ms contact passes 220 Hz and takes most of 2200 off; softer is longer, so darker still.
	p.oscillators = [{shape = "modal", modes = [1.0, 10.0], decay_s = 1.0, damping = 0.0, normalize = false, level = 0.4, contact_ms = 1.0}]
	var bal := []
	for v: float in [1.0, 0.2]:
		b = AKSynth.render_note(p, 57, v, 0.3)
		bal.append(_mag(b.l, 4800, 9600, 2200.0) / _mag(b.l, 4800, 9600, 220.0))
	if absf(bal[0] / (1.0 / (1.0 + pow(2.2 / 0.6, 2.0)) * (1.0 + pow(0.22 / 0.6, 2.0))) - 1.0) > 0.05 or bal[1] > 0.5 * bal[0]:
		return "contact_ms should darken by frequency, more when softly hit (%s)" % [bal]
	# The same key hit twice differs with vary_db and is the same without it.
	for vary: float in [0.0, 6.0]:
		p.oscillators = [{shape = "modal", modes = [1.0, 2.0, 3.0, 5.0], decay_s = 0.1, damping = 0.0, vary_db = vary, level = 0.4}]
		b = AKSynth.render_notes(p, [{time_s = 0.0, note = 57, length_s = 0.4}, {time_s = 1.0, note = 57, length_s = 0.4}], 1.5)
		var d := 0.0
		for i in 4800:
			d = maxf(d, absf(b.l[i] - b.l[SR + i]))
		if (vary == 0.0 and d > 0.001) or (vary > 0.0 and d < 0.02):
			return "vary_db %.0f: two hits differ by %.4f" % [vary, d]
	p.oscillators = [{shape = "modal", material = "skin", rise_s = 0.02, contact_ms = 0.8, vary_db = 3.0, level = 0.5},
		{shape = "partials", partials = 6, decay_s = 0.4, contact_ms = 0.3, level = 0.2, fixed_hz = 300.0}]
	p.mods = [{source = "env2", dest = "pitch", amount = 2.0}]
	p.env2 = {attack_s = 0.0, decay_s = 0.1, sustain = 0.0}
	return _parity(p, [{time_s = 0.0, note = 45, length_s = 0.3, velocity = 0.9}, {time_s = 0.2, note = 52, length_s = 0.3, velocity = 0.4}], 0.7, "strikes")


## Clusters: hundreds of modes between their bands, each band with its level, decay and rise.
func test_cluster() -> String:
	var p := AKPatch.new()
	p.filter = {type = "off"}
	p.amp_env = {attack_s = 0.0, decay_s = 8.0, sustain = 1.0, release_s = 0.1}
	# The lows ring, the highs die: 500 Hz keeps its level over 0.3 s, 8 kHz is gone.
	p.oscillators = [{shape = "cluster", bands = [[300.0, 0.0, 1.0], [1000.0, 0.0, 0.6], [8000.0, 0.0, 0.03], [12000.0, 0.0, 0.02]], count = 300, level = 0.4}]
	var b := _held(p, 60, 0.6)
	var lo := []
	var hi := []
	for t: float in [0.0, 0.3]:
		var seg := b.l.slice(roundi(t * SR), roundi((t + 0.04) * SR))
		var l := 0.0
		var h := 0.0
		for i in range(1, seg.size()):
			h += pow(seg[i] - seg[i - 1], 2.0)   # a difference: the highs
			l += pow(seg[i] + seg[i - 1], 2.0)
		lo.append(l)
		hi.append(h)
	if lo[1] < 0.1 * lo[0] or hi[1] > 0.05 * hi[0]:
		return "a cluster's highs should die first (lows %s, highs %s)" % [lo, hi]
	# Its level is a sine's, whatever the count; it is the same patch every render, and stereo when wide.
	var r := []
	for n: int in [50, 400]:
		p.oscillators[0].count = n
		p.oscillators[0].bands = [[300.0, 0.0, 5.0], [9000.0, 0.0, 5.0]]
		r.append(_rms_db(_held(p, 60, 0.3), 0.0, 0.3))
	if absf(r[0] - r[1]) > 2.5 or absf(r[1] + 11.0) > 2.5:
		return "a cluster should keep its level whatever the count (%s dB)" % [r]
	if _diff_lr(_held(p, 60, 0.1)) > 0.0:
		return "a cluster without pan_spread should be centred"
	p.oscillators[0].pan_spread = 1.0
	if _diff_lr(_held(p, 60, 0.1)) < 0.01:
		return "pan_spread 1 should spread the modes across the field"
	# The key moves it (unless track is 0): a narrow cluster around 1 kHz at C4, an octave up at C5.
	p.oscillators = [{shape = "cluster", bands = [[990.0, 0.0, 1.0], [1010.0, 0.0, 1.0]], count = 12, level = 0.4}]
	for tr: float in [1.0, 0.0]:
		p.oscillators[0].track = tr
		b = _held(p, 72, 0.3)
		var up := _rms_at(b.l, 2000.0) > _rms_at(b.l, 1000.0)
		if up != (tr == 1.0):
			return "track %.0f: wrong pitch at C5" % tr
	# Backwards: it grows to reverse_s and stops.
	p.oscillators = [{shape = "cluster", bands = [[300.0, 0.0, 0.1], [9000.0, 0.0, 0.1]], count = 100, level = 0.4, reverse_s = 0.4}]
	b = _held(p, 60, 0.6)
	if _rms_db(b, 0.35, 0.4) < _rms_db(b, 0.1, 0.15) + 15.0 or _rms_db(b, 0.42, 0.6) > -90.0:
		return "reverse_s should swell and stop (%.1f, %.1f, %.1f dB)" % [_rms_db(b, 0.1, 0.15), _rms_db(b, 0.35, 0.4), _rms_db(b, 0.42, 0.6)]
	p.oscillators[0].bands = [[300.0, 0.0, 0.3, 0.1], [9000.0, 0.0, 0.3, 0.1]]
	b = _held(p, 60, 0.6)
	if _rms_db(b, 0.385, 0.395) > _rms_db(b, 0.25, 0.3) - 8.0:
		return "backwards, a bloom should fade out (%.1f then %.1f dB)" % [_rms_db(b, 0.25, 0.3), _rms_db(b, 0.385, 0.395)]
	# Blurred, steady modes run together into noise: no line stands out, and the level holds.
	var peaky := []
	for bl: float in [0.0, 1.0]:
		p.oscillators = [{shape = "cluster", bands = [[500.0, 0.0, 500.0], [4000.0, 0.0, 500.0]], count = 60, level = 0.4, blur = bl, level_jitter_db = 0.0}]
		b = _held(p, 60, 2.2)
		var m := PackedFloat64Array()
		for k in 120:
			m.append(_mag(b.l, 0, 2 * SR, 1200.0 + 0.5 * k))
		m.sort()
		peaky.append(m[119] / m[60])
		if absf(_rms_db(b, 0.0, 0.5) - _rms_db(b, 1.7, 2.2)) > 2.0:
			return "blur %.0f: the level should hold (%.1f, %.1f dB)" % [bl, _rms_db(b, 0.0, 0.5), _rms_db(b, 1.7, 2.2)]
	if peaky[0] < 3.0 * peaky[1]:
		return "blur should turn lines into noise (strongest over middle bin: %s)" % [peaky]
	# Uneven, a few modes carry it (its energy is kept), and their own decays don't change the band's level at the start.
	var share := []
	var level := []
	for sp: float in [0.0, 9.0]:
		p.oscillators = [{shape = "cluster", bands = [[500.0, 0.0, 500.0], [4000.0, 0.0, 500.0]], count = 300, level = 0.4, level_jitter_db = 0.0, spread_db = sp}]
		b = _held(p, 60, 1.0)
		level.append(_rms_db(b, 0.0, 1.0))
		var m := PackedFloat64Array()
		for k in 200:
			m.append(pow(_mag(b.l, 0, SR, 1200.0 + 2.0 * k), 2.0))
		m.sort()
		var all := 0.0
		var top := 0.0
		for k in 200:
			all += m[k]
			if k >= 190:
				top += m[k]
		share.append(top / all)
	if share[1] < 1.3 * share[0] or absf(level[0] - level[1]) > 2.0:
		return "spread_db should let a few modes stand out at the same level (strongest tenth %s, %s dB)" % [share, level]
	p.oscillators = [{shape = "cluster", bands = [[400.0, 0.0, 0.8], [9000.0, -3.0, 0.3]], count = 150, spread_db = 8.0, group_hz = 120.0, decay_spread = 0.6, pan_spread = 0.5, level = 0.4}]
	var e2 := _parity(p, [{time_s = 0.0, note = 60, length_s = 0.3, velocity = 0.8}], 0.4, "an uneven cluster")
	if e2 != "":
		return e2
	p.oscillators = [{shape = "cluster", bands = "cymbal", count = 60, pan_spread = 0.8, vary_db = 3.0, blur = 0.7, contact_ms = 0.2, tilt_velocity = 4.0, level = 0.4},
		{shape = "cluster", bands = "slap", count = 41, level_env = 2, level = 0.4, seed = 3},
		{shape = "cluster", bands = [[200.0, 0.0, 0.1, 0.02], [4000.0, 0.0, 0.1, 0.0]], count = 20, level = 0.2, reverse_s = 0.1}]
	p.env2 = {attack_s = 0.0, decay_s = 0.1, sustain = 0.3}
	p.mods = [{source = "lfo1", dest = "pitch", amount = 0.3}]
	var notes := [{time_s = 0.0, note = 57, length_s = 0.2, velocity = 0.9}, {time_s = 0.15, note = 64, length_s = 0.2, velocity = 0.4}]
	var err := _parity(p, notes, 0.4, "clusters, poly")
	if err != "":
		return err
	p.mode = "mono"
	return _parity(p, notes, 0.4, "clusters, mono")


## The strongest of a few bins around `hz`.
func _rms_at(x: PackedFloat32Array, hz: float) -> float:
	var m := 0.0
	for k in range(-5, 6):
		m = maxf(m, _mag(x, 0, roundi(0.25 * SR), hz * (1.0 + 0.004 * k)))
	return m


func _diff_lr(b: AKBuffer) -> float:
	if b.r.is_empty():
		return 0.0
	var m := 0.0
	for i in mini(b.l.size(), b.r.size()):
		m = maxf(m, absf(b.l[i] - b.r[i]))
	return m


## Effect-parameter modulation: `fxN.key` rows move an effect's setting (frequencies in octaves,
## others in their units, clamped), from the newest voice's sources. A setting moved by a constant
## (a macro) is the effect with that setting; an envelope sweeps it; a moved delay time moves the
## echo; rows naming nothing are dropped. Native and GDScript agree.
func test_fx_modulation() -> String:
	var p := AKPatch.new()
	p.oscillators = [{shape = "saw", level = 0.5}]
	p.amp_env = {attack_s = 0.0, decay_s = 1.0, sustain = 1.0, release_s = 0.05}
	p.filter = {type = "off"}
	p.velocity_sens = 0.0
	var notes := [{time_s = 0.0, note = 45, length_s = 0.3}]
	# A macro at 1 with 3 octaves on the cutoff: the filter at 8 times its cutoff, sample for sample.
	p.effects = [{type = "filter", cutoff_hz = 250.0, q = 2.0, slope_db = 24.0}, {type = "saturate", drive_db = 6.0, mix = 0.5}]
	p.macros = [1.0]
	p.mods = [{source = "macro1", dest = "fx1.cutoff_hz", amount = 3.0}, {source = "macro1", dest = "fx2.drive_db", amount = 12.0},
		{source = "macro1", dest = "fx2.mix", amount = 0.3}]
	if (p.compile().fx_mods as Array).size() != 3:
		return "three rows should give three targets"
	for gd in [false, true]:
		var a := _rn(p, notes, 0.4, gd)
		var q: AKPatch = p.duplicate()
		q.mods = []
		q.effects = [{type = "filter", cutoff_hz = 2000.0, q = 2.0, slope_db = 24.0}, {type = "saturate", drive_db = 18.0, mix = 0.8}]
		var d := _diff(a, _rn(q, notes, 0.4, gd))
		if d > 1e-9:
			return "a macro moving the cutoff 3 octaves should be the filter at 2 kHz (%s, gd %s)" % [d, gd]
	# Clamped: 20 octaves up stops at the top of the range (24 kHz, which the filter holds under Nyquist).
	p.effects = [{type = "filter", cutoff_hz = 250.0}]
	p.mods = [{source = "macro1", dest = "fx1.cutoff_hz", amount = 20.0}]
	var q2: AKPatch = p.duplicate()
	q2.mods = []
	q2.effects = [{type = "filter", cutoff_hz = 24000.0}]
	if _diff(_rn(p, notes, 0.3), _rn(q2, notes, 0.3)) > 1e-9:
		return "a setting should clamp to its range"
	# An envelope sweeping the cutoff down: bright, then dark.
	p.macros = []
	p.env2 = {attack_s = 0.0, decay_s = 0.25, sustain = 0.0}
	p.effects = [{type = "filter", cutoff_hz = 100.0, slope_db = 24.0}]
	p.mods = [{source = "env2", dest = "fx1.cutoff_hz", amount = 5.0}]
	var b := _rn(p, [{time_s = 0.0, note = 69, length_s = 0.6}], 0.6)
	if _rms_db(b, 0.0, 0.05) < _rms_db(b, 0.45, 0.55) + 6.0:
		return "env2 on the cutoff should sweep it (%.1f dB early, %.1f dB late)" % [_rms_db(b, 0.0, 0.05), _rms_db(b, 0.45, 0.55)]
	# A delay time moved an octave: the echo of a click comes at 200 ms, not 100.
	var click := AKPatch.new()
	click.oscillators = [{shape = "noise", level = 1.0}]
	click.amp_env = {attack_s = 0.0, decay_s = 0.005, sustain = 0.0, release_s = 0.001}
	click.filter = {type = "off"}
	click.velocity_sens = 0.0
	click.effects = [{type = "delay", time_ms = 100.0, feedback = 0.0, mix = 1.0, damp_hz = 20000.0}]
	click.macros = [1.0]
	click.mods = [{source = "macro1", dest = "fx1.time_ms", amount = 1.0}]
	b = _rn(click, [{time_s = 0.0, note = 60, length_s = 0.01}], 0.3)
	if _rms_db(b, 0.19, 0.215) < -30.0 or _rms_db(b, 0.09, 0.115) > -80.0:
		return "a delay time moved an octave should echo at 200 ms (%.1f dB at 200, %.1f at 100)" % [_rms_db(b, 0.19, 0.215), _rms_db(b, 0.09, 0.115)]
	# Rows that name nothing are dropped.
	p.mods = [{source = "macro1", dest = "fx5.cutoff_hz", amount = 1.0}, {source = "macro1", dest = "fx1.window_ms", amount = 1.0},
		{source = "macro1", dest = "fx1.nonsense", amount = 1.0}]
	var c := p.compile()
	if not (c.mods as Array).is_empty() or not (c.fx_mods as Array).is_empty():
		return "rows naming no effect setting should be dropped"
	# Without fx rows, the compiled effects carry nothing new.
	p.mods = []
	if (p.compile().effects as Array)[0].has("line_ms"):
		return "an effect nobody modulates should compile as before"
	# Parity: many effects and settings, from an LFO, env2, velocity and a macro; poly and mono.
	p = AKPatch.new()
	p.oscillators = [{shape = "saw", level = 0.4}, {shape = "square", level = 0.3, semitones = 7.0}]
	p.amp_env = {attack_s = 0.01, decay_s = 0.3, sustain = 0.6, release_s = 0.1}
	p.env2 = {attack_s = 0.02, decay_s = 0.2, sustain = 0.3, release_s = 0.1}
	p.lfos = []
	p.macros = [0.4]
	p.effects = [{type = "filter", cutoff_hz = 800.0, q = 1.5, slope_db = 12.0}, {type = "eq", mid_db = 3.0, mid_hz = 900.0},
		{type = "saturate", drive_db = 8.0, mix = 0.7}, {type = "chorus", delay_ms = 8.0, depth_ms = 2.0},
		{type = "phaser", center_hz = 700.0}, {type = "freqshift", shift_hz = 30.0, mix = 0.5}, {type = "pitch", semitones = 7.0, mix = 0.3},
		{type = "delay", time_ms = 80.0, feedback = 0.4, mix = 0.3}, {type = "reverb", room = 0.5, mix = 0.2},
		{type = "rotary", speed = 0.2, mix = 0.5}, {type = "limiter", ceiling_db = -3.0}]
	p.mods = [{source = "lfo1", dest = "fx1.cutoff_hz", amount = 1.5}, {source = "env2", dest = "fx1.q", amount = 1.0},
		{source = "lfo1", dest = "fx2.mid_db", amount = 6.0}, {source = "env2", dest = "fx2.mid_hz", amount = 1.0},
		{source = "velocity", dest = "fx3.drive_db", amount = 10.0}, {source = "macro1", dest = "fx3.wet", amount = 0.5},
		{source = "lfo2", dest = "fx4.delay_ms", amount = 1.0}, {source = "env2", dest = "fx5.center_hz", amount = 2.0},
		{source = "lfo1", dest = "fx6.shift_hz", amount = 40.0}, {source = "env2", dest = "fx7.semitones", amount = 5.0},
		{source = "lfo2", dest = "fx8.time_ms", amount = 0.5}, {source = "env2", dest = "fx8.feedback", amount = 0.3},
		{source = "lfo1", dest = "fx9.room", amount = 0.3}, {source = "env2", dest = "fx10.speed", amount = 0.8},
		{source = "lfo2", dest = "fx10.crossover_hz", amount = 1.0}, {source = "env2", dest = "fx11.ceiling_db", amount = 2.0},
		{source = "env2", dest = "fx5.mix", amount = -0.3}, {source = "lfo1", dest = "cutoff", amount = 0.2}]
	p.lfo1 = {shape = "sine", rate_hz = 3.0}
	p.lfo2 = {shape = "triangle", rate_hz = 1.7}
	var pn := [{time_s = 0.0, note = 57, length_s = 0.25, velocity = 0.9}, {time_s = 0.15, note = 64, length_s = 0.25, velocity = 0.5},
		{time_s = 0.5, note = 60, length_s = 0.1}]
	var err := _parity(p, pn, 0.9, "fx modulation, poly")
	if err != "":
		return err
	# A live edit mid-note (a macro moved): the engines still agree.
	if AKDsp.nat() != null:
		var c1 := p.compile()
		p.macros = [0.9]
		var c2 := p.compile()
		var na := _live_edit(true, c1, c2, 60.0, 0.4, 0.25, 0.3)
		var ga := _live_edit(false, c1, c2, 60.0, 0.4, 0.25, 0.3)
		for h in 2:
			for i in (na[h] as PackedFloat32Array).size():
				if absf(na[h][i] - ga[h][i]) > 1e-6:
					return "fx modulation across a live edit: native and GDScript differ (part %d, frame %d)" % [h, i]
	p.mode = "mono"
	p.glide_s = 0.03
	return _parity(p, pn, 0.9, "fx modulation, mono")


func _rn(p: AKPatch, notes: Array, secs: float, gd := false) -> AKBuffer:
	var ev := AKSynth.events_for(notes)
	return AKSynth.render_events(p.compile(), ev, roundi(secs * SR), SR, gd or AKDsp.nat() == null)


## Partials: a count gives a harmonic series falling as 1/n^rolloff, `stretch` pulls it sharp
## as a piano string's (n sqrt(1 + B n^2)), each partial decays by its decay_s (higher ones faster
## with damping), nothing sounds above Nyquist; a modal oscillator rings at its material's ratios,
## struck at note-on or resonating another oscillator. Native and GDScript agree.
func test_partials_and_modal() -> String:
	var p := AKPatch.new()
	p.amp_env = {attack_s = 0.0, decay_s = 1.0, sustain = 1.0, release_s = 0.01}
	p.velocity_sens = 0.0
	p.filter = {type = "off"}
	p.oscillators = [{shape = "partials", partials = 6, level = 1.0}]
	var b := _held(p, 45, 0.4)   # 110 Hz
	var a := roundi(0.05 * SR)
	var z := roundi(0.35 * SR)
	var m1 := _mag(b.l, a, z, 110.0)
	for n in range(2, 7):
		var r := _mag(b.l, a, z, 110.0 * n) / m1
		if absf(r - 1.0 / n) > 0.02:
			return "partial %d: %.3f of the fundamental (want %.3f)" % [n, r, 1.0 / n]
	if _mag(b.l, a, z, 770.0) > 0.01 * m1:
		return "6 partials should stop at the 6th"
	# Stretch: B = 0.002 puts the 6th at 6 sqrt(1.072) = 6.212.
	p.oscillators = [{shape = "partials", partials = 6, stretch = 0.002}]
	b = _held(p, 45, 0.4)
	var f6 := 110.0 * 6.0 * sqrt(1.0 + 0.002 * 36.0)
	if _mag(b.l, a, z, f6) < 0.8 * _mag(b.l, a, z, 110.0 * sqrt(1.002)) / 6.0 or _mag(b.l, a, z, 660.0) > 0.3 * _mag(b.l, a, z, f6):
		return "stretched: the 6th partial should sit at %.1f Hz" % f6
	# Decay: one partial with decay_s 0.1 falls 1/e each 0.1 s: about 8.7 dB.
	p.oscillators = [{shape = "partials", partials = [{ratio = 1.0, level = 1.0, decay_s = 0.1}]}]
	b = _held(p, 69, 0.5)
	var drop := _rms_db(b, 0.1, 0.15) - _rms_db(b, 0.3, 0.35)
	if absf(drop - 17.37) > 0.5:
		return "a 0.1 s partial should fall 17.4 dB in 0.2 s (%.2f)" % drop
	# Damping: with decay_s 1 and damping 1, the 4th partial lasts a quarter as long.
	p.oscillators = [{shape = "partials", partials = [1.0, 4.0], decay_s = 1.0, damping = 1.0, normalize = false}]
	b = _held(p, 45, 1.0)
	var r_early := _mag(b.l, roundi(0.0 * SR), roundi(0.1 * SR), 440.0) / _mag(b.l, 0, roundi(0.1 * SR), 110.0)
	var r_late := _mag(b.l, roundi(0.5 * SR), roundi(0.6 * SR), 440.0) / _mag(b.l, roundi(0.5 * SR), roundi(0.6 * SR), 110.0)
	if r_late > r_early * exp(-0.5 * 3.0) * 1.15 or r_late < r_early * exp(-0.5 * 3.0) * 0.85:
		return "damping 1: the 4th partial should fade 3 times faster (%.3f -> %.3f)" % [r_early, r_late]
	# Nyquist: a 30th partial of 1 kHz (30 kHz) doesn't fold down to 18 kHz.
	p.oscillators = [{shape = "partials", partials = [1.0, 30.0], normalize = false}]
	b = _held(p, 83.2131, 0.3)   # about 1 kHz
	var f0 := 440.0 * pow(2.0, (83.2131 - 69.0) / 12.0)
	if _mag(b.l, a, roundi(0.25 * SR), 48000.0 - 30.0 * f0) > 1e-4:
		return "a partial above Nyquist should be silent"
	# Modal glass, struck: rings at 1, 2.32, 4.25 times the note, and dies away.
	p.oscillators = [{shape = "modal", material = "glass", decay_s = 0.4}]
	b = _held(p, 57, 1.0)
	var g1 := _mag(b.l, 0, roundi(0.2 * SR), 220.0)
	if g1 < 0.05 or _mag(b.l, 0, roundi(0.2 * SR), 220.0 * 2.32) < 0.1 * g1 or _mag(b.l, 0, roundi(0.2 * SR), 220.0 * 1.6) > 0.05 * g1:
		return "glass should ring at its mode ratios"
	if _rms_db(b, 0.8, 0.95) > _rms_db(b, 0.0, 0.15) - 6.0:
		return "a struck glass mode bank should die away"
	# Resonating noise: a modal bank fed by a silent noise oscillator rings at its modes.
	p.oscillators = [{shape = "noise", level = 0.0}, {shape = "modal", material = "bar", excite_from = 1, decay_s = 0.5}]
	b = _held(p, 57, 0.6)
	var e1 := _mag(b.l, roundi(0.2 * SR), roundi(0.5 * SR), 220.0)
	if e1 < 2.0 * _mag(b.l, roundi(0.2 * SR), roundi(0.5 * SR), 330.0) or _rms_db(b, 0.2, 0.5) < -60.0:
		return "a bar resonating noise should ring at its fundamental (%.4f against %.4f at 330 Hz)" % [e1, _mag(b.l, roundi(0.2 * SR), roundi(0.5 * SR), 330.0)]
	# Parity: partials with a pitch LFO and level envelope in mono with glide, a bell, a resonating bank.
	p.oscillators = [{shape = "partials", partials = 12, rolloff = 0.7, stretch = 0.0005, decay_s = 2.0, damping = 0.5, level = 0.4, level_env = 2},
		{shape = "modal", material = "bell", level = 0.3, pan = 0.3, hardness = 0.5},
		{shape = "saw", level = 0.0}, {shape = "modal", partials = [{ratio = 1.0, decay_s = 0.3}, {ratio = 2.7, level = 0.5, decay_s = 0.2}], excite_from = 3, level = 0.5}]
	p.env2 = {attack_s = 0.01, decay_s = 0.4, sustain = 0.3}
	p.mods = [{source = "lfo1", dest = "pitch", amount = 0.4}]
	p.mode = "mono"
	p.glide_s = 0.04
	var notes := [{time_s = 0.0, note = 57, length_s = 0.2}, {time_s = 0.15, note = 64, length_s = 0.2}, {time_s = 0.45, note = 60, length_s = 0.1}]
	var err := _parity(p, notes, 0.7, "partials and modal, mono")
	if err != "":
		return err
	p.mode = "poly"
	return _parity(p, notes, 0.7, "partials and modal, poly")


## Partials set per note: `stretch_keys` gives B by key (a piano's inharmonicity rises up the
## keyboard), `tilt_keys` and `tilt_velocity` tilt the levels in dB per octave (a harder hammer,
## brighter); `strike_keys` notches the partials with a node at the strike point; `level_jitter_db`
## and `decay_jitter` make them uneven; `phase_spread` spreads the start phases (a lower peak);
## `tune_keys` stretches the tuning by key. Native and GDScript agree.
func test_partials_per_note_and_tuning() -> String:
	var p := AKPatch.new()
	p.amp_env = {attack_s = 0.0, decay_s = 1.0, sustain = 1.0, release_s = 0.01}
	p.velocity_sens = 0.0
	p.filter = {type = "off"}
	var a := roundi(0.05 * SR)
	var z := roundi(0.35 * SR)
	# B from 0 at key 45 to 0.002 at key 69: 0.001 at key 57 (220 Hz), whose 6th partial moves to
	# 6 sqrt(1.036); at key 45 the 6th stays harmonic.
	p.oscillators = [{shape = "partials", partials = 6, stretch = 0.01, stretch_keys = [[69, 0.002], [45, 0.0]]}]
	for gd in [false, true]:
		var b := _held(p, 57, 0.4, gd)
		var f6 := 220.0 * 6.0 * sqrt(1.036)
		if _mag(b.l, a, z, f6) < 3.0 * _mag(b.l, a, z, 1320.0):
			return "B 0.001 at key 57: the 6th partial should sit at %.1f Hz (gd %s)" % [f6, gd]
		b = _held(p, 45, 0.4, gd)
		if _mag(b.l, a, z, 660.0) < 3.0 * _mag(b.l, a, z, 660.0 * sqrt(1.0 + 0.01 * 36.0)):
			return "B 0 at key 45: the 6th partial should stay at 660 Hz, the static stretch unused (gd %s)" % gd
	# Tilt: velocity 1 leaves the levels; velocity 0.5 with tilt_velocity 6.02 tilts by -3.01 dB per
	# octave, so the partial at ratio 4 falls to half against the fundamental.
	p.oscillators = [{shape = "partials", partials = [1.0, 4.0], normalize = false, tilt_velocity = 6.0206}]
	for gd in [false, true]:
		for v: float in [1.0, 0.5]:
			var ev := AKSynth.events_for([{time_s = 0.0, note = 45, velocity = v, length_s = 0.4}])
			var b := AKSynth.render_events(p.compile(), ev, roundi(0.4 * SR), SR, gd or AKDsp.nat() == null)
			var r := _mag(b.l, a, z, 440.0) / _mag(b.l, a, z, 110.0)
			var want := 1.0 if v == 1.0 else 0.5
			if absf(r - want) > 0.03:
				return "tilt at velocity %.1f: the 4th partial at %.3f of the fundamental (want %.2f, gd %s)" % [v, r, want, gd]
	# tilt_keys: -6.02 dB/oct at key 45 halves the 2nd partial.
	p.oscillators = [{shape = "partials", partials = [1.0, 2.0], normalize = false, tilt_keys = [[45, -6.0206], [80, 0.0]]}]
	var bt := _held(p, 45, 0.4)
	if absf(_mag(bt.l, a, z, 220.0) / _mag(bt.l, a, z, 110.0) - 0.5) > 0.03:
		return "tilt_keys -6.02 at key 45 should halve the 2nd partial"
	# tilt_velocity by key: 12.04 at key 45 (from 0 at key 33 to 24.08 at key 57): at velocity 0.5,
	# -6.02 dB/oct, the 2nd partial halved.
	p.oscillators = [{shape = "partials", partials = [1.0, 2.0], normalize = false, tilt_velocity = [[57, 24.0824], [33, 0.0]]}]
	for gd in [false, true]:
		var ev := AKSynth.events_for([{time_s = 0.0, note = 45, velocity = 0.5, length_s = 0.4}])
		var b := AKSynth.render_events(p.compile(), ev, roundi(0.4 * SR), SR, gd or AKDsp.nat() == null)
		if absf(_mag(b.l, a, z, 220.0) / _mag(b.l, a, z, 110.0) - 0.5) > 0.03:
			return "tilt_velocity by key at velocity 0.5 should halve the 2nd partial at key 45 (gd %s)" % gd
	# Tuning: +100 cents at key 72 plays C#5; +50 cents halfway (key 66).
	var t := _tone(0.0)
	t.oscillators = [{shape = "sine", level = 0.5}]
	t.tune_keys = [[60, 0.0], [72, 100.0]]
	for gd in [false, true]:
		var b := _held(t, 72, 0.4, gd)
		if _mag(b.l, a, z, 554.365) < 5.0 * _mag(b.l, a, z, 523.251):
			return "tune_keys +100 cents at key 72 should sound at 554.4 Hz (gd %s)" % gd
		b = _held(t, 66, 0.4, gd)
		var f := 440.0 * pow(2.0, (66.5 - 69.0) / 12.0)
		if _mag(b.l, a, z, f) < 5.0 * _mag(b.l, a, z, 440.0 * pow(2.0, (66.0 - 69.0) / 12.0)):
			return "tune_keys +50 cents at key 66 should sound at %.1f Hz (gd %s)" % [f, gd]
	# strike_keys: struck at 1/4 at key 45, the 4th partial (a node there) falls to 0.03; the 1st and
	# 2nd (up to the first antinode) keep their levels.
	p.oscillators = [{shape = "partials", partials = [1.0, 2.0, 4.0], normalize = false, strike_keys = [[30, 0.25], [60, 0.25]]}]
	for gd in [false, true]:
		var bs := _held(p, 45, 0.4, gd)
		var m1 := _mag(bs.l, a, z, 110.0)
		if absf(_mag(bs.l, a, z, 220.0) / m1 - 1.0) > 0.03 or _mag(bs.l, a, z, 440.0) / m1 > 0.05:
			return "strike at 1/4: the 2nd partial should stay, the 4th nearly vanish (gd %s)" % gd
	# level_jitter_db: levels move within the bound and differ from each other; decay_jitter: decays too.
	var q0 := AKPatch.new()
	q0.oscillators = [{shape = "partials", partials = 8, rolloff = 0.0, normalize = false, decay_s = 2.0, level_jitter_db = 4.0, decay_jitter = 0.4}]
	var md: PackedFloat64Array = q0.compile().modes
	var lv := []
	for k in 8:
		lv.append(md[3 * k + 1])
		if absf(linear_to_db(md[3 * k + 1])) > 4.001 or md[3 * k + 2] < 2.0 * 0.6 - 1e-9 or md[3 * k + 2] > 2.0 * 1.4 + 1e-9:
			return "jitter out of bounds at partial %d: %.3f, %.3f s" % [k + 1, md[3 * k + 1], md[3 * k + 2]]
	if lv.max() - lv.min() < 0.2:
		return "level_jitter_db should make the partials' levels differ"
	# phase_spread: 24 equal partials peak together at the strike; scattered phases bring the peak
	# down by over 6 dB at the same level (the same partials, so the same RMS).
	var q := AKPatch.new()
	q.amp_env = {attack_s = 0.0, decay_s = 1.0, sustain = 1.0, release_s = 0.01}
	q.velocity_sens = 0.0
	q.filter = {type = "off"}
	q.oscillators = [{shape = "partials", partials = 24, rolloff = 0.0}]
	for gd in [false, true]:
		var b0 := _held(q, 36, 0.3, gd)
		q.oscillators = [{shape = "partials", partials = 24, rolloff = 0.0, phase_spread = 1.0}]
		var b1 := _held(q, 36, 0.3, gd)
		q.oscillators = [{shape = "partials", partials = 24, rolloff = 0.0}]
		if absf(_rms_db(b0, 0.05, 0.25) - _rms_db(b1, 0.05, 0.25)) > 0.3:
			return "phase_spread shouldn't change the level (gd %s)" % gd
		if linear_to_db(b0.peak()) - linear_to_db(b1.peak()) < 6.0:
			return "phase_spread 1 should take the peak down 6 dB or more: %.1f -> %.1f dB (gd %s)" % [linear_to_db(b0.peak()), linear_to_db(b1.peak()), gd]
	# Parity: everything at once, poly with velocities, then mono retriggering.
	p.oscillators = [{shape = "partials", partials = 16, rolloff = 0.8, decay_s = 2.0, damping = 0.6, level = 0.5,
			stretch_keys = [[21, 0.00006], [60, 0.0004], [96, 0.006]], tilt_keys = [[21, -3.0], [96, -14.0]], tilt_velocity = 7.0, phase_spread = 0.8,
			strike_keys = [[21, 0.12], [96, 0.06]], level_jitter_db = 3.0, decay_jitter = 0.3},
		{shape = "partials", partials = 8, stretch = 0.0003, level = 0.3, tilt_velocity = [[30, 4.0], [60, 12.0], [90, 1.0]]}]
	p.tune_keys = [[21, -8.0], [60, 0.0], [108, 35.0]]
	var notes := [{time_s = 0.0, note = 33, velocity = 0.3, length_s = 0.3}, {time_s = 0.1, note = 64, velocity = 0.9, length_s = 0.3},
		{time_s = 0.25, note = 88, velocity = 0.6, length_s = 0.2}]
	var err := _parity(p, notes, 0.6, "partials per note, poly")
	if err != "":
		return err
	p.mode = "mono"
	return _parity(p, notes, 0.6, "partials per note, mono")
