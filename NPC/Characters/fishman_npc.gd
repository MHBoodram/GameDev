class_name FishmanNPC
extends FishSpecies

func _init() -> void:
	super()
	npc_id = "fishman"
	display_name = "Fishman"
	sort_order = 10
	is_named = true
	base_spawn_weight = 3.0
	spawn_weight = 3.0
	default_marketing_weight = 1.0
	
	npc_resource_path = "res://NPC/Resources/fish.tres"
	sprite_sheet_path = "res://Assets/NPC/Fish/Fishman-Sheet.png"
	hframes = -1
	patience_time = 90.0

	expressions = {
		"netural": 0,
		"neutral": 0,
		"happy": 2,
		"mad": 4
	}
