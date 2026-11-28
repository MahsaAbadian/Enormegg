extends Node
## Autoload "Data". Loads the JSON tuning files and finds art and sounds for the active
## art set. Nothing else should hard-code numbers, positions or file paths.

var settings: Dictionary = {}
var egg: Dictionary = {}
var layout: Dictionary = {}
var materials: Dictionary = {}  # id -> properties, from data/materials.json
var staged: Array = []          # tray groups for tray_mode "staged"
var build: Dictionary = {}
var egg_kind := ""             ## which creature's egg this round (egg.json "kinds"); kept across play-agains
var _variants := {}            # art name -> the kind's own version of it (egg_puddle...)


func _init() -> void:
	settings = load_json("res://data/settings.json")
	egg = load_json("res://data/egg.json")
	layout = load_json("res://art/layout.json")
	var mats := load_json("res://data/materials.json")
	materials = mats.get("materials", {})
	staged = mats.get("staged", {}).get("groups", [])
	build = load_json("res://data/build.json")
	set_egg_kind(str(egg.get("first_kind", "fluffle")))


## Chooses the creature for the next round: its egg art ("art": egg_<art>.png and its
## shell pieces), what it needs (its "ideal" ranges) and the baby's starting look.
func set_egg_kind(kind: String) -> void:
	var kinds: Dictionary = egg.get("kinds", {})
	if not kinds.has(kind):
		return
	egg_kind = kind
	var k: Dictionary = kinds[kind]
	if k.has("ideal"):
		egg["ideal"] = (k.ideal as Dictionary).duplicate(true)
	_variants.clear()
	var suffix := str(k.get("art", ""))
	if suffix != "":
		for key in ["egg", "egg_top", "egg_bottom"]:
			if ResourceLoader.exists(art_path(key + "_" + suffix)):
				_variants[key] = key + "_" + suffix


func load_json(path: String) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		push_error("Missing or empty data file: " + path)
		return {}
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary:
		return parsed
	push_error("Could not read the JSON in " + path)
	return {}


func art_path(art_name: String) -> String:
	return "res://art/%s/%s.png" % [settings.get("art_set", "vector"), art_name]


func texture(art_name: String) -> Texture2D:
	var path := art_path(_variants.get(art_name, art_name))
	if ResourceLoader.exists(path):
		return load(path)
	push_error("Missing art: " + path)
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	img.fill(Color.MAGENTA)
	return ImageTexture.create_from_image(img)


func layout_pos(key: String) -> Vector2:
	var entry: Dictionary = layout.get(key, {})
	return _vec2(entry.get("pos", [0, 0]))


## Gives `sprite` the art named `key` and sizes it from layout.json, whatever the PNG's
## pixel size. Returns the sprite's size in base (2048x1536) pixels.
func place(sprite: Sprite2D, key: String, set_position := true) -> Vector2:
	var entry: Dictionary = layout.get(key, {})
	var tex := texture(key)
	var tex_size := tex.get_size()
	sprite.texture = tex
	sprite.centered = false
	sprite.offset = -tex_size * _vec2(entry.get("anchor", [0.5, 0.5]))
	var s := 1.0
	if entry.has("height"):
		s = float(entry.height) / tex_size.y
	elif entry.has("width"):
		s = float(entry.width) / tex_size.x
	sprite.scale = Vector2(s, s)
	if set_position and entry.has("pos"):
		sprite.position = _vec2(entry.pos)
	return tex_size * s


## Art for a material. In a slot it uses <id>_<slot kind>.png when that file exists,
## otherwise <id>.png (also the tray icon).
func material_texture(id: String, slot_kind := "") -> Texture2D:
	if slot_kind != "":
		var path := art_path(id + "_" + slot_kind)
		if ResourceLoader.exists(path):
			return load(path)
	return texture(id)


## Shows `tex` as large as fits inside `box` (keeping its shape), with the point `anchor`
## (0–1 of the image) sitting on `pos`. Returns the scale used.
func fit(sprite: Sprite2D, tex: Texture2D, box: Vector2, pos: Vector2, anchor := Vector2(0.5, 0.5)) -> float:
	var tex_size := tex.get_size()
	var s := minf(box.x / tex_size.x, box.y / tex_size.y)
	sprite.texture = tex
	sprite.centered = false
	sprite.offset = -tex_size * anchor
	sprite.scale = Vector2(s, s)
	sprite.position = pos
	return s


func vec2(v: Variant) -> Vector2:
	return _vec2(v)


## Finds res://audio/<name>.wav (or .ogg / .mp3). Looping sounds are forced to loop.
func sound(sound_name: String, loop := false) -> AudioStream:
	for ext in ["wav", "ogg", "mp3"]:
		var path := "res://audio/%s.%s" % [sound_name, ext]
		if ResourceLoader.exists(path):
			var stream: AudioStream = load(path)
			return _looping(stream) if loop else stream
	push_error("Missing sound: res://audio/" + sound_name)
	return null


func _looping(stream: AudioStream) -> AudioStream:
	if stream is AudioStreamWAV:
		var wav := stream as AudioStreamWAV
		if wav.loop_mode == AudioStreamWAV.LOOP_DISABLED:
			wav = wav.duplicate()
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_begin = 0
			wav.loop_end = int(wav.get_length() * wav.mix_rate)
		return wav
	if "loop" in stream:
		stream.set("loop", true)
	return stream


func _vec2(v: Variant) -> Vector2:
	if v is Array and v.size() >= 2:
		return Vector2(float(v[0]), float(v[1]))
	return Vector2.ZERO
