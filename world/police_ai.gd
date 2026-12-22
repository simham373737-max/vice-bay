class_name PoliceAI
extends Node3D

## Manages Wanted stars (1-5), speeding detection near police, VCPD Interceptor
## spawning on outer road nodes, chasing behavior, and line-of-sight cooldown clearing.

const VEHICLE_SCENE: PackedScene = preload("res://scenes/vehicle_base.tscn")

var _units: Array[VehicleController] = []
var _spawn_nodes: Array[Vector3] = [
	Vector3(4.0, 2.5, -162.0),
	Vector3(4.0, 2.5, 162.0),
	Vector3(-104.0, 2.5, -124.0),
	Vector3(-170.0, 2.5, 76.0),
]
var _speed_check_timer: float = 0.0


func _ready() -> void:
	GameState.wanted_changed.connect(_on_wanted_changed)


func get_police_positions() -> Array[Vector3]:
	var arr: Array[Vector3] = []
	for u: VehicleController in _units:
		if is_instance_valid(u):
			arr.append(u.global_position)
	return arr


func _on_wanted_changed(stars: int) -> void:
	if stars == 0:
		for u: VehicleController in _units:
			if is_instance_valid(u):
				u.siren_active = false
				u.ai_throttle = 0.0
		return
	var desired: int = mini(3, stars)
	while _units.size() < desired:
		_spawn_interceptor()
	for u: VehicleController in _units:
		if is_instance_valid(u):
			u.siren_active = true


func _spawn_interceptor() -> void:
	var player_pos: Vector3 = GameState.active_player.global_position if GameState.active_player != null else Vector3.ZERO
	var chosen: Vector3 = _spawn_nodes[0]
	var best_dist: float = 0.0
	for sp: Vector3 in _spawn_nodes:
		var d: float = sp.distance_to(player_pos)
		if d > best_dist:
			best_dist = d
			chosen = sp
	var unit: VehicleController = VEHICLE_SCENE.instantiate() as VehicleController
	unit.vehicle_type = VehicleController.VehicleType.INTERCEPTOR
	unit.is_ai_controlled = true
	unit.is_player_driven = false
	unit.siren_active = true
	unit.add_to_group("police")
	add_child(unit)
	unit.global_position = Vector3(chosen.x, TerrainHeight.get_surface_height(chosen.x, chosen.z) + 0.8, chosen.z)
	_units.append(unit)


func _physics_process(delta: float) -> void:
	if not GameState.has_started or GameState.is_paused:
		return
	if GameState.active_player == null:
		return
	var ppos: Vector3 = GameState.active_player.global_position

	# Speeding past an active police cruiser raises Wanted heat slightly
	_speed_check_timer += delta
	if _speed_check_timer >= 1.2:
		_speed_check_timer = 0.0
		if GameState.is_driving and GameState.vehicle_speed_kmh > 105.0:
			for u: VehicleController in _units:
				if is_instance_valid(u) and u.global_position.distance_to(ppos) < 34.0:
					GameState.add_wanted_heat(8.0)
					break

	if GameState.wanted_stars <= 0:
		return

	var closest_dist: float = 9999.0
	for u: VehicleController in _units:
		if not is_instance_valid(u) or u.is_player_driven:
			continue
		var to_p: Vector3 = ppos - u.global_position
		to_p.y = 0.0
		var dist: float = to_p.length()
		closest_dist = minf(closest_dist, dist)

		var fwd: Vector3 = -u.global_transform.basis.z
		fwd.y = 0.0
		fwd = fwd.normalized()
		var ang: float = fwd.signed_angle_to(to_p.normalized(), Vector3.UP)
		u.ai_steer = clampf(ang * 2.1, -1.0, 1.0)
		u.ai_throttle = 0.88 if dist > 12.0 else 0.45
		u.ai_drift = absf(ang) > 0.85

	# Break line-of-sight / distance cooldown clearing
	if closest_dist > 78.0:
		GameState.wanted_cooldown -= delta
		if GameState.wanted_cooldown <= 0.0:
			GameState.clear_wanted()
			GameState.post_notification("ESCAPED!")
	else:
		GameState.wanted_cooldown = 14.0
