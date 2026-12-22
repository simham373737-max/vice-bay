class_name HUDController
extends CanvasLayer

## Safe-area-aware minimalist neo-noir glass HUD for VICE BAY.
## Hosts the live Title Screen overlay (Graphics Preset selector + PLAY button),
## bottom-left RadarMinimap, styled speed pill + glowing health bar, Wanted stars,
## race split timer, top-right glowing Menu (≡) button, TouchControls, and PauseMenu.

@export var police_ai_path: NodePath
@export var race_manager_path: NodePath

var _title_root: Control = null
var _hud_root: Control = null
var _speed_label: Label = null
var _mode_label: Label = null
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
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var margins: Vector4 = GameState.get_safe_margins(vp)
	var pad_l: float = margins.x
	var pad_t: float = margins.y
	var pad_r: float = margins.z
	var pad_b: float = margins.w

	# --- Active Gameplay HUD Root ---
	_hud_root = Control.new()
	_hud_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.visible = false
	add_child(_hud_root)

	# Touch Controls layer (full-left-half floating analog joystick + right buttons)
	var tc: TouchControls = TouchControls.new()
	_hud_root.add_child(tc)

	# Bottom-left circular rotating radar minimap
	var radar: RadarMinimap = RadarMinimap.new()
	radar.police_ai_path = police_ai_path
	radar.race_manager_path = race_manager_path
	radar.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	radar.offset_left = pad_l
	radar.offset_right = pad_l + 144.0
	radar.offset_top = -pad_b - 144.0
	radar.offset_bottom = -pad_b
	_hud_root.add_child(radar)

	# Sleek translucent speed pill + styled health bar beside minimap
	var pill: PanelContainer = _make_glass_panel(Color(0.06, 0.04, 0.16, 0.72), Color(0.20, 0.92, 1.0, 0.55), 14)
	pill.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	pill.offset_left = pad_l + 154.0
	pill.offset_right = pad_l + 296.0
	pill.offset_top = -pad_b - 76.0
	pill.offset_bottom = -pad_b - 8.0
	_hud_root.add_child(pill)

	var pv: VBoxContainer = VBoxContainer.new()
	pv.add_theme_constant_override("separation", 4)
	pill.add_child(pv)

	_mode_label = Label.new()
	_mode_label.text = "ON FOOT"
	_mode_label.add_theme_font_size_override("font_size", 11)
	_mode_label.add_theme_color_override("font_color", Color(0.32, 0.96, 1.0, 0.9))
	pv.add_child(_mode_label)

	_speed_label = Label.new()
	_speed_label.text = "VICE BAY"
	_speed_label.add_theme_font_size_override("font_size", 20)
	_speed_label.add_theme_color_override("font_color", Color(1.0, 0.98, 1.0))
	pv.add_child(_speed_label)

	_health_bar = ProgressBar.new()
	_health_bar.min_value = 0.0
	_health_bar.max_value = 100.0
	_health_bar.value = 100.0
	_health_bar.show_percentage = false
	_health_bar.custom_minimum_size = Vector2(0.0, 7.0)
	var hb_bg: StyleBoxFlat = StyleBoxFlat.new()
	hb_bg.bg_color = Color(0.14, 0.08, 0.24, 0.9)
	hb_bg.corner_radius_top_left = 4
	hb_bg.corner_radius_top_right = 4
	hb_bg.corner_radius_bottom_left = 4
	hb_bg.corner_radius_bottom_right = 4
	var hb_fill: StyleBoxFlat = StyleBoxFlat.new()
	hb_fill.bg_color = Color(0.16, 0.94, 0.68, 0.98)
	hb_fill.corner_radius_top_left = 4
	hb_fill.corner_radius_top_right = 4
	hb_fill.corner_radius_bottom_left = 4
	hb_fill.corner_radius_bottom_right = 4
	_health_bar.add_theme_stylebox_override("background", hb_bg)
	_health_bar.add_theme_stylebox_override("fill", hb_fill)
	pv.add_child(_health_bar)

	# Top-right compact Wanted stars + Styled glowing Menu (≡) button
	var top_bar: HBoxContainer = HBoxContainer.new()
	top_bar.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	top_bar.offset_left = -280.0 - pad_r
	top_bar.offset_right = -pad_r
	top_bar.offset_top = pad_t
	top_bar.offset_bottom = pad_t + 50.0
	top_bar.alignment = BoxContainer.ALIGNMENT_END
	top_bar.add_theme_constant_override("separation", 12)
	_hud_root.add_child(top_bar)

	_wanted_label = Label.new()
	_wanted_label.text = ""
	_wanted_label.add_theme_font_size_override("font_size", 24)
	_wanted_label.add_theme_color_override("font_color", Color(1.0, 0.80, 0.24))
	top_bar.add_child(_wanted_label)

	var menu_btn: Button = _make_styled_button("≡", Color(0.08, 0.06, 0.20, 0.78), Color(0.22, 0.94, 1.0, 0.82), 14, 24)
	menu_btn.custom_minimum_size = Vector2(54.0, 48.0)
	menu_btn.pressed.connect(func() -> void: _pause_menu.toggle())
	top_bar.add_child(menu_btn)

	# Top-left race split timer pill
	_race_label = Label.new()
	_race_label.position = Vector2(pad_l + 6.0, pad_t + 8.0)
	_race_label.text = ""
	_race_label.add_theme_font_size_override("font_size", 20)
	_race_label.add_theme_color_override("font_color", Color(0.20, 0.98, 1.0))
	_hud_root.add_child(_race_label)

	# Top-center notification toast
	_toast_label = Label.new()
	_toast_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast_label.offset_left = -240.0
	_toast_label.offset_right = 240.0
	_toast_label.offset_top = pad_t + 52.0
	_toast_label.offset_bottom = pad_t + 90.0
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.add_theme_font_size_override("font_size", 20)
	_toast_label.add_theme_color_override("font_color", Color(1.0, 0.42, 0.84))
	_hud_root.add_child(_toast_label)

	# Pause Menu (centered)
	_pause_menu = PauseMenu.new()
	_pause_menu.set_anchors_preset(Control.PRESET_CENTER)
	_pause_menu.offset_left = -165.0
	_pause_menu.offset_right = 165.0
	_pause_menu.offset_top = -238.0
	_pause_menu.offset_bottom = 238.0
	_pause_menu.respawn_requested.connect(func() -> void: respawn_requested.emit())
	add_child(_pause_menu)

	# --- Title Screen Overlay over Live Sunset Ocean Drive Vista ---
	_title_root = Control.new()
	_title_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_title_root)

	var tbox: VBoxContainer = VBoxContainer.new()
	tbox.set_anchors_preset(Control.PRESET_CENTER)
	tbox.offset_left = -210.0
	tbox.offset_right = 210.0
	tbox.offset_top = -132.0
	tbox.offset_bottom = 132.0
	tbox.alignment = BoxContainer.ALIGNMENT_CENTER
	tbox.add_theme_constant_override("separation", 18)
	_title_root.add_child(tbox)

	var logo: Label = Label.new()
	logo.text = "VICE BAY"
	logo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	logo.add_theme_font_size_override("font_size", 62)
	logo.add_theme_color_override("font_color", Color(1.0, 0.92, 0.84))
	tbox.add_child(logo)

	var preset_row: HBoxContainer = HBoxContainer.new()
	preset_row.alignment = BoxContainer.ALIGNMENT_CENTER
	preset_row.add_theme_constant_override("separation", 10)
	tbox.add_child(preset_row)

	for i: int in range(GameState.PRESET_NAMES.size()):
		var p_name: String = GameState.PRESET_NAMES[i]
		var idx: int = i
		var pb: Button = _make_styled_button(p_name, Color(0.08, 0.05, 0.20, 0.72), Color(0.32, 0.94, 1.0, 0.55), 12, 14)
		pb.custom_minimum_size = Vector2(114.0, 40.0)
		pb.pressed.connect(func() -> void:
			GameState.set_graphics_preset(idx)
			SaveManager.save_game()
			_update_preset_highlight()
		)
		preset_row.add_child(pb)
		_preset_buttons.append(pb)
	_update_preset_highlight()

	var play_btn: Button = _make_styled_button("PLAY", Color(0.96, 0.16, 0.58, 0.90), Color(1.0, 0.72, 0.90, 0.95), 26, 20)
	play_btn.custom_minimum_size = Vector2(236.0, 56.0)
	play_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	play_btn.pressed.connect(func() -> void: GameState.start_game())
	tbox.add_child(play_btn)


func _unhandled_input(event: InputEvent) -> void:
	if GameState.has_started and event.is_action_pressed("action_pause"):
		_pause_menu.toggle()


func _process(delta: float) -> void:
	if _mode_label != null and _speed_label != null:
		if GameState.is_driving:
			_mode_label.text = "SPEED"
			_speed_label.text = "%d KM/H" % int(roundf(GameState.vehicle_speed_kmh))
		else:
			_mode_label.text = "SPRINT" if GameState.is_sprint_held() else "ON FOOT"
			_speed_label.text = TerrainHeight.get_district(
				GameState.active_player.global_position.x if GameState.active_player != null else 0.0,
				GameState.active_player.global_position.z if GameState.active_player != null else 0.0
			).to_upper().substr(0, 11)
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
		var active: bool = i == GameState.graphics_preset
		_preset_buttons[i].modulate = Color(0.32, 1.0, 1.0) if active else Color(0.78, 0.78, 0.86)


func _make_glass_panel(bg: Color, border: Color, radius: int) -> PanelContainer:
	var p: PanelContainer = PanelContainer.new()
	var s: StyleBoxFlat = StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.border_width_left = 2
	s.border_width_right = 2
	s.border_width_top = 2
	s.border_width_bottom = 2
	s.corner_radius_top_left = radius
	s.corner_radius_top_right = radius
	s.corner_radius_bottom_left = radius
	s.corner_radius_bottom_right = radius
	s.content_margin_left = 12.0
	s.content_margin_right = 12.0
	s.content_margin_top = 6.0
	s.content_margin_bottom = 8.0
	p.add_theme_stylebox_override("panel", s)
	return p


func _make_styled_button(txt: String, bg: Color, border: Color, radius: int, font_size: int) -> Button:
	var b: Button = Button.new()
	b.text = txt
	b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_color_override("font_color", Color(1.0, 0.98, 1.0))
	var normal: StyleBoxFlat = StyleBoxFlat.new()
	normal.bg_color = bg
	normal.border_color = border
	normal.border_width_left = 2
	normal.border_width_right = 2
	normal.border_width_top = 2
	normal.border_width_bottom = 2
	normal.corner_radius_top_left = radius
	normal.corner_radius_top_right = radius
	normal.corner_radius_bottom_left = radius
	normal.corner_radius_bottom_right = radius
	var pressed: StyleBoxFlat = normal.duplicate() as StyleBoxFlat
	pressed.bg_color = bg.lightened(0.22)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", pressed)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("focus", pressed)
	return b
