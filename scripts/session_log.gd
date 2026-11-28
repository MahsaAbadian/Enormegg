class_name SessionLog
extends Node
## Writes one JSON file per play session to user://logs/ for playtest notes:
## the egg's values every "log_values_every" seconds (data/settings.json), weather
## phases, items placed, returned, blown away and fallen off, hints, rain repeats, success, hatching, try-agains and reset.
## Every event has "t" (seconds since the session started) and "clock" (local time).
## The file is rewritten after each event, so it's complete even if the app is killed.

@export var state: EggState
@export var egg: Egg
@export var weather: Weather
@export var climate: Climate
@export var builder: Builder
@export var hints: Hints
@export var reset_button: ResetButton
@export var hatching: Hatching
@export var try_again: TryAgain

var path := ""   ## res-style path, e.g. user://logs/session_2026-11-25_14-03-12.json

var _data := {}
var _start_ms := 0
var _values_wait := 0.0


func _ready() -> void:
	_start_ms = Time.get_ticks_msec()
	DirAccess.make_dir_recursive_absolute("user://logs")
	var stamp := Time.get_datetime_string_from_system(false, true).replace(":", "-").replace(" ", "_")
	path = "user://logs/session_%s.json" % stamp
	_data = {
		"game": "Enormegg",
		"started": Time.get_datetime_string_from_system(false, true),
		"settings": {"art_set": Data.settings.get("art_set", ""), "tray_mode": Data.settings.get("tray_mode", "")},
		"ideal": Data.egg.get("ideal", {}),
		"events": [],
	}
	weather.phase_changed.connect(func(id: String) -> void: add("phase", {"phase": id}))
	weather.succeeded.connect(func() -> void: add("success", _values()))
	weather.rain_repeated.connect(func() -> void: add("rain_repeat", _values()))
	builder.placed.connect(func(slot_id: String, id: String) -> void: add("place", {"item": id, "slot": slot_id}))
	builder.returned.connect(func(id: String) -> void: add("return", {"item": id}))
	builder.blown.connect(func(slot_id: String, id: String) -> void: add("blow_away", {"item": id, "slot": slot_id}))
	builder.fell.connect(func(slot_id: String, id: String) -> void: add("fell_off", {"item": id, "slot": slot_id}))
	hints.hinted.connect(func(id: String) -> void: add("hint", {"item": id}))
	hatching.started.connect(func() -> void: add("hatch_start", _values()))
	hatching.hatched.connect(func() -> void: add("hatched", {}))
	if try_again:
		try_again.dozed.connect(func() -> void: add("try_again", _values().merged({"lives_left": try_again.lives_left - 1})))
		try_again.game_over.connect(func() -> void: add("game_over", _values()))
	reset_button.resetting.connect(func() -> void: add("reset", {}))
	add("session_start", _values().merged({"egg_kind": Data.egg_kind}))


func _process(delta: float) -> void:
	_values_wait -= delta
	if _values_wait <= 0.0:
		_values_wait = float(Data.settings.get("log_values_every", 5))
		add("values", _values())


func add(type: String, fields: Dictionary) -> void:
	var event := {"t": snappedf((Time.get_ticks_msec() - _start_ms) / 1000.0, 0.1),
		"clock": Time.get_time_string_from_system(), "type": type}
	event.merge(fields)
	_data.events.append(event)
	_write()


func full_path() -> String:
	return ProjectSettings.globalize_path(path)


func _values() -> Dictionary:
	return {
		"warmth": snappedf(state.warmth, 0.1),
		"dryness": snappedf(state.dryness, 0.1),
		"steadiness": snappedf(state.steadiness, 0.1),
		"happy": snappedf(egg.happiness, 0.01),
		"phase": weather.phase_id(),
		"wind": snappedf(weather.wind_now, 0.1),
		"rain": snappedf(float(weather.now.get("rain", 0.0)), 0.1),
		"leak": snappedf(climate.leak, 0.1),
	}


func _write() -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_error("Can't write the session log: " + path)
		return
	f.store_string(JSON.stringify(_data, "  ", false))
	f.close()
