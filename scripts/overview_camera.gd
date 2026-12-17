extends Camera3D
## Simple overview framing for inspecting the scenario model.

@export var look_at_target: Vector3 = Vector3(2.7, 0.7, 4.3)


func _ready() -> void:
	look_at(look_at_target, Vector3.UP)
