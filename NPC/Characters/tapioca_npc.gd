class_name TapiocaNPC
extends SlimeSpecies

func _init() -> void:
	npc_id = "tapioca"
	display_name = "Tapioca"
	sort_order = 5
	is_named = true
	can_spawn_randomly = true
	base_spawn_weight = 2.0
	spawn_weight = 2.0
	default_marketing_weight = 1.0

	npc_resource_path = "res://NPC/Resources/tapioca.tres"
	sprite_sheet_path = "res://Assets/NPC/Slime/slime_girl-Sheet.png"
	if ResourceLoader.exists(sprite_sheet_path):
		sprite_sheet = load(sprite_sheet_path) as Texture2D
	hframes = 6
	dialogue_path = "res://NPC/Dialogue/Tapioca.dialogue"
	patience_time = 90.0

	expressions = {
		"netural": 0,
		"neutral": 0,
		"happy": 2,
		"mad": 4
	}
