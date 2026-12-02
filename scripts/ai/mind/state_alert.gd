extends LimboState

var _hold := 0.0


func _enter() -> void:
	_hold = 0.4
	if agent != null:
		agent.set("plan", &"alert")


func _update(delta: float) -> void:
	_hold -= delta
	if _hold <= 0.0:
		dispatch(&"decide")
