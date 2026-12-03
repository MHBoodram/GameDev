class_name AngleNPC
extends FishSpecies

func _init() -> void:
	super()
	npc_id = "angle"
	display_name = "Angle"
	sort_order = 10
	is_named = true
	base_spawn_weight = 3.0
	spawn_weight = 3.0
	default_marketing_weight = 1.0
	
	npc_resource_path = "res://NPC/Resources/angle.tres"
	sprite_sheet_path = "res://Assets/NPC/Fish/Fishy-Sheet.png"
	hframes = -1
	dialogue_path = "res://NPC/Dialogue/Angle.dialogue"
	patience_time = 90.0

	expressions = {
		"netural": 0,
		"neutral": 0,
		"happy": 2,
		"mad": 4
	}