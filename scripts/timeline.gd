class_name Timeline
extends Node2D
## The progress bar along the top: it fills while the egg is happy and holds still when
## it isn't ("timeline" in weather.json). A little egg rides the front of the fill (it
## bobs while the bar is filling) toward a cracked egg at the end. When the bar is full
## the egg celebrates (weather.succeed()) and hatches; once the baby is out the bar
## fades away. No weather pictures, no numbers. setback() slides it back a little (the
## egg dozed off: try again). When the bar stops because the egg isn't happy, a thought
## bubble pops out under the little egg with a picture of what's wrong (cold, hot, wet,
## wobbly: Egg.problem()); places in layout.json "timeline_bubble".

@export var weather: Weather
@export var hatching: Hatching
@export var egg: Egg

var progress := 0.0            ## 0-1 along the bar

var _cfg: Dictionary
var _bar_w := 1000.0
var _left := Vector2.ZERO
var _fill: Sprite2D
var _marker: Sprite2D
var _goal: Sprite2D
var _goal_scale := Vector2.ONE
var _done := false
var _filling := false
var _held := false             ## frozen (dozing, hatching)
var _time := 0.0
var _bubble: Node2D
var _bubble_pic: Sprite2D
var _bubble_scale := Vector2.ONE
var _problem := ""
var _stalled_for := 0.0


func _ready() -> void:
	_cfg = Data.load_json("res://data/weather.json").get("timeline", {})
	z_index = int(_cfg.get("z", 20))
	var bar := Sprite2D.new()
	add_child(bar)
	_bar_w = Data.place(bar, "timeline_bar").x
	_left = bar.position
	_fill = Sprite2D.new()
	add_child(_fill)
	Data.place(_fill, "timeline_fill")
	_fill.region_enabled = true
	_goal = Sprite2D.new()
	add_child(_goal)
	Data.place(_goal, "timeline_goal", false)
	_goal.position = _left + Vector2(_bar_w, 0) + Data.vec2(Data.layout.get("timeline_goal", {}).get("offset", [0, 0]))
	_goal_scale = _goal.scale
	_marker = Sprite2D.new()
	add_child(_marker)
	Data.place(_marker, "timeline_marker", false)
	_make_bubble()
	hatching.started.connect(_on_hatch_started)
	hatching.hatched.connect(_on_hatched)
	_show()


## Freezes the bar while `on` (the egg is dozing off).
func hold(on: bool) -> void:
	_held = on


## Slides the bar back by `amount` (0-1) over `secs` (the egg dozed off: try again).
func setback(amount: float, secs: float) -> void:
	if _done:
		return
	create_tween().tween_property(self, "progress", maxf(0.0, progress - amount), secs) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _process(delta: float) -> void:
	_time += delta
	_filling = false
	if not _done and not _held and hatching.stage == "waiting":
		if egg.happiness >= float(_cfg.get("happy_needed", 0.6)):
			_filling = true
			progress = minf(1.0, progress + delta / maxf(float(_cfg.get("happy_seconds", 120)), 1.0))
			if progress >= 1.0:
				_done = true
				_goal_pop()
				weather.succeed()
	_show()
	_update_bubble(delta)


func _make_bubble() -> void:
	var cfg: Dictionary = Data.layout.get("timeline_bubble", {})
	_bubble = Node2D.new()
	add_child(_bubble)
	var cloud := Sprite2D.new()
	cloud.texture = Data.texture("bubble")
	cloud.centered = false
	var h := float(cfg.get("height", 190))
	cloud.scale = Vector2.ONE * h / cloud.texture.get_height()
	cloud.offset = -cloud.texture.get_size() * Data.vec2(cfg.get("tail_at", [0.29, 0.06]))  # the tail's tip sits at the bubble's origin
	_bubble.add_child(cloud)
	_bubble_pic = Sprite2D.new()
	_bubble.add_child(_bubble_pic)
	_bubble_pic.position = Data.vec2(cfg.get("picture_at", [40, 125]))
	_bubble.visible = false
	_bubble.scale = Vector2.ZERO


## Shows the bubble after the bar has been stopped for a moment ("bubble_after" in
## weather.json timeline), with the picture of the worst problem; hides it when the
## bar moves again.
func _update_bubble(delta: float) -> void:
	var stalled := not _done and not _held and not _filling and hatching.stage == "waiting"
	var p := egg.problem() if stalled else ""
	_stalled_for = _stalled_for + delta if p != "" else 0.0
	var show_it := _stalled_for >= float(_cfg.get("bubble_after", 0.8))
	var cfg: Dictionary = Data.layout.get("timeline_bubble", {})
	if show_it and p != _problem:
		_problem = p
		_bubble_pic.texture = Data.texture("bubble_" + p)
		_bubble_pic.scale = Vector2.ONE * float(cfg.get("picture_height", 96)) / _bubble_pic.texture.get_height()
		_bubble.visible = true
		var t := create_tween()
		t.tween_property(_bubble, "scale", Vector2.ONE * 1.15, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		t.tween_property(_bubble, "scale", Vector2.ONE, 0.15)
	elif not show_it and _problem != "":
		_problem = ""
		var t := create_tween()
		t.tween_property(_bubble, "scale", Vector2.ZERO, 0.15)
		t.tween_callback(func() -> void: _bubble.visible = _problem != "")
	_bubble.position = _marker.position + Data.vec2(cfg.get("offset", [0, 40])) + Vector2(0, sin(_time * 3.0) * 4.0)
	if _problem != "":
		_bubble_pic.rotation = deg_to_rad(6.0 * sin(_time * 4.0))


func _show() -> void:
	var tex_size := _fill.texture.get_size()
	_fill.region_rect = Rect2(0, 0, maxf(tex_size.x * progress, 1.0), tex_size.y)
	var bob := sin(_time * 5.0) * float(_cfg.get("marker_bob", 4)) if _filling else 0.0
	_marker.position = _left + Vector2(_bar_w * progress, bob) \
		+ Data.vec2(Data.layout.get("timeline_marker", {}).get("offset", [0, 0]))


func _goal_pop() -> void:
	var t := create_tween()
	t.tween_property(_goal, "scale", _goal_scale * 1.35, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(_goal, "scale", _goal_scale, 0.3)


func _on_hatch_started() -> void:
	_done = true
	progress = 1.0
	_goal_pop()
	create_tween().tween_property(_marker, "modulate:a", 0.0, 0.4)
	var t := create_tween()  # then the whole bar goes: only the egg is left on stage
	t.tween_interval(0.8)
	t.tween_property(self, "modulate:a", 0.0, 0.8)


func _on_hatched() -> void:
	var t := create_tween()
	t.tween_interval(float(_cfg.get("fade_after_hatch", 2.5)))
	t.tween_property(self, "modulate:a", 0.0, 1.2)
