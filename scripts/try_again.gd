class_name TryAgain
extends Node
## Mistakes, lives and game over ("try_again" in egg.json). If the egg stays unhappy
## too long that's a mistake: it dozes off (dims, little z's float up, a sigh, the sky
## fades dark), the progress bar empties and a heart is lost. Then the egg wakes with a
## stretch to calmer weather (wake_weather), its values start fresh, and the shelter
## stays as it was. On the last heart the egg doesn't wake: it cracks apart (game over)
## and a big play-again button starts a new game. No words. Logged as "try_again" and
## "game_over".

signal dozed
signal woke
signal life_lost(left: int)
signal game_over

@export var egg: Egg
@export var state: EggState
@export var weather: Weather
@export var climate: Climate
@export var hints: Hints
@export var hatching: Hatching
@export var timeline: Timeline
@export var sky_clock: SkyClock

var unhappy_for := 0.0
var busy := false
var lives_left := 5
var over := false

var _c: Dictionary
var _z_tex: Texture2D
var _play_again: Sprite2D


func _ready() -> void:
	_c = Data.egg.get("try_again", {})
	_z_tex = Data.texture("zzz")
	lives_left = int(_c.get("lives", 5))


func _process(delta: float) -> void:
	if busy or hatching.stage != "waiting" or weather.paused:
		return
	if egg.happiness < float(_c.get("happy_below", 0.2)):
		unhappy_for += delta
	else:
		unhappy_for = maxf(0.0, unhappy_for - delta * float(_c.get("recover_rate", 2.0)))
	if unhappy_for >= float(_c.get("unhappy_seconds", 30)):
		start()


## The egg dozes off and this part of the day starts over (also the debug button).
func start() -> void:
	if busy or hatching.stage != "waiting":
		return
	busy = true
	unhappy_for = 0.0
	climate.running = false
	timeline.hold(true)
	hints.set_process(false)
	weather.paused = true
	dozed.emit()

	# dozing off: dim, a sigh, z's, the sky fading to night
	var doze := float(_c.get("doze_seconds", 4))
	var body := egg.get_node("Body") as Node2D
	var tw := create_tween().set_parallel()
	tw.tween_property(body, "modulate", Color.html(str(_c.get("doze_tint", "#B8B8D0"))), 1.2)
	weather.dim_color = Color.html(str(_c.get("dark_sky", "#59618F")))
	tw.tween_property(weather, "dim", 1.0, 2.0)
	egg.sigh_player.play()
	_float_zs(int(_c.get("z_count", 3)), doze)
	await get_tree().create_timer(doze).timeout

	# calmer weather comes; the shelter and the bar stay (setback 0 = the bar keeps its place)
	weather.switch_to(str(_c.get("wake_weather", "clear")))
	weather.paused = true  # hold the weather until it's awake
	var rewind := float(_c.get("rewind_seconds", 1.4))
	if float(_c.get("setback", 0.0)) > 0.0:
		timeline.setback(float(_c.get("setback", 0.0)), rewind)
	lives_left -= 1
	life_lost.emit(lives_left)
	if lives_left <= 0:
		await _game_over()
		return
	var start_values: Dictionary = Data.egg.get("start", {})
	var vals := create_tween().set_parallel()
	for key in ["warmth", "dryness", "steadiness"]:
		vals.tween_property(state, key, float(start_values.get(key, 60)), rewind)
	state.rained_on = false
	await get_tree().create_timer(rewind).timeout

	# waking up with a stretch
	var wake := create_tween()
	wake.tween_property(body, "modulate", Color.WHITE, 0.8)
	wake.parallel().tween_property(weather, "dim", 0.0, 1.5)
	egg._do_yawn()
	await wake.finished
	climate.running = true
	hints.set_process(true)
	hints._next_at = hints.idle + float(_c.get("hint_soon_after", 4))  # a helpful wiggle soon
	weather.paused = false
	timeline.hold(false)
	busy = false
	woke.emit()


## The last heart is gone: the egg cracks apart in the dark and the play-again button
## comes up.
func _game_over() -> void:
	over = true
	game_over.emit()
	await hatching.break_egg()
	await get_tree().create_timer(float(_c.get("play_again_after", 1.5))).timeout
	# on its own layer so the dark sky doesn't dim it
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	_play_again = Sprite2D.new()
	layer.add_child(_play_again)
	Data.place(_play_again, "play_again")
	var view := get_viewport().get_visible_rect().size
	_play_again.position.x = view.x * 0.5  # centred on any screen width
	var s := _play_again.scale
	_play_again.scale = Vector2.ZERO
	var t := _play_again.create_tween()
	t.tween_property(_play_again, "scale", s, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_callback(func() -> void:
		var pulse := _play_again.create_tween().set_loops()
		pulse.tween_property(_play_again, "scale", s * 1.06, 0.6).set_trans(Tween.TRANS_SINE)
		pulse.tween_property(_play_again, "scale", s, 0.6).set_trans(Tween.TRANS_SINE))


func _unhandled_input(event: InputEvent) -> void:
	if _play_again == null or not (event is InputEventMouseButton) or not event.pressed:
		return
	var p := _play_again.make_canvas_position_local(event.position)
	if p.length() < _play_again.texture.get_width() * 0.5:
		get_viewport().set_input_as_handled()
		get_tree().reload_current_scene()


func _float_zs(n: int, secs: float) -> void:
	var top := egg.to_global(Vector2(0, -float(Data.layout.get("egg", {}).get("height", 660)) * 0.95))
	var size := float(Data.layout.get("zzz", {}).get("height", 80))
	for i in n:
		var z := Sprite2D.new()
		z.texture = _z_tex
		z.scale = Vector2.ONE * size / _z_tex.get_height() * (0.7 + 0.2 * i)
		z.global_position = top + Vector2(40 + 30 * i, 0)
		z.modulate.a = 0.0
		z.z_index = 9
		egg.get_parent().add_child(z)
		z.global_position = top + Vector2(40 + 30 * i, 0)
		var delay := secs * 0.22 * i
		var t := z.create_tween().set_parallel()
		t.tween_property(z, "modulate:a", 1.0, 0.4).set_delay(delay)
		t.tween_property(z, "position", z.position + Vector2(90 + 30 * i, -200 - 40 * i), secs * 0.7).set_delay(delay) \
			.set_trans(Tween.TRANS_SINE)
		t.tween_property(z, "modulate:a", 0.0, 0.5).set_delay(delay + secs * 0.7 - 0.5)
		t.chain().tween_callback(z.queue_free)
