class_name SlimeSpecies
extends SpeciesBase

const LIKED_DRINKS: Dictionary = {
	"the_king_slime": 30,
}

const SPLIT_SCALE_MULTIPLIER := 0.75
const SATISFACTORY_BONUS_MULTIPLIER := 1.0
const UNSATISFACTORY_BONUS_MULTIPLIER := 0.0

func _init() -> void:
	species_id = "SLIME"
	species_display_name = "Slime"
	species_sort_order = 3
	logo_frame = 7
	icon_texture_path = "res://Assets/NPC/UI/slime.png"
	can_be_ghost = false
	disallowed_modifiers = ["GHOST"]

func is_unlocked(stats: Node = null) -> bool:
	if not super.is_unlocked(stats):
		return false
	if stats == null:
		return false
	if stats.has_method("has_knife_unlock") and stats.has_knife_unlock(false):
		return true
	if stats.has_method("has_unlock"):
		if stats.has_unlock("Ingredients", "Blood") or stats.has_unlock("Ingredients", "Mag") or stats.has_unlock("Tools", "Fishing_Rod"):
			return true
	return GameState != null and GameState.night >= 2

func get_order_count(_npc: Sprite3D, _modifier: RefCounted = null) -> int:
	return randi_range(1, 3)

func modify_payout(_npc: Sprite3D, base_price: float, is_satisfactory: bool, _drink_score: float, current_payment: float) -> float:
	var mult := SATISFACTORY_BONUS_MULTIPLIER if is_satisfactory else UNSATISFACTORY_BONUS_MULTIPLIER
	var bonus := base_price * mult
	print("  [SlimePayout] bonus: $%.2f (base_price=$%.2f * mult=%.2f)" % [bonus, base_price, mult])
	return current_payment + bonus

func on_npc_setup(npc: Sprite3D) -> void:
	if not is_instance_valid(npc):
		return
	var raw_state: Variant = npc.get("character_state")
	if raw_state is Dictionary:
		raw_state["is_slime"] = true
		raw_state["sliced"] = false
		raw_state["is_split_child"] = false

func on_npc_tool_hover(npc: Sprite3D, tool_id: String, is_hovered: bool) -> void:
	if not is_instance_valid(npc) or not npc.has_method("set_highlight"):
		return
	if is_hovered and tool_id == "knife" and _can_slice(npc):
		npc.set_highlight(true)
	elif not is_hovered:
		npc.set_highlight(false)

func on_npc_tool_click(npc: Sprite3D, tool_id: String, player: Node3D) -> bool:
	if tool_id != "knife":
		return false
	if not _is_slime_npc(npc):
		return false
	var target_ch: SpeciesBase = npc.get("character_def") as SpeciesBase
	if target_ch == null or target_ch.get_script() != get_script():
		return false
	if "is_leaving" in npc and npc.is_leaving:
		return true
	if "unique_talk" in npc and npc.unique_talk:
		return false
	if GameState.is_dialogue_open:
		return true
	if player and "in_game" in player and player.in_game:
		return true
	if GameState.gameplay_ui and "down" in GameState.gameplay_ui and GameState.gameplay_ui.down:
		return true
	if ShakerMinigame.active:
		return true

	var raw_state: Variant = npc.get("character_state")
	if not (raw_state is Dictionary):
		return false
	var state: Dictionary = raw_state

	if state.get("is_split_child", false):
		if npc.has_method("show_floating_feedback"):
			npc.show_floating_feedback("Too small to slice!")
		return true
	if state.get("sliced", false):
		if npc.has_method("show_floating_feedback"):
			npc.show_floating_feedback("Already sliced!")
		return true

	if not GameState.seat_manager:
		return false
	if GameState.seat_manager.get_empty_seat_count() <= 0:
		if npc.has_method("show_floating_feedback"):
			npc.show_floating_feedback("No empty seats!")
		return true

	state["sliced"] = true
	if npc.has_method("set_highlight"):
		npc.set_highlight(false)

	var child_source: NPC = target_ch.build_runtime_npc_resource()
	var child_npc: Base_NPC = GameState.seat_manager.spawn_customer(child_source, target_ch.get_effective_patience())
	if not is_instance_valid(child_npc):
		state["sliced"] = false
		return true

	child_npc.character_state["is_slime"] = true
	child_npc.character_state["sliced"] = true
	child_npc.character_state["is_split_child"] = true

	_play_slime_sfx(npc)
	_animate_split(npc, child_npc)
	return true

func _is_slime_npc(npc: Sprite3D) -> bool:
	if not is_instance_valid(npc):
		return false
	var raw_state: Variant = npc.get("character_state")
	if raw_state is Dictionary and bool(raw_state.get("is_slime", false)):
		return true
	var target_ch: SpeciesBase = npc.get("character_def") as SpeciesBase
	return target_ch is SlimeSpecies

func _can_slice(npc: Sprite3D) -> bool:
	if not _is_slime_npc(npc):
		return false
	if "is_leaving" in npc and npc.is_leaving:
		return false
	if "unique_talk" in npc and npc.unique_talk:
		return false
	var raw_state: Variant = npc.get("character_state")
	if not (raw_state is Dictionary):
		return false
	var state: Dictionary = raw_state
	return not state.get("sliced", false) and not state.get("is_split_child", false)

func _play_slime_sfx(npc: Node3D = null) -> void:
	GameState.play_sfx("play_stab", npc)
	GameState.play_sfx("play_slime", npc)

func _animate_split(parent_npc: Sprite3D, child_npc: Base_NPC) -> void:
	if is_instance_valid(parent_npc):
		_keep_patience_readable(parent_npc, SPLIT_SCALE_MULTIPLIER)
		var p_tween := parent_npc.create_tween()
		p_tween.tween_method(func(v: float) -> void:
			if is_instance_valid(parent_npc):
				parent_npc.set("visual_scale_multiplier", v)
				if parent_npc.has_method("_refresh_visual_scale"):
					parent_npc._refresh_visual_scale()
		, 1.0, 1.15, 0.06).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		p_tween.tween_method(func(v: float) -> void:
			if is_instance_valid(parent_npc):
				parent_npc.set("visual_scale_multiplier", v)
				if parent_npc.has_method("_refresh_visual_scale"):
					parent_npc._refresh_visual_scale()
		, 1.15, SPLIT_SCALE_MULTIPLIER, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	if is_instance_valid(child_npc):
		child_npc.global_position = parent_npc.global_position + Vector3(0.0, 0.0, 0.02)
		child_npc.visual_scale_multiplier = 0.25
		child_npc._refresh_visual_scale()
		_keep_patience_readable(child_npc, SPLIT_SCALE_MULTIPLIER)
		var c_tween := child_npc.create_tween()
		c_tween.tween_method(func(v: float) -> void:
			if is_instance_valid(child_npc):
				child_npc.visual_scale_multiplier = v
				child_npc._refresh_visual_scale()
		, 0.25, SPLIT_SCALE_MULTIPLIER, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _keep_patience_readable(target_npc: Sprite3D, target_mult: float) -> void:
	var patience_sprite := target_npc.get_node_or_null("Sprite3D") as Sprite3D
	if patience_sprite == null:
		return
	var b_scale: Variant = target_npc.get("base_scale")
	if b_scale is Vector3 and b_scale.x > 0.01:
		var effective_x: float = b_scale.x * target_mult
		var inv_factor: float = minf(2.2, 0.5 / maxf(effective_x, 0.01))
		patience_sprite.scale = Vector3.ONE * inv_factor
	if target_npc.has_method("_update_patience_transform"):
		target_npc._update_patience_transform()
