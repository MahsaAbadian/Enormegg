class_name Lives
extends Node2D
## The hearts in the top-left corner: one per life ("lives" in egg.json try_again,
## places in layout.json "lives"). When a mistake costs a life the last full heart pops
## and turns grey. They fade away as soon as the egg starts to hatch.

@export var try_again: TryAgain
@export var hatching: Hatching

var _hearts: Array[Sprite2D] = []
var _base_scale := Vector2.ONE
var _full: Texture2D
var _empty: Texture2D


func _ready() -> void:
	z_index = 20
	_full = Data.texture("life_heart")
	_empty = Data.texture("life_heart_empty")
	var cfg: Dictionary = Data.layout.get("lives", {})
	var start := Data.vec2(cfg.get("start", [110, 52]))
	var spacing := float(cfg.get("spacing", 74))
	_base_scale = Vector2.ONE * float(cfg.get("height", 58)) / _full.get_height()
	for i in int(Data.egg.get("try_again", {}).get("lives", 5)):
		var h := Sprite2D.new()
		h.texture = _full
		h.scale = _base_scale
		h.position = start + Vector2(spacing * i, 0)
		add_child(h)
		_hearts.append(h)
	try_again.life_lost.connect(_on_life_lost)
	hatching.started.connect(func() -> void:
		create_tween().tween_property(self, "modulate:a", 0.0, 0.8))


func _on_life_lost(left: int) -> void:
	var i := clampi(left, 0, _hearts.size() - 1)
	var h := _hearts[i]
	var t := create_tween()
	t.tween_property(h, "scale", _base_scale * 1.5, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_callback(func() -> void: h.texture = _empty)
	t.tween_property(h, "scale", _base_scale * 0.85, 0.12)
	t.tween_property(h, "scale", _base_scale, 0.25).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	for k in 4:
		t.parallel().tween_property(h, "rotation", deg_to_rad(12.0 if k % 2 == 0 else -12.0), 0.06).set_delay(0.3 + k * 0.06)
	t.tween_property(h, "rotation", 0.0, 0.06)
