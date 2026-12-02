class_name TapiocaNPC 
#Make new class everytime for new npc
extends NPCCharacterBase

func _init() -> void:
	npc_id = "tapioca"
	display_name = "Tapioca"
	species_id = "SLIME"
	sort_order = 5
	is_named = true
	is_default_for_species = false
	can_spawn_randomly = true
	spawn_weight = 1.0

	can_be_ghost = false
	disallowed_modifiers = ["GHOST"]
	
	npc_resource_path = "res://NPC/Resources/tapioca.tres"
	sprite_sheet_path = "res://Assets/NPC/Slime/slime_girl-Sheet.png"
	hframes = 6
	dialogue_path = "res://NPC/Dialogue/Tapioca.dialogue"
	patience_time = 90.0

	expressions = {
		"netural": 0,
		"neutral": 0,
		"happy": 2,
		"mad": 4
	}
