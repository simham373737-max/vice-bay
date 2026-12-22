class_name PauseMenu
extends PanelContainer

## Minimalist translucent glass Pause/Settings menu housing Time, Weather,
## Vice Radio toggle, Camera Close/Wide, Graphics Preset, Respawn, and Reset Save.

signal respawn_requested

var _time_btn: Button = null
var _weather_btn: Button = null
var _radio_btn: Button = null
var _cam_btn: Button = null
var _preset_btn: Button = null
var _mute_btn: Button = null


func _ready() -> void:
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()


func _build_ui() -> void:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.04, 0.16, 0.88)
	style.border_color = Color(0.18, 0.92, 1.0, 0.55)
	style.border_width_left = 2
	style.border_width_right = 2
	style.border_width_top = 2
	style.border_width_bottom = 2
	style.corner_radius_top_left = 18
	style.corner_radius_top_right = 18
	style.corner_radius_bottom_left = 18
	style.corner_radius_bottom_right = 18
	style.content_margin_left = 22.0
	style.content_margin_right = 22.0
	style.content_margin_top = 18.0
	style.content_margin_bottom = 18.0
	add_theme_stylebox_override("panel", style)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	add_child(vbox)

	var title: Label = Label.new()
	title.text = "VICE BAY · SETTINGS"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", Color(1.0, 0.42, 0.78))
	vbox.add_child(title)

	var resume: Button = _make_btn("RESUME", func() -> void:
		GameState.set_paused(false)
		visible = false
	)
	vbox.add_child(resume)

	_time_btn = _make_btn("", func() -> void:
		GameState.set_time_preset((GameState.time_preset + 1) % GameState.TIME_NAMES.size())
		_refresh_labels()
	)
	vbox.add_child(_time_btn)

	_weather_btn = _make_btn("", func() -> void:
		GameState.set_weather_rain(not GameState.is_rain)
		_refresh_labels()
	)
	vbox.add_child(_weather_btn)

	_preset_btn = _make_btn("", func() -> void:
		GameState.set_graphics_preset((GameState.graphics_preset + 1) % GameState.PRESET_NAMES.size())
		SaveManager.save_game()
		_refresh_labels()
	)
	vbox.add_child(_preset_btn)

	_cam_btn = _make_btn("", func() -> void:
		GameState.set_camera_wide(not GameState.camera_wide)
		SaveManager.save_game()
		_refresh_labels()
	)
	vbox.add_child(_cam_btn)

	_radio_btn = _make_btn("", func() -> void:
		GameState.set_radio_enabled(not GameState.radio_enabled)
		SaveManager.save_game()
		_refresh_labels()
	)
	vbox.add_child(_radio_btn)

	_mute_btn = _make_btn("", func() -> void:
		GameState.audio_muted = not GameState.audio_muted
		SaveManager.save_game()
		_refresh_labels()
	)
	vbox.add_child(_mute_btn)

	vbox.add_child(_make_btn("RESPAWN AT OCEAN DRIVE", func() -> void:
		respawn_requested.emit()
		GameState.set_paused(false)
		visible = false
	))

	vbox.add_child(_make_btn("RESET SAVE", func() -> void:
		SaveManager.reset_save()
		_refresh_labels()
	))

	_refresh_labels()


func toggle() -> void:
	var new_p: bool = not GameState.is_paused
	GameState.set_paused(new_p)
	visible = new_p
	if visible:
		_refresh_labels()


func _refresh_labels() -> void:
	if _time_btn != null:
		_time_btn.text = "TIME: %s" % GameState.TIME_NAMES[GameState.time_preset]
	if _weather_btn != null:
		_weather_btn.text = "WEATHER: %s" % ("NEON RAIN" if GameState.is_rain else "CLEAR")
	if _preset_btn != null:
		_preset_btn.text = "GRAPHICS: %s" % GameState.PRESET_NAMES[GameState.graphics_preset]
	if _cam_btn != null:
		_cam_btn.text = "CAMERA: %s" % ("WIDE" if GameState.camera_wide else "CLOSE")
	if _radio_btn != null:
		_radio_btn.text = "VICE RADIO: %s" % ("ON" if GameState.radio_enabled else "OFF")
	if _mute_btn != null:
		_mute_btn.text = "AUDIO: %s" % ("MUTED" if GameState.audio_muted else "ON")


func _make_btn(txt: String, cb: Callable) -> Button:
	var b: Button = Button.new()
	b.text = txt
	b.custom_minimum_size = Vector2(276.0, 40.0)
	b.add_theme_font_size_override("font_size", 15)
	b.add_theme_color_override("font_color", Color(0.98, 0.96, 1.0))
	var normal: StyleBoxFlat = StyleBoxFlat.new()
	normal.bg_color = Color(0.14, 0.10, 0.28, 0.85)
	normal.border_color = Color(0.24, 0.90, 1.0, 0.45)
	normal.border_width_left = 1
	normal.border_width_right = 1
	normal.border_width_top = 1
	normal.border_width_bottom = 1
	normal.corner_radius_top_left = 10
	normal.corner_radius_top_right = 10
	normal.corner_radius_bottom_left = 10
	normal.corner_radius_bottom_right = 10
	var hover: StyleBoxFlat = normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.24, 0.16, 0.44, 0.95)
	hover.border_color = Color(1.0, 0.36, 0.78, 0.85)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", hover)
	b.pressed.connect(cb)
	return b
