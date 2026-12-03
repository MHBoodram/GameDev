class_name VampireNPC
extends VampireSpecies

func _init() -> void:
	npc_id = "vampire"
	display_name = "Vampire"
	sort_order = 17
	is_named = false
	can_spawn_randomly = true
	base_spawn_weight = 2.0
	spawn_weight = 2.0
	default_marketing_weight = 1.0

	sprite_sheet_path = "res://Assets/NPC/Vampire/vampire.png"
	hframes = 1
	dialogue_path = "res://NPC/Dialogue/Vampire.dialogue"
	patience_time = 90.0

	expressions = {
		"netural": {"frame": 0, "mouth_offset": 0},
		"neutral": {"frame": 0, "mouth_offset": 0},
		"happy": {"frame": 0, "mouth_offset": 0},
		"mad": {"frame": 0, "mouth_offset": 0}
	}