extends Node

signal control_changed(node: Node)

var player: Node3D
var controlled: Node3D
var audit_report: PackedStringArray = PackedStringArray()
var _reloading := false
var _holder: Node3D
var _shot: AudioStream
var _impact: AudioStream
var _bench_frames := 0


func _enter_tree() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_shot = load("res://assets/audio/gunshot.wav")
	_impact = load("res://assets/audio/impact.wav")
	if not EventBus.weapon_fired.is_connected(_on_shot):
		EventBus.weapon_fired.connect(_on_shot)
	if not EventBus.impact.is_connected(_on_impact):
		EventBus.impact.connect(_on_impact)


func register_player(body: Node3D) -> void:
	player = body
	if controlled == null:
		set_controlled(body)


func set_controlled(body: Node3D) -> void:
	controlled = body
	control_changed.emit(body)


func focus_position() -> Vector3:
	if controlled != null and is_instance_valid(controlled):
		return controlled.global_position
	if player != null and is_instance_valid(player):
		return player.global_position
	return Vector3.ZERO


func reload_session() -> void:
	if _reloading:
		return
	_reloading = true
	get_tree().paused = false
	get_tree().reload_current_scene()
	await get_tree().process_frame
	_reloading = false


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		get_tree().paused = not get_tree().paused
		if get_tree().paused:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if not OS.get_cmdline_user_args().has("--bench"):
		return
	_bench_frames += 1
	if _bench_frames == 180:
		print("BENCH_FPS=", Engine.get_frames_per_second())
		get_tree().quit()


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
