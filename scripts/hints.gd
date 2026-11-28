class_name Hints
extends Node
## The hint: after "hint_after_seconds" (data/build.json) with no action, the most
## helpful tray item wiggles, and again every "hint_repeat_seconds" while still idle.
## "Most helpful" looks at where the egg is heading (the Climate's targets), takes the
## worst shortfall, and picks the tray item that fixes its cause:
##   too wet      -> a better roof, if rain is leaking in (or a wall first, if that
##                   roof needs walls to rest on)
##   too wobbly   -> a wall for the windward side, else a stone at the egg's foot, else bedding
##   too cold     -> a wall if wind gets in, else the lantern, else the warmest bedding
##   nothing short, but loose things in the wind -> what holds them ("anchored_by"):
##                   the rope for a loose roof, a stone for a loose wall
## Too hot is fixed by taking things away, so no tray item wiggles for it. (There is
## no "too dry" or "too still": dry and calm are never bad.)

signal hinted(id: String)

@export var climate: Climate
@export var shelter: Shelter
@export var tray: Tray
@export var weather: Weather
@export var builder: Builder

var idle := 0.0   ## seconds since the player last picked something up
var last_hint := ""

var _next_at := 0.0


func _ready() -> void:
	builder.acted.connect(func() -> void:
		idle = 0.0
		_next_at = _first_delay())
	_next_at = _first_delay()


func _process(delta: float) -> void:
	idle += delta
	if idle < _next_at:
		return
	_next_at = idle + float(Data.build.get("hint_repeat_seconds", 10))
	var id := most_helpful()
	last_hint = id
	if id != "":
		tray.wiggle(id)
		hinted.emit(id)


func seconds_to_next() -> float:
	return maxf(0.0, _next_at - idle)


func most_helpful() -> String:
	var ideal: Dictionary = Data.egg.ideal
	var shortfalls := []
	for key in ["warmth", "dryness", "steadiness"]:
		var low := float(ideal[key][0]) - float(climate.targets[key])
		if low > 0.0:
			shortfalls.append([low, key])
	shortfalls.sort_custom(func(a, b) -> bool: return a[0] > b[0])
	for s in shortfalls:
		var id := _fix_for(s[1])
		if id != "":
			return id
	if weather.wind_now > 0.5:
		return _holder_for_loose()
	return ""


func _fix_for(problem: String) -> String:
	match problem:
		"dryness":
			if climate.leak > 0.0:
				return _better_roof()
		"steadiness":
			if climate.wind_inside > 0.0:
				var wall := _windward_wall()
				if wall != "":
					return wall
			var wedge := _best_for(["wedge"], "heavy")
			if wedge != "":
				return wedge
			return _best_for(["bedding"], "warmth")
		"warmth":
			if climate.wind_inside > 0.0:
				var wall := _windward_wall()
				if wall != "":
					return wall
			if _room_for("lantern") and tray.available("lantern"):
				return "lantern"
			return _best_for(["bedding"], "warmth")
	return ""


## The most waterproof roof item, if it beats what's on the roof now. If that one needs
## walls that aren't up yet, a wall comes first (or the best roof that can go up now).
func _better_roof() -> String:
	var current := 0.0
	for m in shelter.contents.get("roof", []):
		current = maxf(current, float(shelter.prop(m, "waterproof")))
	var best := ""
	var best_v := current
	for id in Data.materials:
		if tray.available(id) and Data.materials[id].get("slots", []).has("roof"):
			var v := float(shelter.prop(id, "waterproof"))
			if v > best_v:
				best_v = v
				best = id
	if best == "" or shelter.supported("roof", best):
		return best
	var wall := _best_for(["wall"], "wind_block", best)
	if wall != "":
		return wall
	var standing := ""
	var standing_v := current
	for id in Data.materials:
		if tray.available(id) and Data.materials[id].get("slots", []).has("roof") and shelter.supported("roof", id):
			var v := float(shelter.prop(id, "waterproof"))
			if v > standing_v:
				standing_v = v
				standing = id
	return standing


## The best wind blocker for the left wall (the wind comes from the left), if it's empty.
func _windward_wall() -> String:
	if not shelter.contents.get("left_wall", []).is_empty():
		return ""
	return _best_for(["wall"], "wind_block")


## The available tray item with the highest `prop` that fits a slot of one of `kinds`
## which still has room.
func _best_for(kinds: Array, prop: String, except := "") -> String:
	var best := ""
	var best_v := -1.0
	for id in Data.materials:
		if not tray.available(id) or id == except:
			continue
		var fits := false
		for slot_id in shelter.slots:
			if kinds.has(shelter.kind(slot_id)) and shelter.can_take(slot_id, id):
				fits = true
		if not fits:
			continue
		var v := float(shelter.prop(id, prop))
		if v > best_v:
			best_v = v
			best = id
	return best


func _room_for(kind: String) -> bool:
	for slot_id in shelter.slots:
		if shelter.kind(slot_id) == kind and shelter.contents[slot_id].size() < shelter.capacity(slot_id):
			return true
	return false


## For the first loose item, the heaviest tray item that fits one of the slots that
## would hold it (its "anchored_by"), or "" if nothing is loose or nothing fits.
func _holder_for_loose() -> String:
	for slot_id in shelter.slots:
		for m in shelter.contents[slot_id]:
			if not shelter.can_blow(slot_id, m):
				continue
			var best := ""
			var best_v := -1.0
			for id in Data.materials:
				if not tray.available(id):
					continue
				for holder in shelter.slots[slot_id].get("anchored_by", []):
					if shelter.can_take(holder, id) and float(shelter.prop(id, "heavy")) > best_v:
						best_v = float(shelter.prop(id, "heavy"))
						best = id
			if best != "":
				return best
	return ""


func _first_delay() -> float:
	return float(Data.build.get("hint_after_seconds", 30))
