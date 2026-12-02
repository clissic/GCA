class_name CameraRig
extends Camera3D

const _ARM_REST := Vector3(0.26, 1.32, -0.04)
const _LOOK_YAW_SPEED := 0.0026
const _LOOK_PITCH_SPEED := 0.0021
const _PRESET_NAME := ["cenital", "tercera", "primera"]

@export var follow_game_control := true
@export var target_path: NodePath
@export var preset := 0

var target: Node3D
var _anchor := Vector3.ZERO
var _zoom := 1
var _has_anchor := false
var _snap_camera := false
var _look_yaw := 0.0
var _look_pitch := 0.0
var _profiles: Array[CameraProfile] = []


func _ready() -> void:
	top_level = true
	current = true
	_profiles = _build_profiles()
	if follow_game_control:
		if not Game.control_changed.is_connected(_on_control_changed):
			Game.control_changed.connect(_on_control_changed)
		if Game.controlled != null:
			set_target(Game.controlled)
	elif target_path != NodePath():
		var node := get_node_or_null(target_path)
		if node is Node3D:
			set_target(node)
	_apply_profile()


func set_target(node: Node3D) -> void:
	target = node
	_has_anchor = false


func snap() -> void:
	_has_anchor = false


func uses_mouse_look() -> bool:
	return preset != 0 and _pawn_on_foot()


func look_yaw() -> float:
	return _look_yaw


func look_pitch() -> float:
	return _look_pitch


func is_aiming() -> bool:
	if not uses_mouse_look() or get_tree().paused:
		return false
	if not Input.is_action_pressed("aim"):
		return false
	var pawn := _player_pawn()
	if pawn == null or pawn.weapon == null or pawn.weapon.current() == null:
		return false
	return pawn.weapon.reload_left <= 0.0


func scoped() -> bool:
	if not is_aiming():
		return false
	var pawn := _player_pawn()
	return pawn != null and pawn.weapon.current().id == "sniper"


func profile_name() -> String:
	if preset == 0:
		return "cenital / %s" % _profiles[_zoom].label
	return _PRESET_NAME[preset]


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("zoom_in"):
		_zoom = maxi(_zoom - 1, 0)
		_apply_profile()
	elif event.is_action_pressed("zoom_out"):
		_zoom = mini(_zoom + 1, _profiles.size() - 1)
		_apply_profile()
	elif event.is_action_pressed("camera_preset"):
		preset = (preset + 1) % 3
		_snap_camera = true
		_adopt_yaw()
		_apply_profile()


func _input(event: InputEvent) -> void:
	if not (event is InputEventMouseMotion) or not uses_mouse_look():
		return
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	var motion := event as InputEventMouseMotion
	var yaw_speed := _LOOK_YAW_SPEED
	var pitch_speed := _LOOK_PITCH_SPEED
	if is_aiming():
		var scaled := 0.22 if scoped() else 0.7
		yaw_speed *= scaled
		pitch_speed *= scaled
	_look_yaw -= motion.relative.x * yaw_speed
	_look_pitch = clampf(_look_pitch + motion.relative.y * pitch_speed, deg_to_rad(-80.0), deg_to_rad(80.0))


func _process(delta: float) -> void:
	if target == null or not is_instance_valid(target):
		return
	_sync_mouse()
	_sync_body()
	_update_fov(delta)
	if uses_mouse_look():
		_process_look(delta)
		return
	var focus := target.get_global_transform_interpolated().origin
	var profile := _active_profile()
	if preset == 0:
		if not _has_anchor:
			_anchor = focus
			_has_anchor = true
		else:
			var offset := Vector2(focus.x - _anchor.x, focus.z - _anchor.z)
			var limit := profile.dead_zone
			if offset.length() > limit:
				offset = offset.normalized() * limit
				_anchor.x = focus.x - offset.x
				_anchor.z = focus.z - offset.y
			_anchor.y = focus.y
	else:
		_anchor = focus
		_has_anchor = true
	var desired := _camera_position(_anchor, profile)
	if preset == 2 or _snap_camera:
		global_position = desired
		_snap_camera = false
	else:
		var blend := 1.0 - exp(-profile.follow_sharpness * delta)
		global_position = global_position.lerp(desired, blend)
	_aim_at(_anchor, profile)


func _process_look(delta: float) -> void:
	var focus := target.get_global_transform_interpolated().origin
	var look_basis := Basis.from_euler(Vector3(-_look_pitch, _look_yaw, 0.0))
	var forward := -look_basis.z
	var desired := focus + Vector3(0.0, 1.58, 0.0) + forward * 0.1
	if preset == 1:
		var shoulder := focus + Vector3(0.0, 1.48, 0.0)
		var distance := 1.9 + float(_zoom) * 0.22
		var side := 0.78
		if scoped():
			distance = 0.7
			side = 0.22
		elif is_aiming():
			distance = 1.02
			side = 0.38
		desired = shoulder - forward * distance + look_basis.x * side + look_basis.y * 0.2
		desired = _avoid_walls(shoulder, desired)
	if preset == 2 or _snap_camera:
		global_position = desired
		_snap_camera = false
	else:
		var blend := 1.0 - exp(-14.0 * delta)
		global_position = global_position.lerp(desired, blend)
	global_rotation = Vector3(-_look_pitch, _look_yaw, 0.0)


func _camera_position(anchor: Vector3, profile: CameraProfile) -> Vector3:
	var forward := _flat_forward()
	if preset == 2:
		return anchor + Vector3(0.0, 1.62, 0.0) + forward * 0.28
	if preset == 1:
		var distance := 6.2 + float(_zoom) * 1.8
		var desired := anchor - forward * distance + Vector3(0.0, 2.8, 0.0)
		return _avoid_walls(anchor + Vector3(0.0, 1.4, 0.0), desired)
	var pitch := deg_to_rad(profile.pitch_degrees)
	var height := sin(pitch) * profile.distance
	var back := cos(pitch) * profile.distance
	return Vector3(anchor.x, anchor.y + height, anchor.z + back)


func _aim_at(anchor: Vector3, profile: CameraProfile) -> void:
	var look := Vector3(anchor.x, anchor.y + profile.look_height, anchor.z)
	if preset == 2:
		look = global_position + _flat_forward() * 12.0 + Vector3(0.0, -0.35, 0.0)
	elif preset == 1:
		look = anchor + Vector3(0.0, 1.35, 0.0)
	if profile.pitch_degrees >= 89.0 and preset == 0:
		rotation_degrees = Vector3(-90, 0, 0)
		return
	if global_position.distance_squared_to(look) < 0.01:
		return
	look_at(look, Vector3.UP)


func _flat_forward() -> Vector3:
	if target == null:
		return Vector3(0.0, 0.0, -1.0)
	var forward := -target.global_transform.basis.z
	forward.y = 0.0
	if forward.length_squared() < 0.0001:
		return Vector3(0.0, 0.0, -1.0)
	return forward.normalized()


func _avoid_walls(from: Vector3, desired: Vector3) -> Vector3:
	var space := get_world_3d().direct_space_state
	if space == null:
		return desired
	var query := PhysicsRayQueryParameters3D.create(from, desired)
	query.collision_mask = Layers.WORLD
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return desired
	var normal := hit.normal as Vector3
	return (hit.position as Vector3) + normal * 0.35


func _sync_mouse() -> void:
	var map := get_tree().get_first_node_in_group("city_map") as CanvasItem
	var map_open := map != null and map.visible
	var capture := uses_mouse_look() and not get_tree().paused and not map_open
	var mode := Input.MOUSE_MODE_CAPTURED if capture else Input.MOUSE_MODE_VISIBLE
	if Input.mouse_mode != mode:
		Input.mouse_mode = mode


func _sync_body() -> void:
	var pawn := get_tree().get_first_node_in_group("player") as OnFootPawn
	if pawn == null:
		return
	var visual := pawn.visual
	if visual == null:
		return
	visual.visible = not pawn.seated
	if pawn.seated:
		return
	var actor := visual.get_node_or_null("Actor") as Node3D
	var arm := visual.get_node_or_null("Arm") as Node3D
	var first := preset == 2 and _pawn_on_foot()
	var scope := scoped()
	if actor != null:
		actor.visible = not first
		var armed := pawn.weapon != null and pawn.weapon.equipped
		if arm != null:
			arm.visible = first and armed and not scope
		FigureVisual.hold_gun(visual, first)
	else:
		for child in visual.get_children():
			child.visible = not first or child == arm
	if arm == null:
		return
	if first:
		var pitched := Basis(Vector3.RIGHT, -_look_pitch)
		var eye := Vector3(0.0, 1.55, -0.06)
		arm.position = eye + pitched * Vector3(0.28, -0.32, -0.38)
		arm.rotation = Vector3(-_look_pitch, 0.02, 0.0)
		arm.scale = Vector3.ONE
		visual.rotation = Vector3.ZERO
		visual.position = Vector3.ZERO
	else:
		arm.scale = Vector3.ONE
		arm.position = _ARM_REST
		if preset == 1 and _pawn_on_foot():
			arm.rotation.x = -_look_pitch


func _player_pawn() -> OnFootPawn:
	return get_tree().get_first_node_in_group("player") as OnFootPawn


func _update_fov(delta: float) -> void:
	var goal := _profiles[_zoom].fov
	if preset == 2:
		goal = 70.0
	elif preset == 1:
		goal = 62.0
	if scoped():
		goal = 14.0 if preset == 2 else 22.0
	elif is_aiming():
		goal = 46.0 if preset == 2 else 42.0
	fov = lerpf(fov, goal, clampf(delta * 10.0, 0.0, 1.0))


func _pawn_on_foot() -> bool:
	var pawn := get_tree().get_first_node_in_group("player") as OnFootPawn
	return pawn != null and is_instance_valid(pawn) and not pawn.seated and pawn.controlled


func _adopt_yaw() -> void:
	if target is Node3D:
		_look_yaw = (target as Node3D).global_rotation.y
	_look_pitch = 0.0


func _active_profile() -> CameraProfile:
	return _profiles[_zoom]


func _apply_profile() -> void:
	projection = PROJECTION_PERSPECTIVE
	near = 0.02 if preset == 2 else 0.05
	fov = 70.0 if preset == 2 else _profiles[_zoom].fov
	if preset == 1:
		fov = 62.0


func _build_profiles() -> Array[CameraProfile]:
	var street := CameraProfile.new()
	street.label = "calle"
	street.distance = 16.0
	street.ortho_size = 14.0
	street.dead_zone = 0.35
	var block := CameraProfile.new()
	block.label = "manzana"
	block.distance = 28.0
	block.ortho_size = 26.0
	block.fov = 50.0
	var district := CameraProfile.new()
	district.label = "barrio"
	district.distance = 48.0
	district.ortho_size = 46.0
	district.fov = 52.0
	district.dead_zone = 0.8
	return [street, block, district]


func _on_control_changed(node: Node) -> void:
	if node is Node3D:
		set_target(node)
		if node is OnFootPawn:
			_look_yaw = (node as Node3D).global_rotation.y
			_look_pitch = 0.0
