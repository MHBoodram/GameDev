class_name GloopNPC
extends SlimeSpecies

func _init() -> void:
	npc_id = "gloop"
	display_name = "Gloop"
	sort_order = 12
	is_named = true
	can_spawn_randomly = true
	base_spawn_weight = 2.0
	spawn_weight = 2.0
	default_marketing_weight = 1.0

	sprite_sheet_path = "res://Assets/NPC/Slime/slime-Sheet.png"
	hframes = -1
	dialogue_path = "res://NPC/Dialogue/Slime.dialogue"
	patience_time = 90.0

	expressions = {
		"netural": 0,
		"neutral": 0,
		"happy": 2,
		"mad": 4
	}