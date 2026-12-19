# SPDX-License-Identifier: Apache-2.0
## A drum pattern: a beat written by piece name, not by kit row, so it plays on any kit.
##
##   {"name": "Boom bap 1", "style": "hip-hop", "tags": ["boom bap", "swung"],
##    "bpm": 90, "swing": 0.58, "bars": 1, "division": 16,
##    "lanes": {"kick":       "X.....x...x.....",
##              "snare":      "....X.......X...",
##              "closed_hat": "x.x.x.x.x.x.x.x."}}
##
## `lanes` maps a piece name to a step string, one character a grid cell. `division` is the
## cell's note value (16 = 16ths, 32 = 32nds, 12 = triplet 8ths, 24 = triplet 16ths), so a
## bar of 4/4 in 16ths has 16 cells, a bar of 7/8 has 14 and a bar of 5/4 has 20. `meter`
## ("3/4", "5/4", "7/8": 4/4 when absent) and `grouping` ("2+2+3") set the bar:
##
##   {"name": "Seven-eight rock", "meter": "7/8", "grouping": "2+2+3", "division": 16,
##    "lanes": {"kick": "X... .... X.....", "snare": ".... X... ....X."}}
##
## `X` accent (1.0), `x` normal (0.75), `o` soft (0.5), `1`-`9` a velocity in ninths (a ghost
## note is `2` or `3`), `.` a rest; spaces and `|` group. A string shorter than the pattern
## repeats to fill it. `hits` holds anything off the grid or between those velocities:
## [tick, piece, velocity] or [tick, piece, velocity, length], 96 ticks a beat.
##
## Piece names are the kits' own (the General MIDI drum map's): kick, snare, clap, rim,
## closed_hat, open_hat, pedal_hat, tom_low, tom_mid, tom_high, crash, ride, cowbell, shaker,
## tambourine, clave, conga, conga_low, bongo ... A kit without a piece plays it on the
## nearest it has (FALLBACKS: a clap on the snare, a ride on the closed hat) or leaves it out.
##
##   var p := AKDrumPatterns.shared().find("Boom bap 1")
##   var loop := p.to_loop(AKLibrary.kit("boom"))        # an ordinary AKLoop
##   var mine := AKDrumPattern.from_loop(loop)           # and back, to save
@tool
class_name AKDrumPattern
extends RefCounted

const TPB := AKLoop.TICKS_PER_BEAT

## Where a piece plays when the kit hasn't got it, nearest first. After these, a numbered
## piece (kick_2) tries its plain name, and a plain name its numbered ones (snare_2).
const FALLBACKS := {
	kick = ["bass_drum", "bd"],
	snare = ["sd", "clap", "rim"],
	clap = ["snare", "rim"],
	rim = ["rimshot", "stick", "clave", "woodblock", "snare"],
	closed_hat = ["hat", "hihat", "pedal_hat", "shaker"],
	pedal_hat = ["closed_hat", "hat"],
	open_hat = ["closed_hat", "hat", "pedal_hat"],
	ride = ["ride_bell", "closed_hat", "pedal_hat"],
	ride_bell = ["ride", "cowbell", "closed_hat"],
	crash = ["cymbal", "splash", "china", "open_hat"],
	splash = ["crash", "china", "open_hat"],
	china = ["crash", "splash", "open_hat"],
	tom_low = ["tom", "tom_mid", "tom_high", "conga_low"],
	tom_mid = ["tom", "tom_low", "tom_high", "conga"],
	tom_high = ["tom", "tom_mid", "tom_low", "bongo"],
	cowbell = ["agogo", "bell", "clave", "woodblock", "rim"],
	clave = ["woodblock", "rim", "cowbell"],
	woodblock = ["clave", "rim"],
	shaker = ["maracas", "cabasa", "tambourine", "closed_hat"],
	tambourine = ["shaker", "closed_hat"],
	conga = ["conga_high", "bongo", "tom_high", "tom_mid"],
	conga_low = ["conga_2", "conga", "tom_low", "tom_mid"],
	bongo = ["bongo_high", "conga", "tom_high"],
	bongo_low = ["bongo_2", "bongo", "conga", "tom_mid"],
	timbale = ["tom_high", "snare"],
	agogo = ["cowbell", "bell", "clave"],
	triangle = ["bell", "ride_bell", "closed_hat"],
	guiro = ["shaker", "cabasa"],
}
## The order pieces are listed in (a pattern's lanes, a kit made for one).
const ORDER := ["kick", "snare", "clap", "rim", "closed_hat", "open_hat", "pedal_hat", "tom_low", "tom_mid", "tom_high",
	"crash", "ride", "ride_bell", "cowbell", "shaker", "tambourine", "clave", "conga", "conga_low", "bongo", "bongo_low"]

var name := ""
## The family it belongs to (house, hip-hop, breakbeat, fill ...): the browser's menu.
var style := ""
var tags := PackedStringArray()
## A tempo it sits well at (0 = any).
var bpm := 0.0
var swing := 0.5
var bars := 1
## The meter: beats_per_bar beats of beat_unit (4 or 8), grouped as `grouping`.
var beats_per_bar := 4
var beat_unit := 4
var grouping := PackedInt32Array()
var division := 16
## Piece name -> step string.
var lanes := {}
## [tick, piece, velocity(, length ticks)] for what the lanes can't say.
var hits: Array = []
## A line about it (what it's for, how to use it).
var about := ""
## "factory" or "yours", and the file it came from (set by AKDrumPatterns).
var source := ""
var path := ""


static func from_dict(d: Dictionary) -> AKDrumPattern:
	var p := AKDrumPattern.new()
	p.name = String(d.get("name", ""))
	p.style = String(d.get("style", ""))
	p.tags = PackedStringArray(d.get("tags", []))
	p.bpm = float(d.get("bpm", 0.0))
	p.swing = clampf(float(d.get("swing", 0.5)), 0.5, 0.8)
	p.bars = maxi(1, int(d.get("bars", 1)))
	p.beats_per_bar = maxi(1, int(d.get("beats_per_bar", 4)))
	var meter := String(d.get("meter", "")).split("/")
	if meter.size() == 2 and meter[0].strip_edges().is_valid_int():
		p.beats_per_bar = maxi(1, meter[0].strip_edges().to_int())
		p.beat_unit = 8 if meter[1].strip_edges() == "8" else 4
	var g: Variant = d.get("grouping", "")
	p.grouping = PackedInt32Array(g) if g is Array else AKLoop.parse_grouping(String(g))
	p.division = int(d.get("division", 16))
	var l: Variant = d.get("lanes", {})
	if l is Dictionary:
		for k: Variant in l:
			p.lanes[String(k)] = String(l[k])
	var h: Variant = d.get("hits", [])
	if h is Array:
		p.hits = (h as Array).duplicate(true)
	p.about = String(d.get("about", ""))
	return p


func to_dict() -> Dictionary:
	var d := {name = name, style = style}
	if not tags.is_empty():
		d["tags"] = Array(tags)
	if bpm > 0.0:
		d["bpm"] = bpm
	if swing != 0.5:
		d["swing"] = swing
	d["bars"] = bars
	if beats_per_bar != 4 or beat_unit != 4:
		d["meter"] = meter_text()
	if not grouping.is_empty():
		d["grouping"] = AKLoop.grouping_text(grouping)
	d["division"] = division
	if not lanes.is_empty():
		d["lanes"] = lanes.duplicate()
	if not hits.is_empty():
		d["hits"] = hits.duplicate(true)
	if about != "":
		d["about"] = about
	return d


func length_ticks() -> int:
	return bars * bar_ticks()


func bar_ticks() -> int:
	return maxi(1, beats_per_bar) * TPB * 4 / (8 if beat_unit == 8 else 4)


## Quarter-note beats in a bar (3.5 for 7/8).
func bar_beats() -> float:
	return float(bar_ticks()) / TPB


func meter_text() -> String:
	return "%d/%d" % [beats_per_bar, 8 if beat_unit == 8 else 4]


func cell_ticks() -> int:
	return maxi(1, 4 * TPB / maxi(1, division))


## Grid cells in the whole pattern.
func cells() -> int:
	return length_ticks() / cell_ticks()


## The pieces it plays, in ORDER (others after, by name).
func pieces() -> PackedStringArray:
	var seen := {}
	for k: String in lanes:
		seen[k] = true
	for h: Array in hits:
		if h.size() >= 3:
			seen[String(h[1])] = true
	var names := seen.keys()
	names.sort_custom(func(a: String, b: String) -> bool:
		var ia := ORDER.find(a)
		var ib := ORDER.find(b)
		if (ia < 0) != (ib < 0):
			return ia >= 0
		return ia < ib if ia >= 0 else a < b)
	return PackedStringArray(names)


## Every hit by piece name: [start tick, length ticks, piece, velocity], in time order.
func named_notes() -> Array:
	var out := []
	var cell := cell_ticks()
	for piece: String in lanes:
		var steps := AKNotes.parse_steps(String(lanes[piece]))
		if steps.is_empty():
			continue
		for i in cells():
			var s: Dictionary = steps[i % steps.size()]
			if float(s.vel) > 0.0:
				out.append([i * cell, cell, piece, float(s.vel)])
	for h: Array in hits:
		if h.size() >= 3:
			out.append([int(h[0]), int(h[3]) if h.size() > 3 else cell, String(h[1]), clampf(float(h[2]), 0.0, 1.0)])
	out.sort_custom(func(a: Array, b: Array) -> bool:
		return a[0] < b[0] or (a[0] == b[0] and String(a[2]) < String(b[2])))
	return out


## What's wrong with it ([] = nothing): for the library's test and the browser.
func problems() -> PackedStringArray:
	var out := PackedStringArray()
	if name.strip_edges() == "":
		out.append("no name")
	if not division in AKLoop.DIVISIONS:
		out.append("division %d isn't one of %s" % [division, AKLoop.DIVISIONS])
	elif bar_ticks() % cell_ticks() != 0:
		out.append("division %d doesn't divide a bar of %s" % [division, meter_text()])
	if not grouping.is_empty() and AKLoop.meter_groups(beats_per_bar, beat_unit, grouping) != grouping:
		out.append("grouping %s doesn't add up to %d" % [AKLoop.grouping_text(grouping), beats_per_bar])
	var total := maxi(1, cells())
	for piece: String in lanes:
		var n := 0
		for ch in String(lanes[piece]):
			if ch in [" ", "|", "\t", "\n"]:
				continue
			n += 1
			if not (ch in ["X", "x", "o", "."] or (ch.is_valid_int() and ch != "0")):
				out.append("%s: '%s' isn't a step" % [piece, ch])
		if n == 0 or total % n != 0:
			out.append("%s: %d steps don't fill %d" % [piece, n, total])
	for h: Array in hits:
		if h.size() < 3 or int(h[0]) < 0 or int(h[0]) >= length_ticks():
			out.append("hit %s is outside the pattern" % [h])
	if lanes.is_empty() and hits.is_empty():
		out.append("no notes")
	return out


# ------------------------------------------------------------------ onto a kit

## The row of `kit` that plays `piece`: its own, else the nearest by FALLBACKS, else -1.
## "#3" (a row with no usable name) is row 3 when the kit has one.
static func row_for(kit: AKKit, piece: String) -> int:
	if kit == null or kit.piece_count() == 0:
		return -1
	if piece.begins_with("#"):
		var r := piece.substr(1).to_int()
		return r if r < kit.piece_count() else -1
	var i := kit.find_piece(piece)
	if i >= 0:
		return i
	for alt: String in FALLBACKS.get(piece, []):
		i = kit.find_piece(alt)
		if i >= 0:
			return i
	var cut := piece.rfind("_")
	if cut > 0 and piece.substr(cut + 1).is_valid_int():
		return row_for(kit, piece.substr(0, cut))
	for n in range(2, 5):
		i = kit.find_piece("%s_%d" % [piece, n])
		if i >= 0:
			return i
	return -1


## Named notes ([start, length, piece, velocity]) as a kit's rows: {notes, missing}. `notes`
## are a loop's ([start, length, row, velocity]); where two land on one row at one tick (a
## clap and a snare on a kit with no clap) the louder stays. `missing` lists the pieces the
## kit can't play at all.
static func place(named: Array, kit: AKKit) -> Dictionary:
	var rows := {}
	var missing := PackedStringArray()
	var at := {}
	var out := []
	for n: Array in named:
		var piece := String(n[2])
		if not rows.has(piece):
			rows[piece] = row_for(kit, piece)
			if int(rows[piece]) < 0:
				missing.append(piece)
		var row: int = rows[piece]
		if row < 0:
			continue
		var key := Vector2i(int(n[0]), row)
		if at.has(key):
			var old: Array = out[at[key]]
			if float(n[3]) > float(old[3]):
				old[3] = float(n[3])
			continue
		at[key] = out.size()
		out.append([int(n[0]), int(n[1]), row, float(n[3])])
	return {notes = out, missing = missing}


## A percussive loop's notes by piece name, to carry them to another kit. A row whose name
## is another row's too (or out of the kit) is written "#row".
static func loop_named_notes(loop: AKLoop) -> Array:
	var kit := loop.instrument as AKKit
	var out := []
	for n: Array in loop.notes:
		var row := int(n[2])
		var piece := "#%d" % row
		if kit and row >= 0 and row < kit.piece_count() and kit.find_piece(kit.piece_name(row)) == row:
			piece = kit.piece_name(row)
		out.append([int(n[0]), int(n[1]), piece, float(n[3])])
	return out


## This pattern as a loop on `kit` (default: the punch kit).
func to_loop(kit: AKKit = null) -> AKLoop:
	var l := AKLoop.new()
	l.kind = "percussive"
	l.instrument = kit if kit else AKLibrary.kit("punch")
	l.bars = bars
	l.beats_per_bar = beats_per_bar
	l.beat_unit = beat_unit
	l.grouping = grouping
	l.division = division
	l.swing = swing
	l.category = "beat"
	l.resource_name = file_name()
	l.notes = place(named_notes(), l.instrument).notes
	return l


## The pieces `kit` can't play at all.
func missing(kit: AKKit) -> PackedStringArray:
	return place(named_notes(), kit).missing


## A pattern of a percussive loop: each piece as a step string when its notes sit on the
## loop's grid at step velocities, else as `hits` with every tick and velocity as written.
static func from_loop(loop: AKLoop, pattern_name := "") -> AKDrumPattern:
	return from_named(loop_named_notes(loop), pattern_name if pattern_name != "" else String(loop.resource_name),
		loop.bars, loop.beats_per_bar, loop.division, loop.swing, loop.beat_unit, loop.grouping)


## A pattern of named notes ([start, length, piece, velocity]), as from_loop writes them.
static func from_named(named: Array, pattern_name: String, p_bars := 1, p_beats_per_bar := 4, p_division := 16, p_swing := 0.5,
		p_beat_unit := 4, p_grouping := PackedInt32Array()) -> AKDrumPattern:
	var p := AKDrumPattern.new()
	p.name = pattern_name
	p.bars = p_bars
	p.beats_per_bar = p_beats_per_bar
	p.beat_unit = 8 if p_beat_unit == 8 else 4
	p.grouping = p_grouping
	p.division = p_division
	p.swing = p_swing
	var cell := p.cell_ticks()
	var total := p.cells()
	var per_bar := p.bar_ticks() / cell
	var by := {}
	for n: Array in named:
		if int(n[0]) < 0 or int(n[0]) >= p.length_ticks():
			continue
		if not by.has(n[2]):
			by[n[2]] = []
		by[n[2]].append(n)
	for piece: String in by:
		var chars := []
		chars.resize(total)
		chars.fill(".")
		var ok := p.bar_ticks() % cell == 0
		for n: Array in by[piece]:
			var ch := _step_char(float(n[3]))
			var i := int(n[0]) / cell
			if not ok or int(n[0]) % cell != 0 or int(n[1]) != cell or ch == "" or chars[i] != ".":
				ok = false
				break
			chars[i] = ch
		if ok:
			var s := ""
			for i in total:
				if i > 0 and i % per_bar == 0:
					s += "|"
				s += String(chars[i])
			p.lanes[piece] = s
		else:
			for n: Array in by[piece]:
				p.hits.append([int(n[0]), piece, snappedf(float(n[3]), 0.001)] + ([int(n[1])] if int(n[1]) != cell else []))
	return p


## The step character for a velocity, or "" when no step says it (within 0.005).
static func _step_char(v: float) -> String:
	for pair: Array in [["X", 1.0], ["x", 0.75], ["o", 0.5]]:
		if absf(v - float(pair[1])) < 0.005:
			return pair[0]
	var d := roundi(v * 9.0)
	if d >= 1 and d <= 9 and absf(v - d / 9.0) < 0.005:
		return str(d)
	return ""


## The name as a file or resource name: lower case, words joined by "_".
func file_name() -> String:
	var s := ""
	for ch in name.to_lower():
		s += ch if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") else "_"
	while s.contains("__"):
		s = s.replace("__", "_")
	s = s.trim_prefix("_").trim_suffix("_")
	return s if s != "" else "pattern"


## Words the browser's search matches.
func haystack() -> String:
	return (" ".join([name, style, " ".join(tags), " ".join(pieces()), about, source])).to_lower()
