extends LimboState


func _enter() -> void:
	if agent != null:
		agent.set("plan", &"wander")
