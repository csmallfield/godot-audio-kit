# SPDX-License-Identifier: Apache-2.0
## The drum pattern library: the kit's own patterns (addons/audio_kit/library/patterns/*.json)
## and the project's (res://audio/patterns/*.json), each an AKDrumPattern.
##
##   var lib := AKDrumPatterns.new()
##   lib.load_all()
##   for p in lib.filter("shuffle", "blues"): ...
##   var loop := lib.find("Four on the floor").to_loop(kit)
##   lib.save(AKDrumPattern.from_loop(my_loop, "My beat"))   # res://audio/patterns/my_beat.json
##   var got := lib.query({style = "jazz", meter = "5/4", sort = "tempo"})   # {items, counts}
##
## Favourites are kept in a user file (the editor's data folder), never in a pattern.
##
## A file holds one pattern, or many: {"style": "house", "patterns": [{...}, {...}]}, where
## the file's "style", "bpm", "swing", "division" and "tags" are what its patterns start from.
@tool
class_name AKDrumPatterns
extends RefCounted

const FACTORY_DIR := "res://addons/audio_kit/library/patterns/"
const PROJECT_SUBDIR := "patterns/"
const VERSION := 1
## Keys a file can set for all its patterns.
const SHARED := ["style", "bpm", "swing", "division", "bars", "beats_per_bar", "meter", "grouping"]

## What query() filters by, each a menu in the browser.
const FACETS := ["style", "meter", "length", "tag"]
const SORTS := ["style", "name", "tempo", "meter", "length"]
const USER_VERSION := 1

## The project folder holding patterns/ (yours).
var project_dir := "res://audio/"
## Where favourites are kept; empty means the editor's data folder (or user://).
var user_path := ""
var _favourites := {}
var patterns: Array[AKDrumPattern] = []
var problems := PackedStringArray()


func load_all() -> void:
	patterns.clear()
	problems.clear()
	_load_dir(FACTORY_DIR, "factory")
	_load_dir(project_dir.path_join(PROJECT_SUBDIR), "yours")
	load_user()


## Styles in use, with how many patterns each has: [[style, n], ...] by name.
func styles() -> Array:
	var c := {}
	for p in patterns:
		c[p.style] = int(c.get(p.style, 0)) + 1
	var names := c.keys()
	names.sort()
	return names.map(func(s: String) -> Array: return [s, c[s]])


## Patterns whose name, style, tags, pieces or note contain every word of `text`, of
## `style` ("" = any) and from `source` ("factory", "yours" or "" for both); by style, name.
func filter(text := "", style := "", source := "") -> Array[AKDrumPattern]:
	var words := text.strip_edges().to_lower().split(" ", false)
	var out: Array[AKDrumPattern] = []
	for p in patterns:
		if style != "" and p.style != style:
			continue
		if source != "" and p.source != source:
			continue
		var hay := p.haystack()
		var ok := true
		for w in words:
			if not hay.contains(w):
				ok = false
				break
		if ok:
			out.append(p)
	return out


## Patterns matching a filter, with what each menu's choices would leave given the others:
## {items, counts: {facet: {value: n}}}. Keys (all optional): query (words in the name, style,
## tags, pieces and note), source ("factory" or "yours"), favourites, style, meter ("7/8"),
## length ("1 bar", "2 bars"), tag, and sort: "style" (then name), "name", "tempo", "meter"
## or "length".
func query(f: Dictionary) -> Dictionary:
	var words := String(f.get("query", "")).strip_edges().to_lower().split(" ", false)
	var source := String(f.get("source", ""))
	var favs := bool(f.get("favourites", false))
	var want := {}
	for k: String in FACETS:
		if String(f.get(k, "")) != "":
			want[k] = String(f[k])
	var counts := {}
	for k: String in FACETS:
		counts[k] = {}
	var items: Array[AKDrumPattern] = []
	for p in patterns:
		if source != "" and p.source != source:
			continue
		if favs and not is_favourite(p):
			continue
		var hay := p.haystack()
		var ok := true
		for w in words:
			if not hay.contains(w):
				ok = false
				break
		if not ok:
			continue
		var failed := ""
		var fails := 0
		for k: String in want:
			if not facet_values(p, k).has(want[k]):
				fails += 1
				failed = k
		if fails == 0:
			items.append(p)
			for k: String in FACETS:
				for v: String in facet_values(p, k):
					counts[k][v] = int(counts[k].get(v, 0)) + 1
		elif fails == 1:
			for v: String in facet_values(p, failed):
				counts[failed][v] = int(counts[failed].get(v, 0)) + 1
	_sort_by(items, String(f.get("sort", "style")))
	return {items = items, counts = counts}


## A pattern's values for a facet: its style, its meter ("4/4"), its length ("2 bars"), its tags.
static func facet_values(p: AKDrumPattern, facet: String) -> Array:
	match facet:
		"style":
			return [p.style]
		"meter":
			return [p.meter_text()]
		"length":
			return ["%d bar%s" % [p.bars, "" if p.bars == 1 else "s"]]
		"tag":
			return Array(p.tags)
	return []


static func _sort_by(items: Array[AKDrumPattern], how: String) -> void:
	var by_name := func(a: AKDrumPattern, b: AKDrumPattern) -> bool: return a.name.naturalnocasecmp_to(b.name) < 0
	match how:
		"name":
			items.sort_custom(by_name)
		"tempo":
			items.sort_custom(func(a: AKDrumPattern, b: AKDrumPattern) -> bool:
				return a.bpm < b.bpm if a.bpm != b.bpm else by_name.call(a, b))
		"meter":
			items.sort_custom(func(a: AKDrumPattern, b: AKDrumPattern) -> bool:
				var ka := [a.bar_ticks(), a.beat_unit]
				var kb := [b.bar_ticks(), b.beat_unit]
				return ka < kb if ka != kb else by_name.call(a, b))
		"length":
			items.sort_custom(func(a: AKDrumPattern, b: AKDrumPattern) -> bool:
				return a.length_ticks() < b.length_ticks() if a.length_ticks() != b.length_ticks() else by_name.call(a, b))
		_:
			items.sort_custom(func(a: AKDrumPattern, b: AKDrumPattern) -> bool:
				return a.style < b.style if a.style != b.style else by_name.call(a, b))


# ------------------------------------------------------------------ favourites

func is_favourite(p: AKDrumPattern) -> bool:
	return p != null and _favourites.has(_id(p))


func set_favourite(p: AKDrumPattern, on: bool) -> void:
	if p == null:
		return
	if on:
		_favourites[_id(p)] = true
	else:
		_favourites.erase(_id(p))
	save_user()


## What a pattern is known by in the user file: whose it is and its name.
static func _id(p: AKDrumPattern) -> String:
	return "%s:%s" % [p.source, p.name]


func user_file() -> String:
	if user_path != "":
		return user_path
	if Engine.is_editor_hint() and Engine.has_singleton(&"EditorInterface"):
		var paths: Object = Engine.get_singleton(&"EditorInterface").call(&"get_editor_paths")
		if paths:
			return String(paths.call(&"get_data_dir")).path_join("audio_kit/drum_patterns_user.json")
	return "user://audio_kit/drum_patterns_user.json"


func load_user() -> void:
	_favourites = {}
	var path := user_file()
	if not FileAccess.file_exists(path):
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if data is Dictionary and (data as Dictionary).get("favourites") is Array:
		for id: Variant in data.favourites:
			_favourites[String(id)] = true
	else:
		problems.append("Couldn't read %s" % path)


func save_user() -> bool:
	var path := user_file()
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	var ids := _favourites.keys()
	ids.sort()
	f.store_string(JSON.stringify({version = USER_VERSION, favourites = ids}, " "))
	f.close()
	return true


## The pattern called `pattern_name` (yours before the kit's), or null.
func find(pattern_name: String) -> AKDrumPattern:
	var got: AKDrumPattern = null
	for p in patterns:
		if p.name == pattern_name and (got == null or p.source == "yours"):
			got = p
	return got


## Save a pattern to the project (patterns/<name>.json), replacing one of that file name.
## Returns the path ("" on failure).
func save(p: AKDrumPattern) -> String:
	var dir := project_dir.path_join(PROJECT_SUBDIR)
	DirAccess.make_dir_recursive_absolute(dir)
	var out := dir.path_join(p.file_name() + ".json")
	var f := FileAccess.open(out, FileAccess.WRITE)
	if f == null:
		return ""
	var d := p.to_dict()
	d["version"] = VERSION
	f.store_string(JSON.stringify(d, "  ", false) + "\n")
	f.close()
	for i in range(patterns.size() - 1, -1, -1):
		if patterns[i].path == out:
			patterns.remove_at(i)
	p.source = "yours"
	p.path = out
	patterns.append(p)
	_sort()
	return out


## Delete one of your patterns (the kit's stay).
func remove(p: AKDrumPattern) -> bool:
	if p == null or p.source != "yours" or p.path == "":
		return false
	if DirAccess.remove_absolute(ProjectSettings.globalize_path(p.path) if p.path.begins_with("res://") or p.path.begins_with("user://") else p.path) != OK:
		return false
	patterns.erase(p)
	return true


## The patterns in one file's text.
static func parse(text: String, source := "", path := "") -> Array[AKDrumPattern]:
	var out: Array[AKDrumPattern] = []
	var data: Variant = JSON.parse_string(text)
	if not data is Dictionary:
		return out
	var list: Array = data.get("patterns", [data]) if data.get("patterns") is Array else [data]
	for item: Variant in list:
		if not item is Dictionary:
			continue
		var d: Dictionary = (item as Dictionary).duplicate()
		if item != data:
			for k: String in SHARED:
				if not d.has(k) and (data as Dictionary).has(k):
					d[k] = data[k]
			d["tags"] = Array(data.get("tags", [])) + Array(d.get("tags", []))
		var p := AKDrumPattern.from_dict(d)
		p.source = source
		p.path = path
		out.append(p)
	return out


func _load_dir(dir: String, source: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	var files := Array(DirAccess.get_files_at(dir))
	files.sort()
	for f: String in files:
		if f.get_extension().to_lower() != "json":
			continue
		var path := dir.path_join(f)
		var got := parse(FileAccess.get_file_as_string(path), source, path)
		if got.is_empty():
			problems.append("Couldn't read %s" % path)
		for p in got:
			var bad := p.problems()
			if bad.is_empty():
				patterns.append(p)
			else:
				problems.append("%s, %s: %s" % [f, p.name, ", ".join(bad)])
	_sort()


func _sort() -> void:
	patterns.sort_custom(func(a: AKDrumPattern, b: AKDrumPattern) -> bool:
		if a.style != b.style:
			return a.style < b.style
		return a.name.naturalnocasecmp_to(b.name) < 0)
