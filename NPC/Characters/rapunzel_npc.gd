class_name RapunzelNPC
extends VampireSpecies

func _init() -> void:
	npc_id = "rapunzel"
	display_name = "Rapunzel"
	sort_order = 16
	is_named = true
	can_spawn_randomly = true
	base_spawn_weight = 2.0
	spawn_weight = 2.0
	default_marketing_weight = 1.0

	sprite_sheet_path = "res://Assets/NPC/Vampire/rapunzel_vampire.png"
	hframes = 1
	patience_time = 90.0

	expressions = {
		"netural": {"frame": 0, "mouth_offset": 0},
		"neutral": {"frame": 0, "mouth_offset": 0},
		"happy": {"frame": 0, "mouth_offset": 0},
		"mad": {"frame": 0, "mouth_offset": 0}
	}