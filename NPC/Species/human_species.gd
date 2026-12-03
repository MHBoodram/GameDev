class_name HumanSpecies
extends SpeciesBase

func _init() -> void:
	species_id = "HUMAN"
	species_display_name = "Human"
	species_sort_order = 1
	logo_frame = 10
	icon_texture_path = "res://Assets/NPC/UI/human.png"
	can_be_ghost = true
