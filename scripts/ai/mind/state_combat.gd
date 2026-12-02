extends LimboState


func _enter() -> void:
	if agent != null:
		agent.set("plan", &"combat")


func _update(_delta: float) -> void:
	if agent == null:
		return
	if bool(agent.call("wants", &"hurt")):
		dispatch(&"hurt")
	elif not bool(agent.call("wants", &"combat")):
		dispatch(&"to_pursue")
