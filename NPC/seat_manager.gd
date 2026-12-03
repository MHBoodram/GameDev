# Spawns random weighted customers and story patrons via NPCRegistry
# Manages how many customers spawn at what time using the Customer Ramp settings below
# Handles receipt mounting on ReceiptBoard serve combos and cup delivery to Base_NPC
class_name SeatManager
extends Node

const BASE_NPC_SCENE := preload("res://NPC/base npc.tscn")
const RECEIPT_SCENE := preload("res://NPC/Recipt/recipt_scene.tscn")

const SERVE_COMBO_GRACE_PERIOD := 8.0
const SERVE_COMBO_PER_ORDER := 0.20

@export_group("Customer Ramp")
@export var enable_customer_ramp: bool = true # disables ramp when false so start_spawn_interval is constant
@export var initial_spawn_delay: float = 0.0 # seconds before the very first customer spawns
@export var start_spawn_interval: float = 15.0 # spawn interval in seconds at shift start
@export var end_spawn_interval: float = 2.0 # target spawn interval in seconds at shift end
@export var min_spawn_interval: float = 2.0 # hard floor for spawn interval even with bonuses
@export_range(0.0, 50.0, 0.5) var log_curve_strength: float = 9.0 # 0 equals linear ramp and higher ramps faster early
@export var empty_bar_max_wait: float = 5.0 # max wait in seconds when 0 seats are filled
@export var per_night_ramp_bonus: float = 0.0 # extra spawn rate added per night after night 1

var seats: Array[Base_NPC] = [null, null, null] # one slot per Seat marker in the scene
var _reserved_seats: Dictionary = {}
var receipt_board: ReceiptBoard = ReceiptBoard.new()
var main_root: Node3D

var is_spawning_allowed: bool = false
var spawn_timer_acc: float = 0.0
var _initial_spawn_done: bool = false
var _initial_spawn_elapsed: float = 0.0
var serve_combo_streak: int = 0 # consecutive satisfactory drinks served within grace period
var serve_combo_grace_left: float = 0.0

func _exit_tree() -> void:
	reset_serve_combo(true)

func setup(host: Node3D) -> void:
	main_root = host
	_sync_seat_capacity(host)
	receipt_board.setup(host)
	if not DialogueManager.dialogue_started.is_connected(_on_dialogue_started):
		DialogueManager.dialogue_started.connect(_on_dialogue_started)
	if not DialogueManager.dialogue_ended.is_connected(_on_dialogue_ended):
		DialogueManager.dialogue_ended.connect(_on_dialogue_ended)

func _sync_seat_capacity(host: Node3D) -> void:
	var max_seat: int = 3
	if is_instance_valid(host):
		for child in host.get_children():
			var cname := str(child.name)
			if cname.begins_with("Seat") and not cname.begins_with("SeatDrink"):
				var suffix := cname.substr(4)
				if suffix.is_valid_int():
					max_seat = maxi(max_seat, suffix.to_int())
	if seats.size() != max_seat:
		seats.resize(max_seat)

# Begins automatic customer spawning for the active shift
func start_spawning() -> void:
	is_spawning_allowed = true
	spawn_timer_acc = 0.0
	_initial_spawn_done = false
	_initial_spawn_elapsed = 0.0
	reset_serve_combo(true)

func stop_spawning() -> void:
	is_spawning_allowed = false

func get_night_progress() -> float:
	if not GameState or not is_instance_valid(GameState.night_manager):
		return 0.0
	var nm := GameState.night_manager
	if not nm.is_shift_active or not nm.night_timer or nm.night_timer.wait_time <= 0.0:
		return 0.0
	var elapsed: float = maxf(0.0, nm.night_timer.wait_time - nm.night_timer.time_left)
	return clampf(elapsed / nm.night_timer.wait_time, 0.0, 1.0)

func get_log_ramp_factor(progress: float) -> float:
	var p: float = clampf(progress, 0.0, 1.0)
	if log_curve_strength <= 0.001:
		return p
	return log(1.0 + log_curve_strength * p) / log(1.0 + log_curve_strength)

# Returns current seconds between customer spawns using ramp curve marketing and night bonus
func get_current_spawn_interval() -> float:
	var base_interval: float = start_spawn_interval
	if enable_customer_ramp:
		var curved_progress: float = get_log_ramp_factor(get_night_progress())
		base_interval = lerpf(start_spawn_interval, end_spawn_interval, curved_progress)
	var night_mult: float = 1.0 + maxf(0.0, float(maxi(1, GameState.night) - 1) * per_night_ramp_bonus)
	var effective_rate: float = maxf(PlayerStats.get_spawn_rate() * night_mult, 0.01)
	return maxf(min_spawn_interval, base_interval / effective_rate)

# Advances the spawn timer and fills empty seats when allowed
func _process(delta: float) -> void:
	_update_serve_combo_timer(delta)
	if not is_spawning_allowed or GameState.special_state or GameState.night_paused:
		return
	if get_empty_seat_count() <= 0:
		return

	if not _initial_spawn_done:
		_initial_spawn_elapsed += delta
		if _initial_spawn_elapsed >= maxf(0.0, initial_spawn_delay):
			_initial_spawn_done = true
			spawn_timer_acc = 0.0
			spawn_random_customer()
		return

	var spawn_interval := get_current_spawn_interval()
	if not has_any_customers() and empty_bar_max_wait > 0.0:
		spawn_interval = minf(spawn_interval, empty_bar_max_wait)

	spawn_timer_acc += delta
	if spawn_timer_acc >= spawn_interval:
		spawn_timer_acc = 0.0
		spawn_random_customer()

func get_serve_combo_grace_period() -> float:
	var lvl: int = UpgradeRegistry.get_level("Combo Extension Increase", PlayerStats)
	var step: float = UpgradeRegistry.get_effect_step("Combo Extension Increase", 2.0)
	return SERVE_COMBO_GRACE_PERIOD + float(lvl) * step

func _update_serve_combo_timer(delta: float) -> void:
	if serve_combo_grace_left <= 0.0:
		return
	if GameState.is_dialogue_open:
		return
	serve_combo_grace_left = maxf(0.0, serve_combo_grace_left - delta)
	if serve_combo_grace_left <= 0.0:
		reset_serve_combo()
	else:
		_sync_serve_combo_hud()

# Updates the serve combo streak and returns bonus multiplier info for Base_NPC payout
func register_order_served(is_satisfactory: bool) -> Dictionary:
	if not is_satisfactory:
		reset_serve_combo()
		return {
			"streak": 0,
			"stacks": 0,
			"bonus": 0.0,
			"grace_left": 0.0
		}

	if serve_combo_grace_left > 0.0 and serve_combo_streak > 0:
		serve_combo_streak += 1
	else:
		serve_combo_streak = 1

	PlayerStats.record_combo_streak(serve_combo_streak)

	serve_combo_grace_left = get_serve_combo_grace_period()
	var stacks := maxi(0, serve_combo_streak - 1)
	var bonus := snappedf(float(stacks) * SERVE_COMBO_PER_ORDER, 0.0001)
	_sync_serve_combo_hud()
	return {
		"streak": serve_combo_streak,
		"stacks": stacks,
		"bonus": bonus,
		"grace_left": serve_combo_grace_left
	}

func reset_serve_combo(immediate: bool = false) -> void:
	serve_combo_streak = 0
	serve_combo_grace_left = 0.0
	var hud := HudIndicators.get_current()
	if hud and hud.has_method("hide_serve_combo_indicator"):
		hud.hide_serve_combo_indicator(immediate)
	else:
		SFXAudio.reset_combo_sound()

func _sync_serve_combo_hud() -> void:
	var hud := HudIndicators.get_current()
	if hud and hud.has_method("update_serve_combo_indicator"):
		var stacks := maxi(0, serve_combo_streak - 1)
		var current_bonus := snappedf(float(stacks) * SERVE_COMBO_PER_ORDER, 0.0001)
		hud.update_serve_combo_indicator(serve_combo_streak, serve_combo_grace_left, get_serve_combo_grace_period(), current_bonus, SERVE_COMBO_PER_ORDER)

func _on_dialogue_started(_resource) -> void:
	GameState.is_dialogue_open = true

func _on_dialogue_ended(_resource) -> void:
	GameState.is_dialogue_open = false
	GameState.character_talking = null

func get_empty_seat_count() -> int:
	return seats.count(null)

func is_completely_empty() -> bool:
	return get_empty_seat_count() == seats.size()

func has_any_customers() -> bool:
	return get_empty_seat_count() < seats.size()

func has_special_story_customer() -> bool:
	for npc in seats:
		if npc and is_instance_valid(npc) and npc.unique_talk:
			return true
	return false

func get_customer_at_seat(seat_number: int) -> Base_NPC:
	var idx := seat_number - 1
	if idx >= 0 and idx < seats.size():
		return seats[idx]
	return null

func reserve_empty_seat(seat_number: int) -> bool:
	var seat_idx := seat_number - 1
	if seat_idx < 0 or seat_idx >= seats.size():
		return false
	if seats[seat_idx] != null or _reserved_seats.has(seat_number):
		return false
	_reserved_seats[seat_number] = true
	return true

func release_seat(seat_number: int) -> void:
	_reserved_seats.erase(seat_number)

func get_seated_character_ids() -> Array[String]:
	var ids: Array[String] = []
	for npc in seats:
		if not is_instance_valid(npc) or npc.is_queued_for_deletion():
			continue
		var cid := npc.get_character_id().to_lower().strip_edges()
		if cid != "" and not ids.has(cid):
			ids.append(cid)
	return ids

func is_character_seated(character_id: String) -> bool:
	var clean_id := character_id.to_lower().strip_edges()
	if clean_id == "":
		return false
	return get_seated_character_ids().has(clean_id)

func set_all_patience_paused(paused: bool) -> void:
	for npc in seats:
		if npc and is_instance_valid(npc) and npc.patience_timer:
			npc.patience_timer.paused = paused

# Instantiates Base_NPC in the first open seat applies jukebox buffs and rolls drink orders
func spawn_customer(npc_source: Variant, patience: float = 90.0, dialogue_title: String = "start", forced_modifier: String = "") -> Base_NPC:
	var free_seat := -1
	for seat_idx in range(seats.size()):
		if seats[seat_idx] == null and not _reserved_seats.has(seat_idx + 1):
			free_seat = seat_idx
			break
	if free_seat == -1:
		return null
	return spawn_customer_at_seat(free_seat + 1, npc_source, patience, dialogue_title, forced_modifier, true)

# Instantiates Base_NPC at a specific 1-based seat number
func spawn_customer_at_seat(seat_number: int, npc_source: Variant, patience: float = 90.0, dialogue_title: String = "start", forced_modifier: String = "", generate_orders: bool = true, allow_reserved: bool = false) -> Base_NPC:
	var seat_idx := seat_number - 1
	if seat_idx < 0 or seat_idx >= seats.size() or seats[seat_idx] != null or not main_root:
		return null
	if _reserved_seats.has(seat_number) and not allow_reserved:
		return null

	var resolved_resource: NPC = null
	if npc_source is NPC:
		resolved_resource = npc_source as NPC
	elif npc_source is String:
		resolved_resource = load(npc_source) as NPC

	var npc: Base_NPC = BASE_NPC_SCENE.instantiate()
	main_root.add_child(npc)

	var spawn_marker := main_root.get_node_or_null("Spawn") as Node3D
	if spawn_marker:
		npc.global_position = spawn_marker.global_position

	seats[seat_idx] = npc
	npc.name = "seat%d_npc" % seat_number

	var rec_marker := main_root.get_node_or_null("Recipt%d" % seat_number) as Marker3D
	var effect: Dictionary = {
		"patience_multiplier" : 1.0,
		"payout_multiplier" : 1.0,
	}
	if is_instance_valid(GameState.jukebox_manager):
		effect = GameState.jukebox_manager.get_customer_effect()

	npc.jukebox_patience_multiplier = float(effect["patience_multiplier"])
	npc.jukebox_payout_multiplier = float(effect["payout_multiplier"])

	npc.setup_npc(resolved_resource, seat_number, rec_marker, patience, dialogue_title, forced_modifier)

	var target_seat := main_root.get_node_or_null("Seat%d" % seat_number) as Marker3D
	if target_seat:
		npc._moving_to(target_seat)

	var order: Array = []
	if generate_orders:
		order = npc._want_drink()
	match seat_idx:
		0: GameState.seat1_order = order
		1: GameState.seat2_order = order
		2: GameState.seat3_order = order

	return npc

func spawn_reserved_customer_at_seat(seat_number: int, npc_source: Variant, patience: float = 90.0, dialogue_title: String = "start", forced_modifier: String = "") -> Base_NPC:
	if not _reserved_seats.has(seat_number):
		return null
	var npc := spawn_customer_at_seat(seat_number, npc_source, patience, dialogue_title, forced_modifier, true, true)
	release_seat(seat_number)
	return npc

func spawn_customer_by_character(ch: SpeciesBase, patience: float = -1.0, dialogue_title: String = "start", forced_modifier: String = "") -> Base_NPC:
	if ch == null:
		return null
	var npc_res: NPC = ch.build_runtime_npc_resource()
	var effective_patience := patience if patience > 0.0 else ch.get_effective_patience()
	return spawn_customer(npc_res, effective_patience, dialogue_title, forced_modifier)

func _pick_weighted_character(weighted_entries: Array[Dictionary]) -> SpeciesBase:
	if weighted_entries.is_empty():
		return null
	var total_weight: float = 0.0
	for entry in weighted_entries:
		total_weight += float(entry["weight"])
	var roll := randf_range(0.0, total_weight)
	var acc: float = 0.0
	var chosen: SpeciesBase = weighted_entries[0]["character"]
	for entry in weighted_entries:
		acc += float(entry["weight"])
		if roll <= acc:
			chosen = entry["character"]
			break
	return chosen

# Picks an unseated spawnable character weighted by PlayerStats and seats them
func spawn_random_customer() -> Base_NPC:
	var excluded := get_seated_character_ids()
	var chosen := _pick_weighted_character(NPCRegistry.get_spawnable_character_weights(PlayerStats, excluded))
	if chosen == null:
		return null
	return spawn_customer_by_character(chosen)

func spawn_specific_character(character_name: String) -> Base_NPC:
	var ch := NPCRegistry.get_character(character_name)
	if ch == null or is_character_seated(ch.npc_id):
		return null
	return spawn_customer_by_character(ch)

func spawn_specific_with_modifier(modifier_name: String, character_name: String = "") -> Base_NPC:
	var mod_proto := NPCRegistry.get_modifier(modifier_name)
	var excluded := get_seated_character_ids()
	var chosen: SpeciesBase = null

	if character_name != "":
		var candidate := NPCRegistry.get_character(character_name)
		if candidate and not excluded.has(candidate.npc_id.to_lower()) and (mod_proto == null or mod_proto.can_apply_to_character(candidate.npc_id, false, PlayerStats)):
			chosen = candidate

	if chosen == null:
		var eligible_entries: Array[Dictionary] = []
		for entry in NPCRegistry.get_spawnable_character_weights(PlayerStats, excluded):
			var ch: SpeciesBase = entry["character"]
			if ch and (mod_proto == null or mod_proto.can_apply_to_character(ch.npc_id, false, PlayerStats)):
				eligible_entries.append(entry)
		chosen = _pick_weighted_character(eligible_entries)

	if chosen == null:
		for ch in NPCRegistry.get_all_characters():
			if not ch.can_spawn_randomly or excluded.has(ch.npc_id.to_lower()):
				continue
			if mod_proto == null or mod_proto.can_apply_to_character(ch.npc_id, false, PlayerStats):
				chosen = ch.create_instance()
				break

	if chosen == null:
		return null

	return spawn_customer_by_character(chosen, -1.0, "start", modifier_name)

func spawn_custom_customer(character_id: String = "", modifier_id: String = "__NATURAL__") -> Base_NPC:
	if get_empty_seat_count() <= 0:
		return null
	var clean_ch := character_id.strip_edges()
	var clean_mod := modifier_id.strip_edges()

	if clean_mod == "" or clean_mod == "__NATURAL__":
		if clean_ch == "":
			return spawn_random_customer()
		return spawn_specific_character(clean_ch)

	if clean_mod == "__NONE__" or clean_mod.to_upper() == "NONE":
		var chosen: SpeciesBase = null
		var excluded := get_seated_character_ids()
		if clean_ch != "":
			var candidate := NPCRegistry.get_character(clean_ch)
			if candidate and not excluded.has(candidate.npc_id.to_lower()):
				chosen = candidate
		else:
			chosen = _pick_weighted_character(NPCRegistry.get_spawnable_character_weights(PlayerStats, excluded))
		if chosen == null:
			return null
		return spawn_customer_by_character(chosen, -1.0, "start", "NONE")

	return spawn_specific_with_modifier(clean_mod, clean_ch)

func take_all_pending_orders() -> int:
	var count := 0
	for npc in seats:
		if not is_instance_valid(npc) or npc.is_leaving:
			continue
		if npc.has_receipt_spawned or npc.drink_list.is_empty():
			continue
		if npc.unique_talk:
			if npc.speaking_title == "tutorial_walk" or npc.speaking_title == "tutorial_walk_finished":
				npc.can_talk = true
				npc.speaking_title = "introduction_mid_talk"
		else:
			npc.speaking_title = "mid"
		npc._add_recipt()
		count += 1
	return count

func remove_customer_at_seat(seat_number: int) -> void:
	var idx := seat_number - 1
	if idx >= 0 and idx < seats.size():
		var npc := seats[idx]
		if npc:
			seats[idx] = null
			clear_receipt_for_seat(seat_number)
			npc._leaving()

func remove_first_occupied_seat() -> void:
	for i in seats.size():
		if seats[i] != null:
			remove_customer_at_seat(i + 1)
			break

# Clears a seat when an NPC exits and resumes normal shift or ends the night if needed
func free_seat(seat_number: int) -> void:
	var idx := seat_number - 1
	if idx >= 0 and idx < seats.size():
		seats[idx] = null

	if GameState.night_manager and GameState.night_manager.is_night_concluded:
		return

	if GameState.special_state and not has_special_story_customer():
		if GameState.night_manager:
			GameState.night_manager.start_night_shift()

	if is_completely_empty() and GameState.night_manager:
		GameState.night_manager.check_night_concluded(true)

func clear_all_customers(immediate: bool = false, unique_only: bool = false) -> void:
	for seat_idx in seats.size():
		var npc := seats[seat_idx]
		if not is_instance_valid(npc):
			seats[seat_idx] = null
			continue
		if unique_only and not npc.unique_talk:
			continue
		seats[seat_idx] = null
		clear_receipt_for_seat(npc.seat_num if npc.seat_num > 0 else (seat_idx + 1))
		if immediate:
			if npc.patience_timer:
				npc.patience_timer.stop()
			if npc._bounce_tween and npc._bounce_tween.is_valid():
				npc._bounce_tween.kill()
			npc.queue_free()
		else:
			npc._leaving()
	if not unique_only:
		reset_serve_combo(immediate)

func _resolve_npc_active_order(npc: Base_NPC) -> DrinkOrder:
	if not is_instance_valid(npc) or npc.drink_list.is_empty():
		return null
	var raw_want: Variant = npc.drink_list[0]
	if raw_want is DrinkOrder:
		return raw_want as DrinkOrder
	if raw_want is Array:
		return DrinkOrder.from_legacy_want(raw_want as Array)
	return null

# Populates and mounts the 3D receipt for a seat onto the ReceiptBoard
func add_receipt(seat: int, order_text: String, customer_id: String = "", customer_icon: Texture2D = null) -> void:
	if not main_root:
		return
	var string_name := "ReciptPaper" + str(seat)
	var recipt_node := main_root.get_node_or_null(string_name)
	if not recipt_node:
		recipt_node = RECEIPT_SCENE.instantiate()
		recipt_node.name = string_name
		recipt_node.seat_num = seat
		recipt_node.counter_origin = main_root.get_node_or_null("Coutner")
		main_root.add_child(recipt_node)

	var npc: Base_NPC = null
	if seat >= 1 and seat <= seats.size():
		npc = seats[seat - 1]
		if npc and is_instance_valid(npc) and customer_id == "":
			customer_id = npc.get_character_id()

	if recipt_node.has_method("_set_customer_info"):
		recipt_node._set_customer_info(seat, customer_id, customer_icon)
	if recipt_node.has_method("apply_customer_visuals"):
		recipt_node.apply_customer_visuals(
			npc.character_def if is_instance_valid(npc) else null,
			npc.modifier if is_instance_valid(npc) else null
		)
	elif recipt_node.has_method("apply_modifier_visuals"):
		recipt_node.apply_modifier_visuals(npc.modifier if is_instance_valid(npc) else null)

	var active_order: DrinkOrder = _resolve_npc_active_order(npc)
	if active_order != null and recipt_node.has_method("_set_drink_order"):
		var drink_title: String = npc._current_order_text() if is_instance_valid(npc) else ""
		recipt_node._set_drink_order(active_order, drink_title, npc.character_def, npc.modifier)
	else:
		recipt_node._write(order_text)
	recipt_node.ordered = true

	var player = GameState.player
	if player:
		recipt_node.global_position = player.global_position

	if not receipt_board.mount_receipt(recipt_node):
		var marker_node := main_root.get_node_or_null("Recipt" + str(seat))
		if marker_node:
			var tween := main_root.get_tree().create_tween()
			tween.tween_property(recipt_node, "global_position", marker_node.global_position, 0.5)

func update_receipt(seat: int, order_text: String) -> void:
	if not main_root:
		return
	var recipt_node := main_root.get_node_or_null("ReciptPaper" + str(seat))
	if not recipt_node:
		return
	var npc: Base_NPC = get_customer_at_seat(seat)
	var active_order: DrinkOrder = _resolve_npc_active_order(npc)
	if active_order != null and recipt_node.has_method("_set_drink_order"):
		var drink_title: String = npc._current_order_text() if is_instance_valid(npc) else ""
		recipt_node._set_drink_order(active_order, drink_title, npc.character_def, npc.modifier)
	elif recipt_node.has_method("_write"):
		recipt_node._write(order_text)

func clear_receipt_for_seat(seat_number: int) -> void:
	if not main_root:
		return
	var recipt_node := main_root.get_node_or_null("ReciptPaper" + str(seat_number))
	if recipt_node:
		receipt_board.release_receipt(recipt_node)
		var hidden := main_root.get_node_or_null("HiddenRecipt") as Node3D
		if hidden:
			recipt_node.global_position = hidden.global_position

# Clears the seat receipt tweens the glass to the customer and calls deliver_cup
func serve_cup_to_npc(drink: Glasses, npc: Base_NPC) -> void:
	var seat := npc.seat_num
	clear_receipt_for_seat(seat)
	var seat_marker := main_root.get_node_or_null("SeatDrink" + str(seat)) as Node3D
	var target_pos := seat_marker.global_position if seat_marker else npc.global_position
	if npc.character_def:
		target_pos = npc.character_def.prepare_cup_delivery(npc, drink, target_pos)
	if npc.modifier:
		target_pos = npc.modifier.prepare_cup_delivery(npc, drink, target_pos)

	drink.is_delivering = true
	var tween := main_root.get_tree().create_tween().set_parallel(true)
	tween.set_trans(Tween.TRANS_SINE)
	tween.set_ease(Tween.EASE_OUT)
	tween.tween_property(drink, "global_position", target_pos, 0.25)
	await tween.finished

	if is_instance_valid(drink):
		drink.is_delivering = false

	if is_instance_valid(drink) and not drink.is_consumed and is_instance_valid(npc):
		npc.deliver_cup(drink)

func on_patience_ended(seat_num: int) -> void:
	if not main_root:
		return
	var recipt_node := main_root.get_node_or_null("ReciptPaper" + str(seat_num))
	if not recipt_node:
		return
	receipt_board.release_receipt(recipt_node)
	if recipt_node.is_balls_dragging:
		recipt_node._finish_drag_or_click()
	var hidden := main_root.get_node_or_null("HiddenRecipt") as Node3D
	if hidden:
		var tween := main_root.get_tree().create_tween().set_parallel(true)
		tween.set_trans(Tween.TRANS_SINE)
		tween.set_ease(Tween.EASE_OUT)
		tween.tween_property(recipt_node, "global_position", hidden.global_position, 0.1)

func debug_serve_all(score_type: String = "good") -> void:
	for seat_idx in seats.size():
		var npc := seats[seat_idx]
		if not is_instance_valid(npc) or npc.is_leaving:
			continue
		if npc.unique_talk and GameState.gameplay_ui and "tutorial_director" in GameState.gameplay_ui:
			var td = GameState.gameplay_ui.tutorial_director
			if td and td.has_method("cancel_tutorial"):
				td.cancel_tutorial(GameState.gameplay_ui)
		while npc.drink_list.size() > 0:
			var want = npc.drink_list[0]
			clear_receipt_for_seat(seat_idx + 1)
			if score_type == "good":
				if want is DrinkOrder:
					var order := want as DrinkOrder
					var mix := DrinkMix.new()
					if order.ingredients.is_empty() and not order.require_ingredient_match:
						var pool := npc.character_def.get_drink_pool(PlayerStats) if npc.character_def else (["gin"] as Array[String])
						var fallback_ing := str(pool.pick_random()) if not pool.is_empty() else "gin"
						var fill_amt := order.ideal_fill_ratio if order.ideal_fill_ratio > 0.0 else 1.0
						mix.cup_capacity = 1.0
						mix.add_liquid(fallback_ing, fill_amt)
					else:
						for ing_id in order.ingredients:
							mix.add_liquid(str(ing_id), float(order.ingredients[ing_id]))
					for tag in order.required_processing:
						mix.add_processing(str(tag))
					for g in order.garnishes:
						mix.add_garnish(str(g))
					if order.ice_preference == DrinkRecipe.IcePreference.REQUIRED:
						mix.add_ice()
					mix.glass_type = order.required_glass
					mix.is_tiny = order.is_tiny
					npc.receive_drink(mix)
				elif want is Array:
					npc._obtain_drink((want as Array).duplicate(true))
			else:
				var bad_mix := DrinkMix.new()
				bad_mix.add_liquid("wrong_spirit", 1.0)
				npc.receive_drink(bad_mix)
		if is_instance_valid(npc) and not npc.is_leaving:
			if npc.unique_talk and npc.has_method("night_popup"):
				npc.night_popup()
			npc._give_payment()
