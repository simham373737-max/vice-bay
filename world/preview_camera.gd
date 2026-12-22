class_name PreviewCamera
extends Camera3D

## Phase 1 free-fly preview camera for inspecting all 5 Vice Bay districts on both
## Android touchscreens (drag to look, tap vista label to jump) and desktop keyboards (WASD + Space/E).

@export var move_speed: float = 44.0
@export var look_sensitivity: float = 0.0045

var _yaw: float = -0.35
var _pitch: float = -0.22
var _dragging: bool = false
var _touch_index: int = -1
var _vista_index: int = 0

var _vistas: Array = [
	["Ocean Drive Vista", Vector3(28.0, 14.0, 74.0), Vector3(-12.0, 7.0, 8.0)],
	["Vice Beach & Pier", Vector3(62.0, 18.0, 96.0), Vector3(106.0, 14.0, 36.0)],
	["Downtown Skyline", Vector3(18.0, 48.0, 56.0), Vector3(-108.0, 26.0, -24.0)],
	["Causeway Marina", Vector3(66.0, 22.0, -34.0), Vector3(148.0, 6.0, -96.0)],
	["Stunt Yard & Pay 'n' Spray", Vector3(-60.0, 28.0, 198.0), Vector3(-118.0, 4.0, 144.0)],
]


func _ready() -> void:
	_apply_vista(0)


func cycle_vista() -> String:
	_vista_index = (_vista_index + 1) % _vistas.size()
	_apply_vista(_vista_index)
	return (_vistas[_vista_index] as Array)[0] as String


func get_current_district() -> String:
	return TerrainHeight.get_district(global_position.x, global_position.z)


func _apply_vista(idx: int) -> void:
	var v: Array = _vistas[idx] as Array
	global_position = v[1] as Vector3
	look_at(v[2] as Vector3, Vector3.UP)
	_pitch = rotation.x
	_yaw = rotation.y


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var te: InputEventScreenTouch = event as InputEventScreenTouch
		if te.pressed and _touch_index == -1:
			_touch_index = te.index
			_dragging = true
		elif not te.pressed and te.index == _touch_index:
			_touch_index = -1
			_dragging = false
	elif event is InputEventScreenDrag:
		var de: InputEventScreenDrag = event as InputEventScreenDrag
		if de.index == _touch_index:
			_rotate_view(de.relative)
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT or mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
	elif event is InputEventMouseMotion and _dragging:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		_rotate_view(mm.relative)
	elif event.is_action_pressed("action_interact"):
		cycle_vista()


func _rotate_view(rel: Vector2) -> void:
	_yaw -= rel.x * look_sensitivity
	_pitch = clampf(_pitch - rel.y * look_sensitivity, -1.2, 1.2)
	rotation = Vector3(_pitch, _yaw, 0.0)


func _process(delta: float) -> void:
	var dir: Vector3 = Vector3.ZERO
	if Input.is_action_pressed("move_forward"):
		dir -= global_transform.basis.z
	if Input.is_action_pressed("move_backward"):
		dir += global_transform.basis.z
	if Input.is_action_pressed("move_left"):
		dir -= global_transform.basis.x
	if Input.is_action_pressed("move_right"):
		dir += global_transform.basis.x
	if Input.is_action_pressed("action_drift_jump"):
		dir += Vector3.UP

	if dir.length_squared() > 0.001:
		global_position += dir.normalized() * move_speed * delta
		var floor_h: float = TerrainHeight.get_surface_height(global_position.x, global_position.z) + 2.0
		global_position.y = maxf(global_position.y, maxf(floor_h, TerrainHeight.SEA_LEVEL + 1.8))
