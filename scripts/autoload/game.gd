extends Node

signal control_changed(node: Node)

const ESPERA_CAIDA := 1.2
const AUTO_LEJOS := 70.0
const SPAWN_RESPALDO := Vector3(597.0, 0.2, 19.0)
const PARTIDA_PATH := "user://partida.cfg"
const ESCENA_MUNDO := "res://scenes/world/montevideo.tscn"
const ESCENA_TITULO := "res://scenes/ui/title_screen.tscn"

var player: Node3D
var controlled: Node3D
var audit_report: PackedStringArray = PackedStringArray()
var _reloading := false
var _holder: Node3D
var _shot: AudioStream
var _impact: AudioStream
var _bench_frames := 0
var _mouse_antes := Input.MOUSE_MODE_VISIBLE
var _menu: CanvasLayer
var _cayendo := false
var _caida_id := 0
var _continuar_pendiente := false
var _auto_caida: Node3D
var _auto_destruido := false


func _enter_tree() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_shot = load("res://assets/audio/gunshot.wav")
	_impact = load("res://assets/audio/impact.wav")
	if not EventBus.weapon_fired.is_connected(_on_shot):
		EventBus.weapon_fired.connect(_on_shot)
	if not EventBus.impact.is_connected(_on_impact):
		EventBus.impact.connect(_on_impact)
	# El banco de FPS mide la ciudad. Si el arranque es el título, lo salteamos.
	if OS.get_cmdline_user_args().has("--bench"):
		call_deferred("_arrancar_banco")


func register_player(body: Node3D) -> void:
	player = body
	if controlled == null or not is_instance_valid(controlled):
		set_controlled(body)
	if _continuar_pendiente:
		try_continue.call_deferred()


func set_controlled(body: Node3D) -> void:
	controlled = body
	control_changed.emit(body)


func focus_position() -> Vector3:
	if controlled != null and is_instance_valid(controlled):
		return controlled.global_position
	if player != null and is_instance_valid(player):
		return player.global_position
	return Vector3.ZERO


func punto_de_spawn() -> Vector3:
	var city := get_tree().get_first_node_in_group("road_graph_host")
	if city != null and "spawn_pawn" in city:
		var spawn = city.spawn_pawn
		if spawn is Vector3:
			return spawn
	return SPAWN_RESPALDO


# Reiniciar a propósito: única vía que recarga la escena.
func reload_session() -> void:
	if _reloading:
		return
	_reloading = true
	_caida_id += 1
	_cayendo = false
	_continuar_pendiente = false
	_cerrar_pausa()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().reload_current_scene()
	await get_tree().process_frame
	_reloading = false


func notify_player_down() -> void:
	_marcar_auto_del_jugador()
	if _cayendo or _reloading:
		return
	_cayendo = true
	_caida_id += 1
	_cerrar_pausa()
	# Fuera del frame de física, para no reparentar al jugador en medio del golpe.
	_encolar_caida.call_deferred(_caida_id)


func try_continue() -> void:
	if not _continuar_pendiente:
		return
	_continuar_pendiente = false
	apply_save()


func has_save() -> bool:
	return FileAccess.file_exists(PARTIDA_PATH)


func start_new_game() -> void:
	_continuar_pendiente = false
	_caida_id += 1
	_cayendo = false
	_cerrar_pausa()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	player = null
	controlled = null
	get_tree().change_scene_to_file(ESCENA_MUNDO)


func start_continue() -> void:
	if not has_save():
		return
	_continuar_pendiente = true
	_caida_id += 1
	_cayendo = false
	_cerrar_pausa()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	player = null
	controlled = null
	get_tree().change_scene_to_file(ESCENA_MUNDO)


func exit_to_title() -> void:
	_continuar_pendiente = false
	_caida_id += 1
	_cayendo = false
	_cerrar_pausa()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	player = null
	controlled = null
	get_tree().change_scene_to_file(ESCENA_TITULO)


func quit_game() -> void:
	get_tree().quit()


func pause_game() -> void:
	if get_tree().paused or _cayendo or _reloading or not _puede_pausar():
		return
	_cerrar_mapa()
	_mouse_antes = Input.mouse_mode
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_asegurar_menu()
	if _menu.has_method("abrir"):
		_menu.call("abrir")
	else:
		_menu.visible = true


func resume() -> void:
	if not get_tree().paused:
		if _menu != null and is_instance_valid(_menu) and _menu.has_method("cerrar"):
			_menu.call("cerrar")
		return
	get_tree().paused = false
	if _menu != null and is_instance_valid(_menu) and _menu.has_method("cerrar"):
		_menu.call("cerrar")
	# Tercera y primera dejan el mouse capturado; cenital lo deja suelto.
	Input.mouse_mode = _mouse_antes


func save_slot() -> bool:
	var pawn := _jugador_vivo()
	if pawn == null:
		return false
	var vida := float(pawn.get_node("Damageable").get("health"))
	if vida <= 0.0 or _cayendo:
		return false
	var cfg := ConfigFile.new()
	cfg.set_value("partida", "version", 1)
	cfg.set_value("jugador", "posicion", pawn.global_position)
	cfg.set_value("jugador", "giro", pawn.global_rotation.y)
	cfg.set_value("jugador", "vida", vida)
	cfg.set_value("jugador", "calor", _calor_actual())
	var adentro := false
	if pawn.get("seated") == true:
		adentro = true
	cfg.set_value("jugador", "adentro", adentro)
	var weapon = pawn.get("weapon")
	if weapon != null:
		var enfundada := true
		if weapon.get("equipped") == true:
			enfundada = false
		cfg.set_value("jugador", "enfundada", enfundada)
		cfg.set_value("jugador", "arma", int(weapon.get("index")))
		cfg.set_value("jugador", "cargadores", _texto_cargadores(weapon))
	var car := _auto_del_jugador()
	var hay := car != null and is_instance_valid(car)
	cfg.set_value("auto", "hay", hay)
	if hay:
		cfg.set_value("auto", "transform", car.global_transform)
		cfg.set_value("auto", "modelo", str(car.get("model")))
	return cfg.save(PARTIDA_PATH) == OK


func apply_save() -> bool:
	var pawn := _jugador_vivo()
	if pawn == null or not has_save():
		return false
	var cfg := ConfigFile.new()
	if cfg.load(PARTIDA_PATH) != OK:
		return false
	if pawn.get("seated") == true and pawn.has_method("exit_vehicle"):
		pawn.call("exit_vehicle", true)
	var pos := pawn.global_position
	var raw_pos = cfg.get_value("jugador", "posicion", pos)
	if raw_pos is Vector3:
		pos = raw_pos
	var giro := float(cfg.get_value("jugador", "giro", pawn.global_rotation.y))
	if pawn.has_method("stand_at"):
		pawn.call("stand_at", pos, giro)
	var vida := float(cfg.get_value("jugador", "vida", 100.0))
	var damageable := pawn.get_node_or_null("Damageable")
	if damageable != null:
		var maxima := float(damageable.get("max_health"))
		if vida <= 0.0:
			vida = maxima
		damageable.set("health", vida)
		if damageable.has_signal("health_changed"):
			damageable.emit_signal("health_changed", vida, maxima)
	var heat := get_tree().get_first_node_in_group("heat")
	if heat != null and heat.has_method("apply_heat"):
		heat.call("apply_heat", float(cfg.get_value("jugador", "calor", 0.0)))
	var weapon = pawn.get("weapon")
	if weapon != null and weapon.has_method("apply_loadout"):
		var enfundada := false
		var raw_enfundada = cfg.get_value("jugador", "enfundada", false)
		if raw_enfundada is bool:
			enfundada = raw_enfundada
		var slot := int(cfg.get_value("jugador", "arma", 0))
		weapon.call("apply_loadout", slot, _cargadores_desde(str(cfg.get_value("jugador", "cargadores", ""))), enfundada)
	var hay := false
	var raw_hay = cfg.get_value("auto", "hay", false)
	if raw_hay is bool:
		hay = raw_hay
	var car := _auto_estacionado()
	if not hay:
		if car != null and is_instance_valid(car) and pawn.get("vehicle") != car:
			car.free()
	elif car != null and is_instance_valid(car):
		var raw_xf = cfg.get_value("auto", "transform", null)
		var modelo := str(cfg.get_value("auto", "modelo", ""))
		if modelo != "" and str(car.get("model")) != modelo and car.has_method("apply_model"):
			car.call("apply_model", modelo)
		if raw_xf is Transform3D:
			car.global_transform = raw_xf
		car.set("velocity", Vector3.ZERO)
		if car.has_method("reset_physics_interpolation"):
			car.call("reset_physics_interpolation")
		car.set_physics_process(true)
	var adentro := false
	var raw_adentro = cfg.get_value("jugador", "adentro", false)
	if raw_adentro is bool:
		adentro = raw_adentro
	if adentro and car != null and is_instance_valid(car) and pawn.has_method("enter_vehicle"):
		pawn.call("enter_vehicle", car)
	else:
		set_controlled(pawn)
	_encuadrar_camara()
	return true


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("pause"):
		return
	if _cayendo or _reloading or not _puede_pausar():
		get_viewport().set_input_as_handled()
		return
	if get_tree().paused:
		resume()
	else:
		pause_game()
	get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if not OS.get_cmdline_user_args().has("--bench"):
		return
	_bench_frames += 1
	if _bench_frames == 180:
		print("BENCH_FPS=", Engine.get_frames_per_second())
		get_tree().quit()


func _arrancar_banco() -> void:
	var scene := get_tree().current_scene
	if scene != null and scene.scene_file_path.ends_with("title_screen.tscn"):
		start_new_game()


func _puede_pausar() -> bool:
	var scene := get_tree().current_scene
	if scene == null:
		return false
	if scene.scene_file_path.ends_with("title_screen.tscn"):
		return false
	return player != null and is_instance_valid(player)


func _asegurar_menu() -> void:
	if _menu != null and is_instance_valid(_menu):
		return
	var menu := load("res://scripts/ui/pause_menu.gd").new() as CanvasLayer
	menu.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(menu)
	_menu = menu


func _cerrar_pausa() -> void:
	var estaba := get_tree().paused
	get_tree().paused = false
	if _menu != null and is_instance_valid(_menu) and _menu.has_method("cerrar"):
		_menu.call("cerrar")
	if estaba:
		Input.mouse_mode = _mouse_antes


func _cerrar_mapa() -> void:
	var map := get_tree().get_first_node_in_group("city_map")
	if map != null and map.has_method("set_open"):
		map.call("set_open", false)


func _encolar_caida(id: int) -> void:
	_correr_caida(id)


func _correr_caida(id: int) -> void:
	if id != _caida_id:
		return
	var pawn := _jugador_vivo()
	if pawn != null and pawn.has_method("knock_out"):
		pawn.call("knock_out")
	# El clip Death de Kenney entra enseguida; esperamos a que se lea.
	await get_tree().create_timer(ESPERA_CAIDA, true).timeout
	if id != _caida_id or not is_inside_tree():
		return
	var spawn := punto_de_spawn()
	_soltar_auto(spawn)
	pawn = _jugador_vivo()
	if pawn != null and pawn.has_method("recover_at"):
		pawn.call("recover_at", spawn, 0.0)
	_calmar_calor()
	_encuadrar_camara()
	_cayendo = false
	_auto_destruido = false
	_auto_caida = null
	save_slot()


func _marcar_auto_del_jugador() -> void:
	var car := _auto_del_jugador()
	if car == null:
		return
	_auto_caida = car
	car.set("velocity", Vector3.ZERO)
	car.set("controlled", false)
	car.set_physics_process(false)
	var damageable := car.get_node_or_null("Damageable")
	if damageable != null and float(damageable.get("health")) <= 0.0:
		_auto_destruido = true


func _soltar_auto(spawn: Vector3) -> void:
	var car := _auto_caida
	if car == null or not is_instance_valid(car):
		_auto_destruido = false
		return
	var pawn := _jugador_vivo()
	if pawn != null and car.is_ancestor_of(pawn) and pawn.has_method("exit_vehicle"):
		pawn.call("exit_vehicle", true)
	var lejos := car.global_position.distance_to(spawn) > AUTO_LEJOS
	var damageable := car.get_node_or_null("Damageable")
	if damageable != null and float(damageable.get("health")) <= 0.0:
		_auto_destruido = true
	if not lejos and not _auto_destruido:
		car.set_physics_process(true)
		_auto_destruido = false
		return
	_auto_destruido = false
	_auto_caida = null
	car.free()


func _calmar_calor() -> void:
	var heat := get_tree().get_first_node_in_group("heat")
	if heat != null and heat.has_method("calm"):
		heat.call("calm")


func _encuadrar_camara() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera != null and camera.has_method("snap"):
		camera.call("snap")


func _jugador_vivo() -> Node3D:
	if player != null and is_instance_valid(player):
		return player
	return null


func _auto_del_jugador() -> Node3D:
	var pawn := _jugador_vivo()
	if pawn != null:
		var aboard = pawn.get("vehicle")
		if aboard is Node3D and is_instance_valid(aboard):
			return aboard as Node3D
	for node in get_tree().get_nodes_in_group("player_vehicle"):
		if node is Node3D and is_instance_valid(node):
			return node as Node3D
	return _auto_estacionado()


func _auto_estacionado() -> Node3D:
	var scene := get_tree().current_scene
	if scene == null:
		return null
	var parked := scene.find_child("ParkedCar", true, false)
	if parked is Node3D and is_instance_valid(parked) and parked.get("persistent") == true:
		return parked as Node3D
	return null


func _calor_actual() -> float:
	var heat := get_tree().get_first_node_in_group("heat")
	if heat != null and "heat" in heat:
		return float(heat.get("heat"))
	return 0.0


func _texto_cargadores(weapon: Node) -> String:
	var ammo = weapon.get("ammo")
	if not (ammo is Array):
		return ""
	var parts := PackedStringArray()
	for value in ammo:
		parts.append(str(int(value)))
	return ",".join(parts)


func _cargadores_desde(texto: String) -> PackedInt32Array:
	var packed := PackedInt32Array()
	if texto.is_empty():
		return packed
	for bit in texto.split(","):
		if bit.is_valid_int():
			packed.append(int(bit))
	return packed


func _on_shot(origin: Vector3, _by: Node) -> void:
	_oneshot(_shot, origin, "SFX", -4.0)


func _on_impact(at: Vector3) -> void:
	_oneshot(_impact, at, "SFX", -2.0)


func _oneshot(stream: AudioStream, at: Vector3, bus: String, volume_db: float) -> void:
	if stream == null:
		return
	_ensure_holder()
	var player_3d := AudioStreamPlayer3D.new()
	player_3d.stream = stream
	player_3d.bus = bus
	player_3d.volume_db = volume_db
	player_3d.max_distance = 48.0
	player_3d.unit_size = 10.0
	_holder.add_child(player_3d)
	player_3d.global_position = at
	player_3d.play()
	player_3d.finished.connect(player_3d.queue_free)


func _ensure_holder() -> void:
	if _holder != null and is_instance_valid(_holder):
		return
	_holder = Node3D.new()
	_holder.name = "SfxHolder"
	_holder.process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().root.add_child(_holder)
