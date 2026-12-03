extends CanvasLayer

# hud

const QUOTA_MET_TEXT_COLOR := Color("#E9FFD9")
const TIMER_LOW_COLOR := Color("#B82923")
const COINS_PER_PARTICLE := 5.0
const MAX_MONEY_ANIM_SECONDS := 5.0
const MAX_FLYING_COINS := 24
const COIN_TEXTURE: Texture2D = preload("res://Assets/UI/Coin.png")

@export var camera_movement_rotation: int = 10
@export var player: Node3D

var camera_rig: Camera = null
var tutorial_director: TutorialManager = TutorialManager.new()
var hud_indicators: HudIndicators = null

var _current_quota: float = 150.0
var _displayed_quota_coins: float = 0.0
var _quota_bar_tween: Tween = null
var _species_rep_entries: Dictionary = {}
var _tracked_money_value: float = 0.0
var _money_change_seq: int = 0
var _applied_money_seq: int = 0
var _money_icon_punch_tween: Tween = null

@onready var left_container: HBoxContainer = $"Left Container"
@onready var timer_card: PanelContainer = $"Left Container/TimerCard"
@onready var night_badge: PanelContainer = $"Left Container/TimerCard/VBox/NightBadge"
@onready var night_label: Label = $"Left Container/TimerCard/VBox/NightBadge/NightLabel"
@onready var banner_icons: HBoxContainer = $"Left Container/TimerCard/VBox/BannerIcons"
@onready var timer_bar: TextureProgressBar = $"Left Container/TimerCard/VBox/TimerWrap/Timer"
@onready var time_label: Label = $"Left Container/TimerCard/VBox/TimerWrap/Timer/TimeLabel"
@onready var quota_card: PanelContainer = $"Left Container/QuotaCard"
@onready var quota_title_label: Label = $"Left Container/QuotaCard/QuotaRow/TitleLabel"
@onready var quota_bar: InkProgressBar = $"Left Container/QuotaCard/QuotaRow/QuotaBar"

@onready var mid_container: VBoxContainer = $"Mid Container"

@onready var right_container: VBoxContainer = $"Right Container"
@onready var ledger_card: PanelContainer = $"Right Container/LedgerCard"
@onready var money_icon: TextureRect = $"Right Container/LedgerCard/VBox/Money/TextureRect"
@onready var money_title_label: Label = $"Right Container/LedgerCard/VBox/Money/TitleLabel"
@onready var money_label: Label = $"Right Container/LedgerCard/VBox/Money/Label"
@onready var money_particles: CPUParticles2D = $"Right Container/LedgerCard/VBox/Money/TextureRect/CPUParticles2D"
@onready var right_divider: ColorRect = $"Right Container/LedgerCard/VBox/RightDivider"
@onready var overall_rep_title: Label = $"Right Container/LedgerCard/VBox/OverallRow/TitleLabel"
@onready var overall_rep_value: Label = $"Right Container/LedgerCard/VBox/OverallRow/ValueLabel"
@onready var species_grid: GridContainer = $"Right Container/LedgerCard/VBox/SpeciesGrid"

# patch to camera rig so existing scripts don't break
var down: bool:
	get: return camera_rig.down if camera_rig else false

var is_transitioning: bool:
	get: return camera_rig.is_transitioning if camera_rig else false

var current_position: int:
	get: return camera_rig.current_position if camera_rig else 3
	set(val):
		if camera_rig: camera_rig.current_position = val

func _ready() -> void:
	add_child(tutorial_director)
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam is Camera:
		camera_rig = cam as Camera
	$FishEye.mouse_filter = Control.MOUSE_FILTER_IGNORE
	GameState.gameplay_ui = self
	_apply_ink_theme()
	_setup_reputation_hud()
	_tracked_money_value = PlayerStats.money
	_displayed_quota_coins = PlayerStats.money
	_sync_money_display(PlayerStats.money)
	_update_quota(GameState.get_night_quota(GameState.night))
	_update_night_display(GameState.night)
	_refresh_banner_icons()
	if is_instance_valid(timer_bar):
		_set_max_time(GameState.night_duration)
	set_shift_hud_visible(false)
	_setup_hud_indicators()

func _exit_tree() -> void:
	_disconnect_reputation_signals()

func _process(_delta: float) -> void:
	_refresh_species_unlock_states()

func _apply_ink_theme() -> void:
	var ink_font := InkTheme.get_font()
	if is_instance_valid(timer_card):
		InkTheme.apply_panel_variant(timer_card, "cream", true, Vector4(9.0, 7.0, 9.0, 8.0))
	if is_instance_valid(night_badge):
		InkTheme.apply_panel_variant(night_badge, "gold", true, Vector4(7.0, 1.0, 7.0, 1.0))
	if is_instance_valid(night_label):
		night_label.add_theme_font_override("font", ink_font)
		night_label.add_theme_color_override("font_color", InkTheme.INK_DARK)
		night_label.add_theme_constant_override("outline_size", 0)
	if is_instance_valid(time_label):
		time_label.add_theme_font_override("font", ink_font)
		time_label.add_theme_color_override("font_color", InkTheme.INK_DARK)
		time_label.add_theme_color_override("font_outline_color", InkTheme.PAPER_CREAM)
		time_label.add_theme_constant_override("outline_size", 3)

	if is_instance_valid(quota_card):
		InkTheme.apply_panel_variant(quota_card, "cream", true, Vector4(13.0, 6.0, 10.0, 6.0))
	if is_instance_valid(quota_title_label):
		quota_title_label.add_theme_font_override("font", ink_font)
		quota_title_label.add_theme_color_override("font_color", InkTheme.INK_SEPIA_TITLE)
		quota_title_label.add_theme_constant_override("outline_size", 0)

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

	var tut_lbl := get_node_or_null("Tutorial Label") as Label
	if is_instance_valid(tut_lbl):
		tut_lbl.add_theme_font_override("font", ink_font)
		tut_lbl.add_theme_color_override("font_color", InkTheme.PAPER_LIGHT)
		tut_lbl.add_theme_color_override("font_outline_color", InkTheme.INK_DARK)
		tut_lbl.add_theme_constant_override("outline_size", 6)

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
	_refresh_quota_visuals(false, value)

func set_shift_hud_visible(is_visible: bool) -> void:
	if is_instance_valid(left_container):
		left_container.visible = is_visible
	if is_instance_valid(mid_container):
		mid_container.visible = false

func _update_quota(quota_value: float) -> void:
	_current_quota = maxf(1.0, quota_value)
	if is_instance_valid(quota_bar):
		quota_bar.max_value = _current_quota
	_refresh_quota_visuals(false, PlayerStats.money)

func _apply_quota_state(shown_coins: float) -> void:
	_displayed_quota_coins = shown_coins
	var clamped_bar := clampf(shown_coins, 0.0, _current_quota)
	var ratio := shown_coins / maxf(_current_quota, 1.0)
	if is_instance_valid(quota_bar):
		quota_bar.set_preset("green" if ratio >= 1.0 else "beer")
		quota_bar.set_text_colors(QUOTA_MET_TEXT_COLOR if ratio >= 1.0 else InkTheme.PAPER_LIGHT, InkTheme.INK_DARK)
		quota_bar.set_progress_values(clamped_bar, _current_quota, "%d / %d {coin}" % [roundi(shown_coins), roundi(_current_quota)])

func _refresh_quota_visuals(animate: bool = false, target_money: float = -INF, duration: float = NumberInterpolator.DEFAULT_HUD_DURATION) -> void:
	var goal_coins := PlayerStats.money if target_money == -INF else target_money
	if _quota_bar_tween and _quota_bar_tween.is_valid():
		_quota_bar_tween.kill()
		_quota_bar_tween = null
	if not animate or not is_inside_tree() or is_equal_approx(_displayed_quota_coins, goal_coins):
		_apply_quota_state(goal_coins)
		return
	var start_coins := _displayed_quota_coins
	_quota_bar_tween = create_tween()
	_quota_bar_tween.set_trans(Tween.TRANS_CUBIC)
	_quota_bar_tween.set_ease(Tween.EASE_OUT)
	_quota_bar_tween.tween_method(_apply_quota_state, start_coins, goal_coins, clampf(duration, 0.05, MAX_MONEY_ANIM_SECONDS))

func _update_night_display(night_number: int) -> void:
	var night_text := "Night " + str(night_number)
	if has_node("ColorRect3/Night"):
		$ColorRect3/Night.text = night_text
	if is_instance_valid(night_label):
		night_label.text = night_text

# toggle for camera rig
func bendover() -> void:
	if GameState.after_night_locked:
		return
	if not camera_rig or camera_rig.is_transitioning or camera_rig.is_moving:
		return
	$Left_Button.disabled = true
	$Right_Button.disabled = true
	$Bottom_button.disabled = true
	$Up_button.disabled = true

	var was_down: bool = camera_rig.down if camera_rig else false
	camera_rig.bendover()

	var tree := get_tree()
	if tree:
		await tree.create_timer(0.5).timeout
	if is_inside_tree() and camera_rig and not GameState.after_night_locked:
		$Bottom_button.disabled = false
		if not was_down:
			$Left_Button.disabled = true
			$Right_Button.disabled = true
			$Up_button.disabled = false
		else:
			$Left_Button.disabled = false
			$Right_Button.disabled = false
			$Up_button.disabled = true

func moving_around(right: bool) -> void:
	if GameState.after_night_locked:
		return
	if camera_rig:
		camera_rig.moving_around(right)

func _on_left_button_mouse_entered() -> void:
	if GameState.after_night_locked:
		return
	if GameState.player:
		GameState.player._update_hand("interact")

func _on_right_button_mouse_entered() -> void:
	if GameState.after_night_locked:
		return
	if GameState.player:
		GameState.player._update_hand("interact")

func _on_mouse_exited() -> void:
	if GameState.player:
		GameState.player._update_hand("idle")

func _on_left_button_pressed() -> void:
	moving_around(false)

func _on_right_button_pressed() -> void:
	moving_around(true)

func _on_bottom_button_pressed() -> void:
	if GameState.after_night_locked:
		return
	if GameState.player and GameState.player.has_method("handle_counter_edge_action"):
		if GameState.player.handle_counter_edge_action():
			_in_down_minigame()
			return
	if down:
		return
	bendover()

func _on_up_button_pressed() -> void:
	if GameState.after_night_locked:
		return
	if down:
		bendover()

func _in_down_minigame() -> void:
	$Bottom_button.disabled = true
	$Up_button.disabled = true
	$Left_Button.disabled = true
	$Right_Button.disabled = true
	$Bottom_button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	$Up_button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	$Left_Button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	$Right_Button.mouse_filter = Control.MOUSE_FILTER_IGNORE

func _out_down_minigame() -> void:
	if GameState.after_night_locked:
		return
	$Bottom_button.disabled = false
	$Up_button.disabled = false
	if not down:
		$Left_Button.disabled = false
		$Right_Button.disabled = false
	$Bottom_button.mouse_filter = Control.MOUSE_FILTER_STOP
	$Up_button.mouse_filter = Control.MOUSE_FILTER_STOP
	$Left_Button.mouse_filter = Control.MOUSE_FILTER_STOP
	$Right_Button.mouse_filter = Control.MOUSE_FILTER_STOP

func _on_bottom_button_mouse_entered() -> void:
	if GameState.after_night_locked:
		return
	if GameState.player:
		GameState.player._update_hand("interact")

func _on_up_button_mouse_entered() -> void:
	pass

func _night_title_popup() -> void:
	var hey_peter := randi_range(1, 500)
	$ColorRect3/Night/HeyPeter.visible = (hey_peter == 67)
	$ColorRect3/Night.text = "Night " + str(GameState.night)
	$AnimationPlayer.play("Night_Animation")

func _night_title_finish() -> void:
	$ColorRect3/Night/HeyPeter.hide()
	$ColorRect3/Night.text = "Finish"
	$AnimationPlayer.play("Night_Animation")

func _warp_fisheye_screen_pos(viewport: Viewport, unproj_pos: Vector2) -> Vector2:
	if not is_instance_valid(viewport):
		return unproj_pos
	var vp_size := viewport.get_visible_rect().size
	if vp_size.x <= 1.0 or vp_size.y <= 1.0:
		return unproj_pos
	var fe := get_node_or_null("FishEye") as CanvasItem
	if not is_instance_valid(fe) or not fe.is_visible_in_tree():
		return unproj_pos
	var mat := fe.material as ShaderMaterial
	if mat == null:
		return unproj_pos
	var raw_power: Variant = mat.get_shader_parameter("effect_amount")
	var power: float = float(raw_power) if raw_power != null else 1.0
	if is_zero_approx(power):
		return unproj_pos

	var prop := vp_size.x / vp_size.y
	var m := Vector2(0.5, 0.5 / prop)
	var uv := Vector2(unproj_pos.x / vp_size.x, (unproj_pos.y / vp_size.y) / prop)
	var d_uv := uv - m
	var r_uv := d_uv.length()
	if r_uv <= 0.000001:
		return unproj_pos

	var r_screen: float
	if power > 0.0:
		var bind := m.length()
		var tan_bp := tan(bind * power)
		if absf(tan_bp) <= 0.000001:
			return unproj_pos
		r_screen = atan(r_uv * tan_bp / bind) / power
	else:
		var bind := m.x if prop < 1.0 else m.y
		var atan_bp := atan(-power * bind * 10.0)
		if absf(atan_bp) <= 0.000001:
			return unproj_pos
		var arg := clampf(r_uv * atan_bp / bind, -1.55, 1.55)
		r_screen = tan(arg) / (-power * 10.0)

	var p := m + (d_uv / r_uv) * r_screen
	return Vector2(p.x * vp_size.x, p.y * vp_size.x)

func _resolve_source_screen_pos(source: Variant) -> Variant:
	if source == null:
		return null
	if source is Vector2:
		return source as Vector2

	var world_pos: Variant = null
	if source is Vector3:
		world_pos = source as Vector3
	elif source is Node3D:
		var n3d := source as Node3D
		if is_instance_valid(n3d) and n3d.is_inside_tree():
			world_pos = n3d.global_position
	if not (world_pos is Vector3):
		return null

	var vp := get_viewport()
	if not is_instance_valid(vp):
		return null
	var vp_size := vp.get_visible_rect().size
	if vp_size.x <= 1.0 or vp_size.y <= 1.0:
		vp_size = Vector2(1280.0, 720.0)

	var cam := vp.get_camera_3d()
	if not is_instance_valid(cam):
		return null
	var wp := world_pos as Vector3
	if cam.is_position_behind(wp):
		return Vector2(vp_size.x * 0.5, vp_size.y * 0.8)

	var unproj := cam.unproject_position(wp)
	var warped := _warp_fisheye_screen_pos(vp, unproj)
	return Vector2(
		clampf(warped.x, -40.0, vp_size.x + 40.0),
		clampf(warped.y, -40.0, vp_size.y + 40.0)
	)

func _punch_money_icon() -> void:
	if not is_instance_valid(money_icon) or not money_icon.is_inside_tree():
		return
	money_icon.pivot_offset = money_icon.size * 0.5
	if _money_icon_punch_tween and _money_icon_punch_tween.is_valid():
		_money_icon_punch_tween.kill()
	money_icon.scale = Vector2(1.28, 1.28)
	_money_icon_punch_tween = create_tween()
	_money_icon_punch_tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_money_icon_punch_tween.tween_property(money_icon, "scale", Vector2.ONE, 0.14)

func _spawn_flying_coins(origin_pos: Vector2, delta: float, new_value: float, anim_duration: float, my_seq: int) -> void:
	var coin_parent: Node = hud_indicators if is_instance_valid(hud_indicators) else self
	var coin_count := clampi(ceili(delta / COINS_PER_PARTICLE), 1, MAX_FLYING_COINS)
	var stagger := clampf(0.42 / float(maxi(coin_count, 1)), 0.018, 0.065)
	var vp_size := get_viewport().get_visible_rect().size
	var fallback_end := Vector2(vp_size.x - 190.0, 28.0)
	var target_end := money_icon.get_global_rect().get_center() if is_instance_valid(money_icon) else fallback_end
	var arrival_state := {"triggered": false}
	var hand_node := get_node_or_null("Hand")

	for i in coin_count:
		var coin := TextureRect.new()
		coin.texture = COIN_TEXTURE
		coin.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		coin.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		coin.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		coin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var coin_size := Vector2(26.0, 26.0)
		coin.size = coin_size
		coin.pivot_offset = coin_size * 0.5

		var shadow := TextureRect.new()
		shadow.texture = COIN_TEXTURE
		shadow.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		shadow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		shadow.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		shadow.size = coin_size
		shadow.position = Vector2(2.0, 3.0)
		shadow.modulate = Color(0.0, 0.0, 0.0, 0.35)
		shadow.show_behind_parent = true
		coin.add_child(shadow)

		coin_parent.add_child(coin)
		if coin_parent == self and is_instance_valid(hand_node) and coin.get_index() > hand_node.get_index():
			move_child(coin, hand_node.get_index())

		var start_pos := origin_pos + Vector2(randf_range(-20.0, 20.0), randf_range(-16.0, 12.0))
		var dir_vec := target_end - start_pos
		var perp := Vector2(-dir_vec.y, dir_vec.x).normalized() if dir_vec.length_squared() > 1.0 else Vector2.UP
		var arc_ctrl := start_pos.lerp(target_end, randf_range(0.28, 0.48)) + Vector2(0.0, -randf_range(75.0, 165.0)) + perp * randf_range(-65.0, 65.0)
		var flight_dur := randf_range(0.42, 0.58)
		var delay := float(i) * stagger
		var start_rot := randf_range(-0.6, 0.6)
		var spin_total := (1.0 if randf() >= 0.5 else -1.0) * randf_range(1.2, 2.4)

		coin.visible = false
		coin.global_position = start_pos - coin_size * 0.5
		coin.scale = Vector2(0.45, 0.45)

		var tween := coin.create_tween()
		if delay > 0.0:
			tween.tween_interval(delay)
		tween.tween_callback(func() -> void:
			if is_instance_valid(coin):
				coin.visible = true
		)
		tween.tween_method(func(t: float) -> void:
			if not is_instance_valid(coin):
				return
			var cur_end := money_icon.get_global_rect().get_center() if is_instance_valid(money_icon) else fallback_end
			var omt := 1.0 - t
			var pos := (omt * omt) * start_pos + (2.0 * omt * t) * arc_ctrl + (t * t) * cur_end
			coin.global_position = pos - coin_size * 0.5
			var s := lerpf(0.45, 1.28, minf(t / 0.25, 1.0)) if t < 0.25 else lerpf(1.28, 0.88, (t - 0.25) / 0.75)
			coin.scale = Vector2(s, s)
			coin.rotation = lerpf(start_rot, start_rot + spin_total, t) * (1.0 - t * 0.65)
		, 0.0, 1.0, flight_dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
		tween.finished.connect(func() -> void:
			if is_instance_valid(coin):
				coin.queue_free()
			_punch_money_icon()
			if not bool(arrival_state["triggered"]):
				arrival_state["triggered"] = true
				if is_inside_tree() and my_seq > _applied_money_seq:
					_applied_money_seq = my_seq
					if is_instance_valid(money_label):
						NumberInterpolator.interpolate(money_label, new_value, null, anim_duration)
					_refresh_quota_visuals(true, new_value, anim_duration)
					if absf(delta) > 0.005:
						SFXAudio.play_coin_gain(delta, money_icon if is_instance_valid(money_icon) else money_label)
		)

func _change_money(new_value: float, source: Variant = null) -> void:
	if not is_instance_valid(money_label):
		return
	var old_value := _tracked_money_value
	var delta := new_value - old_value
	_tracked_money_value = new_value
	_money_change_seq += 1
	var my_seq := _money_change_seq

	var abs_delta := absf(delta)
	var particle_count := maxi(1, ceili(abs_delta / COINS_PER_PARTICLE))
	var anim_duration := clampf(0.45 + float(particle_count) * 0.04, 0.6, 4.5)

	var origin_screen: Variant = _resolve_source_screen_pos(source) if delta > 0.005 else null
	if origin_screen is Vector2 and is_inside_tree():
		_spawn_flying_coins(origin_screen as Vector2, delta, new_value, anim_duration, my_seq)
		return

	_applied_money_seq = my_seq
	_refresh_quota_visuals(true, new_value, anim_duration)
	if is_equal_approx(delta, 0.0):
		return
	NumberInterpolator.interpolate(money_label, new_value, null, anim_duration)
	if abs_delta > 0.005:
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

func _format_clock(seconds: float) -> String:
	var total_sec: int = maxi(0, ceili(seconds))
	var mins: int = total_sec / 60
	var secs: int = total_sec % 60
	return "%02d:%02d" % [mins, secs]

func _set_max_time(new_max: float) -> void:
	var safe_max := maxf(new_max, 0.001)
	if is_instance_valid(timer_bar):
		timer_bar.max_value = safe_max
		timer_bar.value = new_max
	_update_time_label(new_max)

func _change_time(new_value: float) -> void:
	if is_instance_valid(timer_bar):
		timer_bar.value = new_value
	_update_time_label(new_value)

func _update_time_label(seconds: float) -> void:
	if not is_instance_valid(time_label):
		return
	time_label.text = _format_clock(seconds)
	var ratio: float = (seconds / maxf(timer_bar.max_value, 0.001)) if is_instance_valid(timer_bar) else 1.0
	if seconds <= 10.0 or ratio <= 0.10:
		time_label.add_theme_color_override("font_color", TIMER_LOW_COLOR)
	elif seconds <= 30.0 or ratio <= 0.25:
		time_label.add_theme_color_override("font_color", InkTheme.CORAL_PRIMARY)
	else:
		time_label.add_theme_color_override("font_color", InkTheme.INK_DARK)

# tutorial methods go to the tutorial helper
func start_tutorial(keys_node: Control = null) -> void:
	tutorial_director.start_tutorial(self, keys_node)

func _tutorial_find_shark() -> Base_NPC:
	return tutorial_director.find_shark()

func _tutorial_start_drink() -> void:
	tutorial_director.start_drink_tutorial(self)

func _refresh_banner_icons() -> void:
	for child in banner_icons.get_children():
		child.queue_free()
	for upgrade in PlayerStats.get_all_upgrades():
		var banner_targets: Array[String] = []
		if not upgrade.banner_species.is_empty():
			banner_targets = upgrade.banner_species
		elif not upgrade.banner_characters.is_empty():
			banner_targets = upgrade.banner_characters
		if banner_targets.is_empty():
			continue
		var level := upgrade.get_level(PlayerStats)
		if level <= 0:
			continue

		var icon_texture := upgrade.get_icon()
		if icon_texture == null:
			continue

		var icon := TextureRect.new()
		icon.texture = icon_texture
		icon.custom_minimum_size = Vector2(32.0,32.0)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.mouse_filter = Control.MOUSE_FILTER_STOP
		banner_icons.add_child(icon)

		var bonus_percent := roundi(upgrade.effect_per_level * float(level) * 100.0)
		TooltipManager.set_tooltip_data(icon, {
			"title": upgrade.get_display_name(),
			"body": "%s spawn weight increased by %d%%." % [", ".join(banner_targets), bonus_percent],
		})
