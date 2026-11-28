class_name EggState
extends Node
## The egg's three hidden feelings, each 0–100. Code owns them (the debug panel now,
## the weather and shelter later). The player never sees the numbers, only the egg's
## reactions to them.

var warmth := 100.0:
	set(v):
		warmth = clampf(v, 0.0, 100.0)
var dryness := 100.0:
	set(v):
		dryness = clampf(v, 0.0, 100.0)
var steadiness := 100.0:
	set(v):
		steadiness = clampf(v, 0.0, 100.0)

## True while rain is landing on the egg.
var rained_on := false


func _ready() -> void:
	var start: Dictionary = Data.egg.get("start", {})
	warmth = start.get("warmth", 80.0)
	dryness = start.get("dryness", 90.0)
	steadiness = start.get("steadiness", 85.0)
