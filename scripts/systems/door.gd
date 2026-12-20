extends Interactable
## Interactive door (swinging) or sliding panel. Drives an existing visual mesh
## from the imported apartment glTF, reparents it under a hinge pivot when
## swinging, and moves its own collision shape with it.

enum Mode { SWING, SLIDE }

@export var door_id := ""
@export var display_name := "door"
@export var mode: Mode = Mode.SWING
@export var mesh_path: NodePath
@export var handle_paths: Array[NodePath] = []
## Doors sharing a non-empty set id open/close together as one action.
@export var door_set := ""

@export_group("Swing")
@export var hinge := Vector3.ZERO
@export var swing_degrees := -95.0

@export_group("Slide")
@export var slide_axis := Vector3(1, 0, 0)
@export var slide_distance := 0.6

@export_group("Lock")
@export var lock_item := ""

@export var open_speed := 4.0
@export_group("Sequencing")
## Extra delay (seconds) before this panel starts opening / closing.
@export var open_delay := 0.0
@export var close_delay := 0.0

var _mesh: Node3D
var _handles: Array[Node3D] = []
var _pivot: Node3D
var _slide_bases: Dictionary = {}
var _open := false
var _unlocked := true
var _anim := 0.0
var _target := 0.0
var _delay_token := 0


func _ready() -> void:
	super._ready()
	if door_set != "":
		add_to_group("door_set_" + door_set)
	_mesh = get_node_or_null(mesh_path) as Node3D
	if _mesh == null:
		push_warning("door %s: mesh not found: %s" % [door_id, mesh_path])
		return
	for hp in handle_paths:
		var h := get_node_or_null(hp) as Node3D
		if h:
			_handles.append(h)

	_unlocked = lock_item == "" or bool(GameState.get_flag(_unlocked_flag()))
	_open = bool(GameState.get_flag(_open_flag()))
	_anim = 1.0 if _open else 0.0
	_target = _anim

	if mode == Mode.SWING:
		_pivot = Node3D.new()
		_pivot.name = "Hinge_" + door_id
		_mesh.get_parent().add_child(_pivot)
		_pivot.global_position = hinge
		_mesh.reparent(_pivot, true)
		for h in _handles:
			h.reparent(_pivot, true)
	else:
		_slide_bases[_mesh] = _mesh.position
		for h in _handles:
			_slide_bases[h] = h.position

	_add_collision(_mesh)
	_apply_pose()


func _open_flag() -> String:
	return "door_open_" + door_id


func _unlocked_flag() -> String:
	return "door_unlocked_" + door_id


func _add_collision(mesh_node: Node3D) -> void:
	var mi := mesh_node as MeshInstance3D
	if mi == null or mi.mesh == null:
		return
	var aabb := mi.mesh.get_aabb()
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = aabb.size
	cs.shape = box
	cs.position = aabb.get_center()
	body.add_child(cs)
	mi.add_child(body)


func _process(delta: float) -> void:
	if _mesh == null:
		return
	if not is_equal_approx(_anim, _target):
		_anim = move_toward(_anim, _target, delta * open_speed)
		_apply_pose()


func _apply_pose() -> void:
	if mode == Mode.SWING and _pivot:
		_pivot.rotation.y = deg_to_rad(swing_degrees) * _anim
	elif mode == Mode.SLIDE:
		for node in _slide_bases:
			if is_instance_valid(node):
				node.position = _slide_bases[node] + slide_axis * slide_distance * _anim


func get_interact_prompt(_player: Node) -> String:
	if not _unlocked:
		if GameState.has_item(lock_item):
			return "Unlock " + display_name
		return display_name.capitalize() + " (locked)"
	if _open:
		return "Close " + display_name
	return "Open " + display_name


func interact(player: Node) -> void:
	if not _unlocked:
		if not GameState.has_item(lock_item):
			GameState.show_message("Locked. You need the %s." % GameState.item_name(lock_item))
			return
		GameState.remove_item(lock_item)
		_unlocked = true
		GameState.set_flag(_unlocked_flag(), true)
		GameState.show_message("Unlocked the %s. Checkpoint saved." % display_name)
		if player:
			GameState.save_game(player.global_position, player.camera_yaw)
	var new_state := not _open
	if door_set != "":
		for d in get_tree().get_nodes_in_group("door_set_" + door_set):
			if d != self and d.has_method("set_open_state"):
				d.set_open_state(new_state)
		_set_open_state(new_state)
	else:
		_set_open_state(new_state)


func set_open_state(open_state: bool) -> void:
	_set_open_state(open_state)


func _set_open_state(open_state: bool) -> void:
	_open = open_state
	GameState.set_flag(_open_flag(), _open)
	_delay_token += 1
	var token := _delay_token
	var delay := open_delay if open_state else close_delay
	if delay <= 0.0:
		_target = 1.0 if open_state else 0.0
		return
	await get_tree().create_timer(delay).timeout
	if token != _delay_token:
		return
	_target = 1.0 if open_state else 0.0
