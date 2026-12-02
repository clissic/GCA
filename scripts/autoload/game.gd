extends Node

signal control_changed(node: Node)

const ESPERA_CAIDA := 1.2
const AUTO_LEJOS := 70.0
const SPAWN_RESPALDO := Vector3(597.0, 0.2, 19.0)
const PARTIDA_PATH := "user://partida.cfg"
const AJUSTES_PATH := "user://ajustes.cfg"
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
var _escala := 1.0
var _msaa := 0
var _vegetacion := 0.0
var _escala_base := 1.0
var _msaa_base := 0
var _tutorial_pedido := false
var _tutorial_visto := false
var _defaults := {}
var _opciones: CanvasLayer


func _enter_tree() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_fotografiar_controles()
	_leer_base_video()
	_cargar_ajustes()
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
	_tutorial_pedido = false
	# El banco mide la ciudad pelada. El tutorial solo sale de Nueva partida.
	if not _tutorial_visto and not OS.get_cmdline_user_args().has("--bench"):
		_tutorial_pedido = true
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
	_tutorial_pedido = false
	_cerrar_pausa()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	player = null
	controlled = null
	get_tree().change_scene_to_file(ESCENA_MUNDO)


func exit_to_title() -> void:
	_continuar_pendiente = false
	_caida_id += 1
	_cayendo = false
	_tutorial_pedido = false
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
	if _opciones_abiertas():
		cerrar_opciones()
		get_viewport().set_input_as_handled()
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
	cerrar_opciones()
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


func escala_actual() -> float:
	return _escala


func msaa_actual() -> int:
	return _msaa


func vegetacion_actual() -> float:
	return _vegetacion


func pide_tutorial() -> bool:
	return _tutorial_pedido and not _tutorial_visto


func tutorial_visto() -> bool:
	return _tutorial_visto


func preparar_tutorial_nuevo() -> bool:
	_tutorial_pedido = not _tutorial_visto
	return pide_tutorial()


func marcar_tutorial_visto() -> void:
	_tutorial_visto = true
	_tutorial_pedido = false
	_guardar_ajustes()


func fijar_escala(valor: float) -> void:
	_escala = _escala_valida(valor)
	_aplicar_video()
	_guardar_ajustes()


func fijar_msaa(muestras: int) -> void:
	_msaa = _msaa_valido(muestras)
	_aplicar_video()
	_guardar_ajustes()


func fijar_vegetacion(metros: float) -> void:
	_vegetacion = _vegetacion_valida(metros)
	_aplicar_video()
	_guardar_ajustes()


func recargar_ajustes() -> void:
	_escala = _escala_base
	_msaa = _msaa_base
	_vegetacion = 0.0
	_tutorial_visto = false
	_tutorial_pedido = false
	_aplicar_mapa(_copia_defaults())
	if not _cargar_ajustes():
		_aplicar_video()


func abrir_opciones() -> void:
	_asegurar_opciones()
	if _opciones.has_method("abrir"):
		_opciones.call("abrir")
	else:
		_opciones.visible = true


func cerrar_opciones() -> void:
	if _opciones != null and is_instance_valid(_opciones) and _opciones.has_method("cerrar"):
		_opciones.call("cerrar")


func controles_de(accion: String) -> String:
	return _serializar(accion)


func nombre_control(accion: String) -> String:
	if not InputMap.has_action(accion):
		return "—"
	var partes := PackedStringArray()
	for ev in InputMap.action_get_events(accion):
		if ev is InputEvent:
			var nombre := _nombre_evento(ev)
			if nombre != "":
				partes.append(nombre)
	if partes.is_empty():
		return "—"
	return " / ".join(partes)


func asignar_tecla(accion: String, ev: InputEvent) -> String:
	if not _defaults.has(accion):
		return "Esa acción no se puede cambiar."
	if _firma_evento(ev) == "":
		return "Esa entrada no sirve."
	var propuesto := _mapa_actual()
	propuesto[accion] = [ev.duplicate()]
	var pareja := _pareja(accion)
	if pareja != "":
		propuesto[pareja] = [ev.duplicate()]
	if not _conjunto_valido(propuesto):
		return "Esa tecla ya está en otro control."
	_aplicar_mapa(propuesto)
	_guardar_ajustes()
	return ""


func restablecer_controles() -> void:
	_aplicar_mapa(_copia_defaults())
	_guardar_ajustes()


func aplicar_corte_vegetacion(nodo: Node) -> void:
	if not (nodo is GeometryInstance3D):
		return
	var geo := nodo as GeometryInstance3D
	# La vegetación no proyecta sombra, con o sin corte de distancia.
	geo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	geo.visibility_range_begin = 0.0
	geo.visibility_range_begin_margin = 0.0
	if _vegetacion <= 0.0:
		geo.visibility_range_end = 0.0
		geo.visibility_range_end_margin = 0.0
		geo.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		return
	geo.visibility_range_end = _vegetacion
	geo.visibility_range_end_margin = minf(16.0, _vegetacion * 0.25)
	geo.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF


func _fotografiar_controles() -> void:
	_defaults.clear()
	for accion in InputMap.get_actions():
		var nombre := String(accion)
		if nombre.begins_with("ui_"):
			continue
		var copia: Array = []
		for ev in InputMap.action_get_events(accion):
			if ev is InputEvent:
				copia.append((ev as InputEvent).duplicate())
		_defaults[nombre] = copia


func _leer_base_video() -> void:
	var ventana := get_tree().root
	_escala_base = 1.0
	_msaa_base = 0
	if ventana != null:
		var viva := float(ventana.scaling_3d_scale)
		if viva > 0.2 and viva <= 1.0:
			_escala_base = viva
		# msaa_3d=2 del proyecto es 4×: Apagado=0, 2×=1, 4×=2, 8×=3.
		_msaa_base = _muestras_de(int(ventana.msaa_3d))
	_escala = _escala_base
	_msaa = _msaa_base
	_vegetacion = 0.0


func _cargar_ajustes() -> bool:
	if not FileAccess.file_exists(AJUSTES_PATH):
		return false
	var cfg := ConfigFile.new()
	if cfg.load(AJUSTES_PATH) != OK:
		return false
	_escala = _escala_valida(float(cfg.get_value("video", "escala", _escala_base)))
	_msaa = _msaa_valido(int(cfg.get_value("video", "msaa", _msaa_base)))
	_vegetacion = _vegetacion_valida(float(cfg.get_value("video", "vegetacion", 0.0)))
	_tutorial_visto = cfg.get_value("juego", "tutorial", false) == true
	_leer_controles(cfg)
	_aplicar_video()
	return true


func _guardar_ajustes() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("video", "escala", _escala)
	cfg.set_value("video", "msaa", _msaa)
	cfg.set_value("video", "vegetacion", _vegetacion)
	cfg.set_value("juego", "tutorial", _tutorial_visto)
	for accion in _defaults.keys():
		var nombre := String(accion)
		var actual := _serializar(nombre)
		var base := _serializar_lista(_defaults[nombre])
		if actual != base:
			cfg.set_value("controles", nombre, actual)
	cfg.save(AJUSTES_PATH)


func _aplicar_video() -> void:
	var ventana := get_tree().root
	if ventana == null:
		return
	ventana.scaling_3d_scale = _escala
	ventana.msaa_3d = _modo_msaa(_msaa)
	for nodo in get_tree().get_nodes_in_group("vegetacion"):
		aplicar_corte_vegetacion(nodo)


func _leer_controles(cfg: ConfigFile) -> void:
	if not cfg.has_section("controles"):
		return
	var propuesto := _copia_defaults()
	var toco := false
	for accion in _defaults.keys():
		var nombre := String(accion)
		if not cfg.has_section_key("controles", nombre):
			continue
		var eventos := _eventos_desde(str(cfg.get_value("controles", nombre, "")))
		if eventos.is_empty():
			return
		propuesto[nombre] = eventos
		toco = true
	if not toco or not _conjunto_valido(propuesto):
		return
	_aplicar_mapa(propuesto)


func _mapa_actual() -> Dictionary:
	var mapa := {}
	for accion in _defaults.keys():
		var nombre := String(accion)
		var lista: Array = []
		if InputMap.has_action(nombre):
			for ev in InputMap.action_get_events(nombre):
				if ev is InputEvent:
					lista.append((ev as InputEvent).duplicate())
		mapa[nombre] = lista
	return mapa


func _copia_defaults() -> Dictionary:
	var mapa := {}
	for accion in _defaults.keys():
		var lista: Array = []
		var guardada: Array = _defaults[accion]
		for ev in guardada:
			if ev is InputEvent:
				lista.append((ev as InputEvent).duplicate())
		mapa[String(accion)] = lista
	return mapa


func _aplicar_mapa(mapa: Dictionary) -> void:
	for accion in mapa.keys():
		var nombre := String(accion)
		if not InputMap.has_action(nombre):
			continue
		InputMap.action_erase_events(nombre)
		var vistos := {}
		var eventos: Array = mapa[accion]
		for ev in eventos:
			if not (ev is InputEvent):
				continue
			var firma := _firma_evento(ev)
			if firma == "" or vistos.has(firma):
				continue
			vistos[firma] = true
			var copia := (ev as InputEvent).duplicate()
			if copia is InputEvent:
				InputMap.action_add_event(nombre, copia)


func _conjunto_valido(propuesto: Dictionary) -> bool:
	var duenos := {}
	for accion in propuesto.keys():
		var eventos: Array = propuesto[accion]
		if eventos.is_empty():
			return false
		var vistos := {}
		for ev in eventos:
			if not (ev is InputEvent):
				return false
			var firma := _firma_evento(ev)
			if firma == "" or vistos.has(firma):
				return false
			vistos[firma] = true
			if not duenos.has(firma):
				duenos[firma] = []
			var lista: Array = duenos[firma]
			lista.append(String(accion))
			duenos[firma] = lista
	for firma in duenos.keys():
		var acciones: Array = duenos[firma]
		if acciones.size() == 1:
			continue
		if acciones.size() == 2 and _son_pareja(String(acciones[0]), String(acciones[1])):
			continue
		return false
	return true


func _pareja(accion: String) -> String:
	match accion:
		"move_forward":
			return "accelerate"
		"accelerate":
			return "move_forward"
		"move_back":
			return "brake"
		"brake":
			return "move_back"
		"move_left":
			return "steer_left"
		"steer_left":
			return "move_left"
		"move_right":
			return "steer_right"
		"steer_right":
			return "move_right"
		_:
			return ""


func _son_pareja(a: String, b: String) -> bool:
	return a != "" and _pareja(a) == b


func _firma_evento(ev: InputEvent) -> String:
	if ev is InputEventKey:
		var tecla := ev as InputEventKey
		var codigo := int(tecla.physical_keycode)
		if codigo == 0:
			codigo = int(tecla.keycode)
			if codigo == 0:
				return ""
			return "c%d" % codigo
		return "k%d" % codigo
	if ev is InputEventMouseButton:
		var mouse := ev as InputEventMouseButton
		return "m%d" % int(mouse.button_index)
	return ""


func _serializar(accion: String) -> String:
	if not InputMap.has_action(accion):
		return ""
	var partes := PackedStringArray()
	for ev in InputMap.action_get_events(accion):
		if ev is InputEvent:
			var firma := _firma_evento(ev)
			if firma != "":
				partes.append(firma)
	return ",".join(partes)


func _serializar_lista(eventos: Array) -> String:
	var partes := PackedStringArray()
	for ev in eventos:
		if ev is InputEvent:
			var firma := _firma_evento(ev)
			if firma != "":
				partes.append(firma)
	return ",".join(partes)


func _eventos_desde(texto: String) -> Array:
	var salida: Array = []
	var vistos := {}
	if texto.strip_edges() == "":
		return salida
	for parte in texto.split(","):
		var ev: InputEvent = _evento_desde(parte.strip_edges())
		if ev == null:
			continue
		var firma := _firma_evento(ev)
		if firma == "" or vistos.has(firma):
			continue
		vistos[firma] = true
		salida.append(ev)
	return salida


func _evento_desde(trozo: String):
	if trozo.begins_with("k") and trozo.substr(1).is_valid_int():
		var tecla := InputEventKey.new()
		tecla.physical_keycode = int(trozo.substr(1)) as Key
		return tecla
	if trozo.begins_with("m") and trozo.substr(1).is_valid_int():
		var mouse := InputEventMouseButton.new()
		mouse.button_index = int(trozo.substr(1)) as MouseButton
		return mouse
	return null


func _nombre_evento(ev: InputEvent) -> String:
	if ev is InputEventKey:
		var tecla := ev as InputEventKey
		var codigo := tecla.physical_keycode
		if codigo == KEY_NONE:
			codigo = tecla.keycode
		if codigo == KEY_NONE:
			return ""
		return OS.get_keycode_string(codigo)
	if ev is InputEventMouseButton:
		var indice := int((ev as InputEventMouseButton).button_index)
		match indice:
			MOUSE_BUTTON_LEFT:
				return "Mouse izq."
			MOUSE_BUTTON_RIGHT:
				return "Mouse der."
			MOUSE_BUTTON_MIDDLE:
				return "Mouse medio"
			MOUSE_BUTTON_WHEEL_UP:
				return "Rueda arriba"
			MOUSE_BUTTON_WHEEL_DOWN:
				return "Rueda abajo"
			_:
				return "Mouse %d" % indice
	return ""


func _escala_valida(valor: float) -> float:
	var mejor := 1.0
	var dist := absf(valor - 1.0)
	for candidata in [0.5, 0.75, 1.0]:
		var delta := absf(valor - candidata)
		if delta < dist:
			dist = delta
			mejor = candidata
	return mejor


func _msaa_valido(muestras: int) -> int:
	if muestras == 0 or muestras == 2 or muestras == 4:
		return muestras
	return _msaa_base


func _muestras_de(modo: int) -> int:
	if modo == int(Viewport.MSAA_2X):
		return 2
	if modo == int(Viewport.MSAA_4X):
		return 4
	if modo == int(Viewport.MSAA_8X):
		return 4
	return 0


func _modo_msaa(muestras: int) -> int:
	if muestras == 2:
		return Viewport.MSAA_2X
	if muestras >= 4:
		return Viewport.MSAA_4X
	return Viewport.MSAA_DISABLED


func _vegetacion_valida(metros: float) -> float:
	if metros <= 0.0:
		return 0.0
	return clampf(metros, 20.0, 200.0)


func _asegurar_opciones() -> void:
	if _opciones != null and is_instance_valid(_opciones):
		return
	var menu := load("res://scripts/ui/opciones.gd").new() as CanvasLayer
	menu.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(menu)
	_opciones = menu


func _opciones_abiertas() -> bool:
	return _opciones != null and is_instance_valid(_opciones) and _opciones.visible
