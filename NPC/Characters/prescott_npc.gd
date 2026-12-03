class_name PrescottNPC
extends HumanSpecies

const LIKED_DRINKS: Dictionary = {
	"whiskey": 2.0,
	"the_old_man": 1.8,
	"ginger": 1.5,
}

func _init() -> void:
	npc_id = "prescott"
	display_name = "Prescott"
	sort_order = 2
	is_named = true
	can_spawn_randomly = true
	base_spawn_weight = 3.5
	spawn_weight = 3.5
	default_marketing_weight = 1.0
	min_night = 2

	is_ghost = true
	use_ghost_overlay = true
	can_be_ghost = true

	sprite_sheet_path = "res://Assets/NPC/Human/Scott-Sheet.png"
	if ResourceLoader.exists(sprite_sheet_path):
		sprite_sheet = load(sprite_sheet_path) as Texture2D
	hframes = 10
	dialogue_path = "res://NPC/Dialogue/Prescott.dialogue"
	patience_time = 100.0

	expressions = {
		"netural": 0,
		"neutral": 0,
		"happy": 2,
		"mad": 4,
		"surprised": 6,
		"alt": 8
	}

func on_npc_setup(npc: Sprite3D) -> void:
	if is_instance_valid(npc):
		npc.flip_h = true

func on_npc_clear(npc: Sprite3D) -> void:
	if is_instance_valid(npc):
		npc.flip_h = false