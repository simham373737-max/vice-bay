class_name HUDController
extends CanvasLayer

## Safe-area-aware minimalist glass HUD for VICE BAY.
## Hosts the live Title Screen overlay (Graphics Preset selector + PLAY button),
## bottom-left RadarMinimap, speed pill, Wanted stars, tiny health arc, race timer,
## top-corner Menu (≡) icon, touch controls, and PauseMenu.

@export var police_ai_path: NodePath
@export var race_manager_path: NodePath

var _title_root: Control = null
var _hud_root: Control = null
var _speed_label: Label = null
var _wanted_label: Label = null
var _health_bar: ProgressBar = null
var _race_label: Label = null
var _toast_label: Label = null
var _toast_timer: float = 0.0
var _pause_menu: PauseMenu = null
var _preset_buttons: Array[Button] = []

signal respawn_requested


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_hud()
	GameState.wanted_changed.connect(_on_wanted_changed)
	GameState.health_changed.connect(_on_health_changed)
	GameState.race_updated.connect(_on_race_updated)
	GameState.notification_posted.connect(_on_notification)
	GameState.game_started.connect(_on_game_started)


func _build_hud() -> void:
	var safe: Rect2i = DisplayServer.get_display_safe_area()
	var pad_x: float = maxf(18.0, float(safe.position.x) + 8.0)
	var pad_y: float = maxf(14.0, float(safe.position.y) + 6.0)

	# --- Active Gameplay HUD Root ---
	_hud_root = Control.new()
	_hud_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.visible = false
	add_child(_hud_root)

	# Touch Controls layer
	var tc: TouchControls = TouchControls.new()
	_hud_root.add_child(tc)

	# Bottom-left circular rotating radar minimap
	var radar: RadarMinimap = RadarMinimap.new()
	radar.police_ai_path = police_ai_path
	radar.race_manager_path = race_manager_path
	radar.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	radar.offset_left = pad_x
	radar.offset_right = pad_x + 148.0
	radar.offset_top = -pad_y - 148.0
	radar.offset_bottom = -pad_y
	_hud_root.add_child(radar)

	# Translucent speed pill + tiny health bar above minimap
	var pill: PanelContainer = _make_glass_panel()
	pill.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	pill.offset_left = pad_x + 158.0
	pill.offset_right = pad_x + 286.0
	pill.offset_top = -pad_y - 68.0
	pill.offset_bottom = -pad_y - 10.0
	_hud_root.add_child(pill)

	var pv: VBoxContainer = VBoxContainer.new()
	pill.add_child(pv)
	_speed_label = Label.new()
	_speed_label.text = "0 KM/H"
	_speed_label.add_theme_font_size_override("font_size", 18)
	_speed_label.add_theme_color_override("font_color", Color(0.95, 0.98, 1.0))
	pv.add_child(_speed_label)

	_health_bar = ProgressBar.new()
	_health_bar.min_value = 0.0
	_health_bar.max_value = 100.0
	_health_bar.value = 100.0
	_health_bar.show_percentage = false
	_health_bar.custom_minimum_size = Vector2(0.0, 6.0)
	pv.add_child(_health_bar)

	# Top-right compact Wanted stars + Menu (≡) button
	var top_bar: HBoxContainer = HBoxContainer.new()
	top_bar.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	top_bar.offset_left = -260.0 - pad_x
	top_bar.offset_right = -pad_x
	top_bar.offset_top = pad_y
	top_bar.offset_bottom = pad_y + 44.0
	top_bar.alignment = BoxContainer.ALIGNMENT_END
	top_bar.add_theme_constant_override("separation", 12)
	_hud_root.add_child(top_bar)

	_wanted_label = Label.new()
	_wanted_label.text = ""
	_wanted_label.add_theme_font_size_override("font_size", 22)
	_wanted_label.add_theme_color_override("font_color", Color(1.0, 0.80, 0.24))
	top_bar.add_child(_wanted_label)

	var menu_btn: Button = Button.new()
	menu_btn.text = "≡"
	menu_btn.custom_minimum_size = Vector2(46.0, 42.0)
	menu_btn.pressed.connect(func() -> void: _pause_menu.toggle())
	top_bar.add_child(menu_btn)

	# Top-left race split timer pill
	_race_label = Label.new()
	_race_label.position = Vector2(pad_x, pad_y + 4.0)
	_race_label.text = ""
	_race_label.add_theme_font_size_override("font_size", 18)
	_race_label.add_theme_color_override("font_color", Color(0.18, 0.96, 1.0))
	_hud_root.add_child(_race_label)

	# Subtle top-center notification toast
	_toast_label = Label.new()
	_toast_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast_label.offset_left = -220.0
	_toast_label.offset_right = 220.0
	_toast_label.offset_top = pad_y + 48.0
	_toast_label.offset_bottom = pad_y + 84.0
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.add_theme_font_size_override("font_size", 18)
	_toast_label.add_theme_color_override("font_color", Color(1.0, 0.44, 0.82))
	_hud_root.add_child(_toast_label)

	# Pause Menu (centered)
	_pause_menu = PauseMenu.new()
	_pause_menu.set_anchors_preset(Control.PRESET_CENTER)
	_pause_menu.offset_left = -155.0
	_pause_menu.offset_right = 155.0
	_pause_menu.offset_top = -225.0
	_pause_menu.offset_bottom = 225.0
	_pause_menu.respawn_requested.connect(func() -> void: respawn_requested.emit())
	add_child(_pause_menu)

	# --- Title Screen Overlay over Live Sunset Ocean Drive Vista ---
	_title_root = Control.new()
	_title_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_title_root)

	var tbox: VBoxContainer = VBoxContainer.new()
	tbox.set_anchors_preset(Control.PRESET_CENTER)
	tbox.offset_left = -190.0
	tbox.offset_right = 190.0
	tbox.offset_top = -120.0
	tbox.offset_bottom = 130.0
	tbox.alignment = BoxContainer.ALIGNMENT_CENTER
	tbox.add_theme_constant_override("separation", 16)
	_title_root.add_child(tbox)

	var logo: Label = Label.new()
	logo.text = "VICE BAY"
	logo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	logo.add_theme_font_size_override("font_size", 56)
	logo.add_theme_color_override("font_color", Color(1.0, 0.88, 0.78))
	tbox.add_child(logo)

	var preset_row: HBoxContainer = HBoxContainer.new()
	preset_row.alignment = BoxContainer.ALIGNMENT_CENTER
	preset_row.add_theme_constant_override("separation", 8)
	tbox.add_child(preset_row)

	for i: int in range(GameState.PRESET_NAMES.size()):
		var p_name: String = GameState.PRESET_NAMES[i]
		var idx: int = i
		var pb: Button = Button.new()
		pb.text = p_name
		pb.custom_minimum_size = Vector2(106.0, 36.0)
		pb.pressed.connect(func() -> void:
			GameState.set_graphics_preset(idx)
			SaveManager.save_game()
			_update_preset_highlight()
		)
		preset_row.add_child(pb)
		_preset_buttons.append(pb)
	_update_preset_highlight()

	var play_btn: Button = Button.new()
	play_btn.text = "PLAY"
	play_btn.custom_minimum_size = Vector2(220.0, 52.0)
	play_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	play_btn.pressed.connect(func() -> void: GameState.start_game())
	tbox.add_child(play_btn)


func _unhandled_input(event: InputEvent) -> void:
	if GameState.has_started and event.is_action_pressed("action_pause"):
		_pause_menu.toggle()


func _process(delta: float) -> void:
	if _speed_label != null:
		_speed_label.text = "%d KM/H" % int(roundf(GameState.vehicle_speed_kmh)) if GameState.is_driving else "ON FOOT"
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0 and _toast_label != null:
			_toast_label.text = ""


func _on_game_started() -> void:
	if _title_root != null:
		_title_root.visible = false
	if _hud_root != null:
		_hud_root.visible = true


func _on_wanted_changed(stars: int) -> void:
	if _wanted_label != null:
		_wanted_label.text = "★".repeat(stars)


func _on_health_changed(val: float, max_val: float) -> void:
	if _health_bar != null:
		_health_bar.max_value = max_val
		_health_bar.value = val


func _on_race_updated(active: bool, cp: int, total: int, elapsed: float, _best: float) -> void:
	if _race_label != null:
		_race_label.text = ("CP %d/%d · %.1fs" % [cp, total, elapsed]) if active else ""


func _on_notification(text: String) -> void:
	if _toast_label != null:
		_toast_label.text = text
		_toast_timer = 2.6


func _update_preset_highlight() -> void:
	for i: int in range(_preset_buttons.size()):
		_preset_buttons[i].modulate = Color(0.24, 1.0, 1.0) if i == GameState.graphics_preset else Color(0.82, 0.82, 0.88)


func _make_glass_panel() -> PanelContainer:
	var p: PanelContainer = PanelContainer.new()
	var s: StyleBoxFlat = StyleBoxFlat.new()
	s.bg_color = Color(0.06, 0.05, 0.16, 0.60)
	s.border_color = Color(0.24, 0.90, 1.0, 0.45)
	s.border_width_left = 1
	s.border_width_right = 1
	s.border_width_top = 1
	s.border_width_bottom = 1
	s.corner_radius_top_left = 12
	s.corner_radius_top_right = 12
	s.corner_radius_bottom_left = 12
	s.corner_radius_bottom_right = 12
	s.content_margin_left = 12.0
	s.content_margin_right = 12.0
	s.content_margin_top = 6.0
	s.content_margin_bottom = 6.0
	p.add_theme_stylebox_override("panel", s)
	return p
