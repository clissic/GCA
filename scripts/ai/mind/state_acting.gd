extends LimboHSM


func _enter() -> void:
	if agent == null:
		return
	var next := agent.call("chosen_state") as LimboState
	if next != null and get_active_state() != next:
		change_active_state.call_deferred(next)
