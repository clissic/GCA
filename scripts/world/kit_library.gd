class_name KitLibrary
extends RefCounted

const STRAIGHT := 0
const CROSS := 1
const CURVE := 2
const TEE := 3
const SIDEWALK := 4
const RAMP := 5
const BRIDGE := 6


static func build() -> MeshLibrary:
	var library := MeshLibrary.new()
	var ground := Vector3(0, -0.15, 0)
	_item(library, STRAIGHT, "road_straight", MeshFactory.road_straight(), _box(Vector3(8, 0.3, 8)), ground)
	_item(library, CROSS, "road_cross", MeshFactory.road_cross(), _box(Vector3(8, 0.3, 8)), ground)
	_item(library, CURVE, "road_curve", MeshFactory.road_curve(), _box(Vector3(8, 0.3, 8)), ground)
	_item(library, TEE, "road_t", MeshFactory.road_t(), _box(Vector3(8, 0.3, 8)), ground)
	_item(library, SIDEWALK, "sidewalk", MeshFactory.sidewalk(), _box(Vector3(8, 0.3, 8)), ground)
	_item(library, RAMP, "ramp", MeshFactory.ramp_mesh(), MeshFactory.ramp_shape(), Vector3.ZERO)
	_item(library, BRIDGE, "bridge", MeshFactory.bridge_mesh(), _box(Vector3(6.8, 0.4, 8)), Vector3(0, 2.8, 0))
	return library


static func _item(library: MeshLibrary, id: int, item_name: String, mesh: Mesh, shape: Shape3D, origin: Vector3) -> void:
	library.create_item(id)
	library.set_item_name(id, item_name)
	library.set_item_mesh(id, mesh)
	library.set_item_shapes(id, [shape, Transform3D(Basis(), origin)])


static func _box(size: Vector3) -> BoxShape3D:
	var shape := BoxShape3D.new()
	shape.size = size
	return shape
