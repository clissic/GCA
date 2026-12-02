class_name FadeBuilding
extends StaticBody3D

@export var style := 0
@export var height := 7.6
@export var street_mask := 8

var _mesh: MeshInstance3D


func _ready() -> void:
	add_to_group("fade_building")
	collision_layer = Layers.WORLD
	collision_mask = 0
	height = MeshFactory.frontage_height(style)
	_mesh = MeshInstance3D.new()
	_mesh.mesh = MeshFactory.frontage(style, street_mask)
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(_mesh)
	var shape_node := CollisionShape3D.new()
	shape_node.shape = MeshFactory.frontage_shape(style, street_mask)
	add_child(shape_node)
	var ground := CollisionShape3D.new()
	var slab := BoxShape3D.new()
	slab.size = Vector3(8.0, 0.3, 8.0)
	ground.shape = slab
	ground.position.y = -0.15
	add_child(ground)
	var bounds := MeshFactory.frontage_bounds(style, street_mask)
	var occluder := OccluderInstance3D.new()
	var box_occluder := BoxOccluder3D.new()
	box_occluder.size = bounds.size * 0.92
	occluder.occluder = box_occluder
	occluder.position = bounds.position + bounds.size * 0.5
	add_child(occluder)
	_mesh.set_instance_shader_parameter("fade", 0.0)


func set_fade(value: float) -> void:
	if _mesh != null:
		_mesh.set_instance_shader_parameter("fade", value)
