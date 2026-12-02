class_name SlimeNPC
extends SlimeSpecies

func _init() -> void:
	npc_id = "slime"
	display_name = "Slime"
	sort_order = 3
	is_named = false
	can_spawn_randomly = true
	base_spawn_weight = 2.0
	spawn_weight = 2.0
	default_marketing_weight = 1.0

	npc_resource_path = "res://NPC/Resources/slime.tres"
	hframes = 1
	dialogue_path = "res://NPC/Dialogue/Slime.dialogue"
	patience_time = 90.0

	expressions = {
		"netural": {"frame": 0, "mouth_offset": 0},
		"neutral": {"frame": 0, "mouth_offset": 0},
		"happy": {"frame": 0, "mouth_offset": 0},
		"mad": {"frame": 0, "mouth_offset": 0}
	}