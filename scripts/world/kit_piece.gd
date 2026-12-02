class_name KitPiece
extends StaticBody3D

@export var piece := "road_straight"

func _ready() -> void:
	collision_layer = Layers.WORLD
	collision_mask = 0
	var mesh := MeshInstance3D.new()
	var shape := CollisionShape3D.new()
	match piece:
		"road_cross":
			mesh.mesh = MeshFactory.road_cross()
			shape.shape = _slab()
		"road_curve":
			mesh.mesh = MeshFactory.road_curve()
			shape.shape = _slab()
		"road_t":
			mesh.mesh = MeshFactory.road_t()
			shape.shape = _slab()
		"sidewalk":
			mesh.mesh = MeshFactory.sidewalk()
			shape.shape = _slab()
		"ramp":
			mesh.mesh = MeshFactory.ramp_mesh()
			shape.shape = MeshFactory.ramp_shape()
		"bridge":
			mesh.mesh = MeshFactory.bridge_mesh()
			var box := BoxShape3D.new()
			box.size = Vector3(6.8, 0.4, 8)
			shape.shape = box
			shape.position = Vector3(0, 2.8, 0)
		"building_a":
			_become_building(0, 6.0)
			return
		"building_b":
			_become_building(1, 9.0)
			return
		"building_c":
			_become_building(2, 12.0)
			return
		"lamp":
			mesh.mesh = MeshFactory.lamp()
			var box := BoxShape3D.new()
			box.size = Vector3(0.2, 3.2, 0.2)
			shape.shape = box
			shape.position = Vector3(0, 1.6, 0)
		_:
			mesh.mesh = MeshFactory.road_straight()
			shape.shape = _slab()
	add_child(mesh)
	add_child(shape)
	if piece in ["road_straight", "road_cross", "road_curve", "road_t", "sidewalk", ""]:
		shape.position = Vector3(0, -0.15, 0)


func _slab() -> BoxShape3D:
	var box := BoxShape3D.new()
	box.size = Vector3(8, 0.3, 8)
	return box


func _become_building(style: int, height: float) -> void:
	var building := FadeBuilding.new()
	building.style = style
	building.height = height
	add_child(building)
