extends Node

## Centralized runtime state & signals for VICE BAY (autoload: GameState).
## Handles unified touch + keyboard input state, focus-out input clearing,
## graphics presets, environment state, wanted stars, player/vehicle refs, and race status.

signal game_started
signal mode_changed(is_driving: bool)
signal wanted_changed(stars: int)
signal health_changed(value: float, max_value: float)
signal preset_changed(preset_name: String)
signal time_preset_changed(time_name: String)
signal weather_changed(is_rain: bool)
signal camera_mode_changed(is_wide: bool)
signal radio_toggled(enabled: bool)
signal action_context_changed(label: String, active: bool)
signal race_updated(active: bool, checkpoint: int, total: int, elapsed: float, best_time: float)
signal notification_posted(text: String)
signal boost_triggered(strength: float)
signal collision_impact(intensity: float)
signal checkpoint_chime(finished: bool)

enum GraphicsPreset { ULTRA, HIGH, BALANCED }
enum TimePreset { SUNSET, NIGHT, DAWN, NOON }

const PRESET_NAMES: Array[String] = ["ULTRA", "HIGH", "BALANCED"]
const TIME_NAMES: Array[String] = ["SUNSET", "NIGHT", "DAWN", "NOON"]

var has_started: bool = false
var is_paused: bool = false
var is_driving: bool = false

var graphics_preset: int = GraphicsPreset.HIGH
var time_preset: int = TimePreset.SUNSET
var is_rain: bool = false
var camera_wide: bool = false
var radio_enabled: bool = true
var audio_muted: bool = false
var master_volume: float = 0.8

var wanted_stars: int = 0
var wanted_heat: float = 0.0
var wanted_cooldown: float = 0.0

var player_health: float = 100.0
var max_health: float = 100.0

var active_player: Node3D = null
var active_vehicle: Node3D = null
var nearby_vehicle: Node3D = null
var action_label: String = ""
var action_available: bool = false

# Touch inputs (populated by touch_controls.gd)
var touch_move: Vector2 = Vector2.ZERO
var touch_drift_held: bool = false
var touch_drift_just_released: bool = false
var touch_sprint_held: bool = false
var touch_action_just_pressed: bool = false
var camera_look_delta: Vector2 = Vector2.ZERO

# Derived audio telemetry
var vehicle_speed_kmh: float = 0.0
var vehicle_rpm_norm: float = 0.0
var vehicle_drift_amount: float = 0.0

# Race state
var race_active: bool = false
var race_checkpoint: int = 0
var race_total: int = 10
var race_elapsed: float = 0.0
var race_best_time: float = 0.0


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		clear_all_inputs()


func clear_all_inputs() -> void:
	touch_move = Vector2.ZERO
	touch_drift_held = false
	touch_drift_just_released = false
	touch_sprint_held = false
	touch_action_just_pressed = false
	camera_look_delta = Vector2.ZERO
	for act: String in ["move_forward", "move_backward", "move_left", "move_right", "action_drift_jump", "action_interact"]:
		if InputMap.has_action(act) and Input.is_action_pressed(act):
			Input.action_release(act)


func is_sprint_held() -> bool:
	if not has_started or is_paused:
		return false
	return touch_sprint_held or Input.is_key_pressed(KEY_SHIFT)


func consume_camera_look_delta() -> Vector2:
	var d: Vector2 = camera_look_delta
	camera_look_delta = Vector2.ZERO
	return d


func get_safe_margins(vp_size: Vector2) -> Vector4:
	## Returns safe margins (left, top, right, bottom) converted from physical window pixels
	## into canvas viewport coordinates so punch-hole cutouts never break layout on Android.
	var win: Vector2i = DisplayServer.window_get_size()
	if win.x <= 0 or win.y <= 0 or vp_size.x <= 0.0 or vp_size.y <= 0.0:
		return Vector4(18.0, 14.0, 18.0, 14.0)
	var safe: Rect2i = DisplayServer.get_display_safe_area()
	if safe.size.x <= 0 or safe.size.y <= 0:
		return Vector4(18.0, 14.0, 18.0, 14.0)
	var sx: float = vp_size.x / float(win.x)
	var sy: float = vp_size.y / float(win.y)
	var left: float = clampf(float(safe.position.x) * sx, 16.0, 72.0)
	var top: float = clampf(float(safe.position.y) * sy, 12.0, 56.0)
	var right: float = clampf(float(win.x - (safe.position.x + safe.size.x)) * sx, 16.0, 72.0)
	var bot: float = clampf(float(win.y - (safe.position.y + safe.size.y)) * sy, 14.0, 48.0)
	return Vector4(left, top, right, bot)


func start_game() -> void:
	if has_started:
		return
	has_started = true
	is_paused = false
	get_tree().paused = false
	game_started.emit()


func set_paused(paused: bool) -> void:
	is_paused = paused
	if paused:
		clear_all_inputs()
	get_tree().paused = paused


func get_move_vector() -> Vector2:
	## Unified left-thumbstick + WASD/Arrow vector with deadzone and smooth exponential curve.
	if not has_started or is_paused:
		return Vector2.ZERO
	var kb: Vector2 = Input.get_vector("move_left", "move_right", "move_forward", "move_backward")
	var raw: Vector2 = touch_move if touch_move.length_squared() > kb.length_squared() else kb
	var mag: float = raw.length()
	if mag < 0.10:
		return Vector2.ZERO
	var shaped: float = pow(clampf((mag - 0.10) / 0.90, 0.0, 1.0), 1.35)
	return raw.normalized() * shaped


func is_drift_jump_held() -> bool:
	if not has_started or is_paused:
		return false
	return touch_drift_held or Input.is_action_pressed("action_drift_jump")


func consume_action_pressed() -> bool:
	if not has_started or is_paused:
		touch_action_just_pressed = false
		return false
	var pressed: bool = touch_action_just_pressed or Input.is_action_just_pressed("action_interact")
	touch_action_just_pressed = false
	return pressed


func set_action_context(label: String, active: bool) -> void:
	if action_label != label or action_available != active:
		action_label = label
		action_available = active
		action_context_changed.emit(label, active)


func add_wanted_heat(amount: float) -> void:
	wanted_heat = clampf(wanted_heat + amount, 0.0, 100.0)
	wanted_cooldown = 16.0
	var new_stars: int = 0
	if wanted_heat >= 85.0:
		new_stars = 5
	elif wanted_heat >= 62.0:
		new_stars = 4
	elif wanted_heat >= 40.0:
		new_stars = 3
	elif wanted_heat >= 20.0:
		new_stars = 2
	elif wanted_heat >= 6.0:
		new_stars = 1
	if new_stars != wanted_stars:
		wanted_stars = new_stars
		wanted_changed.emit(wanted_stars)


func clear_wanted() -> void:
	wanted_heat = 0.0
	wanted_cooldown = 0.0
	if wanted_stars != 0:
		wanted_stars = 0
		wanted_changed.emit(0)


func set_health(val: float) -> void:
	player_health = clampf(val, 0.0, max_health)
	health_changed.emit(player_health, max_health)


func set_graphics_preset(preset_idx: int) -> void:
	graphics_preset = clampi(preset_idx, 0, PRESET_NAMES.size() - 1)
	preset_changed.emit(PRESET_NAMES[graphics_preset])


func set_time_preset(time_idx: int) -> void:
	time_preset = clampi(time_idx, 0, TIME_NAMES.size() - 1)
	time_preset_changed.emit(TIME_NAMES[time_preset])


func set_weather_rain(rain: bool) -> void:
	is_rain = rain
	weather_changed.emit(is_rain)


func set_camera_wide(wide: bool) -> void:
	camera_wide = wide
	camera_mode_changed.emit(camera_wide)


func set_radio_enabled(enabled: bool) -> void:
	radio_enabled = enabled
	radio_toggled.emit(radio_enabled)


func post_notification(text: String) -> void:
	notification_posted.emit(text)


func should_headlights_be_on() -> bool:
	return is_rain or time_preset == TimePreset.NIGHT or time_preset == TimePreset.DAWN or time_preset == TimePreset.SUNSET
