# Example regular random customer extending HumanSpecies
# Copy this pattern into NPC/Characters to add a new patron without touching NPCRegistry
class_name RebeccaNPC
extends HumanSpecies

const LIKED_DRINKS: Dictionary = { # recipe id weight multipliers 0 means hated and > 1 means preferred
	"cherry_bomb": 0.5,
}

# Sets Scott identity spawn weights visual sprites dialogue and expression frame indexes
func _init() -> void:
	npc_id = "rebecca"
	display_name = "Rebecca"
	sort_order = 1
	is_named = true
	can_spawn_randomly = true
	base_spawn_weight = 5.0
	spawn_weight = 5.0
	default_marketing_weight = 1.0

	npc_resource_path = "res://NPC/Resources/Rebecca.tres"
	hframes = 6
	dialogue_path = "res://NPC/Dialogue/Rebecca.dialogue"
	patience_time = 90.0

	expressions = {
		"netural": 0,
		"neutral": 0,
		"happy": 2,
		"mad": 4,
		"surprised": 6,
		"alt": 8
	}
