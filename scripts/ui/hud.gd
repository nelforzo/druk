extends CanvasLayer
## HUD: interaction prompt, toast messages, banner, and inventory panel
## (examine + combine).

@onready var prompt_label: Label = $Root/PromptLabel
@onready var toast_label: Label = $Root/ToastLabel
@onready var banner_label: Label = $Root/BannerLabel
@onready var inventory_panel: PanelContainer = $Root/InventoryPanel
@onready var item_list: ItemList = $Root/InventoryPanel/VBox/Items
@onready var description_label: Label = $Root/InventoryPanel/VBox/Description
@onready var combine_button: Button = $Root/InventoryPanel/VBox/CombineButton

var _player: Node = null
var _toast_tween: Tween
var _banner_tween: Tween


func _ready() -> void:
	add_to_group("hud")
	prompt_label.text = ""
	toast_label.text = ""
	toast_label.modulate.a = 0.0
	banner_label.text = ""
	banner_label.modulate.a = 0.0
	inventory_panel.visible = false
	item_list.select_mode = ItemList.SELECT_MULTI
	item_list.item_selected.connect(_on_item_selected)
	item_list.multi_selected.connect(_on_multi_selected)
	combine_button.pressed.connect(_on_combine_pressed)
	combine_button.disabled = true
	GameState.message_posted.connect(show_toast)
	GameState.inventory_changed.connect(_refresh_inventory)


func _process(_delta: float) -> void:
	if _player == null:
		_player = get_tree().get_first_node_in_group("player")
	if inventory_panel.visible:
		prompt_label.text = ""
		return
	if _player and _player.has_method("get_interaction_prompt"):
		var prompt: String = _player.get_interaction_prompt()
		if prompt != "":
			var prefix := "" if DisplayServer.is_touchscreen_available() else "[E] "
			prompt_label.text = prefix + prompt
		else:
			prompt_label.text = ""


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("inventory"):
		toggle_inventory()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("pause") and inventory_panel.visible:
		toggle_inventory()
		get_viewport().set_input_as_handled()


func toggle_inventory() -> void:
	inventory_panel.visible = not inventory_panel.visible
	if _player == null:
		_player = get_tree().get_first_node_in_group("player")
	if inventory_panel.visible:
		_refresh_inventory()
		if _player and not DisplayServer.is_touchscreen_available():
			_player.set_mouse_captured(false)
	else:
		if _player and not DisplayServer.is_touchscreen_available():
			_player.set_mouse_captured(true)


func _refresh_inventory() -> void:
	item_list.clear()
	var ids: Array = GameState.inventory.keys()
	ids.sort()
	for id in ids:
		var idx := item_list.add_item(GameState.inventory[id].name)
		item_list.set_item_metadata(idx, id)
	description_label.text = "Select an item to examine, or two items to combine." if ids.size() > 0 else "Empty."
	combine_button.disabled = true


func _on_item_selected(index: int) -> void:
	if index < 0 or index >= item_list.item_count:
		return
	var id: String = item_list.get_item_metadata(index)
	if GameState.inventory.has(id):
		description_label.text = GameState.inventory[id].desc
	_update_combine_button()


func _on_multi_selected(_index: int, _selected: bool) -> void:
	_update_combine_button()


func _update_combine_button() -> void:
	combine_button.disabled = item_list.get_selected_items().size() != 2


func _on_combine_pressed() -> void:
	var selected := item_list.get_selected_items()
	if selected.size() != 2:
		return
	var id_a: String = item_list.get_item_metadata(selected[0])
	var id_b: String = item_list.get_item_metadata(selected[1])
	GameState.combine(id_a, id_b)


func show_toast(text: String) -> void:
	toast_label.text = text
	if _toast_tween and _toast_tween.is_valid():
		_toast_tween.kill()
	toast_label.modulate.a = 1.0
	_toast_tween = create_tween()
	_toast_tween.tween_interval(2.2)
	_toast_tween.tween_property(toast_label, "modulate:a", 0.0, 0.5)


func show_banner(text: String, duration: float = 4.0) -> void:
	banner_label.text = text
	if _banner_tween and _banner_tween.is_valid():
		_banner_tween.kill()
	banner_label.modulate.a = 0.0
	_banner_tween = create_tween()
	_banner_tween.tween_property(banner_label, "modulate:a", 1.0, 0.4)
	_banner_tween.tween_interval(duration)
	_banner_tween.tween_property(banner_label, "modulate:a", 0.0, 0.8)
