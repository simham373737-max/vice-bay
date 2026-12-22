class_name PedestrianAI
extends Node3D

## Lightweight ambient sidewalk pedestrians along Ocean Drive boardwalk plus
## circling coastal seagulls high above Vice Beach & Pier.

var _peds: Array[Dictionary] = []
var _gulls: Array[Dictionary] = []
var _time: float = 0.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 909142
	_spawn_pedestrians(14)
	_spawn_seagulls(8)


func _spawn_pedestrians(count: int) -> void:
	var shirt_colors: Array[Color] = [
		Color(0.98, 0.36, 0.62),
		Color(0.22, 0.90, 0.88),
		Color(1.0, 0.84, 0.32),
		Color(0.96, 0.96, 0.98),
		Color(0.62, 0.44, 0.98),
	]
	var body_mesh: CapsuleMesh = CapsuleMesh.new()
	body_mesh.radius = 0.24
	body_mesh.height = 1.15
	body_mesh.radial_segments = 6

	var head_mesh: SphereMesh = SphereMesh.new()
	head_mesh.radius = 0.17
	head_mesh.height = 0.34
	head_mesh.radial_segments = 6

	var skin_mat: StandardMaterial3D = StandardMaterial3D.new()
	skin_mat.albedo_color = Color(0.84, 0.62, 0.48)

	for i: int in range(count):
		var root: Node3D = Node3D.new()
		root.name = "Ped_%d" % i
		root.add_to_group("pedestrians")

		var mat: StandardMaterial3D = StandardMaterial3D.new()
		mat.albedo_color = shirt_colors[i % shirt_colors.size()]
		var bmi: MeshInstance3D = MeshInstance3D.new()
		bmi.mesh = body_mesh
		bmi.position = Vector3(0.0, 0.85, 0.0)
		bmi.material_override = mat
		bmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(bmi)

		var hmi: MeshInstance3D = MeshInstance3D.new()
		hmi.mesh = head_mesh
		hmi.position = Vector3(0.0, 1.56, 0.0)
		hmi.material_override = skin_mat
		hmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(hmi)

		var px: float = 14.2 if i % 2 == 0 else -5.4
		var pz: float = _rng.randf_range(-145.0, 145.0)
		var py: float = TerrainHeight.get_surface_height(px, pz)
		root.position = Vector3(px, py, pz)
		add_child(root)
		_peds.append({
			"node": root,
			"x": px,
			"dir": 1.0 if i % 2 == 0 else -1.0,
			"speed": _rng.randf_range(1.4, 2.3),
			"phase": _rng.randf() * TAU,
		})


func _spawn_seagulls(count: int) -> void:
	var wing_mat: StandardMaterial3D = StandardMaterial3D.new()
	wing_mat.albedo_color = Color(0.95, 0.96, 0.98)
	wing_mat.roughness = 0.6

	var wing_mesh: BoxMesh = BoxMesh.new()
	wing_mesh.size = Vector3(0.75, 0.05, 0.24)

	for i: int in range(count):
		var gull: Node3D = Node3D.new()
		gull.name = "Seagull_%d" % i
		var wl: MeshInstance3D = MeshInstance3D.new()
		wl.mesh = wing_mesh
		wl.position = Vector3(-0.36, 0.0, 0.0)
		wl.material_override = wing_mat
		wl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		gull.add_child(wl)
		var wr: MeshInstance3D = MeshInstance3D.new()
		wr.mesh = wing_mesh
		wr.position = Vector3(0.36, 0.0, 0.0)
		wr.material_override = wing_mat
		wr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		gull.add_child(wr)
		add_child(gull)
		_gulls.append({
			"node": gull,
			"wl": wl,
			"wr": wr,
			"center": Vector3(62.0 + _rng.randf_range(-16.0, 38.0), _rng.randf_range(18.0, 32.0), _rng.randf_range(-70.0, 90.0)),
			"radius": _rng.randf_range(10.0, 22.0),
			"speed": _rng.randf_range(0.38, 0.72),
			"phase": _rng.randf() * TAU,
		})


func _process(delta: float) -> void:
	_time += delta
	# Sidewalk pedestrian walk cycle
	for p: Dictionary in _peds:
		var n: Node3D = p["node"] as Node3D
		var dir: float = p["dir"] as float
		var spd: float = p["speed"] as float
		var z: float = n.position.z + dir * spd * delta
		if z > 152.0:
			z = 152.0
			p["dir"] = -1.0
		elif z < -152.0:
			z = -152.0
			p["dir"] = 1.0
		var x: float = p["x"] as float
		var bob: float = absf(sin(_time * 7.0 + (p["phase"] as float))) * 0.06
		n.position = Vector3(x, TerrainHeight.get_surface_height(x, z) + bob, z)
		n.rotation.y = 0.0 if dir > 0.0 else PI

	# Circling coastal seagulls with gentle wing flap
	for g: Dictionary in _gulls:
		var n: Node3D = g["node"] as Node3D
		var ang: float = _time * (g["speed"] as float) + (g["phase"] as float)
		var c: Vector3 = g["center"] as Vector3
		var r: float = g["radius"] as float
		n.position = c + Vector3(cos(ang) * r, sin(ang * 2.0) * 1.1, sin(ang) * r)
		n.rotation.y = -ang + PI * 0.5
		var flap: float = sin(_time * 6.5 + (g["phase"] as float)) * 0.42
		(g["wl"] as Node3D).rotation.z = flap
		(g["wr"] as Node3D).rotation.z = -flap
