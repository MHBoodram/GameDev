extends Control

const VIEWPORT_WIDTH: float = 500.0
const BADGE_TEX_SIZE: int = 64
const BADGE_MARGIN: int = 6
const BADGE_RADIUS: float = 1.5
const DRINK_NAME_MAX_SIZE: int = 96
const DRINK_NAME_MIN_SIZE: int = 28

static var _seat_badge_style: StyleBoxTexture = null

@onready var hover_outline: Panel = get_node_or_null("HoverOutline")
@onready var paper_panel: Panel = get_node_or_null("PaperPanel")
@onready var seat_badge: PanelContainer = get_node_or_null("VBoxContainer/Header/SeatBadge")
@onready var seat_label: Label = get_node_or_null("VBoxContainer/Header/SeatBadge/SeatLabel")
@onready var drink_name_label: Label = get_node_or_null("VBoxContainer/Header/DrinkNameLabel")
@onready var preview_card: PanelContainer = get_node_or_null("VBoxContainer/PreviewCard")
@onready var drink_preview: Control = get_node_or_null("VBoxContainer/PreviewCard/DrinkPreview")
@onready var order_label: Label = get_node_or_null("VBoxContainer/Label")

var _has_order_render: bool = false
var _seat_num: int = 1
var _drink_name: String = ""
var _last_header_text: String = "Order"
var _fitted_font_size: int = -1
var _fitted_outline_size: int = -1
var _is_fitting_header: bool = false
var _current_order: DrinkOrder = null
var _current_character_def: SpeciesBase = null
var _current_modifier: ModifierBase = null
var _current_aspect_comp: float = 1.0

func _ready() -> void:
	_apply_ink_theme()
	if order_label:
		order_label.visible = false
	if is_instance_valid(drink_name_label):
		drink_name_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_update_header_text()
	if SettingState and SettingState.has_signal("shaken_receipt_mode_changed"):
		if not SettingState.shaken_receipt_mode_changed.is_connected(_on_shaken_receipt_mode_changed):
			SettingState.shaken_receipt_mode_changed.connect(_on_shaken_receipt_mode_changed)

func _apply_ink_theme() -> void:
	theme = InkTheme.get_theme()
	var ink_font := InkTheme.get_font()

	if is_instance_valid(hover_outline):
		InkTheme.apply_panel_variant(hover_outline, "receipt_hover", false, Vector4(0.0, 0.0, 0.0, 0.0))
	if is_instance_valid(paper_panel):
		InkTheme.apply_panel_variant(paper_panel, "receipt_paper", false, Vector4(0.0, 0.0, 0.0, 0.0))
	if is_instance_valid(seat_badge):
		seat_badge.set_meta("_ink_paper_styled", true)
		seat_badge.add_theme_stylebox_override("panel", _get_seat_badge_style())
	if is_instance_valid(preview_card):
		InkTheme.apply_panel_variant(preview_card, "kraft", true, Vector4(8.0, 8.0, 8.0, 8.0))

	if is_instance_valid(seat_label):
		seat_label.add_theme_font_override("font", ink_font)
		seat_label.add_theme_font_size_override("font_size", 54)
		seat_label.add_theme_color_override("font_color", InkTheme.INK_DARK)
		seat_label.add_theme_color_override("font_outline_color", InkTheme.INK_DARK)
		seat_label.add_theme_constant_override("outline_size", 3)

	if is_instance_valid(drink_name_label):
		drink_name_label.add_theme_font_override("font", ink_font)
		drink_name_label.add_theme_color_override("font_color", InkTheme.INK_DARK)
		drink_name_label.add_theme_color_override("font_outline_color", InkTheme.INK_DARK)
		drink_name_label.add_theme_constant_override("outline_size", 5)

	if is_instance_valid(order_label):
		order_label.add_theme_font_override("font", ink_font)
		order_label.add_theme_font_size_override("font_size", 54)
		order_label.add_theme_color_override("font_color", InkTheme.INK_DARK)
		order_label.add_theme_color_override("font_outline_color", InkTheme.INK_DARK)
		order_label.add_theme_constant_override("outline_size", 4)

func set_hovered(enabled: bool) -> void:
	if is_instance_valid(hover_outline):
		hover_outline.visible = enabled

static func _get_seat_badge_style() -> StyleBoxTexture:
	if is_instance_valid(_seat_badge_style):
		return _seat_badge_style

	var tex := InkTheme._generate_box_texture(
		InkTheme.GOLD_ACTIVE,
		InkTheme.INK_DARK,
		BADGE_TEX_SIZE,
		BADGE_MARGIN,
		BADGE_RADIUS,
		1.55,
		0.45,
		709,
		false,
		false,
		false
	)
	var sb := StyleBoxTexture.new()
	sb.texture = tex
	sb.texture_margin_left = float(BADGE_MARGIN)
	sb.texture_margin_top = float(BADGE_MARGIN)
	sb.texture_margin_right = float(BADGE_MARGIN)
	sb.texture_margin_bottom = float(BADGE_MARGIN)
	sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT
	sb.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT
	sb.draw_center = true
	sb.content_margin_left = 9.0
	sb.content_margin_top = 3.0
	sb.content_margin_right = 9.0
	sb.content_margin_bottom = 3.0
	_seat_badge_style = sb
	return _seat_badge_style

func _exit_tree() -> void:
	if SettingState and SettingState.has_signal("shaken_receipt_mode_changed"):
		if SettingState.shaken_receipt_mode_changed.is_connected(_on_shaken_receipt_mode_changed):
			SettingState.shaken_receipt_mode_changed.disconnect(_on_shaken_receipt_mode_changed)

func _on_shaken_receipt_mode_changed(_mode: String) -> void:
	refresh_drink_order()

func _get_drink_name_available_width() -> float:
	var total_w := size.x if size.x > 100.0 else VIEWPORT_WIDTH
	var vbox := get_node_or_null("VBoxContainer") as Control
	var side_pad := 32.0
	if is_instance_valid(vbox):
		side_pad = absf(vbox.offset_left) + absf(vbox.offset_right)
	var badge_w := 0.0
	if is_instance_valid(seat_badge) and seat_badge.visible:
		badge_w = seat_badge.get_combined_minimum_size().x + 10.0
	return maxf(120.0, total_w - side_pad - badge_w - 6.0)

func _fit_drink_name_label(force_text_update: bool) -> void:
	if _is_fitting_header or not is_instance_valid(drink_name_label):
		return
	_is_fitting_header = true

	var ink_font := InkTheme.get_font()
	var max_w := _get_drink_name_available_width()
	var target_size := DRINK_NAME_MAX_SIZE
	var target_outline := 5

	if is_instance_valid(ink_font):
		var measure_text := TextIcons.strip_icons(_last_header_text, "W")
		for fs in range(DRINK_NAME_MAX_SIZE, DRINK_NAME_MIN_SIZE - 1, -2):
			var out_sz := clampi(roundi(float(fs) * 0.055), 2, 5)
			var measured_w := ink_font.get_string_size(measure_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + float(out_sz * 2)
			target_size = fs
			target_outline = out_sz
			if measured_w <= max_w:
				break

	if force_text_update or target_size != _fitted_font_size or target_outline != _fitted_outline_size:
		_fitted_font_size = target_size
		_fitted_outline_size = target_outline
		drink_name_label.add_theme_font_size_override("font_size", target_size)
		drink_name_label.add_theme_constant_override("outline_size", target_outline)
		drink_name_label.visible = true
		TextIcons.set_text(drink_name_label, _last_header_text)

	_is_fitting_header = false

func _update_header_text() -> void:
	if seat_label:
		seat_label.text = "#" + str(_seat_num)
	if drink_name_label:
		var header_text := _drink_name if _drink_name != "" else "Order"
		if not is_instance_valid(seat_label):
			header_text = "#" + str(_seat_num) + ((": " + _drink_name) if _drink_name != "" else "")
		_last_header_text = header_text.replace("\n", " ").strip_edges()
		_fit_drink_name_label(true)

func _label_change(change: String) -> void:
	if _has_order_render:
		return
	if preview_card:
		preview_card.visible = false
	if drink_preview:
		drink_preview.visible = false
	if drink_name_label:
		_last_header_text = "Order"
		_fit_drink_name_label(true)
	if order_label:
		order_label.visible = true
		var text_val := change if is_instance_valid(seat_label) else ("#" + str(_seat_num) + ": " + change)
		TextIcons.set_text(order_label, text_val)

func _set_drink_order(
	order: DrinkOrder,
	drink_name: String = "",
	character_def: SpeciesBase = null,
	modifier: ModifierBase = null,
	aspect_comp: float = 1.0
) -> void:
	_has_order_render = true
	_current_order = order
	_current_character_def = character_def
	_current_modifier = modifier
	_current_aspect_comp = aspect_comp

	var resolved_name := drink_name.replace("\n", " ").strip_edges()
	if resolved_name == "":
		resolved_name = ReceiptDrinkRenderer.get_order_display_name(order).replace("\n", " ").strip_edges()

	_drink_name = resolved_name
	_update_header_text()

	if order_label:
		order_label.visible = false

	var tex := ReceiptDrinkRenderer.get_or_render_order_texture(order, character_def, modifier, aspect_comp)
	_apply_preview_texture(tex)

func refresh_drink_order() -> void:
	if not _has_order_render or _current_order == null:
		return
	var tex := ReceiptDrinkRenderer.get_or_render_order_texture(_current_order, _current_character_def, _current_modifier, _current_aspect_comp)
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
	_current_character_def = null
	_current_modifier = null
	set_hovered(false)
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

func _set_customer_icon(_icon_texture: Texture2D) -> void:
	pass

func _set_customer_icon_modulate(_color: Color) -> void:
	pass
