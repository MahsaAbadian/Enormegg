class_name EggPicker
extends Node2D
## After a round (the baby maker has closed) the whole screen turns into a "pick your
## next egg" page: a soft sky, and one big egg per creature (egg.json "kinds") sitting
## in a nest, with a picture under it of what that egg likes ("picker_icon"). The eggs
## drop into their nests one by one and rock gently; a ring pings round each in turn to
## invite a tap. Tapping one makes it hop, the others fade, the screen fades to white
## and the next round starts with that egg falling from the sky. Picture-only.
## Places in layout.json "picker"; timings in egg.json "picker". Logged as "next_egg".

const BASE_SIZE := Vector2(2048, 1536)

@export var maker: BabyMaker
@export var session_log: SessionLog

var is_open := false

var _cfg: Dictionary
var _lay: Dictionary
var _kinds: Array = []
var _layer: CanvasLayer
var _root: Node2D              ## the 2048x1536 page, centred on the screen
var _eggs: Array[Sprite2D] = []
var _base_scales: Array = []
var _ring: Sprite2D
var _ring_scale := Vector2.ONE
var _chosen := ""
var _ready_to_pick := false
var _time := 0.0
var _ping_wait := 0.0
var _ping_index := 0


func _ready() -> void:
	_cfg = Data.egg.get("picker", {})
	_lay = Data.layout.get("picker", {})
	for k in Data.egg.get("kinds", {}):
		if not str(k).begins_with("_"):
			_kinds.append(k)
	maker.finished.connect(func(_look: Dictionary) -> void:
		get_tree().create_timer(float(_cfg.get("appear_after", 2.0))).timeout.connect(open))


func open() -> void:
	if is_open:
		return
	is_open = true
	_layer = CanvasLayer.new()
	_layer.layer = 7  # over everything, the dark sky included
	add_child(_layer)
	var view := get_viewport().get_visible_rect().size
	var back := ColorRect.new()  # fills any screen edge beyond 4:3
	back.color = Color.html(str(_lay.get("edge_color", "#E8D6F0")))
	back.size = view
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(back)
	_root = Node2D.new()
	_root.position = (view - BASE_SIZE) / 2.0
	_layer.add_child(_root)
	var bg := Sprite2D.new()
	bg.texture = Data.texture("picker_bg")
	bg.position = BASE_SIZE / 2.0
	bg.scale = Vector2.ONE * maxf(view.x / bg.texture.get_width(), view.y / bg.texture.get_height())
	_root.add_child(bg)

	var y := float(_lay.get("egg_y", 860))
	var spacing := float(_lay.get("spacing", 600))
	var h := float(_lay.get("egg_height", 500))
	var x0 := BASE_SIZE.x / 2.0 - spacing * (_kinds.size() - 1) / 2.0
	_ring = Sprite2D.new()
	_ring.texture = Data.texture("tap_ring")
	_ring_scale = Vector2.ONE * float(_lay.get("ring_height", 620)) / _ring.texture.get_height()
	_ring.modulate.a = 0.0
	_root.add_child(_ring)
	for i in _kinds.size():
		var kind: Dictionary = Data.egg.kinds[_kinds[i]]
		var x := x0 + spacing * i
		var egg := Sprite2D.new()
		var art := str(kind.get("art", ""))
		egg.texture = load(Data.art_path("egg" if art == "" else "egg_" + art))  # each kind's own egg
		egg.scale = Vector2.ONE * h / egg.texture.get_height()
		egg.offset = Vector2(0, -egg.texture.get_height() * 0.5)  # origin at its base, so it rocks in the nest
		egg.position = Vector2(x, y + h * 0.5)
		_root.add_child(egg)
		_eggs.append(egg)
		_base_scales.append(egg.scale)
		var nest := Sprite2D.new()
		nest.texture = Data.texture("picker_nest")
		nest.scale = Vector2.ONE * float(_lay.get("nest_width", 440)) / nest.texture.get_width()
		nest.position = egg.position + Data.vec2(_lay.get("nest_offset", [0, 30]))
		_root.add_child(nest)
		var icon_key := str(kind.get("picker_icon", ""))
		if icon_key != "":
			var icon := Sprite2D.new()
			icon.texture = Data.texture(icon_key)
			icon.scale = Vector2.ONE * float(_lay.get("icon_height", 120)) / icon.texture.get_height()
			icon.position = egg.position + Data.vec2(_lay.get("icon_offset", [0, 190]))
			_root.add_child(icon)
		# drop in, one after another
		var rest := egg.position.y
		egg.position.y = -h
		var t := create_tween()
		t.tween_interval(0.35 + 0.25 * i)
		t.tween_property(egg, "position:y", rest, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		t.tween_property(egg, "scale", egg.scale * Vector2(1.12, 0.88), 0.07)
		t.tween_property(egg, "scale", egg.scale, 0.4).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	_root.modulate.a = 0.0
	var fade := create_tween()
	fade.tween_property(_root, "modulate:a", 1.0, float(_cfg.get("slide_seconds", 0.45)))
	fade.tween_interval(0.35 + 0.25 * _kinds.size() + 0.3)
	fade.tween_callback(func() -> void: _ready_to_pick = true)


func _process(delta: float) -> void:
	if not is_open or _chosen != "":
		return
	_time += delta
	if not _ready_to_pick:
		return
	for i in _eggs.size():  # a gentle rock, each a bit out of step, inviting a tap
		_eggs[i].rotation = deg_to_rad(4.0 * sin(_time * 2.2 + i * 1.3))
	_ping_wait -= delta
	if _ping_wait <= 0.0:  # a ring pings round one egg after another
		_ping_wait = float(_cfg.get("ping_every", 1.1))
		var e := _eggs[_ping_index % _eggs.size()]
		_ping_index += 1
		_ring.position = e.position + Vector2(0, -float(_lay.get("egg_height", 500)) * 0.5)
		_ring.scale = _ring_scale * 0.8
		_ring.modulate.a = 0.9
		var t := create_tween().set_parallel()
		t.tween_property(_ring, "scale", _ring_scale * 1.1, 0.8).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		t.tween_property(_ring, "modulate:a", 0.0, 0.8)


func _unhandled_input(event: InputEvent) -> void:
	if not is_open or not _ready_to_pick or _chosen != "" or not (event is InputEventMouseButton) or not event.pressed:
		return
	var p := _root.make_canvas_position_local(event.position)
	var h := float(_lay.get("egg_height", 500))
	var half := Vector2(float(_lay.get("spacing", 600)) * 0.45, h * 0.7)
	for i in _eggs.size():
		var c := _eggs[i].position + Vector2(0, -h * 0.5)
		var d := (p - c).abs()
		if d.x < half.x and d.y < half.y:
			get_viewport().set_input_as_handled()
			_choose(i)
			return


func _choose(i: int) -> void:
	_chosen = str(_kinds[i])
	if session_log:
		session_log.add("next_egg", {"kind": _chosen})
	_ring.modulate.a = 0.0
	var egg := _eggs[i]
	var t := create_tween()
	t.tween_property(egg, "rotation", 0.0, 0.1)
	t.tween_property(egg, "position:y", egg.position.y - 120, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(egg, "scale", _base_scales[i] * 1.2, 0.24)
	t.tween_property(egg, "position:y", egg.position.y, 0.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	for k in _eggs.size():
		if k != i:
			create_tween().tween_property(_eggs[k], "modulate:a", 0.25, 0.3)
	# fade to white, then the next round
	var white := ColorRect.new()
	white.color = Color(1, 1, 1, 0)
	white.mouse_filter = Control.MOUSE_FILTER_IGNORE
	white.size = get_viewport().get_visible_rect().size
	_layer.add_child(white)
	t.tween_interval(0.3)
	t.tween_property(white, "color:a", 1.0, 0.6)
	t.tween_callback(func() -> void:
		Data.set_egg_kind(_chosen)
		get_tree().reload_current_scene())
