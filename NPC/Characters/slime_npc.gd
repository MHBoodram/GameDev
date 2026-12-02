class_name SlimeNPC
extends SlimeSpecies

func _init() -> void:
	npc_id = "slime"
	display_name = "Slime"
	sort_order = 3
	is_named = false
	can_spawn_randomly = true
	base_spawn_weight = 2.0
	spawn_weight = 2.0
	default_marketing_weight = 1.0

	npc_resource_path = "res://NPC/Resources/slime.tres"
	sprite_sheet_path = "res://Assets/NPC/Slime/slime-Sheet.png"
	if ResourceLoader.exists(sprite_sheet_path):
		sprite_sheet = load(sprite_sheet_path) as Texture2D
	hframes = 6
	dialogue_path = "res://NPC/Dialogue/Slime.dialogue"
	patience_time = 90.0

	expressions = {
		"netural": 0,
		"neutral": 0,
		"happy": 2,
		"mad": 4
	}
