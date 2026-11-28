class_name Climate
extends Node
## The shelter maths. Every tick it combines the weather with what's built and nudges
## the egg's three values toward a target (numbers in data/weather.json "shelter"):
##   warmth      air + dry materials' warmth + lantern heat + sun - wind chill - leak chill
##               (sun: with no roof it beats down; a roof's "sun_heat" gives shade
##               (umbrella, below 0) or traps it (tarp, above 0))
##   steadiness  air + bedding + walls - wind that gets past the walls (wind comes
##               from the left, so the left wall blocks it fully, the right a little)
##   dryness     air + lantern heat - rain leaking through the roof - soaked bedding
## The roof leaks when its waterproof value is below the rain's strength. Materials that
## soak get wet in the rain and give no warmth while wet. Strong gusts blow away loose
## items (needs_anchor and not anchored), which tumble and go back to the tray.

@export var weather: Weather
@export var shelter: Shelter
@export var state: EggState
@export var builder: Builder
@export var egg: Node2D
@export var effects_layer: Node2D

var targets := {"warmth": 0.0, "dryness": 0.0, "steadiness": 0.0}
var leak := 0.0           ## how much rain gets through the roof (0-3)
var wind_inside := 0.0    ## wind left after the walls (0-3+)
var wedged := 0.0         ## 0-1: share of the wedge spots (stones at the egg's foot) filled
var running := true

var _c: Dictionary
var _visuals: Dictionary
var _tick := 0.0
var _drop_debt := 0.0
var _drop_tex: Texture2D


func _ready() -> void:
	var cfg := Data.load_json("res://data/weather.json")
	_c = cfg.get("shelter", {})
	_visuals = cfg.get("visuals", {})
	_drop_tex = Data.texture("drop")
	weather.gust_peak.connect(_on_gust_peak)


func _process(delta: float) -> void:
	_spawn_leak_drops(delta)
	if not running:
		return
	_tick += delta
	var step := float(_c.get("tick_seconds", 0.2))
	while _tick >= step:
		_tick -= step
		_update(step)


func _update(dt: float) -> void:
	var rain: float = weather.now.get("rain", 0.0)

	# rain through the roof
	var roof_proof := 0.0
	for m in shelter.contents.get("roof", []):
		roof_proof = maxf(roof_proof, float(shelter.prop(m, "waterproof")))
	leak = maxf(0.0, rain - roof_proof)

	# wet and dry: the roof is out in the rain, everything else only gets rain that leaks
	var soak := 1.0 / float(_c.get("soak_seconds", 6))
	var dry := 1.0 / float(_c.get("dry_seconds", 30))
	for slot_id in shelter.slots:
		var hit := rain if shelter.kind(slot_id) == "roof" else leak
		for i in shelter.contents[slot_id].size():
			if not bool(shelter.prop(shelter.contents[slot_id][i], "soaks")):
				continue
			var w: float = shelter.wet[slot_id][i]
			w += (soak * hit if hit > 0.0 else -dry) * dt
			shelter.wet[slot_id][i] = clampf(w, 0.0, 1.0)

	var t := targets_for(weather.now, weather.wind_now, shelter.contents, shelter.wet)
	wind_inside = t.wind_inside
	wedged = t.wedged
	for key in ["warmth", "dryness", "steadiness"]:
		targets[key] = t[key]

	for key in targets:
		var rate := float(_c.get("rate_" + key, 0.15))
		var v := float(state.get(key))
		state.set(key, v + (targets[key] - v) * (1.0 - exp(-rate * dt)))
	state.rained_on = leak > 0.0

## Where the egg's values would head with this weather (`air`: air_warmth, air_dryness,
## air_steadiness, rain, sun) and `wind`, and this shelter (`contents`, `wet` as in
## Shelter). Also gives wind_inside, leak and wedged. Used every tick, and by the
## weather to check a phase would need a change (would_upset()).
func targets_for(air: Dictionary, wind: float, contents: Dictionary, wet: Dictionary) -> Dictionary:
	var rain := float(air.get("rain", 0.0))
	var sun := float(air.get("sun", 0.0))
	var roof_proof := 0.0
	var sun_heat := float(_c.get("open_sun_heat_per_point", 6))  # no roof: the sun beats down
	var roofs: Array = contents.get("roof", [])
	for m in roofs:
		roof_proof = maxf(roof_proof, float(shelter.prop(m, "waterproof")))
	if not roofs.is_empty():
		sun_heat = float(shelter.prop(roofs[0], "sun_heat"))  # shade (umbrella) or stuffy (tarp)
	var leak_ := maxf(0.0, rain - roof_proof)

	var block := _wind_block_in(contents, "left_wall") \
		+ _wind_block_in(contents, "right_wall") * float(_c.get("right_wall_block_share", 0.25))
	var inside := maxf(0.0, wind - block)

	var warm_points := 0.0
	var heat := 0.0
	var wet_bedding := 0
	var walls := 0
	var wedges := 0
	var wedge_spots := 0
	var wet_above := float(_c.get("wet_above", 0.5))
	for slot_id in shelter.slots:
		var kind := shelter.kind(slot_id)
		var items: Array = contents.get(slot_id, [])
		if kind == "wall" and not items.is_empty():
			walls += 1
		if kind == "wedge":
			wedge_spots += 1
			if not items.is_empty():
				wedges += 1
		for i in items.size():
			var m: String = items[i]
			var w: Array = wet.get(slot_id, [])
			var is_wet: bool = i < w.size() and float(w[i]) > wet_above
			heat += float(shelter.prop(m, "gives_heat"))
			if kind != "anchor" and kind != "wedge" and not is_wet:
				warm_points += float(shelter.prop(m, "warmth"))
			if kind == "bedding" and is_wet:
				wet_bedding += 1
	var bedding: int = contents.get("bedding", []).size()

	var t := {"wind_inside": inside, "leak": leak_, "wedged": float(wedges) / float(maxi(wedge_spots, 1))}
	t.warmth = float(air.get("air_warmth", 50)) \
		+ warm_points * float(_c.get("warmth_per_point", 6)) \
		+ heat * float(_c.get("lantern_heat_per_point", 9)) \
		+ sun * sun_heat \
		- inside * float(_c.get("wind_chill_per_point", 5)) \
		- leak_ * float(_c.get("leak_chill_per_point", 4))
	t.steadiness = float(air.get("air_steadiness", 60)) \
		+ bedding * float(_c.get("bedding_steadiness_each", 3)) \
		+ walls * float(_c.get("wall_steadiness_each", 2)) \
		+ wedges * float(_c.get("wedge_steadiness_each", 5)) \
		- inside * float(_c.get("wind_per_point", 16))
	t.dryness = float(air.get("air_dryness", 70)) \
		+ heat * float(_c.get("lantern_dryness_per_point", 5)) \
		- leak_ * float(_c.get("leak_dryness_per_point", 22)) \
		- wet_bedding * float(_c.get("wet_bedding_dryness_each", 8))
	for key in ["warmth", "dryness", "steadiness"]:
		t[key] = clampf(t[key], 0.0, 100.0)
	return t


## True when this phase, with the shelter as it is now, would push one of the egg's
## values clearly out of its comfy range (by more than "needs_change_margin"), so the
## player has to change something. Gusts count at full strength.
func would_upset(p: Dictionary, contents: Dictionary = {}) -> bool:
	return not problems_with(p, contents if not contents.is_empty() else shelter.contents).is_empty()


## The values (warmth/dryness/steadiness) this phase would push out of range with this
## shelter.
func problems_with(p: Dictionary, contents: Dictionary) -> Array:
	var wind := float(p.get("wind", 0.0)) + float(p.get("gusts", {}).get("strength", 0.0))
	var t := targets_for(p, wind, contents, {})
	var margin := float(_c.get("needs_change_margin", 3))
	var out := []
	for key in ["warmth", "dryness", "steadiness"]:
		var r: Array = Data.egg.ideal[key]
		if t[key] < float(r[0]) - margin or t[key] > float(r[1]) + margin:
			out.append(key)
	return out


func _wind_block_in(contents: Dictionary, slot_id: String) -> float:
	var total := 0.0
	for m in contents.get(slot_id, []):
		total += float(shelter.prop(m, "wind_block"))
	return total


func _wind_block(slot_id: String) -> float:
	var total := 0.0
	for m in shelter.contents.get(slot_id, []):
		total += float(shelter.prop(m, "wind_block"))
	return total


func _on_gust_peak(wind: float) -> void:
	if not running or wind < float(_c.get("blow_needs_wind", 3.5)):
		return
	var chance := float(_c.get("blow_chance", 0.7))
	for slot_id in shelter.slots:
		for i in range(shelter.contents[slot_id].size() - 1, -1, -1):
			if i >= shelter.contents[slot_id].size():
				continue  # already gone with something it rested on
			if shelter.can_blow(slot_id, shelter.contents[slot_id][i]) and randf() < chance:
				builder.blow_away(slot_id, i)


# --------------------------------------------------------------- drips through the roof

## Drops fall onto the egg while rain gets through: from under the roof if there is
## one, otherwise straight from the sky.
func _spawn_leak_drops(delta: float) -> void:
	if leak <= 0.0:
		_drop_debt = 0.0
		return
	_drop_debt += leak * float(_visuals.get("leak_drops_per_point", 4)) * delta
	while _drop_debt >= 1.0:
		_drop_debt -= 1.0
		_spawn_drop()


func _spawn_drop() -> void:
	var egg_entry: Dictionary = Data.layout.get("egg", {})
	var base := Data.layout_pos("egg")
	var egg_h := float(egg_entry.get("height", 660))
	var egg_w := egg_h * 0.75
	var top := base.y - egg_h * 0.98
	var dx := randf_range(-0.32, 0.32) * egg_w
	var land := Vector2(base.x + dx, top + pow(dx / (egg_w * 0.5), 2.0) * egg_h * 0.3 + 8.0)
	var start_y := -60.0
	if not shelter.contents.get("roof", []).is_empty():
		start_y = Data.vec2(shelter.slots.roof.pos).y - 30.0
	var drop := Sprite2D.new()
	drop.texture = _drop_tex
	var s := float(Data.layout.get("drop", {}).get("height", 64)) / _drop_tex.get_height() * randf_range(0.7, 1.0)
	drop.scale = Vector2.ONE * s
	drop.position = Vector2(land.x, start_y)
	effects_layer.add_child(drop)
	var fall := sqrt(maxf(land.y - start_y, 1.0) / 1800.0)
	var tw := drop.create_tween()
	tw.tween_property(drop, "position:y", land.y, fall).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(drop, "scale", Vector2(s * 1.6, s * 0.4), 0.08)
	tw.parallel().tween_property(drop, "modulate:a", 0.0, 0.15)
	tw.tween_callback(drop.queue_free)
