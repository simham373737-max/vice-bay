class_name RadarMinimap
extends Control

## Bottom-left circular rotating radar minimap rendering Vice Bay roads, ocean
## shoreline, parked/traffic vehicles, Pay 'n' Spray garage, active race checkpoint,
## and flashing police units.

@export var police_ai_path: NodePath
@export var race_manager_path: NodePath

const MAP_RANGE: float = 135.0
var _police: PoliceAI = null
var _race: RaceManager = null
var _blink: float = 0.0
var _redraw_accum: float = 0.0


func _ready() -> void:
	custom_minimum_size = Vector2(144.0, 144.0)
	size = Vector2(144.0, 144.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_police = get_node_or_null(police_ai_path) as PoliceAI
	_race = get_node_or_null(race_manager_path) as RaceManager


func _process(delta: float) -> void:
	_blink += delta * 7.0
	_redraw_accum += delta
	if _redraw_accum >= 0.033:
		_redraw_accum = 0.0
		queue_redraw()


func _draw() -> void:
	var c: Vector2 = size * 0.5
	var r: float = minf(size.x, size.y) * 0.46
	var player_pos: Vector3 = Vector3.ZERO
	var yaw: float = 0.0
	if GameState.is_driving and GameState.active_vehicle != null:
		player_pos = GameState.active_vehicle.global_position
		yaw = GameState.active_vehicle.rotation.y
	elif GameState.active_player != null:
		player_pos = GameState.active_player.global_position
		yaw = GameState.active_player.rotation.y

	# Circular translucent glass background
	draw_circle(c, r, Color(0.05, 0.05, 0.14, 0.72))
	draw_arc(c, r, 0.0, TAU, 48, Color(0.24, 0.90, 1.0, 0.70), 2.2, true)

	# Ocean east edge indicator
	var shore_pt: Vector2 = _world_to_radar(Vector3(TerrainHeight.get_shore_x(player_pos.z), 0.0, player_pos.z), player_pos, yaw, c, r)
	if shore_pt.distance_to(c) < r:
		draw_circle(shore_pt, 5.0, Color(0.08, 0.76, 0.86, 0.55))

	# Draw road line segments (Ocean Drive + Downtown avenues + Causeway)
	var road_col: Color = Color(0.55, 0.58, 0.72, 0.65)
	_draw_road_line(Vector3(4.0, 0.0, -170.0), Vector3(4.0, 0.0, 170.0), player_pos, yaw, c, r, road_col, 4.0)
	_draw_road_line(Vector3(4.0, 0.0, -96.0), Vector3(174.0, 0.0, -96.0), player_pos, yaw, c, r, road_col, 3.0)
	for ax: float in TerrainHeight.DOWNTOWN_AVENUE_X:
		_draw_road_line(Vector3(ax, 0.0, -128.0), Vector3(ax, 0.0, 170.0), player_pos, yaw, c, r, road_col, 2.5)
	for cz: float in TerrainHeight.DOWNTOWN_CROSS_Z:
		_draw_road_line(Vector3(-174.0, 0.0, cz), Vector3(4.0, 0.0, cz), player_pos, yaw, c, r, road_col, 2.5)

	# Pay 'n' Spray marker (cyan square)
	var pns: Vector2 = _world_to_radar(TerrainHeight.PAY_N_SPRAY_POS, player_pos, yaw, c, r)
	pns = _clamp_to_circle(pns, c, r - 6.0)
	draw_rect(Rect2(pns - Vector2(4.0, 4.0), Vector2(8.0, 8.0)), Color(0.14, 0.96, 1.0, 0.95))

	# Active race checkpoint (magenta pulsing dot)
	if _race != null:
		var cp: Vector2 = _world_to_radar(_race.get_active_checkpoint_pos(), player_pos, yaw, c, r)
		cp = _clamp_to_circle(cp, c, r - 6.0)
		var pulse_r: float = 4.6 + sin(_blink) * 1.4
		draw_circle(cp, pulse_r, Color(1.0, 0.18, 0.72, 0.95))

	# Nearby vehicles
	for node: Node in get_tree().get_nodes_in_group("vehicles"):
		var v: Node3D = node as Node3D
		if v == null or v == GameState.active_vehicle:
			continue
		var vp: Vector2 = _world_to_radar(v.global_position, player_pos, yaw, c, r)
		if vp.distance_to(c) < r - 5.0:
			draw_circle(vp, 2.6, Color(0.92, 0.94, 0.98, 0.75))

	# Flashing police units
	if _police != null:
		var p_col: Color = Color(1.0, 0.18, 0.22) if sin(_blink * 2.0) > 0.0 else Color(0.16, 0.56, 1.0)
		for pos: Vector3 in _police.get_police_positions():
			var pp: Vector2 = _clamp_to_circle(_world_to_radar(pos, player_pos, yaw, c, r), c, r - 5.0)
			draw_circle(pp, 4.2, p_col)

	# Player directional triangle arrow at center
	var tri: PackedVector2Array = PackedVector2Array([
		c + Vector2(0.0, -7.0),
		c + Vector2(-5.0, 6.0),
		c + Vector2(5.0, 6.0),
	])
	draw_colored_polygon(tri, Color(1.0, 0.96, 0.92))


func _world_to_radar(wp: Vector3, origin: Vector3, yaw: float, center: Vector2, radius: float) -> Vector2:
	var dx: float = wp.x - origin.x
	var dz: float = wp.z - origin.z
	var cos_y: float = cos(yaw)
	var sin_y: float = sin(yaw)
	var rx: float = dx * cos_y - dz * sin_y
	var rz: float = dx * sin_y + dz * cos_y
	var scale_f: float = radius / MAP_RANGE
	return center + Vector2(rx * scale_f, rz * scale_f)


func _clamp_to_circle(pt: Vector2, center: Vector2, max_r: float) -> Vector2:
	var d: Vector2 = pt - center
	if d.length() > max_r:
		return center + d.normalized() * max_r
	return pt


func _draw_road_line(a: Vector3, b: Vector3, origin: Vector3, yaw: float, center: Vector2, radius: float, col: Color, width: float) -> void:
	var pa: Vector2 = _clamp_to_circle(_world_to_radar(a, origin, yaw, center, radius), center, radius - 3.0)
	var pb: Vector2 = _clamp_to_circle(_world_to_radar(b, origin, yaw, center, radius), center, radius - 3.0)
	draw_line(pa, pb, col, width, true)
