@tool
class_name InkProgressBar
extends ProgressBar

const PIXEL_CELL_DEFAULT := 2

const PRESET_PALETTES: Dictionary = {
	"beer": [
		Color("#8E4202"),
		Color("#B55606"),
		Color("#D97416"),
		Color("#E09A2E"),
		Color("#F2CB78"),
		Color("#FAF5E4"),
	],
	"green": [
		Color("#1E5624"),
		Color("#2E7D32"),
		Color("#3CA847"),
		Color("#6EC458"),
		Color("#B8E38E"),
	],
	"gold": [
		Color("#8C5D10"),
		Color("#B88220"),
		Color("#E0B354"),
		Color("#F0CE7A"),
		Color("#FAF5E4"),
	],
	"coral": [
		Color("#8A2F1B"),
		Color("#C35638"),
		Color("#DD6B4B"),
		Color("#EC8E70"),
		Color("#F7C6B2"),
	],
	"red": [
		Color("#6B1512"),
		Color("#99211C"),
		Color("#B82923"),
		Color("#DC4E44"),
		Color("#F29A8E"),
	],
	"slate": [
		Color("#2E4856"),
		Color("#436779"),
		Color("#5A8296"),
		Color("#82A6B8"),
		Color("#C2D8E2"),
	],
}

const BAYER4: Array[int] = [
	0, 8, 2, 10,
	12, 4, 14, 6,
	3, 11, 1, 9,
	15, 7, 13, 5,
]

@export_enum("beer", "green", "gold", "coral", "red", "slate", "custom") var palette_preset: String = "beer":
	set(v):
		palette_preset = v
		_invalidate_fill_texture()
		queue_redraw()

@export var custom_gradient_colors: PackedColorArray = PackedColorArray():
	set(v):
		custom_gradient_colors = v
		_invalidate_fill_texture()
		queue_redraw()

@export var track_color: Color = Color("#362B22"):
	set(v):
		track_color = v
		queue_redraw()

@export var border_color: Color = InkTheme.INK_DARK:
	set(v):
		border_color = v
		queue_redraw()

@export_range(1, 6, 1) var border_width: int = 2:
	set(v):
		border_width = maxi(1, v)
		_sync_label_layout()
		queue_redraw()

@export_range(1, 6, 1) var pixel_cell_size: int = PIXEL_CELL_DEFAULT:
	set(v):
		pixel_cell_size = maxi(1, v)
		_invalidate_fill_texture()
		queue_redraw()

@export var show_text_inside: bool = true:
	set(v):
		show_text_inside = v
		_refresh_label_text()

@export var bar_text: String = "":
	set(v):
		bar_text = v
		_refresh_label_text()

@export_enum("none", "ratio_int", "percent", "value_int") var auto_format: String = "ratio_int":
	set(v):
		auto_format = v
		_refresh_label_text()

@export var text_prefix: String = "":
	set(v):
		text_prefix = v
		_refresh_label_text()

@export var text_suffix: String = "":
	set(v):
		text_suffix = v
		_refresh_label_text()

@export var text_font_size: int = 20:
	set(v):
		text_font_size = maxi(8, v)
		_apply_label_style()
		_refresh_label_text()

@export var text_color: Color = InkTheme.PAPER_LIGHT:
	set(v):
		text_color = v
		_apply_label_style()
		_refresh_label_text()

@export var text_outline_color: Color = InkTheme.INK_DARK:
	set(v):
		text_outline_color = v
		_apply_label_style()
		_refresh_label_text()

@export_range(0, 8, 1) var text_outline_size: int = 3:
	set(v):
		text_outline_size = maxi(0, v)
		_apply_label_style()
		_refresh_label_text()

var _label: Label = null
var _fill_tex: ImageTexture = null
var _tex_w: int = 0
var _tex_h: int = 0
var _cached_inner_w: int = -1
var _cached_inner_h: int = -1
var _cached_palette_sig: String = ""

func _ready() -> void:
	show_percentage = false
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	set_meta("_ink_paper_styled", true)
	add_theme_stylebox_override("background", StyleBoxEmpty.new())
	add_theme_stylebox_override("fill", StyleBoxEmpty.new())
	_ensure_label()
	_apply_label_style()
	_sync_label_layout()
	_refresh_label_text()

	if not value_changed.is_connected(_on_value_updated):
		value_changed.connect(_on_value_updated)
	if not changed.is_connected(_on_range_changed):
		changed.connect(_on_range_changed)
	if not resized.is_connected(_on_resized):
		resized.connect(_on_resized)

func set_preset(preset_name: String) -> void:
	var clean := preset_name.to_lower().strip_edges()
	if palette_preset == clean:
		return
	palette_preset = clean

func set_gradient_colors(colors: PackedColorArray) -> void:
	custom_gradient_colors = colors
	palette_preset = "custom"

func set_bar_text(text_val: String) -> void:
	bar_text = text_val

func set_text_colors(col: Color, outline_col: Color = InkTheme.INK_DARK) -> void:
	text_color = col
	text_outline_color = outline_col

func set_progress_values(cur_val: float, max_val: float, text_override: String = "") -> void:
	max_value = maxf(max_val, min_value + 0.001)
	value = clampf(cur_val, min_value, max_value)
	if text_override != "":
		bar_text = text_override
	_refresh_label_text()
	queue_redraw()

func _on_value_updated(_v: float) -> void:
	_refresh_label_text()
	queue_redraw()

func _on_range_changed() -> void:
	_refresh_label_text()
	queue_redraw()

func _on_resized() -> void:
	_sync_label_layout()
	queue_redraw()

func _ensure_label() -> void:
	if is_instance_valid(_label):
		return
	_label = get_node_or_null("__InkBarLabel") as Label
	if not is_instance_valid(_label):
		_label = Label.new()
		_label.name = "__InkBarLabel"
		_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_label.autowrap_mode = TextServer.AUTOWRAP_OFF
		_label.set_meta("ink_paper_ignore", true)
		add_child(_label)

func _sync_label_layout() -> void:
	if not is_instance_valid(_label):
		return
	var pad_x := float(border_width + 4)
	_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_label.offset_left = pad_x
	_label.offset_right = -pad_x
	_label.offset_top = 0.0
	_label.offset_bottom = 0.0

func _apply_label_style() -> void:
	if not is_node_ready():
		return
	_ensure_label()
	if not is_instance_valid(_label):
		return
	_label.add_theme_font_override("font", InkTheme.get_font())
	_label.add_theme_font_size_override("font_size", text_font_size)
	_label.add_theme_color_override("font_color", text_color)
	_label.add_theme_color_override("font_outline_color", text_outline_color)
	_label.add_theme_constant_override("outline_size", text_outline_size)

func _resolve_display_text() -> String:
	if not show_text_inside:
		return ""
	if bar_text != "":
		return bar_text
	match auto_format:
		"ratio_int":
			return "%s%d / %d%s" % [text_prefix, roundi(value), roundi(max_value), text_suffix]
		"percent":
			var pct := roundi(ratio * 100.0)
			return "%s%d%%%s" % [text_prefix, pct, text_suffix]
		"value_int":
			return "%s%d%s" % [text_prefix, roundi(value), text_suffix]
		_:
			return ""

func _refresh_label_text() -> void:
	if not is_node_ready():
		return
	_ensure_label()
	if not is_instance_valid(_label):
		return
	var resolved := _resolve_display_text()
	_label.visible = show_text_inside and resolved != ""
	if not _label.visible:
		return
	if Engine.is_editor_hint():
		_label.text = resolved
	else:
		TextIcons.set_text(_label, resolved)

func _get_active_palette() -> Array[Color]:
	var out: Array[Color] = []
	if palette_preset == "custom" and not custom_gradient_colors.is_empty():
		for c in custom_gradient_colors:
			out.append(c)
		return out
	var key := palette_preset.to_lower().strip_edges()
	var raw: Array = PRESET_PALETTES.get(key, PRESET_PALETTES["beer"]) as Array
	for c in raw:
		if c is Color:
			out.append(c as Color)
	if out.is_empty():
		out.append(InkTheme.GOLD_ACTIVE)
	return out

func _invalidate_fill_texture() -> void:
	_cached_inner_w = -1
	_cached_inner_h = -1
	_cached_palette_sig = ""

func _ensure_fill_texture(inner_w: int, inner_h: int) -> void:
	var palette := _get_active_palette()
	var sig := palette_preset
	if palette_preset == "custom":
		for c in palette:
			sig += "|" + str(c)
	if _fill_tex != null and _cached_inner_w == inner_w and _cached_inner_h == inner_h and _cached_palette_sig == sig:
		return
	_cached_inner_w = inner_w
	_cached_inner_h = inner_h
	_cached_palette_sig = sig
	_tex_w = maxi(1, ceili(float(inner_w) / float(pixel_cell_size)))
	_tex_h = maxi(1, ceili(float(inner_h) / float(pixel_cell_size)))
	_fill_tex = _generate_dithered_gradient_texture(_tex_w, _tex_h, palette)

static func _generate_dithered_gradient_texture(width: int, height: int, palette: Array[Color]) -> ImageTexture:
	var img := Image.create(width, height, false, Image.FORMAT_RGBA8)
	var steps := palette.size() - 1
	if steps <= 0:
		img.fill(palette[0] if not palette.is_empty() else Color.WHITE)
		return ImageTexture.create_from_image(img)

	for y in height:
		var v := float(y) / float(maxi(height - 1, 1))
		for x in width:
			var u := float(x) / float(maxi(width - 1, 1))
			var grad_t := clampf(pow(u, 1.10) + (0.5 - v) * 0.06, 0.0, 1.0)
			var scaled := grad_t * float(steps)
			var idx0 := mini(int(floorf(scaled)), steps)
			var idx1 := mini(idx0 + 1, steps)
			var frac := scaled - float(idx0)
			var threshold := (float(BAYER4[(x & 3) + ((y & 3) << 2)]) + 0.5) / 16.0
			var chosen: Color = palette[idx1] if frac > threshold else palette[idx0]
			img.set_pixel(x, y, chosen)

	return ImageTexture.create_from_image(img)

func _draw() -> void:
	if size.x <= 4.0 or size.y <= 4.0:
		return

	var bw := float(border_width)
	var inner_x := bw
	var inner_y := bw
	var inner_w := maxf(1.0, size.x - bw * 2.0)
	var inner_h := maxf(1.0, size.y - bw * 2.0)

	_ensure_fill_texture(int(roundf(inner_w)), int(roundf(inner_h)))

	draw_rect(Rect2(inner_x, inner_y, inner_w, inner_h), track_color, true)

	var r := clampf((value - min_value) / maxf(max_value - min_value, 0.0001), 0.0, 1.0)
	var fill_w := inner_w * r
	if fill_w > 0.5 and _fill_tex != null:
		var src_w := maxf(0.01, (fill_w / inner_w) * float(_tex_w))
		draw_texture_rect_region(
			_fill_tex,
			Rect2(inner_x, inner_y, fill_w, inner_h),
			Rect2(0.0, 0.0, src_w, float(_tex_h))
		)

	draw_rect(Rect2(0.0, 0.0, size.x, bw), border_color, true)
	draw_rect(Rect2(0.0, size.y - bw, size.x, bw), border_color, true)
	draw_rect(Rect2(0.0, 0.0, bw, size.y), border_color, true)
	draw_rect(Rect2(size.x - bw, 0.0, bw, size.y), border_color, true)