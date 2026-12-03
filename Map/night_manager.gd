# Controls the shift countdown, story intros, scheduled mid-shift spawns, lighting, and night conclusion
# Ends the shift when Night_Time expires and runs the in-bar after-night summary before transitioning
class_name NightManager
extends Node

signal shift_started
signal shift_ended
signal night_concluded

const SUMMARY_FF_SCOPE := "afternight_summary"
const SHARK_RESOURCE_PATH := "res://NPC/Resources/shark.tres"
const SCENE_TRANSITION_FADE_IN := 0.85
const FAIL_STORY_SCRIPT := preload("res://UI/Starting/fail_story.gd")
const SHARK_SPOTLIGHT_ENERGY := 3.5
const SHARK_SPOTLIGHT_SWITCH_DURATION := 0.08

const TOOL_UNLOCK_NIGHTS := { # fallback night thresholds for tool unlocks
	"hand": 1,
	"knife": 2,
}

@export var dusk_start_seconds: float = 0.0
@export var dusk_end_seconds: float = 60.0
@export var night_hdri_energy: float = 0.025
@export var night_sun_pitch_degrees: float = 45.0
@export var night_fog_albedo: Color = Color(0.04, 0.06, 0.12, 1.0)

var main_root: Node3D
var night_timer: Timer
var world_environment: WorldEnvironment
var sun: DirectionalLight3D

var initial_sun_transform: Transform3D
var initial_sun_energy: float = 1.5
var initial_hdri_energy: float = 0.5
var initial_fog_albedo: Color = Color(0.984, 0.741, 0.0, 1.0)
var sky_material: PanoramaSkyMaterial

var is_shift_active: bool = false # true while shift timer is counting down
var is_shift_ended: bool = false # true after shift timer hits zero
var is_night_concluded: bool = false # guards against double scene transition

var _during_night_queue: Array[Dictionary] = [] # scheduled NPCs sorted by trigger_time
var _after_night_started: bool = false
var _is_transitioning_out: bool = false
var _shark_npc: Base_NPC = null

static func _get_player_stats() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree and tree.root:
		return tree.root.get_node_or_null("PlayerStats")
	return null

static func get_tool_unlock_night(tool_id: String) -> int:
	var clean_id := tool_id.to_lower().strip_edges()
	var stats := _get_player_stats()
	if is_instance_valid(stats) and stats.has_method("get_ingredient_unlock_night"):
		return int(stats.get_ingredient_unlock_night(clean_id))
	return int(TOOL_UNLOCK_NIGHTS.get(clean_id, 0))

static func unlock_tools_for_night(night_number: int) -> void:
	var stats := _get_player_stats()
	if not is_instance_valid(stats) or not stats.has_method("unlock_tool"):
		return
	if night_number >= 1:
		stats.unlock_tool("hand")
	if night_number >= 2:
		stats.unlock_tool("knife")

# Binds scene timer and lighting nodes and unlocks tools for the current night
func setup(timer_node: Timer, env_node: WorldEnvironment, sun_node: DirectionalLight3D, host_root: Node3D = null) -> void:
	main_root = host_root if is_instance_valid(host_root) else (GameState.main_node if is_instance_valid(GameState.main_node) else (get_parent() as Node3D))
	night_timer = timer_node
	if night_timer:
		night_timer.wait_time = GameState.night_duration
	world_environment = env_node
	sun = sun_node
	is_shift_active = false
	is_shift_ended = false
	is_night_concluded = false
	_after_night_started = false
	_is_transitioning_out = false
	_shark_npc = null
	_during_night_queue.clear()
	CooldownManager.clear_group("shift")
	unlock_tools_for_night(GameState.night)
	_setup_lighting()
	if night_timer and not night_timer.timeout.is_connected(_on_night_timer_timeout):
		night_timer.timeout.connect(_on_night_timer_timeout)
	if not shift_started.is_connected(_on_shift_started_internal):
		shift_started.connect(_on_shift_started_internal)
	if not shift_ended.is_connected(_on_shift_ended_internal):
		shift_ended.connect(_on_shift_ended_internal)

func _exit_tree() -> void:
	FastForward.end_scope(SUMMARY_FF_SCOPE)

func _get_main_root() -> Node3D:
	if is_instance_valid(main_root):
		return main_root
	if is_instance_valid(GameState.main_node):
		return GameState.main_node
	return get_parent() as Node3D

func _process(_delta: float) -> void:
	if is_shift_active and night_timer and GameState.gameplay_ui:
		GameState.gameplay_ui._change_time(night_timer.time_left)
	_check_during_night_spawns()
	update_day_night_cycle()

func _setup_lighting() -> void:
	if sun:
		initial_sun_transform = sun.transform
		initial_sun_energy = sun.light_energy
	if world_environment and world_environment.environment:
		world_environment.environment = world_environment.environment.duplicate()
		world_environment.set_meta("original_env", world_environment.environment)
		initial_fog_albedo = world_environment.environment.volumetric_fog_albedo
		if world_environment.environment.sky:
			world_environment.environment.sky = world_environment.environment.sky.duplicate()
			var mat = world_environment.environment.sky.sky_material
			if mat is PanoramaSkyMaterial:
				sky_material = mat.duplicate()
				world_environment.environment.sky.sky_material = sky_material
				initial_hdri_energy = sky_material.energy_multiplier

# Runs story setup and starts the shift immediately unless a story beat pauses it
func setup_night_shift(host_root: Node3D) -> void:
	if is_instance_valid(host_root):
		main_root = host_root
	unlock_tools_for_night(GameState.night)
	if GameState.gameplay_ui:
		GameState.gameplay_ui.set_shift_hud_visible(false)
	_configure_night_story(host_root)
	if not GameState.special_state and not GameState.night_paused:
		start_night_shift()

func start_night_shift() -> void:
	var active_quota: float = GameState.get_night_quota(GameState.night)
	start_shift(GameState.night_duration, active_quota)

# Checks GameState scheduled_npcs and hardcoded story nights before starting the timer
func _configure_night_story(host_root: Node3D) -> void:
	# Check scheduled before-night npcs
	var before_npcs: Array[Dictionary] = []
	for entry in GameState.scheduled_npcs:
		if entry.get("night") == GameState.night and float(entry.get("trigger_time", 0.0)) <= 0.0:
			before_npcs.append(entry)

	# Story nights
	match GameState.night:
		1:
			if GameState.is_retrying_night or GameState.restarts_left < GameState.MAX_RESTARTS:
				_clean_tutorial_keys(host_root)
				GameState.special_state = false
				GameState.night_paused = false
			else:
				if GameState.seat_manager:
					GameState.seat_manager.spawn_customer("res://NPC/Resources/shark.tres", 180.0, "tutorial_walk")
				GameState.special_state = true
				GameState.pause_night()
				if GameState.gameplay_ui and GameState.gameplay_ui.has_method("start_tutorial"):
					GameState.gameplay_ui.start_tutorial(host_root.get_node_or_null("Keys"))
		2:
			_clean_tutorial_keys(host_root)
			if GameState.seat_manager:
				GameState.seat_manager.spawn_customer("res://NPC/Resources/Victoria.tres", 180.0, "tutorial_knife")
			GameState.special_state = true
			GameState.pause_night()
		_:
			_clean_tutorial_keys(host_root)
			match PlayerStats.last_night_ingredient:
				"Mag":
					var custom_balloon = load("res://addons/dialogue_manager/example_balloon/main_balloon.tscn")
					var dialogue_resource = load("res://NPC/Dialogue/Frederick.dialogue")
					var speaking_title = "Tutorial"
					DialogueManager.show_dialogue_balloon_scene(custom_balloon, dialogue_resource, speaking_title, [self])
					GameState.seat_manager.spawn_customer("res://NPC/Resources/frederick.tres", 180.0, "Tutorial_Mag")
					GameState.special_state = true
					GameState.pause_night()
				"Fishing_Rod":
					GameState.seat_manager.spawn_customer("res://NPC/Resources/fish.tres", 180.0, "Tutorial_Fish")
					GameState.special_state = true
					GameState.pause_night()
				_:
					if not before_npcs.is_empty():
						for item in before_npcs:
							if GameState.seat_manager:
								GameState.seat_manager.spawn_customer(item.get("source"), float(item.get("patience", 90.0)), str(item.get("dialogue_title", "start")))
						GameState.special_state = true
						GameState.pause_night()
					else:
						GameState.special_state = false
						GameState.night_paused = false

func _loan_shark_end_story():
	var before_npcs: Array[Dictionary] = []
	for entry in GameState.scheduled_npcs:
		if entry.get("night") == GameState.night and float(entry.get("trigger_time", 0.0)) <= 0.0:
			before_npcs.append(entry)

	# Story nights
	match GameState.night:
		2:
			if GameState.seat_manager:
				GameState.seat_manager.spawn_customer("res://NPC/Resources/shark.tres", 180.0, "night_2_introduction")
			GameState.special_state = true
			GameState.pause_night()
		_:
			resume_shift()


func _clean_tutorial_keys(host_root: Node3D) -> void:
	if not is_instance_valid(host_root):
		return
	var keys_node := host_root.get_node_or_null("Keys")
	if keys_node:
		keys_node.queue_free()

# Starts the shift timer shows HUD elements and emits shift_started so SeatManager spawns customers
func start_shift(duration: float, quota: float) -> void:
	is_shift_active = true
	is_shift_ended = false
	is_night_concluded = false
	GameState.night_paused = false
	GameState.special_state = false
	CooldownManager.clear_group("shift")
	if is_instance_valid(GameState.jukebox_manager):
		GameState.jukebox_manager.reset_for_shift()

	# Prepare during-night npcs
	_during_night_queue.clear()
	for entry in GameState.scheduled_npcs:
		if entry.get("night") == GameState.night and float(entry.get("trigger_time", 0.0)) > 0.0:
			_during_night_queue.append(entry)
	_during_night_queue.sort_custom(func(a, b): return float(a.get("trigger_time", 0.0)) < float(b.get("trigger_time", 0.0)))

	if GameState.gameplay_ui:
		GameState.gameplay_ui.set_shift_hud_visible(true)
		GameState.gameplay_ui._update_quota(quota)
		GameState.gameplay_ui._update_night_display(GameState.night)
		GameState.gameplay_ui._night_title_popup()
		if GameState.gameplay_ui.has_method("_set_max_time"):
			GameState.gameplay_ui._set_max_time(duration)
	if night_timer:
		night_timer.wait_time = duration
		night_timer.start()
	shift_started.emit()

# Spawns queued mid shift story NPCs once elapsed shift seconds pass their trigger_time
func _check_during_night_spawns() -> void:
	if not is_shift_active or is_shift_ended or GameState.night_paused or _during_night_queue.is_empty():
		return
	if not night_timer or night_timer.is_stopped():
		return
	var elapsed: float = night_timer.wait_time - night_timer.time_left
	if float(_during_night_queue[0].get("trigger_time", 0.0)) <= elapsed:
		if GameState.seat_manager and GameState.seat_manager.get_empty_seat_count() > 0:
			var entry: Dictionary = _during_night_queue.pop_front()
			GameState.seat_manager.spawn_customer(entry.get("source"), float(entry.get("patience", 90.0)), str(entry.get("dialogue_title", "start")))

func pause_shift() -> void:
	GameState.night_paused = true
	if night_timer and not night_timer.is_stopped():
		night_timer.paused = true

func resume_shift() -> void:
	GameState.night_paused = false
	if night_timer:
		if night_timer.is_stopped():
			night_timer.start()
		else:
			night_timer.paused = false

# Stops shift spawning and checks if the bar is already empty
func end_shift() -> void:
	is_shift_active = false
	is_shift_ended = true
	_during_night_queue.clear()
	if night_timer and not night_timer.is_stopped():
		night_timer.stop()
	shift_ended.emit()

# interpolates sun across the shift
func update_day_night_cycle() -> void:
	if not night_timer or night_timer.is_stopped() or night_timer.paused or not sun:
		return
	var elapsed: float = night_timer.wait_time - night_timer.time_left
	var raw_progress: float = (elapsed - dusk_start_seconds) / maxf(dusk_end_seconds - dusk_start_seconds, 0.001)
	var smooth_weight: float = smoothstep(0.0, 1.0, clampf(raw_progress, 0.0, 1.0))

	# rotate sun downward and fade out sunlight
	var pitch_offset: Basis = Basis(Vector3.RIGHT, deg_to_rad(night_sun_pitch_degrees * smooth_weight))
	sun.transform.basis = initial_sun_transform.basis * pitch_offset
	sun.light_energy = lerpf(initial_sun_energy, 0.0, smooth_weight)
	sun.visible = sun.light_energy > 0.001

	if sky_material:
		sky_material.energy_multiplier = lerpf(initial_hdri_energy, night_hdri_energy, smooth_weight)
	if world_environment and world_environment.environment:
		world_environment.environment.volumetric_fog_albedo = initial_fog_albedo.lerp(night_fog_albedo, smooth_weight)

func _on_night_timer_timeout() -> void:
	is_shift_active = false
	is_shift_ended = true
	_during_night_queue.clear()
	shift_ended.emit()

func _on_shift_started_internal() -> void:
	if GameState.seat_manager:
		GameState.seat_manager.start_spawning()

func _on_shift_ended_internal() -> void:
	if GameState.seat_manager:
		GameState.seat_manager.stop_spawning()
		check_night_concluded(GameState.seat_manager.is_completely_empty())

# Triggers the after-night Loan Shark summary once the shift ends and all seats are empty
func check_night_concluded(all_seats_empty: bool) -> void:
	if not is_shift_ended or not all_seats_empty or not GameState.can_end_night or GameState.night_paused or is_night_concluded:
		return
	is_night_concluded = true
	night_concluded.emit()
	conclude_night()

# Starts the after-night summary inside Main3D (or falls back to afternight scene)
func conclude_night() -> void:
	var root := _get_main_root()
	if is_instance_valid(root) and is_instance_valid(root.get_node_or_null("SummaryMenuMarker/SummaryViewport")):
		start_after_night_summary()
		return

	if is_instance_valid(root):
		var anim: AnimationPlayer = root.get_node_or_null("AnimationPlayer")
		if anim:
			anim.play_backwards("opening")
		var bar_setting = root.get_node_or_null("BarSetting")
		if bar_setting and bar_setting.has_method("_spotlight_dim"):
			bar_setting._spotlight_dim()
		var counter_spot = root.get_node_or_null("Coutner/SpotLight3D")
		if counter_spot and is_inside_tree():
			var tween: Tween = create_tween()
			tween.tween_property(counter_spot, "light_energy", 0.0, 0.5)

	if is_inside_tree():
		await get_tree().create_timer(1.5).timeout
	Transition._changing_scene("res://UI/After_night/afternight.tscn", Transition.TransitionType.FADE, Transition.TransitionType.FADE, 0.6, SCENE_TRANSITION_FADE_IN)

func start_after_night_summary() -> void:
	if _after_night_started or not is_inside_tree():
		return
	_after_night_started = true

	while is_inside_tree() and (
		(GameState.minigame_host and GameState.minigame_host.is_minigame_active)
		or ShakerMinigame.active
	):
		await get_tree().process_frame
	if not is_inside_tree():
		return

	GameState.after_night_locked = true
	MusicPlayer.play_afternight()

	if PourStreamVisual.is_pour_session_active():
		PourStreamVisual.end_pour_session()

	if is_instance_valid(Ingredients.active_dragging_item):
		var drag_item := Ingredients.active_dragging_item
		drag_item._is_pointer_pressed = false
		drag_item.is_balls_dragging = false
		drag_item.on_drop_failed()

	var player_node := GameState.player
	if is_instance_valid(player_node):
		if "in_game" in player_node and player_node.in_game and player_node.has_method("_out_of_game"):
			await player_node._out_of_game()
			if not is_inside_tree():
				return
		if player_node.has_method("_change_tool"):
			player_node._change_tool("hand")

	if is_instance_valid(GameState.gameplay_ui):
		if GameState.gameplay_ui.has_method("_in_down_minigame"):
			GameState.gameplay_ui._in_down_minigame()
		if GameState.gameplay_ui.has_method("set_shift_hud_visible"):
			GameState.gameplay_ui.set_shift_hud_visible(false)
		var tc := GameState.gameplay_ui.get_node_or_null("ToolCircle") as Control
		if is_instance_valid(tc):
			tc.hide()

	_dim_all_lights_except_shark()

	var cam_rig: Camera = player_node.get("camera_rig") as Camera if is_instance_valid(player_node) else null
	if is_instance_valid(cam_rig) and cam_rig.has_method("move_to_seat_for_after_night"):
		await cam_rig.move_to_seat_for_after_night(2, 0.55)
		if not is_inside_tree():
			return

	if GameState.seat_manager:
		_shark_npc = GameState.seat_manager.spawn_customer_at_seat(
			2,
			SHARK_RESOURCE_PATH,
			180.0,
			"afternight_1",
			"NONE",
			false
		)
	if is_instance_valid(_shark_npc):
		_shark_npc.disable_patience = true
		if _shark_npc.patience_timer:
			_shark_npc.patience_timer.stop()
		_shark_npc._dialouge_paused_patience = -1.0
		var p_sprite := _shark_npc.get_node_or_null("Sprite3D") as Node3D
		if is_instance_valid(p_sprite):
			p_sprite.hide()

	await get_tree().create_timer(0.8).timeout
	if not is_inside_tree():
		return

	await _turn_on_shark_spotlight()
	if not is_inside_tree():
		return

	if is_instance_valid(cam_rig) and is_instance_valid(_shark_npc) and cam_rig.has_method("focus_on_npc_face"):
		var face_pos := _shark_npc.global_position + Vector3(0.0, 0.14, 0.0)
		if _shark_npc.has_method("_get_sprite_top_local_y"):
			var top_world := float(_shark_npc._get_sprite_top_local_y()) * absf(_shark_npc.scale.y)
			if top_world > 0.05:
				face_pos = _shark_npc.global_position + Vector3(0.0, top_world * 0.36, 0.0)
		var face_tween: Tween = cam_rig.focus_on_npc_face(face_pos, 58.0, 0.85, 0.65)
		if is_instance_valid(face_tween):
			await face_tween.finished
			if not is_inside_tree():
				return

	if is_instance_valid(_shark_npc) and _shark_npc.has_method("talk"):
		_shark_npc.talk()

func _dim_all_lights_except_shark() -> void:
	var root := _get_main_root()
	if not is_instance_valid(root):
		return

	var bar_setting := root.get_node_or_null("BarSetting")
	if is_instance_valid(bar_setting) and bar_setting.has_method("_spotlight_dim"):
		bar_setting._spotlight_dim()

	var tween := create_tween().set_parallel(true)
	var has_tweener := false

	var counter_spot := root.get_node_or_null("Coutner/SpotLight3D") as Light3D
	if is_instance_valid(counter_spot):
		tween.tween_property(counter_spot, "light_energy", 0.0, 0.6)
		has_tweener = true

	if is_instance_valid(sun):
		tween.tween_property(sun, "light_energy", 0.0, 0.6)
		has_tweener = true

	if is_instance_valid(world_environment) and world_environment.environment:
		tween.tween_property(world_environment.environment, "background_energy_multiplier", 0.03, 0.6)
		if world_environment.environment.sky and world_environment.environment.sky.sky_material is PanoramaSkyMaterial:
			tween.tween_property(world_environment.environment.sky.sky_material, "energy_multiplier", 0.02, 0.6)
		has_tweener = true

	var shark_spotlight := root.get_node_or_null("SharkSpotLight") as SpotLight3D
	if is_instance_valid(shark_spotlight):
		shark_spotlight.light_energy = 0.0
		shark_spotlight.visible = false

	if not has_tweener:
		tween.kill()

func _turn_on_shark_spotlight() -> void:
	var root := _get_main_root()
	var shark_spotlight := root.get_node_or_null("SharkSpotLight") as SpotLight3D if is_instance_valid(root) else null
	var light_emitter: Node3D = shark_spotlight if is_instance_valid(shark_spotlight) else _shark_npc
	GameState.play_sfx("play_light_switch", light_emitter)
	if not is_instance_valid(shark_spotlight):
		return
	shark_spotlight.visible = true
	shark_spotlight.light_energy = 0.0
	var tween := create_tween()
	tween.tween_property(shark_spotlight, "light_energy", SHARK_SPOTLIGHT_ENERGY, SHARK_SPOTLIGHT_SWITCH_DURATION)
	await tween.finished

func _check_money() -> void:
	if not is_inside_tree():
		return
	var root := _get_main_root()
	if not is_instance_valid(root):
		return

	FastForward.begin_scope(SUMMARY_FF_SCOPE, {
		"duration": 0.25,
		"allow_when_dialogue_open": true,
		"priority": 50,
	})
	var after_night_menu := root.get_node_or_null("SummaryMenuMarker/SummaryViewport/SubViewport/AfterNightMenu") as Control
	if is_instance_valid(after_night_menu) and after_night_menu.has_method("prepare_receipt_paper"):
		after_night_menu.prepare_receipt_paper()

	var summary_viewport := root.get_node_or_null("SummaryMenuMarker/SummaryViewport") as Sprite3D
	if is_instance_valid(summary_viewport):
		summary_viewport.modulate.a = 0.0
		summary_viewport.visible = true
		var vp_tween := create_tween()
		vp_tween.tween_property(summary_viewport, "modulate:a", 1.0, 0.35)
		FastForward.track_tween(vp_tween, 0.35, SUMMARY_FF_SCOPE)

	var player_node := GameState.player
	var cam_rig: Camera = player_node.get("camera_rig") as Camera if is_instance_valid(player_node) else null
	var summary_camera_marker := root.get_node_or_null("SummaryCameraMarker") as Marker3D
	if is_instance_valid(cam_rig) and is_instance_valid(summary_camera_marker) and cam_rig.has_method("focus_on_summary"):
		var cam_tween: Tween = cam_rig.focus_on_summary(summary_camera_marker, 1.05)
		if is_instance_valid(cam_tween):
			FastForward.track_tween(cam_tween, 1.05, SUMMARY_FF_SCOPE)
			await cam_tween.finished
			if not is_inside_tree():
				FastForward.end_scope(SUMMARY_FF_SCOPE)
				return

	if is_instance_valid(after_night_menu) and after_night_menu.has_method("_display_recipt"):
		await after_night_menu._display_recipt()
	FastForward.end_scope(SUMMARY_FF_SCOPE)

func _begin_scene_transition(
	scene_path: String,
	start_type: int = Transition.TransitionType.FADE,
	end_type: int = Transition.TransitionType.FADE
) -> void:
	if _is_transitioning_out or not is_inside_tree():
		return
	_is_transitioning_out = true
	if is_instance_valid(_shark_npc):
		_shark_npc.can_talk = false
	Transition._changing_scene(scene_path, start_type, end_type, 0.6, SCENE_TRANSITION_FADE_IN)

func _setup_shop_scene() -> void:
	PlayerStats.last_night_ingredient = ""
	_begin_scene_transition("res://UI/After_night/afternight.tscn", Transition.TransitionType.FADE, Transition.TransitionType.FADE)

func _close_light_bar() -> void:
	if not is_inside_tree():
		return
	var root := _get_main_root()
	if not is_instance_valid(root):
		return
	if is_instance_valid(_shark_npc):
		_shark_npc.can_talk = false
	var summary_viewport := root.get_node_or_null("SummaryMenuMarker/SummaryViewport") as Sprite3D
	var shark_spotlight := root.get_node_or_null("SharkSpotLight") as SpotLight3D
	var tween := create_tween().set_parallel(true)
	var has_tweener := false
	if is_instance_valid(summary_viewport) and summary_viewport.visible:
		tween.tween_property(summary_viewport, "modulate:a", 0.0, 0.4)
		has_tweener = true
	if is_instance_valid(shark_spotlight):
		tween.tween_property(shark_spotlight, "light_energy", 0.0, 0.5)
		has_tweener = true
	if is_instance_valid(world_environment) and world_environment.environment:
		tween.tween_property(world_environment.environment, "background_energy_multiplier", 0.0, 0.5)
		has_tweener = true
	if has_tweener:
		await tween.finished
	else:
		tween.kill()
	if is_instance_valid(summary_viewport):
		summary_viewport.visible = false

func _reset_night() -> void:
	if _is_transitioning_out or not is_inside_tree():
		return
	if GameState.use_restart():
		_is_transitioning_out = true
		if is_instance_valid(_shark_npc):
			_shark_npc.can_talk = false
		GameState.restart_current_night()
	else:
		_is_transitioning_out = true
		if is_instance_valid(_shark_npc):
			_shark_npc.can_talk = false
		var cutscene := FAIL_STORY_SCRIPT.new()
		var host := _get_main_root()
		if is_instance_valid(host):
			host.add_child(cutscene)
		else:
			add_child(cutscene)
		await cutscene.play_cutscene()
		if not is_inside_tree():
			return
		GameState.reset_game()
		Transition._changing_scene("res://UI/Starting/Starting_screen.tscn", Transition.TransitionType.SUDDEN, Transition.TransitionType.FADE, 0.6, SCENE_TRANSITION_FADE_IN)