# SPDX-License-Identifier: Apache-2.0
# Phase 5: the patch panels, the scope and spectrum, the preset browser, and
# the gate: an instrument built from scratch in the lab, through its
# controls, without writing a .tres by hand.
extends RefCounted

const OUT := "user://test_patch_editor/"
const SR := 48000


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _lab() -> AKSynthLab:
	var lab := AKSynthLab.new()
	_tree().root.add_child(lab)
	lab.set_save_dir(OUT)
	return lab


func _done(lab: AKSynthLab) -> void:
	lab.router.all_notes_off()
	lab.queue_free()


## The first Button under `n` whose text is `text`.
func _button(n: Node, text: String) -> Button:
	for c in n.get_children():
		if c is Button and not (c is OptionButton) and (c as Button).text == text:
			return c
		var b := _button(c, text)
		if b:
			return b
	return null


## Pick `value` in the menu bound to `path`, as a click would.
func _pick(ed: AKPatchEditor, path: String, label: String) -> String:
	var ob := ed.controls().get(path) as OptionButton
	if ob == null:
		return "no menu for %s" % path
	for i in ob.item_count:
		if ob.get_item_text(i) == label:
			ob.select(i)
			ob.item_selected.emit(i)
			return ""
	return "menu %s has no item %s" % [path, label]


## Move the slider bound to `path` to `v`, as a drag would.
func _drag(ed: AKPatchEditor, path: String, v: float) -> String:
	var s := ed.controls().get(path) as AKParamSlider
	if s == null:
		return "no slider for %s (have %s)" % [path, ed.controls().keys()]
	s.set_value_from_user(v)
	return ""


func _click(n: Node, text: String) -> String:
	var b := _button(n, text)
	if b == null:
		return "no button %s" % text
	b.pressed.emit()
	return ""


## Spectral centroid (Hz) of `n` samples from `at`.
func _centroid(m: PackedFloat32Array, at: int, n := 4096) -> float:
	var db := AKSpectrum.magnitudes_db(m.slice(at, at + n), n)
	var num := 0.0
	var den := 0.0
	for k in range(1, db.size()):
		var mag := pow(10.0, db[k] / 20.0)
		num += mag * AKSpectrum.bin_hz(k, n, SR)
		den += mag
	return num / maxf(den, 1e-12)


## A value as text, typed and untyped arrays alike.
func _text(v: Variant) -> String:
	if v is Array:
		return "[" + ", ".join(v.map(func(e: Variant) -> String: return var_to_str(e))) + "]"
	return var_to_str(v)


func _mono(b: AKBuffer) -> PackedFloat32Array:
	var m := PackedFloat32Array()
	m.resize(b.frames())
	for i in m.size():
		m[i] = 0.5 * (b.l[i] + b.r[i])
	return m


# ------------------------------------------------------------------ controls

func test_param_slider_maps_and_types() -> String:
	var s := AKParamSlider.make("Cutoff", 20.0, 20000.0, 1000.0, {log = true, unit = " Hz"})
	if absf(s.to_position(632.456) - 0.5) > 1e-3:
		return "a log slider's middle should be the geometric mean (%.4f)" % s.to_position(632.456)
	for p in [0.0, 0.25, 0.7, 1.0]:
		if absf(s.to_position(s.from_position(p)) - p) > 1e-9:
			return "position %.2f doesn't round-trip" % p
	var got := []
	s.changed.connect(func(v: float) -> void: got.append(v))
	s._typed("440 Hz")
	s._typed("not a number")
	s._typed("25000")   # typed values may leave the slider's range
	if got != [440.0, 25000.0]:
		return "typed values: %s" % [got]
	var i := AKParamSlider.make("Voices", 1.0, 7.0, 3.0, {integer = true})
	i.set_value_from_user(4.4)
	if i.get_value() != 4.0:
		return "an integer slider should round (%s)" % i.get_value()
	s.free()
	i.free()
	return ""


func test_editor_paths_undo_and_links() -> String:
	var ed := AKPatchEditor.new()
	var p := AKPatch.new()
	ed.edit(p)
	if ed.get_param("filter.cutoff_hz") != 18000.0 or ed.get_param("oscillators.0.cents") != 0.0 or ed.get_param("env2.curve") != "exp":
		return "get_param should fill defaults: %s %s %s" % [ed.get_param("filter.cutoff_hz"), ed.get_param("oscillators.0.cents"), ed.get_param("env2.curve")]
	var before := var_to_str(p.describe())
	ed.set_param("filter.cutoff_hz", 900.0)
	ed.set_param("filter.cutoff_hz", 700.0)   # a drag: merged into one action
	ed.set_param("unison", 3)
	if p.filter.cutoff_hz != 700.0 or p.unison != 3:
		return "edits didn't land: %s %d" % [p.filter, p.unison]
	ed.undo_last()
	ed.undo_last()
	if var_to_str(p.describe()) != before:
		return "two undos (one per edit, the drag merged) should restore the patch"
	ed.redo_last()
	if p.filter.cutoff_hz != 700.0:
		return "redo should bring back the drag's last value (%s)" % p.filter.cutoff_hz
	# Removing an oscillator renumbers links and drops rows aimed at it.
	ed.add_oscillator({shape = "sine", level = 0.0})
	ed.add_oscillator({shape = "sine", level = 0.0})
	ed.set_param("oscillators.0.fm_from", 3)
	ed.set_param("oscillators.0.fm_index", 2.0)
	ed.set_param("oscillators.2.sync_to", 2)
	ed.add_mod("lfo1", "osc2.pitch", 1.0)
	ed.add_mod("env2", "osc3.fm", 2.0)
	ed.remove_oscillator(1)
	if p.oscillators.size() != 2 or int(p.oscillators[0].fm_from) != 2 or p.oscillators[1].has("sync_to"):
		return "links after removing oscillator 2: %s" % [p.oscillators]
	if p.mods.size() != 1 or p.mods[0].dest != "osc2.fm":
		return "matrix after removing oscillator 2: %s" % [p.mods]
	ed.undo_last()
	if p.oscillators.size() != 3 or p.mods.size() != 2:
		return "undoing the removal should restore oscillators and rows together"
	# Effects: add, reorder, remove.
	ed.add_effect("eq")
	ed.add_effect("chorus")
	ed.move_effect(1, -1)
	if p.effects.map(func(e: Dictionary) -> String: return e.type) != ["chorus", "eq"]:
		return "effect order: %s" % [p.effects]
	if p.effects[0].rate_hz != AKStreamFx.DEFAULTS.chorus.rate_hz:
		return "a new effect should carry its defaults"
	ed.remove_effect(0)
	if p.effects.size() != 1:
		return "remove effect"
	# The patch must still compile cleanly.
	if p.compile().osc.size() != 3:
		return "the edited patch should compile"
	ed.free()
	return ""


func test_panels_follow_the_patch() -> String:
	var ed := AKPatchEditor.new()
	var p := AKPatchLib.preset(&"sync_lead")
	ed.edit(p)
	var c := ed.controls()
	for path in ["oscillators.0.shape", "oscillators.1.sync_to", "filter.resonance", "amp_env.attack_s", "env2.curve",
			"lfo1.rate_hz", "mods.0.amount", "polyphony", "seed"]:
		if not c.has(path):
			return "no control for %s" % path
	if c.has("filter.q"):
		return "a ladder filter has resonance, not Q"
	if absf((c["filter.cutoff_hz"] as AKParamSlider).get_value() / float(p.filter.cutoff_hz) - 1.0) > 0.005:
		return "the cutoff slider should show the patch's value (%s vs %s)" % [(c["filter.cutoff_hz"] as AKParamSlider).get_value(), p.filter.cutoff_hz]
	# A menu edit rebuilds: switching to an SVF shows Q and slope.
	var err := _pick(ed, "filter.type", "lowpass")
	if err != "":
		return err
	ed.rebuild()
	c = ed.controls()
	if not c.has("filter.q") or not c.has("filter.slope_db") or c.has("filter.resonance"):
		return "after switching to lowpass the filter panel should show Q and slope"
	# Matrix destinations name each oscillator.
	var d := ed.mod_destinations()
	if not d.has("osc2.pitch") or not d.has("osc.position") or d.has("osc3.pitch"):
		return "matrix destinations for two oscillators: %s" % [d]
	# Effect panels: one slider per setting.
	ed.add_effect("phaser")
	ed.rebuild()
	for k in AKStreamFx.DEFAULTS.phaser:
		if not ed.controls().has("effects.%d.%s" % [p.effects.size() - 1, k]):
			return "the phaser panel lacks %s" % k
	ed.free()
	return ""


## The panels for phases 2-4: filter 2 and routing, macros, a pd oscillator, operator fields,
## extra envelopes in every mode, the matrix's via and new destinations.
func test_newer_fields_have_panels() -> String:
	var ed := AKPatchEditor.new()
	var p := AKPatch.new()
	p.oscillators = [{shape = "pd", pd_wave = "saw_pulse", pd_amount = 0.3, level_env = 4, shape_env = 5},
		{shape = "sine", level = 0.0, ratio = 2.0, fm = [{from = 1, index = 1.0}], level_env = 5}]
	p.filter2 = {type = "highpass", cutoff_hz = 300.0}
	p.macros = [0.5]
	p.envelopes = [{stages = [{time_s = 0.01, level = 1.0}, {time_s = 0.4, level = 0.2}], sustain = 1},
		{mode = "cz", kind = "dcw", steps = [[100, 90], [60, 10], [60, 0]], sustain = 1, end = 2}]
	p.mods = [{source = "env5", dest = "cutoff2", amount = 1.0, via = "macro1"}, {source = "env4", dest = "q", amount = 0.5}]
	ed.edit(p)
	var c := ed.controls()
	for path in ["filter2.type", "filter2.cutoff_hz", "filter_routing", "macros.0", "macros.3", "oscillators.0.pd_wave",
			"oscillators.0.pd_wave2", "oscillators.0.pd_window", "oscillators.0.pd_amount", "oscillators.0.filter",
			"oscillators.1.level_env", "oscillators.1.ratio", "oscillators.1.fm.0.index", "oscillators.1.fm.0.from",
			"envelopes.0.stages.1.time_s", "envelopes.0.stages.1.curve", "envelopes.0.sustain", "envelopes.1.kind",
			"envelopes.1.steps.2.0", "envelopes.1.end", "mods.0.via"]:
		if not c.has(path):
			return "no control for %s" % path
	if absf((c["macros.0"] as AKParamSlider).get_value() - 0.5) > 1e-6:
		return "macro 1 should show 0.5"
	if (c["macros.0"] as AKParamSlider)._label.text != "Macro 1":
		return "an unnamed macro reads Macro 1"
	# Named macros (a Flavor sound's) show their names.
	AKPatch.set_macro_names(p, ["Glassy", "Less Drenched"])
	ed.edit(p)
	c = ed.controls()
	if (c["macros.0"] as AKParamSlider)._label.text != "Glassy" or (c["macros.1"] as AKParamSlider)._label.text != "Less Drenched" \
			or (c["macros.2"] as AKParamSlider)._label.text != "Macro 3":
		return "the macros should show their names"
	if not ed.mod_destinations().has("cutoff2") or not ed.mod_destinations().has("env4.time") or ed.mod_destinations().has("env5.time"):
		return "destinations: cutoff2 and env4.time (a stages envelope), not env5.time (cz): %s" % [ed.mod_destinations()]
	# The picture of a non-ADSR envelope comes from the engine: up to full at once, down to 0.2 by 0.4 s.
	var curve := ed.env_curve(p.envelopes[0])
	if curve.size() != 160 or absf(maxf(curve[0], curve[1]) - 1.0) > 0.05 or absf(curve[40] - 0.2) > 0.05:
		return "stages picture: %s .. %s" % [curve.slice(0, 4), curve[40]]
	# A macro slider writes the whole array.
	var err := _drag(ed, "macros.2", 0.75)
	if err != "":
		return err
	if p.macros.size() != 4 or absf(float(p.macros[2]) - 0.75) > 1e-3 or absf(float(p.macros[0]) - 0.5) > 1e-6:
		return "macros after a drag: %s" % [p.macros]
	# Switching a mode starts from that mode's template, as one undoable edit.
	ed.set_env_mode("env2", "cz")
	if String(p.env2.get("mode", "")) != "cz" or (p.env2.steps as Array).size() != 3:
		return "env2 as cz: %s" % [p.env2]
	ed.undo_last()
	if p.env2.has("mode"):
		return "undo should bring back env2's ADSR"
	# Removing env4 renumbers env5 and drops what read env4.
	ed.remove_envelope(0)
	if p.envelopes.size() != 1 or p.oscillators[0].has("level_env"):
		return "after removing env4: oscillator 1 %s" % [p.oscillators[0]]
	if int(p.oscillators[0].shape_env) != 4 or int(p.oscillators[1].level_env) != 4:
		return "env5 should be env4 now: %s" % [p.oscillators]
	if p.mods.size() != 1 or p.mods[0].source != "env4" or p.mods[0].via != "macro1":
		return "matrix after removing env4: %s" % [p.mods]
	ed.add_envelope()
	if p.envelopes.size() != 2 or AKPatchEditor.env_mode(p.envelopes[1]) != "adsr":
		return "add envelope"
	# Filter 2 off from its menu; the oscillator's route menu goes back to through/around.
	ed.rebuild()
	err = _pick(ed, "filter2.type", "off")
	if err != "":
		return err
	if not p.filter2.is_empty():
		return "filter 2 off should empty it"
	ed.rebuild()
	if ed.controls().has("oscillators.0.filter") or not ed.controls().has("oscillators.0.filtered"):
		return "without filter 2 an oscillator shows through/around"
	# An Op toggle shows operator fields on a plain oscillator.
	p.oscillators = [{shape = "saw"}]
	ed.rebuild()
	if ed.controls().has("oscillators.0.ratio"):
		return "a plain oscillator hides its operator fields"
	ed._show_ops[0] = true
	ed.rebuild()
	if not ed.controls().has("oscillators.0.ratio"):
		return "Op should show the operator fields"
	if p.compile().osc.size() != 1:
		return "the patch should compile"
	ed.free()
	return ""


## Tick or clear the checkbox bound to `path`, as a click would.
func _tick(ed: AKPatchEditor, path: String, on: bool) -> String:
	var cb := ed.controls().get(path) as CheckBox
	if cb == null:
		return "no checkbox for %s" % path
	if cb.button_pressed == on:
		return "the checkbox for %s is already %s" % [path, on]
	cb.button_pressed = on
	return ""


## One edit through the panels as a user makes it: rebuild them (as the editor does after an edit),
## do `act`, check `prop` with `check`, then check that undo restores `prop` and redo brings the edit back.
func _edit(ed: AKPatchEditor, prop: String, act: Callable, check: Callable) -> String:
	ed.rebuild()
	var before := _text(ed.patch.get(prop))
	var err: String = act.call()
	if err != "":
		return err
	var after := _text(ed.patch.get(prop))
	if after == before:
		return "%s didn't change" % prop
	err = check.call()
	if err != "":
		return err
	ed.undo_last()
	if _text(ed.patch.get(prop)) != before:
		return "undo should restore %s: %s (want %s)" % [prop, _text(ed.patch.get(prop)), before]
	ed.redo_last()
	if _text(ed.patch.get(prop)) != after:
		return "redo should bring back %s" % prop
	return ""


## `want` as an error unless `ok`.
func _ok(ok: bool, want: String) -> String:
	return "" if ok else want


## The older settings (stacks, noise color, phase, FM mode, the arpeggiator and tempo, LFO sync,
## phase, free and drawn shapes, via2, the comb, pre-filter, diode and saturation, voice slots,
## slop, key levels, the quality switches, effect dry/wet and the delay's sync, mode and spread):
## each set through its control, undoable, and the patch still plays.
func test_older_settings_have_controls() -> String:
	var ed := AKPatchEditor.new()
	var p := AKPatch.new()
	p.oscillators = [{shape = "saw", level = 0.6}, {shape = "noise", level = 0.1}, {shape = "sine", level = 0.0}]
	p.mode = "mono"
	p.unison = 2
	p.lfo1 = {shape = "custom", rate_hz = 2.0, points = [0.0, 1.0, -1.0, 0.5]}
	p.mods = [{source = "lfo1", dest = "pitch", amount = 0.1, via = "mod_wheel"}]
	p.effects = [{type = "delay", time_ms = 250.0, feedback = 0.35, damp_hz = 4000.0, mix = 0.3}, {type = "stutter", mix = 0.0}]
	ed.edit(p)
	# Building the panels writes nothing: unset keys show the engine's defaults.
	var shown := var_to_str(p.describe())
	ed.rebuild()
	if var_to_str(p.describe()) != shown:
		return "building the panels shouldn't change the patch"
	var c := ed.controls()
	if (c["arp.on"] as OptionButton).get_item_text((c["arp.on"] as OptionButton).selected) != "off" or c.has("arp.mode"):
		return "without arp the panel shows it off, and nothing else"
	if absf((c["tempo_bpm"] as AKParamSlider).get_value() - 120.0) > 1e-6 or (c["comb#on"] as OptionButton).selected != 0:
		return "tempo should show 120, the comb off"
	if (c["oscillators.0.phase#on"] as CheckBox).button_pressed or (c["filter.sat_gain_db#on"] as CheckBox).button_pressed:
		return "unset optional keys should show unticked"
	var steps := [
		["oscillators", func() -> String: return _drag(ed, "oscillators.0.stack", 5.0), func() -> String: return _ok(int(p.oscillators[0].stack) == 5, "stack 5")],
		["oscillators", func() -> String: return _drag(ed, "oscillators.0.stack_cents", 25.0), func() -> String: return _ok(float(p.oscillators[0].stack_cents) == 25.0, "stack_cents")],
		["oscillators", func() -> String: return _tick(ed, "oscillators.0.phase#on", true), func() -> String: return _ok(p.oscillators[0].has("phase"), "phase set")],
		["oscillators", func() -> String: return _pick(ed, "oscillators.1.color", "pink (-3 dB/oct)"), func() -> String: return _ok(p.oscillators[1].color == "pink", "pink noise")],
		["unison_pitch", func() -> String: return _drag(ed, "unison_pitch", 12.0), func() -> String: return _ok(p.unison_pitch == 12.0, "unison_pitch")],
		["note_priority", func() -> String: return _pick(ed, "note_priority", "high"), func() -> String: return _ok(p.note_priority == "high", "priority")],
		["retrigger_from_zero", func() -> String: return _tick(ed, "retrigger_from_zero", true), func() -> String: return _ok(p.retrigger_from_zero, "retrigger")],
		["tempo_bpm", func() -> String: return _drag(ed, "tempo_bpm", 100.0), func() -> String: return _ok(p.tempo_bpm == 100.0, "tempo")],
		["arp", func() -> String: return _pick(ed, "arp.on", "on"), func() -> String: return _ok(_text(p.arp) == _text({mode = "up"}), "arp on: %s" % [p.arp])],
		["arp", func() -> String: return _pick(ed, "arp.mode", "updown"), func() -> String: return _ok(p.arp.mode == "updown", "arp mode")],
		["arp", func() -> String: return _drag(ed, "arp.octaves", 2.0), func() -> String: return _ok(int(p.arp.octaves) == 2, "arp octaves")],
		["arp", func() -> String: return _pick(ed, "arp.rate", "1/8."), func() -> String: return _ok(p.arp.rate == "1/8.", "arp rate")],
		["arp", func() -> String: return _drag(ed, "arp.gate", 0.6), func() -> String: return _ok(absf(float(p.arp.gate) - 0.6) < 1e-3, "arp gate")],
		["lfo1", func() -> String: return _pick(ed, "lfo1.rate_sync", "1/4"), func() -> String: return _ok(p.lfo1.rate_sync == "1/4", "rate_sync")],
		["lfo1", func() -> String: return _drag(ed, "lfo1.phase", 0.25), func() -> String: return _ok(absf(float(p.lfo1.phase) - 0.25) < 1e-3, "lfo phase")],
		["lfo1", func() -> String: return _tick(ed, "lfo1.free", true), func() -> String: return _ok(bool(p.lfo1.free), "lfo free")],
		["lfo1", func() -> String:
			var strip := ed.controls().get("lfo1.points") as AKPointsStrip
			if strip == null:
				return "no points strip"
			strip.paint(0.1, -1.0)
			strip.paint(0.9, 0.8)   # a stroke across: the points between are joined
			strip.finish()
			return "",
			func() -> String: return _ok(_text(p.lfo1.points) == _text([-1.0, -0.4, 0.2, 0.8]), "drawn points: %s" % [p.lfo1.points])],
		["lfo1", func() -> String: return _drag(ed, "lfo1.points#count", 8.0), func() -> String: return _ok((p.lfo1.points as Array).size() == 8 and float(p.lfo1.points[7]) == 0.8 and float(p.lfo1.points[0]) == -1.0, "8 points: %s" % [p.lfo1.points])],
		["lfo1", func() -> String: return _pick(ed, "lfo1.interp", "stepped"), func() -> String: return _ok(p.lfo1.interp == "step", "interp")],
		["lfo1", func() -> String: return _tick(ed, "lfo1.once", true), func() -> String: return _ok(bool(p.lfo1.once), "once")],
		["mods", func() -> String: return _pick(ed, "mods.0.via2", "×velocity"), func() -> String: return _ok(p.mods[0].via2 == "velocity", "via2")],
		["comb", func() -> String: return _pick(ed, "comb#on", "on"), func() -> String: return _ok(_text(p.comb) == _text({feedback = 0.9}), "comb on: %s" % [p.comb])],
		["comb", func() -> String: return _drag(ed, "comb.semitones", 12.0), func() -> String: return _ok(float(p.comb.semitones) == 12.0, "comb semitones")],
		["comb", func() -> String: return _tick(ed, "comb.damp_hz#on", true), func() -> String: return _ok(float(p.comb.damp_hz) == 4000.0, "comb damping")],
		["comb", func() -> String: return _drag(ed, "comb.damp_track", 0.5), func() -> String: return _ok(float(p.comb.damp_track) == 0.5, "damp track")],
		["comb", func() -> String: return _drag(ed, "comb.feedback", 0.95), func() -> String: return _ok(absf(float(p.comb.feedback) - 0.95) < 1e-3, "comb feedback")],
		["pre_filter", func() -> String: return _tick(ed, "pre_filter.lowpass_hz#on", true), func() -> String: return _ok(float(p.pre_filter.lowpass_hz) == 8000.0, "pre low-pass")],
		["pre_filter", func() -> String: return _drag(ed, "pre_filter.highpass_hz", 120.0), func() -> String: return _ok(absf(float(p.pre_filter.highpass_hz) - 120.0) < 0.5, "pre high-pass")],
		["filter", func() -> String: return _tick(ed, "filter.diode", true), func() -> String: return _ok(bool(p.filter.diode), "diode")],
		["filter", func() -> String: return _tick(ed, "filter.damping#on", true), func() -> String: return _ok(p.filter.has("damping"), "damping")],
		["filter", func() -> String: return _tick(ed, "filter.sat_gain_db#on", true), func() -> String: return _ok(float(p.filter.sat_gain_db) == 12.0, "saturation")],
		["filter", func() -> String: return _drag(ed, "filter.sat_ceiling", 0.5), func() -> String: return _ok(absf(float(p.filter.sat_ceiling) - 0.5) < 1e-3, "ceiling")],
		["filter", func() -> String: return _pick(ed, "filter.sat_curve", "tanh (softer knee)"), func() -> String: return _ok(p.filter.sat_curve == "tanh", "sat curve")],
		["voice_pan", func() -> String: return _click(ed, "+ slot"), func() -> String: return _ok(_text(p.voice_pan) == "[0.0]", "a slot: %s" % [p.voice_pan])],
		["voice_pan", func() -> String: return _drag(ed, "voice_pan.0", -0.5), func() -> String: return _ok(float(p.voice_pan[0]) == -0.5, "slot pan")],
		["slop", func() -> String: return _drag(ed, "slop.pitch_cents", 8.0), func() -> String: return _ok(_text(p.slop) == _text({pitch_cents = 8.0}), "slop: %s" % [p.slop])],
		["key_levels", func() -> String: return _click(ed, "+ key point"), func() -> String: return _ok(_text(p.key_levels) == "[[36, 0.0]]", "key point: %s" % [p.key_levels])],
		["key_levels", func() -> String: return _drag(ed, "key_levels.0.1", -6.0), func() -> String: return _ok(float(p.key_levels[0][1]) == -6.0, "key dB")],
		["nyquist_clamp", func() -> String: return _tick(ed, "nyquist_clamp", true), func() -> String: return _ok(p.nyquist_clamp, "nyquist")],
		["band_limited_sync", func() -> String: return _tick(ed, "band_limited_sync", true), func() -> String: return _ok(p.band_limited_sync, "bl sync")],
		["sinc_blep", func() -> String: return _tick(ed, "sinc_blep", true), func() -> String: return _ok(p.sinc_blep, "sinc")],
		["effects", func() -> String: return _drag(ed, "effects.0.dry", 0.8), func() -> String: return _ok(float(p.effects[0].dry) == 0.8 and not p.effects[0].has("wet"), "dry: %s" % [p.effects[0]])],
		["effects", func() -> String: return _pick(ed, "effects.0.time_sync", "1/8."), func() -> String: return _ok(p.effects[0].time_sync == "1/8.", "time_sync")],
		["effects", func() -> String: return _pick(ed, "effects.0.mode", "ping-pong"), func() -> String: return _ok(p.effects[0].mode == "pingpong", "delay mode")],
		["effects", func() -> String: return _drag(ed, "effects.0.spread_ms", 20.0), func() -> String: return _ok(float(p.effects[0].spread_ms) == 20.0, "spread_ms")],
		["effects", func() -> String: return _pick(ed, "effects.1.rate_sync", "1/16"), func() -> String: return _ok(p.effects[1].rate_sync == "1/16", "stutter sync")],
	]
	# FM mode shows once an oscillator has FM.
	ed.set_param("oscillators.0.fm_from", 3)
	steps.insert(4, ["oscillators", func() -> String: return _pick(ed, "oscillators.0.fm_mode", "pitch (semitones)"),
		func() -> String: return _ok(p.oscillators[0].fm_mode == "pitch", "fm mode")])
	for st: Array in steps:
		var err := _edit(ed, st[0], st[1], st[2])
		if err != "":
			ed.free()
			return "%s: %s" % [st[0], err]
	ed.rebuild()
	if ed.controls().has("lfo1.rate_hz") or ed.controls().has("effects.0.time_ms") or ed.controls().has("effects.1.rate_hz"):
		return "synced, the LFO's rate, the delay's time and the stutter's rate hide"
	# Picking "off (Hz)" erases rate_sync; arp off keeps its settings.
	var err2 := _pick(ed, "lfo1.rate_sync", "off (Hz)")
	if err2 != "" or p.lfo1.has("rate_sync"):
		return "off should erase rate_sync: %s %s" % [err2, p.lfo1]
	ed.rebuild()
	err2 = _pick(ed, "arp.on", "off")
	if err2 != "" or p.arp.get("on", true) != false or p.arp.mode != "updown":
		return "arp off should keep its settings: %s" % [p.arp]
	ed.set_arp(true)
	var buf := AKSynth.render_notes(p, [{time_s = 0.0, note = 60, length_s = 0.4}])
	if buf.peak() < 0.01 or is_nan(buf.peak()):
		ed.free()
		return "the edited patch should play (peak %f)" % buf.peak()
	ed.free()
	return ""


## The engine-expansion settings: drift, key-up envelopes, the formant filter (1 and 2), sample,
## partials, modal and grains oscillators, and effect settings in the matrix.
func test_new_features_have_controls() -> String:
	var ed := AKPatchEditor.new()
	_tree().root.add_child(ed)
	var p := AKPatch.new()
	p.oscillators = [{shape = "saw", level = 0.5}, {shape = "sample", level = 0.5}, {shape = "partials", level = 0.3},
		{shape = "modal", level = 0.3}, {shape = "grains", source = "sample", level = 0.3}, {shape = "cluster", level = 0.3}]
	p.env3 = {stages = [{time_s = 0.01, level = 1.0}, {time_s = 0.2, level = 0.0}]}
	p.effects = [{type = "chorus"}]
	ed.edit(p)
	var shown := var_to_str(p.describe())
	ed.rebuild()
	if var_to_str(p.describe()) != shown:
		ed.queue_free()
		return "building the panels shouldn't change the patch"
	var c := ed.controls()
	for path in ["oscillators.1.sample", "oscillators.1.track", "oscillators.1.start_s", "oscillators.2.partials", "oscillators.2.stretch",
			"oscillators.3.material", "oscillators.3.excite_from", "oscillators.3.hardness", "oscillators.4.sample", "oscillators.4.density",
			"oscillators.4.envelope", "oscillators.4.position_jitter", "oscillators.3.contact_ms", "oscillators.3.rise_s", "oscillators.5.bands", "oscillators.5.count", "oscillators.5.reverse_s", "oscillators.5.blur", "env2.trigger", "env3.trigger"]:
		if not c.has(path):
			ed.queue_free()
			return "no control for %s" % path
	if c.has("oscillators.0.drift") or c.has("drift.rate_hz"):
		ed.queue_free()
		return "an oscillator's drift share and the drift rate show once the patch drifts"
	if absf((c["oscillators.3.decay_s"] as AKParamSlider).get_value() - 0.5) > 1e-6:
		ed.queue_free()
		return "a modal oscillator's decay should show its material's (wood 0.5 s)"
	# The sample picker: the library and project sounds, a pick sets the sound.
	ed._open_sample_picker(1)
	var dlg: AcceptDialog = null
	for ch in ed.get_children():
		if ch is AcceptDialog:
			dlg = ch
	var br: AKSoundBrowser = dlg.find_children("*", "AKSoundBrowser", true, false)[0] if dlg else null
	if br == null or br.entries().is_empty():
		ed.queue_free()
		return "the sample picker should list sounds"
	var snd := String(br.entries()[0].path)
	br.sound_activated.emit(snd)
	if String(p.oscillators[1].get("sample", "")) != snd:
		ed.queue_free()
		return "picking a sound should set the oscillator's sample: %s" % [p.oscillators[1]]
	ed.undo_last()
	if p.oscillators[1].has("sample"):
		ed.queue_free()
		return "undo should clear the picked sound"
	ed.redo_last()
	var steps := [
		["oscillators", func() -> String: return _pick(ed, "oscillators.5.bands", "gong"), func() -> String: return _ok(p.oscillators[5].bands == "gong", "cluster set")],
		["oscillators", func() -> String: ed.set_param("oscillators.5.bands", [[200.0, 0.0, 1.0, 0.0], [900.0, -6.0, 0.4, 0.1]], "band list"); ed.rebuild(); return "", func() -> String: return _ok(p.oscillators[5].bands.size() == 2, "band list")],
		["oscillators", func() -> String: return _drag(ed, "oscillators.5.bands.1.2", 0.2), func() -> String: return _ok(absf(float(p.oscillators[5].bands[1][2]) - 0.2) < 1e-3, "band decay")],
		["drift", func() -> String: return _drag(ed, "drift.cents", 6.0), func() -> String: return _ok(_text(p.drift) == _text({cents = 6.0}), "drift: %s" % [p.drift])],
		["drift", func() -> String: return _drag(ed, "drift.rate_hz", 0.3), func() -> String: return _ok(absf(float(p.drift.rate_hz) - 0.3) < 1e-3, "drift rate")],
		["oscillators", func() -> String: return _drag(ed, "oscillators.0.drift", 0.0), func() -> String: return _ok(float(p.oscillators[0].drift) == 0.0, "osc drift")],
		["env2", func() -> String: return _pick(ed, "env2.trigger", "key up (a release layer)"), func() -> String: return _ok(p.env2.trigger == "release", "env2 trigger")],
		["env3", func() -> String: return _pick(ed, "env3.trigger", "key up (a release layer)"), func() -> String: return _ok(p.env3.trigger == "release", "env3 trigger")],
		["filter", func() -> String: return _pick(ed, "filter.type", "formant"), func() -> String: return _ok(p.filter.type == "formant", "formant")],
		["filter", func() -> String: return _drag(ed, "filter.vowel", 0.5), func() -> String: return _ok(float(p.filter.vowel) == 0.5, "vowel")],
		["filter", func() -> String: return _pick(ed, "filter.formant_set", "soprano"), func() -> String: return _ok(p.filter.formant_set == "soprano", "formant set")],
		["filter", func() -> String: return _drag(ed, "filter.formant_shift", 3.0), func() -> String: return _ok(float(p.filter.formant_shift) == 3.0, "formant shift")],
		["filter", func() -> String: return _drag(ed, "filter.formant_q", 2.0), func() -> String: return _ok(absf(float(p.filter.formant_q) - 2.0) < 1e-3, "formant q")],
		["filter2", func() -> String: return _pick(ed, "filter2.type", "formant"), func() -> String: return _ok(p.filter2.type == "formant", "filter 2 formant")],
		["filter2", func() -> String: return _drag(ed, "filter2.vowel", 0.75), func() -> String: return _ok(float(p.filter2.vowel) == 0.75, "vowel 2")],
		["filter2", func() -> String: return _pick(ed, "filter2.formant_set", "bass"), func() -> String: return _ok(p.filter2.formant_set == "bass", "formant set 2")],
		["oscillators", func() -> String: return _drag(ed, "oscillators.1.track", 0.5), func() -> String: return _ok(float(p.oscillators[1].track) == 0.5, "track")],
		["oscillators", func() -> String: return _drag(ed, "oscillators.1.start_s", 0.01), func() -> String: return _ok(absf(float(p.oscillators[1].start_s) - 0.01) < 1e-4, "start_s")],
		["oscillators", func() -> String: return _drag(ed, "oscillators.2.partials", 12.0), func() -> String: return _ok(int(p.oscillators[2].partials) == 12, "partials count")],
		["oscillators", func() -> String: return _drag(ed, "oscillators.2.rolloff", 2.0), func() -> String: return _ok(float(p.oscillators[2].rolloff) == 2.0, "rolloff")],
		["oscillators", func() -> String: return _click(ed, "Edit as a list"), func() -> String:
			var l: Variant = p.oscillators[2].partials
			return _ok(l is Array and (l as Array).size() == 12 and absf(float(l[1].level) - 0.25) < 1e-4, "partials as a list: %s" % [l])],
		["oscillators", func() -> String: return _drag(ed, "oscillators.2.partials.2.ratio", 3.5), func() -> String: return _ok(float(p.oscillators[2].partials[2].ratio) == 3.5, "a partial's ratio")],
		["oscillators", func() -> String: return _drag(ed, "oscillators.2.partials.0.decay_s", 2.0), func() -> String: return _ok(float(p.oscillators[2].partials[0].decay_s) == 2.0, "a partial's decay")],
		["oscillators", func() -> String: return _drag(ed, "oscillators.2.stretch", 0.001), func() -> String: return _ok(absf(float(p.oscillators[2].stretch) - 0.001) < 1e-6, "stretch")],
		["oscillators", func() -> String: return _tick(ed, "oscillators.2.normalize", false), func() -> String: return _ok(p.oscillators[2].normalize == false, "normalize")],
		["oscillators", func() -> String: return _pick(ed, "oscillators.3.material", "metal"), func() -> String: return _ok(p.oscillators[3].material == "metal", "material")],
		["oscillators", func() -> String: return _pick(ed, "oscillators.3.excite_from", "osc 1"), func() -> String: return _ok(int(p.oscillators[3].excite_from) == 1, "excite_from")],
		["oscillators", func() -> String: return _drag(ed, "oscillators.3.hardness", 0.5), func() -> String: return _ok(float(p.oscillators[3].hardness) == 0.5, "hardness")],
		["oscillators", func() -> String: return _drag(ed, "oscillators.3.damping", 0.8), func() -> String: return _ok(absf(float(p.oscillators[3].damping) - 0.8) < 1e-3, "damping")],
		["oscillators", func() -> String: return _click(ed, "Edit modes"), func() -> String:
			var l: Variant = p.oscillators[3].get("partials")
			return _ok(l is Array and (l as Array).size() == 6 and absf(float(l[1].ratio) - 2.756) < 1e-4, "metal's modes as a list: %s" % [l])],
		["oscillators", func() -> String: return _drag(ed, "oscillators.4.density", 100.0), func() -> String: return _ok(absf(float(p.oscillators[4].density) - 100.0) < 0.1, "density")],
		["oscillators", func() -> String: return _pick(ed, "oscillators.4.envelope", "perc"), func() -> String: return _ok(p.oscillators[4].envelope == "perc", "grain window")],
		["oscillators", func() -> String: return _drag(ed, "oscillators.4.position_jitter", 0.2), func() -> String: return _ok(float(p.oscillators[4].position_jitter) == 0.2, "position jitter")],
		["mods", func() -> String: return _click(ed, "+ Row"), func() -> String: return _ok(p.mods.size() == 1, "a row")],
		["mods", func() -> String: return _pick(ed, "mods.0.dest", "fx1.rate_hz"), func() -> String: return _ok(p.mods[0].dest == "fx1.rate_hz", "fx destination")],
	]
	for st: Array in steps:
		var err := _edit(ed, st[0], st[1], st[2])
		if err != "":
			ed.queue_free()
			return "%s: %s" % [st[0], err]
	ed.rebuild()
	if ed.controls().has("filter.cutoff_hz") or not ed.controls().has("filter.formant_q"):
		ed.queue_free()
		return "a formant filter shows its vowel and voice, not cutoff and Q"
	# Back to key down erases the trigger.
	var e2 := _pick(ed, "env2.trigger", "key down")
	if e2 != "" or p.env2.has("trigger"):
		ed.queue_free()
		return "key down should erase the trigger: %s" % [p.env2]
	p.oscillators[4].sample = snd
	var buf := AKSynth.render_notes(p, [{time_s = 0.0, note = 60, length_s = 0.4}])
	ed.queue_free()
	if buf.peak() < 0.01 or is_nan(buf.peak()):
		return "the edited patch should play (peak %f)" % buf.peak()
	return ""


# ------------------------------------------------------------------ scope and spectrum

func test_spectrum_measures() -> String:
	var n := 8192
	var x := PackedFloat32Array()
	x.resize(n)
	for i in n:
		x[i] = 0.5 * sin(TAU * 1000.0 * i / SR) + 0.05 * sin(TAU * 5000.0 * i / SR)
	var hz := AKSpectrum.peak_hz(x, SR, n)
	if absf(hz - 1000.0) > 1.0:
		return "peak at %.2f Hz (want 1000)" % hz
	var db := AKSpectrum.magnitudes_db(x, n)
	var k := roundi(1000.0 * n / SR)
	var peak := maxf(db[k], maxf(db[k - 1], db[k + 1]))
	if absf(peak - (-6.02)) > 1.6:   # Hann scalloping is up to 1.4 dB
		return "a half-scale sine should read about -6 dB (%.2f)" % peak
	# The FFT against a direct DFT.
	var re := PackedFloat64Array()
	var im := PackedFloat64Array()
	var src := []
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in 64:
		src.append(rng.randf_range(-1.0, 1.0))
		re.append(src[i])
		im.append(0.0)
	AKSpectrum.fft(re, im)
	for kk in 64:
		var dr := 0.0
		var di := 0.0
		for i in 64:
			dr += src[i] * cos(-TAU * kk * i / 64.0)
			di += src[i] * sin(-TAU * kk * i / 64.0)
		if absf(dr - re[kk]) > 1e-9 or absf(di - im[kk]) > 1e-9:
			return "FFT bin %d differs from the DFT" % kk
	return ""


func test_scope_trigger_and_live_tap() -> String:
	var sc := AKScope.new()
	sc.window = 400
	var x := PackedFloat32Array()
	for i in 4096:
		x.append(sin(TAU * 220.0 * (i + 37) / SR))
	sc.show_samples(x)
	var t := sc.trigger_index()
	if not (x[t - 1] <= 0.0 and x[t] > 0.0) or t > x.size() - sc.window:
		return "the scope should start on a rising zero crossing that leaves a window (%d)" % t
	sc.free()
	if not AKSynth.available():
		return ""
	# The live stream keeps its last frames for the scope: exactly what it played.
	var s: Object = ClassDB.instantiate(&"AKSynthStream")
	s.patch = AKPatchLib.preset(&"organ")
	s.note_on(60, 0.9)
	var out: Array = s.render_offline(6000)
	var recent: PackedFloat32Array = s.get_recent(2048)
	for i in 2048:
		var j := 6000 - 2048 + i
		if absf(recent[i] - 0.5 * (out[0][j] + out[1][j])) > 1e-7:
			return "get_recent should hold the last frames played (frame %d)" % j
	if s.get_recent(100000).size() != 8192:
		return "get_recent caps at 8192 frames"
	return ""


# ------------------------------------------------------------------ browser

func test_preset_browser() -> String:
	var b := AKLibraryBrowser.new()
	var all := b.entries()
	if all.size() < AKPatchLib.preset_names().size() + 16:
		return "the browser should list the presets and the bank (%d)" % all.size()
	for e in all:
		if e.source != "yours" and not AKPatch.CATEGORIES.has(e.category):
			return "%s has no category" % e.path
	var bells := b.filtered("", "bell")
	for want in ["fm_bell.tres", "ring_bell.tres", "012_marimba.tres"]:
		if not bells.any(func(pth: String) -> bool: return pth.ends_with(want)):
			return "the bell category should hold %s: %s" % [want, bells]
	# Search matches anywhere in the name: the acid bass and its GAK_ version.
	var q := b.filtered("acid")
	var qn := []
	for x in q:
		qn.append(String(x).get_file())
	qn.sort()
	if qn != ["GAK_acid_bass.tres", "acid_bass.tres"]:
		return "searching 'acid': %s" % [q]
	b.set_filter("", "bass")
	if b.shown().is_empty() or b.shown().any(func(pth: String) -> bool: return (load(pth) as AKPatch).category != "bass"):
		return "the bass filter should show only basses"
	b.free()
	return ""


# ------------------------------------------------------------------ the lab

func test_lab_edits_copies_and_saves() -> String:
	DirAccess.make_dir_recursive_absolute(OUT)
	var lab := _lab()
	var shipped: AKPatch = load("res://addons/audio_kit/patches/pluck.tres")
	var before := var_to_str(shipped.describe())
	lab.select_patch("res://addons/audio_kit/patches/pluck.tres")
	lab.editor.set_param("filter.cutoff_hz", 3000.0)
	if var_to_str(shipped.describe()) != before:
		_done(lab)
		return "editing a kit preset in the lab should change a copy, not the preset"
	if lab.router.patch != lab.patch:
		_done(lab)
		return "the keyboard should play the patch being edited"
	lab._save_name.text = "my_pluck"
	var path := lab.save_patch()
	if path != OUT + "patches/my_pluck.tres" or lab.patch.resource_path != path:
		_done(lab)
		return "Save should write %spatches/my_pluck.tres and go on editing it (%s, %s)" % [OUT, path, lab.patch.resource_path]
	if not lab.browser.shown().has(path):
		_done(lab)
		return "the browser should list the saved patch under yours"
	# The library metadata (docs/plans/patch-library.md): made here, from the kit preset, on disk.
	var info := AKPatch.library_info(ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE))
	var want_from := AKPatch.library_id("res://addons/audio_kit/patches/pluck.tres")
	if info.get("source", "") != "sound-lab" or info.get("derived_from", "") != want_from or not want_from.begins_with("res:"):
		_done(lab)
		return "the saved patch should carry its library metadata: %s (from %s)" % [info, want_from]
	var p := lab.preview_note()
	if p == null or p.peak() < 0.05:
		_done(lab)
		return "the preview note should render"
	if lab.note_view.get(&"_samples").size() != p.frames():
		_done(lab)
		return "the preview should show in the note view"
	_done(lab)
	DirAccess.remove_absolute(path)
	return ""


## The gate: build an instrument from a blank patch with the lab's controls
## only, save it, and check the file holds exactly what was built and that it
## sounds like it.
func test_gate_instrument_from_scratch() -> String:
	DirAccess.make_dir_recursive_absolute(OUT)
	var lab := _lab()
	var ed := lab.editor
	var steps: Array[Callable] = [
		func() -> String: return _click(lab, "New"),
		# A square an octave below a saw.
		func() -> String: return _pick(ed, "oscillators.0.shape", "square"),
		func() -> String: return _drag(ed, "oscillators.0.semitones", -12.0),
		func() -> String: return _click(ed, "+ Oscillator"),
		func() -> String: return _pick(ed, "oscillators.1.shape", "saw"),
		func() -> String: return _drag(ed, "oscillators.1.cents", 7.0),
		# A resonant ladder, opened by envelope 2 and velocity.
		func() -> String: return _pick(ed, "filter.type", "ladder"),
		func() -> String: return _drag(ed, "filter.cutoff_hz", 300.0),
		func() -> String: return _drag(ed, "filter.resonance", 0.55),
		func() -> String: return _drag(ed, "env2.decay_s", 0.25),
		func() -> String: return _click(ed, "+ Row"),
		func() -> String: return _pick(ed, "mods.0.source", "env2"),
		func() -> String: return _pick(ed, "mods.0.dest", "cutoff"),
		func() -> String: return _drag(ed, "mods.0.amount", 4.0),
		func() -> String: return _click(ed, "+ Row"),
		func() -> String: return _pick(ed, "mods.1.source", "velocity"),
		func() -> String: return _pick(ed, "mods.1.dest", "cutoff"),
		func() -> String: return _drag(ed, "mods.1.amount", 1.0),
		# Envelope, voice and an effect.
		func() -> String: return _drag(ed, "amp_env.sustain", 0.6),
		func() -> String: return _drag(ed, "amp_env.release_s", 0.3),
		func() -> String: return _drag(ed, "unison", 2.0),
		func() -> String: return _drag(ed, "detune_cents", 12.0),
		func() -> String: return _drag(ed, "spread", 0.8),
		func() -> String: return _pick(ed, "mode", "poly"),
		func() -> String: return _click(ed, "chorus"),
		func() -> String: return _drag(ed, "effects.0.mix", 0.35),
	]
	for i in steps.size():
		var err: String = steps[i].call()
		if err != "":
			_done(lab)
			return "step %d: %s" % [i, err]
		# Structural edits rebuild the panels on the next frame, as in the editor.
		await _tree().process_frame
	lab._save_name.text = "gate_bass"
	var path := lab.save_patch()
	var want := {oscillators = [{shape = "square", level = 0.7, semitones = -12}, {shape = "saw", level = 0.5, cents = 7.0}],
		filter = {type = "ladder", cutoff_hz = 300.0, q = 0.707, slope_db = 12.0, resonance = 0.55},
		env2 = {attack_s = 0.0, decay_s = 0.25, sustain = 0.0, release_s = 0.2, curve = "exp"},
		mods = [{source = "env2", dest = "cutoff", amount = 4.0}, {source = "velocity", dest = "cutoff", amount = 1.0}],
		amp_env = {attack_s = 0.005, decay_s = 0.2, sustain = 0.6, release_s = 0.3},
		unison = 2, detune_cents = 12.0, spread = 0.8}
	var saved: AKPatch = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
	if saved == null:
		_done(lab)
		return "the instrument wasn't saved (%s)" % path
	for k in want:
		if _text(saved.get(k)) != _text(want[k]):
			_done(lab)
			return "%s in the saved file: %s (want %s)" % [k, _text(saved.get(k)), _text(want[k])]
	if saved.effects.size() != 1 or saved.effects[0].type != "chorus" or saved.effects[0].mix != 0.35:
		_done(lab)
		return "the saved effects: %s" % [saved.effects]
	# It sounds like what was built: the filter envelope makes the attack
	# brighter than the held part, harder notes are brighter, and the spread
	# and chorus make it stereo.
	var hard := AKSynth.render_notes(saved, [{time_s = 0.0, note = 48, length_s = 0.8, velocity = 1.0}])
	var soft := AKSynth.render_notes(saved, [{time_s = 0.0, note = 48, length_s = 0.8, velocity = 0.3}])
	var m := _mono(hard)
	var early := _centroid(m, int(0.02 * SR))
	var late := _centroid(m, int(0.6 * SR))
	if early < late * 1.5:
		_done(lab)
		return "the filter envelope should brighten the attack (centroid %.0f Hz early, %.0f Hz held)" % [early, late]
	var soft_early := _centroid(_mono(soft), int(0.02 * SR))
	if soft_early > early * 0.9:
		_done(lab)
		return "velocity should brighten (%.0f Hz soft vs %.0f Hz hard)" % [soft_early, early]
	var diff := 0.0
	for i in range(int(0.3 * SR), int(0.5 * SR)):
		diff = maxf(diff, absf(hard.l[i] - hard.r[i]))
	if diff < 0.01:
		_done(lab)
		return "spread and chorus should make it stereo"
	if hard.peak() < 0.1 or hard.peak() > 1.5:
		_done(lab)
		return "level %.2f" % hard.peak()
	# And the live engine plays the saved file (when the native core is here).
	if AKSynth.available():
		lab.select_patch(path)
		lab.note_on(48, 1.0)
		var s: Object = lab.router.synth()
		var live: Array = s.render_offline(4800)
		var peak := 0.0
		for x in live[0]:
			peak = maxf(peak, absf(x))
		if peak < 0.05:
			_done(lab)
			return "the keyboard should play the new instrument live"
	_done(lab)
	DirAccess.remove_absolute(path)
	return ""


# ------------------------------------------------------------------ demos

func test_demo_scenes_run() -> String:
	var tree := _tree()
	var kb: Node = (load("res://demo/sound_lab/keyboard_demo.tscn") as PackedScene).instantiate()
	tree.root.add_child(kb)
	await tree.process_frame
	if kb.get(&"router") == null or kb.get(&"keyboard") == null:
		kb.queue_free()
		return "the keyboard demo didn't build"
	var bus := AudioServer.get_bus_index(&"Synth FX")
	if bus < 0 or (AKSynth.available() and not AudioServer.get_bus_effect(bus, 0).is_class("AKChorus")):
		kb.queue_free()
		return "the keyboard demo should route through a bus with the kit's chorus"
	if AKSynth.available():
		var r: AKMidiRouter = kb.get(&"router")
		r.note_on(60, 0.9)
		var s: Object = r.synth()
		s.render_offline(960)
		if s.voice_count() != 1:
			kb.queue_free()
			return "the keyboard demo should play its patch"
		r.all_notes_off()
	kb.queue_free()
	await tree.process_frame
	AudioServer.remove_bus(AudioServer.get_bus_index(&"Synth FX"))
	var sfx: Node = (load("res://demo/sound_lab/sfx_demo.tscn") as PackedScene).instantiate()
	tree.root.add_child(sfx)
	var players: Dictionary = sfx.get(&"players")
	if players.size() != AKSfxGen.CATEGORIES.filter(func(c: StringName) -> bool: return c != &"random").size():
		sfx.queue_free()
		return "the SFX demo should have a button per category (%d)" % players.size()
	for cat in players:
		if not ((players[cat] as AudioStreamPlayer).stream is AKRecipeStream):
			sfx.queue_free()
			return "%s should play a recipe stream" % cat
	sfx.call(&"play", &"laser")
	sfx.queue_free()
	# The song demo's .mid imports as a song; it plays live with the native
	# core (without, it renders the whole song first: too slow for a test).
	var song := load("res://demo/sound_lab/minuet.mid") as AKSong
	if song == null or song.sections.is_empty():
		return "minuet.mid should import as a song"
	if AKSynth.available():
		var md: Node = (load("res://demo/sound_lab/midi_song_demo.tscn") as PackedScene).instantiate()
		tree.root.add_child(md)
		var live: AKLive = md.get(&"live")
		var a := live.render_playing(SR)
		md.queue_free()
		if a.peak() < 0.02:
			return "the song demo should play"
	return ""


func test_all_off_clears_lit_keys() -> String:
	var lab := _lab()
	lab.note_on(60, 0.8)
	lab.note_on(64, 0.8)
	if lab.keyboard.get(&"_marked").size() != 2:
		_done(lab)
		return "played notes should light their keys"
	lab.router.all_notes_off()
	var left: int = lab.keyboard.get(&"_marked").size()
	_done(lab)
	return "" if left == 0 else "all notes off should unlight the keys (%d still lit)" % left
