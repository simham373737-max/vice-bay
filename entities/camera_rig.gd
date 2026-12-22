class_name CameraRig
extends Camera3D

## Smooth follow camera rig adjusting distance/height/FOV between Title Vista,
## On-Foot, and Driving (Close / Wide modes). Avoids sudden jumps on mode swap.

var _title_angle: float = 0.0
var _smooth_target: Vector3 = Vector3.ZERO
var _smooth_yaw: float = 0.0


func _ready() -> void:
	current = true
	far = 920.0
	fov = 66.0


func _process(delta: float) -> void:
	if not GameState.has_started:
		# Live sunset Ocean Drive vista sweep on Title Screen
		_title_angle += delta * 0.14
		var look_pt: Vector3 = Vector3(-4.0, 9.0, 12.0)
		var cam_pos: Vector3 = Vector3(26.0 + sin(_title_angle) * 14.0, 13.5 + cos(_title_angle * 0.7) * 2.2, 62.0 + cos(_title_angle) * 18.0)
		global_position = global_position.lerp(cam_pos, clampf(delta * 3.0, 0.0, 1.0)) if _title_angle > 0.05 else cam_pos
		look_at(look_pt, Vector3.UP)
		fov = lerpf(fov, 64.0, delta * 3.0)
		return

	if GameState.is_driving and GameState.active_vehicle != null:
		var veh: Node3D = GameState.active_vehicle
		var dist: float = 11.4 if GameState.camera_wide else 8.4
		var height: float = 4.6 if GameState.camera_wide else 3.4
		var target_fov: float = lerpf(66.0, 84.0, clampf(GameState.vehicle_speed_kmh / 160.0, 0.0, 1.0))

		var fwd: Vector3 = -veh.global_transform.basis.z
		fwd.y = 0.0
		if fwd.length_squared() < 0.001:
			fwd = Vector3.FORWARD
		else:
			fwd = fwd.normalized()

		var desired_pos: Vector3 = veh.global_position - fwd * dist + Vector3.UP * height
		var min_y: float = TerrainHeight.get_surface_height(desired_pos.x, desired_pos.z) + 1.2
		desired_pos.y = maxf(desired_pos.y, maxf(min_y, TerrainHeight.SEA_LEVEL + 1.4))

		global_position = global_position.lerp(desired_pos, clampf(delta * 7.5, 0.0, 1.0))
		_smooth_target = _smooth_target.lerp(veh.global_position + fwd * 3.5 + Vector3.UP * 1.4, clampf(delta * 10.0, 0.0, 1.0))
		look_at(_smooth_target, Vector3.UP)
		fov = lerpf(fov, target_fov, delta * 4.5)
	elif GameState.active_player != null:
		var p: Node3D = GameState.active_player
		var dist_p: float = 8.2 if GameState.camera_wide else 6.0
		var height_p: float = 3.8 if GameState.camera_wide else 2.8
		var back: Vector3 = p.global_transform.basis.z
		back.y = 0.0
		if back.length_squared() < 0.001:
			back = Vector3.BACK
		else:
			back = back.normalized()

		var look_d: Vector2 = GameState.consume_camera_look_delta()
		if look_d.length_squared() > 0.001:
			_smooth_yaw -= look_d.x * 0.0065
		else:
			var target_yaw: float = atan2(back.x, back.z)
			_smooth_yaw = lerp_angle(_smooth_yaw, target_yaw, clampf(delta * 2.2, 0.0, 1.0))

		var offset: Vector3 = Vector3(sin(_smooth_yaw), 0.0, cos(_smooth_yaw)) * dist_p + Vector3.UP * height_p
		var desired: Vector3 = p.global_position + offset
		var min_py: float = TerrainHeight.get_surface_height(desired.x, desired.z) + 1.0
		desired.y = maxf(desired.y, maxf(min_py, TerrainHeight.SEA_LEVEL + 1.4))

		global_position = global_position.lerp(desired, clampf(delta * 8.0, 0.0, 1.0))
		_smooth_target = _smooth_target.lerp(p.global_position + Vector3.UP * 1.42, clampf(delta * 11.0, 0.0, 1.0))
		look_at(_smooth_target, Vector3.UP)
		fov = lerpf(fov, 72.0 if GameState.is_sprint_held() else 64.0, delta * 5.0)
