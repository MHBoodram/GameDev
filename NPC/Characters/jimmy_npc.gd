class_name JimmyNPC
extends TinySpecies

func _init() -> void:
	npc_id = "jimmy"
	display_name = "Jimmy"
	sort_order = 13
	is_named = true
	base_spawn_weight = 2.0
	spawn_weight = 2.0
	default_marketing_weight = 1.0

	sprite_sheet_path = "res://Assets/NPC/Tiny/Jimmy-Sheet.png"
	hframes = -1
	dialogue_path = "res://NPC/Dialogue/jimmy.dialogue"
	patience_time = 90.0

	expressions = {
		"netural": 0,
		"neutral": 0,
		"happy": 2,
		"mad": 4
	}
