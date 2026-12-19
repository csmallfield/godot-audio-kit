# SPDX-License-Identifier: Apache-2.0
## The Loops page's drum pattern browser: the kit's patterns and the project's own, with a
## search and a style menu that counts what each choice leaves. A click opens a pattern as a
## new beat on the kit in use; a double-click (or Enter) also plays it. **Save loop as
## pattern** keeps the open drum loop as one of yours.
@tool
class_name AKPatternBrowser
extends VBoxContainer

## A pattern was clicked.
signal pattern_selected(pattern: AKDrumPattern)
## A pattern was double-clicked.
signal pattern_activated(pattern: AKDrumPattern)
## Save loop as pattern was pressed.
signal save_requested
## Delete was pressed on one of your patterns.
signal delete_requested(pattern: AKDrumPattern)

const SOURCES := ["", "factory", "yours"]
const SOURCE_LABELS := ["all", "kit", "yours"]

var library := AKDrumPatterns.new()
## Take the pattern's tempo when it opens.
var use_tempo := true

var _search: LineEdit
var _style: OptionButton
var _source: OptionButton
var _list: ItemList
var _count: Label
var _detail: Label
var _delete: Button
var _problems: Label
var _shown: Array[AKDrumPattern] = []
var _loaded := false


func _init() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	custom_minimum_size = AKUiScale.px(190, 0)
	_build()
	visibility_changed.connect(func() -> void:
		if is_visible_in_tree() and not _loaded:
			refresh())


## Read the kit's patterns and the project's (the first time the tab shows, after a save).
func refresh() -> void:
	_loaded = true
	library.load_all()
	_problems.text = "\n".join(library.problems)
	_problems.visible = not library.problems.is_empty()
	_fill()


func set_project_dir(dir: String) -> void:
	library.project_dir = dir
	if _loaded:
		refresh()


func set_search(text: String) -> void:
	_search.text = text
	_fill()


## Show one style ("" = all).
func set_style(style: String) -> void:
	_style.select(0)
	for i in _style.item_count:
		if String(_style.get_item_metadata(i)) == style and style != "":
			_style.select(i)
	_fill()


## The patterns listed, in order.
func shown() -> Array[AKDrumPattern]:
	return _shown


func selected() -> AKDrumPattern:
	var sel := _list.get_selected_items()
	return _shown[sel[0]] if not sel.is_empty() and sel[0] < _shown.size() else null


func select_pattern(p: AKDrumPattern) -> void:
	var i := _shown.find(p)
	if i >= 0:
		_list.select(i)
		_list.ensure_current_is_visible()
		_show_detail(p)


func _fill() -> void:
	if not _loaded:
		library.load_all()
		_loaded = true
	var style := String(_style.get_item_metadata(_style.selected)) if _style.selected > 0 else ""
	var source: String = SOURCES[maxi(0, _source.selected)]
	# The style menu counts what the search and source leave.
	var counts := {}
	var open := library.filter(_search.text, "", source)
	for p in open:
		counts[p.style] = int(counts.get(p.style, 0)) + 1
	_style.clear()
	_style.add_item("all styles (%d)" % open.size())
	_style.set_item_metadata(0, "")
	var names := counts.keys()
	names.sort()
	for s: String in names:
		_style.add_item("%s (%d)" % [s if s != "" else "(no style)", counts[s]])
		_style.set_item_metadata(_style.item_count - 1, s)
		if s == style and style != "":
			_style.select(_style.item_count - 1)
	if _style.selected <= 0:
		style = ""
	_shown = library.filter(_search.text, style, source)
	_list.clear()
	for p in _shown:
		var i := _list.add_item(_row_text(p, style == ""))
		_list.set_item_tooltip(i, _tooltip(p))
	_count.text = "%d pattern%s" % [_shown.size(), "" if _shown.size() == 1 else "s"]
	_show_detail(null)


static func _row_text(p: AKDrumPattern, with_style: bool) -> String:
	var bits := []
	if with_style and p.style != "":
		bits.append(p.style)
	if p.beats_per_bar != 4 or p.beat_unit != 4:
		bits.append(p.meter_text())
	if p.bpm > 0.0:
		bits.append("%d" % roundi(p.bpm))
	if p.source == "yours":
		bits.append("yours")
	return p.name + ("  ·  " + ", ".join(bits) if not bits.is_empty() else "")


static func _tooltip(p: AKDrumPattern) -> String:
	return "%s\n%s" % [", ".join(p.pieces()), p.about] if p.about != "" else ", ".join(p.pieces())


func _show_detail(p: AKDrumPattern) -> void:
	_delete.visible = p != null and p.source == "yours"
	if p == null:
		_detail.text = ""
		return
	var lines := ["%s  ·  %s" % [p.name, p.style if p.style != "" else "no style"]]
	var facts := ["%d bar%s" % [p.bars, "" if p.bars == 1 else "s"], "1/%d" % p.division]
	if p.beats_per_bar != 4 or p.beat_unit != 4:
		facts.insert(0, p.meter_text() + (" (%s)" % AKLoop.grouping_text(p.grouping) if not p.grouping.is_empty() else ""))
	if p.bpm > 0.0:
		facts.append("%d bpm" % roundi(p.bpm))
	if p.swing > 0.5:
		facts.append("swing %.2f" % p.swing)
	lines.append(", ".join(facts))
	lines.append(", ".join(p.pieces()))
	if not p.tags.is_empty():
		lines.append(", ".join(p.tags))
	if p.about != "":
		lines.append(p.about)
	_detail.text = "\n".join(lines)


func _build() -> void:
	var row := HBoxContainer.new()
	add_child(row)
	_search = LineEdit.new()
	_search.placeholder_text = "Search patterns"
	_search.clear_button_enabled = true
	_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search.text_changed.connect(func(_t: String) -> void: _fill())
	row.add_child(_search)
	_source = OptionButton.new()
	_source.tooltip_text = "The kit's patterns, yours, or both"
	for l in SOURCE_LABELS:
		_source.add_item(l)
	_source.item_selected.connect(func(_i: int) -> void: _fill())
	row.add_child(_source)
	_style = OptionButton.new()
	_style.tooltip_text = "Style"
	_style.fit_to_longest_item = false
	_style.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style.add_item("all styles")
	_style.set_item_metadata(0, "")
	_style.item_selected.connect(func(_i: int) -> void: _fill())
	add_child(_style)
	_list = ItemList.new()
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.item_selected.connect(func(i: int) -> void:
		_show_detail(_shown[i])
		pattern_selected.emit(_shown[i]))
	_list.item_activated.connect(func(i: int) -> void: pattern_activated.emit(_shown[i]))
	add_child(_list)
	_count = Label.new()
	add_child(_count)
	_detail = Label.new()
	_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail.custom_minimum_size = AKUiScale.px(0, 70)
	add_child(_detail)
	var foot := HFlowContainer.new()
	add_child(foot)
	var tempo := CheckBox.new()
	tempo.text = "Tempo"
	tempo.tooltip_text = "Take the pattern's tempo when it opens"
	tempo.button_pressed = use_tempo
	tempo.toggled.connect(func(on: bool) -> void: use_tempo = on)
	foot.add_child(tempo)
	var save := Button.new()
	save.text = "Save loop as pattern"
	save.tooltip_text = "Keep the open drum loop as one of your patterns (res://audio/patterns/), under the loop's name"
	save.pressed.connect(func() -> void: save_requested.emit())
	foot.add_child(save)
	_delete = Button.new()
	_delete.text = "Delete"
	_delete.tooltip_text = "Delete this pattern of yours"
	_delete.visible = false
	_delete.pressed.connect(func() -> void:
		var p := selected()
		if p:
			delete_requested.emit(p))
	foot.add_child(_delete)
	_problems = Label.new()
	_problems.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_problems.visible = false
	add_child(_problems)
