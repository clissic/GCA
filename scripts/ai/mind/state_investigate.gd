extends LimboState

var _look := 0.0


func _enter() -> void:
	_look = 0.0
	if agent != null:
		agent.set("plan", &"investigate")


func _update(delta: float) -> void:
	if agent == null:
		return
	if bool(agent.call("wants", &"panic")) or bool(agent.call("wants", &"hurt")):
		dispatch(&"to_flee")
		return
	if bool(agent.get("blocked")):
		dispatch(&"calm")
		return
	var body := agent.get("body") as Node3D
	if body == null:
		return
	var at: Vector3 = agent.get("stimulus_at")
	var flat := at - body.global_position
	flat.y = 0.0
	if flat.length() < 2.2:
		_look += delta
		if _look > 1.6 and float(agent.get("stimulus_age")) > 1.0:
			dispatch(&"calm")
	else:
		_look = 0.0
