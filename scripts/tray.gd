class_name Tray
extends Node2D
## The tray along the bottom: one cell per material in data/materials.json (in file
## order), each with its icon and a badge showing how many are left.
## Positions and sizes come from layout.json ("tray", "tray_cells", "badge").
## tray_mode "all" shows everything; "staged" shows groups from materials.json as their
## weather phase starts. wiggle() is the hint nudge. Items with nowhere to go right now
## are faded (still draggable).

@export var weather: Weather
@export var shelter: Shelter  ## to fade items that have nowhere to go right now

var counts := {}  # material id -> how many are left in the tray
var unlocked := {}  # material id -> true once it has appeared in the tray
var staged := false

var _panel: Sprite2D
var _cells := {}  # material id -> {center, icon, badge, label}
var _box := Vector2.ONE


func _ready() -> void:
	z_index = 10
	_panel = Sprite2D.new()
	add_child(_panel)
	Data.place(_panel, "tray")

	var mode := str(Data.settings.get("tray_mode", "all"))
	staged = mode == "staged"
	if mode != "all" and mode != "staged":
		push_warning("Unknown tray_mode \"%s\"; showing everything." % mode)

	var cells: Dictionary = Data.layout.get("tray_cells", {})
	_box = Data.vec2(cells.get("box", [170, 130]))
	var spacing := float(cells.get("spacing", 214))
	var y := float(cells.get("y", 1432))
	var badge_offset := Data.vec2(cells.get("badge_offset", [70, -50]))
	var ids: Array = Data.materials.keys()
	var first_x := Data.layout_pos("tray").x - spacing * (ids.size() - 1) / 2.0

	for i in ids.size():
		var id: String = ids[i]
		counts[id] = int(Data.materials[id].get("count", 1))
		var center := Vector2(first_x + spacing * i, y)
		var icon := Sprite2D.new()
		add_child(icon)
		Data.fit(icon, Data.material_texture(id), _box, center)

		var badge := Sprite2D.new()
		add_child(badge)
		var badge_size := Data.place(badge, "badge", false)
		badge.position = center + badge_offset
		var label := Label.new()
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.size = badge_size
		label.position = badge.position - badge_size / 2.0
		label.add_theme_font_size_override("font_size", int(Data.build.get("badge_font_size", 42)))
		label.add_theme_color_override("font_color", Color.html(str(Data.build.get("badge_font_color", "#3D2C4A"))))
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(label)
		_cells[id] = {"center": center, "icon": icon, "badge": badge, "label": label, "scale": icon.scale}
		unlocked[id] = not staged
	if staged:
		_unlock_groups_up_to(-1, false)  # the "start" group
		if weather:
			weather.phase_changed.connect(_on_phase_changed)
	if shelter:
		shelter.changed.connect(_refresh)
	_refresh()


## True when the player can take this material from the tray right now.
func available(id: String) -> bool:
	return unlocked.get(id, false) and counts.get(id, 0) > 0


## The hint: the item gives a little wiggle and bounce in its cell.
func wiggle(id: String) -> void:
	if not _cells.has(id):
		return
	var icon: Sprite2D = _cells[id].icon
	var base: Vector2 = _cells[id].scale
	var secs := float(Data.build.get("hint_wiggle_seconds", 1.0))
	var deg := deg_to_rad(float(Data.build.get("hint_wiggle_degrees", 14)))
	var grow := 1.0 + float(Data.build.get("hint_wiggle_grow", 0.15))
	var t := create_tween()
	t.tween_property(icon, "scale", base * grow, secs * 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	for k in 4:
		var side := deg * (1.0 - k * 0.2) * (1.0 if k % 2 == 0 else -1.0)
		t.tween_property(icon, "rotation", side, secs * 0.15).set_trans(Tween.TRANS_SINE)
	t.tween_property(icon, "rotation", 0.0, secs * 0.1)
	t.parallel().tween_property(icon, "scale", base, secs * 0.15)


func _on_phase_changed(id: String) -> void:
	var index := weather.phase_index_of(id)
	if index >= 0:
		_unlock_groups_up_to(index, true)


## Unlocks every staged group whose phase is at or before `phase_index` in the weather
## list (so skipping ahead still unlocks earlier groups). -1 = only "start".
func _unlock_groups_up_to(phase_index: int, animate: bool) -> void:
	for group in Data.staged:
		var phase := str(group.get("phase", "start"))
		var at := -1 if phase == "start" else (weather.phase_index_of(phase) if weather else -2)
		if (phase != "start" and at < 0) or at > phase_index:
			continue
		for id in group.get("items", []):
			if _cells.has(id) and not unlocked[id]:
				unlocked[id] = true
				if animate:
					_pop_in(id)
	_refresh()


func _pop_in(id: String) -> void:
	var secs := float(Data.build.get("unlock_pop_seconds", 0.45))
	for key in ["icon", "badge"]:
		var node: Sprite2D = _cells[id][key]
		var full := node.scale
		node.scale = full * 0.1
		create_tween().tween_property(node, "scale", full, secs).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func cell_center(id: String) -> Vector2:
	return _cells[id].center


func icon_box() -> Vector2:
	return _box


## The material whose cell is under `point`, if any are left; otherwise "".
func item_at(point: Vector2) -> String:
	var spacing := float(Data.layout.get("tray_cells", {}).get("spacing", 214))
	var half := Vector2(spacing / 2.0, _box.y / 2.0 + 30)
	for id in _cells:
		var d: Vector2 = (point - _cells[id].center).abs()
		if d.x <= half.x and d.y <= half.y and available(id):
			return id
	return ""


## True when `point` is over the tray panel (dropping there sends an item back).
func contains(point: Vector2) -> bool:
	var tex_size := _panel.texture.get_size()
	var rect := Rect2(_panel.position + _panel.offset * _panel.scale, tex_size * _panel.scale)
	return rect.has_point(point)


## True when some slot could take this material right now (the rope needs a roof, a
## stone needs a wedge spot or a sheet wall's corner, a roof needs both walls...).
func has_place(id: String) -> bool:
	if shelter == null:
		return true
	for slot_id in shelter.slots:
		if shelter.can_take(slot_id, id):
			return true
	return false


func take(id: String) -> bool:
	if counts.get(id, 0) <= 0:
		return false
	counts[id] -= 1
	_refresh()
	return true


func give_back(id: String) -> void:
	counts[id] += 1
	_refresh()


func _refresh() -> void:
	var empty_alpha := float(Data.build.get("tray_empty_alpha", 0.35))
	for id in _cells:
		var n: int = counts[id]
		var shown: bool = unlocked[id]
		_cells[id].icon.visible = shown
		var alpha := 1.0 if n > 0 else empty_alpha
		if n > 0 and not has_place(id):
			alpha = float(Data.build.get("tray_no_place_alpha", 0.55))  # nowhere to put it yet
		_cells[id].icon.modulate.a = alpha
		_cells[id].badge.visible = shown and n > 0
		_cells[id].label.visible = shown and n > 0
		_cells[id].label.text = str(n)
