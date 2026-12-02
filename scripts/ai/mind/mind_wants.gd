@tool
extends BTCondition

@export var kind: StringName = &"panic"


func _tick(_delta: float) -> Status:
	if agent != null and bool(agent.call("wants", kind)):
		return SUCCESS
	return FAILURE
