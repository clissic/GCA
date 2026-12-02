class_name Pedestrian
extends CharacterBody3D

enum State { WALK, FLEE, DEAD }

const FLEE_SPEED := 6.1

var points: PackedVector3Array = PackedVector3Array()
var state := State.WALK
var mind = null
var oficial := false
var _target := Vector3.ZERO
var _threat := Vector3.ZERO
var _avoid_wait := 0.0
var _got_safe := false
var _step := 0.0
var _shove := Vector3.ZERO
var _plan := &"wander"
var _stuck := 0.0
static var _blood: StandardMaterial3D

@onready var agent: NavigationAgent3D = $NavigationAgent3D
@onready var damageable: Damageable = $Damageable
@onready var visual: Node3D = $Visual


func _ready() -> void:
	add_to_group("pedestrian")
	collision_layer = Layers.PEDESTRIAN
	collision_mask = Layers.SOLID
	floor_snap_length = 0.3
	agent.path_desired_distance = 0.45
	agent.target_desired_distance = 0.7
	agent.radius = 0.35
	agent.height = 1.7
	agent.max_speed = 1.7
	agent.avoidance_enabled = not oficial
	if not agent.velocity_computed.is_connected(_on_velocity):
		agent.velocity_computed.connect(_on_velocity)
	damageable.died.connect(_on_died)
	damageable.health_changed.connect(_on_hurt)
	mind = (load("res://scripts/ai/mind/agent_mind.gd") as Script).new()
	mind.name = "Mind"
	mind.role = 1 if oficial else 0
	add_child(mind)
	_build_figure()
	_pick_target(false)


func setup(wander: PackedVector3Array) -> void:
	points = wander
	if is_inside_tree():
		_pick_target(false)


func _physics_process(delta: float) -> void:
	if mind != null and mind.plan == &"dead":
		state = State.DEAD
	if state == State.DEAD:
		return
	_follow_plan()
	if oficial and state != State.DEAD:
		_arrestar_si_alcanza()
	if mind != null and mind.plan == &"alert":
		_face(mind.stimulus_at)
		_step_limbs(delta)
		_apply(Vector3.ZERO)
		return
	var persigue := _plan == &"pursue" or _plan == &"combat"
	if persigue:
		agent.max_speed = 4.8
	elif state == State.FLEE:
		agent.max_speed = FLEE_SPEED + 0.3
	else:
		agent.max_speed = 1.7
	if not persigue and state != State.FLEE and Vector2(velocity.x, velocity.z).length() < 0.18 and not agent.is_navigation_finished():
		_stuck += delta
		if _stuck > 1.1:
			_stuck = 0.0
			if mind != null:
				mind.blocked = true
			_pick_target(false)
	else:
		_stuck = 0.0
		if mind != null:
			mind.blocked = false
	if not persigue and agent.is_navigation_finished():
		_pick_target(state == State.FLEE)
	_step_limbs(delta)
	var desired := _desired_direction() * _speed()
	if agent.avoidance_enabled:
		agent.set_velocity(desired)
		_avoid_wait += delta
		if _avoid_wait > 0.6 and not _got_safe:
			agent.avoidance_enabled = false
	else:
		_apply(desired)


func _follow_plan() -> void:
	if mind == null:
		return
	var next: StringName = mind.plan
	if next == _plan:
		if next == &"investigate" and _target.distance_squared_to(mind.stimulus_at) > 1.0:
			_target = mind.stimulus_at
			agent.target_position = _target
		elif next == &"flee" and _target.distance_squared_to(mind.stimulus_at) < 36.0:
			_threat = mind.stimulus_at
			_pick_target(true)
		elif next == &"pursue" or next == &"combat":
			_acercar_objetivo()
		return
	_plan = next
	state = State.FLEE if next == &"flee" else State.WALK
	if next == &"flee":
		_threat = mind.stimulus_at
		_pick_target(true)
	elif next == &"investigate":
		_target = mind.stimulus_at
		agent.target_position = _target
	elif next == &"pursue" or next == &"combat":
		_acercar_objetivo()
	elif next == &"wander":
		_pick_target(false)


func _acercar_objetivo() -> void:
	var dest := global_position
	var quarry = Game.player
	if quarry != null and is_instance_valid(quarry):
		dest = quarry.global_position
	elif mind != null and mind.has_stimulus:
		dest = mind.stimulus_at
	if _target.distance_squared_to(dest) > 2.25:
		_target = dest
		agent.target_position = dest


func _arrestar_si_alcanza() -> void:
	var quarry = Game.player
	if quarry == null or not is_instance_valid(quarry):
		return
	if quarry.get("seated") == true:
		return
	if _plan != &"pursue" and _plan != &"combat":
		return
	if global_position.distance_to(quarry.global_position) < 2.3:
		Game.notify_player_down()


func _face(at: Vector3) -> void:
	var to := at - global_position
	to.y = 0.0
	if to.length() > 0.2:
		look_at(global_position + to, Vector3.UP)


func _desired_direction() -> Vector3:
	var next := agent.get_next_path_position()
	var direction := next - global_position
	direction.y = 0.0
	if direction.length() < 0.45 and state == State.FLEE:
		direction = global_position - _threat
		direction.y = 0.0
	elif direction.length() < 0.25:
		direction = _target - global_position
		direction.y = 0.0
	if direction.length() < 0.15:
		return Vector3.ZERO
	return direction.normalized()


func _speed() -> float:
	if _plan == &"pursue" or _plan == &"combat":
		return 4.4
	return FLEE_SPEED if state == State.FLEE else 1.35


func add_shove(push: Vector3) -> void:
	if state == State.DEAD:
		return
	_shove += push
	if mind != null:
		mind.note(global_position - push)


func _apply(safe: Vector3) -> void:
	var delta := get_physics_process_delta_time()
	velocity.x = safe.x + _shove.x
	velocity.z = safe.z + _shove.z
	_shove = _shove.move_toward(Vector3.ZERO, 14.0 * delta)
	if not is_on_floor():
		velocity.y -= 28.0 * delta
	elif _shove.y > 1.2:
		velocity.y = _shove.y
		_shove.y = 0.0
	else:
		velocity.y = -0.2
	var flat := Vector3(velocity.x, 0, velocity.z)
	if flat.length_squared() > 0.05:
		look_at(global_position + flat, Vector3.UP)
	move_and_slide()


func _on_velocity(safe: Vector3) -> void:
	_got_safe = true
	_avoid_wait = 0.0
	if state != State.DEAD:
		_apply(safe)


func _pick_target(flee: bool) -> void:
	if points.is_empty():
		return
	if flee:
		var best := points[0]
		var best_distance := -1.0
		var threat := _target
		for i in mini(points.size(), 12):
			var point := points[(randi() + i) % points.size()]
			var distance := point.distance_to(threat)
			if distance > best_distance:
				best_distance = distance
				best = point
		_target = best
	else:
		_target = points[randi() % points.size()]
	agent.target_position = _target


func _on_hurt(current: float, _maximum: float) -> void:
	if current <= 0.0 or state == State.DEAD:
		return
	_spill(false)


func _build_figure() -> void:
	FigureVisual.attach_npc(visual, FigureVisual.next_style())


func _step_limbs(delta: float) -> void:
	var moving := Vector2(velocity.x, velocity.z).length() > 0.2
	var gait := 0.0
	if mind != null and (mind.plan == &"flee" or mind.plan == &"pursue" or mind.plan == &"combat"):
		gait = 1.0
		_step += delta * 9.2
	elif moving:
		gait = 0.5
		_step += delta * 5.6
	else:
		_step += delta * 1.4
	FigureVisual.pose(visual, _step, gait, 0.0)


func _on_died() -> void:
	state = State.DEAD
	agent.avoidance_enabled = false
	collision_layer = 0
	collision_mask = 0
	_spill(true)
	if not FigureVisual.play_death(visual):
		var fall := create_tween()
		fall.set_parallel(true)
		fall.tween_property(visual, "rotation:x", deg_to_rad(82.0), 0.34)
		fall.tween_property(visual, "position:y", 0.14, 0.34)
	await get_tree().create_timer(4.0).timeout
	if is_instance_valid(self):
		queue_free()


func _spill(heavy: bool) -> void:
	var root := get_tree().current_scene
	if root == null:
		return
	var origin := global_position + Vector3(0.0, 1.15, 0.0)
	var count := 8 if heavy else 5
	for _i in count:
		var drop := MeshInstance3D.new()
		var ball := SphereMesh.new()
		var radius := randf_range(0.03, 0.065)
		ball.radius = radius
		ball.height = radius * 2.0
		ball.radial_segments = 6
		ball.rings = 3
		drop.mesh = ball
		drop.material_override = _blood_material()
		drop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(drop)
		drop.global_position = origin
		var travel := Vector3(randf_range(-0.85, 0.85), randf_range(0.2, 0.9), randf_range(-0.85, 0.85))
		var ground := global_position + Vector3(travel.x, radius, travel.z)
		var tween := drop.create_tween()
		tween.tween_property(drop, "global_position", origin + travel, 0.1)
		tween.tween_property(drop, "global_position", ground, 0.28)
		tween.tween_callback(drop.queue_free)
	_stain(root, 0.5 if heavy else 0.26, 5.5 if heavy else 1.8)


func _stain(root: Node, size: float, life: float) -> void:
	for _i in 3:
		var stain := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(size * randf_range(0.4, 0.85), size * randf_range(0.28, 0.6))
		quad.orientation = QuadMesh.FACE_Y
		stain.mesh = quad
		stain.material_override = _blood_material()
		stain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(stain)
		stain.rotation.y = randf() * TAU
		stain.global_position = global_position + Vector3(randf_range(-0.16, 0.16), 0.045, randf_range(-0.16, 0.16))
		var tween := stain.create_tween()
		tween.tween_interval(life)
		tween.tween_property(stain, "scale", Vector3(0.05, 1.0, 0.05), 0.45)
		tween.tween_callback(stain.queue_free)


func _blood_material() -> StandardMaterial3D:
	if _blood == null:
		_blood = StandardMaterial3D.new()
		_blood.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_blood.albedo_color = Color(0.62, 0.04, 0.05)
		_blood.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	return _blood
