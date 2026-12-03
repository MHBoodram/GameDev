class_name FishSpecies
extends SpeciesBase

func _init() -> void:
	species_id = "FISH"
	species_display_name = "Fish"
	species_sort_order = 5
	logo_frame = 8
	icon_texture_path = "res://Assets/NPC/UI/fish.png"
	can_spawn_randomly = false
	can_be_marketed = false
	is_fish_summonable = true
	can_be_ghost = true

func is_unlocked(stats: Node = null) -> bool:
	if not super.is_unlocked(stats):
		return false
	if stats == null:
		return false
	if stats.has_method("is_tool_unlocked"):
		return stats.is_tool_unlocked("fishing_rod")
	if stats.has_method("has_unlock"):
		return stats.has_unlock("Tools", "Fishing_Rod") or stats.has_unlock("Ingredients", "Fishing_Rod")
	return true
