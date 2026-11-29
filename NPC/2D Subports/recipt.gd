extends Control

@onready var seat_badge: PanelContainer = get_node_or_null("VBoxContainer/Header/SeatBadge")
@onready var seat_label: Label = get_node_or_null("VBoxContainer/Header/SeatBadge/SeatLabel")
@onready var customer_icon: TextureRect = get_node_or_null("VBoxContainer/Header/CustomerIconFrame/CustomerIcon")
@onready var placeholder_label: Label = get_node_or_null("VBoxContainer/Header/CustomerIconFrame/PlaceholderLabel")
@onready var drink_name_label: Label = get_node_or_null("VBoxContainer/Header/DrinkNameLabel")
@onready var divider: Control = get_node_or_null("VBoxContainer/Divider")
@onready var preview_card: PanelContainer = get_node_or_null("VBoxContainer/PreviewCard")
@onready var drink_preview: Control = get_node_or_null("VBoxContainer/PreviewCard/DrinkPreview")
@onready var order_label: Label = get_node_or_null("VBoxContainer/Label")

var _has_order_render: bool = false
var _seat_num: int = 1
var _drink_name: String = ""
var _current_order: DrinkOrder = null
var _current_species_def: SpeciesBase = null
var _current_modifier: ModifierBase = null
var _current_aspect_comp: float = 1.4715

func _ready() -> void:
	_apply_ink_theme()
	if order_label:
		order_label.visible = false
	_update_header_text()
	if SettingState and SettingState.has_signal("shaken_receipt_mode_changed"):
		if not SettingState.shaken_receipt_mode_changed.is_connected(_on_shaken_receipt_mode_changed):
			SettingState.shaken_receipt_mode_changed.connect(_on_shaken_receipt_mode_changed)

func _apply_ink_theme() -> void:
	theme = InkTheme.get_theme()
	var ink_font := InkTheme.get_font()

	if is_instance_valid(seat_badge):
		InkTheme.apply_panel_variant(seat_badge, "gold", false, Vector4(12.0, 4.0, 12.0, 4.0))
	if is_instance_valid(divider):
		InkTheme.style_divider(divider, false)
	if is_instance_valid(preview_card):
		InkTheme.apply_panel_variant(preview_card, "kraft", false, Vector4(10.0, 10.0, 10.0, 10.0))

	for lbl in [seat_label, drink_name_label, placeholder_label, order_label]:
		if is_instance_valid(lbl):
			lbl.add_theme_font_override("font", ink_font)
			lbl.add_theme_color_override("font_color", InkTheme.INK_DARK)
			lbl.add_theme_color_override("font_outline_color", InkTheme.INK_DARK)
			lbl.add_theme_constant_override("outline_size", 3 if lbl == seat_label else 4)

func _exit_tree() -> void:
	if SettingState and SettingState.has_signal("shaken_receipt_mode_changed"):
		if SettingState.shaken_receipt_mode_changed.is_connected(_on_shaken_receipt_mode_changed):
			SettingState.shaken_receipt_mode_changed.disconnect(_on_shaken_receipt_mode_changed)

func _on_shaken_receipt_mode_changed(_mode: String) -> void:
	refresh_drink_order()

func _update_header_text() -> void:
	if seat_label:
		seat_label.text = "#" + str(_seat_num)
	if drink_name_label:
		var header_text := _drink_name if _drink_name != "" else "Order"
		if not is_instance_valid(seat_label):
			header_text = "#" + str(_seat_num) + ((": " + _drink_name) if _drink_name != "" else "")
		drink_name_label.visible = true
		TextIcons.set_text(drink_name_label, header_text)

func _label_change(change: String) -> void:
	if _has_order_render:
		return
	if preview_card:
		preview_card.visible = false
	if drink_preview:
		drink_preview.visible = false
	if drink_name_label:
		TextIcons.set_text(drink_name_label, "Order")
	if order_label:
		order_label.visible = true
		var text_val := change if is_instance_valid(seat_label) else ("#" + str(_seat_num) + ": " + change)
		TextIcons.set_text(order_label, text_val)

func _set_drink_order(
	order: DrinkOrder,
	drink_name: String = "",
	species_def: SpeciesBase = null,
	modifier: ModifierBase = null,
	aspect_comp: float = 1.4715
) -> void:
	_has_order_render = true
	_current_order = order
	_current_species_def = species_def
	_current_modifier = modifier
	_current_aspect_comp = aspect_comp

	var resolved_name := drink_name.strip_edges()
	if resolved_name == "":
		resolved_name = ReceiptDrinkRenderer.get_order_display_name(order)

	_drink_name = resolved_name
	_update_header_text()

	if order_label:
		order_label.visible = false

	var tex := ReceiptDrinkRenderer.get_or_render_order_texture(order, species_def, modifier, aspect_comp)
	_apply_preview_texture(tex)

func refresh_drink_order() -> void:
	if not _has_order_render or _current_order == null:
		return
	var tex := ReceiptDrinkRenderer.get_or_render_order_texture(_current_order, _current_species_def, _current_modifier, _current_aspect_comp)
	_apply_preview_texture(tex)

func _apply_preview_texture(tex: Texture2D) -> void:
	if not is_instance_valid(drink_preview):
		push_warning("Recipt2D: DrinkPreview node missing!")
		return
	if is_instance_valid(preview_card):
		preview_card.visible = (tex != null)
	drink_preview.visible = true
	if drink_preview is TextureRect:
		(drink_preview as TextureRect).texture = tex
	elif drink_preview is AspectRatioContainer:
		if tex != null and tex.get_height() > 0:
			(drink_preview as AspectRatioContainer).ratio = float(tex.get_width()) / float(tex.get_height())
		var tex_rect := drink_preview.get_node_or_null("Texture") as TextureRect
		if is_instance_valid(tex_rect):
			tex_rect.texture = tex
	else:
		for child in drink_preview.get_children():
			drink_preview.remove_child(child)
			child.queue_free()
		if tex != null:
			var rect := TextureRect.new()
			rect.texture = tex
			rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
			drink_preview.add_child(rect)

func clear_drink_order() -> void:
	_has_order_render = false
	_drink_name = ""
	_current_order = null
	_current_species_def = null
	_current_modifier = null
	_update_header_text()
	_apply_preview_texture(null)
	_set_customer_icon_modulate(Color.WHITE)
	if order_label:
		order_label.visible = false
		order_label.text = ""

func _set_seat_number(seat_num: int) -> void:
	_seat_num = seat_num
	_update_header_text()

func _set_customer_race(_race: String) -> void:
	pass

func _set_customer_icon(icon_texture: Texture2D) -> void:
	if customer_icon:
		customer_icon.texture = icon_texture
	if placeholder_label:
		placeholder_label.visible = (icon_texture == null)

func _set_customer_icon_modulate(color: Color) -> void:
	if customer_icon:
		customer_icon.modulate = color