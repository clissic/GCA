class_name HeatController
extends Node

var heat := 0.0
var level := 0
## Se sigue asignando para quien lo leía. El enfriamiento ya no lo usa:
## el calor solo baja si nadie te ve y saliste del radio de búsqueda.
var grace := 0.0
var jugador_visto := false

var _ultimo := Vector3.INF
var _patrullas: Array[ArcadeVehicle] = []
var _oficial: Node = null
var _cortes: Array[ArcadeVehicle] = []
var _respawn := 0.0
var _corte_resta := 0.0
var _corte_espera := 0.0

const DECAY := 5.0
const RADIO_BUSQUEDA := 32.0
const LEJOS_ASFALTO := 10.0
const CORTE_SEG := 14.0
const CORTE_PAUSA := 20.0


func _ready() -> void:
	add_to_group("heat")
	EventBus.damaged.connect(_on_damaged)
	EventBus.weapon_fired.connect(_on_fired)
	EventBus.died.connect(_on_died)


func _process(delta: float) -> void:
	if grace > 0.0:
		grace -= delta
	_refrescar_vista()
	# El tiempo ya no alcanza: hay que perder de vista y salir del último punto.
	if _puede_enfriarse():
		heat = maxf(0.0, heat - DECAY * delta)
	heat = minf(heat, 100.0)
	var new_level := _level_for(heat)
	if new_level != level:
		level = new_level
		EventBus.heat_changed.emit(level)
	if level == 0:
		_soltar_todo()
		return
	_mantener_patrullas(delta)
	_mantener_oficial()
	if level >= 4:
		_mantener_corte(delta)
	else:
		_levantar_corte()


func calm() -> void:
	apply_heat(0.0)


func apply_heat(value: float) -> void:
	heat = clampf(value, 0.0, 100.0)
	grace = 2.2 if heat > 0.0 else 0.0
	if heat > 0.0:
		_anotar_lugar()
	var new_level := _level_for(heat)
	if new_level != level:
		level = new_level
		EventBus.heat_changed.emit(level)
	if level == 0:
		_soltar_todo()


func _level_for(value: float) -> int:
	if value <= 0.0:
		return 0
	return clampi(int((value - 0.01) / 25.0) + 1, 1, 4)


func _puede_enfriarse() -> bool:
	if jugador_visto:
		return false
	if _ultimo == Vector3.INF or Game.player == null or not is_instance_valid(Game.player):
		return true
	return _horizontal(Game.player.global_position, _ultimo) > RADIO_BUSQUEDA


func _refrescar_vista() -> void:
	jugador_visto = false
	if Game.player == null or not is_instance_valid(Game.player):
		return
	for node in get_tree().get_nodes_in_group("agent_mind"):
		if node == null or not is_instance_valid(node):
			continue
		if int(node.get("role")) != 1:
			continue
		if node.has_method("ve_al_jugador") and node.call("ve_al_jugador") == true:
			jugador_visto = true
			_ultimo = Game.player.global_position
			return


func _anotar_lugar() -> void:
	if Game.player != null and is_instance_valid(Game.player):
		_ultimo = Game.player.global_position


func _quiere_autos() -> int:
	if level <= 0:
		return 0
	if level == 1:
		return 1
	return 2


func _mantener_patrullas(delta: float) -> void:
	_podar_autos(_patrullas)
	var quiere := _quiere_autos()
	while _patrullas.size() > quiere:
		var lejos := _el_mas_lejano(_patrullas)
		_patrullas.erase(lejos)
		if lejos != null and is_instance_valid(lejos):
			lejos.queue_free()
	if _patrullas.size() >= quiere:
		return
	_respawn -= delta
	if _respawn > 0.0:
		return
	if _spawn_pursuer():
		_respawn = 0.45
	else:
		_respawn = 2.0


func _mantener_oficial() -> void:
	if _oficial != null and not is_instance_valid(_oficial):
		_oficial = null
	if _oficial != null:
		return
	if not _hace_falta_oficial():
		return
	for car in _patrullas:
		if car == null or not is_instance_valid(car) or not car.has_method("bajar_oficial"):
			continue
		var ped = car.call("bajar_oficial")
		if ped != null:
			_oficial = ped
			return


func _hace_falta_oficial() -> bool:
	if level >= 3:
		return true
	if Game.player == null or not is_instance_valid(Game.player):
		return false
	if Game.player.get("seated") == true:
		return false
	return _distancia_al_asfalto() > LEJOS_ASFALTO


func _distancia_al_asfalto() -> float:
	if Game.player == null:
		return 0.0
	var graph = _grafo()
	if graph == null or graph.lanes.is_empty():
		return 0.0
	var punto: Vector3 = graph.nearest_point(Game.player.global_position, 0.0)
	return _horizontal(punto, Game.player.global_position)


func _mantener_corte(delta: float) -> void:
	_podar_autos(_cortes)
	if not _cortes.is_empty():
		_corte_resta -= delta
		if _corte_resta <= 0.0:
			_levantar_corte()
			_corte_espera = CORTE_PAUSA
		return
	if _corte_espera > 0.0:
		_corte_espera -= delta
		return
	if _armar_corte():
		_corte_resta = CORTE_SEG


func _soltar_todo() -> void:
	for car in _patrullas:
		if car != null and is_instance_valid(car):
			car.queue_free()
	_patrullas.clear()
	_levantar_corte()
	if _oficial != null and is_instance_valid(_oficial):
		_oficial.queue_free()
	_oficial = null
	_respawn = 0.0
	_corte_espera = 0.0
	jugador_visto = false


func _levantar_corte() -> void:
	for car in _cortes:
		if car != null and is_instance_valid(car):
			car.queue_free()
	_cortes.clear()
	_corte_resta = 0.0


func _on_damaged(target: Node, _amount: float, source: Node) -> void:
	if not _player_caused(source) or target == null:
		return
	grace = 2.2
	if target.is_in_group("pedestrian"):
		heat += 16.0
	elif target.is_in_group("vehicle") and not target.is_in_group("player_vehicle"):
		heat += 8.0
	heat = minf(heat, 100.0)
	_anotar_lugar()


func _on_fired(_origin: Vector3, by: Node) -> void:
	if _player_caused(by):
		heat += 1.4
		heat = minf(heat, 100.0)
		grace = 2.2
		_anotar_lugar()


func _on_died(target: Node, _source: Node) -> void:
	var era_patrulla := false
	if target is ArcadeVehicle:
		var auto := target as ArcadeVehicle
		if _patrullas.has(auto):
			_patrullas.erase(auto)
			era_patrulla = true
		if _cortes.has(auto):
			_cortes.erase(auto)
	if target == _oficial:
		_oficial = null
	if era_patrulla and level > 0 and _patrullas.size() < _quiere_autos():
		_respawn = 5.0


func _spawn_pursuer() -> bool:
	if Game.player == null or not is_instance_valid(Game.player):
		return false
	var graph = _grafo()
	var extra := 0.0 if _patrullas.is_empty() else 8.0
	var point := _punto_lejos(graph, Game.player.global_position, extra)
	if _horizontal(point, Game.player.global_position) < 40.0:
		return false
	var spawned := (load("res://scenes/vehicles/arcade_vehicle.tscn") as PackedScene).instantiate()
	if not (spawned is ArcadeVehicle):
		if spawned is Node:
			(spawned as Node).free()
		push_error("No se pudo instanciar el vehículo de persecución.")
		return false
	var car := spawned as ArcadeVehicle
	var parent := get_parent()
	if parent == null:
		car.free()
		return false
	parent.add_child(car)
	car.global_position = point + Vector3(0, 0.45, 0)
	var flat := Game.player.global_position - car.global_position
	flat.y = 0.0
	if flat.length() > 0.2:
		car.look_at(car.global_position + flat, Vector3.UP)
	if graph == null:
		graph = RoadGraph.new()
	car.set_pursuit(graph)
	_patrullas.append(car)
	return true


func _armar_corte() -> bool:
	if Game.player == null or not is_instance_valid(Game.player):
		return false
	var graph = _grafo()
	if graph == null or graph.lanes.is_empty():
		return false
	var origen := Game.player.global_position
	var elegido: RoadLane = null
	var mejor := 1.0e9
	for lane in graph.lanes:
		if lane.points.is_empty():
			continue
		if graph.slot_owner(lane.id) != null:
			continue
		var punto: Vector3 = lane.points[int(lane.points.size() / 2)]
		var distancia := _horizontal(punto, origen)
		if distancia < 40.0 or distancia > 95.0:
			continue
		if distancia < mejor:
			mejor = distancia
			elegido = lane
	if elegido == null:
		return false
	var puesto: Vector3 = elegido.points[int(elegido.points.size() / 2)]
	var spawned := (load("res://scenes/vehicles/arcade_vehicle.tscn") as PackedScene).instantiate()
	if not (spawned is ArcadeVehicle):
		if spawned is Node:
			(spawned as Node).free()
		return false
	var car := spawned as ArcadeVehicle
	var parent := get_parent()
	if parent == null:
		car.free()
		return false
	parent.add_child(car)
	car.global_position = puesto + Vector3(0, 0.45, 0)
	var rumbo := elegido.tangent(elegido.length() * 0.5)
	if rumbo.length_squared() > 0.01:
		car.look_at(car.global_position + rumbo, Vector3.UP)
	if not car.poner_corte(graph, elegido.id):
		car.queue_free()
		return false
	_cortes.append(car)
	return true


func _punto_lejos(graph: RoadGraph, origen: Vector3, extra: float) -> Vector3:
	var base := origen + Vector3(0.0, 0.0, 42.0)
	if graph != null and not graph.lanes.is_empty():
		var hallado: Vector3 = graph.nearest_point(origen, 40.0)
		if _horizontal(hallado, origen) >= 40.0:
			base = hallado
	var flat := base - origen
	flat.y = 0.0
	if flat.length() < 0.1:
		flat = Vector3(0.0, 0.0, 1.0)
	var dir := flat.normalized()
	var lado := Vector3(-dir.z, 0.0, dir.x)
	var puesto := origen + dir * maxf(flat.length(), 42.0) + lado * extra
	if _horizontal(puesto, origen) < 40.0:
		var empuje := puesto - origen
		empuje.y = 0.0
		if empuje.length() < 0.1:
			empuje = Vector3(0.0, 0.0, 1.0)
		puesto = origen + empuje.normalized() * 42.0
	puesto.y = origen.y
	return puesto


func _grafo() -> RoadGraph:
	var host := get_tree().get_first_node_in_group("road_graph_host")
	if host != null and "graph" in host and host.graph is RoadGraph:
		return host.graph
	return null


func _podar_autos(lista: Array[ArcadeVehicle]) -> void:
	var i := lista.size() - 1
	while i >= 0:
		var item := lista[i]
		if item == null or not is_instance_valid(item):
			lista.remove_at(i)
		i -= 1


func _el_mas_lejano(lista: Array[ArcadeVehicle]) -> ArcadeVehicle:
	var lejos: ArcadeVehicle = lista[0]
	var origen := Vector3.ZERO
	if Game.player != null and is_instance_valid(Game.player):
		origen = Game.player.global_position
	var mejor := -1.0
	for car in lista:
		var distancia := car.global_position.distance_squared_to(origen)
		if distancia > mejor:
			mejor = distancia
			lejos = car
	return lejos


func _horizontal(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z))


func _player_caused(source: Node) -> bool:
	if source == null:
		return false
	if source.is_in_group("player") or source.is_in_group("player_vehicle"):
		return true
	var parent_node := source.get_parent()
	return parent_node != null and parent_node.is_in_group("player_vehicle")
