class_name Interactable
extends Node3D
## Base class for anything the player can focus and use in the world.
## The player finds nearby nodes in group "interactable" and calls these methods.


func _ready() -> void:
	add_to_group("interactable")


func get_interact_prompt(_player: Node) -> String:
	return ""


func interact(_player: Node) -> void:
	pass
