# Tracks overall run (night, quotas, restarts)
# Calls:
# player - Node3D player controller
# main_node - Root Main3D scene
# gameplay_ui - HUD CanvasLayer
# night_manager - Night backend ex. lighting
# seat_manager - Customer seating, receipts, drink serving
# shelf_manager - Unlocked ingredients on shelves
# minigame_host - Minigames and rewards
extends Node

const PAUSE_MENU_SCENE := preload("res://UI/Gameplay_ui/PauseMenu.tscn")
const DEBUG_MENU_SCENE := preload("res://UI/Gameplay_ui/Debug_Menu.tscn")

var seat1_order: Array = [] # active DrinkOrder list for seat 1
var seat2_order: Array = [] # active DrinkOrder list for seat 2
var seat3_order: Array = [] # active DrinkOrder list for seat 3
var night: int = 1 # current night index starting at 1
var max_nights: int = 7 # final night of a standard run
var night_duration: float = 180.0 # length of each shift in seconds
var restarts_left: int = 3
const MAX_RESTARTS: int = 3
const BASE_QUOTA: float = 100.0 # night 1 quota before quadratic scaling
var current_quota: float = 100.0

var player: Node3D # active Player or AfterNightPlayer node
var main_node: Node3D # root node of the current 3D scene
var gameplay_ui: CanvasLayer # active HUD CanvasLayer
var pause_menu: CanvasLayer
var debug_menu: CanvasLayer

# Subsystems
var night_manager: NightManager # controls shift timer and story setup
var seat_manager: SeatManager # controls customer spawning and seating
var shelf_manager: BarShelfManager # spawns unlocked bottles and garnishes
var minigame_host: MinigameHost # launches blood lemon ice and fishing minigames

var special_state: bool = true # blocks random spawns during story intros
var night_paused: bool = false # freezes shift timer and customer patience
var can_end_night: bool = true # dialogue can set false via hold_night_end
var after_night_locked: bool = false # locks player movement during Main3D after-night summary
var is_dialogue_open: bool = false
var character_talking: Node3D #Changed for Afternight

var jukebox_manager: JukeboxManager


var story_flags: Dictionary = {} # persistent flags read by dialogue or scripts
var scheduled_npcs: Array[Dictionary] = [] # queued story spawns for specific nights
var _night_start_story_snapshot: Dictionary = {}
var _is_restarting_night: bool = false
var is_retrying_night: bool = false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	InkTheme.install(self)
	TextIcons.install(self)
	FastForward.install(self)
	CooldownManager.install(self)
	TooltipManager.install(self)
	_setup_global_menus()

func _setup_global_menus() -> void:
	if not is_instance_valid(debug_menu):
		debug_menu = DEBUG_MENU_SCENE.instantiate()
		debug_menu.process_mode = Node.PROCESS_MODE_ALWAYS
		debug_menu.layer = 205
		debug_menu.visible = false
		add_child(debug_menu)

	if not is_instance_valid(pause_menu):
		pause_menu = PAUSE_MENU_SCENE.instantiate()
		pause_menu.layer = 200
		var pause_hand := pause_menu.get_node_or_null("Hand") as CanvasLayer
		if pause_hand:
			pause_hand.layer = 201
		add_child(pause_menu)

func is_in_main_menu() -> bool:
	var tree := get_tree()
	if not tree or not is_instance_valid(tree.current_scene):
		return false
	var scene_path := tree.current_scene.scene_file_path
	if scene_path == "res://UI/Starting/Starting_screen.tscn" or scene_path == "res://UI/Starting/StartMenu.tscn":
		return true
	var scene_name := str(tree.current_scene.name)
	return scene_name == "StartingScreen" or scene_name == "StartMenu"

func _input(event: InputEvent) -> void:
	if SettingState.waiting_keybind:
		return
	if is_in_main_menu():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_QUOTELEFT or event.physical_keycode == KEY_QUOTELEFT or event.keycode == KEY_ASCIITILDE:
			toggle_debug_menu()
			get_viewport().set_input_as_handled()

func toggle_debug_menu() -> void:
	if not is_instance_valid(debug_menu):
		return
	if is_in_main_menu():
		debug_menu.visible = false
		return
	debug_menu.visible = not debug_menu.visible

# Resets run state back to night 1 for a fresh playthrough
func reset_game() -> void:
	Engine.time_scale = 1.0

	seat1_order = []
	seat2_order = []
	seat3_order = []
	night = 1
	restarts_left = MAX_RESTARTS
	is_retrying_night = false
	current_quota = BASE_QUOTA

	special_state = true
	night_paused = false
	can_end_night = true
	after_night_locked = false
	is_dialogue_open = false
	character_talking = null

	story_flags.clear()
	scheduled_npcs.clear()
	clear_night_start_snapshot()

	player = null
	main_node = null
	gameplay_ui = null
	night_manager = null
	seat_manager = null
	shelf_manager = null
	minigame_host = null
	jukebox_manager = null

	var tree := get_tree()
	if tree and tree.root:
		for balloon_name in ["Main_Ballon", "ExampleBalloon"]:
			var balloon := tree.root.find_child(balloon_name, true, false)
			if is_instance_valid(balloon) and not balloon.is_queued_for_deletion():
				balloon.queue_free()

	ShakerMinigame.active = false
	PourStreamVisual.end_pour_session()
	FastForward.reset_all()
	CooldownManager.clear_all()
	TooltipManager.hide_all()
	Ingredients.reset_interaction_state()
	PlayerStats.reset_for_new_game()

	if is_instance_valid(debug_menu):
		if debug_menu.has_method("reset_state"):
			debug_menu.reset_state()
		else:
			debug_menu.visible = false

func prepare_night_start() -> void:
	if _is_restarting_night:
		PlayerStats.restore_night_start_snapshot()
		_restore_night_story_snapshot()
	else:
		PlayerStats.reset_night_stats()

func save_night_start_snapshot() -> void:
	if _is_restarting_night:
		_is_restarting_night = false
		return
	PlayerStats.save_night_start_snapshot()
	_night_start_story_snapshot = {
		"story_flags": story_flags.duplicate(true),
		"scheduled_npcs": scheduled_npcs.duplicate(true),
	}

func _restore_night_story_snapshot() -> void:
	if _night_start_story_snapshot.is_empty():
		return
	story_flags = (_night_start_story_snapshot.get("story_flags", {}) as Dictionary).duplicate(true)
	var raw_sched: Variant = _night_start_story_snapshot.get("scheduled_npcs", [])
	scheduled_npcs.clear()
	if raw_sched is Array:
		for entry in raw_sched:
			if entry is Dictionary:
				scheduled_npcs.append((entry as Dictionary).duplicate(true))

func clear_night_start_snapshot() -> void:
	_is_restarting_night = false
	_night_start_story_snapshot.clear()
	PlayerStats.clear_night_start_snapshot()

func restart_current_night() -> void:
	Engine.time_scale = 1.0
	_is_restarting_night = true
	is_retrying_night = true

	PlayerStats.restore_night_start_snapshot()
	_restore_night_story_snapshot()

	seat1_order = []
	seat2_order = []
	seat3_order = []
	special_state = true
	night_paused = false
	can_end_night = true
	after_night_locked = false
	is_dialogue_open = false
	character_talking = null

	var tree := get_tree()
	if tree:
		tree.paused = false
		if tree.root:
			for balloon_name in ["Main_Ballon", "ExampleBalloon"]:
				var balloon := tree.root.find_child(balloon_name, true, false)
				if is_instance_valid(balloon) and not balloon.is_queued_for_deletion():
					balloon.queue_free()

	ShakerMinigame.active = false
	PourStreamVisual.end_pour_session()
	FastForward.reset_all()
	CooldownManager.clear_all()
	TooltipManager.hide_all()
	Ingredients.reset_interaction_state()

	if is_instance_valid(debug_menu):
		if debug_menu.has_method("reset_state"):
			debug_menu.reset_state()
		else:
			debug_menu.visible = false

	Transition._changing_scene("res://Main3D.tscn", Transition.TransitionType.SUDDEN, Transition.TransitionType.FADE, 0.0, NightManager.SCENE_TRANSITION_FADE_IN)

# Creates and wires all per scene managers for Main3D or Afternight
func register_subsystems(main: Node3D, p_player: Node3D, timer: Timer, env: WorldEnvironment, sun_node: DirectionalLight3D, counter_ref: Node3D) -> void:
	main_node = main
	player = p_player
	after_night_locked = false

	night_manager = NightManager.new()
	seat_manager = SeatManager.new()
	shelf_manager = BarShelfManager.new()
	minigame_host = MinigameHost.new()
	jukebox_manager = JukeboxManager.new()


	main.add_child(night_manager)
	main.add_child(seat_manager)
	main.add_child(shelf_manager)
	main.add_child(minigame_host)
	main.add_child(jukebox_manager)

	seat_manager.setup(main)
	night_manager.setup(timer, env, sun_node, main)
	shelf_manager.refresh_shelf_bottles(main, counter_ref)

	MusicPlayer.play_game()
	SettingState.apply_world_environment()

# Kicks off the night intro or starts customer spawning immediately
func start_night() -> void:
	if night_manager:
		night_manager.setup_night_shift(main_node)

func play_sfx(method_name: String, emitter: Variant = null) -> void:
	var tree := get_tree()
	if not tree:
		return
	var sfx := tree.root.get_node_or_null("SFXAudio")
	if sfx and sfx.has_method(method_name):
		if emitter != null:
			sfx.call(method_name, emitter)
		else:
			sfx.call(method_name)

func night_popup(_arg = null) -> void:
	if gameplay_ui and gameplay_ui.has_method("_night_title_popup"):
		gameplay_ui._night_title_popup()

# Computes the quota for any night using BASE_QUOTA * night^2
func get_night_quota(night_number: int) -> float:
	#current_quota = BASE_QUOTA * float(night_number * night_number)
	#return current_quota
	if night_number <= 1:
		return BASE_QUOTA
	var n = float(night_number)
	#var current_quota = BASE_QUOTA * n * log(n + 1.0)
	var current_quota = BASE_QUOTA + ((n - 1) * 100)
	return current_quota

func use_restart() -> bool:
	if restarts_left > 0:
		restarts_left -= 1
		return true
	return false

func reset_night_restarts() -> void:
	restarts_left = MAX_RESTARTS
	is_retrying_night = false

# Moves to the next night and unlocks any tools tied to that night
func advance_night() -> void:
	night += 1
	reset_night_restarts()
	get_night_quota(night)
	NightManager.unlock_tools_for_night(night)
	clear_night_start_snapshot()

# Pauses the shift timer and every seated customer patience timer
func pause_night() -> void:
	night_paused = true
	if night_manager:
		night_manager.pause_shift()
	if seat_manager:
		seat_manager.set_all_patience_paused(true)

# Resumes the shift timer and customer patience timers
func resume_night() -> void:
	night_paused = false
	if night_manager:
		night_manager.resume_shift()
	if seat_manager:
		seat_manager.set_all_patience_paused(false)

func hold_night_end(hold: bool = true) -> void:
	can_end_night = !hold

# Sets a branching story flag that dialogue or future nights can check
func set_story_flag(flag_name: String, value: Variant = true) -> void:
	story_flags[flag_name] = value

func get_story_flag(flag_name: String, default_value: Variant = false) -> Variant:
	return story_flags.get(flag_name, default_value)

func has_story_flag(flag_name: String) -> bool:
	return bool(story_flags.get(flag_name, false))

func clear_story_flags() -> void:
	story_flags.clear()

func _loan_spawn() -> void:
	night_manager._loan_shark_end_story()

# Queues an NPC to appear before a night when trigger_time <= 0 or mid shift when > 0
func schedule_npc(npc_source: Variant, target_night: int, trigger_time: float = 0.0, dialogue_title: String = "start", patience: float = 90.0) -> void:
	scheduled_npcs.append({
		"source": npc_source,
		"night": target_night,
		"trigger_time": trigger_time,
		"dialogue_title": dialogue_title,
		"patience": patience
	})