class_name EnvironmentManager
extends Node3D

## Controls dynamic Time-of-Day presets (Sunset, Night, Dawn, Noon), Clear vs.
## Neon Rainstorm (MultiMesh rain streaks, wet asphalt, subtle lightning flash),
## and Graphics Presets (ULTRA / HIGH / BALANCED) for smooth 60 FPS on Android.

@export var world_env_path: NodePath
@export var sun_light_path: NodePath
@export var district_builder_path: NodePath

var _env: Environment = null
var _sky_mat: ShaderMaterial = null
var _sun: DirectionalLight3D = null
var _district: DistrictBuilder = null
var _rain_inst: MultiMeshInstance3D = null
var _rain_offsets: PackedVector3Array = PackedVector3Array()
var _lightning_timer: float = 7.0
var _lightning_flash: float = 0.0
var _base_sun_energy: float = 1.65

const TIME_CONFIGS: Array = [
	{ # SUNSET (default Vice Bay neo-noir)
		"zenith": Color(0.11, 0.08, 0.28),
		"mid": Color(0.56, 0.21, 0.44),
		"horizon": Color(1.0, 0.48, 0.26),
		"sun": Color(1.0, 0.78, 0.46),
		"light": Color(1.0, 0.76, 0.54),
		"energy": 1.65,
		"rot_x": -0.35,
		"rot_y": -0.82,
		"stars": 0.12,
		"ocean_shallow": Color(0.08, 0.74, 0.76),
		"ocean_deep": Color(0.03, 0.22, 0.42),
		"ocean_sky": Color(0.98, 0.56, 0.42),
		"fog": Color(0.88, 0.46, 0.42),
		"fog_density": 0.0018,
	},
	{ # NIGHT
		"zenith": Color(0.02, 0.02, 0.08),
		"mid": Color(0.06, 0.04, 0.18),
		"horizon": Color(0.18, 0.08, 0.28),
		"sun": Color(0.76, 0.84, 1.0),
		"light": Color(0.46, 0.58, 0.92),
		"energy": 0.55,
		"rot_x": -0.62,
		"rot_y": 0.65,
		"stars": 1.0,
		"ocean_shallow": Color(0.04, 0.34, 0.48),
		"ocean_deep": Color(0.01, 0.08, 0.18),
		"ocean_sky": Color(0.42, 0.18, 0.58),
		"fog": Color(0.10, 0.06, 0.20),
		"fog_density": 0.0024,
	},
	{ # DAWN
		"zenith": Color(0.18, 0.24, 0.52),
		"mid": Color(0.72, 0.48, 0.64),
		"horizon": Color(1.0, 0.74, 0.58),
		"sun": Color(1.0, 0.88, 0.68),
		"light": Color(1.0, 0.84, 0.72),
		"energy": 1.45,
		"rot_x": -0.28,
		"rot_y": 1.15,
		"stars": 0.05,
		"ocean_shallow": Color(0.16, 0.78, 0.82),
		"ocean_deep": Color(0.05, 0.28, 0.48),
		"ocean_sky": Color(1.0, 0.76, 0.66),
		"fog": Color(0.92, 0.68, 0.62),
		"fog_density": 0.0016,
	},
	{ # NOON
		"zenith": Color(0.12, 0.42, 0.84),
		"mid": Color(0.28, 0.64, 0.94),
		"horizon": Color(0.70, 0.88, 0.98),
		"sun": Color(1.0, 0.98, 0.90),
		"light": Color(1.0, 0.97, 0.92),
		"energy": 2.0,
		"rot_x": -1.12,
		"rot_y": -0.4,
		"stars": 0.0,
		"ocean_shallow": Color(0.08, 0.86, 0.84),
		"ocean_deep": Color(0.03, 0.34, 0.64),
		"ocean_sky": Color(0.56, 0.82, 0.98),
		"fog": Color(0.68, 0.84, 0.96),
		"fog_density": 0.0010,
	},
]


func _ready() -> void:
	var we: WorldEnvironment = get_node_or_null(world_env_path) as WorldEnvironment
	if we != null:
		_env = we.environment
		if _env != null and _env.sky != null:
			_sky_mat = _env.sky.sky_material as ShaderMaterial
	_sun = get_node_or_null(sun_light_path) as DirectionalLight3D
	_district = get_node_or_null(district_builder_path) as DistrictBuilder

	_build_rain_multimesh()

	GameState.time_preset_changed.connect(func(_n: String) -> void: apply_time_preset(GameState.time_preset))
	GameState.weather_changed.connect(func(r: bool) -> void: apply_weather(r))
	GameState.preset_changed.connect(func(_n: String) -> void: apply_graphics_preset(GameState.graphics_preset))

	apply_time_preset(GameState.time_preset)
	apply_weather(GameState.is_rain)
	apply_graphics_preset(GameState.graphics_preset)


func _build_rain_multimesh() -> void:
	var count: int = 180
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = Vector3(0.03, 1.35, 0.03)
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.68, 0.88, 1.0, 0.42)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = count

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 77712
	_rain_offsets.clear()
	for i: int in range(count):
		var off: Vector3 = Vector3(rng.randf_range(-24.0, 24.0), rng.randf_range(0.0, 22.0), rng.randf_range(-24.0, 24.0))
		_rain_offsets.append(off)
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, off))

	_rain_inst = MultiMeshInstance3D.new()
	_rain_inst.name = "RainStreaks"
	_rain_inst.multimesh = mm
	_rain_inst.material_override = mat
	_rain_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rain_inst.visible = false
	add_child(_rain_inst)


func apply_time_preset(idx: int) -> void:
	var cfg: Dictionary = TIME_CONFIGS[clampi(idx, 0, TIME_CONFIGS.size() - 1)] as Dictionary
	if _sky_mat != null:
		_sky_mat.set_shader_parameter("zenith_color", cfg["zenith"] as Color)
		_sky_mat.set_shader_parameter("mid_color", cfg["mid"] as Color)
		_sky_mat.set_shader_parameter("horizon_color", cfg["horizon"] as Color)
		_sky_mat.set_shader_parameter("sun_color", cfg["sun"] as Color)
		_sky_mat.set_shader_parameter("star_visibility", cfg["stars"] as float)
	if _sun != null:
		_sun.light_color = cfg["light"] as Color
		_base_sun_energy = cfg["energy"] as float
		_sun.light_energy = _base_sun_energy * (0.62 if GameState.is_rain else 1.0)
		_sun.rotation = Vector3(cfg["rot_x"] as float, cfg["rot_y"] as float, 0.0)
	if _env != null:
		_env.fog_light_color = cfg["fog"] as Color
		_env.fog_density = (cfg["fog_density"] as float) * (1.8 if GameState.is_rain else 1.0)
	if _district != null:
		_district.set_ocean_colors(cfg["ocean_shallow"] as Color, cfg["ocean_deep"] as Color, cfg["ocean_sky"] as Color)


func apply_weather(rain: bool) -> void:
	if _rain_inst != null:
		_rain_inst.visible = rain
	if _district != null:
		_district.set_weather_wetness(0.95 if rain else 0.18)
	apply_time_preset(GameState.time_preset)


func apply_graphics_preset(preset_idx: int) -> void:
	var vp: Viewport = get_viewport()
	if preset_idx == GameState.GraphicsPreset.ULTRA:
		vp.scaling_3d_scale = 1.0
		if _sun != null:
			_sun.directional_shadow_max_distance = 175.0
		if _env != null:
			_env.glow_enabled = true
	elif preset_idx == GameState.GraphicsPreset.HIGH:
		vp.scaling_3d_scale = 0.85
		if _sun != null:
			_sun.directional_shadow_max_distance = 135.0
		if _env != null:
			_env.glow_enabled = true
	else: # BALANCED
		vp.scaling_3d_scale = 0.70
		if _sun != null:
			_sun.directional_shadow_max_distance = 90.0
		if _env != null:
			_env.glow_enabled = false


func _process(delta: float) -> void:
	if not GameState.is_rain or _rain_inst == null:
		return
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam != null:
		_rain_inst.global_position = Vector3(cam.global_position.x, cam.global_position.y - 8.0, cam.global_position.z)

	var mm: MultiMesh = _rain_inst.multimesh
	for i: int in range(_rain_offsets.size()):
		var o: Vector3 = _rain_offsets[i]
		o.y -= delta * 28.0
		if o.y < -4.0:
			o.y = 20.0
		_rain_offsets[i] = o
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, o))

	# Subtle distant lightning flash during Neon Rainstorm
	_lightning_timer -= delta
	if _lightning_timer <= 0.0:
		_lightning_timer = randf_range(6.0, 14.0)
		_lightning_flash = 1.0
	if _lightning_flash > 0.01:
		_lightning_flash = maxf(0.0, _lightning_flash - delta * 3.8)
		if _sun != null:
			_sun.light_energy = _base_sun_energy * 0.62 + _lightning_flash * 1.4
