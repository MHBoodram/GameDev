# Runs minigames (period game)
# Locking/unlocking normal gameplay UI/inputs
# Routes minigames outputs back into appropraite places
class_name MinigameHost
extends Node

signal minigame_started(game_name: String)
signal minigame_finished(game_name: String, result: Variant)

const BLOOD_GAME_SCENE := preload("res://Player/Drink/Minigame/Blood/BloodMinigame.tscn")
const LEMON_GAME_SCENE := preload("res://Player/Drink/Minigame/Lemon/LemonMinigame.tscn")
const ICE_GAME_SCENE := preload("res://Player/Drink/Minigame/Ice/IceMinigame.tscn")
const FISHING_GAME_SCENE := preload("res://Player/Drink/Minigame/Fishing/FishingMinigame.tscn")

var is_minigame_active: bool = false
var current_minigame_instance: Node = null

func start_blood_minigame(host_parent: Node, player_node: Node3D) -> void:
	if is_minigame_active:
		return

	is_minigame_active = true
	_lock_player_and_ui(player_node, true)

	var game_instance := BLOOD_GAME_SCENE.instantiate()
	current_minigame_instance = game_instance
	host_parent.add_child(game_instance)
	minigame_started.emit("blood")

	game_instance.tree_exited.connect(func():
		is_minigame_active = false
		current_minigame_instance = null
		_lock_player_and_ui(player_node, false)
		minigame_finished.emit("blood", null)
	, CONNECT_ONE_SHOT)

func start_lemon_minigame(host_parent: Node, player_node: Node3D, garnish_item: GarnishItem) -> void:
	_start_garnish_slice_minigame(LEMON_GAME_SCENE, "lemon", host_parent, player_node, garnish_item, true)

func start_ice_minigame(host_parent: Node, player_node: Node3D, garnish_item: GarnishItem) -> void:
	_start_garnish_slice_minigame(ICE_GAME_SCENE, "ice", host_parent, player_node, garnish_item, false)

func start_fishing_minigame(host_parent: Node, player_node: Node3D, on_finished: Callable = Callable()) -> void:
	if is_minigame_active or not is_instance_valid(host_parent):
		return

	is_minigame_active = true
	_lock_player_and_ui(player_node, true)

	var game_instance := FISHING_GAME_SCENE.instantiate()
	current_minigame_instance = game_instance
	host_parent.add_child(game_instance)
	minigame_started.emit("fishing")

	var result_box := {"result": "cancelled"}
	if game_instance.has_signal("finished"):
		game_instance.finished.connect(func(res: String) -> void:
			result_box["result"] = res
		, CONNECT_ONE_SHOT)

	game_instance.tree_exited.connect(func() -> void:
		is_minigame_active = false
		current_minigame_instance = null
		_lock_player_and_ui(player_node, false)

		var final_result := str(result_box["result"])
		if on_finished.is_valid():
			on_finished.call(final_result)
		minigame_finished.emit("fishing", final_result)
	, CONNECT_ONE_SHOT)

func _start_garnish_slice_minigame(
	game_scene: PackedScene,
	game_name: String,
	host_parent: Node,
	player_node: Node3D,
	garnish_item: GarnishItem,
	spawn_split_duplicate: bool
) -> void:
	if is_minigame_active or not is_instance_valid(garnish_item):
		return
	if not is_instance_valid(host_parent):
		return

	var target_id := garnish_item.garnish_id
	var next_var := GarnishDefinitions.get_next_cut_variation(target_id)
	if next_var == "":
		return

	is_minigame_active = true
	_lock_player_and_ui(player_node, true)

	var game_instance := game_scene.instantiate()
	if game_instance.has_method("setup"):
		game_instance.setup(target_id)
	current_minigame_instance = game_instance
	host_parent.add_child(game_instance)
	minigame_started.emit(game_name)

	var result_box := {"result": "cancelled"}
	if game_instance.has_signal("finished"):
		game_instance.finished.connect(func(res: String) -> void:
			result_box["result"] = res
		, CONNECT_ONE_SHOT)

	game_instance.tree_exited.connect(func() -> void:
		is_minigame_active = false
		current_minigame_instance = null
		_lock_player_and_ui(player_node, false)

		var final_result := str(result_box["result"])
		if is_instance_valid(garnish_item):
			if final_result == "success":
				garnish_item.apply_slice_result(next_var, spawn_split_duplicate)
			elif final_result == "wasted":
				garnish_item.waste_and_remove()

		minigame_finished.emit(game_name, final_result)
	, CONNECT_ONE_SHOT)

func get_blood_bottle(search_root: Node = null) -> Node:
	if GameState.shelf_manager:
		var b = GameState.shelf_manager.get_bottle("blood")
		if b:
			return b
	if is_instance_valid(search_root):
		var direct = search_root.get_node_or_null("blood")
		if direct:
			return direct
	return null

func add_blood_to_bottle(search_root: Node, amount: float) -> void:
	if GameState.shelf_manager:
		GameState.shelf_manager.add_liquid_to_bottle("blood", amount)
		return
	var bottle := get_blood_bottle(search_root)
	if bottle and bottle.has_method("_add_liquid"):
		bottle._add_liquid(amount)

func _lock_player_and_ui(player_node: Node3D, lock: bool) -> void:
	if player_node and "in_game" in player_node:
		player_node.in_game = lock
	if GameState.gameplay_ui:
		if lock and GameState.gameplay_ui.has_method("_in_down_minigame"):
			GameState.gameplay_ui._in_down_minigame()
		elif not lock and GameState.gameplay_ui.has_method("_out_down_minigame"):
			GameState.gameplay_ui._out_down_minigame()
