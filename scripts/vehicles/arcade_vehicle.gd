class_name ArcadeVehicle
extends CharacterBody3D

enum Mode { PLAYER, LANE, PURSUIT }

@export var stats: VehicleStats
@export var model := "sedan"
@export var persistent := false
@export var parked := false

var mode := Mode.PLAYER
var controlled := false
var occupied_by: OnFootPawn
var lane_id := -1
var progress := 0.0
var route: Array[int] = []
var route_cursor := 0
var graph: RoadGraph
var reserved_key := -1
var stuck_time := 0.0

@onready var visual: Node3D = $Visual
@onready var seat: Marker3D = $Seat
@onready var damageable: Damageable = $Damageable
@onready var muzzle_left: Marker3D = $MuzzleLeft
@onready var muzzle_right: Marker3D = $MuzzleRight
@onready var engine_audio: EngineAudio = $EngineAudio

var _rays: Array[RayCast3D] = []
var _wheels: Array[Node3D] = []
var _shove := Vector3.ZERO
var _loose := 0.0
var _replan := 0.0
var _mind = null
var _corte := false
var _oficial_afuera := false
var _sirena: AudioStreamPlayer3D


func _ready() -> void:
	add_to_group("vehicle")
	collision_layer = Layers.VEHICLE
	collision_mask = Layers.SOLID
	floor_snap_length = 0.8
	floor_max_angle = deg_to_rad(50.0)
	floor_constant_speed = false
	floor_block_on_wall = false
	max_slides = 6
	safe_margin = 0.04
	if stats == null:
		stats = load("res://data/vehicles/vehicle_player.tres") as VehicleStats
	damageable.max_health = stats.max_health
	damageable.health = stats.max_health
	damageable.died.connect(_on_died)
	for child in get_children():
		if child is RayCast3D:
			_rays.append(child)
	_dress()
	if parked:
		persistent = true


func can_be_entered() -> bool:
	return not _corte and mode != Mode.PURSUIT and occupied_by == null and horizontal_speed() < 2.6


func board(pawn: OnFootPawn) -> void:
	occupied_by = pawn
	controlled = true
	mode = Mode.PLAYER
	_loose = 0.0
	persistent = true
	add_to_group("player_vehicle")
	if reserved_key >= 0 and graph != null:
		graph.release(reserved_key, self)
		reserved_key = -1


func unboard() -> void:
	occupied_by = null
	controlled = false
	remove_from_group("player_vehicle")
	if not parked:
		persistent = false


func set_traffic(road_graph: RoadGraph, id: int) -> void:
	graph = road_graph
	lane_id = id
	progress = 0.0
	mode = Mode.LANE
	controlled = false
	stats = load("res://data/vehicles/vehicle_traffic.tres") as VehicleStats
	damageable.max_health = stats.max_health
	damageable.health = stats.max_health
	var look := VehicleVisual.next_traffic_id()
	apply_model(look)
	paint(VehicleVisual.traffic_color(look))
	_plan_route()
	_ensure_mind(0)


func set_pursuit(road_graph: RoadGraph) -> void:
	graph = road_graph
	mode = Mode.PURSUIT
	controlled = false
	stats = load("res://data/vehicles/vehicle_pursuit.tres") as VehicleStats
	damageable.max_health = stats.max_health
	damageable.health = stats.max_health
	apply_model("police")
	if graph != null and not graph.lanes.is_empty():
		var near := _nearest_lane(global_position)
		lane_id = int(near["id"])
		progress = float(near["along"])
		_plan_route()
		var lane := graph.get_lane(lane_id)
		if lane != null:
			var heading := lane.tangent(progress)
			if heading.length_squared() > 0.01:
				look_at(global_position + heading, Vector3.UP)
	var police = _ensure_mind(1)
	if Game.player != null:
		police.note(Game.player.global_position)
	persistent = true
	add_to_group("patrulla")
	_poner_sirena()


func poner_corte(road_graph: RoadGraph, lane: int) -> bool:
	graph = road_graph
	mode = Mode.PLAYER
	controlled = false
	_corte = true
	persistent = true
	lane_id = lane
	stats = load("res://data/vehicles/vehicle_pursuit.tres") as VehicleStats
	damageable.max_health = stats.max_health
	damageable.health = stats.max_health
	apply_model("police")
	if graph == null or not graph.try_reserve(lane, self):
		return false
	reserved_key = lane
	_ensure_mind(1)
	add_to_group("corte")
	_poner_sirena()
	return true


func bajar_oficial():
	if _oficial_afuera:
		return null
	_oficial_afuera = true
	var spot := find_exit_position()
	if spot == Vector3.INF:
		spot = global_position + global_basis.x * 2.4 + Vector3(0.0, 0.15, 0.0)
	var afuera := spot - global_position
	afuera.y = 0.0
	if afuera.length() < 2.2:
		if afuera.length() < 0.2:
			afuera = global_basis.x
		spot = global_position + afuera.normalized() * 2.4 + Vector3(0.0, 0.15, 0.0)
	var spawned := (load("res://scenes/ai/pedestrian.tscn") as PackedScene).instantiate()
	if not (spawned is Pedestrian):
		if spawned is Node:
			(spawned as Node).free()
		_oficial_afuera = false
		return null
	var ped := spawned as Pedestrian
	ped.oficial = true
	var parent := get_parent()
	if parent == null:
		ped.free()
		_oficial_afuera = false
		return null
	parent.add_child(ped)
	ped.global_position = spot
	var host := get_tree().get_first_node_in_group("road_graph_host")
	var wander := PackedVector3Array()
	if host != null and "wander_points" in host:
		wander = host.wander_points
	ped.setup(wander)
	if Game.player != null and ped.mind != null:
		ped.mind.note(Game.player.global_position)
	return ped


func tiene_sirena() -> bool:
	return _sirena != null and is_instance_valid(_sirena) and _sirena.playing


func _poner_sirena() -> void:
	if _sirena != null and is_instance_valid(_sirena):
		if not _sirena.playing:
			_sirena.play()
		return
	var nodo := AudioStreamPlayer3D.new()
	nodo.name = "Sirena"
	nodo.bus = "Vehicles"
	var asset := load("res://assets/audio/siren.wav")
	if asset is AudioStreamWAV:
		var looped := (asset as AudioStreamWAV).duplicate() as AudioStreamWAV
		looped.loop_mode = AudioStreamWAV.LOOP_FORWARD
		nodo.stream = looped
	else:
		nodo.stream = asset
	nodo.max_distance = 70.0
	nodo.unit_size = 12.0
	nodo.volume_db = -8.0
	add_child(nodo)
	nodo.play()
	_sirena = nodo


func horizontal_speed() -> float:
	return Vector2(velocity.x, velocity.z).length()


func find_exit_position() -> Vector3:
	var space := get_world_3d().direct_space_state
	var shape := CapsuleShape3D.new()
	shape.radius = 0.4
	shape.height = 1.7
	for side: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK]:
		var pos: Vector3 = global_position + global_basis * (side * 1.7) + Vector3(0, 0.15, 0)
		var params := PhysicsShapeQueryParameters3D.new()
		params.shape = shape
		params.transform = Transform3D(Basis(), pos + Vector3(0, 0.9, 0))
		params.collision_mask = Layers.WORLD | Layers.VEHICLE
		params.exclude = [get_rid()]
		if space.intersect_shape(params, 1).is_empty():
			return pos
	return Vector3.INF


func _physics_process(delta: float) -> void:
	if _loose > 0.0:
		_loose = maxf(_loose - delta, 0.0)
	if _corte:
		drive(delta, 0.0, 1.0, 0.0)
		_align_visual(delta)
		_spin_wheels(delta)
		if engine_audio != null:
			engine_audio.update_speed(horizontal_speed(), stats.max_speed)
		return
	if controlled:
		var throttle := Input.get_action_strength("accelerate")
		var brake := Input.get_action_strength("brake")
		var steer := Input.get_axis("steer_left", "steer_right")
		drive(delta, throttle, brake, steer)
		_drive_by()
	elif mode == Mode.LANE and graph != null and lane_id >= 0:
		_drive_lane(delta)
	elif mode == Mode.PURSUIT:
		_drive_pursuit(delta)
	else:
		drive(delta, 0.0, 0.35, 0.0)
	_align_visual(delta)
	_spin_wheels(delta)
	if engine_audio != null:
		engine_audio.update_speed(horizontal_speed(), stats.max_speed)


func _unhandled_input(event: InputEvent) -> void:
	if controlled and event.is_action_pressed("interact") and occupied_by != null:
		occupied_by.exit_vehicle()


func drive(delta: float, throttle: float, brake_input: float, steer_input: float) -> void:
	var ground := _sample_ground()
	var grounded := bool(ground["hit"])
	var up := global_basis.y.lerp(Vector3.UP, clampf(delta * 5.0, 0.0, 1.0)).normalized()
	if grounded:
		up = ground["normal"]
	var heading := _forward()
	var slope_forward := heading.slide(up)
	if slope_forward.length_squared() < 0.0001:
		slope_forward = heading
	else:
		slope_forward = slope_forward.normalized()
	var forward_speed := velocity.dot(slope_forward)
	var lateral := velocity - slope_forward * forward_speed
	if _shove.length_squared() > 0.0001:
		forward_speed += _shove.dot(slope_forward)
		lateral += _shove - slope_forward * _shove.dot(slope_forward)
		_shove = Vector3.ZERO
	lateral = lateral.slide(up)
	var grip := stats.grip
	if _loose > 0.0 and not controlled:
		grip = minf(grip, 1.4)
	var grade := slope_forward.y if grounded else 0.0
	var speed_scale := clampf(1.0 - grade * 1.55, 0.28, 1.22)
	if brake_input > 0.0:
		if forward_speed > 0.35:
			forward_speed = move_toward(forward_speed, 0.0, stats.brake * brake_input * delta)
		else:
			forward_speed = move_toward(forward_speed, -stats.max_reverse * speed_scale, stats.reverse_acceleration * brake_input * delta)
	elif throttle > 0.0:
		var target := stats.max_speed * speed_scale
		var rate := stats.acceleration * throttle
		if forward_speed > target:
			rate = maxf(rate, stats.coast + 28.0 * maxf(grade, 0.0))
		forward_speed = move_toward(forward_speed, target, rate * delta)
	else:
		forward_speed = move_toward(forward_speed, 0.0, stats.coast * delta)
		if grounded:
			forward_speed += Vector3(0, -28, 0).dot(slope_forward) * delta
	forward_speed = clampf(forward_speed, -stats.max_reverse * 1.25, stats.max_speed * 1.3)
	lateral *= exp(-grip * delta)
	var speed_now := Vector2(forward_speed, lateral.length()).length()
	var ratio := clampf(speed_now / maxf(stats.max_speed, 0.1), 0.0, 1.0)
	var turn := lerpf(stats.turn_rate_low, stats.turn_rate_high, ratio)
	var steer_scale := clampf(absf(forward_speed) / 3.0, 0.15, 1.0)
	var steer_sign := -1.0 if forward_speed < -0.8 else 1.0
	var steer_delta := -steer_input * turn * steer_scale * steer_sign * delta
	_align_chassis(steer_delta, up)
	var forward := -global_basis.z
	var carried := forward * forward_speed + lateral
	forward_speed = carried.dot(forward)
	lateral = carried - forward * forward_speed
	var pre := Vector3(carried.x, 0.0, carried.z)
	var fall_speed := velocity.y - 28.0 * delta
	velocity = forward * forward_speed + lateral
	if grounded:
		_stick_to_ground(up, ground["point"])
		velocity -= up * 1.6
	else:
		velocity.y = fall_speed
	move_and_slide()
	if grounded:
		var planted := _sample_ground()
		if bool(planted["hit"]):
			_stick_to_ground(planted["normal"], planted["point"])
	_resolve_impacts(pre)


func add_shove(push: Vector3) -> void:
	_shove += push


func _drive_by() -> void:
	if occupied_by == null:
		return
	var weapon := occupied_by.weapon
	weapon.accepting_input = false
	var aim := Aim.point(global_position.y + 1.0, get_viewport())
	var side := muzzle_right if (aim - global_position).dot(global_basis.x) > 0.0 else muzzle_left
	weapon.muzzle_override = side
	var weapon_data := weapon.current()
	if weapon_data == null:
		return
	var shooting := Input.is_action_pressed("fire") if weapon_data.automatic else Input.is_action_just_pressed("fire")
	if shooting:
		weapon.try_fire()
	if Input.is_action_just_pressed("reload"):
		weapon._start_reload()
	if Input.is_action_just_pressed("weapon_next"):
		weapon.cycle()


func _drive_lane(delta: float) -> void:
	var lane := graph.get_lane(lane_id)
	if lane == null:
		return
	if _loose > 0.0:
		drive(delta, 0.0, 0.15, 0.0)
		return
	var where: Dictionary = lane.project(global_position)
	if float(where["lateral"]) > 4.8:
		_return_to_street(delta)
		return
	var along := float(where["along"])
	if absf(along - progress) < 14.0:
		progress = lerpf(progress, along, clampf(delta * 8.0, 0.0, 1.0))
	else:
		progress += maxf(Vector3(velocity.x, 0.0, velocity.z).dot(lane.tangent(progress)), 0.0) * delta
	var target := _lane_target(lane)
	var to := target - global_position
	to.y = 0.0
	var steer := 0.0
	var align := 1.0
	if to.length() > 0.25:
		var desired := to.normalized()
		var angle := _forward().signed_angle_to(desired, Vector3.UP)
		steer = clampf(angle / 0.4, -1.0, 1.0)
		align = clampf(lane.tangent(progress).dot(desired), -1.0, 1.0)
	var cap := lerpf(stats.max_speed * 0.34, stats.max_speed, clampf((align + 0.15) / 1.05, 0.0, 1.0))
	var gap := _gap_ahead()
	var throttle := 0.72
	var brake_input := 0.0
	if horizontal_speed() > cap:
		throttle = 0.0
		brake_input = clampf((horizontal_speed() - cap) / 3.5, 0.15, 1.0)
	if gap < 9.0:
		throttle = 0.0
		brake_input = clampf((9.0 - gap) / 6.0, 0.35, 1.0)
	if _exit_blocked(lane):
		throttle = 0.0
		brake_input = 1.0
	if _mind != null:
		if _mind.plan == &"dead":
			throttle = 0.0
			brake_input = 1.0
			stuck_time = 0.0
		elif _mind.plan == &"alert" or _mind.plan == &"investigate":
			throttle = 0.0
			brake_input = maxf(brake_input, 0.75)
		elif _mind.plan == &"flee" and mode == Mode.LANE:
			throttle = minf(throttle, 0.28)
	drive(delta, throttle, brake_input, steer)
	if _loose > 0.0:
		return
	_hold_lane(lane, delta)
	if horizontal_speed() < 0.35:
		stuck_time += delta
	else:
		stuck_time = 0.0
	if reserved_key >= 0 and progress > 8.0:
		graph.release(reserved_key, self)
		reserved_key = -1
	var remain := lane.length() - progress
	if remain <= 0.8 or (stuck_time > 4.5 and remain < 8.0):
		_advance_lane(lane)
	elif stuck_time > 9.0 and mode == Mode.LANE:
		_recycle()


func _drive_pursuit(delta: float) -> void:
	var quarry := Game.player
	if quarry == null or graph == null or graph.lanes.is_empty():
		drive(delta, 0.0, 0.2, 0.0)
		return
	if lane_id < 0 or graph.get_lane(lane_id) == null:
		var near := _nearest_lane(global_position)
		lane_id = int(near["id"])
		progress = float(near["along"])
		_plan_route()
	_replan -= delta
	if _replan <= 0.0:
		_replan = 1.25
		_plan_route()
	if _loose <= 0.0:
		_drive_lane(delta)
	else:
		drive(delta, 0.0, 0.15, 0.0)
	_catch_player(quarry)


func _catch_player(quarry: Node3D) -> void:
	if Game.controlled != Game.player:
		return
	if _mind != null and _mind.plan != &"pursue" and _mind.plan != &"combat":
		return
	if global_position.distance_to(quarry.global_position) < 2.5 and horizontal_speed() < 4.0:
		Game.notify_player_down()


func _focus_point() -> Vector3:
	var player := Game.player
	if _mind != null and _mind.plan == &"flee" and player != null:
		var away := global_position - player.global_position
		away.y = 0.0
		if away.length_squared() < 0.25:
			away = -global_basis.z
		return global_position + away.normalized() * 36.0
	if _mind != null and _mind.plan == &"investigate" and _mind.has_stimulus:
		return _mind.stimulus_at
	if player != null:
		return player.global_position
	return global_position


func _ensure_mind(next_role: int):
	if _mind != null and is_instance_valid(_mind):
		_mind.role = next_role
		return _mind
	_mind = (load("res://scripts/ai/mind/agent_mind.gd") as Script).new()
	_mind.name = "Mind"
	_mind.role = next_role
	add_child(_mind)
	return _mind


func _lane_target(lane: RoadLane) -> Vector3:
	var point := lane.sample(minf(progress + 5.0, lane.length()))
	if lane.length() - progress > 10.0:
		return point
	var nxt := _upcoming_lane()
	if nxt == null:
		return point
	var blend := clampf(1.0 - (lane.length() - progress) / 10.0, 0.0, 1.0)
	var join := nxt.sample(minf(5.0, maxf(nxt.length() * 0.35, 0.5)))
	return point.lerp(join, blend)


func _upcoming_lane() -> RoadLane:
	if graph == null:
		return null
	if route_cursor + 1 >= route.size():
		_extend_route(4)
	if route_cursor + 1 >= route.size():
		return null
	return graph.get_lane(route[route_cursor + 1])


func _hold_lane(lane: RoadLane, delta: float) -> void:
	var turning := lane.length() - progress < 9.0 and _upcoming_lane() != null
	var tangent := lane.tangent(progress)
	var anchor := lane.sample(progress)
	if turning:
		var desired := _lane_target(lane) - global_position
		desired.y = 0.0
		if desired.length() > 0.2:
			tangent = desired.normalized()
		anchor = _lane_target(lane)
	var offset := global_position - anchor
	offset.y = 0.0
	var lateral := offset - tangent * offset.dot(tangent)
	var limit := lane.margin
	if turning:
		limit = maxf(lane.margin, minf(lane.width * 0.45, 4.5))
	if lateral.length() > 0.2:
		var rate := 10.0 if lateral.length() > limit else 4.5
		var step := minf(lateral.length() - 0.12, rate * delta)
		if step > 0.0:
			global_position -= lateral.normalized() * step
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var along_speed := maxf(flat.dot(tangent), 0.0)
	velocity.x = tangent.x * along_speed
	velocity.z = tangent.z * along_speed
	var yaw := _forward().signed_angle_to(tangent, Vector3.UP)
	if absf(yaw) > 0.04:
		_align_chassis(clampf(yaw, -1.6, 1.6) * clampf(delta * 5.0, 0.0, 1.0), global_basis.y)


func _return_to_street(delta: float) -> void:
	var near := _nearest_lane(global_position)
	if int(near["id"]) < 0:
		drive(delta, 0.0, 0.4, 0.0)
		return
	if float(near["lateral"]) <= 2.4:
		lane_id = int(near["id"])
		progress = float(near["along"])
		stuck_time = 0.0
		_plan_route()
		return
	var lane := graph.get_lane(int(near["id"]))
	var point: Vector3 = lane.sample(float(near["along"]))
	var to := point - global_position
	to.y = 0.0
	var steer := 0.0
	if to.length() > 0.3:
		steer = clampf(_forward().signed_angle_to(to.normalized(), Vector3.UP) / 0.45, -1.0, 1.0)
	drive(delta, 0.4, 0.0, steer)


func _nearest_lane(from: Vector3) -> Dictionary:
	var best_id := -1
	var best_along := 0.0
	var best_lateral := 1.0e9
	if graph == null:
		return {"id": best_id, "along": best_along, "lateral": best_lateral}
	for lane in graph.lanes:
		var hit: Dictionary = lane.project(from)
		var lateral := float(hit["lateral"])
		if lateral < best_lateral:
			best_lateral = lateral
			best_id = lane.id
			best_along = float(hit["along"])
	return {"id": best_id, "along": best_along, "lateral": best_lateral}


func _plan_route() -> void:
	if reserved_key >= 0 and graph != null:
		graph.release(reserved_key, self)
		reserved_key = -1
	route.clear()
	route_cursor = 0
	if lane_id < 0:
		return
	route.append(lane_id)
	_extend_route(8)


func _extend_route(steps: int) -> void:
	if graph == null or route.is_empty():
		return
	var current := route[route.size() - 1]
	for _step in steps:
		var lane := graph.get_lane(current)
		if lane == null:
			return
		var nxt := _choose_turn(lane)
		if nxt < 0:
			return
		route.append(nxt)
		current = nxt


func _choose_turn(lane: RoadLane) -> int:
	if mode == Mode.PURSUIT:
		return _choose_chase(lane)
	if lane.next_ids.is_empty() or lane.points.size() < 2:
		return -1
	var incoming := lane.points[lane.points.size() - 1] - lane.points[lane.points.size() - 2]
	incoming.y = 0.0
	if incoming.length() < 0.01:
		return lane.next_ids[randi() % lane.next_ids.size()]
	incoming = incoming.normalized()
	var straight: Array[int] = []
	var turns: Array[int] = []
	for id in lane.next_ids:
		var other := graph.get_lane(id)
		if other == null or other.points.size() < 2:
			continue
		var outgoing := other.points[1] - other.points[0]
		outgoing.y = 0.0
		if outgoing.length() < 0.01:
			continue
		var align := incoming.dot(outgoing.normalized())
		if align > 0.55:
			straight.append(id)
		elif align > -0.2:
			turns.append(id)
	if not turns.is_empty() and (straight.is_empty() or randf() < 0.42):
		return turns[randi() % turns.size()]
	if not straight.is_empty():
		return straight[randi() % straight.size()]
	return lane.next_ids[randi() % lane.next_ids.size()]


func _choose_chase(lane: RoadLane) -> int:
	if lane.next_ids.is_empty():
		return -1
	var focus := _focus_point()
	var quarry_flat := Vector2(focus.x, focus.z)
	var best := -1
	var best_distance := 1.0e9
	for id in lane.next_ids:
		var other := graph.get_lane(id)
		if other == null:
			continue
		var ahead := other.sample(minf(16.0, other.length() * 0.5))
		var distance := Vector2(ahead.x, ahead.z).distance_to(quarry_flat)
		if distance < best_distance:
			best_distance = distance
			best = id
	return best


func _advance_lane(lane: RoadLane) -> void:
	if route_cursor + 1 >= route.size():
		_extend_route(8)
	if route_cursor + 1 < route.size():
		var next_id := route[route_cursor + 1]
		if graph.try_reserve(next_id, self):
			if reserved_key >= 0:
				graph.release(reserved_key, self)
			reserved_key = next_id
			lane_id = next_id
			route_cursor += 1
			progress = 0.0
			stuck_time = 0.0
			return
		progress = maxf(0.0, lane.length() - 1.2)
		stuck_time = 0.0
		return
	if lane.next_ids.is_empty():
		if mode == Mode.PURSUIT:
			progress = maxf(0.0, lane.length() - 1.2)
			stuck_time = 0.0
			return
		var back := _opposing_lane(lane)
		if back >= 0:
			if reserved_key >= 0:
				graph.release(reserved_key, self)
				reserved_key = -1
			lane_id = back
			progress = 0.0
			stuck_time = 0.0
			_plan_route()
			return
		_recycle()
		return
	progress = maxf(0.0, lane.length() - 1.2)
	stuck_time = 0.0


func _exit_blocked(lane: RoadLane) -> bool:
	if lane.length() - progress > 6.0 or reserved_key >= 0:
		return false
	for next_id in lane.next_ids:
		var owner: Object = graph.slot_owner(next_id)
		if owner == null or owner == self:
			return false
	return not lane.next_ids.is_empty()


func _gap_ahead() -> float:
	var best := 999.0
	for node in get_tree().get_nodes_in_group("vehicle"):
		if node == self or not (node is ArcadeVehicle):
			continue
		var other := node as ArcadeVehicle
		if other.lane_id != lane_id:
			continue
		var delta := other.progress - progress
		if delta > 0.4 and delta < best:
			best = delta
	return best


func _opposing_lane(lane: RoadLane) -> int:
	if lane.points.size() < 2:
		return -1
	var incoming := lane.points[lane.points.size() - 1] - lane.points[lane.points.size() - 2]
	incoming.y = 0.0
	if incoming.length() < 0.01:
		return -1
	incoming = incoming.normalized()
	var best := -1
	var best_align := -0.72
	for other in graph.lanes:
		if other == null or other.id == lane.id or other.points.size() < 2:
			continue
		if lane.anchor_end.distance_to(other.anchor_start) > 7.0:
			continue
		var outgoing := other.points[1] - other.points[0]
		outgoing.y = 0.0
		if outgoing.length() < 0.01:
			continue
		var align := incoming.dot(outgoing.normalized())
		if align < best_align:
			best_align = align
			best = other.id
	return best


func _recycle() -> void:
	if reserved_key >= 0 and graph != null:
		graph.release(reserved_key, self)
		reserved_key = -1
	queue_free()


func _resolve_impacts(pre: Vector3) -> void:
	for i in get_slide_collision_count():
		var collision := get_slide_collision(i)
		var normal := collision.get_normal()
		if normal.y > 0.55:
			continue
		normal.y = 0.0
		if normal.length() < 0.01:
			continue
		normal = normal.normalized()
		var into := pre.dot(-normal)
		if into < stats.impact_threshold:
			continue
		var bounced := pre.bounce(normal) * stats.bounce
		if mode == Mode.LANE or mode == Mode.PURSUIT:
			_loose = 2.8
			bounced = pre.bounce(normal) * maxf(stats.bounce, 0.55)
		velocity.x = bounced.x
		velocity.z = bounced.z
		var amount := (into - stats.impact_threshold) * stats.impact_scale
		damageable.apply_damage(amount * 0.45, collision.get_collider())
		var other := collision.get_collider()
		if other is Node and (other as Node).has_node("Damageable"):
			var impulse := normal * into * 0.35
			impulse.y = minf(into * 0.15, 4.0)
			(other as Node).get_node("Damageable").apply_damage(amount, self, impulse)
		EventBus.impact.emit(collision.get_position())
		return


func _sample_ground() -> Dictionary:
	var point := Vector3.ZERO
	var normal := Vector3.ZERO
	var hits := 0
	for ray in _rays:
		ray.force_raycast_update()
		if not ray.is_colliding():
			continue
		point += ray.get_collision_point()
		normal += ray.get_collision_normal()
		hits += 1
	if hits < 2 or normal.length_squared() < 0.01:
		return {"hit": false, "normal": Vector3.UP, "point": global_position}
	normal = normal.normalized()
	if normal.y < 0.35:
		normal = Vector3.UP
	return {"hit": true, "normal": normal, "point": point / float(hits)}


func _align_chassis(yaw_delta: float, up: Vector3) -> void:
	var flat := Basis(Vector3.UP, _flat_yaw() + yaw_delta)
	var heading := -flat.z
	var forward := heading.slide(up)
	if forward.length_squared() < 0.0001:
		forward = heading
	else:
		forward = forward.normalized()
	var y_axis := up.normalized()
	var z_axis := -forward
	var x_axis := y_axis.cross(z_axis).normalized()
	if x_axis.length_squared() < 0.01:
		return
	z_axis = x_axis.cross(y_axis).normalized()
	global_basis = Basis(x_axis, y_axis, z_axis)


func _stick_to_ground(normal: Vector3, surface: Vector3) -> void:
	var clearance := 0.12
	var target: Vector3 = surface + normal * clearance
	var correction := (target - global_position).dot(normal)
	if absf(correction) > 1.4:
		return
	global_position += normal * correction


func _align_visual(delta: float) -> void:
	if visual == null:
		return
	var blend := clampf(delta * 8.0, 0.0, 1.0)
	visual.rotation.x = lerp_angle(visual.rotation.x, 0.0, blend)
	visual.rotation.z = lerp_angle(visual.rotation.z, 0.0, blend)


func _flat_yaw() -> float:
	var flat := _forward()
	return atan2(-flat.x, -flat.z)


func _forward() -> Vector3:
	var forward := -global_basis.z
	forward.y = 0.0
	if forward.length_squared() < 0.0001:
		return Vector3(0, 0, -1)
	return forward.normalized()


func paint(color: Color) -> void:
	var mesh_node := $Visual/Body as MeshInstance3D
	if mesh_node == null or mesh_node.mesh == null:
		return
	var source := mesh_node.mesh.surface_get_material(0)
	if source == null:
		return
	var material := source.duplicate()
	if material is StandardMaterial3D:
		(material as StandardMaterial3D).albedo_color = color
	elif material is ShaderMaterial:
		(material as ShaderMaterial).set_shader_parameter("tint", color)
	mesh_node.set_surface_override_material(0, material)


func apply_model(id: String) -> void:
	model = id
	var mesh_node := $Visual/Body as MeshInstance3D
	var previous := visual.get_node_or_null("Model")
	if previous != null:
		previous.free()
	_wheels.clear()
	var packed := load("res://assets/models/kenney/vehicles/%s.glb" % id) as PackedScene
	if packed == null:
		if mesh_node != null:
			mesh_node.visible = true
			mesh_node.mesh = VehicleVisual.build("sedan")
		return
	var model_node := packed.instantiate()
	model_node.name = "Model"
	model_node.rotation.y = PI
	visual.add_child(model_node)
	if mesh_node != null:
		mesh_node.visible = false
	_adopt_model(model_node)


func _adopt_model(model_node: Node3D) -> void:
	var box := AABB()
	var started := false
	for node in model_node.find_children("*", "MeshInstance3D", true, false):
		var mesh_node := node as MeshInstance3D
		if mesh_node.mesh == null:
			continue
		var placed := mesh_node.global_transform * mesh_node.mesh.get_aabb()
		var local := visual.global_transform.affine_inverse() * placed
		if not started:
			box = local
			started = true
		else:
			box = box.merge(local)
		if String(mesh_node.name).find("wheel") >= 0:
			_wheels.append(mesh_node)
	if not started:
		return
	var collision := get_node_or_null("CollisionShape3D") as CollisionShape3D
	if collision != null:
		var shape := BoxShape3D.new()
		shape.size = box.size
		collision.shape = shape
		collision.position = box.position + box.size * 0.5
	for wheel in _wheels:
		var at := visual.global_transform.affine_inverse() * wheel.global_position
		var ray_name := "Ray"
		ray_name += "F" if at.z < 0.0 else "B"
		ray_name += "L" if at.x < 0.0 else "R"
		var ray := get_node_or_null(ray_name) as RayCast3D
		if ray != null:
			ray.position = Vector3(at.x, at.y + 0.45, at.z)


func _spin_wheels(delta: float) -> void:
	if _wheels.is_empty():
		return
	var travel := velocity.dot(-global_basis.z) * delta
	var spin := travel / 0.32
	for wheel in _wheels:
		if is_instance_valid(wheel):
			wheel.rotate_x(-spin)


func _dress() -> void:
	var mesh_node := $Visual/Body as MeshInstance3D
	if mesh_node.mesh == null:
		apply_model(model if model != "" else "sedan")
		if parked:
			paint(Color(0.12, 0.34, 0.72))


func _on_died() -> void:
	if occupied_by != null or is_in_group("player_vehicle"):
		controlled = false
		velocity = Vector3.ZERO
		Game.notify_player_down()
		return
	if reserved_key >= 0 and graph != null:
		graph.release(reserved_key, self)
	queue_free()


func _exit_tree() -> void:
	if reserved_key >= 0 and graph != null:
		graph.release(reserved_key, self)
