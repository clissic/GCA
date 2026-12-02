extends LimboState

var _calm := 0.0


func _enter() -> void:
	_calm = 0.0
	if agent != null:
		agent.set("plan", &"flee")


func _update(delta: float) -> void:
	if agent == null:
		return
	if int(agent.get("role")) == 1 and float(agent.get("health_ratio")) >= 0.4:
		dispatch(&"to_pursue")
		return
	if float(agent.get("stimulus_age")) > 6.5 and not bool(agent.get("neighbor_upset")):
		_calm += delta
		if _calm > 0.6:
			dispatch(&"calm")
	else:
		_calm = 0.0
