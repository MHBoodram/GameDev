class_name JuiletNPC
extends TinySpecies

func _init() -> void:
	npc_id = "juilet"
	display_name = "Juilet"
	sort_order = 14
	is_named = true
	base_spawn_weight = 2.0
	spawn_weight = 2.0
	default_marketing_weight = 1.0

	sprite_sheet_path = "res://Assets/NPC/Tiny/Juilet-Sheet.png"
	hframes = -1
	patience_time = 90.0

	expressions = {
		"netural": 0,
		"neutral": 0,
		"happy": 2,
		"mad": 4
	}