class_name BabyLook
extends Node2D
## The baby that hatches, built from layers so its look can be chosen (data/baby.json):
## a colour that tints the white body and wings, a pattern, eyes and a hat. All layers are drawn on one canvas (baby_*.png) so any replacement art lines up
## as long as it keeps that canvas. Built at full size (layout.json "hatchling"); the
## maker shows small copies of it by scaling the whole node.
##
## The origin is the baby's anchor point (near its bottom). Wings sit at "wing_at" and
## the hat at "cap_at", in base pixels from the origin.

var look: Dictionary = {}
var wings: Array[Sprite2D] = []

var _cfg: Dictionary
var _art: Node2D            # the canvas layers, scaled to the baby's height
var _feet: Sprite2D
var _body: Sprite2D
var _pattern: Sprite2D
var _belly: Sprite2D
var _face: Sprite2D
var _eyes: Sprite2D
var _hat: Sprite2D
var _blinking := false


func _init() -> void:
	_cfg = Data.load_json("res://data/baby.json")
	look = _cfg.get("default", {}).duplicate()
	look.merge(Data.egg.get("kinds", {}).get(Data.egg_kind, {}).get("baby", {}), true)  # this creature's own start


func _ready() -> void:
	var entry: Dictionary = Data.layout.get("hatchling", {})
	var wing_at := Data.vec2(entry.get("wing_at", [118, -100]))
	for side in [-1, 1]:
		var wing := Sprite2D.new()
		Data.place(wing, "hatchling_wing", false)
		wing.scale.x *= -side  # the art is the left wing
		wing.position = Vector2(wing_at.x * side, wing_at.y)
		add_child(wing)
		wings.append(wing)
	_art = Node2D.new()
	add_child(_art)
	_feet = _layer("baby_feet")
	_body = _layer("baby_body")
	_pattern = _layer()
	_belly = _layer("baby_belly")
	_face = _layer("baby_face")
	_eyes = _layer()
	var size := _body.texture.get_size()
	_art.scale = Vector2.ONE * float(entry.get("height", 330)) / size.y
	for s in _art.get_children():
		(s as Sprite2D).offset = -size * Data.vec2(entry.get("anchor", [0.5, 0.94]))
	_hat = Sprite2D.new()
	add_child(_hat)
	apply(look)


## Changes one or more parts of the look, e.g. {"color": "mint", "hat": "bow"}.
func apply(changes: Dictionary) -> void:
	for k in changes:
		look[k] = changes[k]
	if _body == null:
		return
	var color := Color.html(str(_cfg.get("colors", {}).get(look.get("color", ""), "#B9A3E3")))
	_body.modulate = color
	for w in wings:
		w.modulate = color.darkened(float(_cfg.get("wing_darken", 0.12)))
	_set_layer(_pattern, "baby_pattern_", str(look.get("pattern", "none")))
	_pattern.modulate = color.darkened(float(_cfg.get("pattern_darken", 0.18)))
	_eyes.texture = Data.texture("baby_eyes_blink" if _blinking else "baby_eyes_" + str(look.get("eyes", "shiny")))
	_set_hat(str(look.get("hat", "none")))


## Closed happy eyes while `on`.
func blink(on: bool) -> void:
	_blinking = on
	_eyes.texture = Data.texture("baby_eyes_blink" if on else "baby_eyes_" + str(look.get("eyes", "shiny")))


## True when a point (in global canvas space) is on the baby's body.
func has_point(global_point: Vector2) -> bool:
	var local := _body.to_local(global_point)
	return Rect2(_body.offset, _body.texture.get_size()).has_point(local)


func _layer(key := "") -> Sprite2D:
	var s := Sprite2D.new()
	s.centered = false
	if key != "":
		s.texture = Data.texture(key)
	_art.add_child(s)
	return s


func _set_layer(s: Sprite2D, prefix: String, id: String) -> void:
	s.visible = id != "none" and id != ""
	if s.visible:
		s.texture = Data.texture(prefix + id)


## The hat sits on top of the head at cap_at. "shell" is the top of the eggshell, sized
## and tilted the way it lands when the egg pops.
func _set_hat(id: String) -> void:
	var entry: Dictionary = Data.layout.get("hatchling", {})
	_hat.visible = id != "none" and id != ""
	if not _hat.visible:
		return
	_hat.position = Data.vec2(entry.get("cap_at", [-12, -267]))
	if id == "shell":
		var tex := Data.texture("egg_top")
		var used := tex.get_image().get_used_rect()
		var center_px := Vector2(used.position) + Vector2(used.size) / 2.0
		var egg_scale := float(Data.layout.get("egg", {}).get("height", 660)) / Data.texture("egg").get_height()
		_hat.texture = tex
		_hat.centered = false
		_hat.offset = -center_px
		_hat.scale = Vector2.ONE * egg_scale * float(entry.get("cap_scale", 0.42))
		_hat.rotation = deg_to_rad(float(entry.get("cap_tilt", -14)))
	else:
		var tex := Data.texture("baby_hat_" + id)
		_hat.texture = tex
		_hat.centered = true
		_hat.offset = Vector2.ZERO
		_hat.scale = Vector2.ONE * float(_cfg.get("hat_height", 110)) / tex.get_height()
		_hat.rotation = deg_to_rad(float(entry.get("cap_tilt", -14)) * 0.5)
