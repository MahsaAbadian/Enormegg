class_name BabyMaker
extends Node2D
## After the baby hatches, a picture-only maker slides up where the tray was: a row of
## tabs (colour, head piece, pattern, eyes, hat) and, for the chosen tab, little copies
## of the baby wearing each option. Tapping one puts it on the real baby, which hops.
## The big tick closes the maker with a happy hop. Options in data/baby.json, places in
## layout.json "maker_*". The choice is logged as "baby_look".

signal finished(look: Dictionary)

@export var hatching: Hatching
@export var tray: Node2D
@export var builder: Node
@export var session_log: SessionLog

var is_open := false

var _cfg: Dictionary
var _m: Dictionary
var _tab := 0
var _tab_sprites: Array[Sprite2D] = []
var _tab_ring: Sprite2D
var _thumbs: Array[BabyLook] = []
var _thumb_ring: Sprite2D
var _thumb_layer: Node2D
var _done: Sprite2D
var _changes := 0


func _ready() -> void:
	_cfg = Data.load_json("res://data/baby.json")
	_m = _cfg.get("maker", {})
	z_index = 30
	visible = false
	hatching.hatched.connect(func() -> void:
		get_tree().create_timer(float(_m.get("appear_after_hatch", 2.5))).timeout.connect(open))
	# when the egg starts to hatch the stage clears: the shelter lifts away and the tray goes
	hatching.started.connect(func() -> void:
		builder.sweep_away()
		create_tween().tween_property(tray, "modulate:a", 0.0, 0.6))


## Slides the maker up (also used by tests).
func open() -> void:
	if is_open:
		return
	is_open = true
	_build()
	visible = true
	builder.set_process_unhandled_input(false)
	hatching.stand_up(float(_m.get("baby_lift", 150)), float(_m.get("baby_size", 1.15)), float(_m.get("slide_seconds", 0.45)) + 0.2)
	var secs := float(_m.get("slide_seconds", 0.45))
	create_tween().tween_property(tray, "modulate:a", 0.0, secs)
	position.y = 420.0
	create_tween().tween_property(self, "position:y", 0.0, secs).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func close() -> void:
	if not is_open:
		return
	is_open = false
	var secs := float(_m.get("slide_seconds", 0.45))
	var tw := create_tween()
	tw.tween_property(self, "position:y", 420.0, secs).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void: visible = false)
	hatching._hop()
	for i in int(_m.get("done_sparkles", 20)):
		hatching.egg._spawn_sparkle()
	if session_log:
		session_log.add("baby_look", {"look": hatching.baby.look.duplicate(), "changes": _changes})
	finished.emit(hatching.baby.look.duplicate())


func _build() -> void:
	for c in get_children():
		c.queue_free()
	_tab_sprites.clear()
	var panel := Sprite2D.new()
	add_child(panel)
	Data.place(panel, "maker_panel")
	var tabs: Dictionary = Data.layout.get("maker_tabs", {})
	_tab_ring = _ring(float(tabs.get("ring", 124)))
	var cats: Array = _cfg.get("categories", [])
	for i in cats.size():
		var s := Sprite2D.new()
		add_child(s)
		Data.fit(s, Data.texture("maker_tab_" + str(cats[i])), Data.vec2(tabs.get("box", [92, 92])), _tab_pos(i))
		_tab_sprites.append(s)
	var opts: Dictionary = Data.layout.get("maker_options", {})
	_thumb_ring = _ring(float(opts.get("ring", 176)))
	_thumb_layer = Node2D.new()
	add_child(_thumb_layer)
	_done = Sprite2D.new()
	add_child(_done)
	Data.place(_done, "maker_done")
	_show_tab(_tab)


func _ring(px: float) -> Sprite2D:
	var r := Sprite2D.new()
	add_child(r)
	var tex := Data.texture("maker_select")
	r.texture = tex
	r.scale = Vector2.ONE * px / tex.get_width()
	return r


func _tab_pos(i: int) -> Vector2:
	var tabs: Dictionary = Data.layout.get("maker_tabs", {})
	return Data.vec2(tabs.get("start", [300, 1272])) + Vector2(float(tabs.get("spacing", 160)) * i, 0)


func _option_pos(i: int) -> Vector2:
	var opts: Dictionary = Data.layout.get("maker_options", {})
	return Data.vec2(opts.get("start", [300, 1440])) + Vector2(float(opts.get("spacing", 220)) * i, 0)


## Shows the little babies for one tab, each wearing that tab's option on top of the
## current look.
func _show_tab(i: int) -> void:
	_tab = i
	_tab_ring.position = _tab_pos(i)
	for t in _thumbs:
		t.queue_free()
	_thumbs.clear()
	var cat := _category()
	var options: Array = _cfg.get("options", {}).get(cat, [])
	var opts: Dictionary = Data.layout.get("maker_options", {})
	var thumb_h := float(opts.get("thumb_height", 150))
	var full_h := float(Data.layout.get("hatchling", {}).get("height", 330)) + float(_cfg.get("hat_height", 110))
	var k := thumb_h / full_h
	for j in options.size():
		var t := BabyLook.new()
		var look: Dictionary = hatching.baby.look.duplicate()
		look[cat] = options[j]
		t.look = look
		t.scale = Vector2.ONE * k
		t.position = _option_pos(j) + Vector2(0, thumb_h * 0.42)
		_thumb_layer.add_child(t)
		_thumbs.append(t)
	_mark_chosen()


func _mark_chosen() -> void:
	var cat := _category()
	var options: Array = _cfg.get("options", {}).get(cat, [])
	var j := options.find(hatching.baby.look.get(cat, ""))
	_thumb_ring.visible = j >= 0
	if j >= 0:
		_thumb_ring.position = _option_pos(j)
	for t in _tab_sprites.size():
		_tab_sprites[t].modulate.a = 1.0 if t == _tab else 0.7


func _category() -> String:
	var cats: Array = _cfg.get("categories", [])
	return str(cats[clampi(_tab, 0, cats.size() - 1)])


func _unhandled_input(event: InputEvent) -> void:
	if not is_open or not (event is InputEventMouseButton) or not event.pressed:
		return
	if event.button_index != MOUSE_BUTTON_LEFT:
		return
	var p := make_canvas_position_local(event.position)
	var tabs: Dictionary = Data.layout.get("maker_tabs", {})
	var half_tab := float(tabs.get("ring", 124)) / 2.0
	for i in _tab_sprites.size():
		if absf(p.x - _tab_pos(i).x) < half_tab and absf(p.y - _tab_pos(i).y) < half_tab:
			get_viewport().set_input_as_handled()
			if i != _tab:
				_show_tab(i)
			return
	var opts: Dictionary = Data.layout.get("maker_options", {})
	var half_opt := float(opts.get("ring", 176)) / 2.0
	var cat := _category()
	var options: Array = _cfg.get("options", {}).get(cat, [])
	for j in options.size():
		if absf(p.x - _option_pos(j).x) < half_opt and absf(p.y - _option_pos(j).y) < half_opt:
			get_viewport().set_input_as_handled()
			_choose(cat, str(options[j]))
			return
	var done_size := float(Data.layout.get("maker_done", {}).get("height", 190))
	if p.distance_to(_done.position) < done_size * 0.5:
		get_viewport().set_input_as_handled()
		close()


func _choose(cat: String, id: String) -> void:
	if hatching.baby.look.get(cat, "") == id:
		return
	hatching.baby.apply({cat: id})
	_changes += 1
	hatching._hop()
	for i in 4:
		hatching.egg._spawn_sparkle()
	_show_tab(_tab)  # the little babies follow the new look (a new colour shows on all)
