extends CharacterBody3D
## First-person player controller for druk.
##
## Desktop: WASD/arrows move, mouse looks, Space jump, C crouch (toggle),
## Shift sprint, Ctrl dodge, E interact, J attack, Tab inventory, Esc toggles mouse capture.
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
@export var jump_velocity := 4.8

@export_group("Crouch")
@export var crouch_speed := 1.6
@export var stand_height := 1.7
@export var crouch_height := 1.1
@export var stand_camera_height := 1.6
@export var crouch_camera_height := 1.0

@export_group("Camera")
@export var mouse_sensitivity := 0.0024
@export var touch_look_sensitivity := 0.006
@export var min_pitch_deg := -80.0
@export var max_pitch_deg := 80.0
@export var interact_range := 2.3

@export_group("Stamina / Dodge")
@export var max_stamina := 100.0
@export var sprint_drain := 16.0
@export var stamina_regen := 22.0
@export var dodge_cost := 12.0
@export var dodge_speed := 6.8
@export var dodge_time := 0.28
@export var dodge_cooldown := 0.55

@onready var visual: Node3D = $Visual
@onready var collision_shape: CollisionShape3D = $CollisionShape3D
@onready var camera_pivot: Node3D = $CameraPivot
@onready var camera: Camera3D = $CameraPivot/Camera3D
@onready var interact_ray: RayCast3D = $CameraPivot/Camera3D/InteractRay

var camera_yaw := 0.0
var camera_pitch := 0.0

# external (touch) inputs
var touch_move := Vector2.ZERO
var sprint_held := false
# one-shot requests (touch buttons)
var _req_interact := false
var _req_attack := false
var _req_dodge := false
var _req_jump := false
var _req_crouch_toggle := false
var _crouched := false
var _capsule: CapsuleShape3D

var stamina := 100.0
var _dodge_timer := 0.0
var _dodge_cd_timer := 0.0
var _dodge_dir := Vector3.ZERO
var _mouse_captured := false
var _focus_target: Node = null


func _ready() -> void:
	add_to_group("player")
	stamina = max_stamina
	visual.visible = false
	camera.current = true
	if collision_shape.shape is CapsuleShape3D:
		_capsule = collision_shape.shape.duplicate()
		collision_shape.shape = _capsule
	if GameState.has_save:
		global_position = GameState.checkpoint_pos
		camera_yaw = GameState.checkpoint_yaw
	else:
		GameState.save_game(global_position, camera_yaw)
	camera_pivot.rotation.y = camera_yaw
	camera.rotation.x = camera_pitch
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
	camera.rotation.x = camera_pitch


# --- external API used by touch_controls.gd -------------------------------

func set_touch_move(v: Vector2) -> void:
	touch_move = v.limit_length(1.0)


func add_touch_look(relative: Vector2) -> void:
	_look(-relative * touch_look_sensitivity)


func request_interact() -> void:
	_req_interact = true


func request_attack() -> void:
	_req_attack = true


func request_dodge() -> void:
	_req_dodge = true


func request_jump() -> void:
	_req_jump = true


func set_sprint_held(held: bool) -> void:
	sprint_held = held


func request_crouch_toggle() -> void:
	_req_crouch_toggle = true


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

	# crouch (toggle)
	if _req_crouch_toggle or Input.is_action_just_pressed("crouch"):
		_req_crouch_toggle = false
		_set_crouched(not _crouched)

	var sprinting := false
	if _dodge_timer > 0.0:
		_dodge_timer -= delta
		velocity.x = _dodge_dir.x * dodge_speed
		velocity.z = _dodge_dir.z * dodge_speed
	else:
		var wants_sprint := Input.is_action_pressed("sprint") or sprint_held
		sprinting = wants_sprint and not _crouched and input.length() > 0.2 and stamina > 0.0
		var target_speed := 0.0
		if input.length() > 0.2:
			if _crouched:
				target_speed = crouch_speed
			elif sprinting:
				target_speed = sprint_speed
			else:
				target_speed = jog_speed
		var target_vel := move_dir * target_speed
		var accel := acceleration if move_dir.length() > 0.01 else deceleration
		velocity.x = move_toward(velocity.x, target_vel.x, accel * delta)
		velocity.z = move_toward(velocity.z, target_vel.z, accel * delta)

	# jump (automatically stands up if crouched)
	if _req_jump or Input.is_action_just_pressed("jump"):
		_req_jump = false
		if is_on_floor():
			if _crouched:
				_set_crouched(false)
			velocity.y = jump_velocity

	# gravity
	if not is_on_floor():
		velocity.y -= gravity * delta
	else:
		velocity.y = minf(velocity.y, 0.0)

	move_and_slide()

	# smooth crouch camera height
	var target_cam_h := crouch_camera_height if _crouched else stand_camera_height
	camera_pivot.position.y = move_toward(camera_pivot.position.y, target_cam_h, 5.0 * delta)

	# stamina
	if sprinting:
		stamina = maxf(stamina - sprint_drain * delta, 0.0)
	else:
		stamina = minf(stamina + stamina_regen * delta, max_stamina)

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


func _set_crouched(crouch: bool) -> void:
	if crouch == _crouched:
		return
	# don't stand up while airborne without headroom (no ceilings yet, so safe)
	_crouched = crouch
	if _capsule:
		var h := crouch_height if _crouched else stand_height
		_capsule.height = h
		collision_shape.position.y = h * 0.5


func _try_dodge(move_dir: Vector3) -> void:
	if _dodge_cd_timer > 0.0 or stamina < dodge_cost:
		return
	if move_dir.length() > 0.1:
		_dodge_dir = move_dir.normalized()
	else:
		_dodge_dir = -camera.global_transform.basis.z
	_dodge_dir.y = 0.0
	_dodge_dir = _dodge_dir.normalized()
	_dodge_timer = dodge_time
	_dodge_cd_timer = dodge_cooldown
	stamina = maxf(stamina - dodge_cost, 0.0)


func _update_interaction_focus() -> void:
	_focus_target = null
	var origin := camera.global_position
	var facing := -camera.global_transform.basis.z
	if facing.length() > 0.001:
		facing = facing.normalized()
	var best_score := INF
	for node in get_tree().get_nodes_in_group("interactable"):
		if not (node is Node3D) or not node.has_method("get_interact_prompt"):
			continue
		var delta: Vector3 = node.global_position - origin
		var dist := delta.length()
		if dist > interact_range:
			continue
		var prompt: String = node.get_interact_prompt(self)
		if prompt == "":
			continue
		var dir := delta / dist if dist > 0.001 else Vector3.ZERO
		var dot := facing.dot(dir)
		if dist > 0.65 and dot < 0.25:
			continue
		var score := dist - dot * 0.8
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
