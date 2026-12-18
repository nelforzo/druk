extends Node3D
## Builds static trimesh colliders for the imported apartment glTF at runtime.
## Attach to the home root; the imported model must be at source_path.

@export var source_path: NodePath = ^"Apartment"


func _ready() -> void:
	var source := get_node_or_null(source_path)
	if source == null:
		push_warning("apartment_collision: source node not found: %s" % source_path)
		return

	var body := StaticBody3D.new()
	body.name = "ApartmentCollision"
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)

	var count := 0
	for node in source.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(mi.mesh.get_faces())
		var cs := CollisionShape3D.new()
		cs.shape = shape
		body.add_child(cs)
		cs.global_transform = mi.global_transform
		count += 1
	print("apartment colliders built: %d" % count)
