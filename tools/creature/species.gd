# SPDX-License-Identifier: Apache-2.0
## The prototype's species (see creature.gd): one mouth each, a bold root, at most a close accent and a click.
extends RefCounted

const NAMES := ["bleep", "wozz", "skrit", "mogg", "liri", "ulkha", "plip", "oum", "wanderer", "seer", "trader"]


## Partway from species `a` to `b` (t = 0..1): numbers blend (the throat's size and pitch in semitones, so evenly to the
## ear); anything else, such as the accent, the knocks inside and the room, comes from whichever is nearer.
static func between(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var out := (a if t < 0.5 else b).duplicate(true)
	for k: String in a:
		if b.has(k) and (a[k] is float or a[k] is int) and (b[k] is float or b[k] is int):
			out[k] = lerpf(float(a[k]), float(b[k]), t)
	for k: String in ["sub", "body", "growl", "slack", "fry", "breath"]:   # what only one of them has fades in or out
		if a.has(k) != b.has(k):
			out[k] = float(a.get(k, 0.0)) * (1.0 - t) + float(b.get(k, 0.0)) * t
	if a.has("inside") and t < 0.5:
		out.inside = a.inside
		out.inside_level = float(a.get("inside_level", 1.0)) / (1.0 - t)   # quieter as it leaves
	out.name = "%s_%s_%d" % [a.name, b.name, roundi(t * 100.0)]
	return out


static func get_species(name: String) -> Dictionary:
	match name:
		"bleep":   # a small droid: a beep with a mouth, chirps and whoos on the stresses
			return {name = name, tempo = 0.9, range = 7.0, note = 74.0, mouth = "filter", wave = "triangle", level = 0.6, open = 1.2, q = 2.2, fm = 0.6, ratio = 2.0, hiss_fm = 5.0, hiss = 0.12, linger = 1.9, hiss_at = 1.2, hiss_q = 2.5, breath = 0.0, drift = 0.0, sway = 0.0, jitter = 0.0,
				vowel_pitch = 1.3, glide = 0.022, bend = 4.0, figures = ["rise", "fall", "arch", "hook", "flat"], fancy = 0.45, fancies = ["whoo", "whoo", "warble", "trill", "steps", "steps_down"], fancy_span = 1.5, uneven = 0.0,
				fx = [{type = "eq", mid_db = 2.0, mid_hz = 1700.0}, {type = "reverb", room = 0.3, damp = 0.4, mix = 0.06}]}
		"wozz":   # a bigger, older one: a buzzer with a mouth
			return {name = name, tempo = 0.85, range = 5.0, note = 55.0, mouth = "filter", wave = "pulse", width = 0.32, level = 0.4, open = 1.1, q = 2.0, hiss = 0.22, linger = 1.4, hiss_at = 0.8, hiss_q = 2.0, breath = 0.0, drift = 0.0, sway = 0.0, jitter = 0.0,
				accent = {over = [7.0, 5.0, 12.0], wave = "pulse", level = 0.3}, vowel_pitch = 0.8, glide = 0.018, bend = 2.5, figures = ["fall", "flat", "rise", "arch"], fancy = 0.25, fancies = ["steps", "steps_down", "warble"], fancy_span = 1.6, uneven = 0.0,
				fx = [{type = "eq", low_db = -2.0, low_hz = 160.0}, {type = "reverb", room = 0.3, damp = 0.5, mix = 0.05}]}
		"skrit":   # insect and squid: a gargle that clicks its stops
			return {name = name, tempo = 0.78, click = 40.0, range = 4.0, note = 46.0, wave = "pulse", width = 0.14, level = 2.6, sub = 0.25, breath = 1.0, hiss = 0.6, hiss_at = 0.8, hiss_top = 5000.0, set = "tenor", size = 3.0, q = 1.6, growl = 0.45, growl_hz = 29.0, slack = 7.0, jitter = 0.2,
				accent = {over = [12.0, 7.0, 10.0], level = 0.35}, consonants = 1.15, bend = 2.5, figures = ["fall", "arch", "dip"], fancy = 0.2, fancies = ["warble", "trill"], tissue_hz = 1500.0, inside = {k = [["k", -5.0, 0.9]], g = [["k", -8.0, 0.7]], Q = [["k", -8.0, 0.8]], t = [["tick", -16.0, 0.7]], C = [["k", 0.0, 0.7]], p = [["p", -4.0, 0.7]], X = [["k", -9.0, 0.6]]}, inside_level = 4.0,
				fx = [{type = "eq", low_db = 1.5, low_hz = 140.0}, {type = "reverb", room = 0.3, damp = 0.7, mix = 0.03}]}
		"mogg":   # hippo-sized: chest and lips, a tone a fifth to an octave over the grunt
			return {name = name, tempo = 0.7, range = 4.0, note = 36.0, wave = "saw", stack = 2, level = 3.2, sub = 0.2, body = 0.1, breath = 1.6, hiss = 0.8, hiss_at = 0.45, hiss_q = 1.2, hiss_top = 3800.0, set = "bass", size = -5.0, q = 1.5, growl = 0.4, growl_hz = 19.0, slack = 4.0, jitter = 0.15,
				accent = {over = [12.0, 7.0, 12.0], wave = "saw", level = 0.4}, blend = 1.3, bend = 2.5, figures = ["fall", "fall", "arch", "hook"],
				tissue_hz = 700.0, inside = {k = [["log", 4.0, 0.8], ["k", -14.0, 0.6]], g = [["log", 2.0, 0.8]], t = [["k", -10.0, 0.6]], p = [["p", -15.0, 1.0]], b = [["p", -17.0, 0.9]], C = [["k", -12.0, 0.6]], Q = [["log", 0.0, 0.8]], beat = [["log", -3.0, 0.5]]}, inside_level = 2.5,
				fx = [{type = "bonsai", bass_hz = 110.0, boost_db = 2.0, harmonics = 0.3, drive_db = 3.0}, {type = "reverb", room = 0.5, damp = 0.8, mix = 0.06}]}
		"liri":   # a bird that talks: a whistle with a mouth, a second one a third to a fifth under it
			return {name = name, tempo = 0.8, range = 5.0, note = 83.0, mouth = "filter", wave = "triangle", level = 0.6, open = 1.0, q = 1.3, hiss = 0.13, hiss_at = 1.5, hiss_q = 1.5, breath = 0.08, drift = 2.0, sway = 0.15, jitter = 0.06,
				accent = {over = [-5.0, -4.0, -7.0, -3.0], wave = "sine", level = 0.4}, vowel_pitch = 1.2, glide = 0.03, bend = 3.0, figures = ["arch", "rise", "fall", "hook"], fancy = 0.4, fancies = ["trill", "warble", "whoo"], fancy_span = 0.8, uneven = 0.3,
				fx = [{type = "reverb", room = 0.6, damp = 0.5, mix = 0.1, predelay_ms = 18.0}]}
		"ulkha":   # two throats in one: the second clashes, and agrees at the end
			return {name = name, tempo = 0.68, range = 3.0, note = 43.0, wave = "saw", level = 2.6, body = 0.05, breath = 0.8, hiss = 0.5, hiss_at = 0.6, hiss_top = 4500.0, set = "bass", size = 0.0, q = 2.0, growl = 0.12, growl_hz = 24.0, slack = 3.0, jitter = 0.08,
				accent = {over = [6.0, 1.0, 13.0, 11.0], home = [7.0, 12.0], wave = "saw", level = 0.6}, vowels = 1.25, blend = 1.4, bend = 1.5, figures = ["flat", "fall", "arch"],
				tissue_hz = 800.0, inside = {k = [["log", 9.0, 0.7]], g = [["log", 7.0, 0.7]], t = [["block", -8.0, 0.5]], p = [["p", -12.0, 0.8]], Q = [["log", 5.0, 0.7]], C = [["block", -10.0, 0.5]]}, inside_level = 2.3,
				fx = [{type = "reverb", room = 0.75, damp = 0.6, mix = 0.12, predelay_ms = 25.0}]}
		"plip":   # water: a round boop with lips
			return {name = name, tempo = 0.8, range = 6.0, note = 60.0, mouth = "filter", wave = "sine", level = 0.7, open = 1.2, q = 1.0, fm = 0.9, ratio = 1.0, hiss = 0.07, hiss_at = 0.6, hiss_q = 3.0, breath = 0.03, drift = 1.0, jitter = 0.05, sway = 0.1,
				vowel_pitch = 1.8, glide = 0.026, bend = 4.0, figures = ["rise", "hook", "rise", "dip"], fancy = 0.3, fancies = ["chirps", "warble"], fancy_span = 1.0, uneven = 0.4, consonants = 0.9,
				fx = [{type = "reverb", room = 0.45, damp = 0.5, mix = 0.09}]}
		"oum":   # whale-sized and slow: a moan that bends, an octave or a fifth shadowing it
			return {name = name, tempo = 0.52, range = 5.0, note = 52.0, wave = "saw", level = 2.4, body = 0.04, breath = 0.35, hiss = 0.4, hiss_top = 4000.0, hiss_at = 0.5, set = "bass", size = -3.0, q = 1.8, growl = 0.05, growl_hz = 34.0, slack = 2.0, jitter = 0.05, sway = 0.25,
				accent = {over = [12.0, 7.0, 5.0], wave = "triangle", level = 0.5}, vowels = 1.4, consonants = 0.85, blend = 1.2, glide = 0.09, bend = 4.5, figures = ["hook", "fall", "arch", "whoo"],
				tissue_hz = 600.0, inside = {k = [["log", 7.0, 0.7]], g = [["log", 5.0, 0.7]], p = [["p", -14.0, 0.9]], b = [["p", -16.0, 0.8]], t = [["log", 12.0, 0.5]], Q = [["log", 3.0, 0.7]], C = [["log", 10.0, 0.5]]}, inside_level = 2.3,
				fx = [{type = "eq", high_db = -3.0, high_hz = 6000.0}, {type = "reverb", room = 0.85, damp = 0.9, mix = 0.18, predelay_ms = 30.0}]}
		# The human register: a throat of human size at human pitch (size 12 leaves the formants where a person's are),
		# each made alien by one thing.
		"wanderer":   # a man's voice, gravelled, with a quiet second voice an octave or a fifth below (throat singing)
			return {name = name, tempo = 0.95, range = 4.0, note = 45.0, wave = "saw", level = 2.2, body = 0.2, breath = 0.5, hiss = 0.45, hiss_at = 1.2, hiss_top = 5500.0, set = "bass", size = 10.0, q = 1.3, growl = 0.22, growl_hz = 36.0, slack = 1.5, jitter = 0.08, sway = 0.12,
				accent = {over = [-12.0, -12.0, -7.0], home = [-12.0], wave = "saw", level = 0.3}, bend = 2.5, figures = ["fall", "arch", "flat", "fall"],
				fx = [{type = "eq", low_db = 2.0, low_hz = 150.0, mid_db = 4.5, mid_hz = 2500.0, mid_q = 0.8, high_db = -4.0, high_hz = 7000.0}, {type = "reverb", room = 0.35, damp = 0.6, mix = 0.05}]}
		"seer":   # a woman's pitch in a longer throat than it should have, breathy, creaking at the end of a statement
			return {name = name, tempo = 0.88, range = 5.0, note = 55.0, wave = "saw", level = 1.8, body = 0.2, breath = 1.0, hiss = 0.36, hiss_at = 1.3, hiss_top = 6000.0, set = "alto", size = 9.0, q = 1.2, growl = 0.0, growl_hz = 42.0, slack = 2.0, fry = 0.75, jitter = 0.06, sway = 0.2,
				vowels = 1.1, blend = 1.15, glide = 0.045, bend = 3.0, figures = ["arch", "fall", "rise", "hook"],
				fx = [{type = "eq", mid_db = 4.5, mid_hz = 2800.0, mid_q = 0.8, high_db = -3.0, high_hz = 7000.0}, {type = "reverb", room = 0.55, damp = 0.5, mix = 0.09, predelay_ms = 15.0}]}
		"trader":   # quick and nasal: a hum under the vowels, a hollow where a mouth would ring, and bright edges
			return {name = name, tempo = 1.0, range = 6.0, note = 50.0, wave = "pulse", width = 0.3, level = 2.2, body = 0.2, breath = 0.4, hiss = 0.36, hiss_at = 1.2, hiss_top = 5500.0, set = "tenor", size = 11.0, q = 1.6, growl = 0.05, growl_hz = 30.0, slack = 1.0, jitter = 0.07, sway = 0.15,
				consonants = 0.9, bend = 3.5, figures = ["rise", "arch", "hook", "fall"], fancy = 0.15, fancies = ["warble"], fancy_span = 1.2,
				fx = [{type = "eq", low_db = 0.0, low_hz = 260.0, mid_db = -6.0, mid_hz = 1000.0, mid_q = 1.4, high_db = 3.0, high_hz = 2400.0}, {type = "reverb", room = 0.3, damp = 0.5, mix = 0.05}]}
	return {}
