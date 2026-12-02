class_name VampireSpecies
extends SpeciesBase

const REQUIRED_INGREDIENTS: Array[String] = [
	"blood",
]

func _init() -> void:
	species_id = "VAMPIRE"
	species_display_name = "Vampire"
	species_sort_order = 2
	logo_frame = 9
	icon_texture_path = "res://Assets/NPC/UI/vampire.png"
	can_be_ghost = false
	disallowed_modifiers = ["GHOST"]

func is_unlocked(stats: Node = null) -> bool:
	if not super.is_unlocked(stats):
		return false
	if stats == null:
		return false
	if stats.has_method("has_unlock") and not stats.has_unlock("Ingredients", "Blood"):
		return false
	if stats.has_method("has_knife_unlock"):
		return stats.has_knife_unlock(true)
	return true

func on_ingredient_unlocked(ingredient_key: String, stats: Node = null) -> void:
	if stats == null or display_name == "":
		return
	var lower := ingredient_key.to_lower().strip_edges()
	if lower == "blood" or lower == "knife":
		if stats.has_method("set_character_marketing"):
			stats.set_character_marketing(display_name, 1.0)

func get_drink_pool(stats: Node = null) -> Array[String]:
	var pool := super.get_drink_pool(stats)
	if stats and stats.has_method("has_unlock") and stats.has_unlock("Ingredients", "Blood"):
		if not pool.has("blood"):
			pool.append("blood")
	return pool
