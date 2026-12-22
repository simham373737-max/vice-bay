class_name RaceManager
extends Node3D

## Manages the 10-checkpoint holographic Street Race Time Trial looping through
## all 5 districts plus the functional Pay 'n' Spray Garage repair/repaint/clear-stars zone.

const CHECKPOINTS: Array[Vector3] = [
	Vector3(4.0, 2.0, 62.0),     # 1. Ocean Drive South (Start Gate)
	Vector3(4.0, 2.0, -24.0),    # 2. Ocean Drive Mid
	Vector3(4.0, 2.0, -96.0),    # 3. Causeway Turnoff
	Vector3(88.0, 6.2, -96.0),   # 4. Causeway Marina Bridge
	Vector3(174.0, 2.0, -96.0),  # 5. Marina Island Turnaround
	Vector3(44.0, 2.0, 36.0),    # 6. Vice Beach Pier Approach
	Vector3(-44.0, 2.0, 76.0),   # 7. Downtown East Ave
	Vector3(-104.0, 2.0, -24.0), # 8. Downtown Skyline Center
	Vector3(-170.0, 2.0, 126.0), # 9. Stunt Yard Entry
	Vector3(-126.0, 2.0, 152.0), # 10. Drift Circle Finish
]

var _gate_mesh: MeshInstance3D = null
var _garage_cooldown: float = 0.0
var _spray_colors: Array[Color] = [
	Color(0.98, 0.24, 0.56),
	Color(0.14, 0.92, 0.96),
	Color(1.0, 0.62, 0.16),
	Color(0.66, 0.28, 0.98),
	Color(0.28, 0.92, 0.52),
	Color(0.96, 0.96, 0.98),
]
var _spray_idx: int = 0


func _ready() -> void:
	GameState.race_total = CHECKPOINTS.size()
	_create_gate_visual()
	_move_gate_to(0)


func _create_gate_visual() -> void:
	var torus: TorusMesh = TorusMesh.new()
	torus.inner_radius = 6.2
	torus.outer_radius = 7.0
	torus.rings = 28
	torus.ring_segments = 8
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color(0.12, 0.96, 1.0, 0.85)
	mat.emission_enabled = true
	mat.emission = Color(0.12, 0.96, 1.0)
	mat.emission_energy_multiplier = 3.2
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_gate_mesh = MeshInstance3D.new()
	_gate_mesh.name = "ActiveRaceGate"
	_gate_mesh.mesh = torus
	_gate_mesh.material_override = mat
	_gate_mesh.rotation.x = PI * 0.5
	_gate_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_gate_mesh)


func _move_gate_to(idx: int) -> void:
	var p: Vector3 = CHECKPOINTS[idx % CHECKPOINTS.size()]
	_gate_mesh.position = Vector3(p.x, TerrainHeight.get_surface_height(p.x, p.z) + 5.8, p.z)


func get_active_checkpoint_pos() -> Vector3:
	return CHECKPOINTS[GameState.race_checkpoint % CHECKPOINTS.size()]


func _process(delta: float) -> void:
	if not GameState.has_started or GameState.is_paused:
		return
	if _gate_mesh != null:
		_gate_mesh.rotate_y(delta * 1.1)

	if _garage_cooldown > 0.0:
		_garage_cooldown -= delta

	var ppos: Vector3 = GameState.active_player.global_position if GameState.active_player != null else Vector3.ZERO
	if GameState.is_driving and GameState.active_vehicle != null:
		ppos = GameState.active_vehicle.global_position

	# Pay 'n' Spray Garage functional trigger
	if _garage_cooldown <= 0.0 and ppos.distance_to(TerrainHeight.PAY_N_SPRAY_POS) < 8.0:
		_garage_cooldown = 4.0
		GameState.clear_wanted()
		if GameState.is_driving and GameState.active_vehicle != null:
			var veh: VehicleController = GameState.active_vehicle as VehicleController
			veh.repair()
			_spray_idx = (_spray_idx + 1) % _spray_colors.size()
			veh.repaint(_spray_colors[_spray_idx])
		GameState.checkpoint_chime.emit(true)
		GameState.post_notification("REPAIRED · REPAINTED · STARS CLEARED")

	# 10-checkpoint Street Race logic
	var target: Vector3 = get_active_checkpoint_pos()
	var dist_gate: float = Vector2(ppos.x - target.x, ppos.z - target.z).length()

	if GameState.race_active:
		GameState.race_elapsed += delta
		if dist_gate < 10.5:
			GameState.race_checkpoint += 1
			if GameState.race_checkpoint >= CHECKPOINTS.size():
				var finished_time: float = GameState.race_elapsed
				GameState.race_active = false
				GameState.race_checkpoint = 0
				if GameState.race_best_time <= 0.0 or finished_time < GameState.race_best_time:
					GameState.race_best_time = finished_time
					SaveManager.save_game()
					GameState.post_notification("NEW RECORD · %.1fs" % finished_time)
				else:
					GameState.post_notification("RACE FINISH · %.1fs" % finished_time)
				GameState.checkpoint_chime.emit(true)
				_move_gate_to(0)
			else:
				GameState.checkpoint_chime.emit(false)
				_move_gate_to(GameState.race_checkpoint)
		GameState.race_updated.emit(GameState.race_active, GameState.race_checkpoint, CHECKPOINTS.size(), GameState.race_elapsed, GameState.race_best_time)
	else:
		if dist_gate < 10.5:
			GameState.race_active = true
			GameState.race_elapsed = 0.0
			GameState.race_checkpoint = 1
			GameState.checkpoint_chime.emit(false)
			_move_gate_to(1)
			GameState.post_notification("STREET RACE STARTED!")
			GameState.race_updated.emit(true, 1, CHECKPOINTS.size(), 0.0, GameState.race_best_time)
