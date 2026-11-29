extends Control

const TIER_COLORS: Array[Color] = [
	Color("#B82923"),
	InkTheme.CORAL_PRIMARY,
	InkTheme.GOLD_ACTIVE,
	Color("#9BB82E"),
	Color("#3CA847"),
]

@onready var status_card: PanelContainer = $StatusCard
@onready var timer: ProgressBar = $StatusCard/HBoxContainer/Timer
@onready var receipt_badge: PanelContainer = $StatusCard/HBoxContainer/ReceiptBadge

var _fill_style: StyleBoxFlat = null
var _last_tier: int = -1

func _ready() -> void:
	_apply_ink_paper_theme()

func _apply_ink_paper_theme() -> void:
	if is_instance_valid(status_card):
		InkTheme.apply_panel_variant(status_card, "cream", true, Vector4(9.0, 6.0, 9.0, 6.0))
	if is_instance_valid(receipt_badge):
		InkTheme.apply_panel_variant(receipt_badge, "gold", true, Vector4(4.0, 4.0, 4.0, 4.0))

	if is_instance_valid(timer):
		var bg := StyleBoxFlat.new()
		bg.bg_color = Color("#362B22")
		bg.border_color = InkTheme.INK_DARK
		bg.set_border_width_all(2)
		bg.set_corner_radius_all(4)
		bg.anti_aliasing = false
		timer.add_theme_stylebox_override("background", bg)

		_fill_style = StyleBoxFlat.new()
		_fill_style.bg_color = TIER_COLORS[4]
		_fill_style.border_color = Color(0.0, 0.0, 0.0, 0.0)
		_fill_style.set_border_width_all(2)
		_fill_style.set_corner_radius_all(4)
		_fill_style.anti_aliasing = false
		timer.add_theme_stylebox_override("fill", _fill_style)
		_last_tier = -1

func _setup(max_value: float, _type: String, _logo_frame_override: int = -1) -> void:
	_change_max_progress(max_value)
	_change_curent(max_value)

func _recipt_obtain() -> void:
	if is_instance_valid(receipt_badge):
		receipt_badge.show()

func _recipt_hide() -> void:
	if is_instance_valid(receipt_badge):
		receipt_badge.hide()

func _change_max_progress(change: float) -> void:
	if not is_instance_valid(timer):
		return
	timer.max_value = change
	timer.value = change
	_last_tier = -1

func _change_curent(change: float) -> void:
	if not is_instance_valid(timer):
		return
	timer.value = change
	var max_v: float = maxf(timer.max_value, 0.001)
	var tier: int = 4
	if max_v / 5.0 > change:
		tier = 0
	elif 2.0 * max_v / 5.0 > change:
		tier = 1
	elif 3.0 * max_v / 5.0 > change:
		tier = 2
	elif 4.0 * max_v / 5.0 > change:
		tier = 3

	if tier == _last_tier:
		return
	_last_tier = tier

	if _fill_style != null:
		_fill_style.bg_color = TIER_COLORS[tier]