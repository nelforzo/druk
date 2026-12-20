extends Control
## Minimal on-screen touch controls (M1): dynamic left joystick, right-side
## drag camera look, and action buttons. Hidden on non-touch devices.

@export var force_show := false

const JOY_RADIUS := 70.0
const BTN_RADIUS := 40.0

var _player: Node = null
var _joy_index := -1
var _joy_origin := Vector2.ZERO
var _joy_vec := Vector2.ZERO
var _look_index := -1
var _look_last := Vector2.ZERO
var _sprint_index := -1
var _crouch_index := -1
var _button_rects: Dictionary = {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = force_show or DisplayServer.is_touchscreen_available() or OS.has_feature("mobile")
	_player = get_tree().get_first_node_in_group("player")
	if _player == null:
		await get_tree().process_frame
		_player = get_tree().get_first_node_in_group("player")
	set_process_input(visible)
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()


func _layout() -> void:
	var w := size.x
	var h := size.y
	_button_rects = {
		"attack": Vector2(w - 85, h - 115),
		"interact": Vector2(w - 180, h - 105),
		"jump": Vector2(w - 85, h - 210),
		"crouch": Vector2(w - 180, h - 200),
		"dodge": Vector2(w - 85, h - 305),
		"sprint": Vector2(w - 180, h - 295),
		"bag": Vector2(56, 60),
		"pause": Vector2(w - 44, 44),
	}


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if _player == null:
		_player = get_tree().get_first_node_in_group("player")
		if _player == null:
			return

	if event is InputEventScreenTouch:
		if event.pressed:
			_on_touch_down(event.index, event.position)
		else:
			_on_touch_up(event.index)
	elif event is InputEventScreenDrag:
		_on_touch_drag(event.index, event.position)


func _on_touch_down(index: int, pos: Vector2) -> void:
	_layout()
	# buttons first
	for name in _button_rects:
		var c: Vector2 = _button_rects[name]
		if pos.distance_to(c) <= BTN_RADIUS + 6.0:
			_trigger_button(name, index)
			return
	# left lower area -> joystick, right/upper -> camera
	if pos.x < size.x * 0.5 and pos.y > size.y * 0.35 and _joy_index == -1:
		_joy_index = index
		_joy_origin = pos
		_joy_vec = Vector2.ZERO
		_player.set_touch_move(Vector2.ZERO)
		queue_redraw()
	elif _look_index == -1:
		_look_index = index
		_look_last = pos


func _on_touch_drag(index: int, pos: Vector2) -> void:
	if index == _joy_index:
		var delta := pos - _joy_origin
		if delta.length() > JOY_RADIUS:
			delta = delta.normalized() * JOY_RADIUS
		_joy_vec = delta / JOY_RADIUS
		_player.set_touch_move(_joy_vec)
		queue_redraw()
	elif index == _look_index:
		var rel := pos - _look_last
		_look_last = pos
		_player.add_touch_look(rel)


func _on_touch_up(index: int) -> void:
	if index == _joy_index:
		_joy_index = -1
		_joy_vec = Vector2.ZERO
		if _player:
			_player.set_touch_move(Vector2.ZERO)
		queue_redraw()
	elif index == _look_index:
		_look_index = -1
	elif index == _sprint_index:
		_sprint_index = -1
		if _player:
			_player.set_sprint_held(false)
	elif index == _crouch_index:
		_crouch_index = -1
		if _player:
			_player.set_crouch_held(false)


func _trigger_button(name: String, index: int) -> void:
	match name:
		"attack":
			_player.request_attack()
		"interact":
			_player.request_interact()
		"dodge":
			_player.request_dodge()
		"jump":
			_player.request_jump()
		"crouch":
			_crouch_index = index
			_player.set_crouch_held(true)
		"sprint":
			_sprint_index = index
			_player.set_sprint_held(true)
		"bag":
			get_tree().call_group("hud", "toggle_inventory")
		"pause":
			pass


func _draw() -> void:
	if not visible:
		return
	_layout()
	var font := ThemeDB.fallback_font
	var col := Color(1, 1, 1, 0.28)
	var col_strong := Color(1, 1, 1, 0.5)

	# joystick (draw at fixed base; dynamic origin is where the touch started)
	var base := Vector2(130, size.y - 150)
	draw_arc(base, JOY_RADIUS, 0.0, TAU, 40, col, 3.0, true)
	draw_circle(base + _joy_vec * JOY_RADIUS, 26.0, col_strong)

	# buttons
	var labels := {
		"attack": "Attack",
		"interact": "Use",
		"jump": "Jump",
		"crouch": "Crouch",
		"dodge": "Dodge",
		"sprint": "Sprint",
		"bag": "Bag",
		"pause": "II",
	}
	for name in _button_rects:
		var c: Vector2 = _button_rects[name]
		var r := BTN_RADIUS
		draw_circle(c, r, Color(0.08, 0.08, 0.1, 0.45))
		draw_arc(c, r, 0.0, TAU, 32, col_strong, 2.0, true)
		var text: String = labels.get(name, name)
		var fs := 15
		var ts := font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, fs)
		draw_string(font, c + Vector2(-ts.x * 0.5, 5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, 0.85))
