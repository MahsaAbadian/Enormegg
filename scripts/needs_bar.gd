class_name NeedsBar
extends Node2D
## The egg's needs in the top-right corner, one row each: warm (a thermometer), dry (a
## drop) and steady (an egg on the ground). Each row is a track with a green comfy zone
## (this creature's ideal range, egg.json) and a dot for where the egg is now. When a
## need is out of its zone the dot turns red and the picture wiggles. Places in
## layout.json "needs". Fades away once the egg starts to hatch.

@export var egg: Egg
@export var hatching: Hatching

const ROWS := [["warmth", "need_warm", "gauge_track_warm"], ["dryness", "need_dry", "gauge_track"], ["steadiness", "need_steady", "gauge_track"]]

var _rows: Array = []   # {key, icon, icon_scale, dot, x0, inner_w}
var _ok_tex: Texture2D
var _bad_tex: Texture2D
var _time := 0.0


func _ready() -> void:
	var cfg: Dictionary = Data.layout.get("needs", {})
	z_index = int(cfg.get("z", 20))
	var start := Data.vec2(cfg.get("start", [1600, 52]))
	var spacing := float(cfg.get("spacing", 62))
	var icon_h := float(cfg.get("icon_height", 54))
	var track_w := float(cfg.get("track_width", 300))
	var track_h := float(cfg.get("track_height", 44))
	var gap := float(cfg.get("icon_gap", 52))
	var dot_h := float(cfg.get("dot_height", 40))
	var inset := float(cfg.get("track_inset", 0.06))  # the track's rounded ends
	_ok_tex = Data.texture("gauge_dot")
	_bad_tex = Data.texture("gauge_dot_bad")
	for i in ROWS.size():
		var y := start.y + spacing * i
		var key: String = ROWS[i][0]
		var icon := Sprite2D.new()
		icon.texture = Data.texture(ROWS[i][1])
		icon.scale = Vector2.ONE * icon_h / icon.texture.get_height()
		icon.position = Vector2(start.x, y)
		add_child(icon)
		var track := Sprite2D.new()
		track.texture = Data.texture(ROWS[i][2])
		track.centered = false
		track.scale = Vector2(track_w / track.texture.get_width(), track_h / track.texture.get_height())
		track.position = Vector2(start.x + gap, y - track_h * 0.5)
		add_child(track)
		var x0 := track.position.x + track_w * inset
		var inner := track_w * (1.0 - 2.0 * inset)
		var r: Array = Data.egg.ideal[key]
		var zone := Sprite2D.new()
		zone.texture = Data.texture("gauge_zone")
		zone.centered = false
		var zt := zone.texture.get_size()
		var lo := clampf(float(r[0]) / 100.0, 0.0, 1.0)
		var hi := clampf(float(r[1]) / 100.0, 0.0, 1.0)
		zone.region_enabled = true
		zone.region_rect = Rect2(zt.x * lo, 0, maxf(zt.x * (hi - lo), 1.0), zt.y)
		zone.scale = Vector2(inner / zt.x, track_h / zt.y)
		zone.position = Vector2(x0 + inner * lo, y - track_h * 0.5)
		zone.modulate.a = float(cfg.get("zone_alpha", 0.85))
		add_child(zone)
		var dot := Sprite2D.new()
		dot.texture = _ok_tex
		dot.scale = Vector2.ONE * dot_h / _ok_tex.get_height()
		add_child(dot)
		_rows.append({"key": key, "icon": icon, "icon_scale": icon.scale, "dot": dot, "x0": x0, "inner": inner, "y": y})
	hatching.started.connect(func() -> void:
		create_tween().tween_property(self, "modulate:a", 0.0, 0.8))


func _process(delta: float) -> void:
	_time += delta
	for row in _rows:
		var v: float = clampf(float(egg.shown[row.key]) / 100.0, 0.0, 1.0)
		var dot: Sprite2D = row.dot
		dot.position = Vector2(row.x0 + row.inner * v, row.y)
		var ok: bool = egg.is_ideal(row.key)
		dot.texture = _ok_tex if ok else _bad_tex
		var icon: Sprite2D = row.icon
		if ok:
			icon.rotation = 0.0
			icon.scale = row.icon_scale
		else:  # the picture wiggles and pulses: this one needs help
			icon.rotation = deg_to_rad(10.0 * sin(_time * 14.0))
			icon.scale = row.icon_scale * (1.0 + 0.12 * absf(sin(_time * 5.0)))
