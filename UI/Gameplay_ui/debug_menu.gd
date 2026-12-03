extends CanvasLayer

const BEER_CUP_SCENE := preload("res://Player/Drink/Glasses/beer_cup.tscn")
const SHOT_CUP_SCENE := preload("res://Player/Drink/Glasses/shot_cup.tscn")
const SPEED_STEPS: Array[float] = [1.0, 2.0, 4.0, 8.0]

var camera: Camera3D
var _speed_index: int = 0
var _cursor_over_debug: bool = false

@onready var box_root: ColorRect = $TextureRect
@onready var fps_label: Label = $TextureRect/VBoxContainer/HBoxContainer/Fps
@onready var skip_tutorial_btn: Button = $TextureRect/VBoxContainer/HBoxContainer/Skip_Tutorial
@onready var speed_btn: Button = $TextureRect/VBoxContainer/HBoxContainer/FlowRow/Speed
@onready var skip_time_btn: Button = $TextureRect/VBoxContainer/HBoxContainer/FlowRow/Skip_Time
@onready var end_night_btn: Button = $TextureRect/VBoxContainer/HBoxContainer/NightEndRow/End_Night
@onready var jump_night_btn: Button = $TextureRect/VBoxContainer/HBoxContainer/JumpNightRow/Jump_Night
@onready var night_option: OptionButton = $TextureRect/VBoxContainer/HBoxContainer/JumpNightRow/NightOption
@onready var serve_good_btn: Button = $TextureRect/VBoxContainer/HBoxContainer/ServeRow/Serve_Good
@onready var serve_bad_btn: Button = $TextureRect/VBoxContainer/HBoxContainer/ServeRow/Serve_Bad
@onready var spawn_cup_btn: Button = $TextureRect/VBoxContainer/HBoxContainer/CupRow/Spawn_Order_Cup
@onready var take_orders_btn: Button = $TextureRect/VBoxContainer/HBoxContainer/OrderRow/Take_Orders
@onready var low_patience_btn: Button = $TextureRect/VBoxContainer/HBoxContainer/OrderRow/Low_Patience
@onready var spawn_btn: Button = $TextureRect/VBoxContainer/HBoxContainer/HBoxContainer/Add_NPC_Specific
@onready var character_option: OptionButton = $TextureRect/VBoxContainer/HBoxContainer/HBoxContainer/OptionButton
@onready var modifier_option: OptionButton = $TextureRect/VBoxContainer/HBoxContainer/HBoxContainer/ModifierOptionButton
@onready var unlock_all_btn: Button = $TextureRect/VBoxContainer/HBoxContainer/ItemsRow/Unlock_All
@onready var refill_btn: Button = $TextureRect/VBoxContainer/HBoxContainer/ItemsRow/Refill_Bottles
@onready var blood_game_btn: Button = $TextureRect/VBoxContainer/HBoxContainer/ItemsRow/Blood_Game
@onready var unlock_tools_btn: Button = $TextureRect/VBoxContainer/HBoxContainer/UnlocksRow/Unlock_Tools
@onready var unlock_ingredients_btn: Button = $TextureRect/VBoxContainer/HBoxContainer/UnlocksRow/Unlock_Ingredients
@onready var unlock_upgrades_btn: Button = $TextureRect/VBoxContainer/HBoxContainer/UpgradesRow/Unlock_Upgrades
@onready var add_money_btn: Button = $TextureRect/VBoxContainer/HBoxContainer/MoneyRow/Add_Money
@onready var sub_money_btn: Button = $TextureRect/VBoxContainer/HBoxContainer/MoneyRow/Sub_Money
@onready var add_rep_btn: Button = $TextureRect/VBoxContainer/HBoxContainer/RepRow/Add_Rep
@onready var add_character_rep_btn: Button = $TextureRect/VBoxContainer/HBoxContainer/RepRow/Add_Species_Rep

func _ready() -> void:
	camera = get_viewport().get_camera_3d()
	_apply_ink_theme()
	_disable_focus_recursive(box_root)
	_populate_night_dropdown()
	_populate_character_dropdown()
	_populate_modifier_dropdown()

	skip_tutorial_btn.pressed.connect(_on_skip_tutorial_pressed)
	speed_btn.pressed.connect(_on_speed_pressed)
	skip_time_btn.pressed.connect(_on_skip_time_pressed)
	end_night_btn.pressed.connect(_on_end_night_pressed)
	jump_night_btn.pressed.connect(_on_jump_night_pressed)
	serve_good_btn.pressed.connect(_on_serve_good_pressed)
	serve_bad_btn.pressed.connect(_on_serve_bad_pressed)
	spawn_cup_btn.pressed.connect(_on_spawn_cup_pressed)
	take_orders_btn.pressed.connect(_on_take_orders_pressed)
	low_patience_btn.pressed.connect(_on_low_patience_pressed)
	spawn_btn.pressed.connect(_on_spawn_pressed)
	character_option.item_selected.connect(_on_character_option_selected)
	unlock_all_btn.pressed.connect(_on_unlock_all_pressed)
	refill_btn.pressed.connect(_on_refill_pressed)
	blood_game_btn.pressed.connect(_on_blood_game_pressed)
	unlock_tools_btn.pressed.connect(_on_unlock_tools_pressed)
	unlock_ingredients_btn.pressed.connect(_on_unlock_ingredients_pressed)
	unlock_upgrades_btn.pressed.connect(_on_unlock_upgrades_pressed)
	add_money_btn.pressed.connect(_on_add_money_pressed)
	sub_money_btn.pressed.connect(_on_sub_money_pressed)
	add_rep_btn.pressed.connect(_on_add_rep_pressed)
	add_character_rep_btn.pressed.connect(_on_add_character_rep_pressed)

	visibility_changed.connect(_on_visibility_changed)

func _apply_ink_theme() -> void:
	InkTheme.ensure_color_rect_paper(box_root, "cream", true)
	box_root.theme = InkTheme.get_compact_theme()
	for node in box_root.find_children("*", "Control", true, false):
		if node is OptionButton:
			(node as Control).custom_minimum_size.y = 36.0
			InkTheme.apply_button_variant(node as OptionButton, "paper", true, 18)
		elif node is CheckBox:
			(node as Control).custom_minimum_size.y = 36.0
			InkTheme.apply_check_box(node as CheckBox, 18)
		elif node is Button:
			(node as Control).custom_minimum_size.y = 36.0
			InkTheme.apply_button_variant(node as Button, "paper", true, 18)
	InkTheme.apply_button_variant(end_night_btn, "primary", true, 18)

func reset_state() -> void:
	visible = false
	_cursor_over_debug = false
	_speed_index = 0
	Engine.time_scale = 1.0
	if is_instance_valid(speed_btn):
		speed_btn.text = "Speed: 1x"
	if is_instance_valid(character_option) and character_option.item_count > 0:
		character_option.select(0)
		_update_character_rep_button_text()
	if is_instance_valid(modifier_option) and modifier_option.item_count > 0:
		modifier_option.select(0)
	if is_instance_valid(night_option):
		_populate_night_dropdown()

func _exit_tree() -> void:
	Engine.time_scale = 1.0
	if _cursor_over_debug and is_inside_tree() and not get_tree().paused:
		Input.mouse_mode = Input.MOUSE_MODE_HIDDEN

func _disable_focus_recursive(root: Node) -> void:
	if root is Control:
		(root as Control).focus_mode = Control.FOCUS_NONE
	for child in root.get_children():
		_disable_focus_recursive(child)

func _populate_night_dropdown() -> void:
	night_option.clear()
	for n in range(1, GameState.max_nights + 1):
		night_option.add_item("Night %d" % n)
		night_option.set_item_metadata(night_option.item_count - 1, n)
	var default_night := mini(GameState.night + 1, GameState.max_nights)
	night_option.select(maxi(0, default_night - 1))

func _populate_character_dropdown() -> void:
	character_option.clear()
	character_option.add_item("Random")
	character_option.set_item_metadata(0, "")
	for ch in NPCRegistry.get_all_characters():
		if not ch.can_have_reputation:
			continue
		character_option.add_item(ch.display_name)
		character_option.set_item_metadata(character_option.item_count - 1, ch.npc_id)
	character_option.select(0)
	_update_character_rep_button_text()

func _on_character_option_selected(_index: int) -> void:
	_update_character_rep_button_text()

func _update_character_rep_button_text() -> void:
	if not is_instance_valid(add_character_rep_btn) or not is_instance_valid(character_option):
		return
	var ch_id := str(character_option.get_selected_metadata()) if character_option.selected >= 0 else ""
	if ch_id == "":
		add_character_rep_btn.text = "+5 Random Sp. Rep"
	else:
		var ch := NPCRegistry.get_character_or_default(ch_id)
		var sp_name := ch.get_species_display_name() if ch else ch_id
		add_character_rep_btn.text = "+5 %s Rep" % sp_name

func _populate_modifier_dropdown() -> void:
	modifier_option.clear()
	modifier_option.add_item("Natural")
	modifier_option.set_item_metadata(0, "__NATURAL__")
	modifier_option.add_item("None")
	modifier_option.set_item_metadata(1, "__NONE__")
	for mod in NPCRegistry.get_all_modifiers():
		modifier_option.add_item(mod.display_name)
		modifier_option.set_item_metadata(modifier_option.item_count - 1, mod.modifier_id)
	modifier_option.select(0)

func _process(_delta: float) -> void:
	_update_cursor_visibility()
	if visible:
		fps_label.text = "FPS: " + str(Engine.get_frames_per_second())

func _update_cursor_visibility() -> void:
	if not visible:
		if _cursor_over_debug:
			_cursor_over_debug = false
			Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
		return

	var mouse_pos := get_viewport().get_mouse_position()
	var popup_open := (
		night_option.get_popup().visible
		or character_option.get_popup().visible
		or modifier_option.get_popup().visible
	)
	var should_show := popup_open or box_root.get_global_rect().has_point(mouse_pos)
	if should_show != _cursor_over_debug:
		_cursor_over_debug = should_show
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if should_show else Input.MOUSE_MODE_HIDDEN

func _on_visibility_changed() -> void:
	if visible:
		_populate_night_dropdown()
		_update_character_rep_button_text()
	_update_cursor_visibility()

func _get_counter_ref() -> Node3D:
	if is_instance_valid(GameState.player) and "counter" in GameState.player and is_instance_valid(GameState.player.counter):
		return GameState.player.counter
	if is_instance_valid(GameState.main_node):
		return GameState.main_node.get_node_or_null("Coutner") as Node3D
	return null

func _close_pause_menu_if_open() -> void:
	if is_instance_valid(GameState.pause_menu) and GameState.pause_menu.visible:
		if GameState.pause_menu.has_method("close_menu"):
			GameState.pause_menu.close_menu()
		elif GameState.pause_menu.has_method("resume"):
			GameState.pause_menu.resume()

func _cleanup_tutorial_and_dialogue(remove_story_npcs: bool = true) -> void:
	if is_instance_valid(GameState.gameplay_ui):
		if "tutorial_director" in GameState.gameplay_ui and GameState.gameplay_ui.tutorial_director:
			GameState.gameplay_ui.tutorial_director.cancel_tutorial(GameState.gameplay_ui)
		if GameState.gameplay_ui.has_method("_out_down_minigame"):
			GameState.gameplay_ui._out_down_minigame()

	if is_instance_valid(GameState.night_manager) and is_instance_valid(GameState.main_node):
		GameState.night_manager._clean_tutorial_keys(GameState.main_node)

	var tree := get_tree()
	if tree and tree.root:
		for balloon_name in ["Main_Ballon", "ExampleBalloon"]:
			var balloon := tree.root.find_child(balloon_name, true, false)
			if is_instance_valid(balloon):
				balloon.queue_free()
	GameState.is_dialogue_open = false
	GameState.character_talking = null

	if remove_story_npcs and is_instance_valid(GameState.seat_manager):
		GameState.seat_manager.clear_all_customers(true, true)

func _on_skip_tutorial_pressed() -> void:
	if not is_instance_valid(GameState.night_manager):
		return
	if is_instance_valid(GameState.main_node) and GameState.main_node.has_method("_finished_night"):
		return
	if is_instance_valid(GameState.main_node):
		var anim := GameState.main_node.get_node_or_null("AnimationPlayer") as AnimationPlayer
		if anim and anim.is_playing() and anim.current_animation == "opening":
			anim.seek(anim.current_animation_length, true)
			await get_tree().process_frame

	_cleanup_tutorial_and_dialogue(true)
	GameState.special_state = false
	GameState.can_end_night = true

	if is_instance_valid(GameState.seat_manager):
		GameState.seat_manager.set_all_patience_paused(false)

	var nm := GameState.night_manager
	if is_instance_valid(nm):
		if nm.night_timer:
			nm.night_timer.paused = false
		if not nm.is_shift_active and not nm.is_shift_ended:
			nm.start_night_shift()
		else:
			GameState.resume_night()
	else:
		GameState.resume_night()

func _on_speed_pressed() -> void:
	_speed_index = (_speed_index + 1) % SPEED_STEPS.size()
	var mult := SPEED_STEPS[_speed_index]
	Engine.time_scale = mult
	speed_btn.text = "Speed: %dx" % int(mult)

func _on_skip_time_pressed() -> void:
	var nm := GameState.night_manager
	if not is_instance_valid(nm) or not nm.night_timer or nm.night_timer.is_stopped():
		return
	nm.night_timer.start(maxf(0.5, nm.night_timer.time_left - 60.0))

func _on_end_night_pressed() -> void:
	_close_pause_menu_if_open()
	Engine.time_scale = 1.0
	_speed_index = 0
	speed_btn.text = "Speed: 1x"
	visible = false

	_cleanup_tutorial_and_dialogue(true)

	if is_instance_valid(GameState.main_node) and GameState.main_node.has_method("_finished_night"):
		GameState.main_node._finished_night()
		return

	var sm := GameState.seat_manager
	if is_instance_valid(sm):
		sm.stop_spawning()
		sm.clear_all_customers(true, false)

	GameState.special_state = false
	GameState.night_paused = false
	GameState.can_end_night = true

	var nm := GameState.night_manager
	if is_instance_valid(nm):
		if nm.is_shift_ended:
			nm.check_night_concluded(true)
		else:
			nm.end_shift()

func _on_jump_night_pressed() -> void:
	if night_option.selected < 0:
		return
	_close_pause_menu_if_open()
	var target_night := int(night_option.get_item_metadata(night_option.selected))
	if target_night <= GameState.night and PlayerStats.has_method("reset_tool_unlocks"):
		PlayerStats.reset_tool_unlocks()
	Engine.time_scale = 1.0
	_speed_index = 0
	speed_btn.text = "Speed: 1x"
	visible = false
	_cleanup_tutorial_and_dialogue(false)

	GameState.is_dialogue_open = false
	GameState.character_talking = null
	GameState.special_state = false
	GameState.night_paused = false
	GameState.can_end_night = true
	GameState.seat1_order = []
	GameState.seat2_order = []
	GameState.seat3_order = []

	GameState.night = clampi(target_night, 1, GameState.max_nights)
	GameState.reset_night_restarts()
	GameState.get_night_quota(GameState.night)
	GameState.clear_night_start_snapshot()
	PlayerStats.reset_night_reputation_gains()

	get_tree().change_scene_to_file("res://Main3D.tscn")

func _on_serve_good_pressed() -> void:
	if is_instance_valid(GameState.seat_manager):
		GameState.seat_manager.debug_serve_all("good")

func _on_serve_bad_pressed() -> void:
	if is_instance_valid(GameState.seat_manager):
		GameState.seat_manager.debug_serve_all("bad")

func _normalize_debug_garnish_id(raw_id: String) -> String:
	var clean := GarnishDefinitions.normalize_id(raw_id).replace(" ", "_")
	match clean:
		"herbs":
			return "herb"
		"cherries":
			return "cherry"
		"olives":
			return "olive"
		_:
			return clean

func _on_spawn_cup_pressed() -> void:
	var sm := GameState.seat_manager
	var main := GameState.main_node
	if not is_instance_valid(sm) or not is_instance_valid(main):
		return

	var target_npc: Base_NPC = null
	for npc in sm.seats:
		if is_instance_valid(npc) and not npc.is_leaving and not npc.drink_list.is_empty():
			target_npc = npc
			break
	if target_npc == null:
		return

	var existing_glasses := get_tree().get_nodes_in_group("glass")
	if existing_glasses.size() >= 6:
		return

	if not target_npc.has_receipt_spawned:
		if target_npc.unique_talk:
			if target_npc.speaking_title == "tutorial_walk" or target_npc.speaking_title == "tutorial_walk_finished":
				target_npc.can_talk = true
				target_npc.speaking_title = "introduction_mid_talk"
		else:
			target_npc.speaking_title = "mid"
		target_npc._add_recipt()

	var raw_want = target_npc.drink_list[0]
	var order: DrinkOrder = raw_want if raw_want is DrinkOrder else DrinkOrder.from_legacy_want(raw_want)
	var is_shot := order.required_glass.to_lower().strip_edges() == "shot"
	var glass_scene: PackedScene = SHOT_CUP_SCENE if is_shot else BEER_CUP_SCENE
	var glass := glass_scene.instantiate() as Glasses
	if not glass:
		return

	var counter_ref: Node3D = _get_counter_ref()
	var cup_scale: Vector3 = GameState.player.spawn_scale if (is_instance_valid(GameState.player) and "spawn_scale" in GameState.player) else Vector3(0.2, 0.2, 0.2)
	glass.scale = cup_scale
	glass._skip_initial_snap = true
	glass._instiate(counter_ref)
	main.add_child(glass)

	if glass.drink_mix.glass_type == "":
		glass.drink_mix.glass_type = "shot" if is_shot else "beer"

	var x_offsets := [-0.24, 0.0, 0.24, -0.12, 0.12, 0.34]
	var stagger_x: float = x_offsets[existing_glasses.size() % x_offsets.size()]
	var usable = WorkingAreaService.get_working_area_usable_bounds(glass)
	var target_pos := glass.global_position
	if usable is AABB:
		var box := usable as AABB
		var c := box.get_center()
		target_pos = Vector3(clampf(c.x + stagger_x, box.position.x + 0.08, box.end.x - 0.08), glass.get_working_area_surface_y(), c.z)
	elif counter_ref:
		target_pos = Vector3(counter_ref.global_position.x + stagger_x, glass.get_working_area_surface_y(), counter_ref.global_position.z)
	glass.global_position = target_pos
	glass.base_y_position = target_pos.y
	glass._last_counter_position = target_pos
	glass._previous_counter_position = target_pos
	glass._face_camera()
	if glass.visual_helper:
		glass.visual_helper.last_global_pos = glass.sprite.global_position if glass.sprite else target_pos

	var want_shaken := order.required_processing.has("shaken")
	var norm_ing := order.get_normalized_ingredients()
	if norm_ing.is_empty() and not order.require_ingredient_match:
		var pool := target_npc.character_def.get_drink_pool(PlayerStats) if target_npc.character_def else (["gin"] as Array[String])
		if pool.is_empty():
			pool = ["gin"]
		if want_shaken and pool.size() >= 2:
			var first_ing := str(pool.pick_random())
			var second_pool := pool.filter(func(d) -> bool: return str(d) != first_ing)
			var second_ing := str(second_pool.pick_random()) if not second_pool.is_empty() else first_ing
			norm_ing[first_ing] = 0.5
			norm_ing[second_ing] = norm_ing.get(second_ing, 0.0) + 0.5
		else:
			norm_ing[str(pool.pick_random())] = 1.0

	if order.is_tiny:
		glass.drink_mix.is_tiny = true

	var fill_target := order.ideal_fill_ratio if order.ideal_fill_ratio > 0.0 else 1.0
	glass.prefill_liquids(norm_ing, fill_target, want_shaken)

	if order.required_processing.has("spectral") and not glass.drink_mix.has_processing("spectral"):
		glass.drink_mix.add_processing("spectral")
		SpectralEffect.apply_to_glass(glass)
	for g in order.garnishes:
		var clean_g := _normalize_debug_garnish_id(str(g))
		if GarnishDefinitions.is_ice(clean_g):
			glass.drink_mix.add_ice()
		else:
			glass.drink_mix.add_garnish(clean_g)
	if order.ice_preference == DrinkRecipe.IcePreference.REQUIRED:
		glass.drink_mix.add_ice()
	glass.sync_garnish_visuals()
	glass._update_shader_parameters()

	glass._remove_displaying_list(true)

func _on_take_orders_pressed() -> void:
	if is_instance_valid(GameState.seat_manager):
		GameState.seat_manager.take_all_pending_orders()

func _on_low_patience_pressed() -> void:
	var sm := GameState.seat_manager
	if not is_instance_valid(sm):
		return
	for npc in sm.seats:
		if not is_instance_valid(npc) or npc.is_leaving:
			continue
		if npc._dialouge_paused_patience >= 0.0:
			npc._dialouge_paused_patience = minf(npc._dialouge_paused_patience, 5.0)
		elif npc.patience_timer and not npc.patience_timer.is_stopped():
			npc.patience_timer.start(minf(npc.patience_timer.time_left, 5.0))

func _on_spawn_pressed() -> void:
	if not is_instance_valid(GameState.seat_manager) or GameState.seat_manager.get_empty_seat_count() <= 0:
		return
	var ch_id := str(character_option.get_selected_metadata()) if character_option.selected >= 0 else ""
	var mod_id := str(modifier_option.get_selected_metadata()) if modifier_option.selected >= 0 else "__NATURAL__"
	GameState.seat_manager.spawn_custom_customer(ch_id, mod_id)

func _on_unlock_tools_pressed() -> void:
	if PlayerStats.unlocks.has("Tools"):
		for tool_key in PlayerStats.unlocks["Tools"].keys():
			PlayerStats.unlock_tool(str(tool_key))

func _on_unlock_ingredients_pressed() -> void:
	if PlayerStats.unlocks.has("Drinks"):
		for d in PlayerStats.unlocks["Drinks"]:
			PlayerStats.unlocks["Drinks"][d] = true
	if PlayerStats.unlocks.has("Ingredients"):
		for ing in PlayerStats.unlocks["Ingredients"]:
			PlayerStats.unlocks["Ingredients"][ing] = true
			NPCRegistry.on_ingredient_unlocked(str(ing), PlayerStats)
	if is_instance_valid(GameState.shelf_manager) and is_instance_valid(GameState.main_node):
		GameState.shelf_manager.refresh_shelf_bottles(GameState.main_node, _get_counter_ref())

func _on_unlock_upgrades_pressed() -> void:
	PlayerStats.unlock_all_upgrades()

func _on_unlock_all_pressed() -> void:
	_on_unlock_ingredients_pressed()
	_on_unlock_tools_pressed()
	_on_unlock_upgrades_pressed()
	if PlayerStats.unlocks.has("Recipes"):
		for recipe_key in PlayerStats.unlocks["Recipes"].keys():
			PlayerStats.unlocks["Recipes"][recipe_key] = true
	for cat in PlayerStats.unlocks.keys():
		if PlayerStats.unlocks[cat] is Dictionary:
			for key in PlayerStats.unlocks[cat].keys():
				PlayerStats.unlocks[cat][key] = true

func _on_refill_pressed() -> void:
	if not is_instance_valid(GameState.shelf_manager):
		return
	for bottle in GameState.shelf_manager.spawned_bottles.values():
		if is_instance_valid(bottle) and bottle.has_method("refill"):
			bottle.refill()
	for dispenser in GameState.shelf_manager.spawned_garnishes.values():
		if is_instance_valid(dispenser) and dispenser.has_method("refill"):
			dispenser.refill()

func _on_blood_game_pressed() -> void:
	if not is_instance_valid(GameState.minigame_host) or not is_instance_valid(GameState.main_node):
		return
	if GameState.minigame_host.is_minigame_active or ShakerMinigame.active or GameState.is_dialogue_open:
		return
	_close_pause_menu_if_open()
	if PlayerStats.unlocks.has("Ingredients"):
		PlayerStats.unlocks["Ingredients"]["Blood"] = true
	if is_instance_valid(GameState.shelf_manager):
		GameState.shelf_manager.refresh_shelf_bottles(GameState.main_node, _get_counter_ref())
	visible = false
	GameState.minigame_host.start_blood_minigame(GameState.main_node, GameState.player)

func _on_add_money_pressed() -> void:
	PlayerStats._change_money(PlayerStats.money + 1000.0)

func _on_sub_money_pressed() -> void:
	PlayerStats._change_money(PlayerStats.money - 1000.0)

func _on_add_rep_pressed() -> void:
	PlayerStats.add_overall_reputation(10.0)

func _on_add_character_rep_pressed() -> void:
	var ch_id := str(character_option.get_selected_metadata()) if character_option.selected >= 0 else ""
	var sp_name := "Human"
	if ch_id == "":
		var all_species := NPCRegistry.get_reputation_species_list()
		if not all_species.is_empty():
			sp_name = str(all_species.pick_random()["display_name"])
	else:
		var ch := NPCRegistry.get_character_or_default(ch_id)
		sp_name = ch.get_species_display_name() if ch else ch_id
	PlayerStats.change_species_reputation(sp_name, 5.0)
