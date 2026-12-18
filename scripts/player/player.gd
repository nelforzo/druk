extends CharacterBody3D
## Third-person player controller for druk (M1).
##
## Desktop: WASD/arrows move, mouse orbits camera, Shift sprint, Space dodge,
## E interact, J attack, Tab inventory (stub), Esc toggles mouse capture.
## Touch: touch_controls.gd drives touch_move / add_touch_look / request_*.

signal interacted(target: Object)
signal attacked(target: Object)

@export_group("Movement")
@export var walk_speed := 2.4
@export var jog_speed := 3.6
@export var sprint_speed := 5.4
@export var acceleration := 16.0
@export var deceleration := 20.0
@export var gravity := 18.0
@export var turn_speed := 11.0

@export_group("Camera")
@export var mouse_sensitivity := 0.0024
@export var touch_look_sensitivity := 0.006
@export var min_pitch_deg := -65.0
@export var max_pitch_deg := 10.0

@export_group("Stamina / Dodge")
@export var max_stamina := 100.0
@export var sprint_drain := 16.0
@export var stamina_regen := 22.0
@export var dodge_cost := 12.0
@export var dodge_speed := 6.8
@export var dodge_time := 0.28
@export var dodge_cooldown := 0.55

@onready var visual: Node3D = $Visual
@onready var camera_pivot: Node3D = $CameraPivot
@onready var spring_arm: SpringArm3D = $CameraPivot/SpringArm3D
@onready var camera: Camera3D = $CameraPivot/SpringArm3D/Camera3D
@onready var interact_ray: RayCast3D = $Visual/InteractRay

var camera_yaw := 0.0
var camera_pitch := deg_to_rad(-18.0)

# external (touch) inputs
var touch_move := Vector2.ZERO
var sprint_held := false
# one-shot requests (touch buttons)
var _req_interact := false
var _req_attack := false
var _req_dodge := false

var stamina := 100.0
var _dodge_timer := 0.0
var _dodge_cd_timer := 0.0
var _dodge_dir := Vector3.ZERO
var _mouse_captured := false
var _focus_target: Node = null


func _ready() -> void:
	add_to_group("player")
	stamina = max_stamina
	spring_arm.add_excluded_object(self)
	camera.current = true
	if GameState.has_save:
		global_position = GameState.checkpoint_pos
		camera_yaw = GameState.checkpoint_yaw
	else:
		GameState.save_game(global_position, camera_yaw)
	camera_pivot.rotation.y = camera_yaw
	spring_arm.rotation.x = camera_pitch
	if not DisplayServer.is_touchscreen_available():
		set_mouse_captured(true)


func set_mouse_captured(capture: bool) -> void:
	_mouse_captured = capture
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if capture else Input.MOUSE_MODE_VISIBLE


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and _mouse_captured:
		_look(-event.relative * mouse_sensitivity)
	elif event is InputEventMouseButton and event.pressed and not _mouse_captured:
		set_mouse_captured(true)
	elif event.is_action_pressed("pause"):
		set_mouse_captured(not _mouse_captured)


func _look(delta: Vector2) -> void:
	camera_yaw += delta.x
	camera_pitch = clampf(camera_pitch + delta.y, deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))
	camera_pivot.rotation.y = camera_yaw
	spring_arm.rotation.x = camera_pitch


# --- external API used by touch_controls.gd -------------------------------

func set_touch_move(v: Vector2) -> void:
	touch_move = v.limit_length(1.0)


func add_touch_look(relative: Vector2) -> void:
	_look(relative * touch_look_sensitivity)


func request_interact() -> void:
	_req_interact = true


func request_attack() -> void:
	_req_attack = true


func request_dodge() -> void:
	_req_dodge = true


func set_sprint_held(held: bool) -> void:
	sprint_held = held


# --- main loop -------------------------------------------------------------

func _physics_process(delta: float) -> void:
	_dodge_cd_timer = maxf(_dodge_cd_timer - delta, 0.0)

	# combined movement input
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if touch_move.length() > 0.1:
		input = touch_move
	input = input.limit_length(1.0)

	var cam_basis := Basis(Vector3.UP, camera_yaw)
	var move_dir := cam_basis * Vector3(input.x, 0.0, input.y)
	move_dir.y = 0.0
	if move_dir.length() > 1.0:
		move_dir = move_dir.normalized()

	var sprinting := false
	if _dodge_timer > 0.0:
		_dodge_timer -= delta
		velocity.x = _dodge_dir.x * dodge_speed
		velocity.z = _dodge_dir.z * dodge_speed
	else:
		var wants_sprint := Input.is_action_pressed("sprint") or sprint_held
		sprinting = wants_sprint and input.length() > 0.2 and stamina > 0.0
		var target_speed := sprint_speed if sprinting else (jog_speed if input.length() > 0.2 else 0.0)
		var target_vel := move_dir * target_speed
		var accel := acceleration if move_dir.length() > 0.01 else deceleration
		velocity.x = move_toward(velocity.x, target_vel.x, accel * delta)
		velocity.z = move_toward(velocity.z, target_vel.z, accel * delta)

	# gravity
	if not is_on_floor():
		velocity.y -= gravity * delta
	else:
		velocity.y = minf(velocity.y, 0.0)

	move_and_slide()

	# stamina
	if sprinting:
		stamina = maxf(stamina - sprint_drain * delta, 0.0)
	else:
		stamina = minf(stamina + stamina_regen * delta, max_stamina)

	# face movement direction (visual model front is -Z)
	if move_dir.length() > 0.05 and _dodge_timer <= 0.0:
		var target_yaw := atan2(-move_dir.x, -move_dir.z)
		visual.rotation.y = lerp_angle(visual.rotation.y, target_yaw, 1.0 - exp(-turn_speed * delta))

	_update_interaction_focus()

	# one-shot actions
	if _req_dodge or Input.is_action_just_pressed("dodge"):
		_req_dodge = false
		_try_dodge(move_dir)
	if _req_interact or Input.is_action_just_pressed("interact"):
		_req_interact = false
		_try_interact()
	if _req_attack or Input.is_action_just_pressed("attack"):
		_req_attack = false
		_try_attack()


func _try_dodge(move_dir: Vector3) -> void:
	if _dodge_cd_timer > 0.0 or stamina < dodge_cost:
		return
	if move_dir.length() > 0.1:
		_dodge_dir = move_dir.normalized()
	else:
		_dodge_dir = -visual.global_transform.basis.z
	_dodge_dir.y = 0.0
	_dodge_dir = _dodge_dir.normalized()
	_dodge_timer = dodge_time
	_dodge_cd_timer = dodge_cooldown
	stamina = maxf(stamina - dodge_cost, 0.0)


func _update_interaction_focus() -> void:
	_focus_target = null
	var origin := global_position + Vector3(0.0, 1.1, 0.0)
	var facing := -visual.global_transform.basis.z
	facing.y = 0.0
	if facing.length() > 0.001:
		facing = facing.normalized()
	var best_score := INF
	for node in get_tree().get_nodes_in_group("interactable"):
		if not (node is Node3D) or not node.has_method("get_interact_prompt"):
			continue
		var delta: Vector3 = node.global_position - origin
		var flat := Vector3(delta.x, 0.0, delta.z)
		var dist := flat.length()
		if dist > 2.0:
			continue
		var prompt: String = node.get_interact_prompt(self)
		if prompt == "":
			continue
		if dist > 0.75:
			var dir := flat / dist
			if facing.dot(dir) < 0.1:
				continue
		var score := dist - facing.dot(flat.normalized() if dist > 0.001 else Vector3.ZERO) * 0.6
		if score < best_score:
			best_score = score
			_focus_target = node


func get_interaction_prompt() -> String:
	if _focus_target != null and is_instance_valid(_focus_target):
		return _focus_target.get_interact_prompt(self)
	return ""


func _try_interact() -> void:
	if _focus_target != null and is_instance_valid(_focus_target):
		var target := _focus_target
		target.interact(self)
		interacted.emit(target)
		return
	interact_ray.force_raycast_update()
	if not interact_ray.is_colliding():
		return
	var ray_target := interact_ray.get_collider()
	if ray_target != null and ray_target.has_method("interact"):
		ray_target.interact(self)
	interacted.emit(ray_target)


func _try_attack() -> void:
	interact_ray.force_raycast_update()
	var target: Object = interact_ray.get_collider() if interact_ray.is_colliding() else null
	if target != null and target.has_method("hit"):
		target.hit(self)
	attacked.emit(target)
