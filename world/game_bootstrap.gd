class_name GameBootstrap
extends Node3D

## Spawns the player and all 5 distinct Vice Bay hero vehicles around Ocean Drive,
## Vice Beach, and the Stunt Yard so players can drive every car immediately.

const VEHICLE_SCENE: PackedScene = preload("res://scenes/vehicle_base.tscn")

@export var player_path: NodePath
@export var hud_path: NodePath

var _player: PlayerController = null
var _spawn_pos: Vector3 = Vector3(4.0, 2.3, 44.0)


func _ready() -> void:
	_player = get_node_or_null(player_path) as PlayerController
	var hud: HUDController = get_node_or_null(hud_path) as HUDController
	if hud != null:
		hud.respawn_requested.connect(_on_respawn_requested)

	_spawn_hero_vehicles()
	if _player != null:
		_player.global_position = Vector3(_spawn_pos.x, TerrainHeight.get_surface_height(_spawn_pos.x, _spawn_pos.z) + 0.3, _spawn_pos.z)


func _spawn_hero_vehicles() -> void:
	var spots: Array = [
		[VehicleController.VehicleType.INFERNUS, Vector3(7.2, 2.6, 36.0), 0.0],
		[VehicleController.VehicleType.CRUISER, Vector3(-1.0, 2.6, 22.0), 0.0],
		[VehicleController.VehicleType.NEON_GT, Vector3(7.2, 2.6, 8.0), 0.0],
		[VehicleController.VehicleType.BUGGY, Vector3(36.0, 2.0, 14.0), -0.4],
		[VehicleController.VehicleType.INTERCEPTOR, Vector3(-4.0, 2.6, -12.0), 0.15],
	]
	for i: int in range(spots.size()):
		var s: Array = spots[i] as Array
		var v: VehicleController = VEHICLE_SCENE.instantiate() as VehicleController
		v.name = "HeroVehicle_%d" % i
		v.vehicle_type = s[0] as int
		add_child(v)
		var p: Vector3 = s[1] as Vector3
		v.global_position = Vector3(p.x, TerrainHeight.get_surface_height(p.x, p.z) + 0.85, p.z)
		v.rotation.y = s[2] as float


func _on_respawn_requested() -> void:
	if _player == null:
		return
	var active_v: VehicleController = _player.get_active_vehicle()
	if active_v != null:
		active_v.global_position = Vector3(7.0, TerrainHeight.get_surface_height(7.0, 36.0) + 1.0, 36.0)
		active_v.rotation = Vector3.ZERO
		active_v.linear_velocity = Vector3.ZERO
		active_v.angular_velocity = Vector3.ZERO
		active_v.repair()
	else:
		_player.global_position = Vector3(_spawn_pos.x, TerrainHeight.get_surface_height(_spawn_pos.x, _spawn_pos.z) + 0.4, _spawn_pos.z)
		_player.velocity = Vector3.ZERO
	GameState.clear_wanted()
