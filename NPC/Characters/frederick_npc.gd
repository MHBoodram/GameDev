class_name FrederickNPC
extends TinySpecies

func _init() -> void:
	super()
	npc_id = "frederick"
	display_name = "Frederick"
	sort_order = 6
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
	
	npc_resource_path = "res://NPC/Resources/frederick.tres"
	sprite_sheet_path = "res://Assets/NPC/Tiny/Jimmy-Sheet.png"
	if ResourceLoader.exists(sprite_sheet_path):
		sprite_sheet = load(sprite_sheet_path) as Texture2D
	hframes = 6
	dialogue_path = "res://NPC/Dialogue/Frederick.dialogue"
	patience_time = 90.0

	expressions = {
		"netural": 0,
		"neutral": 0,
		"happy": 2,
		"mad": 4
	}
