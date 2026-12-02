# Controls the shift countdown story intros scheduled mid shift spawns and lighting
# Ends the shift when Night_Time expires and transitions to Afternight once seats clear
class_name NightManager
extends Node

signal shift_started
signal shift_ended
signal night_concluded

const TOOL_UNLOCK_NIGHTS := { # fallback night thresholds for tool unlocks
	"hand": 1,
	"knife": 2,
}

@export var dusk_start_seconds: float = 0.0
@export var dusk_end_seconds: float = 60.0
@export var night_hdri_energy: float = 0.025
@export var night_sun_pitch_degrees: float = 45.0
@export var night_fog_albedo: Color = Color(0.04, 0.06, 0.12, 1.0)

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
func setup(timer_node: Timer, env_node: WorldEnvironment, sun_node: DirectionalLight3D) -> void:
	night_timer = timer_node
	if night_timer:
		night_timer.wait_time = GameState.night_duration
	world_environment = env_node
	sun = sun_node
	is_shift_active = false
	is_shift_ended = false
	is_night_concluded = false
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
func setup_night_shift(main_root: Node3D) -> void:
	unlock_tools_for_night(GameState.night)
	if GameState.gameplay_ui:
		GameState.gameplay_ui.set_shift_hud_visible(false)
	_configure_night_story(main_root)
	if not GameState.special_state and not GameState.night_paused:
		start_night_shift()

func start_night_shift() -> void:
	var active_quota: float = GameState.get_night_quota(GameState.night)
	start_shift(GameState.night_duration, active_quota)

# Checks GameState scheduled_npcs and hardcoded story nights before starting the timer
func _configure_night_story(main_root: Node3D) -> void:
	# Check scheduled before-night npcs
	var before_npcs: Array[Dictionary] = []
	for entry in GameState.scheduled_npcs:
		if entry.get("night") == GameState.night and float(entry.get("trigger_time", 0.0)) <= 0.0:
			before_npcs.append(entry)

	# Story nights
	match GameState.night:
		1:
			if GameState.seat_manager:
				GameState.seat_manager.spawn_customer("res://NPC/Resources/shark.tres", 180.0, "tutorial_walk")
			GameState.special_state = true
			GameState.pause_night()
			if GameState.gameplay_ui and GameState.gameplay_ui.has_method("start_tutorial"):
				GameState.gameplay_ui.start_tutorial(main_root.get_node_or_null("Keys"))
		2:
			_clean_tutorial_keys(main_root)
			if GameState.seat_manager:
				GameState.seat_manager.spawn_customer("res://NPC/Resources/shark.tres", 180.0, "night_2_introduction")
			GameState.special_state = true
			GameState.pause_night()
		_:
			_clean_tutorial_keys(main_root)
			if not before_npcs.is_empty():
				for item in before_npcs:
					if GameState.seat_manager:
						GameState.seat_manager.spawn_customer(item.get("source"), float(item.get("patience", 90.0)), str(item.get("dialogue_title", "start")))
				GameState.special_state = true
				GameState.pause_night()
			else:
				GameState.special_state = false
				GameState.night_paused = false

func _clean_tutorial_keys(main_root: Node3D) -> void:
	if not is_instance_valid(main_root):
		return
	var keys_node := main_root.get_node_or_null("Keys")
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

# Triggers the afternight transition once the shift ends and all seats are empty
func check_night_concluded(all_seats_empty: bool) -> void:
	if not is_shift_ended or not all_seats_empty or not GameState.can_end_night or GameState.night_paused or is_night_concluded:
		return
	is_night_concluded = true
	night_concluded.emit()
	conclude_night()

# Dims bar lights and switches to the afternight scene
func conclude_night() -> void:
	if is_instance_valid(GameState.main_node):
		var anim: AnimationPlayer = GameState.main_node.get_node_or_null("AnimationPlayer")
		if anim:
			anim.play_backwards("opening")
		var bar_setting = GameState.main_node.get_node_or_null("BarSetting")
		if bar_setting and bar_setting.has_method("_spotlight_dim"):
			bar_setting._spotlight_dim()
		var counter_spot = GameState.main_node.get_node_or_null("Coutner/SpotLight3D")
		if counter_spot and is_inside_tree():
			var tween: Tween = create_tween()
			tween.tween_property(counter_spot, "light_energy", 0.0, 0.5)

	if is_inside_tree():
		await get_tree().create_timer(1.5).timeout
	Transition._changing_scene("res://UI/After_night/afternight.tscn")
