class_name PropField
extends RefCounted

static func build(parent: Node, points: PackedVector3Array) -> void:
	if points.is_empty():
		return
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = MeshFactory.lamp()
	multi.instance_count = points.size()
	for i in points.size():
		multi.set_instance_transform(i, Transform3D(Basis(), points[i]))
	var node := MultiMeshInstance3D.new()
	node.name = "Lamps"
	node.multimesh = multi
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
