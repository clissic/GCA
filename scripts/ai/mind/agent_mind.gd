class_name AgentMind
extends Node

enum Role { CIVILIAN, POLICE, DRIVER }

const HEAR_SHOT := 16.0
const HEAR_IMPACT := 14.0
const SIGHT_RANGE := 26.0
const NEIGHBOR_RANGE := 11.0

var role := Role.CIVILIAN
var body: Node3D
var plan := &"wander"
var stimulus_at := Vector3.ZERO
var stimulus_age := 99.0
var has_stimulus := false
var seen_player := false
var neighbor_upset := false
var aimed := false
var blocked := false
var health_ratio := 1.0

var _hsm: LimboHSM
var _acting: LimboHSM
var _states: Dictionary = {}
var _choice: StringName = &"flee"
var _sense := 0.0


func _ready() -> void:
	body = get_parent() as Node3D
	add_to_group("agent_mind")
	_bind_body()
	_build()


func wants(kind: StringName) -> bool:
	match kind:
		&"hurt":
			return health_ratio < 0.35 and (has_stimulus or role == Role.POLICE)
		&"combat":
			return role == Role.POLICE and seen_player and _player_distance() < 12.0
		&"pursue":
			return role == Role.POLICE and Game.player != null
		&"panic":
			return role != Role.POLICE and (neighbor_upset or aimed or _stimulus_close(9.0))
		&"look":
			return role == Role.CIVILIAN and has_stimulus
		_:
			return false


func choose(plan_name: StringName) -> void:
	_choice = plan_name
	var next: LimboState = _states.get(plan_name)
	if _acting != null and next != null:
		_acting.initial_state = next


func chosen_state() -> LimboState:
	return _states.get(_choice) as LimboState


func note(at: Vector3) -> void:
	stimulus_at = at
	stimulus_age = 0.0
	has_stimulus = true
	if plan == &"dead" or _hsm == null:
		return
	if plan == &"flee" or plan == &"pursue" or plan == &"combat" or plan == &"investigate":
		return
	_hsm.dispatch(&"stimulus")


func _bind_body() -> void:
	if not EventBus.weapon_fired.is_connected(_on_shot):
		EventBus.weapon_fired.connect(_on_shot)
	if not EventBus.impact.is_connected(_on_impact):
		EventBus.impact.connect(_on_impact)
	if not EventBus.damaged.is_connected(_on_damaged):
		EventBus.damaged.connect(_on_damaged)
	if body == null:
		return
	var damageable := body.get_node_or_null("Damageable") as Damageable
	if damageable != null:
		health_ratio = damageable.health / maxf(damageable.max_health, 0.01)
		if not damageable.health_changed.is_connected(_on_health):
			damageable.health_changed.connect(_on_health)
		if not damageable.died.is_connected(_on_died):
			damageable.died.connect(_on_died)


func _physics_process(delta: float) -> void:
	if has_stimulus:
		stimulus_age += delta
	_sense -= delta
	if _sense > 0.0 or plan == &"dead" or body == null:
		return
	_sense = 0.28
	_sense_player()
	_sense_neighbors()


func _build() -> void:
	_hsm = LimboHSM.new()
	_hsm.name = "Agente"
	_hsm.update_mode = 1
	add_child(_hsm)
	var dead := _state("state_dead.gd", "Muerto")
	var alive := LimboHSM.new()
	alive.name = "Vivo"
	alive.update_mode = 1
	_hsm.add_child(dead)
	_hsm.add_child(alive)
	var unaware := _state("state_unaware.gd", "Ajeno")
	var alert := _state("state_alert.gd", "Alerta")
	var decide := _decision()
	_acting = load("res://scripts/ai/mind/state_acting.gd").new() as LimboHSM
	_acting.name = "Actuando"
	_acting.update_mode = 1
	alive.add_child(unaware)
	alive.add_child(alert)
	alive.add_child(decide)
	alive.add_child(_acting)
	var flee := _state("state_flee.gd", "Huir")
	var investigate := _state("state_investigate.gd", "Investigar")
	var pursue := _state("state_pursue.gd", "Perseguir")
	var combat := _state("state_combat.gd", "Combatir")
	_acting.add_child(flee)
	_acting.add_child(investigate)
	_acting.add_child(pursue)
	_acting.add_child(combat)
	_states[&"flee"] = flee
	_states[&"investigate"] = investigate
	_states[&"pursue"] = pursue
	_states[&"combat"] = combat
	_acting.initial_state = flee
	var police := Callable(self, "_is_police")
	pursue.set_guard(police)
	combat.set_guard(police)
	_hsm.add_transition(_hsm.ANYSTATE, dead, &"died")
	alive.add_transition(unaware, alert, &"stimulus")
	alive.add_transition(alert, decide, &"decide")
	alive.add_transition(decide, _acting, &"engage")
	alive.add_transition(decide, unaware, &"calm")
	alive.add_transition(_acting, unaware, &"calm")
	_acting.add_transition(pursue, flee, &"hurt")
	_acting.add_transition(combat, flee, &"hurt")
	_acting.add_transition(investigate, flee, &"to_flee")
	_acting.add_transition(flee, pursue, &"to_pursue")
	_acting.add_transition(combat, pursue, &"to_pursue")
	_acting.add_transition(pursue, combat, &"to_combat")
	alive.initial_state = unaware
	_hsm.initial_state = alive
	_hsm.initialize(self)
	_hsm.set_active(true)


func _is_police() -> bool:
	return role == Role.POLICE


func _decision() -> BTState:
	var selector := BTSelector.new()
	selector.add_child(_option(&"hurt", &"flee"))
	selector.add_child(_option(&"combat", &"combat"))
	selector.add_child(_option(&"pursue", &"pursue"))
	selector.add_child(_option(&"panic", &"flee"))
	selector.add_child(_option(&"look", &"investigate"))
	var tree := BehaviorTree.new()
	tree.root_task = selector
	var state := BTState.new()
	state.name = "Decidir"
	state.behavior_tree = tree
	state.success_event = &"engage"
	state.failure_event = &"calm"
	state.set_scene_root_hint(self)
	return state


func _option(kind: StringName, plan_name: StringName) -> BTSequence:
	var sequence := BTSequence.new()
	var wants := load("res://scripts/ai/mind/mind_wants.gd").new() as BTCondition
	wants.set("kind", kind)
	var choose := load("res://scripts/ai/mind/mind_choose.gd").new() as BTAction
	choose.set("plan_name", plan_name)
	sequence.add_child(wants)
	sequence.add_child(choose)
	return sequence


func _state(file_name: String, state_name: String) -> LimboState:
	var state: LimboState = load("res://scripts/ai/mind/%s" % file_name).new()
	state.name = state_name
	return state


func _on_shot(origin: Vector3, by: Node) -> void:
	if body == null or plan == &"dead" or by == body:
		return
	if body.global_position.distance_to(origin) > HEAR_SHOT:
		return
	note(origin)


func _on_impact(at: Vector3) -> void:
	if body == null or plan == &"dead":
		return
	if body.global_position.distance_to(at) > HEAR_IMPACT:
		return
	note(at)


func _on_damaged(target: Node, _amount: float, source: Node) -> void:
	if target != body or plan == &"dead":
		return
	var at := body.global_position
	if source is Node3D:
		at = (source as Node3D).global_position
	note(at)


func _on_health(current: float, maximum: float) -> void:
	health_ratio = current / maxf(maximum, 0.01)


func _on_died() -> void:
	plan = &"dead"
	if _hsm != null:
		_hsm.dispatch(&"died")


func _sense_player() -> void:
	seen_player = false
	aimed = false
	var player := Game.player
	if player == null or body == null:
		return
	var to := player.global_position - body.global_position
	to.y = 0.0
	var distance := to.length()
	if _en_cono(to, distance) and (distance < 6.0 or _clear_view(player)):
		seen_player = true
	var carried := player.get_node_or_null("WeaponController")
	if carried == null or carried.get("equipped") != true:
		return
	if role == Role.POLICE or distance > 12.0 or player.get("seated") == true:
		return
	var toward := body.global_position - player.global_position
	toward.y = 0.0
	if toward.length() < 0.2 or (-player.global_basis.z).angle_to(toward) < deg_to_rad(28.0):
		aimed = true
		note(player.global_position)


func _sense_neighbors() -> void:
	neighbor_upset = false
	if body == null:
		return
	for node in get_tree().get_nodes_in_group("agent_mind"):
		if node == self or not (node is AgentMind):
			continue
		var other := node as AgentMind
		if other.body == null or other.stimulus_age > 4.0:
			continue
		if other.plan != &"flee" and other.plan != &"alert" and other.plan != &"combat":
			continue
		if body.global_position.distance_to(other.body.global_position) > NEIGHBOR_RANGE:
			continue
		neighbor_upset = true
		var at := other.stimulus_at if other.has_stimulus else other.body.global_position
		note(at)
		return


func _stimulus_close(reach: float) -> bool:
	if not has_stimulus or body == null:
		return false
	return body.global_position.distance_to(stimulus_at) < reach


func _player_distance() -> float:
	if Game.player == null or body == null:
		return 999.0
	return body.global_position.distance_to(Game.player.global_position)


## El cono de Senses ya resuelto este ciclo (burbuja corta o alcance y ángulo,
## con rayo libre fuera de la burbuja). El calor lo lee y no lo vuelve a medir.
func ve_al_jugador() -> bool:
	return seen_player


func _en_cono(to: Vector3, distance: float) -> bool:
	if distance < 6.0:
		return true
	return distance < SIGHT_RANGE and _in_front(to)


func _in_front(to: Vector3) -> bool:
	if to.length_squared() < 0.04:
		return true
	return (-body.global_basis.z).angle_to(to) < deg_to_rad(70.0)


func _clear_view(player: Node3D) -> bool:
	var space := body.get_world_3d().direct_space_state
	if space == null:
		return true
	var origin := body.global_position + Vector3(0.0, 1.4, 0.0)
	var target := player.global_position + Vector3(0.0, 1.1, 0.0)
	var query := PhysicsRayQueryParameters3D.create(origin, target)
	query.collision_mask = Layers.WORLD | Layers.VEHICLE
	query.exclude = [body.get_rid()]
	var hit := space.intersect_ray(query)
	return hit.is_empty()
