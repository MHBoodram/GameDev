class_name JimmyNPC
extends NPCCharacterBase

func _init() -> void:
	npc_id = "frederick"
	display_name = "Frederick"
	species_id = "TINY"
	sort_order = 4
	is_named = true
	is_default_for_species = false
	can_spawn_randomly = false
	spawn_weight = 1.0

	can_be_ghost = false
	disallowed_modifiers = ["GHOST"]

	npc_resource_path = "res://NPC/Resources/jimmy.tres"
	sprite_sheet_path = "res://Assets/NPC/Tiny/Tiny-Sheet.png"
	hframes = 6
	npc_scale = Vector3(0.05, 0.05, 0.05)
	seat_offset = Vector3(0.0, -0.8, 0.35)
	patience_y_offset = 8.5
	logo_frame = 1
	dialogue_path = "res://NPC/Dialogue/jimmy.dialogue"
	patience_time = 90.0

	expressions = {
		"netural": 0,
		"neutral": 0,
		"happy": 2,
		"mad": 4
	}
