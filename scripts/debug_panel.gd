extends CanvasLayer
## Developer panel: the weather phase (with skip and pause), the shelter maths live,
## and sliders for the egg's three hidden values. While the weather runs it keeps
## pulling the values toward its targets; pause it to try reactions with the sliders.
## Toggle with the key in data/settings.json (F1) or a three-finger tap.
## Not for players; it is the only text on screen.

const VALUES := ["warmth", "dryness", "steadiness"]

@export var state: EggState
@export var egg: Egg
@export var shelter: Shelter
@export var weather: Weather
@export var climate: Climate
@export var hints: Hints
@export var session_log: SessionLog
@export var hatching: Hatching
@export var sky_clock: SkyClock
@export var try_again: TryAgain
@export var timeline: Timeline

var _sliders := {}
var _value_labels := {}
var _status_labels := {}
var _phase_label: Label
var _pause_button: Button
var _readout: Label
var _toggle_key: Key = KEY_F1
var _touches := {}
var _tap_armed := true


func _ready() -> void:
	layer = 100
	var key_name := str(Data.settings.get("debug_key", "F1"))
	var code := OS.find_keycode_from_string(key_name)
	if code != KEY_NONE:
		_toggle_key = code
	_build()
	visible = false


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == _toggle_key:
		_toggle()
	elif event is InputEventScreenTouch:
		if event.pressed:
			_touches[event.index] = true
			if _touches.size() >= 3 and _tap_armed:
				_tap_armed = false
				_toggle()
		else:
			_touches.erase(event.index)
			if _touches.is_empty():
				_tap_armed = true


func _process(_delta: float) -> void:
	if not visible:
		return
	for value_name in VALUES:
		var v := float(state.get(value_name))
		_sliders[value_name].set_value_no_signal(v)
		_value_labels[value_name].text = str(roundi(v))
		var ideal: Array = Data.egg.ideal[value_name]
		var status: Label = _status_labels[value_name]
		if egg.is_ideal(value_name):
			status.text = "good"
			status.modulate = Color("#9BE59B")
		else:
			status.text = "too low" if v < float(ideal[0]) else "too high"
			status.modulate = Color("#FFB08A")
	_phase_label.text = "phase: %s   %ds left%s" % [weather.phase_id(), ceili(weather.time_left),
		"   (paused)" if weather.paused else ""]
	_pause_button.text = "weather: paused" if weather.paused else "weather: running"
	var t := climate.targets
	_readout.text = ("time %02d:%02d   " % [int(sky_clock.time_of_day()), int(fmod(sky_clock.time_of_day(), 1.0) * 60.0)] + "wind %.1f%s   inside walls %.1f   rain %.1f   leak %.1f%s\n" +
		"targets   warmth %d   dryness %d   steadiness %d\n" +
		"egg shows   warmth %d   dryness %d   steadiness %d   happy %d%%\n" +
		"bar: %d%%   tray: %s   hint in %ds (last: %s)\n\nbuilt:\n%s\n\nlog: %s") % [
		weather.wind_now, " (gust)" if weather.gust_now > 0.3 else "", climate.wind_inside,
		weather.now.get("rain", 0.0), climate.leak, "  rain on egg!" if state.rained_on else "",
		roundi(t.warmth), roundi(t.dryness), roundi(t.steadiness),
		roundi(egg.shown.warmth), roundi(egg.shown.dryness), roundi(egg.shown.steadiness),
		roundi(egg.happiness * 100.0),
		roundi(timeline.progress * 100.0),
		Data.settings.get("tray_mode", "all"), ceili(hints.seconds_to_next()),
		hints.last_hint if hints.last_hint != "" else "-", shelter.summary(), session_log.full_path()]


func _toggle() -> void:
	visible = not visible


func _on_slider(value: float, value_name: String) -> void:
	state.set(value_name, value)


func _build() -> void:
	var panel := PanelContainer.new()
	panel.position = Vector2(32, 32)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.12, 0.09, 0.16, 0.85)
	style.set_corner_radius_all(24)
	style.set_content_margin_all(28)
	panel.add_theme_stylebox_override("panel", style)
	var theme := Theme.new()
	theme.default_font_size = 34
	var track := StyleBoxFlat.new()
	track.bg_color = Color(1, 1, 1, 0.25)
	track.set_corner_radius_all(8)
	track.content_margin_top = 8
	track.content_margin_bottom = 8
	theme.set_stylebox("slider", "HSlider", track)
	panel.theme = theme
	add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	panel.add_child(box)

	var weather_row := HBoxContainer.new()
	weather_row.add_theme_constant_override("separation", 20)
	_phase_label = Label.new()
	_phase_label.custom_minimum_size.x = 620
	var skip := Button.new()
	skip.text = "skip phase"
	skip.custom_minimum_size = Vector2(220, 72)
	skip.pressed.connect(func() -> void: weather.next_phase())
	_pause_button = Button.new()
	_pause_button.custom_minimum_size = Vector2(300, 72)
	_pause_button.pressed.connect(func() -> void:
		weather.paused = not weather.paused
		climate.running = not weather.paused)
	weather_row.add_child(_phase_label)
	weather_row.add_child(skip)
	weather_row.add_child(_pause_button)
	var hatch := Button.new()
	hatch.text = "hatch now"
	hatch.custom_minimum_size = Vector2(220, 72)
	hatch.pressed.connect(func() -> void: hatching.start())
	weather_row.add_child(hatch)
	var doze := Button.new()
	doze.text = "doze off"
	doze.custom_minimum_size = Vector2(200, 72)
	doze.pressed.connect(func() -> void: try_again.start())
	weather_row.add_child(doze)
	box.add_child(weather_row)

	for value_name in VALUES:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 20)
		var label := Label.new()
		label.text = value_name
		label.custom_minimum_size.x = 220
		var slider := HSlider.new()
		slider.min_value = 0
		slider.max_value = 100
		slider.step = 1
		slider.custom_minimum_size = Vector2(560, 64)
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slider.value_changed.connect(_on_slider.bind(value_name))
		var value_label := Label.new()
		value_label.custom_minimum_size.x = 80
		value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		var ideal: Array = Data.egg.ideal[value_name]
		var status_label := Label.new()
		status_label.custom_minimum_size.x = 160
		status_label.tooltip_text = "ideal %d–%d" % [ideal[0], ideal[1]]
		row.add_child(label)
		row.add_child(slider)
		row.add_child(value_label)
		row.add_child(status_label)
		box.add_child(row)
		_sliders[value_name] = slider
		_value_labels[value_name] = value_label
		_status_labels[value_name] = status_label

	_readout = Label.new()
	_readout.add_theme_font_size_override("font_size", 28)
	_readout.modulate = Color(1, 1, 1, 0.75)
	box.add_child(_readout)
