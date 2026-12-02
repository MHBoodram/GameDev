class_name YecottNPC
extends HumanSpecies

func _init() -> void:
	npc_id = "yecott"
	display_name = "Yecott"
	sort_order = 95
	is_named = true
	can_spawn_randomly = false
	can_be_marketed = false
	can_have_reputation = false
	can_be_ghost = false
	disallowed_modifiers = ["GHOST"]

	npc_resource_path = "res://NPC/Resources/yecott.tres"
	dialogue_path = "res://NPC/Dialogue/yecott.dialogue"
	afternight_title = "afternight_1"

	expressions = {
		"netural": 0,
		"neutral": 0,
		"happy": 2,
		"mad": 4
	}

	add_appearance(NightPhase.AFTER_NIGHT, -1, "afternight_1", 0.0, {
		"role": "shopkeeper"
	})
