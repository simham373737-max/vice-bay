class_name TerrainHeight
extends RefCounted

## Single source of truth for Vice Bay elevation, coastline, districts, and key landmarks.
## Every building, road, prop, vehicle, pedestrian, and AI queries this helper so nothing
## floats or clips.

const SEA_LEVEL: float = 0.0
const CITY_HEIGHT: float = 2.0
const BEACH_START_OFFSET: float = 36.0 # Distance inland from shoreline where sand meets boardwalk
const OCEAN_FLOOR_Y: float = -10.0

const WORLD_MIN_X: float = -230.0
const WORLD_MAX_X: float = 230.0
const WORLD_MIN_Z: float = -220.0
const WORLD_MAX_Z: float = 225.0

## Primary roads (Ocean Drive N-S + Downtown avenue loop + Stunt connector)
const OCEAN_DRIVE_X: float = 4.0
const OCEAN_DRIVE_WIDTH: float = 16.0
const OCEAN_DRIVE_MIN_Z: float = -175.0
const OCEAN_DRIVE_MAX_Z: float = 175.0

const DOWNTOWN_AVENUE_X: PackedFloat32Array = [-170.0, -104.0, -44.0]
const DOWNTOWN_CROSS_Z: PackedFloat32Array = [-124.0, -24.0, 76.0]
const AVENUE_WIDTH: float = 14.0

## Vice Beach Pier (eastward from beach boardwalk over ocean)
const PIER_Z: float = 36.0
const PIER_HALF_WIDTH: float = 7.0
const PIER_START_X: float = 20.0
const PIER_END_X: float = 128.0
const PIER_DECK_Y: float = 4.2
const FERRIS_WHEEL_POS: Vector3 = Vector3(110.0, 4.2, 36.0)

## Causeway Marina bridge & outer marina island
const CAUSEWAY_Z: float = -96.0
const CAUSEWAY_HALF_WIDTH: float = 7.5
const CAUSEWAY_START_X: float = 12.0
const CAUSEWAY_BRIDGE_FLAT_START_X: float = 42.0
const CAUSEWAY_BRIDGE_FLAT_END_X: float = 126.0
const CAUSEWAY_ISLAND_START_X: float = 148.0
const CAUSEWAY_ISLAND_CENTER: Vector2 = Vector2(174.0, -96.0)
const CAUSEWAY_ISLAND_RADIUS: float = 28.0
const CAUSEWAY_DECK_Y: float = 6.2

## Stunt Yard & Pay 'n' Spray Garage
const STUNT_MIN_X: float = -196.0
const STUNT_MAX_X: float = -26.0
const STUNT_MIN_Z: float = 98.0
const STUNT_MAX_Z: float = 204.0
const DRIFT_CIRCLE_CENTER: Vector3 = Vector3(-126.0, CITY_HEIGHT, 152.0)
const DRIFT_CIRCLE_RADIUS: float = 24.0
const PAY_N_SPRAY_POS: Vector3 = Vector3(-62.0, CITY_HEIGHT, 126.0)


static func get_shore_x(z: float) -> float:
	## Smooth coastal curve with a gentle bay recess near the pier.
	return 56.0 + sin(z * 0.0085) * 9.0 + cos(z * 0.021) * 2.5


static func is_on_marina_island(x: float, z: float) -> bool:
	var dx: float = x - CAUSEWAY_ISLAND_CENTER.x
	var dz: float = z - CAUSEWAY_ISLAND_CENTER.y
	return (dx * dx + dz * dz) <= (CAUSEWAY_ISLAND_RADIUS * CAUSEWAY_ISLAND_RADIUS)


static func get_height(x: float, z: float) -> float:
	## Continuous base terrain height (sand, city plateau, ocean floor, marina island).
	var island_dist: float = Vector2(x, z).distance_to(CAUSEWAY_ISLAND_CENTER)
	var island_h: float = OCEAN_FLOOR_Y
	if island_dist < CAUSEWAY_ISLAND_RADIUS + 18.0:
		var t_i: float = clampf(1.0 - (island_dist - (CAUSEWAY_ISLAND_RADIUS - 4.0)) / 22.0, 0.0, 1.0)
		island_h = lerpf(OCEAN_FLOOR_Y, CITY_HEIGHT, _smoothstep(t_i))

	var shore_x: float = get_shore_x(z)
	var boardwalk_x: float = shore_x - BEACH_START_OFFSET
	var main_h: float = CITY_HEIGHT

	if x <= boardwalk_x:
		# Flat city plateau with subtle outer-edge rise on far west hills
		var west_hill: float = 0.0
		if x < -198.0:
			var t_w: float = clampf((-198.0 - x) / 36.0, 0.0, 1.0)
			west_hill = _smoothstep(t_w) * (3.5 + sin(z * 0.03) * 1.4)
		main_h = CITY_HEIGHT + west_hill
	elif x <= shore_x:
		# Sloped golden Vice Beach
		var t_b: float = (x - boardwalk_x) / maxf(shore_x - boardwalk_x, 0.001)
		main_h = lerpf(CITY_HEIGHT, SEA_LEVEL, _smoothstep(t_b * 0.92 + 0.04))
	else:
		# Smoothly slope seabed down into turquoise bay
		var t_o: float = clampf((x - shore_x) / 68.0, 0.0, 1.0)
		main_h = lerpf(SEA_LEVEL, OCEAN_FLOOR_Y, _smoothstep(t_o))

	# Gentle southern headland fade
	if z > 198.0:
		var t_s: float = clampf((z - 198.0) / 32.0, 0.0, 1.0)
		main_h = lerpf(main_h, OCEAN_FLOOR_Y, _smoothstep(t_s))
	elif z < -195.0:
		var t_n: float = clampf((-195.0 - z) / 32.0, 0.0, 1.0)
		main_h = lerpf(main_h, OCEAN_FLOOR_Y, _smoothstep(t_n))

	return maxf(main_h, island_h)


static func get_surface_height(x: float, z: float) -> float:
	## Walkable / drivable surface height including Pier deck and Causeway Marina bridge.
	var h: float = get_height(x, z)

	# Vice Beach Pier deck
	if x >= PIER_START_X and x <= PIER_END_X and absf(z - PIER_Z) <= PIER_HALF_WIDTH:
		if x < PIER_START_X + 6.0:
			var t_p: float = (x - PIER_START_X) / 6.0
			return maxf(h, lerpf(CITY_HEIGHT, PIER_DECK_Y, _smoothstep(t_p)))
		return maxf(h, PIER_DECK_Y)

	# Causeway Marina bridge deck
	if x >= CAUSEWAY_START_X and x <= CAUSEWAY_ISLAND_START_X + 6.0 and absf(z - CAUSEWAY_Z) <= CAUSEWAY_HALF_WIDTH:
		if x < CAUSEWAY_BRIDGE_FLAT_START_X:
			var t_up: float = (x - CAUSEWAY_START_X) / (CAUSEWAY_BRIDGE_FLAT_START_X - CAUSEWAY_START_X)
			return maxf(h, lerpf(CITY_HEIGHT, CAUSEWAY_DECK_Y, _smoothstep(t_up)))
		elif x <= CAUSEWAY_BRIDGE_FLAT_END_X:
			return maxf(h, CAUSEWAY_DECK_Y)
		else:
			var t_dn: float = (x - CAUSEWAY_BRIDGE_FLAT_END_X) / (CAUSEWAY_ISLAND_START_X + 6.0 - CAUSEWAY_BRIDGE_FLAT_END_X)
			return maxf(h, lerpf(CAUSEWAY_DECK_Y, CITY_HEIGHT, _smoothstep(t_dn)))

	return h


static func get_normal(x: float, z: float, step: float = 1.0) -> Vector3:
	var h_l: float = get_height(x - step, z)
	var h_r: float = get_height(x + step, z)
	var h_d: float = get_height(x, z - step)
	var h_u: float = get_height(x, z + step)
	return Vector3(h_l - h_r, 2.0 * step, h_d - h_u).normalized()


static func is_water(x: float, z: float) -> bool:
	return get_height(x, z) < SEA_LEVEL - 0.1


static func is_beach(x: float, z: float) -> bool:
	var shore_x: float = get_shore_x(z)
	var boardwalk_x: float = shore_x - BEACH_START_OFFSET
	return x > boardwalk_x and x < shore_x + 4.0 and z > -188.0 and z < 192.0


static func is_road(x: float, z: float) -> bool:
	# Ocean Drive
	if absf(x - OCEAN_DRIVE_X) <= OCEAN_DRIVE_WIDTH * 0.5 and z >= OCEAN_DRIVE_MIN_Z and z <= OCEAN_DRIVE_MAX_Z:
		return true
	# Downtown N-S avenues
	for ax: float in DOWNTOWN_AVENUE_X:
		if absf(x - ax) <= AVENUE_WIDTH * 0.5 and z >= -132.0 and z <= 185.0:
			return true
	# Downtown E-W cross streets
	for cz: float in DOWNTOWN_CROSS_Z:
		if absf(z - cz) <= AVENUE_WIDTH * 0.5 and x >= -178.0 and x <= OCEAN_DRIVE_X + OCEAN_DRIVE_WIDTH * 0.5:
			return true
	# Causeway bridge roadway
	if absf(z - CAUSEWAY_Z) <= CAUSEWAY_HALF_WIDTH and x >= OCEAN_DRIVE_X and x <= CAUSEWAY_ISLAND_CENTER.x:
		return true
	return false


static func get_district(x: float, z: float) -> String:
	if z >= -126.0 and z <= -66.0 and x >= 18.0:
		return "Causeway Marina"
	if x >= STUNT_MIN_X and x <= STUNT_MAX_X and z >= STUNT_MIN_Z and z <= STUNT_MAX_Z:
		return "Stunt Yard"
	if x >= 18.0:
		return "Vice Beach & Pier"
	if x >= -32.0:
		return "Ocean Drive"
	return "Downtown Skyline"


static func _smoothstep(t: float) -> float:
	var c: float = clampf(t, 0.0, 1.0)
	return c * c * (3.0 - 2.0 * c)
