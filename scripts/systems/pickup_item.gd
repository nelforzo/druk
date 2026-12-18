extends Interactable
## Collectible item in the world. Adds itself to the inventory on interact.

@export var item_id := ""
@export var item_name := ""
@export_multiline var description := ""
@export var tint := Color(0.9, 0.78, 0.3)
@export var spin := true

var _taken := false


func _ready() -> void:
	super._ready()
	if GameState.get_flag("picked_" + item_id):
		_taken = true
		visible = false
		set_process(false)
		return
	var mesh := get_node_or_null("Mesh") as MeshInstance3D
	if mesh:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = tint
		mat.roughness = 0.55
		mesh.material_override = mat


func _process(delta: float) -> void:
	if spin and not _taken:
		rotate_y(delta * 0.7)


func get_interact_prompt(_player: Node) -> String:
	if _taken:
		return ""
	return "Take " + item_name


func interact(_player: Node) -> void:
	if _taken:
		return
	_taken = true
	GameState.add_item(item_id, item_name, description)
	GameState.set_flag("picked_" + item_id, true)
	visible = false
	set_process(false)
	GameState.show_message("Picked up " + item_name)
