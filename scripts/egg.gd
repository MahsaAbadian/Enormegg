class_name Egg
extends Node2D
## The giant egg. Reads the three hidden values from EggState and shows them only
## through reactions. Each value has an ideal range ("ideal" in res://data/egg.json);
## the egg is happy only when all three are inside it, and each side looks different:
##
##   warmth      too low: shivers, snowflakes swirl round it, dim blue glow, frost, chirps
##               too high: sweat drops fly off, rosy flush, orange glow, heat wobble, panting
##   dryness     too low: drips, a puddle spreads at its foot (and flinches while rain
##               is reaching it) (no "too high":
##               dry is never bad, so the ideal ranges go up to 100)
##   steadiness  too low: rocking hard (there is no "too high": calm is never bad, so the
##               ideal ranges in egg.json go up to 100)
##
## celebrate() plays the success reaction: a bright gold glow, louder hum, sparkles.
##
## Every reaction grows from the edge of the ideal range to the end of the scale.
## This node sits at the egg's base, so rotating it rocks the egg on the ground.

@export var state: EggState
@export var climate: Climate  ## the wind that gets past the walls pushes the egg
@export var effects_layer: Node2D
@export var chirp_player: AudioStreamPlayer
@export var hum_player: AudioStreamPlayer
@export var rain_player: AudioStreamPlayer
@export var creak_player: AudioStreamPlayer
@export var sigh_player: AudioStreamPlayer

## Smoothed copies of the state values. Every reaction reads these, never the raw
## values, so even a sudden jump plays out gently.
var shown := {"warmth": 0.0, "dryness": 0.0, "steadiness": 0.0}
## 0 = not happy, 1 = fully happy (all three values inside their ideal range).
var happiness := 0.0
## How strongly it feels each problem right now, 0-1 (read by the needs bar and the
## progress bar's bubble).
var feel := {"cold": 0.0, "hot": 0.0, "wet": 0.0, "wobbly": 0.0}

var _t: Dictionary
var _egg_size := Vector2.ZERO
var _time := 0.0
var _rock_phase := 0.0
var _jolt := 0.0
var _lean := 0.0          ## degrees the wind is pushing the egg over (top to the right)
var _sway_phase := 0.0
var _flinch_scale := Vector2.ONE
var _yawn := 0.0
var _chirp_wait := 0.0
var _flinch_wait := 0.0
var _drip_debt := 0.0
var _heat_debt := 0.0
var _rain_level := 0.0
var _fx_textures := {}
var _flinch_tween: Tween
var _jolt_tween: Tween
var _yawn_tween: Tween
var _snow_debt := 0.0
var _sweat_debt := 0.0
var _puddle: Sprite2D
var _puddle_scale := Vector2.ONE
var _celebrate := 0.0
var _sparkle_debt := 0.0
var _glow_scale := Vector2.ONE

@onready var _body: Node2D = $Body
@onready var _glow: Sprite2D = $Body/Glow
@onready var _sprite: Sprite2D = $Body/EggSprite
@onready var _shell: ShaderMaterial = _sprite.material


func _ready() -> void:
	_t = Data.egg
	position = Data.layout_pos("egg")
	_egg_size = Data.place(_sprite, "egg", false)

	# The glow is an oval around the egg that stops at its base, so it never spills
	# onto the lawn in front of the hollow.
	var glow_h := _egg_size.y * float(_t.warmth.glow_height)
	_glow.texture = _make_glow_texture()
	_glow.scale = Vector2(_egg_size.x * float(_t.warmth.glow_width), glow_h) / 256.0
	_glow.position = Vector2(0, -glow_h * 0.5)
	_glow_scale = _glow.scale

	_shell.set_shader_parameter("frost_tex", Data.texture("frost"))
	for fx in ["drop", "heat_line", "dust", "sparkle", "snowflake", "sweat"]:
		_fx_textures[fx] = Data.texture(fx)
	_make_puddle()

	var snd: Dictionary = _t.sounds
	chirp_player.stream = Data.sound("chirp")
	chirp_player.volume_db = snd.chirp_db
	creak_player.stream = Data.sound("creak")
	creak_player.volume_db = snd.creak_db
	sigh_player.stream = Data.sound("sigh")
	sigh_player.volume_db = snd.sigh_db
	hum_player.stream = Data.sound("hum", true)
	rain_player.stream = Data.sound("rain", true)
	for player in [hum_player, rain_player]:
		player.volume_db = -80.0
		player.play()

	for key in shown:
		shown[key] = float(state.get(key))
	_fall_in()

func _process(delta: float) -> void:
	_time += delta
	var k := 1.0 - exp(-float(_t.smoothing_rate) * delta)
	for key in shown:
		shown[key] = lerpf(shown[key], float(state.get(key)), k)

	var low := {}
	var high := {}
	for key in shown:
		var range_: Array = _t.ideal[key]
		low[key] = _beyond(shown[key], float(range_[0]), 0.0)
		high[key] = _beyond(shown[key], float(range_[1]), 100.0)
	feel.cold = low.warmth
	feel.hot = high.warmth
	feel.wet = low.dryness
	feel.wobbly = low.steadiness
	_update_feelings(delta)

	_update_happiness(delta)
	_update_warmth(delta, low.warmth, high.warmth)
	_update_dryness(delta, low.dryness)
	_update_steadiness(delta, low.steadiness)
	_update_pose(high.warmth)
	_update_celebration(delta)
	_update_sound(delta)


## The success reaction: bright gold glow, louder hum and sparkles, then it fades.
## A new round: the egg drops from the sky into the hollow, lands with a squash and a
## puff of dust ("fall_seconds" in egg.json; 0 = it's just there).
func _fall_in() -> void:
	var secs := float(_t.get("fall_seconds", 0.9))
	if secs <= 0.0:
		return
	var rest := position
	position.y -= float(_t.get("fall_height", 1500))
	var tw := create_tween()
	tw.tween_property(self, "position", rest, secs).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void:
		for k in 5:
			_spawn_dust())
	tw.tween_property(self, "_flinch_scale", Vector2(1.18, 0.82), 0.08)
	tw.tween_property(self, "_flinch_scale", Vector2.ONE, 0.5).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


func celebrate() -> void:
	var c: Dictionary = _t.celebrate
	var tw := create_tween()
	tw.tween_property(self, "_celebrate", 1.0, float(c.fade_in)).set_trans(Tween.TRANS_SINE)
	tw.tween_interval(maxf(0.0, float(c.seconds) - float(c.fade_in) - float(c.fade_out)))
	tw.tween_property(self, "_celebrate", 0.0, float(c.fade_out)).set_trans(Tween.TRANS_SINE)


func _update_celebration(delta: float) -> void:
	var c: Dictionary = _t.celebrate
	if _celebrate <= 0.0:
		_glow.scale = _glow_scale
		return
	var col := _glow.modulate.lerp(_color(_t.happy.glow_color), _celebrate)
	col.a = minf(1.0, _glow.modulate.a + float(c.glow_alpha_boost) * _celebrate)
	_glow.modulate = col
	var grow := 1.0 + float(c.glow_grow) * _celebrate * (1.0 + 0.15 * sin(_time * TAU * 1.2))
	_glow.scale = _glow_scale * grow
	_sparkle_debt += float(c.sparkles_per_second) * _celebrate * delta
	while _sparkle_debt >= 1.0:
		_sparkle_debt -= 1.0
		_spawn_sparkle()


## A little star twinkles somewhere around the egg and drifts up.
func _spawn_sparkle() -> void:
	var angle := randf_range(-PI, 0.0)
	var pos := Vector2(cos(angle) * _egg_size.x * randf_range(0.55, 0.85),
		-_egg_size.y * 0.5 + sin(angle) * _egg_size.y * randf_range(0.45, 0.65))
	var star := _spawn_fx("sparkle", pos, randf_range(0.6, 1.2))
	if star == null:
		return
	var full := star.scale
	star.scale = full * 0.2
	var time := randf_range(0.9, 1.4)
	var tw := star.create_tween().set_parallel()
	tw.tween_property(star, "modulate:a", 1.0, 0.2)
	tw.tween_property(star, "scale", full, time * 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(star, "rotation", randf_range(-1.0, 1.0), time)
	tw.tween_property(star, "position:y", star.position.y - randf_range(60.0, 140.0), time)
	tw.tween_property(star, "modulate:a", 0.0, 0.4).set_delay(time - 0.4)
	tw.chain().tween_callback(star.queue_free)


## True when a raw state value is inside its ideal range.
func is_ideal(key: String) -> bool:
	var range_: Array = _t.ideal[key]
	var v := float(state.get(key))
	return v >= float(range_[0]) and v <= float(range_[1])


func _update_happiness(delta: float) -> void:
	var all_ideal := is_ideal("warmth") and is_ideal("dryness") and is_ideal("steadiness")
	happiness = move_toward(happiness, 1.0 if all_ideal else 0.0, delta / float(_t.happy.fade_seconds))


func _update_warmth(delta: float, cold: float, hot: float) -> void:
	var w: Dictionary = _t.warmth
	var h: Dictionary = _t.happy

	# Glow: dim and blue when cold, golden in range, orange when hot,
	# richer and gently pulsing when happy.
	var color := _color(w.glow_warm_color).lerp(_color(w.glow_cold_color), cold)
	color = color.lerp(_color(w.glow_hot_color), hot)
	var alpha := lerpf(w.glow_alpha_warm, w.glow_alpha_cold, cold)
	var pulse := 1.0 + sin(_time * TAU * float(h.glow_pulse_speed)) * float(h.glow_pulse_amount)
	color = color.lerp(_color(h.glow_color), happiness)
	alpha = lerpf(alpha, float(h.glow_alpha) * pulse, happiness)
	color.a = alpha
	_glow.modulate = color

	# Shell: bluish when cold, rosy when hot; frost creeps up when very cold.
	var tint := _color(w.shell_warm_tint).lerp(_color(w.shell_cold_tint), cold)
	_shell.set_shader_parameter("tint", tint.lerp(_color(w.shell_hot_tint), hot))
	var low := float(Data.egg.ideal.warmth[0])  # frost is measured from this creature's comfy range
	var frost := clampf(inverse_lerp(low - float(w.get("frost_below_ideal", 5)), low - float(w.get("frost_full_below_ideal", 30)), shown.warmth), 0.0, 1.0)
	_shell.set_shader_parameter("frost", frost)

	# Chirps when very cold, more often the colder it gets.
	var chirp_below: float = w.chirp_below
	if shown.warmth < chirp_below:
		_chirp_wait -= delta
		if _chirp_wait <= 0.0:
			chirp_player.pitch_scale = randf_range(0.92, 1.1)
			chirp_player.play()
			var mild := clampf(shown.warmth / chirp_below, 0.0, 1.0)
			_chirp_wait = lerpf(w.chirp_interval_coldest, w.chirp_interval_mild, mild) * randf_range(0.8, 1.2)
	else:
		_chirp_wait = 0.6  # chirp soon after it gets cold

	# Heat lines wobble up off the top when hot.
	_heat_debt += hot * float(w.heat_lines_per_second_max) * delta
	while _heat_debt >= 1.0:
		_heat_debt -= 1.0
		_spawn_heat_line()


func _update_dryness(delta: float, wet: float) -> void:
	var d: Dictionary = _t.dryness

	# Too wet: drips, more while rain is landing on it, plus flinches.
	var rate := wet * float(d.drips_per_second_max)
	if state.rained_on:
		rate += float(d.drips_per_second_rained_on)
		_flinch_wait -= delta
		if _flinch_wait <= 0.0:
			_flinch()
			_flinch_wait = randf_range(d.flinch_every_min, d.flinch_every_max)
	else:
		_flinch_wait = 0.25  # flinch almost at once when rain starts landing
	_drip_debt += rate * delta
	while _drip_debt >= 1.0:
		_drip_debt -= 1.0
		_spawn_drop()


## The wind that gets past the walls leans the egg away from it (the wind comes from the
## left) and makes it sway; gusts push harder. Stones wedged at its foot hold it, so it
## leans less. No wind inside, no push.
func _wind_push(delta: float) -> float:
	var w: Dictionary = _t.get("wind_push", {})
	var inside := 0.0
	if climate != null and climate.running:
		inside = climate.wind_inside
	if climate != null:
		inside *= 1.0 - float(w.get("wedges_hold", 0.6)) * climate.wedged  # stones at its foot hold it
	var target := minf(inside * float(w.get("lean_degrees_per_point", 3)), float(w.get("lean_max_degrees", 9)))
	_lean = lerpf(_lean, target, 1.0 - exp(-float(w.get("follow", 3)) * delta))
	_sway_phase += delta * TAU * float(w.get("sway_speed", 1.8))
	var sway := sin(_sway_phase) * float(w.get("sway_degrees_per_point", 1.2)) * minf(inside, 3.0)
	return _lean + sway


func _update_steadiness(delta: float, unsteady: float) -> void:
	var s: Dictionary = _t.steadiness

	# Too unsteady: rocking, harder the lower it gets.
	var amount := pow(unsteady, float(s.rock_curve))
	_rock_phase += delta * TAU * lerpf(s.rock_speed_slow, s.rock_speed_fast, amount)
	var wobble := (sin(_rock_phase) + 0.25 * sin(_rock_phase * 2.3 + 1.0)) / 1.25
	var f: Dictionary = _t.get("feelings", {})
	var shiver := sin(_time * TAU * float(f.get("shiver_speed", 11))) * float(f.get("shiver_degrees", 2.2)) * minf(feel.cold * 2.0, 1.0)
	rotation = deg_to_rad(float(s.rock_max_degrees) * amount * wobble + shiver + _jolt + _wind_push(delta))


## The egg's squash and stretch: panting when hot, a stretch while yawning (waking up
## after dozing off), and any flinch on top.
func _update_pose(hot: float) -> void:
	var w: Dictionary = _t.warmth
	var pant := sin(_time * TAU * float(w.pant_speed)) * float(w.pant_amount) * hot
	var stretch := 0.08 * _yawn
	var pose := Vector2(1.0 - pant * 0.5 - stretch * 0.5, 1.0 + pant + stretch)
	_body.scale = pose * _flinch_scale


func _update_sound(delta: float) -> void:
	var snd: Dictionary = _t.sounds
	_rain_level = move_toward(_rain_level, 1.0 if state.rained_on else 0.0, delta / 0.8)
	var c: Dictionary = _t.celebrate
	hum_player.volume_db = _volume(maxf(happiness, _celebrate), snd.hum_db) + float(c.hum_boost_db) * _celebrate
	hum_player.pitch_scale = 1.0 + float(c.hum_pitch_boost) * _celebrate
	rain_player.volume_db = _volume(_rain_level, snd.rain_db)


## A quick squash and jolt, as if a cold raindrop just landed.
func _flinch() -> void:
	var d: Dictionary = _t.dryness
	var squash: float = d.flinch_squash
	if _flinch_tween:
		_flinch_tween.kill()
	_flinch_tween = create_tween()
	_flinch_tween.tween_property(self, "_flinch_scale", Vector2(2.0 - squash, squash), 0.07)
	_flinch_tween.tween_property(self, "_flinch_scale", Vector2.ONE, 0.5) \
		.set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	if _jolt_tween:
		_jolt_tween.kill()
	_jolt_tween = create_tween()
	var side := -1.0 if randf() < 0.5 else 1.0
	_jolt_tween.tween_property(self, "_jolt", side * float(d.flinch_jolt_degrees), 0.06)
	_jolt_tween.tween_property(self, "_jolt", 0.0, 0.45) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _do_yawn() -> void:
	if _yawn_tween:
		_yawn_tween.kill()
	_yawn_tween = create_tween()
	_yawn_tween.tween_property(self, "_yawn", 1.0, 0.9).set_trans(Tween.TRANS_SINE)
	_yawn_tween.tween_interval(0.3)
	_yawn_tween.tween_property(self, "_yawn", 0.0, 1.0).set_trans(Tween.TRANS_SINE)
	sigh_player.pitch_scale = randf_range(0.9, 1.05)
	sigh_player.play()


## The problem it feels most right now ("cold", "hot", "wet", "wobbly"), or "" when
## every value is in its comfy range.
func problem() -> String:
	var keys := {"cold": "warmth", "hot": "warmth", "wet": "dryness", "wobbly": "steadiness"}
	var best := ""
	var most := -1.0
	for f in feel:
		var v := float(state.get(keys[f]))
		var r: Array = _t.ideal[keys[f]]
		var out := (float(r[0]) - v) if f != "hot" else (v - float(r[1]))
		if out > 0.0 and out > most:
			most = out
			best = f
	return best


## One big clear sign per problem (egg.json "feelings"): snowflakes swirl round it when
## cold (and it shivers, see _update_steadiness), sweat flies off when hot, a puddle
## spreads at its foot when wet.
func _update_feelings(delta: float) -> void:
	var f: Dictionary = _t.get("feelings", {})
	_snow_debt += feel.cold * float(f.get("snowflakes_per_second_max", 3)) * delta
	while _snow_debt >= 1.0:
		_snow_debt -= 1.0
		_spawn_snowflake()
	_sweat_debt += feel.hot * float(f.get("sweat_per_second_max", 4)) * delta
	while _sweat_debt >= 1.0:
		_sweat_debt -= 1.0
		_spawn_sweat()
	if _puddle:
		var wet := clampf(feel.wet * float(f.get("puddle_boost", 2.0)), 0.0, 1.0)
		var k := 1.0 - exp(-delta / maxf(float(f.get("puddle_grow_seconds", 1.5)), 0.05))
		_puddle.modulate.a = lerpf(_puddle.modulate.a, wet, k)
		_puddle.scale = _puddle.scale.lerp(_puddle_scale * lerpf(0.4, 1.0, wet), k)


## The puddle lies on the lawn just in front of the hollow (drawn over its front lip).
func _make_puddle() -> void:
	var f: Dictionary = _t.get("feelings", {})
	var world := get_parent()
	var front := world.get_node_or_null("HollowFront")
	if front == null:
		return
	_puddle = Sprite2D.new()
	_puddle.texture = Data.texture("puddle")
	_puddle_scale = Vector2.ONE * float(f.get("puddle_width", 520)) / _puddle.texture.get_width()
	_puddle.scale = _puddle_scale * 0.4
	_puddle.position = position + Data.vec2(f.get("puddle_offset", [0, 55]))
	_puddle.modulate.a = 0.0
	(func() -> void:  # the World is still setting up its children now
		world.add_child(_puddle)
		world.move_child(_puddle, front.get_index() + 1)).call_deferred()


## A snowflake swirls down past the egg.
func _spawn_snowflake() -> void:
	var side := _random_side()
	var pos := Vector2(side * _egg_size.x * randf_range(0.35, 0.75), -_egg_size.y * randf_range(0.6, 1.1))
	var flake := _spawn_fx("snowflake", pos, randf_range(0.6, 1.1))
	if flake == null:
		return
	var time := randf_range(1.6, 2.4)
	var tw := flake.create_tween().set_parallel()
	tw.tween_property(flake, "modulate:a", 1.0, 0.3)
	tw.tween_property(flake, "position:y", flake.position.y + randf_range(220.0, 340.0), time)
	tw.tween_property(flake, "position:x", flake.position.x + side * randf_range(-60.0, 60.0), time).set_trans(Tween.TRANS_SINE)
	tw.tween_property(flake, "rotation", randf_range(-3.0, 3.0), time)
	tw.tween_property(flake, "modulate:a", 0.0, 0.5).set_delay(time - 0.5)
	tw.chain().tween_callback(flake.queue_free)


## A sweat drop flies off the top of the egg and falls.
func _spawn_sweat() -> void:
	var side := _random_side()
	var pos := _point_on_side(randf_range(0.7, 0.85), side, 0.9)
	var drop := _spawn_fx("sweat", pos, randf_range(0.8, 1.15))
	if drop == null:
		return
	drop.rotation = side * 0.6
	var time := randf_range(0.7, 0.9)
	var out := side * randf_range(90.0, 150.0)
	var tw := drop.create_tween().set_parallel()
	tw.tween_property(drop, "modulate:a", 1.0, 0.08)
	tw.tween_property(drop, "position:x", drop.position.x + out, time)
	tw.tween_property(drop, "position:y", drop.position.y - 70.0, time * 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(drop, "position:y", drop.position.y + 200.0, time * 0.65).set_delay(time * 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(drop, "rotation", side * 2.4, time)
	tw.tween_property(drop, "modulate:a", 0.0, 0.2).set_delay(time - 0.2)
	tw.chain().tween_callback(drop.queue_free)


## A point on the egg's side, `up` = fraction of its height above the base.
func _point_on_side(up: float, side: float, inset: float) -> Vector2:
	var half_width := _egg_size.x * 0.5 * sqrt(maxf(0.0, 1.0 - pow((up - 0.45) / 0.5, 2.0)))
	return Vector2(side * half_width * inset, -_egg_size.y * up)


func _random_side() -> float:
	return -1.0 if randf() < 0.5 else 1.0


## Adds an effect sprite at a point given in the egg's own space, sized from layout.json.
func _spawn_fx(key: String, local_pos: Vector2, size_jitter := 1.0) -> Sprite2D:
	var tex: Texture2D = _fx_textures.get(key)
	if tex == null or effects_layer == null:
		return null
	var fx := Sprite2D.new()
	fx.texture = tex
	var height := float(Data.layout.get(key, {}).get("height", 64.0))
	fx.scale = Vector2.ONE * (height / tex.get_height()) * size_jitter
	effects_layer.add_child(fx)
	fx.global_position = to_global(local_pos)
	fx.modulate.a = 0.0
	return fx


## One drop appears on the lower part of the shell and runs off.
func _spawn_drop() -> void:
	var pos := _point_on_side(randf_range(0.1, 0.6), _random_side(), randf_range(0.35, 0.92))
	var drop := _spawn_fx("drop", pos, randf_range(0.75, 1.1))
	if drop == null:
		return
	var time := randf_range(0.55, 0.85)
	var tw := drop.create_tween()
	tw.tween_property(drop, "modulate:a", 1.0, 0.12)
	tw.parallel().tween_property(drop, "position:y", drop.position.y + randf_range(110.0, 220.0), time) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(drop, "modulate:a", 0.0, 0.25).set_delay(time - 0.25)
	tw.tween_callback(drop.queue_free)


## A wavy heat line rises off the top of the egg.
func _spawn_heat_line() -> void:
	var pos := Vector2(randf_range(-0.22, 0.22) * _egg_size.x, -_egg_size.y * randf_range(0.82, 0.97))
	var line := _spawn_fx("heat_line", pos, randf_range(0.8, 1.15))
	if line == null:
		return
	var time := randf_range(1.2, 1.7)
	var tw := line.create_tween()
	tw.tween_property(line, "modulate:a", 0.85, 0.3)
	tw.parallel().tween_property(line, "position:y", line.position.y - randf_range(130.0, 200.0), time)
	tw.parallel().tween_property(line, "position:x", line.position.x + randf_range(-30.0, 30.0), time) \
		.set_trans(Tween.TRANS_SINE)
	tw.parallel().tween_property(line, "modulate:a", 0.0, 0.5).set_delay(time - 0.5)
	tw.tween_callback(line.queue_free)


## A puff of dust drifts out and up from the side of the shell (the landing).
func _spawn_dust() -> void:
	var side := _random_side()
	var pos := _point_on_side(randf_range(0.3, 0.75), side, randf_range(0.85, 1.0))
	var puff := _spawn_fx("dust", pos, randf_range(0.7, 1.0))
	if puff == null:
		return
	var time := randf_range(1.0, 1.4)
	var drift := Vector2(side * randf_range(60.0, 120.0), -randf_range(40.0, 90.0))
	var tw := puff.create_tween()
	tw.tween_property(puff, "modulate:a", 0.9, 0.15)
	tw.parallel().tween_property(puff, "position", puff.position + drift, time) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(puff, "scale", puff.scale * 1.6, time)
	tw.parallel().tween_property(puff, "modulate:a", 0.0, 0.6).set_delay(time - 0.6)
	tw.tween_callback(puff.queue_free)


func _make_glow_texture() -> Texture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.5, Color(1, 1, 1, 0.55))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.width = 256
	tex.height = 256
	return tex


## 0 while `v` is on the ideal side of `edge`, rising to 1 at `end` (0 or 100).
func _beyond(v: float, edge: float, end: float) -> float:
	if is_equal_approx(edge, end):
		return 0.0
	return clampf(inverse_lerp(edge, end, v), 0.0, 1.0)


func _volume(level: float, full_db: float) -> float:
	return full_db + linear_to_db(maxf(level, 0.0001))


func _color(v: Variant) -> Color:
	return Color.html(str(v))
