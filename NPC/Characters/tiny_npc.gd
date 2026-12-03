class_name TinyNPC
extends TinySpecies

func _init() -> void:
	super()
	npc_id = "tiny"
	display_name = "Tiny"
	sort_order = 15
	is_named = false
	base_spawn_weight = 2.0
	spawn_weight = 2.0
	default_marketing_weight = 1.0

	sprite_sheet_path = "res://Assets/NPC/Tiny/Tiny-Sheet.png"
	hframes = -1
	dialogue_path = "res://NPC/Dialogue/Tiny.dialogue"
	patience_time = 90.0

	expressions = {
		"netural": 0,
		"neutral": 0,
		"happy": 2,
		"mad": 4
	}