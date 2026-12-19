# SPDX-License-Identifier: Apache-2.0
## The drum pattern library: the kit's own patterns (addons/audio_kit/library/patterns/*.json)
## and the project's (res://audio/patterns/*.json), each an AKDrumPattern.
##
##   var lib := AKDrumPatterns.new()
##   lib.load_all()
##   for p in lib.filter("shuffle", "blues"): ...
##   var loop := lib.find("Four on the floor").to_loop(kit)
##   lib.save(AKDrumPattern.from_loop(my_loop, "My beat"))   # res://audio/patterns/my_beat.json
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

## The project folder holding patterns/ (yours).
var project_dir := "res://audio/"
var patterns: Array[AKDrumPattern] = []
var problems := PackedStringArray()


func load_all() -> void:
	patterns.clear()
	problems.clear()
	_load_dir(FACTORY_DIR, "factory")
	_load_dir(project_dir.path_join(PROJECT_SUBDIR), "yours")


## Styles in use, with how many patterns each has: [[style, n], ...] by name.
func styles() -> Array:
	var c := {}
	for p in patterns:
		c[p.style] = int(c.get(p.style, 0)) + 1
	var names := c.keys()
	names.sort()
	return names.map(func(s: String) -> Array: return [s, c[s]])


## Patterns whose name, style, tags, pieces or note contain every word of `query`, of
## `style` ("" = any) and from `source` ("factory", "yours" or "" for both); by style, name.
func filter(query := "", style := "", source := "") -> Array[AKDrumPattern]:
	var words := query.strip_edges().to_lower().split(" ", false)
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
