extends CanvasLayer

# hud

const COINS_PER_PARTICLE := 5.0
const MAX_MONEY_ANIM_SECONDS := 5.0

@export var camera_movement_rotation: int = 10
@export var player: Node3D

var camera_rig: Camera = null
var hud_indicators: HudIndicators = null
var _species_rep_entries: Dictionary = {}
var _tracked_money_value: float = 0.0

@onready var left_container: VBoxContainer = $"Left Container"
@onready var mid_container: VBoxContainer = $"Mid Container"

@onready var right_container: VBoxContainer = $"Right Container"
@onready var ledger_card: PanelContainer = $"Right Container/LedgerCard"
@onready var money_title_label: Label = $"Right Container/LedgerCard/VBox/Money/TitleLabel"
@onready var money_label: Label = $"Right Container/LedgerCard/VBox/Money/Label"
@onready var money_particles: CPUParticles2D = $"Right Container/LedgerCard/VBox/Money/TextureRect/CPUParticles2D"
@onready var right_divider: ColorRect = $"Right Container/LedgerCard/VBox/RightDivider"
@onready var overall_rep_title: Label = $"Right Container/LedgerCard/VBox/OverallRow/TitleLabel"
@onready var overall_rep_value: Label = $"Right Container/LedgerCard/VBox/OverallRow/ValueLabel"
@onready var species_grid: GridContainer = $"Right Container/LedgerCard/VBox/SpeciesGrid"

var down: bool:
	get: return false

var is_transitioning: bool:
	get: return camera_rig.is_transitioning if camera_rig else false

var current_position: int:
	get: return camera_rig.current_position if camera_rig else 3
	set(val):
		if camera_rig: camera_rig.current_position = val

func _ready() -> void:
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam is Camera:
		camera_rig = cam as Camera
	$FishEye.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for btn_name in ["Left_Button", "Right_Button", "Bottom_button", "Up_button"]:
		var btn := get_node_or_null(btn_name) as Button
		if btn:
			btn.disabled = true
			btn.visible = false
			btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tool_circle := get_node_or_null("ToolCircle")
	if tool_circle:
		tool_circle.queue_free()
	GameState.gameplay_ui = self
	_apply_ink_theme()
	_setup_reputation_hud()
	_tracked_money_value = PlayerStats.money
	_sync_money_display(PlayerStats.money)
	set_shift_hud_visible(false)
	_setup_hud_indicators()

func _exit_tree() -> void:
	_disconnect_reputation_signals()

func _process(_delta: float) -> void:
	_refresh_species_unlock_states()

func _apply_ink_theme() -> void:
	var ink_font := InkTheme.get_font()
	if is_instance_valid(ledger_card):
		InkTheme.apply_panel_variant(ledger_card, "cream", false, Vector4(9.0, 6.0, 9.0, 7.0))
	if is_instance_valid(money_title_label):
		money_title_label.add_theme_font_override("font", ink_font)
		money_title_label.add_theme_color_override("font_color", InkTheme.INK_SEPIA_TITLE)
		money_title_label.add_theme_constant_override("outline_size", 0)
	if is_instance_valid(money_label):
		money_label.add_theme_font_override("font", ink_font)
		money_label.add_theme_color_override("font_color", InkTheme.INK_DARK)
		money_label.add_theme_constant_override("outline_size", 0)
	if is_instance_valid(right_divider):
		InkTheme.style_divider(right_divider, false)
	if is_instance_valid(overall_rep_title):
		overall_rep_title.add_theme_font_override("font", ink_font)
		overall_rep_title.add_theme_color_override("font_color", InkTheme.INK_SEPIA_TITLE)
		overall_rep_title.add_theme_constant_override("outline_size", 0)
	if is_instance_valid(overall_rep_value):
		overall_rep_value.add_theme_font_override("font", ink_font)
		overall_rep_value.add_theme_color_override("font_color", InkTheme.INK_DARK)
		overall_rep_value.add_theme_constant_override("outline_size", 0)

func _setup_reputation_hud() -> void:
	if not is_instance_valid(species_grid):
		return
	for child in species_grid.get_children():
		species_grid.remove_child(child)
		child.queue_free()
	_species_rep_entries.clear()

	species_grid.columns = 3
	species_grid.add_theme_constant_override("h_separation", 4)
	species_grid.add_theme_constant_override("v_separation", 3)

	PlayerStats.sync_species_registry()
	var ink_font := InkTheme.get_font()

	var chip_style := StyleBoxFlat.new()
	chip_style.bg_color = InkTheme.KRAFT_CARD
	chip_style.set_border_width_all(0)
	chip_style.set_corner_radius_all(4)
	chip_style.content_margin_left = 5.0
	chip_style.content_margin_top = 2.0
	chip_style.content_margin_right = 5.0
	chip_style.content_margin_bottom = 2.0
	chip_style.anti_aliasing = false

	for sp_info in NPCRegistry.get_reputation_species_list():
		var sp_id := str(sp_info["species_id"])
		var sp_name := str(sp_info["display_name"])
		var sp_icon_key := str(sp_info.get("icon_key", sp_id.to_lower()))

		var chip := PanelContainer.new()
		chip.name = "Rep_" + sp_id.to_lower()
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chip.set_meta("_ink_paper_styled", true)
		chip.add_theme_stylebox_override("panel", chip_style)

		var hbox := HBoxContainer.new()
		hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hbox.add_theme_constant_override("separation", 3)
		chip.add_child(hbox)

		var icon_tex: Texture2D = TextIcons.get_icon_texture(sp_icon_key)
		if icon_tex == null and sp_info.get("icon_texture") is Texture2D:
			icon_tex = sp_info.get("icon_texture") as Texture2D

		if icon_tex != null:
			var sp_icon := TextureRect.new()
			sp_icon.name = "Icon"
			sp_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			sp_icon.texture = icon_tex
			sp_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			sp_icon.custom_minimum_size = Vector2(18.0, 18.0)
			sp_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			sp_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			sp_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			hbox.add_child(sp_icon)
		else:
			var sp_lbl := Label.new()
			sp_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			sp_lbl.text = sp_name
			sp_lbl.add_theme_font_override("font", ink_font)
			sp_lbl.add_theme_font_size_override("font_size", 16)
			sp_lbl.add_theme_color_override("font_color", InkTheme.INK_SEPIA_TITLE)
			sp_lbl.add_theme_constant_override("outline_size", 0)
			hbox.add_child(sp_lbl)

		var val_lbl := Label.new()
		val_lbl.name = "Value"
		val_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		val_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		val_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		val_lbl.add_theme_font_override("font", ink_font)
		val_lbl.add_theme_font_size_override("font_size", 18)
		val_lbl.add_theme_color_override("font_color", InkTheme.INK_DARK)
		val_lbl.add_theme_constant_override("outline_size", 0)
		hbox.add_child(val_lbl)

		species_grid.add_child(chip)
		_species_rep_entries[sp_name.to_lower()] = {
			"species_id": sp_id,
			"display_name": sp_name,
			"chip": chip,
			"label": val_lbl,
		}

	_connect_reputation_signals()
	_sync_reputation_display()

func _connect_reputation_signals() -> void:
	if not PlayerStats:
		return
	if not PlayerStats.overall_reputation_changed.is_connected(_on_overall_reputation_changed):
		PlayerStats.overall_reputation_changed.connect(_on_overall_reputation_changed)
	if not PlayerStats.species_reputation_changed.is_connected(_on_species_reputation_changed):
		PlayerStats.species_reputation_changed.connect(_on_species_reputation_changed)

func _disconnect_reputation_signals() -> void:
	if not PlayerStats:
		return
	if PlayerStats.overall_reputation_changed.is_connected(_on_overall_reputation_changed):
		PlayerStats.overall_reputation_changed.disconnect(_on_overall_reputation_changed)
	if PlayerStats.species_reputation_changed.is_connected(_on_species_reputation_changed):
		PlayerStats.species_reputation_changed.disconnect(_on_species_reputation_changed)

func _rep_decimals(val: float) -> int:
	return 1 if absf(val - roundf(val)) >= 0.05 else 0

func _sync_reputation_display() -> void:
	if is_instance_valid(overall_rep_value):
		var ov := PlayerStats.overall_reputation
		NumberInterpolator.set_number(overall_rep_value, ov, "", "", _rep_decimals(ov))
	for key in _species_rep_entries.keys():
		var entry: Dictionary = _species_rep_entries[key]
		var sp_name := str(entry["display_name"])
		var lbl := entry["label"] as Label
		if is_instance_valid(lbl):
			var sp_rep := PlayerStats.get_species_reputation(sp_name)
			NumberInterpolator.set_number(lbl, sp_rep, "", "", _rep_decimals(sp_rep))
	_refresh_species_unlock_states()

func _refresh_species_unlock_states() -> void:
	for key in _species_rep_entries.keys():
		var entry: Dictionary = _species_rep_entries[key]
		var sp_id := str(entry["species_id"])
		var sp_name := str(entry["display_name"])
		var chip := entry["chip"] as PanelContainer
		if not is_instance_valid(chip):
			continue
		var unlocked := NPCRegistry.is_species_unlocked(sp_id, PlayerStats) or PlayerStats.get_species_reputation(sp_name) > 0.001
		var target_alpha := 1.0 if unlocked else 0.48
		if not is_equal_approx(chip.modulate.a, target_alpha):
			chip.modulate.a = target_alpha

func _on_overall_reputation_changed(new_value: float, _delta: float) -> void:
	if is_instance_valid(overall_rep_value):
		NumberInterpolator.interpolate(overall_rep_value, new_value, null, 0.45, "", "", _rep_decimals(new_value))

func _on_species_reputation_changed(species_name: String, new_value: float, _delta: float) -> void:
	var key := species_name.to_lower().strip_edges()
	if not _species_rep_entries.has(key):
		var info := NPCRegistry.get_species_info(species_name)
		if not info.is_empty():
			key = str(info["display_name"]).to_lower()
	if _species_rep_entries.has(key):
		var entry: Dictionary = _species_rep_entries[key]
		var lbl := entry["label"] as Label
		if is_instance_valid(lbl):
			NumberInterpolator.interpolate(lbl, new_value, null, 0.45, "", "", _rep_decimals(new_value))
		_refresh_species_unlock_states()

func _setup_hud_indicators() -> void:
	if hud_indicators and is_instance_valid(hud_indicators):
		return
	hud_indicators = HudIndicators.new()
	add_child(hud_indicators)
	call_deferred("_order_hud_indicators")

func _order_hud_indicators() -> void:
	if not is_instance_valid(hud_indicators):
		return
	var hand_node := get_node_or_null("Hand")
	if hand_node and hud_indicators.get_index() > hand_node.get_index():
		move_child(hud_indicators, hand_node.get_index())

func _sync_money_display(value: float) -> void:
	_tracked_money_value = value
	if is_instance_valid(money_label):
		NumberInterpolator.set_number(money_label, value)

func set_shift_hud_visible(is_visible: bool) -> void:
	if is_instance_valid(left_container):
		left_container.visible = is_visible
	if is_instance_valid(mid_container):
		mid_container.visible = false

func _update_quota(quota_value: float) -> void:
	if has_node("Mid Container/Money/Label"):
		$"Mid Container/Money/Label".text = "Quota:\n" + str(int(quota_value)) + " {coin}"
		TextIcons.apply_to_control($"Mid Container/Money/Label")

func _update_night_display(night_number: int) -> void:
	if has_node("ColorRect3/Night"):
		$ColorRect3/Night.text = "Night " + str(night_number)

func bendover() -> void:
	pass

func moving_around(_right: bool) -> void:
	pass

func _on_left_button_mouse_entered() -> void:
	pass

func _on_right_button_mouse_entered() -> void:
	pass

func _on_mouse_exited() -> void:
	pass

func _on_left_button_pressed() -> void:
	pass

func _on_right_button_pressed() -> void:
	pass

func _on_bottom_button_pressed() -> void:
	pass

func _on_up_button_pressed() -> void:
	pass

func _in_down_minigame() -> void:
	pass

func _out_down_minigame() -> void:
	pass

func _on_bottom_button_mouse_entered() -> void:
	pass

func _on_up_button_mouse_entered() -> void:
	pass

func _night_title_finish() -> void:
	if has_node("ColorRect3/Night/HeyPeter"):
		$ColorRect3/Night/HeyPeter.hide()
	if has_node("ColorRect3/Night"):
		$ColorRect3/Night.text = "Finish"
	$AnimationPlayer.play("Night_Animation")

func _change_money(new_value: float, _source: Variant = null) -> void:
	if not is_instance_valid(money_label):
		return
	var old_value := _tracked_money_value
	_tracked_money_value = new_value
	if is_equal_approx(new_value, old_value):
		return
	var delta := new_value - old_value
	var abs_delta := absf(delta)
	var particle_count := maxi(1, ceili(abs_delta / COINS_PER_PARTICLE))
	var anim_duration := clampf(0.45 + float(particle_count) * 0.04, 0.6, 4.5)
	NumberInterpolator.interpolate(money_label, new_value, null, anim_duration)
	if absf(delta) > 0.005:
		SFXAudio.play_coin_gain(delta, money_label)
	if is_instance_valid(money_particles) and is_instance_valid(money_particles.get_parent()):
		var burst := money_particles.duplicate(0) as CPUParticles2D
		if is_instance_valid(burst):
			burst.color = Color.RED if delta < 0.0 else Color.WHITE
			burst.amount = particle_count
			burst.one_shot = true
			if particle_count == 1:
				burst.explosiveness = 1.0
				burst.lifetime = 0.65
			else:
				burst.explosiveness = 0.0
				burst.lifetime = clampf(anim_duration * 0.5, 0.4, (MAX_MONEY_ANIM_SECONDS - 0.2) * 0.5)
			money_particles.get_parent().add_child(burst)
			burst.position = money_particles.position
			burst.finished.connect(burst.queue_free)
			burst.restart()
			burst.emitting = true

func _change_time(new_value: float) -> void:
	if has_node("Left Container/Timer"):
		$"Left Container/Timer".value = new_value