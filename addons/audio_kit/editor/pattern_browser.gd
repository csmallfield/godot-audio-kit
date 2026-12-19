# SPDX-License-Identifier: Apache-2.0
## The Loops page's drum pattern browser: the kit's patterns and the project's own, with a
## search, filter menus that count what each choice leaves (style, meter, length, tag), a sort
## and favourites. A click opens a pattern as a new beat on the kit in use; a double-click (or
## Enter) also plays it. **Save loop as pattern** keeps the open drum loop as one of yours.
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
const FACET_LABELS := {style = "Style", meter = "Meter", length = "Length", tag = "Tag"}
const FACET_ALL := {style = "all styles", meter = "any meter", length = "any length", tag = "any tag"}
const SORT_LABELS := ["By style", "A-Z", "Tempo", "Meter", "Length"]

var library := AKDrumPatterns.new()
## Take the pattern's tempo when it opens.
var use_tempo := true

var _search: LineEdit
var _source: OptionButton
var _sort: OptionButton
var _facets := {}
var _favs: CheckBox
var _list: ItemList
var _count: Label
var _detail: Label
var _fav_btn: Button
var _delete: Button
var _problems: Label
var _shown: Array[AKDrumPattern] = []
var _loaded := false
var _filling := false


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
	set_facet("style", style)


## Pick a value in a filter menu: "style", "meter" ("7/8"), "length" ("2 bars") or "tag";
## "" clears it.
func set_facet(facet: String, value: String) -> void:
	var ob: OptionButton = _facets[facet]
	ob.select(0)
	if value != "":
		var found := false
		for i in ob.item_count:
			if String(ob.get_item_metadata(i)) == value:
				ob.select(i)
				found = true
		if not found:
			ob.add_item(value)
			ob.set_item_metadata(ob.item_count - 1, value)
			ob.select(ob.item_count - 1)
	_fill()


## Order the list: "style", "name", "tempo", "meter" or "length".
func set_sort(how: String) -> void:
	_sort.select(maxi(0, AKDrumPatterns.SORTS.find(how)))
	_fill()


## Show only favourites.
func set_favourites_only(on: bool) -> void:
	_favs.set_pressed_no_signal(on)
	_fill()


## Clear the search and every filter.
func clear_filters() -> void:
	_search.text = ""
	_source.select(0)
	_favs.set_pressed_no_signal(false)
	for k: String in _facets:
		(_facets[k] as OptionButton).select(0)
	_fill()


## The filter the controls describe (for AKDrumPatterns.query).
func current_filter() -> Dictionary:
	var f := {query = _search.text, source = SOURCES[maxi(0, _source.selected)], favourites = _favs.button_pressed,
		sort = AKDrumPatterns.SORTS[maxi(0, _sort.selected)]}
	for k: String in _facets:
		var ob: OptionButton = _facets[k]
		f[k] = String(ob.get_item_metadata(ob.selected)) if ob.selected > 0 else ""
	return f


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


## Make the selected pattern a favourite, or not.
func toggle_favourite() -> void:
	var p := selected()
	if p == null:
		return
	library.set_favourite(p, not library.is_favourite(p))
	if _favs.button_pressed:
		_fill()
	else:
		var i := _shown.find(p)
		_list.set_item_text(i, _row_text(p, String(current_filter().style) == "", library.is_favourite(p)))
		_show_detail(p)


func _fill() -> void:
	if _filling:
		return
	_filling = true
	if not _loaded:
		library.load_all()
		_loaded = true
	var keep := selected()
	var f := current_filter()
	var got := library.query(f)
	for k: String in _facets:
		_fill_facet(k, got.counts[k], String(f[k]))
	_shown = got.items
	_list.clear()
	for p in _shown:
		var i := _list.add_item(_row_text(p, String(f.style) == "", library.is_favourite(p)))
		_list.set_item_tooltip(i, _tooltip(p))
	_count.text = "%d pattern%s" % [_shown.size(), "" if _shown.size() == 1 else "s"]
	var at := _shown.find(keep) if keep else -1
	if at >= 0:
		_list.select(at)
	_show_detail(_shown[at] if at >= 0 else null)
	_filling = false


## A filter menu's choices: every value the other filters leave, with how many.
func _fill_facet(facet: String, counts: Dictionary, chosen: String) -> void:
	var ob: OptionButton = _facets[facet]
	ob.clear()
	var total := 0
	var names := counts.keys()
	if facet == "meter":
		names.sort_custom(func(a: String, b: String) -> bool: return _meter_key(a) < _meter_key(b))
	else:
		names.sort_custom(func(a: String, b: String) -> bool: return a.naturalnocasecmp_to(b) < 0)
	for n: String in names:
		total += int(counts[n])
	ob.add_item(FACET_ALL[facet] if facet == "tag" else "%s (%d)" % [FACET_ALL[facet], total])
	ob.set_item_metadata(0, "")
	for n: String in names:
		if n == "":
			continue
		ob.add_item("%s (%d)" % [n, counts[n]])
		ob.set_item_metadata(ob.item_count - 1, n)
		if n == chosen:
			ob.select(ob.item_count - 1)
	if chosen != "" and ob.selected <= 0:
		ob.add_item("%s (0)" % chosen)
		ob.set_item_metadata(ob.item_count - 1, chosen)
		ob.select(ob.item_count - 1)


## "7/8" as [quarter beats, unit], so meters list from short bars to long.
static func _meter_key(m: String) -> Array:
	var parts := m.split("/")
	if parts.size() != 2:
		return [0.0, 0]
	return [parts[0].to_float() * 4.0 / maxf(1.0, parts[1].to_float()), parts[1].to_int()]


static func _row_text(p: AKDrumPattern, with_style: bool, favourite := false) -> String:
	var bits := []
	if with_style and p.style != "":
		bits.append(p.style)
	if p.beats_per_bar != 4 or p.beat_unit != 4:
		bits.append(p.meter_text())
	if p.bpm > 0.0:
		bits.append("%d" % roundi(p.bpm))
	if p.source == "yours":
		bits.append("yours")
	return ("♥ " if favourite else "") + p.name + ("  ·  " + ", ".join(bits) if not bits.is_empty() else "")


static func _tooltip(p: AKDrumPattern) -> String:
	return "%s\n%s" % [", ".join(p.pieces()), p.about] if p.about != "" else ", ".join(p.pieces())


func _show_detail(p: AKDrumPattern) -> void:
	_delete.visible = p != null and p.source == "yours"
	_fav_btn.visible = p != null
	if p == null:
		_detail.text = ""
		return
	_fav_btn.text = "♥ Favourite" if library.is_favourite(p) else "♡ Favourite"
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
	for k: String in AKDrumPatterns.FACETS:
		var ob := OptionButton.new()
		ob.tooltip_text = "%s: each choice shows how many patterns it leaves, given the search and the other menus" % FACET_LABELS[k]
		ob.fit_to_longest_item = false
		ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ob.add_item(FACET_ALL[k])
		ob.set_item_metadata(0, "")
		ob.item_selected.connect(func(_i: int) -> void: _fill())
		add_child(ob)
		_facets[k] = ob
	var opts := HBoxContainer.new()
	add_child(opts)
	_sort = OptionButton.new()
	_sort.tooltip_text = "Order: by style then name, by name, slowest first, shortest bar first, or shortest pattern first"
	for l in SORT_LABELS:
		_sort.add_item(l)
	_sort.item_selected.connect(func(_i: int) -> void: _fill())
	opts.add_child(_sort)
	_favs = CheckBox.new()
	_favs.text = "♥"
	_favs.tooltip_text = "Only your favourites"
	_favs.toggled.connect(func(_on: bool) -> void: _fill())
	opts.add_child(_favs)
	var clear := Button.new()
	clear.text = "Clear"
	clear.tooltip_text = "Clear the search and every filter"
	clear.pressed.connect(clear_filters)
	opts.add_child(clear)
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
	_fav_btn = Button.new()
	_fav_btn.text = "♡ Favourite"
	_fav_btn.tooltip_text = "Mark this pattern as a favourite (kept on this machine, not in the pattern)"
	_fav_btn.visible = false
	_fav_btn.pressed.connect(toggle_favourite)
	foot.add_child(_fav_btn)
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
