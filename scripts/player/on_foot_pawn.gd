class_name OnFootPawn
extends CharacterBody3D

const SEAT_OFFSET := Vector3.ZERO

@export var stats: PawnStats

var controlled := true
var seated := false
var vehicle: ArcadeVehicle

@onready var visual: Node3D = $Visual
@onready var damageable: Damageable = $Damageable
@onready var weapon: WeaponController = $WeaponController
@onready var enter_cast: ShapeCast3D = $EnterCast

var _hurt := 0.0
var _step := 0.0
var _kick := 0.0
var _recoil := Vector3.ZERO


func _ready() -> void:
	if stats == null:
		stats = load("res://data/pawns/pawn_default.tres") as PawnStats
	add_to_group("player")
	collision_layer = Layers.PAWN
	collision_mask = Layers.WORLD | Layers.VEHICLE | Layers.PEDESTRIAN
	floor_snap_length = 0.35
	floor_max_angle = deg_to_rad(50.0)
	damageable.max_health = stats.max_health
	damageable.health = stats.max_health
	damageable.died.connect(_on_died)
	damageable.health_changed.connect(_on_hurt)
	if not weapon.fired.is_connected(_on_shot):
		weapon.fired.connect(_on_shot)
	_dress()
	Game.register_player(self)


func _physics_process(delta: float) -> void:
	if seated or not controlled:
		return
	var throttle := Input.get_action_strength("accelerate")
	var brake := Input.get_action_strength("brake")
	var steer := Input.get_axis("steer_left", "steer_right")
	var running := Input.is_action_pressed("run")
	var rig := _look_rig()
	var aiming := rig != null and rig.is_aiming()
	var top := stats.walk_speed if aiming else (stats.run_speed if running else stats.walk_speed)
	if aiming:
		top *= 0.58
	if rig != null:
		rotation.y = rig.look_yaw()
	else:
		rotate_y(-steer * 2.6 * delta)
	var forward := -global_basis.z
	forward.y = 0.0
	if forward.length_squared() < 0.0001:
		forward = Vector3(0, 0, -1)
	else:
		forward = forward.normalized()
	var right := global_basis.x
	right.y = 0.0
	right = right.normalized()
	var forward_speed := Vector3(velocity.x, 0.0, velocity.z).dot(forward)
	if brake > 0.0:
		if forward_speed > 0.2:
			forward_speed = move_toward(forward_speed, 0.0, stats.friction * brake * delta)
		else:
			forward_speed = move_toward(forward_speed, -top * 0.55, stats.acceleration * 0.65 * brake * delta)
	elif throttle > 0.0:
		forward_speed = move_toward(forward_speed, top, stats.acceleration * throttle * delta)
	else:
		forward_speed = move_toward(forward_speed, 0.0, stats.friction * delta)
	var side_speed := 0.0
	if rig != null:
		var current_side := Vector3(velocity.x, 0.0, velocity.z).dot(right)
		if absf(steer) > 0.01:
			side_speed = move_toward(current_side, steer * top, stats.acceleration * delta)
		else:
			side_speed = move_toward(current_side, 0.0, stats.friction * delta)
	var shove := Vector3(_recoil.x, 0.0, _recoil.z)
	_recoil = _recoil.move_toward(Vector3.ZERO, 16.0 * delta)
	var planar := forward * forward_speed + right * side_speed
	if rig != null:
		planar = planar.limit_length(top)
	velocity.x = planar.x + shove.x
	velocity.z = planar.z + shove.z
	if not is_on_floor():
		velocity.y -= 28.0 * delta
	elif _recoil.y > 0.8:
		velocity.y = _recoil.y
		_recoil.y = 0.0
	else:
		velocity.y = -0.2
	move_and_slide()
	if Input.is_action_just_pressed("interact"):
		_try_enter()
	_recover_visual(delta)


func _process(delta: float) -> void:
	if seated:
		weapon.accepting_input = false
		return
	weapon.accepting_input = controlled
	_kick = maxf(0.0, _kick - delta)
	_update_animation(delta)


func _look_rig() -> CameraRig:
	var camera := get_viewport().get_camera_3d()
	if camera is CameraRig and (camera as CameraRig).uses_mouse_look():
		return camera as CameraRig
	return null


func _camera_wish(camera: Camera3D) -> Vector3:
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if camera == null:
		return Vector3(input.x, 0.0, input.y)
	var basis := camera.global_transform.basis
	var forward := -basis.z
	var right := basis.x
	forward.y = 0.0
	right.y = 0.0
	forward = forward.normalized()
	right = right.normalized()
	return right * input.x - forward * input.y


func _face_aim() -> void:
	var aim := Aim.point(global_position.y, get_viewport())
	var flat := aim - global_position
	flat.y = 0.0
	if flat.length_squared() < 0.05:
		return
	look_at(global_position + flat, Vector3.UP)


func _try_enter() -> void:
	var candidate := _nearest_vehicle(3.0)
	if candidate == null:
		return
	var local_target := to_local(candidate.global_position + Vector3(0, 0.6, 0))
	enter_cast.target_position = local_target.limit_length(2.4)
	enter_cast.force_shapecast_update()
	var hit := false
	for i in enter_cast.get_collision_count():
		if enter_cast.get_collider(i) == candidate:
			hit = true
			break
	if hit and candidate.can_be_entered():
		enter_vehicle(candidate)


func _nearest_vehicle(radius: float) -> ArcadeVehicle:
	var best: ArcadeVehicle = null
	var best_distance := radius
	for node in get_tree().get_nodes_in_group("vehicle"):
		if not (node is ArcadeVehicle):
			continue
		var car := node as ArcadeVehicle
		if not car.can_be_entered():
			continue
		var distance := global_position.distance_to(car.global_position)
		if distance < best_distance:
			best = car
			best_distance = distance
	return best


func enter_vehicle(car: ArcadeVehicle) -> void:
	if not car.can_be_entered():
		return
	seated = true
	controlled = false
	vehicle = car
	weapon.accepting_input = false
	set_physics_process(false)
	collision_layer = 0
	collision_mask = 0
	$CollisionShape3D.disabled = true
	velocity = Vector3.ZERO
	visual.rotation = Vector3.ZERO
	visual.position = Vector3.ZERO
	var seat: Node3D = car.seat
	reparent(seat)
	position = SEAT_OFFSET
	rotation = Vector3.ZERO
	car.board(self)
	Game.set_controlled(car)
	EventBus.entered_vehicle.emit(self, car)


func exit_vehicle(forced: bool = false) -> void:
	if vehicle == null:
		return
	var car := vehicle
	var drop := car.find_exit_position()
	if drop == Vector3.INF:
		if not forced:
			return
		# Si el auto quedó trabado, lo soltamos al costado igual.
		drop = car.global_position + car.global_basis.x * 1.8
		drop.y = car.global_position.y + 0.15
	seated = false
	vehicle = null
	var scene := get_tree().current_scene
	if scene == null:
		scene = car.get_parent()
	reparent(scene)
	global_position = drop
	global_rotation = Vector3(0.0, car.global_rotation.y, 0.0)
	$CollisionShape3D.disabled = false
	collision_layer = Layers.PAWN
	collision_mask = Layers.WORLD | Layers.VEHICLE | Layers.PEDESTRIAN
	set_physics_process(true)
	controlled = true
	velocity = Vector3.ZERO
	visual.rotation = Vector3.ZERO
	visual.position = Vector3.ZERO
	car.unboard()
	Game.set_controlled(self)
	EventBus.exited_vehicle.emit(self, car)
	reset_physics_interpolation()


func stand_at(at: Vector3, yaw: float) -> void:
	if seated:
		exit_vehicle(true)
	controlled = true
	set_physics_process(true)
	set_process(true)
	var shape_node := get_node_or_null("CollisionShape3D") as CollisionShape3D
	if shape_node != null:
		shape_node.disabled = false
	collision_layer = Layers.PAWN
	collision_mask = Layers.WORLD | Layers.VEHICLE | Layers.PEDESTRIAN
	velocity = Vector3.ZERO
	global_position = at
	global_rotation = Vector3(0.0, yaw, 0.0)
	if visual != null:
		visual.visible = true
		visual.position = Vector3.ZERO
		visual.rotation = Vector3.ZERO
		visual.scale = Vector3.ONE
	weapon.accepting_input = true
	reset_physics_interpolation()


func knock_out() -> void:
	if seated:
		exit_vehicle(true)
	controlled = false
	set_physics_process(false)
	weapon.accepting_input = false
	velocity = Vector3.ZERO
	if visual != null:
		visual.visible = true
		FigureVisual.play_death(visual)
	if damageable.health > 0.0:
		damageable.health = 0.0
		damageable.health_changed.emit(0.0, damageable.max_health)


func recover_at(at: Vector3, yaw: float) -> void:
	stand_at(at, yaw)
	FigureVisual.revive(visual)
	damageable.health = damageable.max_health
	damageable.iframe = 0.75
	damageable.health_changed.emit(damageable.health, damageable.max_health)
	weapon.reload_left = 0.0
	weapon.accepting_input = true
	_hurt = 0.0
	_recoil = Vector3.ZERO
	Game.set_controlled(self)


func horizontal_speed() -> float:
	return Vector2(velocity.x, velocity.z).length()


func _on_hurt(_current: float, _maximum: float) -> void:
	_hurt = 0.18


func _recover_visual(delta: float) -> void:
	if _hurt > 0.0:
		_hurt = maxf(0.0, _hurt - delta)
		visual.scale = Vector3(1.08, 0.9, 1.08)
	else:
		visual.scale = visual.scale.lerp(Vector3.ONE, clampf(delta * 10.0, 0.0, 1.0))


func _on_died() -> void:
	# La ciudad sigue cargada: Game espera el clip y nos deja en el spawn.
	Game.notify_player_down()


func add_shove(push: Vector3) -> void:
	_recoil += push


func _on_shot() -> void:
	_kick = 0.14


func _dress() -> void:
	FigureVisual.attach_player(visual)
	var weapon_data := weapon.current()
	FigureVisual.dress_gun(visual, weapon_data.id if weapon_data != null else "single")


func _update_animation(delta: float) -> void:
	var speed := horizontal_speed()
	var gait := 0.0
	if speed > 0.25:
		var running := speed > stats.walk_speed + 0.2
		gait = 1.0 if running else 0.52
		_step += delta * (9.4 if running else 6.0)
	else:
		_step += delta * 1.4
	FigureVisual.pose(visual, _step, gait, _kick)
