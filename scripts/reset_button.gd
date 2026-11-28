class_name ResetButton
extends Node2D
## The hidden reset: a quiet button in the corner ("reset" in layout.json). Hold it for
## "reset_hold_seconds" (data/build.json) while a ring fills, and the whole session
## starts again (new log file). A short tap does nothing.

signal resetting

var _icon: Sprite2D
var _ring: TextureProgressBar
var _radius := 48.0
var _held := false
var _hold := 0.0


func _ready() -> void:
	z_index = 30
	_icon = Sprite2D.new()
	add_child(_icon)
	var size := Data.place(_icon, "reset")
	_radius = maxf(size.x, size.y) * 0.5
	_icon.modulate.a = float(Data.build.get("reset_alpha", 0.35))

	_ring = TextureProgressBar.new()
	_ring.texture_progress = Data.texture("reset_ring")
	_ring.fill_mode = TextureProgressBar.FILL_CLOCKWISE
	_ring.nine_patch_stretch = true
	_ring.max_value = 1.0
	_ring.step = 0.0
	_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ring_size := size * 1.25
	_ring.size = ring_size
	_ring.position = _icon.position - ring_size * 0.5
	_ring.visible = false
	add_child(_ring)


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var on_me := _to_local_point(event.position).distance_to(_icon.position) <= _radius
		if event.pressed and on_me:
			_held = true
			_hold = 0.0
			get_viewport().set_input_as_handled()
		elif not event.pressed and _held:
			_cancel()
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _held:
		if _to_local_point(event.position).distance_to(_icon.position) > _radius * 1.5:
			_cancel()


func _process(delta: float) -> void:
	if not _held:
		return
	var need := float(Data.build.get("reset_hold_seconds", 2.0))
	_hold += delta
	_ring.visible = true
	_ring.value = clampf(_hold / need, 0.0, 1.0)
	_icon.modulate.a = lerpf(float(Data.build.get("reset_alpha", 0.35)), 1.0, _ring.value)
	if _hold >= need:
		_held = false
		resetting.emit()
		get_tree().call_deferred("reload_current_scene")


func _cancel() -> void:
	_held = false
	_ring.visible = false
	_icon.modulate.a = float(Data.build.get("reset_alpha", 0.35))


func _to_local_point(viewport_pos: Vector2) -> Vector2:
	return to_local(get_canvas_transform().affine_inverse() * viewport_pos)
