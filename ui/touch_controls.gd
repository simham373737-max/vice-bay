class_name TouchControls
extends Control

## Ultra-simple minimalist mobile touch controls:
## 1. Left floating thumbstick (walk/swim on foot, steer + throttle/brake while driving)
## 2. Right-side 2 circular translucent glass buttons: DRIFT/JUMP and contextual ACTION.

var _stick_touch_id: int = -1
var _stick_origin: Vector2 = Vector2.ZERO
var _stick_knob: Vector2 = Vector2.ZERO
var _stick_radius: float = 68.0

var _drift_touch_id: int = -1
var _action_touch_id: int = -1

var _drift_center: Vector2 = Vector2.ZERO
var _action_center: Vector2 = Vector2.ZERO
var _btn_radius: float = 52.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	GameState.action_context_changed.connect(func(_l: String, _a: bool) -> void: queue_redraw())
	GameState.mode_changed.connect(func(_d: bool) -> void: queue_redraw())


func _process(_delta: float) -> void:
	var safe: Rect2i = DisplayServer.get_display_safe_area()
	var right_pad: float = maxf(24.0, float(safe.position.x) + 12.0)
	var bot_pad: float = maxf(24.0, 24.0)
	_drift_center = Vector2(size.x - right_pad - 62.0, size.y - bot_pad - 68.0)
	_action_center = Vector2(size.x - right_pad - 186.0, size.y - bot_pad - 54.0)
	queue_redraw()


func _input(event: InputEvent) -> void:
	if not GameState.has_started or GameState.is_paused:
		return

	if event is InputEventScreenTouch:
		var te: InputEventScreenTouch = event as InputEventScreenTouch
		var p: Vector2 = te.position
		if te.pressed:
			if p.distance_to(_drift_center) <= _btn_radius + 18.0 and _drift_touch_id == -1:
				_drift_touch_id = te.index
				GameState.touch_drift_held = true
				return
			if p.distance_to(_action_center) <= _btn_radius + 18.0 and _action_touch_id == -1:
				_action_touch_id = te.index
				GameState.touch_action_just_pressed = true
				return
			# Left half spawns floating thumbstick
			if p.x < size.x * 0.48 and _stick_touch_id == -1:
				_stick_touch_id = te.index
				_stick_origin = p
				_stick_knob = p
				GameState.touch_move = Vector2.ZERO
		else:
			if te.index == _stick_touch_id:
				_stick_touch_id = -1
				GameState.touch_move = Vector2.ZERO
			elif te.index == _drift_touch_id:
				_drift_touch_id = -1
				GameState.touch_drift_held = false
				GameState.touch_drift_just_released = true
			elif te.index == _action_touch_id:
				_action_touch_id = -1

	elif event is InputEventScreenDrag:
		var de: InputEventScreenDrag = event as InputEventScreenDrag
		if de.index == _stick_touch_id:
			var delta_v: Vector2 = de.position - _stick_origin
			if delta_v.length() > _stick_radius:
				delta_v = delta_v.normalized() * _stick_radius
			_stick_knob = _stick_origin + delta_v
			GameState.touch_move = delta_v / _stick_radius


func _draw() -> void:
	if not GameState.has_started or GameState.is_paused:
		return

	# Floating left thumbstick ring when active
	if _stick_touch_id != -1:
		draw_circle(_stick_origin, _stick_radius, Color(0.08, 0.08, 0.20, 0.34))
		draw_arc(_stick_origin, _stick_radius, 0.0, TAU, 36, Color(0.95, 0.95, 1.0, 0.55), 2.0, true)
		draw_circle(_stick_knob, 26.0, Color(0.18, 0.94, 1.0, 0.62))

	# DRIFT / JUMP button
	var drift_col: Color = Color(1.0, 0.22, 0.72, 0.55) if GameState.touch_drift_held else Color(0.10, 0.10, 0.22, 0.44)
	draw_circle(_drift_center, _btn_radius, drift_col)
	draw_arc(_drift_center, _btn_radius, 0.0, TAU, 36, Color(1.0, 0.38, 0.80, 0.82), 2.2, true)
	var dj_label: String = "DRIFT" if GameState.is_driving else "JUMP"
	draw_string(ThemeDB.fallback_font, _drift_center + Vector2(-24.0, 5.0), dj_label, HORIZONTAL_ALIGNMENT_CENTER, 48.0, 14, Color(1.0, 0.96, 0.98))

	# Contextual ACTION button (lights up when near vehicle / garage / race)
	var act_lit: bool = GameState.action_available
	var act_bg: Color = Color(0.10, 0.86, 0.96, 0.48) if act_lit else Color(0.10, 0.10, 0.20, 0.28)
	var act_ring: Color = Color(0.16, 0.96, 1.0, 0.92) if act_lit else Color(0.75, 0.78, 0.88, 0.38)
	draw_circle(_action_center, _btn_radius * 0.90, act_bg)
	draw_arc(_action_center, _btn_radius * 0.90, 0.0, TAU, 36, act_ring, 2.2, true)
	var act_txt: String = GameState.action_label if act_lit and not GameState.action_label.is_empty() else "ACT"
	draw_string(ThemeDB.fallback_font, _action_center + Vector2(-26.0, 5.0), act_txt, HORIZONTAL_ALIGNMENT_CENTER, 52.0, 13, Color(1.0, 0.98, 1.0, 0.95 if act_lit else 0.45))
