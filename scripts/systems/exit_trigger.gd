extends Area3D
## Detects the player leaving the apartment onto the street and stores a
## checkpoint / end-of-slice message.

@export var required_flag := "door_unlocked_front"
@export var reached_flag := "reached_street"


func _ready() -> void:
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node3D) -> void:
	if not body.is_in_group("player"):
		return
	if not GameState.get_flag(required_flag):
		return
	if GameState.get_flag(reached_flag):
		return
	GameState.set_flag(reached_flag, true)
	GameState.save_game(body.global_position, body.camera_yaw)
	GameState.show_message("Checkpoint saved")
	get_tree().call_group("hud", "show_banner", "You step out onto the street.\nEnd of the current slice — more to come.")
