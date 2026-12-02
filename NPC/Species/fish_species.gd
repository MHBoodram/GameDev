class_name FishSpecies
extends SpeciesBase

const LIKED_DRINKS: Dictionary = {
	"fish_oil": 0.5,
}
const REQUIRED_INGREDIENTS: Array[String] = []
const REQUIRED_DRINKS: Array[String] = []

func _init() -> void:
	species_id = "FISH"
	display_name = "Fish"
	sort_order = 2
	logo_frame = 10
	npc_resource_path = "res://NPC/Resources/fish.tres"
	fallback_texture_path = "res://Assets/NPC/Fish/Fishman-Sheet.png"
	fallback_hframes = 6
	base_spawn_weight = 0.0
	default_marketing_weight = 1.0
	spawn_randomly = false
	can_be_ghost = false
