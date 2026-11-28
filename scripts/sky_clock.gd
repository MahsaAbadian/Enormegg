class_name SkyClock
extends Node2D
## Shows the passage of time with no numbers: the sun travels across the sky in an arc,
## sets, and a crescent moon rises for the night. Time runs on its own ("clock" in
## weather.json: start_hour, hours_per_second) whatever the weather does, and tint()
## gives the sky its colour for the time of day (dusk pink, night blue).
##
## A phase with its own "hours" (the hatching sunrise) takes over: the clock hurries
## forward to its start and then plays its hours over its seconds (or "hours_over").
## Rain dims the sun and moon behind the clouds.

@export var weather: Weather

var hour := -1.0               ## hours since midnight of day one (keeps counting past 24)

var _cfg: Dictionary
var _start := 0.0              ## this phase's hours, unwrapped to follow on from `hour`
var _end := 0.0
var _over := 1.0               ## seconds the phase takes to go from _start to _end
var _elapsed := 0.0            ## seconds since this phase started (runs even while the weather holds)
var _follow := false           ## true while a phase with its own hours is in charge
var _sun: Sprite2D
var _moon: Sprite2D


func _ready() -> void:
	_cfg = Data.load_json("res://data/weather.json").get("clock", {})
	_sun = _body("sun")
	_moon = _body("moon")
	weather.phase_changed.connect(_on_phase)


## The hour of the day, 0-24.
func time_of_day() -> float:
	return fposmod(maxf(hour, 0.0), 24.0)


## The sky's colour for the time of day ("tint" in the clock config: [hour, colour]
## points, blended in between). It multiplies the weather's own sky colour.
func tint() -> Color:
	var pts: Array = _cfg.get("tint", [])
	if pts.is_empty():
		return Color.WHITE
	var h := time_of_day()
	for i in range(1, pts.size()):
		var a: Array = pts[i - 1]
		var b: Array = pts[i]
		if h <= float(b[0]):
			var f := inverse_lerp(float(a[0]), float(b[0]), h)
			return Color.html(str(a[1])).lerp(Color.html(str(b[1])), clampf(f, 0.0, 1.0))
	return Color.html(str(pts[-1][1]))


func _body(name_: String) -> Sprite2D:
	var s := Sprite2D.new()
	s.name = name_.capitalize()
	add_child(s)
	Data.place(s, name_)
	s.visible = false
	return s


func _on_phase(_id: String) -> void:
	_elapsed = 0.0
	var hours: Array = weather.phase.get("hours", [])
	if hour < 0.0:
		hour = float(_cfg.get("start_hour", 15))
	_follow = hours.size() >= 2
	if not _follow:
		return
	var s := float(hours[0])
	var length := fposmod(float(hours[1]) - s, 24.0)
	# a little earlier than now = still to come today; much earlier = tomorrow
	while s < hour - float(_cfg.get("next_day_after_hours", 6)):
		s += 24.0
	_start = s
	_end = s + length
	_over = float(weather.phase.get("hours_over", weather.phase.get("seconds", 30)))


func _process(delta: float) -> void:
	if hour < 0.0:
		return
	_elapsed += delta
	if _follow:
		var f := clampf(_elapsed / maxf(_over, 0.01), 0.0, 1.0)
		var target := lerpf(_start, _end, f)
		if target > hour:  # never backwards; hurry when far behind
			hour = move_toward(hour, target, maxf(float(_cfg.get("hurry_hours_per_second", 2.0)) * delta, 0.0))
	else:
		hour += float(_cfg.get("hours_per_second", 0.05)) * delta
	_show(_sun, time_of_day(), float(_cfg.get("sunrise", 6)), float(_cfg.get("sunset", 20)))
	_show(_moon, fposmod(time_of_day() - float(_cfg.get("sunset", 20)), 24.0),
		0.0, fposmod(float(_cfg.get("sunrise", 6)) - float(_cfg.get("sunset", 20)), 24.0))


## Puts a body on the sky arc: 0 at its rising point, 1 at its setting point.
func _show(body: Sprite2D, h: float, rise: float, set_: float) -> void:
	var f := (h - rise) / maxf(set_ - rise, 0.01)
	body.visible = f > 0.0 and f < 1.0
	if not body.visible:
		return
	var path: Dictionary = Data.layout.get("sky_path", {})
	var a := Data.vec2(path.get("rise", [-40, 640]))
	var top := Data.vec2(path.get("top", [1024, 140]))
	var b := Data.vec2(path.get("set", [2088, 640]))
	var c := top * 2.0 - (a + b) * 0.5  # control point, so the curve passes through `top`
	body.position = a * (1.0 - f) * (1.0 - f) + c * 2.0 * f * (1.0 - f) + b * f * f
	var fade := float(_cfg.get("fade_near_horizon", 0.07))
	var alpha := smoothstep(0.0, fade, f) * smoothstep(0.0, fade, 1.0 - f)
	alpha *= 1.0 - float(_cfg.get("rain_dims", 0.25)) * float(weather.now.get("rain", 0.0))
	body.modulate.a = clampf(alpha, 0.0, 1.0)
