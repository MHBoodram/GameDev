class_name VictoriaNPC
extends VampireSpecies

func _init() -> void:
	npc_id = "victoria"
	display_name = "Victoria"
	sort_order = 16
	is_named = true
	can_spawn_randomly = true
	base_spawn_weight = 2.0
	spawn_weight = 2.0
	default_marketing_weight = 1.0
	
	npc_resource_path = "res://NPC/Resources/Victoria.tres"
	sprite_sheet_path = "res://Assets/NPC/Vampire/Victoria-Sheet.png"
	hframes = 6
	dialogue_path = "res://NPC/Dialogue/Victoria.dialogue"
	patience_time = 90.0

	expressions = {
		"netural": 0,
		"neutral": 0,
		"happy": 2,
		"mad": 4
	}
