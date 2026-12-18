extends Node
## M2 smoke test: interaction, puzzle chain, inventory, combine, checkpoint, save/load.


func _ready() -> void:
	GameState.clear_save()
	var home: Node3D = load("res://scenes/levels/home.tscn").instantiate()
	add_child(home)
	await get_tree().process_frame
	await get_tree().physics_frame

	var player = get_tree().get_first_node_in_group("player")
	_check(player != null, "player spawned")
	var doors_ok := true

	# locked front door blocks the player
	var front := home.get_node("DoorFront")
	_check(front.get_interact_prompt(player).begins_with("Front Door"), "front door reports locked")
	front.interact(player)
	_check(not bool(GameState.get_flag("door_unlocked_front")), "locked door stays locked without key")

	# pickups
	var key := home.get_node("PickupKey")
	key.interact(player)
	_check(GameState.has_item("front_door_key"), "key added to inventory")
	_check(bool(GameState.get_flag("picked_front_door_key")), "key pickup flag set")

	# note / flashlight / batteries + combine
	home.get_node("PickupNote").interact(player)
	home.get_node("PickupFlashlight").interact(player)
	home.get_node("PickupBatteries").interact(player)
	_check(GameState.combine("flashlight", "batteries"), "flashlight + batteries combine")
	_check(GameState.has_item("working_flashlight"), "combined item present")
	_check(not GameState.has_item("flashlight") and not GameState.has_item("batteries"), "ingredients consumed")

	# unlock + open front door
	_check(front.get_interact_prompt(player) == "Unlock front door", "front door prompts unlock with key")
	front.interact(player)
	_check(bool(GameState.get_flag("door_unlocked_front")), "front door unlocked")
	_check(bool(GameState.get_flag("door_open_front")), "front door opened")
	_check(not GameState.has_item("front_door_key"), "key consumed on unlock")

	# sliding door animates and sets flag
	var slide_a := home.get_node("RoomSlideA")
	var before: Vector3 = home.get_node("Apartment/slide_room_a").position
	slide_a.interact(player)
	_check(bool(GameState.get_flag("door_open_room_a")), "sliding door flag set")
	for i in 90:
		await get_tree().process_frame
	var after: Vector3 = home.get_node("Apartment/slide_room_a").position
	_check(after.distance_to(before) > 0.3, "sliding door moved (%.2f -> %.2f)" % [before.x, after.x])

	# exit trigger -> checkpoint save
	var exit_trigger := home.get_node("ExitTrigger")
	exit_trigger._on_body_entered(player)
	_check(bool(GameState.get_flag("reached_street")), "street checkpoint flag set")
	_check(FileAccess.file_exists(GameState.SAVE_PATH), "save file written")

	# reload the save into fresh state
	GameState.inventory.clear()
	GameState.flags.clear()
	_check(GameState.load_game(), "save file loads")
	_check(GameState.has_item("working_flashlight"), "inventory restored from save")
	_check(bool(GameState.get_flag("door_unlocked_front")), "flags restored from save")
	_check(bool(GameState.get_flag("reached_street")), "checkpoint flag restored")

	print("M2 TEST RESULT: %s" % ("PASS" if _failed == 0 else "FAIL (%d)" % _failed))
	get_tree().quit(0 if _failed == 0 else 1)


var _failed := 0


func _check(cond: bool, label: String) -> void:
	if cond:
		print("  ok  - ", label)
	else:
		_failed += 1
		push_error("FAIL - " + label)
		print("  FAIL - ", label)
