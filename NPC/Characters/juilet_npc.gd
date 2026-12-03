class_name JuiletNPC
extends TinySpecies

func _init() -> void:
	super()
	npc_id = "juilet"
	display_name = "Juilet"
	sort_order = 14
	is_named = true
	base_spawn_weight = 2.0
	spawn_weight = 2.0
	default_marketing_weight = 1.0
	
	npc_scale = Vector3(0.1, 0.1, 0.1)
	seat_offset.y = -0.45
	seat_offset.z = 0.3
	patience_scale = 0.3
	patience_offset.y = -.6
	patience_offset.z = 0.3

	sprite_sheet_path = "res://Assets/NPC/Tiny/Juilet-Sheet.png"
	hframes = -1
	dialogue_path = "res://NPC/Dialogue/Juilet.dialogue"
	patience_time = 90.0

	expressions = {
		"netural": 0,
		"neutral": 0,
		"happy": 2,
		"mad": 4
	}