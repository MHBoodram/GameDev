# Customers (NOT the NPCs themselves) are this class - has patience, ordering, payment, dialogue
# Provides DialogueManager mutation hooks (_tutorial_enabler, _check_tutorial, night_popup, tip/rep/order/sprite effects)
# Consumes DrinkMix instances from Glasses and
# Gives receipt and seat events to GameState.seat_manager.
extends Sprite3D
class_name Base_NPC

@export var npc_resource: NPC
enum State { SEAT, SIT, EXIT }
var current_state: State = State.SEAT
var seat_num: int
var camera: Camera3D = null
var drink_list: Array = []
var dialogue_resource: DialogueResource
var speaking_title: String = "start"
@export var drink_offset: float = 5.0
@onready var custom_balloon = load("res://addons/dialogue_manager/example_balloon/main_balloon.tscn")
@onready var patience_timer: Timer = $Patience_timer
@onready var patient_2d = $Sprite3D/SubViewport/Patience

var recipt_marker: Marker3D
var recipt_clicked: bool = true
var unique_talk: bool = false
var can_talk: bool = true
var disable_patience: bool = false
var has_receipt_spawned: bool = false
var emo: String = "netural":
	set(value):
		emo = value
		_locked_frame = -1
		if is_inside_tree():
			_talking(false)
var customer_satisfaction: float = 1.0
var _dialouge_paused_patience : float = -1.0
var max_patience: float = 90.0
var payment_global: float = 0.0
var _session_drinks_earned: float = 0.0
var _session_tips_earned: float = 0.0
var _total_spawn_wait_seconds: float = 0.0
var _active_order_wait_seconds: float = 0.0
var _served_scores: Array[float] = []
var _drink_combo_logs: Array[String] = []
var jukebox_patience_multiplier: float = 1.0
var jukebox_payout_multiplier: float = 1.0
var is_leaving: bool = false
var _is_highlighted: bool = false
var _original_modulate: Color = Color.WHITE

var modifier: ModifierBase = ModifierBase.new()
var character_def: SpeciesBase = null
var character_state: Dictionary = {}
var base_scale: Vector3 = Vector3(0.5, 0.5, 0.5)
var visual_scale_multiplier: float = 1.0
var _bounce_factor: float = 1.0

# Dialogue-controlled bonuses
var dialogue_tip_bonus: float = 0.0
var dialogue_tip_multiplier: float = 1.0
var _last_combo_multiplier: float = 1.0
var _payment_given: bool = false
var _locked_frame: int = -1

const PATIENCE_BASE_Y := 1.48
const PATIENCE_WORLD_GAP := 0.07
const PATIENCE_WORLD_Z_OFFSET := 0.05
const PATIENCE_CARD_HALF_HEIGHT_PX := 26.0
static var _sprite_top_cache: Dictionary = {}

const SATISFACTORY_THRESHOLD := 0.6
const POSITIVE_SCORE_THRESHOLD := 0.85
const MID_SCORE_THRESHOLD := 0.6
const REPLENISH_BASE_TIME := 30.0

const BASE_DRINK_PRICE := 10.0
const SCALE_BASE_PAYOUT_BY_SCORE := true
const SATISFACTORY_PAYOUT_MULTIPLIER := 1.0
const UNSATISFACTORY_PAYOUT_MULTIPLIER := 0.0

const TIP_MIN_AT_THRESHOLD := 1.0
const TIP_MAX_AT_THRESHOLD := 5.0
const TIP_MIN_AT_PERFECT := 18.0
const TIP_MAX_AT_PERFECT := 22.0
const MIN_SATISFACTORY_TIP := 1.0
const TIP_OVERALL_REP_MULTIPLIER := 0.20
const TIP_CHARACTER_REP_MULTIPLIER := 0.50
const PATIENCE_TIMEOUT_PAYOUT := 0.0

const COMBO_MIN_INGREDIENTS := 2
const COMBO_PER_EXTRA_INGREDIENT := 0.1
const COMBO_SHAKEN_BONUS := 0.1

const LOW_PATIENCE_THRESHOLD_RATIO := 0.25
const LOW_PATIENCE_SATISFACTION_DRAIN_RATE := 0.05
const OVERALL_REP_GAIN_ON_SATISFACTORY := 1.0
const CHARACTER_REP_GAIN_ON_SATISFACTORY := 1.0
const CHARACTER_REP_LOSS_MULTIPLIER := 2.0

var _bounce_tween: Tween

func _ready() -> void:
	if npc_resource:
		character_def = NPCRegistry.from_npc_resource(npc_resource)
		max_patience = npc_resource.patience_time
		texture = npc_resource.sprite_sheet
		hframes = npc_resource.hframe
		vframes = npc_resource.vframe if "vframe" in npc_resource and npc_resource.vframe > 0 else 1
		dialogue_resource = npc_resource.dialogue_resource
	else:
		character_def = NPCRegistry.get_character_or_default("scott")

	patience_timer.wait_time = max_patience
	patience_timer.start(max_patience)
	patient_2d._setup(max_patience, character_def.npc_id if character_def else "scott")
	patient_2d._change_max_progress(max_patience)
	patient_2d._change_curent(max_patience)
	camera = get_viewport().get_camera_3d()
	_apply_character_scale()

	if not DialogueManager.dialogue_started.is_connected(_on_dialouge_started):
		DialogueManager.dialogue_started.connect(_on_dialouge_started)
	if not DialogueManager.dialogue_ended.is_connected(_on_dialogue_ended):
		DialogueManager.dialogue_ended.connect(_on_dialogue_ended)

func _apply_character_scale() -> void:
	base_scale = character_def.get_effective_scale() if character_def else Vector3(0.5, 0.5, 0.5)
	visual_scale_multiplier = 1.0
	_refresh_visual_scale()
	var p_scale: float = character_def.patience_scale if character_def else 1.0
	var patience_sprite := get_node_or_null("Sprite3D") as Sprite3D
	if patience_sprite and base_scale.x > 0.01:
		var inv_factor := minf(10.0, 0.5 / base_scale.x)
		patience_sprite.scale = Vector3.ONE * (inv_factor * p_scale)
	_update_patience_transform()
	_sync_hitbox_to_standard(character_def.get_seat_offset() if character_def else Vector3.ZERO)

func _get_sprite_top_local_y() -> float:
	if texture == null:
		return PATIENCE_BASE_Y
	var dims: Rect2 = get_item_rect()
	if dims.size.y <= 0.0 or pixel_size <= 0.000001:
		return PATIENCE_BASE_Y

	var h_cnt := maxi(1, hframes)
	var v_cnt := maxi(1, vframes)
	var cache_key := "%d_%d_%d_%s_%s" % [texture.get_rid().get_id(), h_cnt, v_cnt, str(region_enabled), str(region_rect)]
	var min_y_in_frame: int = 0
	var max_y_in_frame: int = 0
	var frame_h: int = maxi(1, roundi(dims.size.y))

	if _sprite_top_cache.has(cache_key):
		var cached: Dictionary = _sprite_top_cache[cache_key]
		min_y_in_frame = int(cached["min_y"])
		max_y_in_frame = int(cached["max_y"])
		frame_h = int(cached["frame_h"])
	else:
		var img: Image = texture.get_image()
		if img != null and not img.is_empty():
			if img.is_compressed():
				img = img.duplicate() as Image
				img.decompress()
			var img_w := img.get_width()
			var img_h := img.get_height()
			var rx0 := clampi(int(region_rect.position.x), 0, img_w) if region_enabled else 0
			var ry0 := clampi(int(region_rect.position.y), 0, img_h) if region_enabled else 0
			var rx1 := clampi(int(region_rect.end.x), rx0, img_w) if region_enabled else img_w
			var ry1 := clampi(int(region_rect.end.y), ry0, img_h) if region_enabled else img_h
			frame_h = maxi(1, (ry1 - ry0) / v_cnt)
			min_y_in_frame = frame_h
			max_y_in_frame = -1
			for y in range(ry0, ry1):
				var y_in_f := (y - ry0) % frame_h
				for x in range(rx0, rx1):
					if img.get_pixel(x, y).a > 0.05:
						if y_in_f < min_y_in_frame:
							min_y_in_frame = y_in_f
						if y_in_f > max_y_in_frame:
							max_y_in_frame = y_in_f
						break
			if max_y_in_frame < min_y_in_frame:
				min_y_in_frame = 0
				max_y_in_frame = frame_h - 1
		else:
			min_y_in_frame = 0
			max_y_in_frame = frame_h - 1
		_sprite_top_cache[cache_key] = {
			"min_y": min_y_in_frame,
			"max_y": max_y_in_frame,
			"frame_h": frame_h,
		}

	var sy: float = dims.size.y / float(maxi(1, frame_h))
	var pad_top_px: float = float(maxi(0, frame_h - 1 - max_y_in_frame)) if flip_v else float(min_y_in_frame)
	return (dims.end.y - pad_top_px * sy) * pixel_size

func _update_patience_transform() -> void:
	var patience_sprite := get_node_or_null("Sprite3D") as Sprite3D
	if not patience_sprite:
		return
	patience_sprite.render_priority = maxi(2, patience_sprite.render_priority)
	var p_offset := character_def.get_patience_offset() if character_def and character_def.has_method("get_patience_offset") else Vector3.ZERO
	var eff_scale_y := maxf(absf(scale.y), 0.001)
	var eff_scale_z := maxf(absf(scale.z), 0.001)
	var world_gap_local := PATIENCE_WORLD_GAP / eff_scale_y
	var card_half_local := PATIENCE_CARD_HALF_HEIGHT_PX * patience_sprite.pixel_size * absf(patience_sprite.scale.y)
	var safe_y := _get_sprite_top_local_y() + world_gap_local + card_half_local
	var legacy_y := PATIENCE_BASE_Y + p_offset.y
	var final_y := maxf(legacy_y, safe_y)
	var final_z := (PATIENCE_WORLD_Z_OFFSET / eff_scale_z) + p_offset.z
	patience_sprite.position = Vector3(p_offset.x, final_y, final_z)

func _sync_hitbox_to_standard(seat_off: Vector3) -> void:
	var inv_x: float = 1.0 / maxf(absf(base_scale.x), 0.001)
	var inv_y: float = 1.0 / maxf(absf(base_scale.y), 0.001)
	var inv_z: float = 1.0 / maxf(absf(base_scale.z), 0.001)
	var hitbox_scale := Vector3(0.5 * inv_x, 0.5 * inv_y, 0.5 * inv_z)

	var area_interact := get_node_or_null("Area3D") as Area3D
	if area_interact:
		area_interact.scale = hitbox_scale
		area_interact.position = Vector3(
			-seat_off.x * inv_x,
			-seat_off.y * inv_y,
			(0.37303102 * 0.5 - seat_off.z) * inv_z
		)

	var area_drink := get_node_or_null("Area3D2") as Area3D
	if area_drink:
		area_drink.scale = hitbox_scale
		area_drink.position = Vector3(
			-seat_off.x * inv_x,
			(-1.441681 * 0.5 - seat_off.y) * inv_y,
			(0.4174888 * 0.5 - seat_off.z) * inv_z
		)

func _apply_bounce_scale(factor: float) -> void:
	_bounce_factor = factor
	_refresh_visual_scale()

func _refresh_visual_scale() -> void:
	scale = base_scale * visual_scale_multiplier * Vector3(_bounce_factor, _bounce_factor * 0.998, 1.0)
	_update_patience_transform()

func _get_active_tool() -> String:
	if GameState.player and GameState.player.has_method("return_tool"):
		return str(GameState.player.return_tool()).to_lower().strip_edges()
	return "hand"

func _get_tool_controller() -> ToolController:
	if GameState.player:
		return GameState.player.get("tool_controller") as ToolController
	return null

func _get_character_display_name() -> String:
	if character_def:
		return character_def.get_speaker_name()
	return "Scott"

func _get_species_display_name() -> String:
	if character_def:
		return character_def.get_species_display_name()
	return "Human"

func get_character_id() -> String:
	if character_def and character_def.npc_id != "":
		return character_def.npc_id
	if npc_resource:
		if "npc_id" in npc_resource and str(npc_resource.get("npc_id")).strip_edges() != "":
			return str(npc_resource.get("npc_id")).to_lower().strip_edges()
		if npc_resource.npc_name.strip_edges() != "":
			return npc_resource.npc_name.to_lower().strip_edges()
	return ""

func _process(delta: float) -> void:
	var active_tool := _get_active_tool()
	if character_def:
		character_def.on_npc_process(self, delta, active_tool)
	if modifier:
		modifier.on_npc_process(self, delta, active_tool)

	if disable_patience:
		return

	var patience_left: float = patience_timer.time_left
	if _dialouge_paused_patience >= 0.0:
		patience_left = _dialouge_paused_patience

	patient_2d._change_curent(patience_left)

	if _dialouge_paused_patience >= 0.0:
		return
	if not is_leaving and not GameState.night_paused:
		_total_spawn_wait_seconds += delta
		if has_receipt_spawned:
			_active_order_wait_seconds += delta
	if max_patience > 0.0 and patience_left < max_patience * LOW_PATIENCE_THRESHOLD_RATIO:
		var drain_rate: float = (1.0 - patience_left / (max_patience * LOW_PATIENCE_THRESHOLD_RATIO)) * LOW_PATIENCE_SATISFACTION_DRAIN_RATE * delta
		customer_satisfaction = maxf(0.0, customer_satisfaction - drain_rate)

func setup_npc(npc_source: NPC, seat: int, rec_marker: Marker3D, patience: float = 90.0, starting_dialogue: String = "start", forced_modifier: String = "") -> void:
	npc_resource = npc_source
	seat_num = seat
	recipt_marker = rec_marker
	has_receipt_spawned = false
	disable_patience = false
	payment_global = 0.0
	_session_drinks_earned = 0.0
	_session_tips_earned = 0.0
	_total_spawn_wait_seconds = 0.0
	_active_order_wait_seconds = 0.0
	_served_scores.clear()
	_drink_combo_logs.clear()
	emo = "netural"
	is_leaving = false
	character_state.clear()
	pixel_size = 0.01
	modulate = Color.WHITE
	_original_modulate = Color.WHITE
	_is_highlighted = false
	_payment_given = false
	dialogue_tip_bonus = 0.0
	dialogue_tip_multiplier = 1.0
	_locked_frame = -1
	NPCRegistry.clear_npc_visuals(self)
	GameState.play_sfx("play_entranto", self)

	character_def = NPCRegistry.from_npc_resource(npc_resource)

	if patience > 0.0:
		max_patience = patience
	elif npc_source and npc_source.patience_time > 0.0:
		max_patience = npc_source.patience_time
	elif character_def:
		max_patience = character_def.get_effective_patience()
	else:
		max_patience = 90.0

	max_patience *= jukebox_patience_multiplier
	patience_timer.wait_time = max_patience
	patience_timer.start(max_patience)

	speaking_title = starting_dialogue
	unique_talk = (starting_dialogue != "start")
	can_talk = (starting_dialogue != "tutorial_walk")

	if npc_resource:
		texture = npc_resource.sprite_sheet if npc_resource.sprite_sheet != null else (character_def.get_sprite_sheet() if character_def else null)
		hframes = npc_resource.hframe if npc_resource.hframe > 0 else (character_def.get_effective_hframes() if character_def else 1)
		vframes = npc_resource.vframe if "vframe" in npc_resource and npc_resource.vframe > 0 else (character_def.get_effective_vframes() if character_def else 1)
		dialogue_resource = npc_resource.dialogue_resource if npc_resource.dialogue_resource != null else (character_def.get_dialogue_resource() if character_def else null)
		patient_2d._setup(max_patience, character_def.npc_id if character_def else "scott")
	elif character_def:
		var fallback_res := character_def.build_runtime_npc_resource()
		if fallback_res:
			texture = fallback_res.sprite_sheet
			hframes = fallback_res.hframe
			dialogue_resource = fallback_res.dialogue_resource
		patient_2d._setup(max_patience, character_def.npc_id)

	_apply_character_scale()
	patient_2d._change_max_progress(max_patience)
	patient_2d._change_curent(max_patience)
	if is_instance_valid(patient_2d) and patient_2d.has_method("_recipt_hide"):
		patient_2d._recipt_hide()
	customer_satisfaction = 1.0

	var char_id := character_def.npc_id if character_def else "scott"
	if forced_modifier != "":
		modifier = NPCRegistry.create_modifier_for_character(forced_modifier, char_id, unique_talk, PlayerStats, character_def)
	else:
		modifier = NPCRegistry.roll_modifier(char_id, unique_talk, PlayerStats, character_def)

	if modifier:
		modifier.on_npc_setup(self)
	if character_def:
		character_def.on_npc_setup(self)
	_talking(false)

func _institate(npc_source: NPC, seat: int, rec_marker: Marker3D, patience: float = 90.0, starting_dialogue: String = "start") -> void:
	setup_npc(npc_source, seat, rec_marker, patience, starting_dialogue)

func talk() -> void:
	if GameState.is_dialogue_open:
		return
	if not can_talk or speaking_title == "" or speaking_title == null:
		return
	if not unique_talk:
		var tool_ctrl := _get_tool_controller()
		var active_tool := _get_active_tool()
		var can_talk_with_tool: bool = tool_ctrl.can_npc_interact_with_tool(self, "talk") if tool_ctrl else ((not character_def or character_def.can_interact_with_tool(self, active_tool, "talk")) and (not modifier or modifier.can_interact_with_tool(self, active_tool, "talk")))
		if not can_talk_with_tool:
			if tool_ctrl:
				tool_ctrl.handle_npc_click(self, GameState.player)
			return
	if dialogue_resource:
		GameState.character_talking = self
		DialogueManager.show_dialogue_balloon_scene(custom_balloon, dialogue_resource, speaking_title, [self])

func _on_dialouge_started(_dialogue_resource: DialogueResource) -> void:
	if disable_patience:
		return
	if patience_timer.time_left > 0.0:
		_dialouge_paused_patience = patience_timer.time_left
		patience_timer.stop()

func _on_dialogue_ended(_dialogue_resource: DialogueResource) -> void:
	if disable_patience:
		return
	if _dialouge_paused_patience >= 0.0 and not is_leaving:
		patience_timer.start(maxf(0.01, _dialouge_paused_patience))
		_dialouge_paused_patience = -1.0

func can_accept_drink() -> bool:
	var base_ok: bool = not is_leaving and drink_list.size() > 0 and has_receipt_spawned and not GameState.is_dialogue_open
	if not base_ok:
		return false
	if character_def and not character_def.can_accept_drink(self):
		return false
	if modifier and not modifier.can_accept_drink(self):
		return false
	return true

func set_highlight(enabled: bool) -> void:
	if _is_highlighted == enabled:
		return
	_is_highlighted = enabled
	if enabled:
		_original_modulate = modulate
		modulate = _original_modulate * Color(1.5, 1.5, 0.4, 1.0)
	else:
		modulate = _original_modulate

func show_floating_feedback(message: String) -> void:
	if not is_inside_tree():
		return
	var label3d := Label3D.new()
	label3d.text = message
	label3d.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label3d.no_depth_test = true
	label3d.font_size = 48
	label3d.outline_size = 12
	label3d.modulate = Color(1.0, 0.9, 0.35, 1.0)
	var p_scale: float = character_def.patience_scale if character_def else 1.0
	var inv := 0.5 / maxf(base_scale.x, 0.01)
	label3d.scale = Vector3.ONE * (minf(10.0, inv) * p_scale)
	label3d.position = Vector3(0.0, 1.35, 0.1)
	add_child(label3d)

	var tween := create_tween().set_parallel(true)
	tween.tween_property(label3d, "position:y", label3d.position.y + 0.55, 1.0)
	tween.tween_property(label3d, "modulate:a", 0.0, 1.0)
	tween.chain().tween_callback(label3d.queue_free)

func _moving_to(to: Marker3D) -> void:
	var tween = get_tree().create_tween()
	tween.set_trans(Tween.TRANS_SINE)
	tween.set_ease(Tween.EASE_OUT)
	var offset := character_def.get_seat_offset() if character_def else Vector3.ZERO
	tween.tween_property(self, "position", to.position + offset, 0.8)
	current_state = State.SIT
	await tween.finished
	_base_position = position
	_base_scale = scale
	if random_start_delay:
		await get_tree().create_timer(randf_range(0.0, bounce_duration)).timeout
	start_idle()

@export var bounce_height := 0.03      # world units
@export var bounce_duration := 1     # seconds for one full up-and-down
@export var squash_amount := 0.02      # 0 = no squash/stretch
@export var random_start_delay := true # desyncs multiple sprites

var _base_position: Vector3
var _base_scale: Vector3
var _idle_tween: Tween

func start_idle() -> void:
	stop_idle()
	var half := bounce_duration / 2.0
	_idle_tween = create_tween().set_loops()

	# Up (stretch tall)
	_idle_tween.tween_property(self, "position:y", _base_position.y + bounce_height, half) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_idle_tween.parallel().tween_property(self, "scale",
		_base_scale * Vector3(1.0 - squash_amount, 1.0 + squash_amount, 1.0), half) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

	# Down (squash flat)
	_idle_tween.tween_property(self, "position:y", _base_position.y, half) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_idle_tween.parallel().tween_property(self, "scale",
		_base_scale * Vector3(1.0 + squash_amount, 1.0 - squash_amount, 1.0), half) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)

func stop_idle() -> void:
	if _idle_tween and _idle_tween.is_valid():
		_idle_tween.kill()
	position = _base_position
	scale = _base_scale

func _show_drink_score_indicator(drink_score: float) -> void:
	var hud := HudIndicators.get_current()
	if hud:
		hud.show_drink_score_indicator(drink_score)

func _show_combo_indicators(combo_data: Dictionary) -> void:
	if float(combo_data.get("total_combo", 0.0)) <= 0.0:
		return
	var hud := HudIndicators.get_current()
	if hud and hud.has_method("show_combo_indicators"):
		hud.show_combo_indicators(combo_data)

# Serving and payouts
func deliver_cup(glass: Glasses) -> void:
	if not is_instance_valid(glass):
		return
	glass.drink_mix.cup_capacity = glass.size
	if glass.drink_mix.glass_type == "":
		var glass_hint := (glass.scene_file_path + " " + str(glass.name)).to_lower()
		if "shot" in glass_hint:
			glass.drink_mix.glass_type = "shot"
		elif "beer" in glass_hint:
			glass.drink_mix.glass_type = "beer"
	receive_drink(glass.drink_mix)
	var handled := false
	if modifier and modifier.consume_delivered_cup(self, glass):
		handled = true
	elif character_def and character_def.consume_delivered_cup(self, glass):
		handled = true
	if not handled:
		glass._dranked()

func receive_drink(mix: DrinkMix) -> float:
	var want = drink_list.pop_front()
	if want == null:
		return 0.0

	var wait_seconds: float = _active_order_wait_seconds if has_receipt_spawned else _total_spawn_wait_seconds
	PlayerStats.record_customer_wait(wait_seconds)

	var wanted_order: DrinkOrder = want if want is DrinkOrder else DrinkOrder.from_legacy_want(want)
	var attempt_override: Dictionary = modifier.evaluate_drink_attempt(self, mix, wanted_order) if modifier else {}
	if not attempt_override.get("rejected", false) and character_def:
		var char_override := character_def.evaluate_drink_attempt(self, mix, wanted_order)
		if not char_override.is_empty():
			attempt_override = char_override

	if attempt_override.get("rejected", false):
		var override_score: float = float(attempt_override.get("score", 0.0))
		if attempt_override.get("zero_satisfaction", false):
			customer_satisfaction = 0.0
		if attempt_override.get("clear_orders", false):
			drink_list.clear()
		if not (unique_talk and GameState.special_state) and GameState.seat_manager:
			GameState.seat_manager.register_order_served(false)
		_served_scores.append(override_score)
		_show_drink_score_indicator(override_score)
		_apply_reputation_impact(false, override_score)
		_calculate_payout(override_score, false, {}, mix)
		has_receipt_spawned = false
		if attempt_override.has("emo"):
			emo = str(attempt_override["emo"])
			_talking(false)
		if attempt_override.has("feedback") and str(attempt_override["feedback"]) != "":
			show_floating_feedback(str(attempt_override["feedback"]))
		_on_all_orders_completed(override_score)
		return override_score

	var score_data := DrinkScorer.score_drink(mix, wanted_order)
	if modifier:
		modifier.on_score_drink(self, mix, wanted_order, score_data)
		score_data["score"] = clampf(float(score_data["score"]), 0.0, 1.0)
	var drink_score: float = float(score_data["score"])
	var is_satisfactory: bool = drink_score >= SATISFACTORY_THRESHOLD
	score_data["is_satisfactory"] = is_satisfactory

	if drink_score >= HudIndicators.SCORE_THRESHOLD_PERFECT:
		PlayerStats.record_perfect_drink()

	if character_def:
		character_def.on_drink_served(self, mix, wanted_order, score_data)
	if modifier:
		modifier.on_drink_served(self, mix, wanted_order, score_data)

	if not is_satisfactory:
		customer_satisfaction = maxf(0.0, customer_satisfaction - (1.0 - drink_score))

	_served_scores.append(drink_score)
	_show_drink_score_indicator(drink_score)
	_replenish_patience(drink_score)
	_apply_reputation_impact(is_satisfactory, drink_score)
	var serve_combo_data: Dictionary = {}
	if not (unique_talk and GameState.special_state) and GameState.seat_manager:
		serve_combo_data = GameState.seat_manager.register_order_served(is_satisfactory)
	var combo_data := _calculate_combo(mix, wanted_order, is_satisfactory, serve_combo_data)
	_calculate_payout(drink_score, is_satisfactory, combo_data, mix)
	_show_combo_indicators(combo_data)

	has_receipt_spawned = false

	if drink_list.size() > 0:
		var col = get_node_or_null("Area3D/CollisionShape3D")
		if col:
			col.disabled = false
		can_talk = true
		speaking_title = _get_next_order_title()
		if is_instance_valid(patient_2d):
			patient_2d._recipt_obtain()
		return drink_score

	_on_all_orders_completed(drink_score)
	return drink_score

func _get_next_order_title() -> String:
	if dialogue_resource and dialogue_resource.get_titles().has("next_order"):
		return "next_order"
	return "start"

func _obtain_drink(drink: Variant) -> float:
	if drink is DrinkMix:
		return receive_drink(drink as DrinkMix)
	elif drink is Array:
		return receive_drink(DrinkMix.from_legacy_layers(drink as Array))
	return 0.0

func _replenish_patience(drink_score: float) -> void:
	var replenish_time := REPLENISH_BASE_TIME * drink_score
	if character_def:
		replenish_time = character_def.modify_patience_replenish(self, replenish_time, drink_score)
	if modifier:
		replenish_time = modifier.modify_patience_replenish(self, replenish_time, drink_score)
	if replenish_time > 0.0:
		var new_patience := minf(max_patience, patience_timer.time_left + replenish_time)
		patience_timer.start(maxf(0.01, new_patience))

func _apply_reputation_impact(is_satisfactory: bool, drink_score: float) -> void:
	var species_name := _get_species_display_name()
	if is_satisfactory:
		var overall_delta: float = OVERALL_REP_GAIN_ON_SATISFACTORY
		var species_delta: float = CHARACTER_REP_GAIN_ON_SATISFACTORY
		if character_def:
			overall_delta = character_def.modify_overall_reputation_delta(self, overall_delta, true, drink_score)
			species_delta = character_def.modify_character_reputation_delta(self, species_name, species_delta, true, drink_score)
		if modifier:
			overall_delta = modifier.modify_overall_reputation_delta(self, overall_delta, true, drink_score)
			species_delta = modifier.modify_character_reputation_delta(self, species_name, species_delta, true, drink_score)
		PlayerStats.add_overall_reputation(overall_delta)
		if not character_def or character_def.can_have_reputation:
			PlayerStats.change_species_reputation(species_name, species_delta)
	else:
		var species_delta: float = -((1.0 - drink_score) * CHARACTER_REP_LOSS_MULTIPLIER)
		if character_def:
			species_delta = character_def.modify_character_reputation_delta(self, species_name, species_delta, false, drink_score)
		if modifier:
			species_delta = modifier.modify_character_reputation_delta(self, species_name, species_delta, false, drink_score)
		if not character_def or character_def.can_have_reputation:
			PlayerStats.change_species_reputation(species_name, species_delta)

func _calculate_combo(mix: DrinkMix, wanted_order: DrinkOrder, is_satisfactory: bool, serve_combo_data: Dictionary = {}) -> Dictionary:
	var result := {
		"ingredient_count": 0,
		"extra_ingredients": 0,
		"ingredients_combo": 0.0,
		"is_shaken": false,
		"shaken_combo": 0.0,
		"serve_combo_streak": 0,
		"serve_combo_stacks": 0,
		"serve_combo": 0.0,
		"total_combo": 0.0,
		"multiplier": 1.0,
		"components": []
	}
	if not is_satisfactory or mix == null:
		return result

	var ingredient_count := 0
	for ing_id in mix.get_unique_ingredient_ids():
		if wanted_order == null or wanted_order.ingredients.is_empty() or not wanted_order.require_ingredient_match or wanted_order.ingredients.has(ing_id):
			ingredient_count += 1

	var extra_ingredients := maxi(0, ingredient_count - COMBO_MIN_INGREDIENTS)
	var ingredients_combo := snappedf(float(extra_ingredients) * COMBO_PER_EXTRA_INGREDIENT, 0.0001)

	var is_shaken := mix.has_processing("shaken")
	var shaken_combo := COMBO_SHAKEN_BONUS if is_shaken else 0.0

	var serve_combo_streak: int = int(serve_combo_data.get("streak", 0))
	var serve_combo_stacks: int = int(serve_combo_data.get("stacks", 0))
	var serve_combo: float = snappedf(float(serve_combo_data.get("bonus", 0.0)), 0.0001)

	var total_combo := snappedf(ingredients_combo + shaken_combo + serve_combo, 0.0001)
	var components: Array[Dictionary] = []

	if ingredients_combo > 0.0:
		components.append({
			"id": "ingredients",
			"label": "+%d%% ingredients" % roundi(ingredients_combo * 100.0),
			"value": ingredients_combo,
			"detail": "%d ingredients, %d after %d" % [ingredient_count, extra_ingredients, COMBO_MIN_INGREDIENTS]
		})
	if shaken_combo > 0.0:
		components.append({
			"id": "shaken",
			"label": "+%d%% shaken" % roundi(shaken_combo * 100.0),
			"value": shaken_combo,
			"detail": "Shaken"
		})
	if serve_combo > 0.0:
		components.append({
			"id": "serve_combo",
			"label": "+%d%% serve combo" % roundi(serve_combo * 100.0),
			"value": serve_combo,
			"detail": "%d in succession (%d stack%s)" % [serve_combo_streak, serve_combo_stacks, "" if serve_combo_stacks == 1 else "s"]
		})

	result["ingredient_count"] = ingredient_count
	result["extra_ingredients"] = extra_ingredients
	result["ingredients_combo"] = ingredients_combo
	result["is_shaken"] = is_shaken
	result["shaken_combo"] = shaken_combo
	result["serve_combo_streak"] = serve_combo_streak
	result["serve_combo_stacks"] = serve_combo_stacks
	result["serve_combo"] = serve_combo
	result["total_combo"] = total_combo
	result["multiplier"] = 1.0 + total_combo
	result["components"] = components
	return result

func _get_tip_breakdown(drink_score: float, is_satisfactory: bool) -> Dictionary:
	var species_name := _get_species_display_name()
	if not is_satisfactory or drink_score < SATISFACTORY_THRESHOLD:
		return {
			"is_satisfactory": false,
			"score_t": 0.0,
			"min_tip": 0.0,
			"max_tip": 0.0,
			"score_tip": 0.0,
			"overall_rep": PlayerStats.overall_reputation,
			"overall_rep_bonus": 0.0,
			"character_name": species_name,
			"species_name": species_name,
			"character_rep": 0.0,
			"character_rep_bonus": 0.0,
			"raw_tip": 0.0
		}

	var t := clampf((drink_score - SATISFACTORY_THRESHOLD) / (1.0 - SATISFACTORY_THRESHOLD), 0.0, 1.0)
	var min_tip := lerpf(TIP_MIN_AT_THRESHOLD, TIP_MIN_AT_PERFECT, t)
	var max_tip := lerpf(TIP_MAX_AT_THRESHOLD, TIP_MAX_AT_PERFECT, t)
	var score_tip := randf_range(min_tip, max_tip)

	var group_rep: float = PlayerStats.get_species_reputation(species_name) if (not character_def or character_def.can_have_reputation) else 0.0
	var overall_bonus := PlayerStats.overall_reputation * TIP_OVERALL_REP_MULTIPLIER
	var char_bonus := group_rep * TIP_CHARACTER_REP_MULTIPLIER
	var raw_tip := score_tip + overall_bonus + char_bonus

	return {
		"is_satisfactory": true,
		"score_t": t,
		"min_tip": min_tip,
		"max_tip": max_tip,
		"score_tip": score_tip,
		"overall_rep": PlayerStats.overall_reputation,
		"overall_rep_bonus": overall_bonus,
		"character_name": species_name,
		"species_name": species_name,
		"character_rep": group_rep,
		"character_rep_bonus": char_bonus,
		"raw_tip": raw_tip
	}

func _get_base_drink_price(mix: DrinkMix) -> float:
	if mix == null or mix.is_empty():
		return 0.0
	var total_price := 0.0
	var use_normalized := mix.cup_capacity <= 0.001
	var reference_amount := mix.get_total_amount() if use_normalized else AtomicFluidShaders.REFERENCE_CUP_SIZE
	if reference_amount <= 0.001:
		return 0.0
	for ing_id in mix.ingredients.keys():
		var amt := float(mix.ingredients[ing_id])
		if amt <= 0.001:
			continue
		var cup_percent := (amt / reference_amount) * 100.0
		total_price += cup_percent * AtomicFluidShaders.get_liquid_price_per_cup_percent(str(ing_id))
	return total_price

func _calculate_payout(drink_score: float, is_satisfactory: bool, combo_data: Dictionary = {}, mix: DrinkMix = null) -> void:
	var char_name := _get_character_display_name()
	var score_factor := drink_score if SCALE_BASE_PAYOUT_BY_SCORE else 1.0
	var quality_mult := SATISFACTORY_PAYOUT_MULTIPLIER if is_satisfactory else UNSATISFACTORY_PAYOUT_MULTIPLIER
	var base_price := _get_base_drink_price(mix) if mix != null else BASE_DRINK_PRICE
	var base_payout := base_price * score_factor * quality_mult
	var payment := base_payout

	var after_char_payout := payment
	if character_def:
		after_char_payout = character_def.modify_payout(self, base_price, is_satisfactory, drink_score, payment)
	var char_payout_delta := after_char_payout - payment
	payment = after_char_payout

	var after_mod_payout := payment
	if modifier:
		after_mod_payout = modifier.modify_payout(self, base_price, is_satisfactory, drink_score, payment)
	var mod_payout_delta := after_mod_payout - payment
	payment = after_mod_payout

	var tip_info := _get_tip_breakdown(drink_score, is_satisfactory)
	var raw_tip: float = float(tip_info["raw_tip"])
	var final_tip := 0.0

	if is_satisfactory and raw_tip > 0.0:
		var tip := raw_tip
		if modifier:
			tip = modifier.modify_tip(self, tip, is_satisfactory, drink_score)
		if character_def:
			tip = character_def.modify_tip(self, tip, is_satisfactory, drink_score)
		final_tip = maxf(MIN_SATISFACTORY_TIP, roundf(tip * dialogue_tip_multiplier + dialogue_tip_bonus))
	else:
		final_tip = maxf(0.0, roundf(dialogue_tip_bonus)) if dialogue_tip_bonus > 0.0 else 0.0

	dialogue_tip_bonus = 0.0

	payment += final_tip
	var pre_combo_payment := payment
	var combo_total: float = float(combo_data.get("total_combo", 0.0))
	var combo_multiplier: float = 1.0 + combo_total
	_last_combo_multiplier = combo_multiplier
	var combo_bonus: float = 0.0
	if combo_total > 0.0 and pre_combo_payment > 0.0:
		payment = pre_combo_payment * combo_multiplier
		combo_bonus = payment - pre_combo_payment
	payment = roundf(payment)
	var final_payment_with_jukebox := payment * jukebox_payout_multiplier
	payment_global += final_payment_with_jukebox
	if final_payment_with_jukebox > 0.0 and pre_combo_payment > 0.0:
		var tip_ratio := clampf(final_tip / pre_combo_payment, 0.0, 1.0)
		var tip_share := snappedf(final_payment_with_jukebox * tip_ratio, 0.01)
		var drink_share := final_payment_with_jukebox - tip_share
		_session_drinks_earned += drink_share
		_session_tips_earned += tip_share
	_payment_given = false

	var drink_num := _served_scores.size()
	var combo_components: Array = combo_data.get("components", []) if combo_data.get("components", []) is Array else []
	var combo_pct := roundi(combo_total * 100.0)
	if combo_total > 0.0 and not combo_components.is_empty():
		var parts := PackedStringArray()
		for comp in combo_components:
			if comp is Dictionary:
				parts.append(str(comp.get("label", "")))
			_drink_combo_logs.append("Drink #%d: %s -> +%d%% (x%.2f) | $%.2f -> $%.2f (+$%.2f)" % [
				drink_num, ", ".join(parts), combo_pct, combo_multiplier, pre_combo_payment, payment, payment - pre_combo_payment
			])
	else:
		_drink_combo_logs.append("Drink #%d: None (0%%, x1.00) | $%.2f" % [drink_num, payment])

	print("Payout (Seat #%d, %s)" % [seat_num, char_name])
	print("  Base Drink Price: $%.2f (base=$%.2f, score=%.3f, score_factor=%.3f, quality_mult=%.2f, satisfactory=%s)" % [base_payout, base_price, drink_score, score_factor, quality_mult, str(is_satisfactory)])
	if not is_zero_approx(char_payout_delta) or not is_zero_approx(mod_payout_delta):
		print("  Payout Modifiers: character=%+.2f, modifier=%+.2f" % [char_payout_delta, mod_payout_delta])
	if is_satisfactory:
		print("  Tip Modifiers:")
		print("    - Drink score (%.3f): $%.2f [range: $%.2f - $%.2f]" % [drink_score, float(tip_info["score_tip"]), float(tip_info["min_tip"]), float(tip_info["max_tip"])])
		print("    - Overall rep (%.1f): +$%.2f" % [float(tip_info["overall_rep"]), float(tip_info["overall_rep_bonus"])])
		print("    - Species rep (%s: %.1f): +$%.2f" % [str(tip_info["species_name"]), float(tip_info["character_rep"]), float(tip_info["character_rep_bonus"])])
		print("  Final Tip: $%.2f" % final_tip)
	else:
		print("  Tip: $%.2f (Unsatisfactory drink score %.3f < %.2f)" % [final_tip, drink_score, SATISFACTORY_THRESHOLD])
	if combo_total > 0.0 and not combo_components.is_empty():
		print("  Combo:")
		for comp in combo_components:
			if comp is Dictionary:
				print("    - %s (%s)" % [str(comp.get("label", "")), str(comp.get("detail", ""))])
		print("    - Total Combo: +%d%% (x%.2f) | Pre-Combo: $%.2f -> Combo Bonus: +$%.2f -> Post-Combo: $%.2f" % [combo_pct, combo_multiplier, pre_combo_payment, combo_bonus, payment])
	else:
		print("  Combo: None (+0%, x1.00)")
	print("  This Drink Total: $%.2f | Accrued Session Total: $%.2f" % [payment, payment_global])

func _on_all_orders_completed(drink_score: float) -> void:
	var col = get_node_or_null("Area3D/CollisionShape3D")
	if col:
		col.disabled = false
	can_talk = true
	var effective_score := drink_score
	if not _served_scores.is_empty():
		var total_score := 0.0
		for s in _served_scores:
			total_score += s
		effective_score = total_score / float(_served_scores.size())
	_update_speaking_title(effective_score)
	if is_instance_valid(patient_2d):
		patient_2d._recipt_obtain()

func _update_speaking_title(drink_score: float) -> void:
	if not unique_talk:
		if drink_score >= POSITIVE_SCORE_THRESHOLD:
			speaking_title = "Positive"
		elif drink_score >= MID_SCORE_THRESHOLD:
			speaking_title = "Mid"
		else:
			speaking_title = "Negative"
	else:
		patience_timer.wait_time = 100.0
		patience_timer.stop()
		if drink_score >= POSITIVE_SCORE_THRESHOLD:
			speaking_title = "introduction_mid_good"
		elif drink_score >= MID_SCORE_THRESHOLD:
			speaking_title = "introduction_mid_mid"
		else:
			speaking_title = "introduction_mid_bad"

func _give_payment() -> void:
	if not _drink_combo_logs.is_empty():
		print("[Payout] Combo:")
		for entry in _drink_combo_logs:
			print("  " + entry)
		_drink_combo_logs.clear()
	print("[Payout] Giving final payment: $%.2f" % payment_global)
	PlayerStats.record_night_earnings(_session_drinks_earned, _session_tips_earned, payment_global)
	_session_drinks_earned = 0.0
	_session_tips_earned = 0.0
	PlayerStats._change_money(PlayerStats.money + payment_global, self)
	payment_global = 0.0
	_payment_given = true
	var col = get_node_or_null("Area3D/CollisionShape3D")
	if col and drink_list.size() <= 0:
		col.disabled = true
	_leaving()

# Orders
func _is_drink_name_unlocked(drink_name: String) -> bool:
	var recipe := DrinkRegistry.get_recipe(drink_name)
	if recipe:
		return DrinkRegistry.is_recipe_unlocked(recipe, PlayerStats)
	return DrinkRegistry.is_ingredient_unlocked(drink_name, PlayerStats)

func _make_order_from_name(drink_name: String) -> DrinkOrder:
	var char_id := character_def.npc_id if character_def else "scott"
	var sp_id := character_def.get_species_id() if character_def else "HUMAN"
	var recipe := DrinkRegistry.get_recipe(drink_name)
	if recipe:
		var recipe_order := DrinkRegistry.create_order_from_recipe(recipe, char_id, true, PlayerStats)
		if recipe_order.species_id == "":
			recipe_order.species_id = sp_id
		return recipe_order
	var order := DrinkOrder.new()
	order.character_id = char_id
	order.species_id = sp_id
	order.ingredients[drink_name.to_lower().strip_edges()] = 1.0
	order.ice_preference = DrinkRegistry.roll_ice_preference(DrinkRecipe.IcePreference.DONT_CARE, PlayerStats)
	return order

func _want_drink() -> Array:
	if speaking_title == "tutorial_walk":
		var tutorial_order := DrinkOrder.new()
		tutorial_order.character_id = character_def.npc_id if character_def else "shark"
		tutorial_order.species_id = character_def.get_species_id() if character_def else "HUMAN"
		tutorial_order.ingredients["gin"] = 1.0
		drink_list.push_back(tutorial_order)
		return drink_list.duplicate()

	if npc_resource and "default_orders" in npc_resource and not npc_resource.default_orders.is_empty():
		for d in npc_resource.default_orders:
			var d_str := str(d)
			if _is_drink_name_unlocked(d_str):
				drink_list.push_back(_make_order_from_name(d_str))
		if not drink_list.is_empty():
			if modifier:
				var typed: Array[DrinkOrder] = []
				typed.assign(drink_list)
				modifier.on_generate_orders(self, typed)
			return drink_list.duplicate()

	if character_def:
		var generated := character_def.generate_orders(self, modifier, PlayerStats)
		if modifier:
			modifier.on_generate_orders(self, generated)
		for order in generated:
			drink_list.push_back(order)
	else:
		var fallback_recipe := DrinkRegistry.pick_random_recipe(PlayerStats, "scott")
		var fallback_order := DrinkRegistry.create_order_from_recipe(fallback_recipe, "scott", true, PlayerStats) if fallback_recipe else _make_order_from_name("gin")
		var fallback_orders: Array[DrinkOrder] = [fallback_order]
		if modifier:
			modifier.on_generate_orders(self, fallback_orders)
		drink_list.push_back(fallback_order)

	return drink_list.duplicate()

func _item_print() -> String:
	if drink_list.is_empty():
		return ""
	var total: String = ""
	var cup = drink_list[0]
	if cup is DrinkOrder:
		var order := cup as DrinkOrder
		if order.recipe_name != "":
			total += order.recipe_name + "\n"
		var ing_dict: Dictionary = order.ingredients
		for ing_name in ing_dict:
			var pct: int = int(round(float(ing_dict[ing_name]) * 100.0))
			total += str(ing_name) + " " + str(pct) + "%\n"
		if character_def:
			total = character_def.format_order_text(order, total)
		if modifier:
			total = modifier.format_order_text(order, total)
	elif cup is Array:
		for item in cup:
			if item is Array and item.size() >= 2:
				var pct: int = int(round(float(item[1]) * 100.0))
				total += str(item[0]) + " " + str(pct) + "%\n"
	return total

func _current_order_text() -> String:
	if drink_list.is_empty():
		return ""
	var cup = drink_list[0]
	if cup is DrinkOrder:
		var order := cup as DrinkOrder
		if order.recipe_name != "":
			return order.recipe_name
		if not order.require_ingredient_match:
			return "Anything"
		var names := PackedStringArray()
		for ing_name in order.ingredients:
			names.append(str(ing_name).capitalize())
		if not names.is_empty():
			return " & ".join(names)
		return ""
	elif cup is Array:
		var names := PackedStringArray()
		for item in cup:
			if item is Array and item.size() >= 1:
				names.append(str(item[0]).capitalize())
		if not names.is_empty():
			return " & ".join(names)
	return ""

func _add_recipt() -> void:
	if has_receipt_spawned or drink_list.is_empty():
		return
	has_receipt_spawned = true
	_active_order_wait_seconds = 0.0
	if is_instance_valid(patient_2d) and patient_2d.has_method("_recipt_hide"):
		patient_2d._recipt_hide()
	var char_id: String = character_def.npc_id if character_def else get_character_id()
	if GameState.seat_manager:
		GameState.seat_manager.add_receipt(seat_num, str(_item_print()), char_id)

func _leaving() -> void:
	if is_leaving:
		return
	is_leaving = true
	set_highlight(false)
	if _bounce_tween and _bounce_tween.is_valid():
		_bounce_tween.kill()
	var tween = get_tree().create_tween()
	tween.set_trans(Tween.TRANS_SINE)
	tween.set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "global_position:x", -7.0, 1.5)

	await tween.finished
	if GameState.seat_manager:
		GameState.seat_manager.free_seat(seat_num)
	queue_free()

func _on_patience_timer_timeout() -> void:
	if is_leaving or disable_patience:
		return
	patience_timer.stop()
	PlayerStats.record_customer_timeout()
	print("[Payout] Patience timed out (seat #%d) -> PATIENCE_TIMEOUT_PAYOUT: $%.2f" % [seat_num, PATIENCE_TIMEOUT_PAYOUT])
	PlayerStats._change_money(PlayerStats.money + PATIENCE_TIMEOUT_PAYOUT, self)
	if GameState.seat_manager:
		GameState.seat_manager.on_patience_ended(seat_num)
	if not unique_talk:
		_leaving()

# Dialogue manager hooks
func _money_checking() -> void:
	print("Money: ", PlayerStats.money)
	print(PlayerStats.money > 0)

func _reset_night() -> void:
	if is_instance_valid(GameState.night_manager) and GameState.night_manager.has_method("_reset_night"):
		GameState.night_manager._reset_night()
	elif is_instance_valid(GameState.main_node) and GameState.main_node.has_method("_reset_night"):
		GameState.main_node._reset_night()

func _tutorial_enabler(scene_string: String) -> void:
	if scene_string == "Keys":
		return
	var scene_path := "res://UI/Tutorial/" + scene_string + ".tscn"
	if not ResourceLoader.exists(scene_path):
		return
	var tutorial_scene = load(scene_path).instantiate()
	var canvas = get_node_or_null("CanvasLayer")
	if canvas:
		canvas.add_child(tutorial_scene)
	else:
		add_child(tutorial_scene)

func _check_tutorial() -> bool:
	var canvas = get_node_or_null("CanvasLayer")
	var children = canvas.get_children() if canvas else []
	if children.is_empty() or children[0].is_queued_for_deletion():
		return true
	if children[0].has_method("_tutorial_finished"):
		var finished: bool = children[0]._tutorial_finished()
		if finished and children[0].has_method("_bye_bye"):
			children[0]._bye_bye()
		return finished
	return true

func night_popup(_arg = null) -> void:
	if GameState.gameplay_ui and GameState.gameplay_ui.has_method("_night_title_popup"):
		GameState.gameplay_ui._night_title_popup()

func hold_night_end(hold: bool = true) -> void:
	GameState.hold_night_end(hold)

# Dialogue hooks

func add_tip(amount: float) -> void:
	if is_zero_approx(amount):
		return
	if drink_list.size() > 0:
		dialogue_tip_bonus += amount
	elif not _payment_given:
		var prev_global := payment_global
		payment_global = maxf(0.0, payment_global + amount * _last_combo_multiplier)
		_session_tips_earned = maxf(0.0, _session_tips_earned + (payment_global - prev_global))
	else:
		add_money(amount)
		if amount > 0.0:
			PlayerStats.night_tips_earned += amount

func change_tip(amount: float) -> void:
	add_tip(amount)

func set_tip_multiplier(mult: float) -> void:
	dialogue_tip_multiplier = maxf(0.0, mult)

func add_money(amount: float) -> void:
	if not is_zero_approx(amount):
		PlayerStats._change_money(maxf(0.0, PlayerStats.money + amount), self)

func change_money(delta: float) -> void:
	add_money(delta)

func add_rep(delta: float) -> void:
	if not is_zero_approx(delta):
		PlayerStats.change_overall_reputation(delta)

func change_rep(overall_delta: float, char_delta: float = 0.0) -> void:
	if not is_zero_approx(overall_delta):
		PlayerStats.change_overall_reputation(overall_delta)
	if not is_zero_approx(char_delta):
		add_character_rep(char_delta)

func add_character_rep(delta: float, target_character: String = "") -> void:
	if is_zero_approx(delta):
		return
	var target_name := target_character if target_character != "" else _get_species_display_name()
	PlayerStats.change_species_reputation(target_name, delta)

func change_character_rep(delta: float, target_character: String = "") -> void:
	add_character_rep(delta, target_character)

func add_species_rep(delta: float, target_species: String = "") -> void:
	add_character_rep(delta, target_species)

func change_species_rep(delta: float, target_species: String = "") -> void:
	add_character_rep(delta, target_species)

func set_expression(expr_name: String) -> void:
	emo = expr_name
	_locked_frame = -1
	_talking(false)

func set_pose(frame_idx: int) -> void:
	var total_frames := maxi(1, hframes * vframes)
	_locked_frame = clampi(frame_idx, 0, total_frames - 1)
	frame = _locked_frame

func set_sprite_texture(tex_path: Variant) -> void:
	var new_tex: Texture2D = null
	if tex_path is Texture2D:
		new_tex = tex_path as Texture2D
	elif tex_path is String and ResourceLoader.exists(str(tex_path)):
		new_tex = load(str(tex_path)) as Texture2D
	if new_tex:
		texture = new_tex
		_update_patience_transform()

func set_tint(color_val: Variant) -> void:
	var col := Color.WHITE
	if color_val is Color:
		col = color_val as Color
	elif color_val is String:
		col = Color.from_string(str(color_val), Color.WHITE)
	_original_modulate = col
	modulate = col

func reset_tint() -> void:
	set_tint(Color.WHITE)

func shake_npc(intensity: float = 0.08, duration: float = 0.3) -> void:
	if not is_inside_tree():
		return
	var origin_x := position.x
	var steps := maxi(2, int(duration / 0.05))
	var tween := create_tween()
	for i in steps:
		var dir := -1.0 if (i % 2 == 0) else 1.0
		tween.tween_property(self, "position:x", origin_x + dir * intensity, 0.05)
	tween.tween_property(self, "position:x", origin_x, 0.05)

func hop_npc(height: float = 0.15) -> void:
	if not is_inside_tree():
		return
	var origin_y := position.y
	var tween := create_tween()
	tween.set_trans(Tween.TRANS_QUAD)
	tween.tween_property(self, "position:y", origin_y + height, 0.12).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "position:y", origin_y, 0.12).set_ease(Tween.EASE_IN)

func add_order(drink_name: String) -> void:
	drink_list.push_back(_make_order_from_name(drink_name))
	_sync_orders_and_receipt()

func change_order(drink_name: String) -> void:
	var order := _make_order_from_name(drink_name)
	if drink_list.is_empty():
		drink_list.push_back(order)
	else:
		drink_list[0] = order
	_sync_orders_and_receipt()

func clear_orders() -> void:
	drink_list.clear()
	_sync_orders_and_receipt()

func _sync_orders_and_receipt() -> void:
	if GameState.seat_manager:
		match seat_num:
			1: GameState.seat1_order = drink_list.duplicate()
			2: GameState.seat2_order = drink_list.duplicate()
			3: GameState.seat3_order = drink_list.duplicate()
		if has_receipt_spawned:
			GameState.seat_manager.update_receipt(seat_num, _item_print())

func leave() -> void:
	_leaving()

func set_dialogue(title: String) -> void:
	speaking_title = title

func set_story_flag(flag_name: String, val: Variant = true) -> void:
	GameState.set_story_flag(flag_name, val)

func get_story_flag(flag_name: String, default_val: Variant = false) -> Variant:
	return GameState.get_story_flag(flag_name, default_val)

func has_story_flag(flag_name: String) -> bool:
	return GameState.has_story_flag(flag_name)

# Input and hover interactions
func _on_interaction_input_event(camera_node: Node, event: InputEvent, _pos: Vector3, _norm: Vector3, _shape: int) -> void:
	if Ingredients.active_dragging_item != null:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if abs(camera_node.global_position.x - global_position.x) < 2 or unique_talk:
			var tool_ctrl := _get_tool_controller()
			if not unique_talk and tool_ctrl:
				if tool_ctrl.handle_npc_click(self, GameState.player):
					return
			if can_talk and speaking_title != "" and speaking_title != null:
				talk()

func _on_area_3d_mouse_entered() -> void:
	if Ingredients.active_dragging_item != null:
		return
	var tool_ctrl := _get_tool_controller()
	var active_tool := _get_active_tool()
	if tool_ctrl:
		tool_ctrl.handle_npc_hover(self, true)
	else:
		if character_def:
			character_def.on_npc_tool_hover(self, active_tool, true)
		if modifier:
			modifier.on_npc_tool_hover(self, active_tool, true)
	if not can_talk or speaking_title == "" or speaking_title == null:
		return
	if not unique_talk:
		var can_hover: bool = tool_ctrl.can_npc_interact_with_tool(self, "hover") if tool_ctrl else ((not character_def or character_def.can_interact_with_tool(self, active_tool, "hover")) and (not modifier or modifier.can_interact_with_tool(self, active_tool, "hover")))
		if not can_hover:
			return
	if GameState.player:
		GameState.player._update_hand("interact")

func _on_area_3d_mouse_exited() -> void:
	if Ingredients.active_dragging_item != null:
		return
	var tool_ctrl := _get_tool_controller()
	var active_tool := _get_active_tool()
	if tool_ctrl:
		tool_ctrl.handle_npc_hover(self, false)
	else:
		if character_def:
			character_def.on_npc_tool_hover(self, active_tool, false)
		if modifier:
			modifier.on_npc_tool_hover(self, active_tool, false)
	if GameState.player:
		GameState.player._update_hand("idle")

func _on_area_Obtain_drink_entered(area: Area3D) -> void:
	if area is Glasses and area.is_in_group("glass"):
		var glass := area as Glasses
		if glass.is_balls_dragging or not glass.is_being_served or glass.is_delivering or glass.is_consumed:
			return
		if not can_accept_drink():
			return
		deliver_cup(glass)

func _talking(open_mouth: bool = false) -> void:
	var total_frames := maxi(1, hframes * vframes)
	if _locked_frame >= 0:
		frame = clampi(_locked_frame, 0, total_frames - 1)
		return

	if character_def and not character_def.expressions.is_empty():
		var resolved := character_def.resolve_expression(emo, open_mouth, hframes, vframes)
		frame = clampi(int(resolved.get("frame", 0)), 0, total_frames - 1)
		return

	if npc_resource and "expressions" in npc_resource and npc_resource.expressions is Dictionary and npc_resource.expressions.has(emo):
		var base_f := int(npc_resource.expressions[emo])
		if open_mouth and hframes > 1 and base_f + 1 < total_frames:
			frame = base_f + 1
		else:
			frame = clampi(base_f, 0, total_frames - 1)
		return

	var frame_check := 0
	match emo:
		"netural", "neutral": frame_check = 0
		"happy": frame_check = 2
		"mad": frame_check = 4
		_: frame_check = 0
	if open_mouth and hframes > 1:
		frame_check += 1
	if frame_check < total_frames:
		frame = frame_check

func is_seated(target_id: String) -> bool:
	if not is_instance_valid(GameState.seat_manager):
		return false
	return GameState.seat_manager.is_character_seated(target_id)

func has_drink_unlocked(drink_id: String) -> bool:
	return PlayerStats.has_unlock("Drinks", drink_id.to_lower().strip_edges())

func has_ingredient_unlocked(ing_id: String) -> bool:
	return PlayerStats.has_unlock("Ingredients", ing_id) or PlayerStats.has_unlock("Tools", ing_id)

func has_upgrade_unlocked(upgrade_id: String) -> bool:
	var upg := UpgradeRegistry.get_upgrade(upgrade_id)
	if upg == null:
		return true
	return not upg.can_purchase(PlayerStats)

func _refresh_shelf_after_reward() -> void:
	if is_instance_valid(GameState.shelf_manager) and is_instance_valid(GameState.main_node):
		var counter_ref: Node3D = null
		if is_instance_valid(GameState.player) and "counter" in GameState.player and is_instance_valid(GameState.player.counter):
			counter_ref = GameState.player.counter
		else:
			counter_ref = GameState.main_node.get_node_or_null("Coutner") as Node3D
		GameState.shelf_manager.refresh_shelf_bottles(GameState.main_node, counter_ref)

func unlock_drink_reward(drink_id: String) -> void:
	var clean_id := drink_id.to_lower().strip_edges()
	if not PlayerStats.unlocks.has("Drinks"):
		PlayerStats.unlocks["Drinks"] = {}
	if not PlayerStats.unlocks["Drinks"].get(clean_id, false):
		PlayerStats.unlocks["Drinks"][clean_id] = true
		_refresh_shelf_after_reward()
		show_floating_feedback("Unlocked %s!" % clean_id.capitalize())

func unlock_ingredient_reward(ing_id: String) -> void:
	if PlayerStats.is_tool_ingredient(ing_id):
		PlayerStats.unlock_tool(ing_id)
	else:
		if not PlayerStats.unlocks.has("Ingredients"):
			PlayerStats.unlocks["Ingredients"] = {}
		PlayerStats.unlocks["Ingredients"][ing_id] = true
		NPCRegistry.on_ingredient_unlocked(ing_id, PlayerStats)
	_refresh_shelf_after_reward()
	show_floating_feedback("Unlocked %s!" % ing_id)

func unlock_upgrade_reward(upgrade_id: String) -> void:
	var upg := UpgradeRegistry.get_upgrade(upgrade_id)
	if upg == null or not upg.can_purchase(PlayerStats):
		return
	PlayerStats.unlock_upgrade(upgrade_id, 1)
	if is_instance_valid(GameState.gameplay_ui) and GameState.gameplay_ui.has_method("_refresh_banner_icons"):
		GameState.gameplay_ui._refresh_banner_icons()
	show_floating_feedback("Unlocked %s!" % upg.get_display_name())