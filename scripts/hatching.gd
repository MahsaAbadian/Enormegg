class_name Hatching
extends Node
## The ending. A while after the success celebration ("hatch" in data/egg.json) the egg
## calms, wobbles and cracks three times, then the top pops off, spins up and lands on
## the baby's head as a little hat. The baby bobs, blinks, flaps its wings, hops now and
## then and hops with a tweet when tapped. The weather moves to a calm sunrise and stays.
## Art: egg_top, egg_bottom, crack_1..3 (same canvas as egg.png); the baby is a BabyLook
## (baby_*.png, hatchling_wing; its look in data/baby.json); placement in layout.json
## "hatchling". When the shell lands it becomes the baby's "shell" hat.
## Sounds: crack, pop, tweet.

signal started
signal hatched

@export var egg: Egg
@export var state: EggState
@export var weather: Weather
@export var climate: Climate
@export var hints: Hints

var stage := "waiting"   ## waiting, cracking, hatched

var _h: Dictionary
var _body: Node2D
var _egg_sprite: Sprite2D
var _cracks: Array[Sprite2D] = []
var _bottom: Sprite2D
var _top_pivot: Node2D
var baby: BabyLook         ## the baby (bobs and hops); the maker changes its look
var _baby_base := Vector2.ZERO
var _baby_scale := Vector2.ONE  ## resting size (bigger once it climbs up for the maker)
var _time := 0.0
var _blink_wait := 0.0
var _hop_wait := 0.0
var _flap := 0.0
var _hopping := false
var _crack_player: AudioStreamPlayer
var _pop_player: AudioStreamPlayer
var _tweet_player: AudioStreamPlayer


func _ready() -> void:
	_h = Data.egg.get("hatch", {})
	_body = egg.get_node("Body")
	_egg_sprite = egg.get_node("Body/EggSprite")
	_crack_player = _player("crack", "crack_db")
	_pop_player = _player("pop", "pop_db")
	_tweet_player = _player("tweet", "tweet_db")
	weather.succeeded.connect(func() -> void:
		get_tree().create_timer(float(_h.get("start_after_success", 8))).timeout.connect(start))


## Starts the hatching now (also the debug panel's "hatch now" button).
func start() -> void:
	if stage != "waiting":
		return
	stage = "cracking"
	started.emit()
	climate.running = false
	hints.set_process(false)
	var hold: Dictionary = Data.load_json("res://data/weather.json").get("hatch_phase", {})
	if not hold.is_empty():
		weather.hold(hold)
	_build()
	await _calm()
	for crack in _cracks:
		await _shake()
		crack.visible = true
		_crack_player.pitch_scale = randf_range(0.9, 1.15)
		_crack_player.play()
		await _wait(float(_h.get("crack_every", 1.3)))
	await _wait(float(_h.get("wait_before_pop", 1.1)))
	await _pop()
	stage = "hatched"
	hatched.emit()


## Game over: the egg shakes, cracks three times and falls apart, with nothing inside.
func break_egg() -> void:
	if stage != "waiting":
		return
	stage = "broken"
	climate.running = false
	hints.set_process(false)
	_build()
	for crack in _cracks:
		await _shake()
		crack.visible = true
		_crack_player.pitch_scale = randf_range(0.75, 0.9)
		_crack_player.play()
		await _wait(float(_h.get("break_crack_every", 0.9)))
	_egg_sprite.visible = false
	_bottom.visible = true
	_top_pivot.visible = true
	egg.sigh_player.play()
	var secs := float(_h.get("break_fall_seconds", 0.9))
	var tw := create_tween().set_parallel().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(_top_pivot, "position", _top_pivot.position + Vector2(260, 330), secs)
	tw.tween_property(_top_pivot, "rotation", deg_to_rad(110), secs)
	tw.tween_property(_bottom, "rotation", deg_to_rad(-7), secs * 0.6)
	for i in 6:
		egg._spawn_dust()
	await tw.finished
	var settle := create_tween()
	settle.tween_property(_top_pivot, "rotation", deg_to_rad(96), 0.25).set_trans(Tween.TRANS_SINE)


func _process(delta: float) -> void:
	if stage != "hatched":
		return
	_time += delta
	if not _hopping:
		baby.position = _baby_base + Vector2(0, sin(_time * TAU * float(_h.get("bob_speed", 0.6))) * float(_h.get("bob_amount", 8)))
	_flap = maxf(0.0, _flap - delta)
	var flap_amount := deg_to_rad(float(_h.get("flap_degrees", 22))) * minf(1.0, _flap * 3.0)
	var w := sin(_time * TAU * float(_h.get("flap_speed", 6))) * flap_amount
	baby.wings[0].rotation = -w
	baby.wings[1].rotation = w
	_blink_wait -= delta
	if _blink_wait <= 0.0:
		_blink_wait = randf_range(float(_h.get("blink_every_min", 2.5)), float(_h.get("blink_every_max", 5.0)))
		_blink()
	_hop_wait -= delta
	if _hop_wait <= 0.0:
		_hop()


func _unhandled_input(event: InputEvent) -> void:
	if stage != "hatched" or not (event is InputEventMouseButton) or not event.pressed:
		return
	if event.button_index != MOUSE_BUTTON_LEFT:
		return
	if baby.has_point(baby.get_canvas_transform().affine_inverse() * event.position):
		get_viewport().set_input_as_handled()
		_hop()
		for i in 6:
			egg._spawn_sparkle()


# --------------------------------------------------------------- building the pieces

func _build() -> void:
	# cracks sit on the egg sprite itself, so they rock with it
	for k in 3:
		var c := Sprite2D.new()
		c.texture = Data.texture("crack_%d" % (k + 1))
		_match_egg(c, false)
		c.visible = false
		_egg_sprite.add_child(c)
		_cracks.append(c)

	# the baby, hidden inside the shell until it pops; its hat comes when the shell lands
	baby = BabyLook.new()
	baby.look["hat"] = "none"
	_baby_base = Data.layout_pos("hatchling") - Data.layout_pos("egg")
	baby.position = _baby_base
	baby.visible = false
	_body.add_child(baby)

	# the shell halves, shown when it opens
	_bottom = Sprite2D.new()
	_bottom.texture = Data.texture("egg_bottom")
	_match_egg(_bottom, true)
	_bottom.visible = false
	_body.add_child(_bottom)

	var top := Sprite2D.new()
	top.texture = Data.texture("egg_top")
	_match_egg(top, true)
	# spin the top about its own middle: put it under a pivot at its visible centre
	var used := top.texture.get_image().get_used_rect()
	var center_px := Vector2(used.position) + Vector2(used.size) / 2.0
	_top_pivot = Node2D.new()
	_top_pivot.position = top.position + (top.offset + center_px) * top.scale
	top.position = -(top.offset + center_px) * top.scale
	_top_pivot.visible = false
	_top_pivot.z_index = 8  # flies in front of the roof
	_top_pivot.add_child(top)
	_body.add_child(_top_pivot)


## Sizes a sprite drawn on the egg's canvas to sit exactly on the egg. As a child of the
## egg sprite it only needs the same offset; as a sibling it needs the scale too.
func _match_egg(s: Sprite2D, sibling: bool) -> void:
	var egg_tex := _egg_sprite.texture.get_size()
	var k := egg_tex.x / s.texture.get_width()
	s.centered = false
	s.offset = _egg_sprite.offset / k
	s.scale = Vector2.ONE * k
	if sibling:
		s.scale *= _egg_sprite.scale
		s.position = _egg_sprite.position


# --------------------------------------------------------------- the sequence

## The egg's values ease to the middle of their ideal ranges, so it glows happily and
## stops reacting to the weather.
func _calm() -> void:
	var secs := float(_h.get("calm_seconds", 2))
	var tw := create_tween().set_parallel()
	for key in ["warmth", "dryness", "steadiness"]:
		var r: Array = Data.egg.ideal[key]
		tw.tween_property(state, key, (float(r[0]) + float(r[1])) / 2.0, secs).set_trans(Tween.TRANS_SINE)
	state.rained_on = false
	await tw.finished


## A quick side-to-side wobble, as if someone inside is pushing.
func _shake() -> void:
	var deg := float(_h.get("shake_degrees", 7))
	var secs := float(_h.get("shake_seconds", 0.55))
	var tw := create_tween()
	for k in 4:
		tw.tween_property(egg, "_jolt", deg * (1.0 - k * 0.22) * (1.0 if k % 2 == 0 else -1.0), secs / 5.0) \
			.set_trans(Tween.TRANS_SINE)
	tw.tween_property(egg, "_jolt", 0.0, secs / 5.0)
	await tw.finished


func _pop() -> void:
	# a big squash, then the shell splits; the top only lifts a little, like a lid
	var squash := float(_h.get("pop_squash", 0.88))
	var tw := create_tween()
	tw.tween_property(egg, "_flinch_scale", Vector2(2.0 - squash, squash), 0.18).set_trans(Tween.TRANS_SINE)
	tw.tween_property(egg, "_flinch_scale", Vector2.ONE, 0.12)
	await tw.finished
	_egg_sprite.visible = false
	_bottom.visible = true
	_top_pivot.visible = true
	baby.visible = true
	_pop_player.pitch_scale = 1.2
	_pop_player.play()
	for i in 6:
		egg._spawn_sparkle()

	# 1. peek: the lid lifts, two big eyes look out over the rim, blink and look around
	var lid_from := _top_pivot.position
	baby.position = _baby_base + Vector2(0, 200)
	var peek := create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	peek.tween_property(_top_pivot, "position", lid_from + Data.vec2(_h.get("peek_lid_move", [80, -170])), 0.4)
	peek.tween_property(_top_pivot, "rotation", deg_to_rad(float(_h.get("peek_lid_tilt", 18))), 0.4)
	peek.tween_property(baby, "position", _baby_base + Vector2(0, float(_h.get("peek_depth", 60))), 0.5)
	await peek.finished
	await _wait(0.3)
	for k in 2:
		baby.blink(true)
		await _wait(0.12)
		baby.blink(false)
		await _wait(0.22)
	_peep()
	var look := float(_h.get("look_degrees", 9))
	var around := create_tween().set_trans(Tween.TRANS_SINE)
	around.tween_property(baby, "rotation", deg_to_rad(-look), 0.25)
	around.tween_interval(0.35)
	around.tween_property(baby, "rotation", deg_to_rad(look), 0.35)
	around.tween_interval(0.35)
	around.tween_property(baby, "rotation", 0.0, 0.25)
	await around.finished

	# 2. it wiggles free and the lid flies up and lands on its head as a hat
	egg.celebrate()
	_pop_player.pitch_scale = 1.0
	_pop_player.play()
	for i in int(_h.get("sparkle_burst", 26)):
		egg._spawn_sparkle()
	var rise := float(_h.get("rise_seconds", 0.7))
	var wiggle := float(_h.get("wiggle_degrees", 10))
	var up := create_tween()
	up.tween_property(baby, "position", _baby_base - Vector2(0, 30), rise * 0.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	up.tween_property(baby, "position", _baby_base, rise * 0.4).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	var wig := create_tween()
	for k in 4:
		wig.tween_property(baby, "rotation", deg_to_rad(wiggle * (1.0 - k * 0.2) * (1.0 if k % 2 == 0 else -1.0)), rise / 5.0)
	wig.tween_property(baby, "rotation", 0.0, rise / 5.0)
	var entry: Dictionary = Data.layout.get("hatchling", {})
	var fly := float(_h.get("cap_fly_seconds", 1.1))
	var start := _top_pivot.position
	var cap_at := _baby_base + Data.vec2(entry.get("cap_at", [-12, -290]))
	var peak := Vector2(lerpf(start.x, cap_at.x, 0.5) + 120.0, minf(start.y, cap_at.y) - float(_h.get("cap_rise", 340)))
	var cap := create_tween().set_parallel()
	cap.tween_method(func(t: float) -> void:
		var a := start.lerp(peak, t)
		var b := peak.lerp(cap_at, t)
		_top_pivot.position = a.lerp(b, t), 0.0, 1.0, fly).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	cap.tween_property(_top_pivot, "rotation", TAU + deg_to_rad(float(entry.get("cap_tilt", -14))), fly)
	cap.tween_property(_top_pivot, "scale", Vector2.ONE * float(entry.get("cap_scale", 0.52)), fly)
	await up.finished
	_tweet()

	# 3. a big stretch, wings out
	var stretch := create_tween()
	stretch.tween_property(baby, "scale", Vector2(0.9, 1.18), 0.18).set_trans(Tween.TRANS_SINE)
	stretch.tween_property(baby, "scale", Vector2(1.1, 0.92), 0.15)
	stretch.tween_property(baby, "scale", Vector2.ONE, 0.4).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	var wings := create_tween()
	for k in 2:
		wings.tween_property(baby.wings[0], "rotation", deg_to_rad(-35), 0.12)
		wings.parallel().tween_property(baby.wings[1], "rotation", deg_to_rad(35), 0.12)
		wings.tween_property(baby.wings[0], "rotation", 0.0, 0.12)
		wings.parallel().tween_property(baby.wings[1], "rotation", 0.0, 0.12)
	await cap.finished
	# the hat lands with a little squash
	_top_pivot.visible = false
	baby.apply({"hat": "shell"})
	var bump := create_tween()
	bump.tween_property(baby, "scale", Vector2(1.08, 0.9), 0.08)
	bump.tween_property(baby, "scale", _baby_scale, 0.35).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	await bump.finished

	# 4. a happy wiggle
	_tweet()
	for i in 8:
		egg._spawn_sparkle()
	var happy := create_tween()
	for k in 5:
		happy.tween_property(baby, "rotation", deg_to_rad(7.0 * (1.0 if k % 2 == 0 else -1.0)), 0.1)
	happy.tween_property(baby, "rotation", 0.0, 0.1)
	_flap = float(_h.get("flap_seconds", 0.9))
	_blink_wait = 0.8
	_hop_wait = randf_range(float(_h.get("hop_every_min", 6)), float(_h.get("hop_every_max", 11)))
	await happy.finished


## A small soft peep (the first sound it makes).
func _peep() -> void:
	_tweet_player.pitch_scale = float(_h.get("peep_pitch", 1.35))
	_tweet_player.volume_db = float(_h.get("tweet_db", -4)) - 5.0
	_tweet_player.play()
	await _wait(0.4)
	_tweet_player.volume_db = float(_h.get("tweet_db", -4))


## The baby climbs up onto the shell's rim (`lift` base pixels higher, `size` times its
## size) so all of it shows, e.g. while its look is being chosen.
func stand_up(lift: float, size: float, secs: float) -> void:
	if stage != "hatched":
		return
	var to := Data.layout_pos("hatchling") - Data.layout_pos("egg") - Vector2(0, lift)
	_baby_scale = Vector2.ONE * size
	_hopping = true
	_tweet()
	_flap = float(_h.get("flap_seconds", 0.9))
	var tw := create_tween().set_parallel()
	tw.tween_property(self, "_baby_base", to, secs).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(baby, "position", to, secs).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(baby, "scale", _baby_scale, secs)
	await tw.finished
	_hopping = false


func _blink() -> void:
	baby.blink(true)
	await _wait(float(_h.get("blink_seconds", 0.14)))
	baby.blink(false)


func _hop() -> void:
	_hop_wait = randf_range(float(_h.get("hop_every_min", 6)), float(_h.get("hop_every_max", 11)))
	if _hopping:
		return
	_hopping = true
	_tweet()
	_flap = float(_h.get("flap_seconds", 0.9))
	var secs := float(_h.get("hop_seconds", 0.5))
	var up := _baby_base - Vector2(0, float(_h.get("hop_height", 70)))
	var tw := create_tween()
	tw.tween_property(baby, "scale", _baby_scale * Vector2(1.1, 0.88), secs * 0.15)
	tw.tween_property(baby, "position", up, secs * 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(baby, "scale", _baby_scale * Vector2(0.94, 1.08), secs * 0.35)
	tw.tween_property(baby, "position", _baby_base, secs * 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(baby, "scale", _baby_scale, secs * 0.3)
	tw.tween_property(baby, "scale", _baby_scale * Vector2(1.06, 0.94), 0.06)
	tw.tween_property(baby, "scale", _baby_scale, 0.2)
	await tw.finished
	_hopping = false


func _tweet() -> void:
	_tweet_player.pitch_scale = randf_range(0.95, 1.12)
	_tweet_player.play()


# --------------------------------------------------------------- helpers

func _player(sound: String, db_key: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = Data.sound(sound)
	p.volume_db = float(_h.get(db_key, -4))
	add_child(p)
	return p


func _wait(secs: float) -> void:
	await get_tree().create_timer(secs).timeout
