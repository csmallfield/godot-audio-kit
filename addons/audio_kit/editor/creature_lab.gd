# SPDX-License-Identifier: Apache-2.0
## The Sound Lab's Creature page: written words spoken by things that aren't people (the prototype in
## res://tools/creature/, played here so it can be tried by ear before it moves into the kit).
##
##   Text        the line; it replays a moment after each edit. "Sounds" takes it as sounds already
##               (capitals: C ch, J j, S sh, T th, X kh, G ng, R a roll, Q a catch; ! | # clicks)
##   Voice       a species, or partway from one to another (Blend)
##   Language    the sounds, rhythm and melody it speaks with, each after a real one
##   Voice knobs offsets and scales on the species, so they keep when the species changes
##   Language knobs the language's own values, reset when the language changes
##   Copy        the settings as one line of text, to paste into a note or a message
##   Save WAV    writes the line to res://out/creature/tab/
##   Save to sounds  writes it to res://audio/samples/creature/, where the Loops and
##               Sequencer pages list it as a sound
@tool
class_name AKCreatureLab
extends VBoxContainer

const Creature := preload("res://tools/creature/creature.gd")
const Species := preload("res://tools/creature/species.gd")
const Languages := preload("res://tools/creature/languages.gd")

const AUTO_DELAY_S := 0.5
const SAVE_DIR := "res://out/creature/tab/"
const SOUNDS_DIR := "res://audio/samples/creature/"
const LINES := ["The birch canoe slid on the smooth planks.",
	"Four hours of steady work faced us. Where did you come from?",
	"Hey! Get out of here, you stupid thing. I told you twice.",
	"kaa, koo, daa, doo, baa, boo.",
	"spht, Sk, kSa, ptht.",
	"Ska bodo kSa, ptaa kooba spht."]
## Which lines are sounds already.
const RAW_LINES := [3, 4, 5]
## Voice knobs: [key, label, lo, hi, default, unit, tip].
const VOICE_KNOBS := [
	["pitch", "Pitch", -24.0, 24.0, 0.0, "st", "Up or down from the species' own note."],
	["size", "Size", -12.0, 12.0, 0.0, "st", "The throat: up is a bigger body (lower formants) at the same pitch. Throats only."],
	["speed", "Speed", 0.5, 1.6, 1.0, "x", "How fast it talks, on top of the language's rate."],
	["melody", "Melody", 0.0, 2.5, 1.0, "x", "How far the pitch moves: 0 is a monotone."],
	["hiss", "Hiss", 0.0, 1.5, 0.35, "x", "How loud s, sh, f and the breath after stops are, against the species' own (0.35 is where it was left)."],
	["fricative", "Hiss length", 0.2, 1.5, 0.4, "x", "How long s, sh, f and kh last: lower keeps the hiss to a small share of the speech."],
	["pop", "Pop", -18.0, 12.0, 0.0, "dB", "The burst as a stop opens (k, t, p, and softer for g, d, b)."],
	["breath", "Breath", 0.0, 2.5, 1.0, "x", "Air through the mouth with the voice."],
	["growl", "Growl", 0.0, 3.0, 1.0, "x", "Roughness in the throat."],
	["body", "Body", 0.0, 3.0, 1.0, "x", "The plain fundamental under the voice: more is rounder and warmer."],
	["fry", "Creak", 0.0, 1.0, 0.0, "+", "Creak and a drop in pitch at the ends of statements (added to the species' own)."],
	["accent", "Accent", 0.0, 2.5, 1.0, "x", "The second pitch saying the same thing (0 = off). Not every species has one."],
	["inside", "Knocks", 0.0, 2.5, 1.0, "x", "Knocks in the throat and chest, behind the mouth (0 = off). Not every species has them."],
	["room", "Room", 0.0, 3.0, 1.0, "x", "The species' reverb."],
]
## Language knobs: [key, label, lo, hi, default when the language has none, unit, tip].
const LANG_KNOBS := [
	["rate", "Rate", 0.4, 1.6, 1.0, "x", "Syllables a second."],
	["vowel", "Vowels", 0.3, 2.5, 1.0, "x", "How long vowels last."],
	["stress", "Stress", 0.0, 1.5, 0.5, "", "How much longer a stressed syllable is."],
	["join", "Join", 0.0, 1.0, 0.3, "", "0: stops shut hard and words break apart; 1: everything runs together."],
	["edge", "Edge", 0.0, 1.0, 1.0, "", "How sharply stops shut and open: 0 soft, 1 hard."],
	["leak", "Leak", 0.0, 0.4, 0.0, "", "The least voice left through a closure or a hiss: 0 shuts fully, more keeps a hum."],
	["aspirate", "Aspirate", 0.0, 2.5, 1.0, "x", "How long the breath after p, t and k lasts."],
]

var player: AudioStreamPlayer
## The last render: {buf, plan, layers}.
var last := {}
var _text: TextEdit
var _raw: CheckBox
var _auto: CheckBox
var _a: OptionButton
var _b: OptionButton
var _blend: AKParamSlider
var _lang: OptionButton
var _voice := {}
var _langk := {}
var _wave: Control
var _heard: Label
var _status: Label
var _replay_at := -1.0
var _saves := 0


func _init() -> void:
	name = "Creature"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	player = AudioStreamPlayer.new()
	add_child(player)
	_build()
	_use_language(_lang.selected)


func _process(delta: float) -> void:
	if _replay_at >= 0.0:
		_replay_at -= delta
		if _replay_at < 0.0:
			play()


## The species as the knobs make it.
func species() -> Dictionary:
	var a := Species.get_species(_a.get_item_text(_a.selected))
	var bn := _b.get_item_text(_b.selected)
	var t := _blend.get_value()
	var sp := a.duplicate(true) if bn == "-" or t <= 0.0 else Species.between(a, Species.get_species(bn), t)
	var k := func(key: String) -> float: return (_voice[key] as AKParamSlider).get_value()
	sp.note = float(sp.note) + k.call("pitch")
	if sp.has("size"):
		sp.size = float(sp.size) + k.call("size")
	sp.tempo = float(sp.get("tempo", 1.0)) * k.call("speed")
	sp.range = float(sp.get("range", 5.0)) * k.call("melody")
	sp.bend = float(sp.get("bend", 2.0)) * k.call("melody")
	sp.hiss = float(sp.get("hiss", 0.5)) * k.call("hiss")
	sp.hiss_top = minf(float(sp.get("hiss_top", 6000.0)), 4500.0)
	sp.fricative = k.call("fricative")
	sp.pop = k.call("pop")
	sp.breath = float(sp.get("breath", 0.0)) * k.call("breath")
	if sp.has("growl"):
		sp.growl = float(sp.growl) * k.call("growl")
	if sp.has("body"):
		sp.body = float(sp.body) * k.call("body")
	if k.call("fry") > 0.0 or sp.has("fry"):
		sp.fry = clampf(float(sp.get("fry", 0.0)) + k.call("fry"), 0.0, 1.0)
	if sp.has("accent"):
		if k.call("accent") <= 0.0:
			sp.erase("accent")
		else:
			sp.accent.level = float(sp.accent.get("level", 0.3)) * k.call("accent")
	if sp.has("inside"):
		if k.call("inside") <= 0.0:
			sp.erase("inside")
		else:
			sp.inside_level = float(sp.get("inside_level", 1.0)) * k.call("inside")
	if sp.has("fx"):
		for d: Dictionary in sp.fx:
			if d.get("type") == "reverb":
				d.mix = float(d.get("mix", 0.05)) * k.call("room")
	if _raw.button_pressed:
		sp.raw = true
	return sp


## The language as the knobs make it.
func language() -> Dictionary:
	var lang := Languages.get_language(_lang.get_item_text(_lang.selected)).duplicate(true)
	for row: Array in LANG_KNOBS:
		lang[row[0]] = (_langk[row[0]] as AKParamSlider).get_value()
	return lang


func render() -> AKBuffer:
	var t0 := Time.get_ticks_msec()
	last = Creature.say(_text.text, species(), language())
	var b: AKBuffer = last.buf
	b.apply_gain(db_to_linear(-18.0 - AKDynamics.lufs(b)))
	AKDynamics.limit(b, -1.0)
	var heard := PackedStringArray()
	for w: Dictionary in last.plan.words:
		heard.append(String(w.sounds))
	_heard.text = "Heard as: " + " ".join(heard)
	_status.text = "%.2f s of speech, made in %d ms" % [b.frames() / float(b.sample_rate), Time.get_ticks_msec() - t0]
	_wave.call(&"set_buffer", b)
	return b


func play() -> void:
	_replay_at = -1.0
	if _text.text.strip_edges() == "":
		return
	player.stream = render().to_stream()
	player.play()


func stop() -> void:
	_replay_at = -1.0
	player.stop()


## The settings as one line, for a note or a message.
func describe() -> String:
	var bn := _b.get_item_text(_b.selected)
	var who := _a.get_item_text(_a.selected)
	if bn != "-" and _blend.get_value() > 0.0:
		who += " > %s %d%%" % [bn, roundi(_blend.get_value() * 100.0)]
	var parts := PackedStringArray([who, _lang.get_item_text(_lang.selected) + (" (sounds)" if _raw.button_pressed else "")])
	for row: Array in VOICE_KNOBS:
		var v: float = (_voice[row[0]] as AKParamSlider).get_value()
		if not is_equal_approx(v, row[4]):
			parts.append("%s %s" % [String(row[1]).to_lower(), _num(v)])
	var base := Languages.get_language(_lang.get_item_text(_lang.selected))
	for row: Array in LANG_KNOBS:
		var v: float = (_langk[row[0]] as AKParamSlider).get_value()
		if not is_equal_approx(v, float(base.get(row[0], row[4]))):
			parts.append("%s %s" % [String(row[1]).to_lower(), _num(v)])
	return " | ".join(parts) + ' | "%s"' % _text.text.strip_edges()


func copy_settings() -> void:
	DisplayServer.clipboard_set(describe())
	_status.text = "Copied: " + describe()


func save_wav(dir := SAVE_DIR) -> String:
	if last.is_empty():
		render()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var who := _a.get_item_text(_a.selected)
	if _b.get_item_text(_b.selected) != "-" and _blend.get_value() > 0.0:
		who += "_" + _b.get_item_text(_b.selected) + str(roundi(_blend.get_value() * 100.0))
	var path := ""
	while path == "" or FileAccess.file_exists(path):
		_saves += 1
		path = dir + "%s_%s_%d.wav" % [who, _lang.get_item_text(_lang.selected), _saves]
	(last.buf as AKBuffer).save_wav(path)
	var txt := FileAccess.open(path.get_basename() + ".txt", FileAccess.WRITE)
	if txt:
		txt.store_line(describe())
	_status.text = "Saved %s (settings beside it in a .txt)" % path
	return path


## Save the line among the project's sounds, so the Loops and Sequencer pages list it.
func save_to_sounds() -> String:
	var path := save_wav(SOUNDS_DIR)
	AK.refresh_editor_files()
	_status.text = "Saved %s: it's in the Sounds lists of the Loops and Sequencer pages" % path
	return path


func reset_voice() -> void:
	for row: Array in VOICE_KNOBS:
		(_voice[row[0]] as AKParamSlider).set_value(row[4])
	_schedule()


static func _num(v: float) -> String:
	return str(snappedf(v, 0.01))


func _use_language(i: int) -> void:
	var base := Languages.get_language(_lang.get_item_text(i))
	for row: Array in LANG_KNOBS:
		(_langk[row[0]] as AKParamSlider).set_value(float(base.get(row[0], row[4])))


func _schedule() -> void:
	if _auto and _auto.button_pressed:
		_replay_at = AUTO_DELAY_S


func _exit_tree() -> void:
	stop()


func _label(text: String, dim := false) -> Label:
	var l := Label.new()
	l.text = text
	if dim:
		l.modulate = Color(1, 1, 1, 0.6)
	return l


func _species_menu(none: bool) -> OptionButton:
	var o := OptionButton.new()
	o.custom_minimum_size = AKUiScale.px(120, 0)
	if none:
		o.add_item("-")
	for n: String in Species.NAMES:
		o.add_item(n)
	o.item_selected.connect(func(_i: int) -> void: _schedule())
	return o


func _knob(row: Array, value: float) -> AKParamSlider:
	var s := AKParamSlider.make(row[1], row[2], row[3], value, {unit = row[5], width = AKUiScale.px(76, 0).x, tip = row[6]})
	s.custom_minimum_size.x = AKUiScale.px(300, 0).x
	s.changed.connect(func(_v: float) -> void: _schedule())
	return s


func _build() -> void:
	var title := _label("Creature speech (prototype)")
	title.add_theme_font_size_override(&"font_size", roundi(15 * AKUiScale.factor()))
	title.modulate = Color(1.0, 0.81, 0.23)
	add_child(title)
	var lrow := HBoxContainer.new()
	add_child(lrow)
	lrow.add_child(_label("Lines"))
	var lines := OptionButton.new()
	lines.custom_minimum_size = AKUiScale.px(320, 0)
	lines.add_item("(pick a line)")
	for l: String in LINES:
		lines.add_item(l)
	lines.item_selected.connect(func(i: int) -> void:
		if i <= 0:
			return
		_text.text = LINES[i - 1]
		_raw.button_pressed = (i - 1) in RAW_LINES
		lines.select(0)
		_schedule())
	lrow.add_child(lines)
	_raw = CheckBox.new()
	_raw.text = "Sounds"
	_raw.tooltip_text = "The text is sounds already, not words: kaa, Sk, kSa ... Capitals: C ch, J j, S sh, T th, X kh, G ng, R a roll, Q a catch; ! | # are clicks."
	_raw.toggled.connect(func(_on: bool) -> void: _schedule())
	lrow.add_child(_raw)
	_text = TextEdit.new()
	_text.text = LINES[1]
	_text.custom_minimum_size = AKUiScale.px(0, 56)
	_text.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_text.placeholder_text = "Type a line for the creature to say."
	_text.text_changed.connect(_schedule)
	add_child(_text)
	var row := HBoxContainer.new()
	add_child(row)
	row.add_child(_label("Voice"))
	_a = _species_menu(false)
	_a.select(Species.NAMES.find("mogg"))
	row.add_child(_a)
	row.add_child(_label("toward"))
	_b = _species_menu(true)
	_b.select(Species.NAMES.find("wanderer") + 1)
	row.add_child(_b)
	_blend = AKParamSlider.make("Blend", 0.0, 1.0, 0.7, {width = AKUiScale.px(50, 0).x,
		tip = "How far from the first species to the second: numbers blend, the rest comes from the nearer one."})
	_blend.custom_minimum_size.x = AKUiScale.px(240, 0).x
	_blend.changed.connect(func(_v: float) -> void: _schedule())
	row.add_child(_blend)
	row.add_child(_label("Language"))
	_lang = OptionButton.new()
	for n: String in Languages.NAMES:
		_lang.add_item(n)
	_lang.select(Languages.NAMES.find("clipped"))
	_lang.tooltip_text = "smooth ~ Tamil, tonal ~ Mandarin, click ~ Xhosa, clipped ~ Georgian, rolling ~ Italian, open ~ Maori, even ~ Japanese, fused: strong stops and knotted hisses."
	_lang.item_selected.connect(func(i: int) -> void:
		_use_language(i)
		_schedule())
	row.add_child(_lang)
	var brow := HBoxContainer.new()
	add_child(brow)
	for b: Array in [["Play", play], ["Stop", stop], ["Copy settings", copy_settings], ["Save WAV", func() -> void: save_wav()], ["Save to sounds", func() -> void: save_to_sounds()], ["Reset voice knobs", reset_voice]]:
		var btn := Button.new()
		btn.text = b[0]
		btn.pressed.connect(b[1])
		brow.add_child(btn)
	_auto = CheckBox.new()
	_auto.text = "Replay when edited"
	_auto.button_pressed = true
	brow.add_child(_auto)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override(&"separation", roundi(24 * AKUiScale.factor()))
	add_child(cols)
	var vc := VBoxContainer.new()
	cols.add_child(vc)
	vc.add_child(_label("Voice", true))
	var grid := GridContainer.new()
	grid.columns = 2
	vc.add_child(grid)
	for r: Array in VOICE_KNOBS:
		_voice[r[0]] = _knob(r, r[4])
		grid.add_child(_voice[r[0]])
	var lc := VBoxContainer.new()
	cols.add_child(lc)
	lc.add_child(_label("Language", true))
	for r: Array in LANG_KNOBS:
		_langk[r[0]] = _knob(r, r[4])
		lc.add_child(_langk[r[0]])
	_wave = AKAuditionDock._Wave.new()
	_wave.custom_minimum_size = AKUiScale.px(0, 100)
	add_child(_wave)
	_heard = _label("", true)
	_heard.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_heard.tooltip_text = "The line as sounds, after the language turned known words into its own."
	add_child(_heard)
	_status = _label("", true)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_status)
