class_name PlayerController
extends CharacterBody3D

## Articulated procedural Vice Bay protagonist with smooth idle, walk, sprint,
## jump, and ocean swimming animations, plus safe vehicle enter/exit checks.

const WALK_SPEED: float = 7.2
const SPRINT_SPEED: float = 12.2
const SWIM_SPEED: float = 5.4
const JUMP_VELOCITY: float = 8.8
const GRAVITY: float = 18.0
const ENTER_RADIUS: float = 5.2

var _model_root: Node3D = null
var _head: Node3D = null
var _arm_l: Node3D = null
var _arm_r: Node3D = null
var _leg_l: Node3D = null
var _leg_r: Node3D = null
var _anim_t: float = 0.0
var _in_vehicle: VehicleController = null
var _is_swimming: bool = false


func _ready() -> void:
	collision_layer = 2 # Player
	collision_mask = 1 | 4 # World + Vehicles
	GameState.active_player = self
	_build_articulated_figure()


func _build_articulated_figure() -> void:
	var col: CollisionShape3D = CollisionShape3D.new()
	var cap: CapsuleShape3D = CapsuleShape3D.new()
	cap.radius = 0.36
	cap.height = 1.75
	col.shape = cap
	col.position = Vector3(0.0, 0.88, 0.0)
	add_child(col)

	_model_root = Node3D.new()
	_model_root.name = "ProtagonistModel"
	add_child(_model_root)

	var skin_mat: StandardMaterial3D = StandardMaterial3D.new()
	skin_mat.albedo_color = Color(0.84, 0.62, 0.48)
	skin_mat.roughness = 0.68

	var shirt_mat: StandardMaterial3D = StandardMaterial3D.new()
	shirt_mat.albedo_color = Color(0.14, 0.86, 0.90) # Coastal Vice cyan Hawaiian shirt
	shirt_mat.roughness = 0.72

	var pants_mat: StandardMaterial3D = StandardMaterial3D.new()
	pants_mat.albedo_color = Color(0.95, 0.92, 0.88)
	pants_mat.roughness = 0.78

	var hair_mat: StandardMaterial3D = StandardMaterial3D.new()
	hair_mat.albedo_color = Color(0.14, 0.10, 0.08)

	# Torso
	var torso: MeshInstance3D = _make_limb(Vector3(0.46, 0.62, 0.24), shirt_mat, Vector3(0.0, 1.06, 0.0))
	_model_root.add_child(torso)

	# Head + Hair + Sunglasses
	_head = Node3D.new()
	_head.position = Vector3(0.0, 1.56, 0.0)
	var head_mesh: SphereMesh = SphereMesh.new()
	head_mesh.radius = 0.20
	head_mesh.height = 0.40
	var hmi: MeshInstance3D = MeshInstance3D.new()
	hmi.mesh = head_mesh
	hmi.material_override = skin_mat
	_head.add_child(hmi)
	var hair_mi: MeshInstance3D = _make_limb(Vector3(0.36, 0.14, 0.36), hair_mat, Vector3(0.0, 0.14, 0.02))
	_head.add_child(hair_mi)
	var shades_mat: StandardMaterial3D = StandardMaterial3D.new()
	shades_mat.albedo_color = Color(0.05, 0.05, 0.08)
	shades_mat.metallic = 0.8
	shades_mat.roughness = 0.1
	var shades: MeshInstance3D = _make_limb(Vector3(0.30, 0.08, 0.10), shades_mat, Vector3(0.0, 0.02, -0.17))
	_head.add_child(shades)
	_model_root.add_child(_head)

	# Arms
	_arm_l = _make_pivot(Vector3(-0.30, 1.30, 0.0))
	_arm_l.add_child(_make_limb(Vector3(0.14, 0.56, 0.14), skin_mat, Vector3(0.0, -0.24, 0.0)))
	_model_root.add_child(_arm_l)

	_arm_r = _make_pivot(Vector3(0.30, 1.30, 0.0))
	_arm_r.add_child(_make_limb(Vector3(0.14, 0.56, 0.14), skin_mat, Vector3(0.0, -0.24, 0.0)))
	_model_root.add_child(_arm_r)

	# Legs
	_leg_l = _make_pivot(Vector3(-0.13, 0.74, 0.0))
	_leg_l.add_child(_make_limb(Vector3(0.17, 0.70, 0.18), pants_mat, Vector3(0.0, -0.34, 0.0)))
	_model_root.add_child(_leg_l)

	_leg_r = _make_pivot(Vector3(0.13, 0.74, 0.0))
	_leg_r.add_child(_make_limb(Vector3(0.17, 0.70, 0.18), pants_mat, Vector3(0.0, -0.34, 0.0)))
	_model_root.add_child(_leg_r)


func _make_pivot(pos: Vector3) -> Node3D:
	var n: Node3D = Node3D.new()
	n.position = pos
	return n


func _make_limb(size: Vector3, mat: Material, pos: Vector3) -> MeshInstance3D:
	var cap: CapsuleMesh = CapsuleMesh.new()
	cap.radius = maxf(0.05, minf(size.x, size.z) * 0.55)
	cap.height = maxf(cap.radius * 2.0 + 0.02, size.y)
	cap.radial_segments = 10
	cap.rings = 4
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = cap
	mi.material_override = mat
	mi.position = pos
	return mi


func get_active_vehicle() -> VehicleController:
	return _in_vehicle


func enter_vehicle(veh: VehicleController) -> void:
	if veh == null or _in_vehicle != null:
		return
	_in_vehicle = veh
	veh.is_player_driven = true
	veh.is_ai_controlled = false
	veh.siren_active = false
	GameState.active_vehicle = veh
	GameState.is_driving = true
	GameState.set_health(veh.health)
	GameState.mode_changed.emit(true)
	visible = false
	set_collision_layer_value(2, false)
	GameState.post_notification(veh.vehicle_name)


func exit_vehicle() -> void:
	if _in_vehicle == null:
		return
	var veh: VehicleController = _in_vehicle
	veh.is_player_driven = false
	veh.ai_throttle = 0.0
	veh.ai_steer = 0.0
	veh.ai_drift = false

	# Safe exit side check (left first, then right, then rear, then roof fallback)
	var candidate_offsets: Array[Vector3] = [
		-veh.global_transform.basis.x * 2.6,
		veh.global_transform.basis.x * 2.6,
		veh.global_transform.basis.z * 3.4,
		Vector3(0.0, 2.2, 0.0),
	]
	var chosen_pos: Vector3 = veh.global_position + Vector3(0.0, 2.2, 0.0)
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	for off: Vector3 in candidate_offsets:
		var test_pos: Vector3 = veh.global_position + off
		var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(veh.global_position + Vector3.UP * 0.9, test_pos + Vector3.UP * 0.9, 1)
		var hit: Dictionary = space.intersect_ray(q)
		if hit.is_empty():
			var gy: float = TerrainHeight.get_surface_height(test_pos.x, test_pos.z)
			chosen_pos = Vector3(test_pos.x, maxf(gy + 0.1, TerrainHeight.SEA_LEVEL - 0.5), test_pos.z)
			break

	global_position = chosen_pos
	velocity = Vector3.ZERO
	visible = true
	set_collision_layer_value(2, true)
	_in_vehicle = null
	GameState.active_vehicle = null
	GameState.is_driving = false
	GameState.vehicle_speed_kmh = 0.0
	GameState.vehicle_rpm_norm = 0.0
	GameState.vehicle_drift_amount = 0.0
	GameState.mode_changed.emit(false)


func _physics_process(delta: float) -> void:
	if not GameState.has_started or GameState.is_paused:
		return

	if _in_vehicle != null:
		global_position = _in_vehicle.global_position
		GameState.set_action_context("EXIT", true)
		if GameState.consume_action_pressed():
			exit_vehicle()
		return

	# Find nearest vehicle for contextual ACTION button
	var nearest: VehicleController = _find_nearest_vehicle()
	GameState.nearby_vehicle = nearest
	if nearest != null:
		GameState.set_action_context("DRIVE", true)
		if GameState.consume_action_pressed():
			enter_vehicle(nearest)
			return
	else:
		# Allow other contextual systems (e.g. Race Gate) to override if not near vehicle
		if GameState.action_label == "DRIVE" or GameState.action_label == "EXIT":
			GameState.set_action_context("", false)

	var mv: Vector2 = GameState.get_move_vector()
	var cam: Camera3D = get_viewport().get_camera_3d()
	var forward: Vector3 = Vector3.FORWARD
	var right: Vector3 = Vector3.RIGHT
	if cam != null:
		forward = -cam.global_transform.basis.z
		forward.y = 0.0
		forward = forward.normalized()
		right = cam.global_transform.basis.x
		right.y = 0.0
		right = right.normalized()

	var move_dir: Vector3 = (right * mv.x - forward * mv.y)
	if move_dir.length_squared() > 0.001:
		move_dir = move_dir.normalized()

	_is_swimming = global_position.y < TerrainHeight.SEA_LEVEL - 0.15
	var target_speed: float = SWIM_SPEED if _is_swimming else (SPRINT_SPEED if GameState.is_sprint_held() else WALK_SPEED)

	velocity.x = lerpf(velocity.x, move_dir.x * target_speed, delta * 10.0)
	velocity.z = lerpf(velocity.z, move_dir.z * target_speed, delta * 10.0)

	if _is_swimming:
		var buoy: float = (TerrainHeight.SEA_LEVEL - 0.55 - global_position.y) * 5.0
		velocity.y = lerpf(velocity.y, buoy + (4.0 if GameState.is_drift_jump_held() else 0.0), delta * 6.0)
	else:
		if not is_on_floor():
			velocity.y -= GRAVITY * delta
		elif GameState.is_drift_jump_held():
			velocity.y = JUMP_VELOCITY

	move_and_slide()

	if move_dir.length_squared() > 0.04:
		var target_yaw: float = atan2(-move_dir.x, -move_dir.z)
		rotation.y = lerp_angle(rotation.y, target_yaw, delta * 10.0)

	_update_animations(delta, Vector2(velocity.x, velocity.z).length())


func _update_animations(delta: float, horiz_speed: float) -> void:
	if _model_root == null:
		return
	if _is_swimming:
		_anim_t += delta * 6.5
		_model_root.rotation.x = lerpf(_model_root.rotation.x, 1.15, delta * 6.0)
		_arm_l.rotation.x = sin(_anim_t) * 0.9 - 1.2
		_arm_r.rotation.x = -sin(_anim_t) * 0.9 - 1.2
		_leg_l.rotation.x = sin(_anim_t * 1.4) * 0.45
		_leg_r.rotation.x = -sin(_anim_t * 1.4) * 0.45
	elif horiz_speed > 0.4:
		_anim_t += delta * (horiz_speed * 1.85)
		_model_root.rotation.x = lerpf(_model_root.rotation.x, 0.08, delta * 8.0)
		var swing: float = sin(_anim_t) * 0.68
		_arm_l.rotation.x = swing
		_arm_r.rotation.x = -swing
		_leg_l.rotation.x = -swing
		_leg_r.rotation.x = swing
	else:
		_anim_t += delta * 2.0
		_model_root.rotation.x = lerpf(_model_root.rotation.x, 0.0, delta * 8.0)
		_arm_l.rotation.x = lerpf(_arm_l.rotation.x, sin(_anim_t) * 0.05, delta * 8.0)
		_arm_r.rotation.x = lerpf(_arm_r.rotation.x, -sin(_anim_t) * 0.05, delta * 8.0)
		_leg_l.rotation.x = lerpf(_leg_l.rotation.x, 0.0, delta * 8.0)
		_leg_r.rotation.x = lerpf(_leg_r.rotation.x, 0.0, delta * 8.0)


func _find_nearest_vehicle() -> VehicleController:
	var best: VehicleController = null
	var best_d: float = ENTER_RADIUS
	for node: Node in get_tree().get_nodes_in_group("vehicles"):
		var v: VehicleController = node as VehicleController
		if v == null:
			continue
		var d: float = global_position.distance_to(v.global_position)
		if d < best_d:
			best_d = d
			best = v
	return best
