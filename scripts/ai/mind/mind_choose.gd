@tool
extends BTAction

@export var plan_name: StringName = &"flee"


func _tick(_delta: float) -> Status:
	if agent == null:
		return FAILURE
	agent.call("choose", plan_name)
	return SUCCESS
