class_name TouchControls
extends Control

## Premium safe-area-aware mobile touch controls for VICE BAY:
## - Left half of screen (0% -> 50% width): Dynamic floating analog joystick.
##   Touching ANYWHERE on the left half spawns the joystick ring right under your thumb.
## - Right side: Crisp translucent neo-noir glass buttons:
##     * Primary large button: JUMP (on foot) / DRIFT (driving, >=0.6s release = boost)
##     * Secondary button: RUN (on foot sprint) / AUTO-BOOST ready badge (driving)
##     * Contextual button: DRIVE / EXIT / ACT (glows brightly when near a vehicle/gate)
## - Dragging empty space on the right half smoothly orbits the camera.

const STICK_RADIUS: float = 72.0
const STICK_KNOB_RADIUS: float = 28.0
const BTN_PRIMARY_R: float = 52.0
const BTN_SECONDARY_R: float = 40.0
const BTN_ACTION_R: float = 44.0

var _stick_touch_id: int = -1
var _stick_origin: Vector2 = Vector2.ZERO
var _stick_knob: Vector2 = Vector2.ZERO
var _idle_stick_pos: Vector2 = Vector2.ZERO

var _primary_touch_id: int = -1
var _run_touch_id: int = -1
var _action_touch_id: int = -1
var _look_touch_id: int = -1

var _primary_center: Vector2 = Vector2.ZERO
var _run_center: Vector2 = Vector2.ZERO
var _action_center: Vector2 = Vector2.ZERO
var _vp_size: Vector2 = Vector2(1280.0, 720.0)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_update_layout()
	GameState.action_context_changed.connect(func(_l: String, _a: bool) -> void: queue_redraw())
	GameState.mode_changed.connect(func(_d: bool) -> void: queue_redraw())


func _update_layout() -> void:
	var vp: Vector2 = get_viewport_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		return
	_vp_size = vp
	position = Vector2.ZERO
	size = vp

	var margins: Vector4 = GameState.get_safe_margins(vp)
	var m_left: float = margins.x
	var m_right: float = margins.z
	var m_bot: float = margins.w

	# Faint idle analog guide ring sitting comfortably in bottom-left zone
	# (shifted right slightly past the minimap or above it so nothing overlaps!)
	_idle_stick_pos = Vector2(m_left + 116.0, vp.y - m_bot - 248.0)

	# Crisp ergonomic right-hand thumb arc cluster (fully inside safe area)
	_primary_center = Vector2(vp.x - m_right - 74.0, vp.y - m_bot - 82.0)
	_run_center = Vector2(vp.x - m_right - 68.0, vp.y - m_bot - 196.0)
	_action_center = Vector2(vp.x - m_right - 192.0, vp.y - m_bot - 78.0)


func _process(_delta: float) -> void:
	if not GameState.has_started or GameState.is_paused:
		return
	_update_layout()
	queue_redraw()


func _input(event: InputEvent) -> void:
	if not GameState.has_started or GameState.is_paused:
		return

	_update_layout()

	if event is InputEventScreenTouch:
		var te: InputEventScreenTouch = event as InputEventScreenTouch
		var p: Vector2 = te.position
		if te.pressed:
			# 1. Check right-side buttons first (generous touch padding for phones)
			if p.distance_to(_primary_center) <= BTN_PRIMARY_R + 20.0 and _primary_touch_id == -1:
				_primary_touch_id = te.index
				GameState.touch_drift_held = true
				queue_redraw()
				return
			if p.distance_to(_run_center) <= BTN_SECONDARY_R + 18.0 and _run_touch_id == -1:
				_run_touch_id = te.index
				GameState.touch_sprint_held = true
				queue_redraw()
				return
			if p.distance_to(_action_center) <= BTN_ACTION_R + 18.0 and _action_touch_id == -1:
				_action_touch_id = te.index
				GameState.touch_action_just_pressed = true
				queue_redraw()
				return
			# 2. Ignore top-right menu button corner
			if p.x > _vp_size.x - 110.0 and p.y < 100.0:
				return
			# 3. Entire LEFT HALF spawns dynamic floating analog joystick
			if p.x < _vp_size.x * 0.50 and _stick_touch_id == -1:
				_stick_touch_id = te.index
				_stick_origin = p
				_stick_knob = p
				GameState.touch_move = Vector2.ZERO
				queue_redraw()
				return
			# 4. Empty RIGHT HALF drags camera look smoothly
			if p.x >= _vp_size.x * 0.50 and _look_touch_id == -1:
				_look_touch_id = te.index
				return
		else:
			if te.index == _stick_touch_id:
				_stick_touch_id = -1
				GameState.touch_move = Vector2.ZERO
			elif te.index == _primary_touch_id:
				_primary_touch_id = -1
				GameState.touch_drift_held = false
				GameState.touch_drift_just_released = true
			elif te.index == _run_touch_id:
				_run_touch_id = -1
				GameState.touch_sprint_held = false
			elif te.index == _action_touch_id:
				_action_touch_id = -1
			elif te.index == _look_touch_id:
				_look_touch_id = -1
			queue_redraw()

	elif event is InputEventScreenDrag:
		var de: InputEventScreenDrag = event as InputEventScreenDrag
		if de.index == _stick_touch_id:
			var delta_v: Vector2 = de.position - _stick_origin
			if delta_v.length() > STICK_RADIUS:
				delta_v = delta_v.normalized() * STICK_RADIUS
			_stick_knob = _stick_origin + delta_v
			GameState.touch_move = delta_v / STICK_RADIUS
			queue_redraw()
		elif de.index == _look_touch_id:
			GameState.camera_look_delta += de.relative


func _draw() -> void:
	if not GameState.has_started or GameState.is_paused:
		return

	var font: Font = ThemeDB.fallback_font

	# --- Left Floating Analog Joystick ---
	if _stick_touch_id != -1:
		# Active thumbstick centered exactly where the player touched
		draw_circle(_stick_origin, STICK_RADIUS, Color(0.06, 0.04, 0.16, 0.42))
		draw_arc(_stick_origin, STICK_RADIUS, 0.0, TAU, 44, Color(0.18, 0.94, 1.0, 0.78), 2.5, true)
		draw_arc(_stick_origin, STICK_RADIUS * 0.48, 0.0, TAU, 32, Color(1.0, 1.0, 1.0, 0.14), 1.2, true)
		draw_line(_stick_origin, _stick_knob, Color(0.18, 0.94, 1.0, 0.40), 3.0, true)
		draw_circle(_stick_knob, STICK_KNOB_RADIUS, Color(0.18, 0.94, 1.0, 0.72))
		draw_arc(_stick_knob, STICK_KNOB_RADIUS, 0.0, TAU, 28, Color(1.0, 1.0, 1.0, 0.90), 2.0, true)
	else:
		# Subtle idle guide ring so the player knows left half is analog move
		draw_circle(_idle_stick_pos, 52.0, Color(0.06, 0.04, 0.16, 0.22))
		draw_arc(_idle_stick_pos, 52.0, 0.0, TAU, 36, Color(0.85, 0.92, 1.0, 0.28), 1.6, true)
		draw_circle(_idle_stick_pos, 20.0, Color(0.18, 0.94, 1.0, 0.26))
		_draw_centered_text(font, _idle_stick_pos + Vector2(0.0, 68.0), "MOVE", 11, Color(0.92, 0.96, 1.0, 0.42))

	# --- Right Button 1: JUMP / DRIFT (Large primary) ---
	var p_held: bool = GameState.touch_drift_held
	var p_fill: Color = Color(1.0, 0.18, 0.68, 0.68) if p_held else Color(0.06, 0.05, 0.18, 0.56)
	var p_ring: Color = Color(1.0, 0.52, 0.86, 0.96) if p_held else Color(1.0, 0.28, 0.76, 0.88)
	draw_circle(_primary_center, BTN_PRIMARY_R, p_fill)
	draw_arc(_primary_center, BTN_PRIMARY_R, 0.0, TAU, 40, p_ring, 2.8, true)
	draw_arc(_primary_center, BTN_PRIMARY_R - 6.0, 0.0, TAU, 36, Color(1.0, 1.0, 1.0, 0.12), 1.2, true)
	_draw_centered_text(font, _primary_center + Vector2(0.0, 6.0), "DRIFT" if GameState.is_driving else "JUMP", 16, Color(1.0, 0.98, 1.0, 0.98))

	# --- Right Button 2: RUN (on foot) / BOOST (driving) ---
	var r_held: bool = GameState.touch_sprint_held
	var r_fill: Color = Color(1.0, 0.62, 0.16, 0.66) if r_held else Color(0.06, 0.05, 0.18, 0.52)
	var r_ring: Color = Color(1.0, 0.82, 0.36, 0.96) if r_held else Color(1.0, 0.64, 0.24, 0.82)
	draw_circle(_run_center, BTN_SECONDARY_R, r_fill)
	draw_arc(_run_center, BTN_SECONDARY_R, 0.0, TAU, 36, r_ring, 2.4, true)
	_draw_centered_text(font, _run_center + Vector2(0.0, 5.0), "BOOST" if GameState.is_driving else "RUN", 14, Color(1.0, 0.98, 0.94, 0.95))

	# --- Right Button 3: Contextual ACTION (DRIVE / EXIT / ACT) ---
	var a_lit: bool = GameState.action_available
	var a_fill: Color = Color(0.08, 0.82, 0.96, 0.62) if a_lit else Color(0.06, 0.05, 0.18, 0.38)
	var a_ring: Color = Color(0.28, 1.0, 1.0, 0.98) if a_lit else Color(0.68, 0.76, 0.90, 0.42)
	draw_circle(_action_center, BTN_ACTION_R, a_fill)
	draw_arc(_action_center, BTN_ACTION_R, 0.0, TAU, 36, a_ring, 2.5, true)
	var a_txt: String = GameState.action_label if a_lit and not GameState.action_label.is_empty() else "CAR"
	_draw_centered_text(font, _action_center + Vector2(0.0, 5.0), a_txt, 14, Color(1.0, 0.99, 1.0, 0.98 if a_lit else 0.55))


func _draw_centered_text(font: Font, center: Vector2, text: String, font_size: int, color: Color) -> void:
	var sz: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	draw_string(font, Vector2(center.x - sz.x * 0.5, center.y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
