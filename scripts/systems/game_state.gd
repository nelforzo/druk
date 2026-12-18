extends Node
## Global game state + save/checkpoint system (autoload "GameState").

signal inventory_changed
signal message_posted(text: String)

const SAVE_PATH := "user://save.json"

# id -> { "name": String, "desc": String }
var inventory: Dictionary = {}
# arbitrary puzzle / world flags
var flags: Dictionary = {}
var has_save := false
var checkpoint_pos := Vector3.ZERO
var checkpoint_yaw := 0.0


func _ready() -> void:
	load_game()


func show_message(text: String) -> void:
	message_posted.emit(text)


func add_item(id: String, item_name: String, description: String) -> void:
	inventory[id] = {"name": item_name, "desc": description}
	inventory_changed.emit()


func has_item(id: String) -> bool:
	return inventory.has(id)


func item_name(id: String) -> String:
	if inventory.has(id):
		return inventory[id].name
	return id.capitalize()


func remove_item(id: String) -> void:
	if inventory.erase(id):
		inventory_changed.emit()


func set_flag(key: String, value: Variant = true) -> void:
	flags[key] = value


func get_flag(key: String, default_value: Variant = false) -> Variant:
	return flags.get(key, default_value)


# item combination recipes, keyed by sorted "a|b"
const RECIPES := {
	"batteries|flashlight": {
		"id": "working_flashlight",
		"name": "Working Flashlight",
		"desc": "A cheap flashlight with fresh batteries. It works.",
	},
}


func combine(id_a: String, id_b: String) -> bool:
	if not (has_item(id_a) and has_item(id_b)):
		return false
	var pair := [id_a, id_b]
	pair.sort()
	var key: String = "%s|%s" % [pair[0], pair[1]]
	if not RECIPES.has(key):
		show_message("Those don't seem to go together.")
		return false
	var result: Dictionary = RECIPES[key]
	remove_item(id_a)
	remove_item(id_b)
	add_item(result.id, result.name, result.desc)
	show_message("Combined into %s." % result.name)
	return true


# --- save / checkpoint -----------------------------------------------------

func save_game(pos: Vector3, yaw: float) -> void:
	checkpoint_pos = pos
	checkpoint_yaw = yaw
	has_save = true
	var data := {
		"version": 1,
		"inventory": inventory,
		"flags": flags,
		"checkpoint_pos": [pos.x, pos.y, pos.z],
		"checkpoint_yaw": yaw,
	}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data, "  "))
		f.close()


func load_game() -> bool:
	if not FileAccess.file_exists(SAVE_PATH):
		has_save = false
		return false
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		has_save = false
		return false
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		has_save = false
		return false
	inventory = parsed.get("inventory", {})
	flags = parsed.get("flags", {})
	var p: Array = parsed.get("checkpoint_pos", [0, 0, 0])
	if p.size() == 3:
		checkpoint_pos = Vector3(float(p[0]), float(p[1]), float(p[2]))
	checkpoint_yaw = float(parsed.get("checkpoint_yaw", 0.0))
	has_save = true
	inventory_changed.emit()
	return true


func clear_save() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	inventory.clear()
	flags.clear()
	checkpoint_pos = Vector3.ZERO
	checkpoint_yaw = 0.0
	has_save = false
	inventory_changed.emit()
