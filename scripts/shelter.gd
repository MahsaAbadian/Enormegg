class_name Shelter
extends Node
## What sits in each slot around the egg. Slots (positions, kind, capacity) come from
## art/layout.json; what each material can do comes from data/materials.json.
## Bookkeeping only: the Builder draws it, the Climate reads it for the shelter maths.

signal changed

var slots: Dictionary = {}     # slot id -> its layout.json entry
var contents: Dictionary = {}  # slot id -> Array of material ids, bottom first
var wet: Dictionary = {}       # slot id -> Array of 0-1 wetness, same order as contents


func _enter_tree() -> void:
	slots = Data.layout.get("slots", {})
	for slot_id in slots:
		contents[slot_id] = []
		wet[slot_id] = []


func kind(slot_id: String) -> String:
	return str(slots[slot_id].get("kind", slot_id))


func capacity(slot_id: String) -> int:
	return int(slots[slot_id].get("capacity", 1))


func fits(slot_id: String, material_id: String) -> bool:
	var allowed: Array = Data.materials.get(material_id, {}).get("slots", [])
	return allowed.has(kind(slot_id))


func can_take(slot_id: String, material_id: String) -> bool:
	return fits(slot_id, material_id) and contents[slot_id].size() < capacity(slot_id) \
		and supported(slot_id, material_id)


## True when everything in the slot's "rests_on" list is filled (a roof needs both
## walls, the rope needs a roof), or the material "stands_alone" (the umbrella).
## A slot that "holds" another (a stone spot on a wall's corner) is only usable while
## that slot has something in it that needs holding down (a draped sheet, not crates).
func supported(slot_id: String, material_id: String) -> bool:
	var held: String = str(slots[slot_id].get("holds", ""))
	if held != "" and contents.has(held):
		var any_needs := false
		for m in contents[held]:
			any_needs = any_needs or needs_anchor(held, m)
		if not any_needs:
			return false
	if bool(prop(material_id, "stands_alone")):
		return true
	for below in slots[slot_id].get("rests_on", []):
		if contents.has(below) and contents[below].is_empty():
			return false
	return true


## needs_anchor in materials.json is true/false, or a list of the slot kinds where the
## material needs holding down (straw bales stand on their own as a wall, not as a roof).
func needs_anchor(slot_id: String, material_id: String) -> bool:
	var v: Variant = prop(material_id, "needs_anchor")
	if v is Array:
		return (v as Array).has(kind(slot_id))
	return bool(v)


## [slot id, index] of the first placed item that has lost its support, or [] if none.
func first_unsupported() -> Array:
	for slot_id in slots:
		for i in contents[slot_id].size():
			if not supported(slot_id, contents[slot_id][i]):
				return [slot_id, i]
	return []


## Puts a material in a slot and returns its index there (bedding stacks upward).
func add(slot_id: String, material_id: String) -> int:
	contents[slot_id].append(material_id)
	wet[slot_id].append(0.0)
	changed.emit()
	return contents[slot_id].size() - 1


func remove(slot_id: String, index: int) -> String:
	var material_id: String = contents[slot_id].pop_at(index)
	wet[slot_id].pop_at(index)
	changed.emit()
	return material_id


func prop(material_id: String, key: String) -> Variant:
	return Data.materials.get(material_id, {}).get(key, 0)


## True when enough of the anchor points listed in the slot's "anchored_by" are filled.
func is_anchored(slot_id: String) -> bool:
	var entry: Dictionary = slots[slot_id]
	var filled := 0
	for anchor_id in entry.get("anchored_by", []):
		if contents.has(anchor_id) and not contents[anchor_id].is_empty():
			filled += 1
	return filled >= int(entry.get("anchors_needed", 1)) and entry.has("anchored_by")


## True when a strong gust can carry this item off: it needs an anchor, isn't in a
## sheltered slot (bedding), and its slot isn't anchored.
func can_blow(slot_id: String, material_id: String) -> bool:
	if bool(slots[slot_id].get("sheltered", false)) or not needs_anchor(slot_id, material_id):
		return false
	return not is_anchored(slot_id)


## One line per filled slot, for the debug panel.
func summary() -> String:
	var lines := []
	for slot_id in slots:
		if not contents[slot_id].is_empty():
			var names := []
			for i in contents[slot_id].size():
				var n: String = contents[slot_id][i]
				if wet[slot_id][i] > 0.05:
					n += " (wet %d%%)" % roundi(wet[slot_id][i] * 100.0)
				if can_blow(slot_id, contents[slot_id][i]):
					n += " (loose)"
				names.append(n)
			lines.append("%s: %s" % [slot_id, ", ".join(names)])
	return "\n".join(lines) if not lines.is_empty() else "nothing built yet"
