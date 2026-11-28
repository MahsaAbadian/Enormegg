class_name Builder
extends Node2D
## Drag and drop. Press on a tray item (or on something already built) to pick it up.
## While dragging, every slot it fits glows softly and the nearest one glows brightly.
## Let go near that slot and it snaps in; let go anywhere else and it goes back to the
## tray. Uses mouse events, which iPad touches also send (emulate_mouse_from_touch).
## Also shows the weather on built things: wet items darken, loose items wobble in the
## wind, and blown-away items tumble off and go back to the tray.
## Things rest on each other ("rests_on" in layout.json): when a wall goes, the roof
## slides off, and when the roof goes, the rope comes with it.

signal acted                              ## the player picked something up
signal placed(slot_id: String, id: String)
signal returned(id: String)                ## the player let go and it went back to the tray
signal blown(slot_id: String, id: String)  ## a gust took it
signal fell(slot_id: String, id: String)   ## what held it up was taken away

@export var shelter: Shelter
@export var tray: Tray
@export var weather: Weather

var _placed := {}  # slot id -> Array of Sprite2D, same order as shelter.contents
var _glows := {}   # slot id -> NinePatchRect

var _drag_id := ""          # material being dragged, "" when nothing is
var _drag: Sprite2D = null
var _grab_offset := Vector2.ZERO  # from the finger to the piece's centre
var _target := ""           # slot it will snap into if let go now
var _time := 0.0


func _ready() -> void:
	var glow_cfg: Dictionary = Data.layout.get("slot_glow", {})
	var margin := int(glow_cfg.get("patch_margin", 44))
	for slot_id in shelter.slots:
		_placed[slot_id] = []
		var glow := NinePatchRect.new()
		glow.texture = Data.texture("slot_glow")
		glow.patch_margin_left = margin
		glow.patch_margin_right = margin
		glow.patch_margin_top = margin
		glow.patch_margin_bottom = margin
		glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		glow.z_index = 6
		glow.visible = false
		add_child(glow)
		_glows[slot_id] = glow


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var point := _to_world(event.position)
		if event.pressed and _drag_id == "":
			if _pick(point):
				get_viewport().set_input_as_handled()
		elif not event.pressed and _drag_id != "":
			_drop()
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _drag_id != "":
		_move(_to_world(event.position))


func _process(delta: float) -> void:
	_time += delta
	_show_weather_on_items()
	if _drag_id == "":
		return
	var color := Color.html(str(Data.build.get("highlight_color", "#FFF3B0")))
	var pulse := 1.0 - float(Data.build.get("highlight_pulse_amount", 0.2)) * (
		0.5 + 0.5 * sin(_time * TAU * float(Data.build.get("highlight_pulse_speed", 1.6))))
	for slot_id in _glows:
		var glow: NinePatchRect = _glows[slot_id]
		if not glow.visible:
			continue
		var a := float(Data.build.get("highlight_alpha_others", 0.3))
		if slot_id == _target:
			a = float(Data.build.get("highlight_alpha_nearest", 0.95)) * pulse
		glow.modulate = Color(color, a)


func _show_weather_on_items() -> void:
	var wet_tint := Color.html(str(Data.build.get("wet_tint", "#8C9CC4")))
	var c: Dictionary = weather.shelter_cfg() if weather else {}
	var wind := weather.wind_now if weather else 0.0
	for slot_id in _placed:
		var list: Array = _placed[slot_id]
		for i in list.size():
			var sprite: Sprite2D = list[i]
			var w: float = shelter.wet[slot_id][i] if i < shelter.wet[slot_id].size() else 0.0
			sprite.modulate = Color.WHITE.lerp(wet_tint, w * 0.6)
			if shelter.can_blow(slot_id, shelter.contents[slot_id][i]) and wind > 0.0:
				var wobble := float(c.get("wobble_degrees", 4)) * minf(wind, 4.0) / 3.0
				sprite.rotation = deg_to_rad(wobble * sin(_time * TAU * float(c.get("wobble_speed", 2.2)) + i * 1.7))
			else:
				sprite.rotation = 0.0


## A strong gust takes this item: it tumbles off to the right (the wind comes from the
## left), then flies back to its tray cell.
## The egg is hatching: everything built lifts off and fades away (one after another),
## the slots empty and building stops, so only the egg is left on stage.
func sweep_away() -> void:
	set_process_unhandled_input(false)
	for g in _glows.values():
		(g as Control).visible = false
	var k := 0
	for slot_id in _placed:
		for sprite in _placed[slot_id]:
			var sp: Sprite2D = sprite
			var t := create_tween().set_parallel()
			var d := 0.08 * k
			t.tween_property(sp, "position:y", sp.position.y - 120.0, 0.6).set_delay(d).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
			t.tween_property(sp, "scale", sp.scale * 0.6, 0.6).set_delay(d)
			t.tween_property(sp, "modulate:a", 0.0, 0.45).set_delay(d + 0.15)
			t.chain().tween_callback(sp.queue_free)
			k += 1
		_placed[slot_id] = []
		while not shelter.contents[slot_id].is_empty():
			shelter.remove(slot_id, shelter.contents[slot_id].size() - 1)


func blow_away(slot_id: String, index: int) -> void:
	var center := _drop_rect(slot_id, index).get_center()
	var sprite: Sprite2D = _placed[slot_id].pop_at(index)
	var id := shelter.remove(slot_id, index)
	blown.emit(slot_id, id)
	_restack(slot_id)
	_to_icon(sprite, id, center)
	_drop_unsupported()
	if _drag_id != "":
		_show_glows()
	var secs := float(Data.build.get("blow_tumble_seconds", 1.1))
	var dist := float(Data.build.get("blow_distance", 650))
	var t := create_tween().set_parallel()
	t.tween_property(sprite, "position:x", center.x + dist, secs).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	t.tween_property(sprite, "position:y", center.y - 160.0, secs * 0.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	t.tween_property(sprite, "position:y", minf(center.y + 120.0, 1200.0), secs * 0.55).set_delay(secs * 0.45) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_property(sprite, "rotation", TAU * 1.5, secs)
	t.tween_property(sprite, "scale", sprite.scale * 0.6, secs)
	t.chain().tween_callback(func() -> void:
		sprite.rotation = 0.0
		_send_back(id, sprite))


## Takes away anything that has lost what it rests on (a roof without both walls, a
## rope without a roof): it slips down, tips over and goes back to the tray.
func _drop_unsupported() -> void:
	var loose := shelter.first_unsupported()
	while not loose.is_empty():
		var slot_id: String = loose[0]
		var index: int = loose[1]
		var center := _drop_rect(slot_id, index).get_center()
		var sprite: Sprite2D = _placed[slot_id].pop_at(index)
		var id := shelter.remove(slot_id, index)
		fell.emit(slot_id, id)
		_restack(slot_id)
		_to_icon(sprite, id, center)
		var secs := float(Data.build.get("fall_seconds", 0.45))
		var t := create_tween().set_parallel()
		t.tween_property(sprite, "position:y", center.y + float(Data.build.get("fall_distance", 140)), secs) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		t.tween_property(sprite, "rotation", deg_to_rad(float(Data.build.get("fall_tip_degrees", 25))), secs)
		t.chain().tween_callback(func() -> void:
			sprite.rotation = 0.0
			_send_back(id, sprite))
		loose = shelter.first_unsupported()


## Turns a placed sprite into its tray icon at drag size, centred on `center`, so it can
## spin about its middle on the way back.
func _to_icon(sprite: Sprite2D, id: String, center: Vector2) -> void:
	var box := Data.vec2(Data.layout.get("drag", {}).get("box", [250, 200]))
	var tex := Data.material_texture(id)
	sprite.texture = tex
	sprite.offset = -tex.get_size() / 2.0
	sprite.position = center
	sprite.scale = Vector2.ONE * minf(box.x / tex.get_width(), box.y / tex.get_height())
	sprite.z_index = 15


# --------------------------------------------------------------- picking up

func _pick(point: Vector2) -> bool:
	var hit := _placed_at(point)
	if not hit.is_empty():
		var slot_id: String = hit.slot
		var center := _drop_rect(slot_id, hit.index).get_center()
		var sprite: Sprite2D = _placed[slot_id].pop_at(hit.index)
		var mat_id := shelter.remove(slot_id, hit.index)
		sprite.queue_free()
		_restack(slot_id)
		_drop_unsupported()
		_start_drag(mat_id, center, point)
		return true
	var id := tray.item_at(point)
	if id != "" and tray.take(id):
		_start_drag(id, tray.cell_center(id), point)
		return true
	return false


func _start_drag(id: String, from_center: Vector2, finger: Vector2) -> void:
	acted.emit()
	_drag_id = id
	_drag = Sprite2D.new()
	_drag.z_index = 20
	add_child(_drag)
	var box := Data.vec2(Data.layout.get("drag", {}).get("box", [250, 200]))
	var full := Data.fit(_drag, Data.material_texture(id), box, from_center)
	# grow from where it was and lift a little above the finger so it stays visible
	_grab_offset = from_center - finger
	_drag.scale = Vector2.ONE * full * 0.75
	var t := create_tween().set_parallel().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var secs := float(Data.build.get("pickup_seconds", 0.12))
	t.tween_property(_drag, "scale", Vector2.ONE * full, secs)
	t.tween_property(self, "_grab_offset", Vector2(0, -box.y * 0.3), secs)
	_show_glows()
	_move(finger)


# --------------------------------------------------------------- dragging

func _move(finger: Vector2) -> void:
	if _drag == null:
		return
	_drag.position = finger + _grab_offset
	var target := _nearest_slot(_drag.position)
	if target != _target:
		_target = target
		_show_glows()


func _nearest_slot(point: Vector2) -> String:
	if tray.contains(point):
		return ""
	var best := ""
	var best_d := float(Data.build.get("snap_radius", 340))
	for slot_id in shelter.slots:
		if not shelter.can_take(slot_id, _drag_id):
			continue
		var d := point.distance_to(_drop_rect(slot_id, shelter.contents[slot_id].size()).get_center())
		if d < best_d:
			best_d = d
			best = slot_id
	return best


func _show_glows() -> void:
	var pad := float(Data.layout.get("slot_glow", {}).get("pad", 20))
	for slot_id in _glows:
		var glow: NinePatchRect = _glows[slot_id]
		glow.visible = _drag_id != "" and shelter.can_take(slot_id, _drag_id)
		if glow.visible:
			var rect := _drop_rect(slot_id, shelter.contents[slot_id].size()).grow(pad)
			glow.position = rect.position
			glow.size = rect.size


# --------------------------------------------------------------- letting go

func _drop() -> void:
	var id := _drag_id
	var piece := _drag
	var slot_id := _target
	_drag_id = ""
	_drag = null
	_target = ""
	_show_glows()
	if slot_id != "":
		_snap_into(slot_id, id, piece)
	else:
		returned.emit(id)
		_send_back(id, piece)


func _snap_into(slot_id: String, id: String, piece: Sprite2D) -> void:
	var index := shelter.add(slot_id, id)
	placed.emit(slot_id, id)
	var sprite := Sprite2D.new()
	sprite.z_index = int(shelter.slots[slot_id].get("z", 1))
	add_child(sprite)
	_placed[slot_id].append(sprite)
	var s := _fit_in_slot(sprite, slot_id, index)
	var secs := float(Data.build.get("snap_seconds", 0.22))
	# the dragged piece flies into the slot and fades as the placed one pops in
	var fly := create_tween().set_parallel()
	fly.tween_property(piece, "position", _drop_rect(slot_id, index).get_center(), secs * 0.6)
	fly.tween_property(piece, "modulate:a", 0.0, secs * 0.6)
	fly.chain().tween_callback(piece.queue_free)
	sprite.scale = Vector2.ONE * s * 0.8
	sprite.modulate.a = 0.0
	var pop := create_tween().set_parallel().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	pop.tween_property(sprite, "scale", Vector2.ONE * s, secs)
	pop.tween_property(sprite, "modulate:a", 1.0, secs * 0.5)


func _send_back(id: String, piece: Sprite2D) -> void:
	var tex_size := piece.texture.get_size()
	var box := tray.icon_box()
	var s := minf(box.x / tex_size.x, box.y / tex_size.y)
	var secs := float(Data.build.get("return_seconds", 0.35))
	var t := create_tween().set_parallel().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	t.tween_property(piece, "position", tray.cell_center(id), secs)
	t.tween_property(piece, "scale", Vector2.ONE * s, secs)
	t.chain().tween_callback(func() -> void:
		tray.give_back(id)
		piece.queue_free())


# --------------------------------------------------------------- slot geometry

## Where the item at `index` of a slot sits (bedding layers step upward), as a rect.
func _box_rect(slot_id: String, index: int) -> Rect2:
	var entry: Dictionary = shelter.slots[slot_id]
	var size := Data.vec2(entry.get("size", [200, 200]))
	var anchor := Data.vec2(entry.get("anchor", [0.5, 0.5]))
	var pos := _anchor_pos(slot_id, index)
	return Rect2(pos - size * anchor, size)


func _anchor_pos(slot_id: String, index: int) -> Vector2:
	var entry: Dictionary = shelter.slots[slot_id]
	return Data.vec2(entry.pos) + Data.vec2(entry.get("stack_step", [0, 0])) * index


## Where you drop, see the glow and tap the item: the slot's "drop_box" if it has one
## (the rope's art is much bigger than the roof you drop it on), else its box.
func _drop_rect(slot_id: String, index: int) -> Rect2:
	var entry: Dictionary = shelter.slots[slot_id]
	if not entry.has("drop_box"):
		return _box_rect(slot_id, index)
	var b: Dictionary = entry.drop_box
	var size := Data.vec2(b.get("size", [200, 200]))
	return Rect2(Data.vec2(b.get("pos", [0, 0])) - size * Data.vec2(b.get("anchor", [0.5, 0.5])), size)


## The art box for the item at `index`: the slot's box, or its "art_box" for that
## material (the umbrella's pole reaches down to the ground).
func _art_box(slot_id: String, index: int) -> Dictionary:
	var entry: Dictionary = shelter.slots[slot_id]
	var id: String = shelter.contents[slot_id][index]
	var own: Dictionary = entry.get("art_box", {}).get(id, {})
	if not own.is_empty():
		return {"pos": Data.vec2(own.get("pos", entry.pos)), "size": Data.vec2(own.get("size", [200, 200])),
			"anchor": Data.vec2(own.get("anchor", [0.5, 0.5]))}
	return {"pos": _anchor_pos(slot_id, index), "size": Data.vec2(entry.get("size", [200, 200])),
		"anchor": Data.vec2(entry.get("anchor", [0.5, 0.5]))}


func _fit_in_slot(sprite: Sprite2D, slot_id: String, index: int) -> float:
	var id: String = shelter.contents[slot_id][index]
	var box := _art_box(slot_id, index)
	return Data.fit(sprite, Data.material_texture(id, shelter.kind(slot_id)), box.size, box.pos, box.anchor)


## After something is pulled out of the bedding, the layers above it settle down.
func _restack(slot_id: String) -> void:
	var secs := float(Data.build.get("restack_seconds", 0.2))
	for i in _placed[slot_id].size():
		var sprite: Sprite2D = _placed[slot_id][i]
		var to: Vector2 = _art_box(slot_id, i).pos
		if sprite.position != to:
			create_tween().tween_property(sprite, "position", to, secs)


func _placed_at(point: Vector2) -> Dictionary:
	var order: Array = shelter.slots.keys()
	order.sort_custom(func(a, b) -> bool:
		return int(shelter.slots[a].get("z", 1)) > int(shelter.slots[b].get("z", 1)))
	for slot_id in order:
		var list: Array = _placed[slot_id]
		for i in range(list.size() - 1, -1, -1):
			if _hit_rect(slot_id, i, list[i]).has_point(point):
				return {"slot": slot_id, "index": i}
	return {}


## Where a placed item can be tapped. Items whose art is bigger than the slot (the rope,
## the umbrella's pole) only answer on the slot itself, so they don't cover the egg.
func _hit_rect(slot_id: String, index: int, sprite: Sprite2D) -> Rect2:
	var entry: Dictionary = shelter.slots[slot_id]
	if entry.has("drop_box") or entry.get("art_box", {}).has(shelter.contents[slot_id][index]):
		return _drop_rect(slot_id, index)
	return _sprite_rect(sprite)


func _sprite_rect(sprite: Sprite2D) -> Rect2:
	return Rect2(sprite.position + sprite.offset * sprite.scale, sprite.texture.get_size() * sprite.scale)


func _to_world(viewport_pos: Vector2) -> Vector2:
	return to_local(get_canvas_transform().affine_inverse() * viewport_pos)
