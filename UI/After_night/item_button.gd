extends Button

var type : String = "Weapon"
var id : String  = "NA"
var parent_node : Control
var pick_3 : bool = false

func setup(text: String, type_: String,own: Control,yes_3: bool):
	parent_node = own
	type = type_
	pick_3 = yes_3
	id = text
	$Label.text = text
	print(type)
	match type:
		"Marketing":
			var ch := NPCRegistry.get_character(text)
			var texture: Texture2D = ch.get_icon_texture() if ch else null
			if texture == null and ResourceLoader.exists("res://Assets/NPC/UI/" + text + ".png"):
				texture = load("res://Assets/NPC/UI/" + text + ".png")
			if ch:
				$Label.text = ch.display_name
			$AspectRatioContainer/TextureRect.texture = texture
		"Ingredients":
			var ing_path := "res://Assets/Items/Ingreidents/" + text + ".png"
			var texture: Texture2D = null
			if ResourceLoader.exists(ing_path):
				texture = load(ing_path)
			elif text.to_lower() == "ice":
				texture = GarnishDefinitions.get_texture("ice", false)
			elif text.to_lower() == "garnishes" or text.to_lower() == "garnish":
				texture = GarnishDefinitions.get_texture("lemon_whole", false)
			elif GarnishDefinitions.is_known_id(text):
				texture = GarnishDefinitions.get_texture(text, false)
			if(texture != null):
				$AspectRatioContainer/TextureRect.texture = texture
			else:
				$AspectRatioContainer/TextureRect.texture = null
		"Drinks":
			var texture = load("res://Assets/Items/Drinks/" +text+ ".png")
			if(texture != null):
				$AspectRatioContainer/TextureRect.texture = texture
			else:
				$AspectRatioContainer/TextureRect.texture = null
	TooltipManager.set_tooltip_data(self, TooltipManager.get_shop_item_tooltip_data(id, type, 0, PlayerStats))

func _ready() -> void:
	#$SelectionRect.hide()
	$EquippedPanel.hide()
	InkTheme.apply_button_variant(self, "cream", false)
	InkTheme.apply_panel_variant($EquippedPanel, "gold", false, Vector4(0.0, 0.0, 0.0, 0.0))

func _on_resized() -> void:
	custom_minimum_size.y = get_rect().size.x

#func _on_selection_rect_focus_entered() -> void:
	#$SelectionRect.show()
#
#func _on_selection_rect_focus_exited() -> void:
	#$SelectionRect.hide()

func _on_pressed() -> void:
	if(parent_node && !pick_3):
		parent_node._add_or_remove_from_shopping_cart(self)
	elif(parent_node && pick_3):
		parent_node._go_next(self)

func _equip():
	$EquippedPanel.show()

func unequip():
	$EquippedPanel.hide()

func _get_name() -> String:
	return id

func _get_type() -> String:
	return type

func _on_mouse_entered() -> void:
	pass
