class_name VehicleController
extends RigidBody3D

## Custom 60 Hz arcade-sim raycast vehicle supporting all 5 Vice Bay vehicles:
## Vice Infernus, Oceanic Cruiser, Neon GT, Coastal Buggy, and VCPD Interceptor.
## Features 4-ray suspension, lateral/forward velocity decomposition, hold-to-drift
## with >=0.6s auto nitro boost on release, Trail3D skid/exhaust ribbons, auto-headlights,
## brake lights, police lightbar, and >2.5s auto-flip recovery.

enum VehicleType { INFERNUS, CRUISER, NEON_GT, BUGGY, INTERCEPTOR }

const SPECS: Array = [
	{
		"name": "Vice Infernus",
		"color": Color(0.98, 0.24, 0.44),
		"accent": Color(0.14, 0.14, 0.18),
		"size": Vector3(2.08, 1.02, 4.45),
		"max_speed": 46.0,
		"accel": 28.0,
		"grip": 8.8,
		"drift_grip": 2.4,
		"susp_rest": 0.62,
		"susp_stiff": 42.0,
		"wheel_r": 0.40,
		"convertible": false,
		"police": false,
	},
	{
		"name": "Oceanic Cruiser",
		"color": Color(0.28, 0.88, 0.86),
		"accent": Color(0.96, 0.90, 0.78),
		"size": Vector3(2.12, 1.10, 4.75),
		"max_speed": 34.0,
		"accel": 19.0,
		"grip": 7.4,
		"drift_grip": 2.6,
		"susp_rest": 0.66,
		"susp_stiff": 36.0,
		"wheel_r": 0.39,
		"convertible": true,
		"police": false,
	},
	{
		"name": "Neon GT",
		"color": Color(0.76, 0.18, 0.96),
		"accent": Color(0.10, 0.95, 1.0),
		"size": Vector3(2.16, 1.14, 4.35),
		"max_speed": 41.0,
		"accel": 25.0,
		"grip": 7.0,
		"drift_grip": 1.85,
		"susp_rest": 0.60,
		"susp_stiff": 40.0,
		"wheel_r": 0.40,
		"convertible": false,
		"police": false,
	},
	{
		"name": "Coastal Buggy",
		"color": Color(1.0, 0.62, 0.14),
		"accent": Color(0.18, 0.18, 0.22),
		"size": Vector3(2.04, 1.32, 3.85),
		"max_speed": 36.0,
		"accel": 24.0,
		"grip": 7.6,
		"drift_grip": 2.5,
		"susp_rest": 0.84,
		"susp_stiff": 38.0,
		"wheel_r": 0.50,
		"convertible": true,
		"police": false,
	},
	{
		"name": "VCPD Interceptor",
		"color": Color(0.92, 0.95, 0.98),
		"accent": Color(0.10, 0.14, 0.24),
		"size": Vector3(2.10, 1.24, 4.60),
		"max_speed": 42.0,
		"accel": 26.0,
		"grip": 8.2,
		"drift_grip": 2.2,
		"susp_rest": 0.66,
		"susp_stiff": 42.0,
		"wheel_r": 0.42,
		"convertible": false,
		"police": true,
	},
]

@export var vehicle_type: int = VehicleType.INFERNUS
@export var is_player_driven: bool = false
@export var is_ai_controlled: bool = false

var vehicle_name: String = "Vice Infernus"
var health: float = 100.0
var is_police: bool = false
var siren_active: bool = false

# External control overrides (used by TrafficAI / PoliceAI)
var ai_throttle: float = 0.0
var ai_steer: float = 0.0
var ai_drift: bool = false

var _spec: Dictionary = {}
var _body_mat: StandardMaterial3D = null
var _headlight_mat: StandardMaterial3D = null
var _brakelight_mat: StandardMaterial3D = null
var _lightbar_red: StandardMaterial3D = null
var _lightbar_blue: StandardMaterial3D = null
var _wheel_nodes: Array[Node3D] = []
var _wheel_rays: Array[RayCast3D] = []
var _skid_trails: Array[Node3D] = []
var _boost_trails: Array[Node3D] = []
var _headlight_beam: SpotLight3D = null

var _steer_angle: float = 0.0
var _drift_charge: float = 0.0
var _was_drifting: bool = false
var _boost_timer: float = 0.0
var _flip_timer: float = 0.0
var _siren_phase: float = 0.0
var _damage_cooldown: float = 0.0
var _grounded_count: int = 0
var _wheel_spin: float = 0.0


func _ready() -> void:
	collision_layer = 4 # Vehicles
	collision_mask = 1 | 2 | 4 | 8 | 16
	mass = 1250.0
	linear_damp = 0.12
	angular_damp = 1.6
	contact_monitor = true
	max_contacts_reported = 4
	body_entered.connect(_on_body_entered)
	apply_vehicle_type(vehicle_type)


func apply_vehicle_type(type_idx: int) -> void:
	vehicle_type = clampi(type_idx, 0, SPECS.size() - 1)
	_spec = SPECS[vehicle_type] as Dictionary
	vehicle_name = _spec["name"] as String
	is_police = _spec["police"] as bool
	_rebuild_visuals_and_rays()


func repaint(new_color: Color) -> void:
	if _body_mat != null:
		_body_mat.albedo_color = new_color


func repair() -> void:
	health = 100.0
	if is_player_driven:
		GameState.set_health(health)


func _rebuild_visuals_and_rays() -> void:
	for child: Node in get_children():
		child.queue_free()
	_wheel_nodes.clear()
	_wheel_rays.clear()
	_skid_trails.clear()
	_boost_trails.clear()

	var sz: Vector3 = _spec["size"] as Vector3
	var body_col: Color = _spec["color"] as Color
	var accent_col: Color = _spec["accent"] as Color
	var wheel_r: float = _spec["wheel_r"] as float
	var susp_rest: float = _spec["susp_rest"] as float

	# Main collision box
	var col_shape: CollisionShape3D = CollisionShape3D.new()
	var box_sh: BoxShape3D = BoxShape3D.new()
	box_sh.size = Vector3(sz.x, sz.y * 0.85, sz.z)
	col_shape.shape = box_sh
	col_shape.position = Vector3(0.0, sz.y * 0.55, 0.0)
	add_child(col_shape)

	_body_mat = StandardMaterial3D.new()
	_body_mat.albedo_color = body_col
	_body_mat.metallic = 0.62
	_body_mat.roughness = 0.22
	_body_mat.clearcoat_enabled = true
	_body_mat.clearcoat = 0.85

	var accent_mat: StandardMaterial3D = StandardMaterial3D.new()
	accent_mat.albedo_color = accent_col
	accent_mat.roughness = 0.45

	var glass_mat: StandardMaterial3D = StandardMaterial3D.new()
	glass_mat.albedo_color = Color(0.06, 0.10, 0.16, 0.92)
	glass_mat.metallic = 0.8
	glass_mat.roughness = 0.08

	# Lower chassis
	var chassis_mesh: BoxMesh = BoxMesh.new()
	chassis_mesh.size = Vector3(sz.x, sz.y * 0.52, sz.z)
	var chassis: MeshInstance3D = MeshInstance3D.new()
	chassis.mesh = chassis_mesh
	chassis.position = Vector3(0.0, sz.y * 0.36, 0.0)
	chassis.material_override = _body_mat
	add_child(chassis)

	# Hood/splitter trim
	var hood_mesh: BoxMesh = BoxMesh.new()
	hood_mesh.size = Vector3(sz.x * 0.96, 0.14, sz.z * 0.98)
	var skirt: MeshInstance3D = MeshInstance3D.new()
	skirt.mesh = hood_mesh
	skirt.position = Vector3(0.0, 0.12, 0.0)
	skirt.material_override = accent_mat
	skirt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(skirt)

	# Cabin (open cockpit for convertibles / buggy)
	if not (_spec["convertible"] as bool):
		var cab_mesh: BoxMesh = BoxMesh.new()
		cab_mesh.size = Vector3(sz.x * 0.80, sz.y * 0.50, sz.z * 0.46)
		var cab: MeshInstance3D = MeshInstance3D.new()
		cab.mesh = cab_mesh
		cab.position = Vector3(0.0, sz.y * 0.84, 0.22)
		cab.material_override = accent_mat if is_police else _body_mat
		add_child(cab)

		var win_mesh: BoxMesh = BoxMesh.new()
		win_mesh.size = Vector3(sz.x * 0.82, sz.y * 0.34, sz.z * 0.42)
		var win: MeshInstance3D = MeshInstance3D.new()
		win.mesh = win_mesh
		win.position = Vector3(0.0, sz.y * 0.84, 0.22)
		win.material_override = glass_mat
		win.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(win)
	else:
		# Sleek windshield frame for convertible / buggy
		var ws_mesh: BoxMesh = BoxMesh.new()
		ws_mesh.size = Vector3(sz.x * 0.78, 0.48, 0.10)
		var ws: MeshInstance3D = MeshInstance3D.new()
		ws.mesh = ws_mesh
		ws.position = Vector3(0.0, sz.y * 0.82, -sz.z * 0.12)
		ws.rotation.x = 0.42
		ws.material_override = glass_mat
		ws.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(ws)

	# Rear spoiler for Infernus / Neon GT
	if vehicle_type == VehicleType.INFERNUS or vehicle_type == VehicleType.NEON_GT:
		var sp_mesh: BoxMesh = BoxMesh.new()
		sp_mesh.size = Vector3(sz.x * 0.92, 0.10, 0.36)
		var sp: MeshInstance3D = MeshInstance3D.new()
		sp.mesh = sp_mesh
		sp.position = Vector3(0.0, sz.y * 0.78, sz.z * 0.45)
		sp.material_override = accent_mat
		sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(sp)

	# Headlights (-Z forward)
	_headlight_mat = StandardMaterial3D.new()
	_headlight_mat.albedo_color = Color(1.0, 0.96, 0.84)
	_headlight_mat.emission_enabled = true
	_headlight_mat.emission = Color(1.0, 0.92, 0.72)
	_headlight_mat.emission_energy_multiplier = 2.6
	var hl_mesh: BoxMesh = BoxMesh.new()
	hl_mesh.size = Vector3(0.42, 0.18, 0.12)
	for sx: float in [-1.0, 1.0]:
		var hl: MeshInstance3D = MeshInstance3D.new()
		hl.mesh = hl_mesh
		hl.position = Vector3(sx * sz.x * 0.32, sz.y * 0.42, -sz.z * 0.50)
		hl.material_override = _headlight_mat
		hl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(hl)

	# Single forward spotlight for player car auto-headlights
	_headlight_beam = SpotLight3D.new()
	_headlight_beam.position = Vector3(0.0, sz.y * 0.55, -sz.z * 0.52)
	_headlight_beam.light_color = Color(1.0, 0.94, 0.80)
	_headlight_beam.light_energy = 2.6
	_headlight_beam.spot_range = 34.0
	_headlight_beam.spot_angle = 42.0
	_headlight_beam.visible = false
	add_child(_headlight_beam)

	# Brake / tail lights (+Z rear)
	_brakelight_mat = StandardMaterial3D.new()
	_brakelight_mat.albedo_color = Color(0.95, 0.10, 0.18)
	_brakelight_mat.emission_enabled = true
	_brakelight_mat.emission = Color(1.0, 0.08, 0.18)
	_brakelight_mat.emission_energy_multiplier = 1.6
	var bl_mesh: BoxMesh = BoxMesh.new()
	bl_mesh.size = Vector3(sz.x * 0.30, 0.16, 0.12)
	for sx: float in [-1.0, 1.0]:
		var bl: MeshInstance3D = MeshInstance3D.new()
		bl.mesh = bl_mesh
		bl.position = Vector3(sx * sz.x * 0.30, sz.y * 0.42, sz.z * 0.50)
		bl.material_override = _brakelight_mat
		bl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(bl)

	# Police flashing lightbar
	if is_police:
		_lightbar_red = StandardMaterial3D.new()
		_lightbar_red.albedo_color = Color(1.0, 0.1, 0.15)
		_lightbar_red.emission_enabled = true
		_lightbar_red.emission = Color(1.0, 0.1, 0.15)
		_lightbar_red.emission_energy_multiplier = 4.2
		_lightbar_blue = StandardMaterial3D.new()
		_lightbar_blue.albedo_color = Color(0.1, 0.45, 1.0)
		_lightbar_blue.emission_enabled = true
		_lightbar_blue.emission = Color(0.1, 0.5, 1.0)
		_lightbar_blue.emission_energy_multiplier = 4.2
		var bar_mesh: BoxMesh = BoxMesh.new()
		bar_mesh.size = Vector3(0.56, 0.18, 0.28)
		var red_mi: MeshInstance3D = MeshInstance3D.new()
		red_mi.mesh = bar_mesh
		red_mi.position = Vector3(-0.32, sz.y * 1.18, 0.12)
		red_mi.material_override = _lightbar_red
		red_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(red_mi)
		var blue_mi: MeshInstance3D = MeshInstance3D.new()
		blue_mi.mesh = bar_mesh
		blue_mi.position = Vector3(0.32, sz.y * 1.18, 0.12)
		blue_mi.material_override = _lightbar_blue
		blue_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(blue_mi)

	# 4 Wheels + RayCast3D suspension probes
	var wheel_offsets: Array[Vector3] = [
		Vector3(-sz.x * 0.48, 0.34, -sz.z * 0.33), # FL
		Vector3(sz.x * 0.48, 0.34, -sz.z * 0.33),  # FR
		Vector3(-sz.x * 0.48, 0.34, sz.z * 0.33),  # RL
		Vector3(sz.x * 0.48, 0.34, sz.z * 0.33),   # RR
	]
	var tire_mesh: CylinderMesh = CylinderMesh.new()
	tire_mesh.top_radius = wheel_r
	tire_mesh.bottom_radius = wheel_r
	tire_mesh.height = 0.28
	tire_mesh.radial_segments = 14
	var tire_mat: StandardMaterial3D = StandardMaterial3D.new()
	tire_mat.albedo_color = Color(0.08, 0.08, 0.10)
	tire_mat.roughness = 0.88

	for i: int in range(4):
		var wo: Vector3 = wheel_offsets[i]
		var ray: RayCast3D = RayCast3D.new()
		ray.position = wo + Vector3(0.0, 0.12, 0.0)
		ray.target_position = Vector3(0.0, -(susp_rest + wheel_r + 0.15), 0.0)
		ray.collision_mask = 1
		ray.enabled = true
		add_child(ray)
		_wheel_rays.append(ray)

		var wpivot: Node3D = Node3D.new()
		wpivot.position = wo + Vector3(0.0, -susp_rest * 0.35, 0.0)
		var wmi: MeshInstance3D = MeshInstance3D.new()
		wmi.mesh = tire_mesh
		wmi.rotation.z = PI * 0.5
		wmi.material_override = tire_mat
		wpivot.add_child(wmi)
		add_child(wpivot)
		_wheel_nodes.append(wpivot)

		# Rear tire Trail3D skid marks (Godot 4.8 native Trail3D node!)
		if i >= 2:
			var skid: Node3D = _create_trail_node(Vector3(wo.x, 0.08, wo.z), 0.26, 0.65, Color(0.06, 0.06, 0.08, 0.72), false)
			if skid != null:
				add_child(skid)
				_skid_trails.append(skid)

	# Exhaust auto-boost Trail3D ribbons
	for sx: float in [-0.45, 0.45]:
		var flame: Node3D = _create_trail_node(Vector3(sx, 0.36, sz.z * 0.52), 0.28, 0.28, Color(0.14, 0.94, 1.0, 0.95), true)
		if flame != null:
			add_child(flame)
			_boost_trails.append(flame)


func _create_trail_node(pos: Vector3, width: float, lifetime: float, col: Color, additive: bool) -> Node3D:
	if not ClassDB.class_exists("Trail3D"):
		return null
	var trail: Node3D = ClassDB.instantiate("Trail3D") as Node3D
	if trail == null:
		return null
	trail.position = pos
	trail.set("emitting", false)
	trail.set("limit_mode", 0) # Time
	trail.set("lifetime", lifetime)
	trail.set("width", width)
	trail.set("min_section_length", 0.18)
	trail.set("color", col)
	trail.set("mesh_alignment", 1 if additive else 0)
	trail.set("material_mode", 1 if additive else 0)
	return trail


func _physics_process(delta: float) -> void:
	if _damage_cooldown > 0.0:
		_damage_cooldown -= delta

	var throttle: float = 0.0
	var steer_input: float = 0.0
	var drift_held: bool = false

	if is_player_driven and GameState.has_started and not GameState.is_paused:
		var mv: Vector2 = GameState.get_move_vector()
		throttle = -mv.y
		steer_input = -mv.x
		drift_held = GameState.is_drift_jump_held()
		if GameState.is_sprint_held() and _boost_timer < 0.25:
			_boost_timer = 0.35
			GameState.boost_triggered.emit(0.4)
	elif is_ai_controlled:
		throttle = ai_throttle
		steer_input = ai_steer
		drift_held = ai_drift

	# Handle drift charge -> automatic nitro boost on release after >= 0.6s
	if drift_held and absf(linear_velocity.dot(-global_transform.basis.z)) > 6.5:
		_drift_charge = minf(_drift_charge + delta, 2.0)
		_was_drifting = true
	elif _was_drifting:
		if _drift_charge >= 0.6:
			_boost_timer = clampf(0.85 + _drift_charge * 0.45, 0.9, 1.8)
			if is_player_driven:
				GameState.boost_triggered.emit(_drift_charge)
		_drift_charge = 0.0
		_was_drifting = false

	if _boost_timer > 0.0:
		_boost_timer -= delta

	# Speed-sensitive steering
	var forward_dir: Vector3 = -global_transform.basis.z
	var right_dir: Vector3 = global_transform.basis.x
	var fwd_speed: float = linear_velocity.dot(forward_dir)
	var lat_speed: float = linear_velocity.dot(right_dir)
	var speed_ratio: float = clampf(absf(fwd_speed) / maxf(_spec["max_speed"] as float, 1.0), 0.0, 1.0)
	var target_steer: float = steer_input * lerpf(0.58, 0.28, speed_ratio)
	_steer_angle = lerpf(_steer_angle, target_steer, delta * 9.0)

	# 4-Ray suspension
	var susp_rest: float = _spec["susp_rest"] as float
	var susp_stiff: float = _spec["susp_stiff"] as float
	var wheel_r: float = _spec["wheel_r"] as float
	_grounded_count = 0

	for i: int in range(4):
		var ray: RayCast3D = _wheel_rays[i]
		ray.force_raycast_update()
		var wpivot: Node3D = _wheel_nodes[i]
		if ray.is_colliding():
			_grounded_count += 1
			var hit_pt: Vector3 = ray.get_collision_point()
			var dist: float = ray.global_position.distance_to(hit_pt)
			var comp: float = clampf((susp_rest + wheel_r + 0.12) - dist, 0.0, susp_rest)
			var up_vel: float = linear_velocity.dot(global_transform.basis.y)
			var f_mag: float = (comp * susp_stiff - up_vel * 4.8) * mass * 0.25
			if f_mag > 0.0:
				var offset: Vector3 = ray.global_position - global_position
				apply_force(global_transform.basis.y * f_mag, offset)
			wpivot.position.y = ray.position.y - maxf(0.25, dist - wheel_r)
		else:
			wpivot.position.y = ray.position.y - susp_rest

		# Front wheel steering + spin visual
		if i < 2:
			wpivot.rotation.y = _steer_angle
		_wheel_spin += fwd_speed * delta * 0.65
		if wpivot.get_child_count() > 0:
			(wpivot.get_child(0) as Node3D).rotation.x = -_wheel_spin

	# Driving forces when grounded
	if _grounded_count > 0:
		var max_spd: float = (_spec["max_speed"] as float) * (1.35 if _boost_timer > 0.0 else 1.0)
		var accel: float = (_spec["accel"] as float) * (1.85 if _boost_timer > 0.0 else 1.0)
		var in_sand: bool = TerrainHeight.is_beach(global_position.x, global_position.z) and vehicle_type != VehicleType.BUGGY
		if in_sand:
			max_spd *= 0.72
			accel *= 0.76

		if absf(throttle) > 0.05:
			var push: float = throttle * accel * mass
			if throttle > 0.0 and fwd_speed > max_spd:
				push = 0.0
			elif throttle < 0.0 and fwd_speed < -max_spd * 0.45:
				push = 0.0
			apply_central_force(forward_dir * push)
		elif _boost_timer > 0.0:
			apply_central_force(forward_dir * accel * 0.9 * mass)
		else:
			# Natural engine braking
			apply_central_force(forward_dir * (-fwd_speed * 0.75 * mass))

		# Lateral grip decomposition (lowers rear grip during drift!)
		var grip: float = (_spec["drift_grip"] as float) if drift_held else (_spec["grip"] as float)
		apply_central_force(right_dir * (-lat_speed * grip * mass * 0.52))

		# Arcade yaw steering torque scaled by movement speed
		var turn_sign: float = 1.0 if fwd_speed >= -0.5 else -1.0
		var speed_factor: float = clampf(absf(fwd_speed) / 7.5, 0.0, 1.0)
		var yaw_boost: float = 1.48 if drift_held else 1.0
		apply_torque(Vector3.UP * (_steer_angle * turn_sign * speed_factor * yaw_boost * mass * 9.5))

	# Keep player safely above deep seabed
	if global_position.y < TerrainHeight.SEA_LEVEL - 1.2:
		linear_velocity *= 0.92
		apply_central_force(Vector3.UP * mass * 24.0)

	# Auto-flip recovery after >2.5 seconds upside down / heavily tilted
	if global_transform.basis.y.dot(Vector3.UP) < 0.35:
		_flip_timer += delta
		if _flip_timer > 2.5:
			_flip_timer = 0.0
			var yaw: float = rotation.y
			rotation = Vector3(0.0, yaw, 0.0)
			global_position.y += 1.8
			linear_velocity = Vector3.ZERO
			angular_velocity = Vector3.ZERO
	else:
		_flip_timer = 0.0

	# Update lights, Trail3D ribbons, siren, and audio telemetry
	var lights_on: bool = GameState.should_headlights_be_on()
	if _headlight_mat != null:
		_headlight_mat.emission_energy_multiplier = 3.6 if lights_on else 0.4
	if _headlight_beam != null:
		_headlight_beam.visible = is_player_driven and lights_on
	if _brakelight_mat != null:
		_brakelight_mat.emission_energy_multiplier = 4.0 if (throttle < -0.1 or drift_held) else 1.1

	var drifting_vis: bool = _grounded_count > 0 and (drift_held or absf(lat_speed) > 4.2) and absf(fwd_speed) > 5.0
	for tr: Node3D in _skid_trails:
		tr.set("emitting", drifting_vis)
	for bt: Node3D in _boost_trails:
		bt.set("emitting", _boost_timer > 0.0)

	if is_police and (siren_active or GameState.wanted_stars > 0):
		_siren_phase += delta * 10.0
		var flash: bool = sin(_siren_phase) > 0.0
		if _lightbar_red != null:
			_lightbar_red.emission_energy_multiplier = 6.0 if flash else 0.6
		if _lightbar_blue != null:
			_lightbar_blue.emission_energy_multiplier = 0.6 if flash else 6.0

	if is_player_driven:
		GameState.vehicle_speed_kmh = absf(fwd_speed) * 3.6
		GameState.vehicle_rpm_norm = clampf(absf(fwd_speed) / maxf(_spec["max_speed"] as float, 1.0), 0.0, 1.0)
		GameState.vehicle_drift_amount = clampf((absf(lat_speed) / 10.0) if drifting_vis else 0.0, 0.0, 1.0)


func _on_body_entered(body: Node) -> void:
	if _damage_cooldown > 0.0 or not is_player_driven:
		return
	var spd: float = linear_velocity.length()
	if spd < 6.0:
		return
	_damage_cooldown = 0.45
	var intensity: float = clampf((spd - 6.0) / 28.0, 0.1, 1.0)
	GameState.collision_impact.emit(intensity)
	if body.is_in_group("traffic") or body.is_in_group("pedestrians"):
		GameState.add_wanted_heat(14.0 if body.is_in_group("pedestrians") else 8.0)
		health = maxf(10.0, health - intensity * 8.0)
		GameState.set_health(health)
