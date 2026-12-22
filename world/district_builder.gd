class_name DistrictBuilder
extends Node3D

## Procedurally constructs all 5 seamless districts of Vice Bay driven strictly by
## TerrainHeight.get_height(x, z), using lean MultiMeshInstance3D batching and
## Godot 4.8 Mobile-friendly custom shaders.

var asphalt_materials: Array[ShaderMaterial] = []
var ocean_material: ShaderMaterial = null
var neon_materials: Array[ShaderMaterial] = []
var _ferris_wheel_pivot: Node3D = null
var _boats: Array[Node3D] = []
var _boat_base_y: PackedFloat32Array = PackedFloat32Array()
var _anim_time: float = 0.0

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

var _palm_transforms: Array[Transform3D] = []
var _streetlight_transforms: Array[Transform3D] = []
var _umbrella_transforms: Array[Transform3D] = []
var _bollard_transforms: Array[Transform3D] = []


func _ready() -> void:
	_rng.seed = 480605 # Deterministic Vice Bay skyline
	ProceduralTextures.ensure_initialized()
	build_world()


func _process(delta: float) -> void:
	_anim_time += delta
	if _ferris_wheel_pivot != null:
		_ferris_wheel_pivot.rotate_z(delta * 0.22)
	for i: int in range(_boats.size()):
		var b: Node3D = _boats[i]
		b.position.y = _boat_base_y[i] + sin(_anim_time * 1.4 + float(i) * 1.3) * 0.22
		b.rotation.z = sin(_anim_time * 1.1 + float(i) * 0.9) * 0.04


func set_weather_wetness(wetness: float) -> void:
	for mat: ShaderMaterial in asphalt_materials:
		mat.set_shader_parameter("wetness", clampf(wetness, 0.0, 1.0))


func set_ocean_colors(shallow: Color, deep: Color, sky_ref: Color) -> void:
	if ocean_material == null:
		return
	ocean_material.set_shader_parameter("shallow_color", shallow)
	ocean_material.set_shader_parameter("deep_color", deep)
	ocean_material.set_shader_parameter("sky_reflect_color", sky_ref)


func build_world() -> void:
	_build_terrain()
	_build_ocean()
	_build_roads()
	_build_ocean_drive_hotels()
	_build_vice_beach_and_pier()
	_build_downtown_skyline()
	_build_causeway_marina()
	_build_stunt_yard_and_garage()
	_populate_multimesh_props()


func _build_terrain() -> void:
	var grid_x: int = 84
	var grid_z: int = 84
	var min_x: float = TerrainHeight.WORLD_MIN_X
	var max_x: float = TerrainHeight.WORLD_MAX_X
	var min_z: float = TerrainHeight.WORLD_MIN_Z
	var max_z: float = TerrainHeight.WORLD_MAX_Z

	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var dx: float = (max_x - min_x) / float(grid_x)
	var dz: float = (max_z - min_z) / float(grid_z)

	for gz: int in range(grid_z):
		for gx: int in range(grid_x):
			var x0: float = min_x + float(gx) * dx
			var x1: float = x0 + dx
			var z0: float = min_z + float(gz) * dz
			var z1: float = z0 + dz

			var v00: Vector3 = Vector3(x0, TerrainHeight.get_height(x0, z0), z0)
			var v10: Vector3 = Vector3(x1, TerrainHeight.get_height(x1, z0), z0)
			var v01: Vector3 = Vector3(x0, TerrainHeight.get_height(x0, z1), z1)
			var v11: Vector3 = Vector3(x1, TerrainHeight.get_height(x1, z1), z1)

			_add_terrain_vertex(st, v00)
			_add_terrain_vertex(st, v10)
			_add_terrain_vertex(st, v01)

			_add_terrain_vertex(st, v10)
			_add_terrain_vertex(st, v11)
			_add_terrain_vertex(st, v01)

	st.generate_normals()
	var mesh: ArrayMesh = st.commit()

	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = ProceduralTextures.get_texture("sand_albedo")
	mat.roughness = 0.88
	mat.uv1_scale = Vector3(1.0, 1.0, 1.0)

	var body: StaticBody3D = StaticBody3D.new()
	body.name = "TerrainBody"
	body.collision_layer = 1
	body.collision_mask = 0

	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = "TerrainMesh"
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(mi)

	var col: CollisionShape3D = CollisionShape3D.new()
	col.shape = mesh.create_trimesh_shape()
	body.add_child(col)

	add_child(body)


func _add_terrain_vertex(st: SurfaceTool, pos: Vector3) -> void:
	var c: Color = Color(0.28, 0.36, 0.28)
	if pos.y < TerrainHeight.SEA_LEVEL - 0.15:
		c = Color(0.45, 0.42, 0.34) # Sandy seabed
	elif TerrainHeight.is_beach(pos.x, pos.z):
		var wet_t: float = clampf(1.0 - (pos.y - TerrainHeight.SEA_LEVEL) / 0.55, 0.0, 1.0)
		var dry_sand: Color = Color(0.95, 0.84, 0.62)
		var wet_sand: Color = Color(0.68, 0.56, 0.40)
		c = dry_sand.lerp(wet_sand, wet_t)
	elif pos.x >= TerrainHeight.STUNT_MIN_X and pos.x <= TerrainHeight.STUNT_MAX_X and pos.z >= TerrainHeight.STUNT_MIN_Z and pos.z <= TerrainHeight.STUNT_MAX_Z:
		c = Color(0.42, 0.40, 0.42) # Stunt concrete apron
	elif pos.x < -30.0:
		c = Color(0.28, 0.29, 0.34) # Urban plaza base
	elif TerrainHeight.is_on_marina_island(pos.x, pos.z):
		c = Color(0.86, 0.78, 0.60) # Marina island sand/plaza
	else:
		c = Color(0.32, 0.46, 0.30) # Ocean Drive grassy strip

	st.set_color(c)
	st.set_uv(Vector2(pos.x * 0.08, pos.z * 0.08))
	st.add_vertex(pos)


func _build_ocean() -> void:
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2(720.0, 760.0)
	plane.subdivide_width = 52
	plane.subdivide_depth = 52

	var shader: Shader = load("res://shaders/ocean.gdshader") as Shader
	ocean_material = ShaderMaterial.new()
	ocean_material.shader = shader

	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = "ViceOcean"
	mi.mesh = plane
	mi.material_override = ocean_material
	mi.position = Vector3(135.0, TerrainHeight.SEA_LEVEL, 0.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _make_asphalt_material(uv_scale: Vector2) -> ShaderMaterial:
	var shader: Shader = load("res://shaders/wet_asphalt.gdshader") as Shader
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("albedo_tex", ProceduralTextures.get_texture("asphalt_albedo"))
	mat.set_shader_parameter("rough_tex", ProceduralTextures.get_texture("asphalt_rough"))
	mat.set_shader_parameter("normal_tex", ProceduralTextures.get_texture("asphalt_normal"))
	mat.set_shader_parameter("uv_scale", uv_scale)
	mat.set_shader_parameter("wetness", 0.22)
	asphalt_materials.append(mat)
	return mat


func _make_neon_material(tex_key: String, glow_col: Color, energy: float = 2.6, pulse_speed: float = 2.0) -> ShaderMaterial:
	var shader: Shader = load("res://shaders/neon_sign.gdshader") as Shader
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("sign_tex", ProceduralTextures.get_texture(tex_key))
	mat.set_shader_parameter("glow_color", glow_col)
	mat.set_shader_parameter("emission_energy", energy)
	mat.set_shader_parameter("pulse_speed", pulse_speed)
	neon_materials.append(mat)
	return mat


func _add_box_static(parent: Node3D, node_name: String, pos: Vector3, size: Vector3, mat: Material, rot_y: float = 0.0, cast_shadow: bool = true) -> MeshInstance3D:
	var body: StaticBody3D = StaticBody3D.new()
	body.name = node_name
	body.position = pos
	body.rotation.y = rot_y
	body.collision_layer = 1
	body.collision_mask = 0

	var box: BoxMesh = BoxMesh.new()
	box.size = size
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = box
	mi.material_override = mat
	if not cast_shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(mi)

	var col: CollisionShape3D = CollisionShape3D.new()
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)

	parent.add_child(body)
	return mi


func _add_road_strip(parent: Node3D, node_name: String, pos: Vector3, width: float, length: float, rot_y: float = 0.0) -> void:
	var mesh: PlaneMesh = PlaneMesh.new()
	mesh.size = Vector2(width, length)
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.position = pos
	mi.rotation.y = rot_y
	mi.material_override = _make_asphalt_material(Vector2(1.0, maxf(1.0, length / 18.0)))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


func _build_roads() -> void:
	var roads: Node3D = Node3D.new()
	roads.name = "RoadNetwork"
	add_child(roads)

	var y_road: float = TerrainHeight.CITY_HEIGHT + 0.06
	# Ocean Drive main boulevard
	var od_len: float = TerrainHeight.OCEAN_DRIVE_MAX_Z - TerrainHeight.OCEAN_DRIVE_MIN_Z
	_add_road_strip(roads, "OceanDrive", Vector3(TerrainHeight.OCEAN_DRIVE_X, y_road, 0.0), TerrainHeight.OCEAN_DRIVE_WIDTH, od_len, 0.0)

	# Sidewalk boardwalk along east edge of Ocean Drive
	var walk_mat: StandardMaterial3D = StandardMaterial3D.new()
	walk_mat.albedo_texture = ProceduralTextures.get_texture("concrete_albedo")
	walk_mat.roughness = 0.80
	walk_mat.uv1_scale = Vector3(2.0, 24.0, 1.0)
	_add_box_static(roads, "OceanBoardwalk", Vector3(14.5, TerrainHeight.CITY_HEIGHT + 0.08, 0.0), Vector3(5.0, 0.22, od_len), walk_mat, 0.0, false)

	# Queue coastal bollards & streetlights & palm trees along Ocean Drive
	var z: float = -164.0
	while z <= 164.0:
		if absf(z - TerrainHeight.PIER_Z) > 9.0:
			_bollard_transforms.append(Transform3D(Basis.IDENTITY, Vector3(16.6, TerrainHeight.CITY_HEIGHT + 0.45, z)))
		if int(roundf(z)) % 24 == 0:
			if absf(z - TerrainHeight.CAUSEWAY_Z) > 12.0:
				_palm_transforms.append(Transform3D(Basis.IDENTITY.rotated(Vector3.UP, _rng.randf() * TAU), Vector3(15.2, TerrainHeight.CITY_HEIGHT + 0.1, z)))
			_palm_transforms.append(Transform3D(Basis.IDENTITY.rotated(Vector3.UP, _rng.randf() * TAU), Vector3(-6.2, TerrainHeight.CITY_HEIGHT + 0.1, z + 8.0)))
			_streetlight_transforms.append(Transform3D(Basis.IDENTITY.rotated(Vector3.UP, PI * 0.5), Vector3(12.6, TerrainHeight.CITY_HEIGHT, z)))
			_streetlight_transforms.append(Transform3D(Basis.IDENTITY.rotated(Vector3.UP, -PI * 0.5), Vector3(-4.6, TerrainHeight.CITY_HEIGHT, z)))
		z += 12.0

	# Downtown N-S avenues
	for ax: float in TerrainHeight.DOWNTOWN_AVENUE_X:
		_add_road_strip(roads, "Ave_%d" % int(ax), Vector3(ax, y_road, 24.0), TerrainHeight.AVENUE_WIDTH, 316.0, 0.0)
		var lz: float = -120.0
		while lz <= 168.0:
			_streetlight_transforms.append(Transform3D(Basis.IDENTITY.rotated(Vector3.UP, PI * 0.5), Vector3(ax + 7.6, TerrainHeight.CITY_HEIGHT, lz)))
			lz += 36.0

	# Downtown E-W cross streets
	for cz: float in TerrainHeight.DOWNTOWN_CROSS_Z:
		_add_road_strip(roads, "Cross_%d" % int(cz), Vector3(-88.0, y_road + 0.01, cz), TerrainHeight.AVENUE_WIDTH, 184.0, PI * 0.5)


func _build_ocean_drive_hotels() -> void:
	var group: Node3D = Node3D.new()
	group.name = "OceanDriveHotels"
	add_child(group)

	var stucco_keys: Array[String] = ["stucco_coral", "stucco_mint", "stucco_cream", "stucco_blush", "stucco_sky"]
	var neon_specs: Array = [
		["neon_magenta", Color(1.0, 0.18, 0.68)],
		["neon_cyan", Color(0.12, 0.94, 1.0)],
		["neon_sunset", Color(1.0, 0.54, 0.18)],
	]

	var z_positions: Array[float] = [-148.0, -112.0, -76.0, -40.0, -4.0, 32.0, 68.0, 104.0, 140.0]
	for i: int in range(z_positions.size()):
		var hz: float = z_positions[i]
		# Keep cross-street clearance at z=-124, -24, 76
		if absf(hz - (-124.0)) < 16.0 or absf(hz - (-24.0)) < 16.0 or absf(hz - 76.0) < 16.0:
			hz += 18.0
		var w: float = _rng.randf_range(16.0, 22.0)
		var d: float = _rng.randf_range(14.0, 19.0)
		var h: float = _rng.randf_range(14.0, 26.0)
		var hx: float = -21.0
		var base_y: float = TerrainHeight.get_height(hx, hz)

		var stucco_mat: StandardMaterial3D = StandardMaterial3D.new()
		stucco_mat.albedo_texture = ProceduralTextures.get_texture(stucco_keys[i % stucco_keys.size()])
		stucco_mat.roughness = 0.72

		_add_box_static(group, "Hotel_%d" % i, Vector3(hx, base_y + h * 0.5, hz), Vector3(d, h, w), stucco_mat)
		# Art Deco stepped crown
		_add_box_static(group, "HotelCrown_%d" % i, Vector3(hx - 0.8, base_y + h + 2.2, hz), Vector3(d * 0.62, 4.4, w * 0.45), stucco_mat, 0.0, false)

		# Glowing neon band / marquee facing Ocean Drive (+X)
		var ns: Array = neon_specs[i % neon_specs.size()] as Array
		var neon_mat: ShaderMaterial = _make_neon_material(ns[0] as String, ns[1] as Color, 2.8, 1.6 + float(i % 3) * 0.5)
		var sign_mesh: BoxMesh = BoxMesh.new()
		sign_mesh.size = Vector3(0.45, 2.1, w * 0.72)
		var sign_mi: MeshInstance3D = MeshInstance3D.new()
		sign_mi.mesh = sign_mesh
		sign_mi.material_override = neon_mat
		sign_mi.position = Vector3(hx + d * 0.5 + 0.25, base_y + h * 0.66, hz)
		sign_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		group.add_child(sign_mi)

		# Vertical Art Deco neon fin
		var fin_mesh: BoxMesh = BoxMesh.new()
		fin_mesh.size = Vector3(0.6, h * 0.72, 0.55)
		var fin_mi: MeshInstance3D = MeshInstance3D.new()
		fin_mi.mesh = fin_mesh
		fin_mi.material_override = neon_mat
		fin_mi.position = Vector3(hx + d * 0.5 + 0.35, base_y + h * 0.55, hz + w * 0.28)
		fin_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		group.add_child(fin_mi)

		# Warm dark hotel window strips
		var win_mat: StandardMaterial3D = StandardMaterial3D.new()
		win_mat.albedo_color = Color(0.14, 0.16, 0.24)
		win_mat.emission_enabled = true
		win_mat.emission = Color(1.0, 0.76, 0.45)
		win_mat.emission_energy_multiplier = 0.65
		win_mat.roughness = 0.2
		var floors: int = mini(4, int(h / 4.8))
		for f: int in range(floors):
			var wm: BoxMesh = BoxMesh.new()
			wm.size = Vector3(0.18, 1.3, w * 0.78)
			var wmi: MeshInstance3D = MeshInstance3D.new()
			wmi.mesh = wm
			wmi.material_override = win_mat
			wmi.position = Vector3(hx + d * 0.5 + 0.08, base_y + 4.0 + float(f) * 4.2, hz)
			wmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			group.add_child(wmi)


func _build_vice_beach_and_pier() -> void:
	var group: Node3D = Node3D.new()
	group.name = "ViceBeachAndPier"
	add_child(group)

	# Beach umbrellas along Vice Beach sand
	var uz: float = -150.0
	while uz <= 165.0:
		if absf(uz - TerrainHeight.PIER_Z) > 16.0 and absf(uz - TerrainHeight.CAUSEWAY_Z) > 16.0:
			var ux: float = TerrainHeight.get_shore_x(uz) - _rng.randf_range(12.0, 24.0)
			var uy: float = TerrainHeight.get_height(ux, uz)
			if uy > TerrainHeight.SEA_LEVEL + 0.25:
				_umbrella_transforms.append(Transform3D(Basis.IDENTITY.rotated(Vector3.UP, _rng.randf() * TAU), Vector3(ux, uy, uz)))
		uz += 15.0

	# Raised wooden pier
	var wood_mat: StandardMaterial3D = StandardMaterial3D.new()
	wood_mat.albedo_texture = ProceduralTextures.get_texture("wood_albedo")
	wood_mat.roughness_texture = ProceduralTextures.get_texture("wood_rough")
	wood_mat.roughness = 0.86
	wood_mat.uv1_scale = Vector3(1.0, 14.0, 1.0)

	var pier_len: float = TerrainHeight.PIER_END_X - TerrainHeight.PIER_START_X
	var pier_cx: float = (TerrainHeight.PIER_START_X + TerrainHeight.PIER_END_X) * 0.5
	var pier_w: float = TerrainHeight.PIER_HALF_WIDTH * 2.0
	_add_box_static(group, "PierDeck", Vector3(pier_cx + 3.0, TerrainHeight.PIER_DECK_Y - 0.25, TerrainHeight.PIER_Z), Vector3(pier_len - 6.0, 0.5, pier_w), wood_mat)

	# Ramp connecting boardwalk up to pier deck
	var ramp_len: float = 6.5
	var ramp_slope: float = atan2(TerrainHeight.PIER_DECK_Y - TerrainHeight.CITY_HEIGHT, ramp_len)
	var ramp_body: StaticBody3D = StaticBody3D.new()
	ramp_body.name = "PierRamp"
	ramp_body.position = Vector3(TerrainHeight.PIER_START_X + ramp_len * 0.5, (TerrainHeight.CITY_HEIGHT + TerrainHeight.PIER_DECK_Y) * 0.5 - 0.25, TerrainHeight.PIER_Z)
	ramp_body.rotation.z = ramp_slope
	ramp_body.collision_layer = 1
	ramp_body.collision_mask = 0
	var rbox: BoxMesh = BoxMesh.new()
	rbox.size = Vector3(ramp_len + 0.6, 0.5, pier_w)
	var rmi: MeshInstance3D = MeshInstance3D.new()
	rmi.mesh = rbox
	rmi.material_override = wood_mat
	ramp_body.add_child(rmi)
	var rcol: CollisionShape3D = CollisionShape3D.new()
	var rshape: BoxShape3D = BoxShape3D.new()
	rshape.size = rbox.size
	rcol.shape = rshape
	ramp_body.add_child(rcol)
	group.add_child(ramp_body)

	# Pier pilings down to seabed
	var piling_mat: StandardMaterial3D = StandardMaterial3D.new()
	piling_mat.albedo_color = Color(0.24, 0.19, 0.14)
	piling_mat.roughness = 0.92
	var px: float = TerrainHeight.PIER_START_X + 8.0
	while px <= TerrainHeight.PIER_END_X:
		for side: float in [-1.0, 1.0]:
			var pz: float = TerrainHeight.PIER_Z + side * (TerrainHeight.PIER_HALF_WIDTH - 0.8)
			var ground_y: float = TerrainHeight.get_height(px, pz)
			var top_y: float = TerrainHeight.PIER_DECK_Y
			var ph: float = maxf(2.0, top_y - ground_y + 1.0)
			var pmesh: CylinderMesh = CylinderMesh.new()
			pmesh.top_radius = 0.35
			pmesh.bottom_radius = 0.42
			pmesh.height = ph
			var pmi: MeshInstance3D = MeshInstance3D.new()
			pmi.mesh = pmesh
			pmi.material_override = piling_mat
			pmi.position = Vector3(px, ground_y + ph * 0.5 - 0.5, pz)
			pmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			group.add_child(pmi)
		if int(px) % 24 == 0:
			_streetlight_transforms.append(Transform3D(Basis.IDENTITY, Vector3(px, TerrainHeight.PIER_DECK_Y, TerrainHeight.PIER_Z - TerrainHeight.PIER_HALF_WIDTH + 0.6)))
		px += 12.0

	# Rotating illuminated Ferris Wheel at end of Pier
	_build_ferris_wheel(group, TerrainHeight.FERRIS_WHEEL_POS)


func _build_ferris_wheel(parent: Node3D, base_pos: Vector3) -> void:
	var wheel_root: Node3D = Node3D.new()
	wheel_root.name = "ViceFerrisWheel"
	wheel_root.position = base_pos
	parent.add_child(wheel_root)

	var steel_mat: StandardMaterial3D = StandardMaterial3D.new()
	steel_mat.albedo_color = Color(0.82, 0.84, 0.90)
	steel_mat.metallic = 0.55
	steel_mat.roughness = 0.35

	var neon_mag: ShaderMaterial = _make_neon_material("neon_magenta", Color(1.0, 0.16, 0.72), 3.0, 1.8)
	var neon_cyn: ShaderMaterial = _make_neon_material("neon_cyan", Color(0.10, 0.95, 1.0), 3.0, 2.3)

	# A-frame legs
	var hub_y: float = 16.5
	for side_z: float in [-2.6, 2.6]:
		for lean_x: float in [-1.0, 1.0]:
			var leg_mesh: BoxMesh = BoxMesh.new()
			leg_mesh.size = Vector3(0.7, 19.0, 0.7)
			var leg: MeshInstance3D = MeshInstance3D.new()
			leg.mesh = leg_mesh
			leg.material_override = steel_mat
			leg.position = Vector3(lean_x * 4.5, hub_y * 0.5, side_z)
			leg.rotation.z = lean_x * 0.25
			leg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			wheel_root.add_child(leg)

	_ferris_wheel_pivot = Node3D.new()
	_ferris_wheel_pivot.name = "WheelPivot"
	_ferris_wheel_pivot.position = Vector3(0.0, hub_y, 0.0)
	wheel_root.add_child(_ferris_wheel_pivot)

	var radius: float = 12.5
	var rim_mesh: TorusMesh = TorusMesh.new()
	rim_mesh.inner_radius = radius - 0.35
	rim_mesh.outer_radius = radius + 0.35
	rim_mesh.rings = 28
	rim_mesh.ring_segments = 8
	for rim_z: float in [-1.6, 1.6]:
		var rmi: MeshInstance3D = MeshInstance3D.new()
		rmi.mesh = rim_mesh
		rmi.rotation.x = PI * 0.5
		rmi.position = Vector3(0.0, 0.0, rim_z)
		rmi.material_override = neon_mag if rim_z < 0.0 else neon_cyn
		rmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_ferris_wheel_pivot.add_child(rmi)

	var spoke_count: int = 12
	for i: int in range(spoke_count):
		var ang: float = float(i) / float(spoke_count) * TAU
		var spoke: BoxMesh = BoxMesh.new()
		spoke.size = Vector3(0.22, radius * 2.0, 0.22)
		if i < spoke_count / 2:
			var smi: MeshInstance3D = MeshInstance3D.new()
			smi.mesh = spoke
			smi.rotation.z = ang
			smi.material_override = steel_mat
			smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_ferris_wheel_pivot.add_child(smi)

		var gondola: BoxMesh = BoxMesh.new()
		gondola.size = Vector3(1.6, 1.6, 2.2)
		var gmi: MeshInstance3D = MeshInstance3D.new()
		gmi.mesh = gondola
		gmi.position = Vector3(cos(ang) * radius, sin(ang) * radius, 0.0)
		gmi.material_override = neon_cyn if i % 2 == 0 else neon_mag
		gmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_ferris_wheel_pivot.add_child(gmi)


func _build_downtown_skyline() -> void:
	var group: Node3D = Node3D.new()
	group.name = "DowntownSkyline"
	add_child(group)

	var glass_mat: StandardMaterial3D = StandardMaterial3D.new()
	glass_mat.albedo_texture = ProceduralTextures.get_texture("skyscraper_albedo")
	glass_mat.emission_enabled = true
	glass_mat.emission_texture = ProceduralTextures.get_texture("skyscraper_emission")
	glass_mat.emission_energy_multiplier = 1.45
	glass_mat.metallic = 0.42
	glass_mat.roughness = 0.22
	glass_mat.uv1_scale = Vector3(1.5, 2.4, 1.0)

	var neon_cyn: ShaderMaterial = _make_neon_material("neon_cyan", Color(0.12, 0.94, 1.0), 2.5, 1.2)
	var neon_mag: ShaderMaterial = _make_neon_material("neon_magenta", Color(1.0, 0.16, 0.68), 2.5, 1.7)

	# Placed inside blocks between avenues (-170, -104, -44) and cross streets (-124, -24, 76)
	var block_centers_x: Array[float] = [-137.0, -74.0, -196.0]
	var block_centers_z: Array[float] = [-74.0, 26.0]
	var idx: int = 0
	for bx: float in block_centers_x:
		for bz: float in block_centers_z:
			for sub_x: float in [-14.0, 14.0]:
				for sub_z: float in [-18.0, 18.0]:
					var tx: float = bx + sub_x
					var tz: float = bz + sub_z
					var w: float = _rng.randf_range(16.0, 22.0)
					var d: float = _rng.randf_range(16.0, 22.0)
					var h: float = _rng.randf_range(26.0, 64.0)
					if bx < -180.0:
						h *= 0.72
					var base_y: float = TerrainHeight.get_height(tx, tz)
					_add_box_static(group, "Tower_%d" % idx, Vector3(tx, base_y + h * 0.5, tz), Vector3(w, h, d), glass_mat)

					# Roof neon crown trim on taller towers
					if h > 40.0:
						var trim: BoxMesh = BoxMesh.new()
						trim.size = Vector3(w + 0.4, 0.85, d + 0.4)
						var tmi: MeshInstance3D = MeshInstance3D.new()
						tmi.mesh = trim
						tmi.position = Vector3(tx, base_y + h - 0.8, tz)
						tmi.material_override = neon_cyn if idx % 2 == 0 else neon_mag
						tmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
						group.add_child(tmi)
					idx += 1

			# Plaza palm accent
			_palm_transforms.append(Transform3D(Basis.IDENTITY, Vector3(bx, TerrainHeight.CITY_HEIGHT, bz)))


func _build_causeway_marina() -> void:
	var group: Node3D = Node3D.new()
	group.name = "CausewayMarina"
	add_child(group)

	var concrete_mat: StandardMaterial3D = StandardMaterial3D.new()
	concrete_mat.albedo_texture = ProceduralTextures.get_texture("concrete_albedo")
	concrete_mat.roughness = 0.76
	concrete_mat.uv1_scale = Vector3(2.0, 6.0, 1.0)

	var bridge_w: float = TerrainHeight.CAUSEWAY_HALF_WIDTH * 2.0
	var flat_len: float = TerrainHeight.CAUSEWAY_BRIDGE_FLAT_END_X - TerrainHeight.CAUSEWAY_BRIDGE_FLAT_START_X
	var flat_cx: float = (TerrainHeight.CAUSEWAY_BRIDGE_FLAT_START_X + TerrainHeight.CAUSEWAY_BRIDGE_FLAT_END_X) * 0.5
	_add_box_static(group, "CausewayFlatDeck", Vector3(flat_cx, TerrainHeight.CAUSEWAY_DECK_Y - 0.4, TerrainHeight.CAUSEWAY_Z), Vector3(flat_len, 0.8, bridge_w), concrete_mat)
	_add_road_strip(group, "CausewayAsphalt", Vector3(flat_cx, TerrainHeight.CAUSEWAY_DECK_Y + 0.06, TerrainHeight.CAUSEWAY_Z), bridge_w - 2.2, flat_len, PI * 0.5)

	# Guardrails on flat bridge span
	for side: float in [-1.0, 1.0]:
		_add_box_static(group, "BridgeRail_%d" % int(side), Vector3(flat_cx, TerrainHeight.CAUSEWAY_DECK_Y + 0.65, TerrainHeight.CAUSEWAY_Z + side * (TerrainHeight.CAUSEWAY_HALF_WIDTH - 0.35)), Vector3(flat_len, 1.0, 0.5), concrete_mat, 0.0, false)

	# Approach ramps
	var up_len: float = TerrainHeight.CAUSEWAY_BRIDGE_FLAT_START_X - TerrainHeight.CAUSEWAY_START_X
	var up_angle: float = atan2(TerrainHeight.CAUSEWAY_DECK_Y - TerrainHeight.CITY_HEIGHT, up_len)
	var up_body: StaticBody3D = StaticBody3D.new()
	up_body.name = "CausewayUpRamp"
	up_body.position = Vector3(TerrainHeight.CAUSEWAY_START_X + up_len * 0.5, (TerrainHeight.CITY_HEIGHT + TerrainHeight.CAUSEWAY_DECK_Y) * 0.5 - 0.35, TerrainHeight.CAUSEWAY_Z)
	up_body.rotation.z = up_angle
	up_body.collision_layer = 1
	up_body.collision_mask = 0
	var ub: BoxMesh = BoxMesh.new()
	ub.size = Vector3(up_len + 1.0, 0.8, bridge_w)
	var umi: MeshInstance3D = MeshInstance3D.new()
	umi.mesh = ub
	umi.material_override = concrete_mat
	up_body.add_child(umi)
	var ucol: CollisionShape3D = CollisionShape3D.new()
	var ushape: BoxShape3D = BoxShape3D.new()
	ushape.size = ub.size
	ucol.shape = ushape
	up_body.add_child(ucol)
	group.add_child(up_body)

	var dn_len: float = TerrainHeight.CAUSEWAY_ISLAND_START_X + 6.0 - TerrainHeight.CAUSEWAY_BRIDGE_FLAT_END_X
	var dn_angle: float = -atan2(TerrainHeight.CAUSEWAY_DECK_Y - TerrainHeight.CITY_HEIGHT, dn_len)
	var dn_body: StaticBody3D = StaticBody3D.new()
	dn_body.name = "CausewayDownRamp"
	dn_body.position = Vector3(TerrainHeight.CAUSEWAY_BRIDGE_FLAT_END_X + dn_len * 0.5, (TerrainHeight.CITY_HEIGHT + TerrainHeight.CAUSEWAY_DECK_Y) * 0.5 - 0.35, TerrainHeight.CAUSEWAY_Z)
	dn_body.rotation.z = dn_angle
	dn_body.collision_layer = 1
	dn_body.collision_mask = 0
	var db: BoxMesh = BoxMesh.new()
	db.size = Vector3(dn_len + 1.0, 0.8, bridge_w)
	var dmi: MeshInstance3D = MeshInstance3D.new()
	dmi.mesh = db
	dmi.material_override = concrete_mat
	dn_body.add_child(dmi)
	var dcol: CollisionShape3D = CollisionShape3D.new()
	var dshape: BoxShape3D = BoxShape3D.new()
	dshape.size = db.size
	dcol.shape = dshape
	dn_body.add_child(dcol)
	group.add_child(dn_body)

	# Bridge pylons & coastal lights
	var bx: float = TerrainHeight.CAUSEWAY_BRIDGE_FLAT_START_X + 6.0
	while bx <= TerrainHeight.CAUSEWAY_BRIDGE_FLAT_END_X - 4.0:
		var gy: float = TerrainHeight.get_height(bx, TerrainHeight.CAUSEWAY_Z)
		var ph: float = maxf(4.0, TerrainHeight.CAUSEWAY_DECK_Y - gy)
		var pylon: CylinderMesh = CylinderMesh.new()
		pylon.top_radius = 1.0
		pylon.bottom_radius = 1.25
		pylon.height = ph
		var pmi: MeshInstance3D = MeshInstance3D.new()
		pmi.mesh = pylon
		pmi.material_override = concrete_mat
		pmi.position = Vector3(bx, gy + ph * 0.5, TerrainHeight.CAUSEWAY_Z)
		pmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		group.add_child(pmi)
		_streetlight_transforms.append(Transform3D(Basis.IDENTITY, Vector3(bx, TerrainHeight.CAUSEWAY_DECK_Y, TerrainHeight.CAUSEWAY_Z - TerrainHeight.CAUSEWAY_HALF_WIDTH + 0.5)))
		bx += 22.0

	# Marina island palms & wooden boat dock
	for i: int in range(6):
		var a: float = float(i) / 6.0 * TAU
		var px: float = TerrainHeight.CAUSEWAY_ISLAND_CENTER.x + cos(a) * 19.0
		var pz: float = TerrainHeight.CAUSEWAY_ISLAND_CENTER.y + sin(a) * 19.0
		_palm_transforms.append(Transform3D(Basis.IDENTITY.rotated(Vector3.UP, a), Vector3(px, TerrainHeight.CITY_HEIGHT, pz)))

	# Docked bobbing boat silhouettes
	var hull_mat: StandardMaterial3D = StandardMaterial3D.new()
	hull_mat.albedo_color = Color(0.92, 0.94, 0.98)
	hull_mat.roughness = 0.25
	var cabin_mat: StandardMaterial3D = StandardMaterial3D.new()
	cabin_mat.albedo_color = Color(0.14, 0.22, 0.36)
	cabin_mat.roughness = 0.18

	var boat_spots: Array[Vector2] = [
		Vector2(146.0, -70.0),
		Vector2(162.0, -64.0),
		Vector2(178.0, -62.0),
		Vector2(148.0, -124.0),
		Vector2(168.0, -128.0),
	]
	for i: int in range(boat_spots.size()):
		var bp: Vector2 = boat_spots[i]
		var boat: Node3D = Node3D.new()
		boat.name = "MarinaBoat_%d" % i
		boat.position = Vector3(bp.x, TerrainHeight.SEA_LEVEL + 0.35, bp.y)
		boat.rotation.y = 0.2 if i < 3 else -0.25
		var hull: BoxMesh = BoxMesh.new()
		hull.size = Vector3(3.4, 1.1, 8.6)
		var hmi: MeshInstance3D = MeshInstance3D.new()
		hmi.mesh = hull
		hmi.material_override = hull_mat
		hmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		boat.add_child(hmi)
		var cab: BoxMesh = BoxMesh.new()
		cab.size = Vector3(2.4, 1.2, 3.6)
		var cmi: MeshInstance3D = MeshInstance3D.new()
		cmi.mesh = cab
		cmi.position = Vector3(0.0, 1.0, -0.6)
		cmi.material_override = cabin_mat
		cmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		boat.add_child(cmi)
		group.add_child(boat)
		_boats.append(boat)
		_boat_base_y.append(boat.position.y)


func _build_stunt_yard_and_garage() -> void:
	var group: Node3D = Node3D.new()
	group.name = "StuntYardAndGarage"
	add_child(group)

	var concrete_mat: StandardMaterial3D = StandardMaterial3D.new()
	concrete_mat.albedo_texture = ProceduralTextures.get_texture("concrete_albedo")
	concrete_mat.roughness = 0.72
	concrete_mat.uv1_scale = Vector3(6.0, 6.0, 1.0)

	var neon_cyn: ShaderMaterial = _make_neon_material("neon_cyan", Color(0.12, 0.96, 1.0), 3.0, 2.2)
	var neon_mag: ShaderMaterial = _make_neon_material("neon_magenta", Color(1.0, 0.16, 0.72), 3.0, 2.8)

	# Marked drift circle ring
	var ring_mesh: TorusMesh = TorusMesh.new()
	ring_mesh.inner_radius = TerrainHeight.DRIFT_CIRCLE_RADIUS - 0.8
	ring_mesh.outer_radius = TerrainHeight.DRIFT_CIRCLE_RADIUS + 0.8
	ring_mesh.rings = 36
	ring_mesh.ring_segments = 6
	var ring_mi: MeshInstance3D = MeshInstance3D.new()
	ring_mi.mesh = ring_mesh
	ring_mi.position = TerrainHeight.DRIFT_CIRCLE_CENTER + Vector3(0.0, 0.08, 0.0)
	ring_mi.scale = Vector3(1.0, 0.15, 1.0)
	ring_mi.material_override = neon_mag
	ring_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	group.add_child(ring_mi)

	# 3 Launch ramps with glowing edge strips
	var ramp_specs: Array = [
		[Vector3(-156.0, TerrainHeight.CITY_HEIGHT, 128.0), 0.0, 12.0, 8.0],
		[Vector3(-118.0, TerrainHeight.CITY_HEIGHT, 184.0), PI * 0.5, 14.0, 8.0],
		[Vector3(-82.0, TerrainHeight.CITY_HEIGHT, 166.0), -0.45, 11.0, 7.0],
	]
	for i: int in range(ramp_specs.size()):
		var rs: Array = ramp_specs[i] as Array
		var rpos: Vector3 = rs[0] as Vector3
		var rrot: float = rs[1] as float
		var rlen: float = rs[2] as float
		var rwid: float = rs[3] as float

		var rbody: StaticBody3D = StaticBody3D.new()
		rbody.name = "LaunchRamp_%d" % i
		rbody.position = rpos + Vector3(0.0, 1.25, 0.0)
		rbody.rotation = Vector3(-0.28, rrot, 0.0)
		rbody.collision_layer = 1
		rbody.collision_mask = 0
		var rbox: BoxMesh = BoxMesh.new()
		rbox.size = Vector3(rwid, 0.6, rlen)
		var rmi: MeshInstance3D = MeshInstance3D.new()
		rmi.mesh = rbox
		rmi.material_override = concrete_mat
		rbody.add_child(rmi)
		var rcol: CollisionShape3D = CollisionShape3D.new()
		var rshape: BoxShape3D = BoxShape3D.new()
		rshape.size = rbox.size
		rcol.shape = rshape
		rbody.add_child(rcol)
		# Glowing ramp lip
		var lip: BoxMesh = BoxMesh.new()
		lip.size = Vector3(rwid + 0.2, 0.35, 0.4)
		var lmi: MeshInstance3D = MeshInstance3D.new()
		lmi.mesh = lip
		lmi.position = Vector3(0.0, 0.22, -rlen * 0.5)
		lmi.material_override = neon_cyn
		lmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rbody.add_child(lmi)
		group.add_child(rbody)

	# Pay 'n' Spray drive-through garage bay
	var gpos: Vector3 = TerrainHeight.PAY_N_SPRAY_POS
	var garage: Node3D = Node3D.new()
	garage.name = "PayNSprayGarage"
	garage.position = gpos
	group.add_child(garage)

	_add_box_static(garage, "WallLeft", Vector3(-6.2, 3.2, 0.0), Vector3(1.2, 6.4, 14.0), concrete_mat)
	_add_box_static(garage, "WallRight", Vector3(6.2, 3.2, 0.0), Vector3(1.2, 6.4, 14.0), concrete_mat)
	_add_box_static(garage, "Roof", Vector3(0.0, 6.6, 0.0), Vector3(14.0, 1.0, 14.8), concrete_mat)

	# Glowing cyan drive-through arch sign
	var arch_mesh: BoxMesh = BoxMesh.new()
	arch_mesh.size = Vector3(12.2, 1.2, 0.5)
	for side_z: float in [-7.2, 7.2]:
		var ami: MeshInstance3D = MeshInstance3D.new()
		ami.mesh = arch_mesh
		ami.position = Vector3(0.0, 6.5, side_z)
		ami.material_override = neon_cyn
		ami.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		garage.add_child(ami)

	var floor_glow: PlaneMesh = PlaneMesh.new()
	floor_glow.size = Vector2(10.6, 12.6)
	var fmi: MeshInstance3D = MeshInstance3D.new()
	fmi.mesh = floor_glow
	fmi.position = Vector3(0.0, 0.08, 0.0)
	fmi.material_override = neon_mag
	fmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	garage.add_child(fmi)


func _populate_multimesh_props() -> void:
	var props: Node3D = Node3D.new()
	props.name = "MultiMeshProps"
	add_child(props)

	_spawn_palm_multimesh(props)
	_spawn_streetlight_multimesh(props)
	_spawn_umbrella_multimesh(props)
	_spawn_bollard_multimesh(props)


func _spawn_palm_multimesh(parent: Node3D) -> void:
	if _palm_transforms.is_empty():
		return
	var trunk_mesh: CylinderMesh = CylinderMesh.new()
	trunk_mesh.top_radius = 0.24
	trunk_mesh.bottom_radius = 0.42
	trunk_mesh.height = 9.0
	var trunk_mat: StandardMaterial3D = StandardMaterial3D.new()
	trunk_mat.albedo_color = Color(0.46, 0.34, 0.24)
	trunk_mat.roughness = 0.9

	var canopy_mesh: ArrayMesh = _build_palm_fronds_mesh()
	var canopy_mat: StandardMaterial3D = StandardMaterial3D.new()
	canopy_mat.albedo_color = Color(0.16, 0.52, 0.24)
	canopy_mat.roughness = 0.70
	canopy_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var trunk_mm: MultiMesh = MultiMesh.new()
	trunk_mm.transform_format = MultiMesh.TRANSFORM_3D
	trunk_mm.mesh = trunk_mesh
	trunk_mm.instance_count = _palm_transforms.size()

	var canopy_mm: MultiMesh = MultiMesh.new()
	canopy_mm.transform_format = MultiMesh.TRANSFORM_3D
	canopy_mm.mesh = canopy_mesh
	canopy_mm.instance_count = _palm_transforms.size()

	for i: int in range(_palm_transforms.size()):
		var t: Transform3D = _palm_transforms[i]
		var h_scale: float = _rng.randf_range(0.85, 1.28)
		var bt: Transform3D = Transform3D(t.basis.scaled(Vector3(1.0, h_scale, 1.0)), t.origin + Vector3(0.0, 4.5 * h_scale, 0.0))
		var ct: Transform3D = Transform3D(t.basis.scaled(Vector3(1.05, 0.85, 1.05)), t.origin + Vector3(0.0, 9.0 * h_scale, 0.0))
		trunk_mm.set_instance_transform(i, bt)
		canopy_mm.set_instance_transform(i, ct)

	var t_inst: MultiMeshInstance3D = MultiMeshInstance3D.new()
	t_inst.name = "PalmTrunks"
	t_inst.multimesh = trunk_mm
	t_inst.material_override = trunk_mat
	t_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(t_inst)

	var c_inst: MultiMeshInstance3D = MultiMeshInstance3D.new()
	c_inst.name = "PalmCanopies"
	c_inst.multimesh = canopy_mm
	c_inst.material_override = canopy_mat
	c_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(c_inst)


func _build_palm_fronds_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var frond_count: int = 7
	for i: int in range(frond_count):
		var yaw: float = float(i) / float(frond_count) * TAU
		var dir: Vector3 = Vector3(cos(yaw), 0.0, sin(yaw))
		var side: Vector3 = Vector3(-dir.z, 0.0, dir.x)
		var p0: Vector3 = Vector3(0.0, 0.0, 0.0)
		var p1_l: Vector3 = dir * 1.4 + side * 0.45 + Vector3.UP * 0.65
		var p1_r: Vector3 = dir * 1.4 - side * 0.45 + Vector3.UP * 0.65
		var p2_l: Vector3 = dir * 2.7 + side * 0.34 + Vector3.UP * 0.05
		var p2_r: Vector3 = dir * 2.7 - side * 0.34 + Vector3.UP * 0.05
		var tip: Vector3 = dir * 3.7 + Vector3.DOWN * 0.95

		st.add_vertex(p0)
		st.add_vertex(p1_l)
		st.add_vertex(p1_r)

		st.add_vertex(p1_l)
		st.add_vertex(p2_l)
		st.add_vertex(p1_r)

		st.add_vertex(p1_r)
		st.add_vertex(p2_l)
		st.add_vertex(p2_r)

		st.add_vertex(p2_l)
		st.add_vertex(tip)
		st.add_vertex(p2_r)
	st.generate_normals()
	return st.commit()


func _spawn_streetlight_multimesh(parent: Node3D) -> void:
	if _streetlight_transforms.is_empty():
		return
	var pole_mesh: CylinderMesh = CylinderMesh.new()
	pole_mesh.top_radius = 0.11
	pole_mesh.bottom_radius = 0.16
	pole_mesh.height = 6.8
	var pole_mat: StandardMaterial3D = StandardMaterial3D.new()
	pole_mat.albedo_color = Color(0.20, 0.22, 0.26)
	pole_mat.metallic = 0.65
	pole_mat.roughness = 0.4

	var bulb_mesh: SphereMesh = SphereMesh.new()
	bulb_mesh.radius = 0.42
	bulb_mesh.height = 0.5
	bulb_mesh.radial_segments = 6
	bulb_mesh.rings = 3
	var bulb_mat: StandardMaterial3D = StandardMaterial3D.new()
	bulb_mat.albedo_color = Color(1.0, 0.85, 0.58)
	bulb_mat.emission_enabled = true
	bulb_mat.emission = Color(1.0, 0.72, 0.34)
	bulb_mat.emission_energy_multiplier = 2.4

	var pole_mm: MultiMesh = MultiMesh.new()
	pole_mm.transform_format = MultiMesh.TRANSFORM_3D
	pole_mm.mesh = pole_mesh
	pole_mm.instance_count = _streetlight_transforms.size()

	var bulb_mm: MultiMesh = MultiMesh.new()
	bulb_mm.transform_format = MultiMesh.TRANSFORM_3D
	bulb_mm.mesh = bulb_mesh
	bulb_mm.instance_count = _streetlight_transforms.size()

	for i: int in range(_streetlight_transforms.size()):
		var t: Transform3D = _streetlight_transforms[i]
		pole_mm.set_instance_transform(i, Transform3D(t.basis, t.origin + Vector3(0.0, 3.4, 0.0)))
		bulb_mm.set_instance_transform(i, Transform3D(t.basis, t.origin + Vector3(0.0, 6.9, 0.0)))

	var p_inst: MultiMeshInstance3D = MultiMeshInstance3D.new()
	p_inst.name = "StreetlightPoles"
	p_inst.multimesh = pole_mm
	p_inst.material_override = pole_mat
	p_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(p_inst)

	var b_inst: MultiMeshInstance3D = MultiMeshInstance3D.new()
	b_inst.name = "StreetlightBulbs"
	b_inst.multimesh = bulb_mm
	b_inst.material_override = bulb_mat
	b_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(b_inst)


func _spawn_umbrella_multimesh(parent: Node3D) -> void:
	if _umbrella_transforms.is_empty():
		return
	var top_mesh: CylinderMesh = CylinderMesh.new()
	top_mesh.top_radius = 0.08
	top_mesh.bottom_radius = 2.3
	top_mesh.height = 0.85
	top_mesh.radial_segments = 8
	var top_mat: StandardMaterial3D = StandardMaterial3D.new()
	top_mat.albedo_color = Color(0.98, 0.42, 0.62)
	top_mat.roughness = 0.72

	var pole_mesh: CylinderMesh = CylinderMesh.new()
	pole_mesh.top_radius = 0.08
	pole_mesh.bottom_radius = 0.08
	pole_mesh.height = 2.6
	var pole_mat: StandardMaterial3D = StandardMaterial3D.new()
	pole_mat.albedo_color = Color(0.88, 0.88, 0.90)

	var t_mm: MultiMesh = MultiMesh.new()
	t_mm.transform_format = MultiMesh.TRANSFORM_3D
	t_mm.mesh = top_mesh
	t_mm.instance_count = _umbrella_transforms.size()

	var p_mm: MultiMesh = MultiMesh.new()
	p_mm.transform_format = MultiMesh.TRANSFORM_3D
	p_mm.mesh = pole_mesh
	p_mm.instance_count = _umbrella_transforms.size()

	for i: int in range(_umbrella_transforms.size()):
		var t: Transform3D = _umbrella_transforms[i]
		p_mm.set_instance_transform(i, Transform3D(t.basis, t.origin + Vector3(0.0, 1.3, 0.0)))
		t_mm.set_instance_transform(i, Transform3D(t.basis, t.origin + Vector3(0.0, 2.5, 0.0)))

	var p_inst: MultiMeshInstance3D = MultiMeshInstance3D.new()
	p_inst.name = "UmbrellaPoles"
	p_inst.multimesh = p_mm
	p_inst.material_override = pole_mat
	p_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(p_inst)

	var t_inst: MultiMeshInstance3D = MultiMeshInstance3D.new()
	t_inst.name = "UmbrellaCanopies"
	t_inst.multimesh = t_mm
	t_inst.material_override = top_mat
	t_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(t_inst)


func _spawn_bollard_multimesh(parent: Node3D) -> void:
	if _bollard_transforms.is_empty():
		return
	var bm: CylinderMesh = CylinderMesh.new()
	bm.top_radius = 0.16
	bm.bottom_radius = 0.20
	bm.height = 0.9
	bm.radial_segments = 6
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color(0.92, 0.88, 0.82)
	mat.roughness = 0.65

	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = bm
	mm.instance_count = _bollard_transforms.size()
	for i: int in range(_bollard_transforms.size()):
		mm.set_instance_transform(i, _bollard_transforms[i])

	var inst: MultiMeshInstance3D = MultiMeshInstance3D.new()
	inst.name = "CoastalBollards"
	inst.multimesh = mm
	inst.material_override = mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(inst)
