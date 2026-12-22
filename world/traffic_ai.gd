class_name TrafficAI
extends Node3D

## Spawns and drives waypoint-following civilian traffic around Ocean Drive and
## the Downtown avenue loop with simple forward obstacle braking.

const VEHICLE_SCENE: PackedScene = preload("res://scenes/vehicle_base.tscn")

var _cars: Array[Dictionary] = []
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

var _loops: Array = [
	# Ocean Drive N-S outer loop
	[
		Vector3(7.5, 2.2, 155.0),
		Vector3(7.5, 2.2, -155.0),
		Vector3(-44.0, 2.2, -124.0),
		Vector3(-44.0, 2.2, 76.0),
		Vector3(0.5, 2.2, 155.0),
	],
	# Downtown inner avenue loop
	[
		Vector3(-170.0, 2.2, -124.0),
		Vector3(-104.0, 2.2, -124.0),
		Vector3(-104.0, 2.2, 76.0),
		Vector3(-170.0, 2.2, 76.0),
	],
]

var _civ_colors: Array[Color] = [
	Color(0.96, 0.42, 0.56),
	Color(0.24, 0.86, 0.88),
	Color(0.98, 0.78, 0.24),
	Color(0.92, 0.94, 0.96),
	Color(0.56, 0.34, 0.92),
	Color(1.0, 0.50, 0.24),
]


func _ready() -> void:
	_rng.seed = 202604
	GameState.preset_changed.connect(_on_preset_changed)
	spawn_traffic(6)


func spawn_traffic(count: int) -> void:
	for entry: Dictionary in _cars:
		var old_v: Node = entry["node"] as Node
		if is_instance_valid(old_v):
			old_v.queue_free()
	_cars.clear()

	for i: int in range(count):
		var loop_idx: int = i % _loops.size()
		var pts: Array = _loops[loop_idx] as Array
		var wp_idx: int = i % pts.size()
		var pos: Vector3 = pts[wp_idx] as Vector3
		var next_pos: Vector3 = pts[(wp_idx + 1) % pts.size()] as Vector3

		var veh: VehicleController = VEHICLE_SCENE.instantiate() as VehicleController
		veh.vehicle_type = [VehicleController.VehicleType.CRUISER, VehicleController.VehicleType.NEON_GT, VehicleController.VehicleType.BUGGY][i % 3]
		veh.is_ai_controlled = true
		veh.is_player_driven = false
		veh.add_to_group("traffic")
		add_child(veh)
		veh.repaint(_civ_colors[i % _civ_colors.size()])
		veh.global_position = Vector3(pos.x, TerrainHeight.get_surface_height(pos.x, pos.z) + 0.6, pos.z)
		veh.look_at(Vector3(next_pos.x, veh.global_position.y, next_pos.z), Vector3.UP)

		_cars.append({
			"node": veh,
			"loop": loop_idx,
			"wp": (wp_idx + 1) % pts.size(),
			"cruise": _rng.randf_range(0.45, 0.68),
		})


func _on_preset_changed(_name: String) -> void:
	var target: int = 8 if GameState.graphics_preset == GameState.GraphicsPreset.ULTRA else (6 if GameState.graphics_preset == GameState.GraphicsPreset.HIGH else 4)
	if target != _cars.size():
		spawn_traffic(target)


func _physics_process(_delta: float) -> void:
	if not GameState.has_started or GameState.is_paused:
		return
	var player_pos: Vector3 = GameState.active_player.global_position if GameState.active_player != null else Vector3.ZERO
	for entry: Dictionary in _cars:
		var veh: VehicleController = entry["node"] as VehicleController
		if not is_instance_valid(veh) or veh.is_player_driven:
			continue
		var pts: Array = _loops[entry["loop"] as int] as Array
		var wp_idx: int = entry["wp"] as int
		var target: Vector3 = pts[wp_idx] as Vector3
		var to_wp: Vector3 = target - veh.global_position
		to_wp.y = 0.0
		if to_wp.length() < 9.0:
			wp_idx = (wp_idx + 1) % pts.size()
			entry["wp"] = wp_idx
			target = pts[wp_idx] as Vector3
			to_wp = target - veh.global_position
			to_wp.y = 0.0

		var fwd: Vector3 = -veh.global_transform.basis.z
		fwd.y = 0.0
		fwd = fwd.normalized()
		var dir: Vector3 = to_wp.normalized()
		var signed_ang: float = fwd.signed_angle_to(dir, Vector3.UP)
		veh.ai_steer = clampf(signed_ang * 1.8, -1.0, 1.0)

		# Simple obstacle braking if player is right ahead
		var to_p: Vector3 = player_pos - veh.global_position
		var dist_p: float = to_p.length()
		var blocked: bool = dist_p < 11.0 and fwd.dot(to_p.normalized()) > 0.72
		veh.ai_throttle = -0.3 if blocked else (entry["cruise"] as float)
		veh.ai_drift = false
