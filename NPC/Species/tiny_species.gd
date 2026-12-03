class_name TinySpecies
extends SpeciesBase

const IDEAL_FILL_RATIO := TINY_IDEAL_FILL_RATIO

func _init() -> void:
	species_id = "TINY"
	species_display_name = "Tiny"
	species_sort_order = 4
	logo_frame = 1
	icon_texture_path = "res://Assets/NPC/UI/tiny.png"
	can_spawn_randomly = false
	can_be_marketed = false
	is_tiny_summonable = true
	can_be_ghost = false
	disallowed_modifiers = ["GHOST"]
	npc_scale = Vector3(0.05, 0.05, 0.05)
	patience_scale = 0.7
	seat_offset = Vector3(0.0, -0.45, 0.35)
	patience_y_offset = 8.5

func is_unlocked(stats: Node = null) -> bool:
	if not super.is_unlocked(stats):
		return false
	if stats == null:
		return false
	if stats.has_method("is_tool_unlocked"):
		return stats.is_tool_unlocked("mag")
	if stats.has_method("has_unlock"):
		return stats.has_unlock("Ingredients", "Mag") or stats.has_unlock("Tools", "Mag")
	return true

func on_ingredient_unlocked(ingredient_key: String, stats: Node = null) -> void:
	if stats == null or display_name == "":
		return
	var lower := ingredient_key.to_lower().strip_edges()
	if lower == "mag":
		if stats.has_method("set_character_marketing"):
			stats.set_character_marketing(display_name, 1.0)

func generate_orders(npc: Sprite3D, modifier: RefCounted = null, stats: Node = null) -> Array[DrinkOrder]:
	if not get_liked_drinks().is_empty() or not get_required_ingredients().is_empty() or not get_required_drinks().is_empty():
		var generated := super.generate_orders(npc, modifier, stats)
		for order in generated:
			order.is_tiny = true
			order.ideal_fill_ratio = IDEAL_FILL_RATIO
		return generated

	var orders: Array[DrinkOrder] = []
	var count := maxi(1, get_order_count(npc, modifier))
	if modifier and modifier.has_method("modify_order_count"):
		count = maxi(1, int(modifier.modify_order_count(npc, count)))
	var sp_id := get_species_id()
	for _i in range(count):
		var order := DrinkOrder.new()
		order.character_id = npc_id
		order.species_id = sp_id
		order.is_tiny = true
		order.ideal_fill_ratio = IDEAL_FILL_RATIO
		order.proportion_tolerance = 0.35
		order.penalty_scale = 0.05
		order.require_ingredient_match = false
		order.ice_preference = DrinkRegistry.roll_ice_preference(DrinkRecipe.IcePreference.DONT_CARE, stats)
		orders.append(order)
	return orders

func format_order_text(order: DrinkOrder, base_text: String) -> String:
	if order and not order.require_ingredient_match:
		var fill_ratio: float = order.ideal_fill_ratio if order.ideal_fill_ratio > 0.0 else IDEAL_FILL_RATIO
		var pct: int = int(round(fill_ratio * 100.0))
		return super.format_order_text(order, "Anything " + str(pct) + "%\n")
	return super.format_order_text(order, base_text)

