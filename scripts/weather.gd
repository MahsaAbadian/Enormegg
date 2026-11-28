class_name Weather
extends Node
## The weather from data/weather.json: it starts with the "first" phase, then picks a
## random phase every seconds_min-seconds_max seconds (by weight, never the same twice
## in a row), or plays the list in order. Phases blend into each other. Works out the
## current air values, wind (with gusts) and rain, and shows them: sky tint (times the
## time of day from the sky clock), rain over the whole garden, wind lines, wind and
## rain sounds. succeed() is called when the progress bar fills: the egg celebrates
## and the weather clears.

signal phase_changed(id: String)
signal gust_peak(wind: float)  ## wind strength at the top of a gust
signal succeeded
signal rain_repeated  ## (list order only; unused with random weather)

const BLENDED := ["air_warmth", "air_dryness", "air_steadiness", "wind", "rain", "sun"]

@export var egg: Egg
@export var climate: Climate  ## to see which wind lines a wall stops
@export var sky_clock: SkyClock  ## the time of day tints the sky
@export var sky: CanvasModulate
@export var rain_particles: GPUParticles2D
@export var effects_layer: Node2D
@export var wind_player: AudioStreamPlayer
@export var rain_player: AudioStreamPlayer

var paused := false       ## debug: freezes the phase clock (wind and rain carry on)
var phase: Dictionary = {}
var time_left := 0.0
var now := {}             ## blended values right now (BLENDED keys)
var wind_now := 0.0       ## wind plus any gust, 0-3+ scale
var gust_now := 0.0
var dim := 0.0              ## 0-1: how far the sky is faded to dim_color (the egg dozing off)
var dim_color := Color(0.35, 0.38, 0.56)

var _cfg: Dictionary
var _phases: Array
var _index := 0           ## index in _phases of the current (or last) list phase
var _in_pause := false
var _from := {}
var _blend := 1.0
var _sky_from := Color.WHITE
var _sky_now := Color.WHITE  ## the weather's own tint, before the time of day
var _gust_wait := 0.0
var _gust_t := -1.0
var _gust_peaked := false
var _wind_line_debt := 0.0
var _wind_tex: Texture2D


func _ready() -> void:
	_cfg = Data.load_json("res://data/weather.json")
	_phases = _cfg.get("phases", [])
	_wind_tex = Data.texture("wind_line")
	_setup_rain()
	wind_player.stream = Data.sound("wind", true)
	rain_player.stream = Data.sound("rain", true)
	for p in [wind_player, rain_player]:
		p.volume_db = -80.0
		p.play()
	var first := phase_index_of(str(_cfg.get("first", "")))
	_index = maxi(first, 0)
	_enter(_timed(_phases[_index]), true)


func _process(delta: float) -> void:
	if not paused:
		time_left -= delta
		if time_left <= 0.0:
			next_phase()
	var secs := float(_cfg.get("transition_seconds", 5))
	_blend = move_toward(_blend, 1.0, delta / maxf(secs, 0.01))
	var t := smoothstep(0.0, 1.0, _blend)
	for key in BLENDED:
		now[key] = lerpf(float(_from.get(key, 0)), float(phase.get(key, 0)), t)
	_update_gusts(delta)
	wind_now = now.wind + gust_now
	_update_visuals(delta, t)


## Moves on to the next phase (also the debug panel's skip button).
func next_phase() -> void:
	if str(_cfg.get("order", "random")) == "list":
		_index = (_index + 1) % _phases.size()
	else:
		_index = _pick_random()
	_enter(_timed(_phases[_index]))


## The progress bar is full: the egg celebrates and the sky clears.
func succeed() -> void:
	egg.celebrate()
	succeeded.emit()
	var i := phase_index_of("clear")
	if i >= 0:
		_index = i
		_enter(_timed(_phases[i]))


## A random phase by weight, not the one playing now. With "needs_a_change" on, only
## phases the shelter as it is now can't handle (Climate.would_upset), so every change
## of weather asks the player to change something; if every phase is fine with it, any.
func _pick_random() -> int:
	var pool := []
	for i in _phases.size():
		if i != _index:
			pool.append(i)
	if bool(_cfg.get("needs_a_change", true)) and climate != null:
		var upsetting := pool.filter(func(i: int) -> bool: return climate.would_upset(_phases[i]))
		if not upsetting.is_empty():
			pool = upsetting
	var total := 0.0
	for i in pool:
		total += float(_phases[i].get("weight", 1))
	var r := randf() * total
	for i in pool:
		r -= float(_phases[i].get("weight", 1))
		if r <= 0.0:
			return i
	return pool.back() if not pool.is_empty() else _index


## A copy of the phase with its length: its own "seconds" if it has one, else random
## between seconds_min and seconds_max.
func _timed(p: Dictionary) -> Dictionary:
	var q := p.duplicate()
	if not q.has("seconds"):
		q["seconds"] = randf_range(float(_cfg.get("seconds_min", 12)), float(_cfg.get("seconds_max", 26)))
	return q


## Moves to `p` (a phase dictionary) and stays there: the timeline stops. Used when
## the egg hatches ("hatch_phase" in weather.json).
func hold(p: Dictionary) -> void:
	_in_pause = false
	paused = true
	_enter(p)


## Switches to the phase `id` now (the egg woke up after dozing off: try again).
func switch_to(id: String) -> void:
	var i := phase_index_of(id)
	if i < 0:
		next_phase()
		return
	_index = i
	_in_pause = false
	_enter(_timed(_phases[i]))


## Index of a phase in the list by id, or -1.
func phase_index_of(id: String) -> int:
	for i in _phases.size():
		if str(_phases[i].get("id", "")) == id:
			return i
	return -1


func shelter_cfg() -> Dictionary:
	return _cfg.get("shelter", {})


func phase_id() -> String:
	return str(phase.get("id", ""))


func _enter(p: Dictionary, instant := false) -> void:
	_from = now.duplicate() if not instant else p.duplicate()
	_sky_from = _sky_now if not instant else Color.html(str(p.get("sky", "#FFFFFF")))
	_blend = 0.0 if not instant else 1.0
	phase = p
	time_left = float(p.get("seconds", 30))
	_gust_t = -1.0
	_gust_wait = _next_gust_wait()
	if instant:
		for key in BLENDED:
			now[key] = float(p.get(key, 0))
	phase_changed.emit(phase_id())


func _update_gusts(delta: float) -> void:
	var g: Dictionary = phase.get("gusts", {})
	if g.is_empty():
		gust_now = move_toward(gust_now, 0.0, delta * 2.0)
		return
	if _gust_t < 0.0:
		_gust_wait -= delta
		if _gust_wait <= 0.0:
			_gust_t = 0.0
			_gust_peaked = false
		gust_now = 0.0
		return
	var secs := float(g.get("seconds", 1.6))
	_gust_t += delta
	gust_now = float(g.get("strength", 2)) * sin(PI * clampf(_gust_t / secs, 0.0, 1.0)) * _blend
	if not _gust_peaked and _gust_t >= secs * 0.5:
		_gust_peaked = true
		gust_peak.emit(now.wind + gust_now)
	if _gust_t >= secs:
		_gust_t = -1.0
		_gust_wait = _next_gust_wait()


func _next_gust_wait() -> float:
	var g: Dictionary = phase.get("gusts", {})
	return randf_range(float(g.get("every_min", 4)), float(g.get("every_max", 7)))


# --------------------------------------------------------------- visuals

func _setup_rain() -> void:
	var v: Dictionary = _cfg.get("visuals", {})
	var tex := Data.texture("rain_streak")
	var speed := float(v.get("rain_speed", 1900))
	var mat := ParticleProcessMaterial.new()
	mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	mat.emission_box_extents = Vector3(1700, 20, 0)
	mat.direction = Vector3(0, 1, 0)
	mat.spread = 2.0
	mat.initial_velocity_min = speed * 0.85
	mat.initial_velocity_max = speed
	mat.gravity = Vector3.ZERO
	mat.particle_flag_align_y = true
	var s := float(Data.layout.get("rain_streak", {}).get("height", 70)) / tex.get_height()
	mat.scale_min = s * 0.8
	mat.scale_max = s * 1.1
	rain_particles.process_material = mat
	rain_particles.texture = tex
	rain_particles.amount = int(v.get("rain_drops_max", 500))
	rain_particles.lifetime = 1800.0 / speed
	rain_particles.preprocess = rain_particles.lifetime
	rain_particles.position = Vector2(1024, -120)
	rain_particles.visibility_rect = Rect2(-1900, -100, 3800, 2000)
	rain_particles.amount_ratio = 0.0
	rain_particles.emitting = true


func _update_visuals(delta: float, t: float) -> void:
	var v: Dictionary = _cfg.get("visuals", {})
	_sky_now = _sky_from.lerp(Color.html(str(phase.get("sky", "#FFFFFF"))), t)
	var day := sky_clock.tint() if sky_clock else Color.WHITE
	sky.color = (_sky_now * day).lerp(dim_color, dim)

	rain_particles.amount_ratio = clampf(now.rain / 3.0, 0.0, 1.0)
	var mat := rain_particles.process_material as ParticleProcessMaterial
	mat.direction = Vector3(wind_now * float(v.get("rain_slant_per_wind", 0.12)), 1, 0).normalized()

	_wind_line_debt += wind_now * float(v.get("wind_lines_per_point", 1.6)) * delta
	while _wind_line_debt >= 1.0:
		_wind_line_debt -= 1.0
		_spawn_wind_line(float(v.get("wind_line_seconds", 1.3)))

	wind_player.volume_db = _volume(clampf(wind_now / 4.0, 0.0, 1.0), float(v.get("wind_db", -6)))
	rain_player.volume_db = _volume(clampf(now.rain / 3.0, 0.0, 1.0), float(v.get("rain_ambient_db", -14)))


func _spawn_wind_line(secs: float) -> void:
	var line := Sprite2D.new()
	line.texture = _wind_tex
	var width := float(Data.layout.get("wind_line", {}).get("width", 300))
	line.scale = Vector2.ONE * width / _wind_tex.get_width() * randf_range(0.7, 1.1)
	effects_layer.add_child(line)
	# the visible area in World space (World is offset on screens wider than 4:3)
	var world := effects_layer.get_parent() as Node2D
	var left := -world.position.x - width
	var right := left + effects_layer.get_viewport_rect().size.x + width * 2.0
	var y := randf_range(180.0, 1250.0)
	line.position = Vector2(left, y)
	line.modulate.a = 0.0
	var stop_x := _wall_stop(y, _wind_tex.get_width() * line.scale.x)
	if stop_x != INF:
		# a wall is in the way: the line runs up to it and puffs out there
		var run := secs * (stop_x - left) / (right - left)
		var tw2 := line.create_tween().set_parallel()
		tw2.tween_property(line, "position:x", stop_x, run)
		tw2.tween_property(line, "modulate:a", 0.8, minf(secs * 0.2, run * 0.5))
		tw2.tween_property(line, "position:y", y - 30.0, run * 0.3).set_delay(run * 0.7)
		tw2.tween_property(line, "scale", line.scale * Vector2(0.6, 1.2), run * 0.3).set_delay(run * 0.7)
		tw2.tween_property(line, "modulate:a", 0.0, run * 0.3).set_delay(run * 0.7)
		tw2.chain().tween_callback(line.queue_free)
		return
	var tw := line.create_tween().set_parallel()
	tw.tween_property(line, "position:x", right, secs * randf_range(0.85, 1.15))
	tw.tween_property(line, "position:y", y + randf_range(-60.0, 60.0), secs).set_trans(Tween.TRANS_SINE)
	tw.tween_property(line, "modulate:a", 0.8, secs * 0.2)
	tw.tween_property(line, "modulate:a", 0.0, secs * 0.25).set_delay(secs * 0.7)
	tw.chain().tween_callback(line.queue_free)


## Where a wind line at height `y` hits the windward (left) wall, or INF when it gets
## through: above the wall, no wall, or one of the share of lines the wall lets past
## (climate.wind_inside out of wind_now).
func _wall_stop(y: float, line_w: float) -> float:
	if climate == null or climate.shelter.contents.get("left_wall", []).is_empty():
		return INF
	var slot: Dictionary = climate.shelter.slots.get("left_wall", {})
	var pos := Data.vec2(slot.get("pos", [0, 0]))
	var size := Data.vec2(slot.get("size", [0, 0]))
	var top := pos.y - size.y * float(Data.vec2(slot.get("anchor", [0.5, 1.0])).y)
	if y < top - float(_cfg.get("visuals", {}).get("wind_over_wall_margin", 40)) or y > top + size.y:
		return INF
	var through := clampf(climate.wind_inside / maxf(wind_now, 0.01), 0.0, 1.0)
	if randf() < through:
		return INF
	return pos.x - size.x * 0.5 - line_w * 0.5


func _volume(level: float, full_db: float) -> float:
	return full_db + linear_to_db(maxf(level, 0.0001))
