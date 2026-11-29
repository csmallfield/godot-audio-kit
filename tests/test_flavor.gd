# SPDX-License-Identifier: Apache-2.0
# Flavor (docs/plans/flavor-tab.md): the base sound, each control's approved end
# values, how controls combine, the limiter, the stored settings and loudness.
extends RefCounted


func _near(got: float, want: float, tol := 1e-6) -> bool:
	return absf(got - want) <= tol


func _fx(p: AKPatch, type: String) -> Array:
	var out := []
	for e: Dictionary in p.effects:
		if String(e.get("type", "")) == type:
			out.append(e)
	return out


func _row(p: AKPatch, source: String, dest: String) -> Dictionary:
	for m: Dictionary in p.mods:
		if m.source == source and m.dest == dest:
			return m
	return {}


# How many partials or modes a patch's banks hold (a patch may hold MAX_MODES).
func _modes(p: AKPatch) -> int:
	var n := 0
	for o: Dictionary in p.oscillators:
		if o.shape != "partials" and o.shape != "modal":
			continue
		var pv: Variant = o.get("partials", o.get("modes", null))
		if pv is Array:
			n += (pv as Array).size()
		elif pv is int or pv is float:
			n += int(pv)
		elif o.shape == "modal":
			n += (AKPatch.MATERIALS[String(o.get("material", "wood"))].ratios as Array).size()
		else:
			n += 8
	return n


func _all_up() -> Dictionary:
	var d := {}
	for k: Dictionary in AKFlavor.KNOBS:
		d[k.id] = 1.0
	for sw: Dictionary in AKFlavor.SWITCHES:
		d[sw.id] = true
	return d


func test_base_sound() -> String:
	var p := AKFlavor.build()
	if p.oscillators.size() != 2:
		return "the base has %d oscillators, want 2" % p.oscillators.size()
	var o: Dictionary = p.oscillators[0]
	if o.shape != "morph" or not _near(o.position, 0.55) or not _near(o.level, 0.6):
		return "main oscillator: %s" % str(o)
	if not _near(p.oscillators[1].semitones, -12.0) or not _near(p.oscillators[1].level, 0.25):
		return "sub oscillator: %s" % str(p.oscillators[1])
	if p.unison != 2 or not _near(p.detune_cents, 8.0) or not _near(p.spread, 0.3):
		return "unison %d, detune %s, spread %s" % [p.unison, p.detune_cents, p.spread]
	if p.filter.type != "ladder" or not _near(p.filter.cutoff_hz, 2500.0) or not _near(p.filter.resonance, 0.2):
		return "filter: %s" % str(p.filter)
	if not _near(p.gain_db, -6.0) or p.mode != "poly" or p.mods.size() != 3:
		return "gain %s, mode %s, %d rows" % [p.gain_db, p.mode, p.mods.size()]
	var types := []
	for e: Dictionary in p.effects:
		types.append(e.type)
	if types != ["saturate", "delay", "reverb", "limiter"]:
		return "effects: %s" % str(types)
	if not _near(_fx(p, "limiter")[0].ceiling_db, AKFlavor.CEILING_DB):
		return "limiter ceiling: %s" % str(_fx(p, "limiter")[0])
	return ""


func test_bodies_and_their_knob_maps() -> String:
	if AKFlavor.BODIES.is_empty() or AKFlavor.BODIES[0].id != AKFlavor.DEFAULT_BODY:
		return "the default body should be the first in BODIES"
	if AKFlavor.defaults().body != AKFlavor.DEFAULT_BODY or AKFlavor.DEFAULT_BODY != "analogue":
		return "the defaults should be on the analogue body"
	if AKFlavor.clean({body = "kazoo"}).body != AKFlavor.DEFAULT_BODY or not AKFlavor.has_body("analogue") or AKFlavor.has_body("kazoo"):
		return "an unknown body should read as the default"
	if AKFlavor.fingerprint(AKFlavor.build({body = "analogue"})) != AKFlavor.fingerprint(AKFlavor.build()):
		return "the analogue body is not the base sound"
	for b: Dictionary in AKFlavor.BODIES:
		if String(b.get("name", "")) == "" or String(b.get("hint", "")) == "":
			return "body %s needs a name and a hint" % b.id
		# Every handle a body maps must lead to a number in its base state.
		var st: Dictionary = AKFlavor._body(b.id)
		for handle: String in st.map:
			var m: Variant = st.map[handle]
			var entries: Array = m if m is Array and not (m as Array).is_empty() and m[0] is Dictionary else [m]
			for e: Variant in entries:
				var at: Variant = st
				for key: Variant in (e.path if e is Dictionary else e):
					if not ((at is Dictionary and (at as Dictionary).has(key)) or (at is Array and int(key) < (at as Array).size())):
						return "%s's %s handle leads nowhere: %s" % [b.id, handle, str(m)]
					at = at[key]
				if not (at is float or at is int):
					return "%s's %s handle is not a number" % [b.id, handle]
		if int(st.voice) < 0 or int(st.voice) >= (st.osc as Array).size() or not (st.chord is Dictionary):
			return "%s's main voice or chord oscillator" % b.id
		# Three oscillators at most: at full tilt the knobs add the rest.
		if (st.osc as Array).size() > 3:
			return "%s has %d oscillators; bodies keep to three" % [b.id, (st.osc as Array).size()]
		if int(st.noise) >= 0 and st.osc[st.noise].shape != "noise":
			return "%s's shared noise is not a noise oscillator" % b.id
		# The body travels with the settings, under the new version.
		var p := AKFlavor.build({body = b.id, lean_beefy = 0.3})
		if AKFlavor.settings_of(p).body != b.id or int(p.get_meta(AKFlavor.META_KEY).version) != 2:
			return "%s: stored %s" % [b.id, str(p.get_meta(AKFlavor.META_KEY))]
		if AKFlavor.randomise(5, b.id).body != b.id or AKFlavor.mutate({body = b.id}, 5).body != b.id:
			return "randomise given a body, and mutate, should keep the body %s" % b.id
	return ""


## Flavor v2 step 3: each body is its own sound, levelled like the analogue,
## and every control changes it.
func test_every_body_is_levelled_and_every_control_moves_it() -> String:
	var base := AKFlavor.base_lufs()
	var seen := {}
	for b: Dictionary in AKFlavor.BODIES:
		var p := AKFlavor.build({body = b.id})
		var fp := AKFlavor.fingerprint(p)
		if seen.has(fp):
			return "%s is the same sound as %s" % [b.id, seen[fp]]
		seen[fp] = b.id
		var m := AKFlavor.measure(p)
		if absf(float(m.lufs) - base) > 1.0 or float(m.peak_db) > 0.0:
			return "%s's base measures %.1f LUFS (the analogue %.1f), peak %.1f dB" % [b.id, m.lufs, base, m.peak_db]
		for k: Dictionary in AKFlavor.KNOBS:
			for v: float in ([1.0, -1.0] if k.two_way else [1.0]):
				var st := {body = b.id}
				st[k.id] = v
				if AKFlavor.fingerprint(AKFlavor.build(st)) == fp:
					return "%s on %s at %s is the body's base sound" % [k.id, b.id, v]
		for sw: Dictionary in AKFlavor.SWITCHES:
			var st := {body = b.id}
			st[sw.id] = true
			if sw.id == "minor":
				st.note_chord = 1.0
				if AKFlavor.fingerprint(AKFlavor.build(st)) == AKFlavor.fingerprint(AKFlavor.build({body = b.id, note_chord = 1.0})):
					return "Minor changes nothing on %s" % b.id
			elif AKFlavor.fingerprint(AKFlavor.build(st)) == fp:
				return "%s does nothing on %s" % [sw.id, b.id]
	# Glassy's glass and bell share one bank.
	var g := AKFlavor.build({woody_glassy = 1.0}).oscillators.filter(func(o: Dictionary) -> bool: return o.shape == "modal")
	if g.size() != 1 or (g[0].modes as Array).size() != 15:
		return "full Glassy should ring glass and bell in one bank: %s" % str(g)
	return ""


func test_missing_and_out_of_range_settings() -> String:
	var base := AKFlavor.fingerprint(AKFlavor.build())
	if AKFlavor.fingerprint(AKFlavor.build(AKFlavor.defaults())) != base:
		return "defaults() is not the base"
	# An add-only knob ignores a negative value; a two-way knob clamps at 1.
	if AKFlavor.fingerprint(AKFlavor.build({clean_filthy = -1.0, nonsense = 3.0})) != base:
		return "a negative add-only knob or an unknown key changed the patch"
	if AKFlavor.fingerprint(AKFlavor.build({lean_beefy = 5.0})) != AKFlavor.fingerprint(AKFlavor.build({lean_beefy = 1.0})):
		return "a knob past 1 is not clamped"
	return ""


func test_every_control_changes_the_sound() -> String:
	var base := AKFlavor.fingerprint(AKFlavor.build())
	for k: Dictionary in AKFlavor.KNOBS:
		var ends := [1.0, -1.0] if k.two_way else [1.0]
		for v: float in ends:
			if AKFlavor.fingerprint(AKFlavor.build({k.id: v})) == base:
				return "%s at %s is the base sound" % [k.id, v]
		if AKFlavor.fingerprint(AKFlavor.build({k.id: 0.5})) == AKFlavor.fingerprint(AKFlavor.build({k.id: 1.0})):
			return "%s sounds the same at 0.5 and 1" % k.id
	for sw: Dictionary in AKFlavor.SWITCHES:
		if sw.id == "minor":
			continue
		if AKFlavor.fingerprint(AKFlavor.build({sw.id: true})) == base:
			return "%s does nothing" % sw.id
	return ""


func test_approved_end_values() -> String:
	var p := AKFlavor.build({lean_beefy = 1.0})
	if not _near(p.oscillators[1].level, 0.6) or p.oscillators[2].shape != "square" or not _near(p.oscillators[2].level, 0.6):
		return "Beefy's subs: %s" % str(p.oscillators)
	if not _near(_fx(p, "eq")[0].low_db, 9.0) or not _near(_fx(p, "compressor")[0].ratio, 4.0):
		return "Beefy's eq or compressor"
	p = AKFlavor.build({lean_beefy = -1.0})
	if not _near(p.oscillators[1].level, 0.0) or not _near(_fx(p, "eq")[0].low_db, -24.0) or p.unison != 1:
		return "Lean: sub %s, low %s, unison %d" % [p.oscillators[1].level, _fx(p, "eq")[0].low_db, p.unison]
	p = AKFlavor.build({silky_gritty = -1.0})
	if not _near(p.oscillators[0].position, 0.36) or not _near(p.filter.resonance, 0.05):
		return "Silky: position %s, resonance %s" % [p.oscillators[0].position, p.filter.resonance]
	p = AKFlavor.build({shut_quack = 1.0})
	if not _near(p.filter.resonance, 0.75) or not _near(p.filter.cutoff_hz, 625.0) or not _near(_row(p, "env2", "cutoff").amount, 5.0):
		return "Quack: %s, env throw %s" % [str(p.filter), _row(p, "env2", "cutoff").amount]
	p = AKFlavor.build({pluck_bloom = 1.0})
	if not _near(p.amp_env.attack_s, 1.21) or not _near(p.amp_env.release_s, 1.5) or not _near(p.amp_env.sustain, 1.0):
		return "Bloom's envelope: %s" % str(p.amp_env)
	p = AKFlavor.build({pluck_bloom = -1.0})
	if not _near(p.amp_env.attack_s, 0.001) or not _near(p.amp_env.sustain, 0.05):
		return "Pluck's envelope: %s" % str(p.amp_env)
	p = AKFlavor.build({solo_crowd = 1.0})
	if p.unison != 7 or not _near(p.detune_cents, 45.0) or not _near(p.spread, 1.0):
		return "Crowd: unison %d, detune %s, spread %s" % [p.unison, p.detune_cents, p.spread]
	p = AKFlavor.build({clean_filthy = 1.0})
	if not _near(_fx(p, "saturate")[0].drive_db, 24.0) or not _near(_fx(p, "crush")[0].bits, 3.0) or _fx(p, "growl").size() != 1:
		return "Filthy's saturate, crush or growl"
	var types := []
	for e: Dictionary in p.effects:
		types.append(e.type)
	# Dirt in stages, then the offset it leaves taken off.
	if types.slice(0, 9) != ["eq", "saturate", "chow", "growl", "waveshaper", "crush", "filter", "delay", "reverb"] \
			or _fx(p, "filter")[0].mode != "highpass" or _fx(p, "waveshaper")[0].curve != "fold":
		return "Filthy's chain: %s" % str(types)
	p = AKFlavor.build({clean_filthy = 0.5})
	if _fx(p, "chow").size() != 1 or not _fx(p, "waveshaper").is_empty() or not _fx(p, "crush").is_empty():
		return "half Filthy should be the fuzz, before the fold and crush"
	p = AKFlavor.build({dry_drenched = 1.0})
	if not _near(_fx(p, "delay")[0].feedback, 0.8) or _fx(p, "reverb").size() != 1 or not _near(_fx(p, "reverb")[0].mix, 1.0):
		return "Drenched's delay or reverb"
	# The far end is Galactic (a wet share of 0.6), and the spring has handed over.
	var gal: Array = _fx(p, "airwindows")
	if gal.size() != 1 or gal[0].name != "galactic" or not _near(1.0 - pow(1.0 - gal[0].dry_wet, 3.0), 0.6, 1e-6) or not _fx(p, "spring").is_empty():
		return "Drenched's far end: %s" % str(gal)
	# Half way up, the spring is in and Galactic is not.
	p = AKFlavor.build({dry_drenched = 0.45})
	if _fx(p, "spring").size() != 1 or not _near(_fx(p, "spring")[0].mix, 0.45) or not _fx(p, "airwindows").is_empty():
		return "Drenched at 0.45 should be the spring at its loudest"
	if not _fx(AKFlavor.build({dry_drenched = 0.05}), "spring").is_empty() or not _fx(AKFlavor.build({dry_drenched = 0.85}), "spring").is_empty():
		return "the spring should be in only between 0.1 and 0.8"
	p = AKFlavor.build({dry_drenched = -1.0})
	if not _near(_fx(p, "delay")[0].mix, 0.0) or not _near(_fx(p, "reverb")[0].mix, 0.0) or not _near(p.amp_env.release_s, 0.0625):
		return "Dry: release %s" % p.amp_env.release_s
	p = AKFlavor.build({polite_farty = 1.0})
	if not _near(p.oscillators[0].cents, -150.0) or not _near(_row(p, "env4", "pitch").amount, 1.5) or not _near(p.lfos[0].rate_hz, 22.0):
		return "Farty's sag or flap"
	p = AKFlavor.build({stiff_slinky = 1.0})
	if p.mode != "mono" or not _near(p.glide_s, 0.5):
		return "Slinky: mode %s, glide %s" % [p.mode, p.glide_s]
	if AKFlavor.build({stiff_slinky = 0.0}).mode != "poly":
		return "Slinky at rest should stay polyphonic"
	return ""


## Flavor v2 (docs/plans/flavor-v2.md, table 1): each rebuilt knob's ingredients.
func test_v2_ingredients() -> String:
	var p := AKFlavor.build({woody_glassy = -1.0})
	if p.oscillators.back().shape != "modal" or p.oscillators.back().material != "wood":
		return "Woody should strike a wooden bar: %s" % str(p.oscillators.back())
	p = AKFlavor.build({woody_glassy = 1.0})
	var bank: Array = p.oscillators.filter(func(o: Dictionary) -> bool: return o.shape == "modal")
	if bank.size() != 1 or not _near(bank[0].modes[0].ratio, 2.0) or not _near(bank[0].modes[5].ratio, 0.5) or p.oscillators[0].has("fm_from"):
		return "Glassy should ring glass and then a bell, with no FM: %s" % str(bank)
	if AKFlavor.build({woody_glassy = 0.4}).oscillators.filter(func(o: Dictionary) -> bool: return o.shape == "modal").size() != 1:
		return "the bell should join only past half way"
	p = AKFlavor.build({silky_gritty = 1.0})
	if _fx(p, "tape").size() != 1 or not _near(_fx(p, "tape")[0].hyst, 0.6) or not _near(_fx(p, "tape")[0].wow, 0.0):
		return "Gritty should push a tape, without wow: %s" % str(_fx(p, "tape"))
	if _fx(AKFlavor.build({silky_gritty = -1.0}), "exciter").size() != 1:
		return "Silky should add an exciter"
	p = AKFlavor.build({murky_sparkly = 1.0})
	var ting: Array = p.oscillators.filter(func(o: Dictionary) -> bool: return o.shape == "partials")
	if ting.size() != 1 or not _near(ting[0].semitones, 36.0) or ting[0].has("level_env"):
		return "Sparkly's ting should be struck partials, no envelope: %s" % str(ting)
	if _fx(p, "freqshift").size() != 1 or not _fx(p, "pitch").is_empty():
		return "Sparkly's shimmer should be a frequency-shifted echo"
	p = AKFlavor.build({shut_quack = 1.0})
	if p.filter2.get("type", "") != "formant" or p.filter_routing != "parallel" or _row(p, "env2", "vowel2").is_empty():
		return "Quack should open a mouth in filter 2: %s" % str(p.filter2)
	for o: Dictionary in p.oscillators:
		if String(o.get("filter", "")) not in ["1", "2"]:
			return "with filter 2 in parallel every oscillator picks one: %s" % str(o)
	if not AKFlavor.build({shut_quack = -1.0}).filter2.is_empty():
		return "Shut keeps one filter"
	p = AKFlavor.build({still_swirl = 0.3})
	if _fx(p, "ensemble").size() != 1 or not _fx(p, "rotary").is_empty() or not _fx(p, "phaser").is_empty():
		return "low Swirl should be the ensemble alone"
	p = AKFlavor.build({still_swirl = 1.0})
	if _fx(p, "rotary").size() != 1 or not _near(_fx(p, "rotary")[0].speed, 0.85):
		return "full Swirl should spin a rotary up: %s" % str(_fx(p, "rotary"))
	p = AKFlavor.build({steady_wonky = 0.3})
	if p.drift.is_empty() or not _near(p.drift.cents, 3.0 + 37.0 * 0.09) or not _fx(p, "tape").is_empty():
		return "a little Wonky should be drift alone: %s" % str(p.drift)
	p = AKFlavor.build({steady_wonky = 1.0})
	if not _near(p.drift.cents, 40.0) or not _near(_fx(p, "tape")[0].wow, 0.8):
		return "full Wonky should drift 40 cents, on a wowing tape"
	if not _near(AKFlavor.build({solo_crowd = 1.0}).drift.cents, 6.0):
		return "Crowd's players should drift"
	return ""


## Flavor v2 step 4 (docs/plans/flavor-v2.md, table 3): the four new knobs.
func test_new_knobs() -> String:
	if AKFlavor.KNOBS.size() != 18 or AKFlavor.SWITCHES.size() != 5:
		return "Flavor v2 has eighteen knobs and five switches"
	# Hum <-> Sing: the shared mouth, opened to "ah" or closed past "oo".
	var p := AKFlavor.build({hum_sing = 1.0})
	if p.filter2.get("type", "") != "formant" or not _near(p.filter2.vowel, 0.0) or p.filter_routing != "parallel":
		return "Sing should open the mouth to \"ah\": %s" % str(p.filter2)
	if p.oscillators.filter(func(o: Dictionary) -> bool: return o.get("filter", "") == "2").size() != 2 or _row(p, "lfo1", "pitch").is_empty():
		return "Sing should send a buzz and a breath through the mouth, with vibrato"
	p = AKFlavor.build({hum_sing = -1.0})
	if not _near(p.filter2.vowel, 1.0) or not _near(p.filter2.formant_shift, -3.0) or not _near(p.filter.cutoff_hz, 2500.0 * pow(2.0, -1.5)):
		return "Hum should close the mouth: %s, cutoff %s" % [str(p.filter2), p.filter.cutoff_hz]
	# Quack and Sing share one mouth.
	p = AKFlavor.build({hum_sing = 1.0, shut_quack = 1.0})
	if p.oscillators.filter(func(o: Dictionary) -> bool: return o.shape == "saw" and o.get("filter", "") == "2").size() != 1:
		return "Quack and Sing should share one mouth"
	# Soft <-> Struck: a felted swell, or a transient on env3 with a click of the shared noise.
	p = AKFlavor.build({soft_struck = 1.0})
	if p.env3.is_empty() or _row(p, "env3", "amp").is_empty() or _row(p, "env3", "pitch").is_empty() or not _near(p.amp_env.attack_s, 0.0):
		return "Struck should snap: env3 %s, attack %s" % [str(p.env3), p.amp_env.attack_s]
	var n := -1
	for i in p.oscillators.size():
		if p.oscillators[i].shape == "noise":
			n = i
	if n < 0 or _row(p, "env3", "osc%d.level" % (n + 1)).is_empty():
		return "Struck should click the shared noise"
	p = AKFlavor.build({soft_struck = -1.0})
	if not _near(p.amp_env.attack_s, 0.07) or not _near(p.env2.attack_s, 0.12):
		return "Soft should swell in: %s" % str(p.amp_env)
	var mallet := AKFlavor.build({body = "mallet", soft_struck = 1.0}).oscillators[0]
	if not _near(mallet.hardness, 0.85):
		return "Struck should harden the bar's mallet (strike handle): %s" % mallet.hardness
	# Smooth <-> Grainy: a cloud of grains, then the granular processor.
	p = AKFlavor.build({smooth_grainy = 0.4})
	if p.oscillators.filter(func(o: Dictionary) -> bool: return o.shape == "grains").size() != 1 or not _fx(p, "granular").is_empty():
		return "a little Grainy should be a grain cloud alone"
	p = AKFlavor.build({smooth_grainy = 1.0})
	if _fx(p, "granular").size() != 1 or not _near(_fx(p, "granular")[0].pitch, 12.0) or not _near(_fx(p, "granular")[0].mix, 0.45):
		return "full Grainy should break the sound into grains an octave up: %s" % str(_fx(p, "granular"))
	if AKFlavor.build({body = "texture", smooth_grainy = 1.0}).oscillators.filter(func(o: Dictionary) -> bool: return o.shape == "grains").size() != 1:
		return "Grainy should work the texture body's own cloud, not add one"
	p = AKFlavor.build({smooth_grainy = -1.0, body = "reed"})
	if not _near(p.oscillators[1].level, 0.035 * 0.2):
		return "Smooth should take the body's breath away: %s" % p.oscillators[1].level
	# Haunted: drift and a wobble, ghost echoes, then frozen grains an octave down.
	p = AKFlavor.build({haunted = 0.3})
	if p.drift.is_empty() or _fx(p, "freqshift").size() != 1 or not _fx(p, "granular").is_empty() or _row(p, "lfo6", "pitch").is_empty():
		return "a little Haunted should waver, with ghost echoes"
	p = AKFlavor.build({haunted = 1.0})
	if _fx(p, "granular").size() != 1 or not _near(_fx(p, "granular")[0].pitch, -12.0) or _fx(p, "granular")[0].recycle <= 0.0:
		return "full Haunted should freeze grains an octave down: %s" % str(_fx(p, "granular"))
	# Grainy's and Haunted's grains are one processor; their pitches add up.
	p = AKFlavor.build({haunted = 1.0, smooth_grainy = 1.0})
	if _fx(p, "granular").size() != 1 or not _near(_fx(p, "granular")[0].pitch, 0.0) or not _near(_fx(p, "granular")[0].mix, 0.8):
		return "Grainy and Haunted should share one granular processor: %s" % str(_fx(p, "granular"))
	# With tape and a rotary running, the granular processor gives way to the room.
	p = AKFlavor.build({haunted = 1.0, silky_gritty = 1.0, still_swirl = 1.0})
	if not _fx(p, "granular").is_empty() or _fx(p, "reverb")[0].mix <= AKFlavor.build({haunted = 1.0}).effects.filter(
			func(e: Dictionary) -> bool: return e.type == "reverb")[0].mix:
		return "with tape and a rotary running, the grains should give way to the room"
	return ""


## Offsets don't build up in the echoes and reverbs: an FM piano whose pair drifts apart in
## phase, tape, frequency-shifted echoes and recycled grains each left one (the piano's reached
## two thirds of full scale under Haunted and Drenched before the DC blocks).
func test_no_offset_builds_up() -> String:
	for c: Dictionary in [{body = "epiano", haunted = 0.6, still_swirl = 0.35, dry_drenched = 0.5, steady_wonky = 0.3},
			{body = "voice", silky_gritty = 1.0, solo_crowd = 1.0, dry_drenched = 0.9}, {body = "bell", haunted = 1.0, smooth_grainy = 1.0, dry_drenched = 0.6}]:
		var b := AKSynth.render_notes(AKFlavor.build(c), AKFlavor.reference_notes(), 5.0)
		for t0 in [1.5, 2.5, 3.5]:
			var dc := 0.0
			for i in range(int(t0 * b.sample_rate), int((t0 + 1.0) * b.sample_rate)):
				dc += b.l[i] + b.r[i]
			dc /= 2.0 * b.sample_rate
			if absf(dc) > 0.01:
				return "%s: an offset of %.3f at %.1f s" % [str(c), dc, t0]
	return ""


func test_switches() -> String:
	var p := AKFlavor.build({bounce = true})
	if not p.arp.get("on", false) or p.arp.rate != "1/16" or p.arp.octaves != 2:
		return "Bounce's arpeggiator: %s" % str(p.arp)
	p = AKFlavor.build({pump = true})
	# Pump is the fifth LFO: lfo3 and lfo4 are filled in ahead of it.
	if p.lfos.size() != 3 or not p.lfos[2].get("free", false) or p.lfos[2].rate_sync != "1/4" or _row(p, "lfo5", "amp").is_empty():
		return "Pump's LFO: %s" % str(p.lfos)
	p = AKFlavor.build({wide = true})
	if not _near(p.spread, 1.0) or _fx(p, "delay")[0].mode != "pingpong":
		return "Wide: spread %s" % p.spread
	p = AKFlavor.build({lofi = true})
	if _fx(p, "crush").size() != 1 or not _near(_fx(p, "eq")[0].high_db, -8.0) or _fx(p, "tape").size() != 1:
		return "Lo-Fi's tape, crush or eq"
	if p.effects.find(_fx(p, "tape")[0]) > p.effects.find(_fx(p, "crush")[0]) or not _near(_fx(p, "tape")[0].hf_hz, 5500.0):
		return "Lo-Fi's worn tape should come before the crush"
	# Minor only matters once Note/Chord's third is in (past 0.6).
	var major := AKFlavor.build({note_chord = 1.0})
	var minor := AKFlavor.build({note_chord = 1.0, minor = true})
	if not _near(major.oscillators[4].semitones, 16.0) or not _near(minor.oscillators[4].semitones, 15.0):
		return "the third: %s, %s" % [major.oscillators[4].semitones, minor.oscillators[4].semitones]
	if AKFlavor.fingerprint(AKFlavor.build({note_chord = 0.5})) != AKFlavor.fingerprint(AKFlavor.build({note_chord = 0.5, minor = true})):
		return "Minor changed the sound before the third is in"
	return ""


func test_order_of_keys_does_not_matter() -> String:
	var a := AKFlavor.build({pluck_bloom = 0.7, silky_gritty = -0.4, dry_drenched = -1.0, polite_farty = 0.6, woody_glassy = 1.0})
	var b := AKFlavor.build({woody_glassy = 1.0, polite_farty = 0.6, dry_drenched = -1.0, silky_gritty = -0.4, pluck_bloom = 0.7})
	return "" if AKFlavor.fingerprint(a) == AKFlavor.fingerprint(b) else "the same settings in another order gave another patch"


func test_combinations_stay_inside_the_engine() -> String:
	var p := AKFlavor.build(_all_up())
	if p.oscillators.size() > AKPatch.MAX_OSC or p.mods.size() > AKPatch.MAX_MODS or p.lfos.size() + 2 > AKPatch.MAX_LFO:
		return "everything up: %d oscillators, %d rows, %d LFOs" % [p.oscillators.size(), p.mods.size(), p.lfos.size() + 2]
	if p.oscillators.size() != 15 or p.mods.size() != 20:
		return "everything up should be 15 oscillators and 20 merged rows, got %d and %d" % [p.oscillators.size(), p.mods.size()]
	if p.effects.back().type != "limiter":
		return "the limiter is not last"
	if _fx(p, "chorus").size() != 1:
		return "Sparkly's and Crowd's choruses should merge into one"
	if _fx(p, "crush").size() != 1 or _fx(p, "tape").size() != 1:
		return "Filthy's and Lo-Fi's crushes, and every tape, should merge into one"
	if p.oscillators.filter(func(o: Dictionary) -> bool: return o.shape == "noise" and o.get("filter", "") != "2").size() != 1:
		return "Gritty's and Lo-Fi's noise should be one oscillator"
	# Four knobs raise the resonance and the envelope's throw: both are held.
	p = AKFlavor.build({silky_gritty = 1.0, woody_glassy = -1.0, shut_quack = 1.0, polite_farty = 1.0})
	if not _near(p.filter.resonance, AKFlavor.MAX_RESONANCE) or not _near(_row(p, "env2", "cutoff").amount, AKFlavor.MAX_ENV_CUTOFF_OCT):
		return "resonance %s, envelope throw %s" % [p.filter.resonance, _row(p, "env2", "cutoff").amount]
	# Rows with the same source and destination merge, amounts added.
	p = AKFlavor.build({solo_crowd = 1.0, polite_farty = 1.0, steady_wonky = 1.0})
	if not _near(_row(p, "random", "pitch").amount, 0.12 + 0.3 + 0.25):
		return "random -> pitch should add up to 0.67, got %s" % _row(p, "random", "pitch").amount
	# Gritty's, Wonky's and Lo-Fi's tapes are one machine; drift adds up.
	p = AKFlavor.build({silky_gritty = 1.0, steady_wonky = 1.0, lofi = true, solo_crowd = 1.0})
	var t: Dictionary = _fx(p, "tape")[0]
	if _fx(p, "tape").size() != 1 or not _near(t.drive_db, 20.0) or not _near(t.wow, 1.0) or not _near(t.hf_hz, 5500.0) or not _near(p.drift.cents, 46.0):
		return "one shared tape: %s, drift %s" % [str(t), str(p.drift)]
	# The heavy effects are budgeted: two at most, on every body, whatever is up.
	for b: Dictionary in AKFlavor.BODIES:
		# Full tilt, and the most oscillators: Silky's two sheen tones in place of Gritty's one.
		var most := _all_up()
		most.silky_gritty = -1.0
		var cases: Array = [_all_up(), most, {dry_drenched = 0.45, still_swirl = 1.0, silky_gritty = 1.0}]
		for seed in 60:
			cases.append(AKFlavor.randomise(seed, b.id))
		for c: Dictionary in cases:
			c.body = b.id
			var q := AKFlavor.build(c)
			if q.oscillators.size() > AKPatch.MAX_OSC or q.mods.size() > AKPatch.MAX_MODS or q.lfos.size() + 2 > AKPatch.MAX_LFO \
					or q.envelopes.size() + 3 > AKPatch.MAX_ENV or _modes(q) > AKPatch.MAX_MODES:
				return "%s: %d oscillators, %d rows, %d LFOs, %d envelopes, %d modes" % [str(c), q.oscillators.size(), q.mods.size(),
					q.lfos.size() + 2, q.envelopes.size() + 3, _modes(q)]
			var heavy := 0
			if q.mods.size() > AKPatch.MAX_MODS - 8:
				return "%s leaves %d rows for the macros" % [str(c), AKPatch.MAX_MODS - q.mods.size()]
			for e: Dictionary in q.effects:
				if String(e.type) in ["tape", "rotary", "spring", "granular"]:
					heavy += 1
			if heavy > 2:
				return "%s runs %d heavy effects" % [str(c), heavy]
			if q.effects.back().type != "limiter":
				return "%s: the limiter is not last" % str(c)
	p = AKFlavor.build({dry_drenched = 0.45, still_swirl = 1.0, silky_gritty = 1.0})
	if not _fx(p, "spring").is_empty() or _fx(p, "reverb")[0].mix <= AKFlavor.build({dry_drenched = 0.45}).effects.filter(
			func(e: Dictionary) -> bool: return e.type == "reverb")[0].mix:
		return "with a tape and a rotary running, the spring should give way to the room"
	# Lean's single voice gives way to Crowd.
	if AKFlavor.build({lean_beefy = -1.0, solo_crowd = 1.0}).unison != 7:
		return "Crowd should set the voice count over Lean"
	return ""


func test_each_lfo_control_has_its_own_lfo() -> String:
	var p := AKFlavor.build({solo_crowd = -1.0, still_swirl = 1.0, polite_farty = 1.0, steady_wonky = 1.0, pump = true})
	for pair in [["lfo1", "pitch"], ["lfo2", "pan"], ["lfo3", "amp"], ["lfo5", "amp"]]:
		if _row(p, pair[0], pair[1]).is_empty():
			return "no %s -> %s row" % pair
	if not _near(p.lfo1.rate_hz, 5.5) or not _near(p.lfo2.rate_hz, 3.5) or p.lfos[0].shape != "saw":
		return "LFO settings: %s, %s, %s" % [str(p.lfo1), str(p.lfo2), str(p.lfos)]
	# Wonky drifts the oscillators rather than using an LFO (lfo4 is free).
	if p.drift.is_empty() or _row(p, "lfo4", "pitch").size() > 0:
		return "Wonky should drift, not use lfo4"
	return ""


func test_chord_notes_follow_the_main_shape() -> String:
	var p := AKFlavor.build({note_chord = 1.0, silky_gritty = -1.0})
	var want: float = p.oscillators[0].position
	for o: Dictionary in p.oscillators:
		if o.shape == "morph" and not _near(o.position, want):
			return "a chord oscillator is at %s, the main one at %s" % [o.position, want]
	return ""


func test_settings_are_stored_and_go_stale() -> String:
	var st := {lean_beefy = 0.5, shut_quack = -0.25, pump = true}
	var p := AKFlavor.build(st)
	var back := AKFlavor.settings_of(p)
	if not _near(back.lean_beefy, 0.5) or not _near(back.shut_quack, -0.25) or not back.pump or back.wide:
		return "stored settings: %s" % str(back)
	if AKFlavor.is_stale(p):
		return "a fresh patch reads as edited"
	# Through a .tres and back.
	var path := "user://flavor_test.tres"
	if ResourceSaver.save(p, path) != OK:
		return "could not save the patch"
	var q: AKPatch = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	if q == null or not _near(AKFlavor.settings_of(q).lean_beefy, 0.5) or AKFlavor.is_stale(q):
		return "the settings did not survive a save and load"
	if AKFlavor.fingerprint(AKFlavor.build(AKFlavor.settings_of(q))) != AKFlavor.fingerprint(p):
		return "rebuilding from the stored settings gave another patch"
	# Edited elsewhere: the settings are kept but no longer describe the patch.
	var f: Dictionary = q.filter.duplicate()
	f.cutoff_hz = 900.0
	q.filter = f
	if not AKFlavor.is_stale(q) or AKFlavor.settings_of(q).is_empty():
		return "an edited patch should be stale and keep its settings"
	if AKFlavor.is_stale(AKPatch.new()) or not AKFlavor.settings_of(AKPatch.new()).is_empty():
		return "a plain patch is not a Flavor patch"
	return ""


func test_limiter_holds_a_resonance_stack() -> String:
	var p := AKFlavor.build({silky_gritty = 1.0, woody_glassy = -1.0, shut_quack = 1.0, polite_farty = 1.0})
	var b := AKSynth.render_notes(p, [{time_s = 0.0, note = "C2", velocity = 0.85, length_s = 0.2}], 0.4)
	var peak := linear_to_db(maxf(b.peak(), 1e-9))
	if peak > AKFlavor.CEILING_DB + 0.01:
		return "peak %.2f dBFS, over the ceiling" % peak
	if peak < -20.0:
		return "the note is nearly silent (%.1f dBFS)" % peak
	return ""


func test_loudness_gain_rule() -> String:
	var base := -15.0
	var w := AKFlavor.LOUDNESS_WINDOW
	# Inside the window: left alone.
	for l: float in [base, base + w, base - w]:
		if not _near(AKFlavor.gain_for({lufs = l, peak_db = -6.0}, base), 0.0):
			return "a sound %.1f LU from the base was changed" % (l - base)
	# Louder: down to the top of the window.
	if not _near(AKFlavor.gain_for({lufs = base + 7.3, peak_db = -1.5}, base), -4.3):
		return "a sound 7.3 LU over should come down 4.3 dB"
	# Quieter with headroom: up to the bottom of the window.
	if not _near(AKFlavor.gain_for({lufs = base - 8.0, peak_db = -12.0}, base), 5.0):
		return "a quiet sound with headroom should come up 5 dB"
	# Quieter but peaking near the ceiling: only as far as the peaks allow.
	if not _near(AKFlavor.gain_for({lufs = base - 5.6, peak_db = -1.7}, base), 0.7):
		return "a plucked sound should rise only 0.7 dB"
	if not _near(AKFlavor.gain_for({lufs = base - 10.4, peak_db = -0.7}, base), 0.0):
		return "a sound already peaking over the ceiling should not be raised"
	return ""


func test_level_sets_one_fixed_gain() -> String:
	var p := AKFlavor.build({lean_beefy = 1.0})
	var g := AKFlavor.level(p)
	if g >= 0.0:
		return "full Beefy is louder than the window and should come down (gain %.2f)" % g
	var stage: Array = _fx(p, "compressor").filter(func(e: Dictionary) -> bool: return e.get("flavor_gain", false))
	if stage.size() != 1 or not _near(stage[0].ratio, 1.0) or not _near(stage[0].makeup_db, g):
		return "the gain stage: %s" % str(stage)
	if p.effects[p.effects.size() - 2] != stage[0] or p.effects.back().type != "limiter":
		return "the gain stage should sit just ahead of the limiter"
	# Measuring ignores the stage, so levelling twice gives the same gain, once.
	if not _near(AKFlavor.level(p), g, 1e-3):
		return "levelling twice changed the result"
	if _fx(p, "compressor").filter(func(e: Dictionary) -> bool: return e.get("flavor_gain", false)).size() != 1:
		return "levelling twice stacked gain stages"
	if AKFlavor.is_stale(p) or not _near(p.get_meta(AKFlavor.META_KEY).level_gain_db, g, 1e-3):
		return "levelling should refresh the stored fingerprint and gain"
	return ""


## Save's levelling holds on the rebuilt knobs: full tilt (quiet on average, its
## dirt's offset taken off) comes up into the window.
func test_level_brings_full_tilt_into_the_window() -> String:
	var p := AKFlavor.build(_all_up())
	var g := AKFlavor.level(p)
	var m := AKFlavor.measure(p)
	var got := float(m.lufs) + g
	if got < AKFlavor.base_lufs() - AKFlavor.LOUDNESS_WINDOW - 0.5 and float(m.peak_db) + g < AKFlavor.CEILING_DB - 0.5:
		return "full tilt levelled to %.1f LUFS (base %.1f), peak %.1f dB, with headroom left" % [got, AKFlavor.base_lufs(), float(m.peak_db) + g]
	return ""


## Flavor v2 step 5 (macros): a saved sound's two most expressive moves as macro1 and
## macro2, silent at 0, carrying the sound toward the knob's new position at 1.
func test_macros_on_save() -> String:
	var st := {woody_glassy = 1.0, dry_drenched = 0.4, lofi = true}
	var plain := AKFlavor.build(st)
	var p := AKFlavor.build(st)
	AKFlavor.level(p)
	var names := AKFlavor.add_macros(p)
	if names != PackedStringArray(["Less Glassy", "Drenched"]) or AKPatch.macro_names(p) != PackedStringArray(["Less Glassy", "Drenched", "", ""]):
		return "macros: %s, names %s" % [str(names), str(AKPatch.macro_names(p))]
	if p.macros != [0.0, 0.0, 0.0, 0.0] or AKFlavor.is_stale(p) or p.mods.size() > AKPatch.MAX_MODS:
		return "the macros should rest at 0, inside the matrix, with the fingerprint refreshed"
	var info: Array = p.get_meta(AKFlavor.META_KEY).macros
	if info.size() != 2 or info[0].knob != "woody_glassy" or not _near(info[0].to, 0.05) or info[1].knob != "dry_drenched":
		return "the stored moves: %s" % str(info)
	if p.mods.filter(func(r: Dictionary) -> bool: return r.source == "macro1" or r.get("via", "") == "macro1").is_empty():
		return "macro 1 has no rows"
	# At 0 the sound is the saved one; at 1 it moves toward the knob's new position.
	var notes := AKFlavor.reference_notes()
	var a := AKSynth.render_notes(plain, notes, 2.6)
	var q: AKPatch = p.duplicate(true)
	AKFlavor._set_gain(q, 0.0)
	var b := AKSynth.render_notes(q, notes, 2.6)
	for i in range(0, a.frames(), 5):
		if absf(a.l[i] - b.l[i]) > 1e-6:
			return "with the macros at 0 the sound changed (at sample %d)" % i
	q.macros = [1.0, 0.0, 0.0, 0.0]
	var target := AKFlavor.clean(st)
	target.woody_glassy = 0.05
	var c0 := float(AKSoundFeatures.of(a).centroid_hz)
	var c1 := float(AKSoundFeatures.of(AKSynth.render_notes(q, notes, 2.6)).centroid_hz)
	var ct := float(AKSoundFeatures.of(AKSynth.render_notes(AKFlavor.build(target), notes, 2.6)).centroid_hz)
	if absf(c1 - ct) > 0.5 * absf(c0 - ct):
		return "Less Glassy at 1 should come most of the way to Glassy 0.05: brightness %d -> %d, target %d" % [c0, c1, ct]
	# Re-levelling keeps the macros; adding them twice doesn't stack rows.
	var rows := p.mods.size()
	AKFlavor.level(p)
	AKFlavor.add_macros(p)
	if p.mods.size() != rows or not p.get_meta(AKFlavor.META_KEY).has("macros"):
		return "adding the macros again changed the rows (%d -> %d)" % [rows, p.mods.size()]
	# Every body at full tilt and random settings: the macro rows fit and compile.
	for bd: Dictionary in AKFlavor.BODIES:
		for c: Dictionary in [_all_up(), AKFlavor.randomise(11, bd.id), {}]:
			c.body = bd.id
			var r := AKFlavor.build(c)
			var n := AKFlavor.add_macros(r)
			if n.is_empty() or r.mods.size() > AKPatch.MAX_MODS:
				return "%s: macros %s, %d rows" % [bd.id, str(n), r.mods.size()]
	if not AKFlavor.add_macros(AKPatch.new()).is_empty():
		return "a patch not made by Flavor gets no macros"
	return ""


func test_randomise_and_mutate() -> String:
	var a := AKFlavor.randomise(7)
	if a != AKFlavor.randomise(7) or a == AKFlavor.randomise(8):
		return "randomise should depend on its seed and nothing else"
	# Randomise picks the body too (seeded, so the same body for the same seed),
	# and every body turns up; given a body, the knobs are the ones the seed draws.
	var bodies := {}
	for seed in 120:
		bodies[AKFlavor.randomise(seed).body] = true
	if bodies.size() != AKFlavor.BODIES.size():
		return "randomise picked %d of %d bodies over 120 seeds" % [bodies.size(), AKFlavor.BODIES.size()]
	var pinned := AKFlavor.randomise(7, a.body)
	if pinned != a:
		return "randomise(seed, its own body) should be randomise(seed)"
	if AKFlavor.randomise(7, "kazoo").body != a.body:
		return "an unknown body should fall back to the drawn one"
	var far := 0
	for seed in 40:
		var d := AKFlavor.randomise(seed)
		for k: Dictionary in AKFlavor.KNOBS:
			var v: float = d[k.id]
			if v > 1.0 or v < (-1.0 if k.two_way else 0.0):
				return "%s out of range: %s" % [k.id, v]
			if absf(v) >= 0.5:
				far += 1
	# Three or four knobs pushed far each time, the rest near rest.
	if far < 40 * 3 or far > 40 * 5:
		return "%d knobs pushed far over 40 sounds" % far
	var m := AKFlavor.mutate(a, 3, 0.15)
	if m != AKFlavor.mutate(a, 3, 0.15) or m == a:
		return "mutate should move the settings, the same way for the same seed"
	if m.body != a.body:
		return "mutate should keep the body"
	var moved := 0.0
	for k: Dictionary in AKFlavor.KNOBS:
		moved = maxf(moved, absf(float(m[k.id]) - float(a[k.id])))
		if float(m[k.id]) > 1.0 or float(m[k.id]) < (-1.0 if k.two_way else 0.0):
			return "mutate took %s out of range" % k.id
	if moved > 0.6:
		return "a small mutation moved a knob by %.2f" % moved
	return ""
