extends Node3D

var graph: RoadGraph
var wander_points := PackedVector3Array()


func _ready() -> void:
	add_to_group("road_graph_host")
	graph = RoadGraph.build_rect_loop(Vector3(-18, 0.2, -12), Vector2(36, 24))
	var region := NavigationRegion3D.new()
	var mesh := NavigationMesh.new()
	mesh.vertices = PackedVector3Array([
		Vector3(-16, 0.05, -10),
		Vector3(16, 0.05, -10),
		Vector3(16, 0.05, 10),
		Vector3(-16, 0.05, 10),
	])
	mesh.add_polygon(PackedInt32Array([0, 3, 2, 1]))
	region.navigation_mesh = mesh
	add_child(region)
	wander_points = PackedVector3Array([
		Vector3(-12, 0.1, -8),
		Vector3(12, 0.1, -8),
		Vector3(12, 0.1, 8),
		Vector3(-12, 0.1, 8),
	])
