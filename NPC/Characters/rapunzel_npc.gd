class_name RapunzelNPC 
#Make new class everytime for new npc
extends NPCCharacterBase

func _init() -> void:
	npc_id = "rapunzel"
	display_name = "Rapunzel"
	species_id = "VAMPIRE"
	sort_order = 5
	is_named = true
	is_default_for_species = false
	can_spawn_randomly = true
	spawn_weight = 1.0

	can_be_ghost = false
	disallowed_modifiers = ["GHOST"]
	
	npc_resource_path = "res://NPC/Dialogue/rapunzel.dialogue"
	sprite_sheet_path = "res://Assets/NPC/Vampire/Rapunzel-Sheet.png"
	hframes = 6
	dialogue_path = "res://NPC/Dialogue/rapunzel.dialogue"
	patience_time = 90.0

	expressions = {
		"netural": 0,
		"neutral": 0,
		"happy": 2,
		"mad": 4
	}
