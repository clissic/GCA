class_name ColliderAudit
extends RefCounted

static func run(root: Node) -> PackedStringArray:
	var issues := PackedStringArray()
	_walk(root, issues)
	if issues.is_empty():
		print("Auditoría de colliders: sin trimesh.")
	else:
		for issue in issues:
			push_warning("Trimesh no permitido: %s" % issue)
	return issues


static func _walk(node: Node, issues: PackedStringArray) -> void:
	if node is CollisionShape3D and (node as CollisionShape3D).shape is ConcavePolygonShape3D:
		issues.append(str(node.get_path()))
	if node is GridMap:
		var library := (node as GridMap).mesh_library
		if library != null:
			for id in library.get_item_list():
				var raw: Array = library.get_item_shapes(id)
				for i in range(0, raw.size(), 2):
					if raw[i] is ConcavePolygonShape3D:
						issues.append("GridMap:%s" % id)
	for child in node.get_children():
		_walk(child, issues)
