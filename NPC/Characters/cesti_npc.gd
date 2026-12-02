class_name CestiNPC
extends VampireSpecies

func _init() -> void:
	npc_id = "cesti"
	display_name = "Cesti"
	sort_order = 2
	is_named = true
	can_spawn_randomly = true
	base_spawn_weight = 2.0
	spawn_weight = 2.0
	default_marketing_weight = 1.0

	npc_resource_path = "res://NPC/Resources/cesti.tres"
	sprite_sheet_path = "res://Assets/NPC/Vampire/Cesti-Sheet.png"
	if ResourceLoader.exists(sprite_sheet_path):
		sprite_sheet = load(sprite_sheet_path) as Texture2D
	hframes = 8
	dialogue_path = "res://NPC/Dialogue/cesti.dialogue"
	patience_time = 90.0

	expressions = {
		"netural": 0,
		"neutral": 0,
		"happy": 2,
		"mad": 4,
		"surprised": 6,
		"alt": 8
	}
