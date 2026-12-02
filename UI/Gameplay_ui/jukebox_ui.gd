extends Control

const LOCKED_BG_MODULATE := Color(0.24, 0.24, 0.24, 1.0)
const LOCKED_FONT_COLOR := Color(0.62, 0.62, 0.62, 1.0)
const LOCKED_MODULATE := Color(0.80, 0.80, 0.80, 0.95)
const DEFAULT_STATUS_TEXT := "Choose a track."
const LOCKED_STATUS_TEXT := "Locked - Buy Jukebox in shop."

@onready var toggle_button: Button = %JukeboxToggleButton
@onready var panel: PanelContainer = %JukeboxPanel
@onready var close_button: Button = %CloseButton
@onready var easy_button: Button = %EasyListeningButton
@onready var upbeat_button: Button = %UpbeatButton
@onready var status_label: Label = %StatusLabel
@onready var title_label: Label = $JukeboxPanel/VBox/Title

var _showing_live_status: bool = false
var _is_unlocked: bool = false
var _unlocked_disabled_sb: StyleBox = null
var _locked_disabled_sb: StyleBoxTexture = null

func _ready() -> void:
	panel.hide()
	_apply_ink_theme()
	_unlocked_disabled_sb = toggle_button.get_theme_stylebox("disabled")
	_locked_disabled_sb = InkTheme.make_box_style("disabled", false)
	_locked_disabled_sb.modulate_color = LOCKED_BG_MODULATE

	toggle_button.pressed.connect(_toggle_panel)
	close_button.pressed.connect(_close_panel)
	easy_button.pressed.connect(_on_easy_pressed)
	upbeat_button.pressed.connect(_on_upbeat_pressed)

	CooldownManager.bind_button(easy_button, JukeboxManager.COOLDOWN_ID, {
		"disable_while_cooling": true,
		"show_progress_bar": true,
		"show_countdown": true,
	})
	CooldownManager.bind_button(upbeat_button, JukeboxManager.COOLDOWN_ID, {
		"disable_while_cooling": true,
		"show_progress_bar": true,
		"show_countdown": true,
	})
	CooldownManager.bind_button(toggle_button, JukeboxManager.COOLDOWN_ID, {
		"disable_while_cooling": false,
		"show_progress_bar": true,
		"show_countdown": true,
	})

	_sync_unlock_state(true)

func _check_unlocked() -> bool:
	return UpgradeRegistry.is_unlocked("Jukebox", PlayerStats)

func _apply_locked_button_visuals(btn: Button, locked: bool) -> void:
	if not is_instance_valid(btn):
		return
	if locked:
		btn.disabled = true
		if is_instance_valid(_locked_disabled_sb):
			btn.add_theme_stylebox_override("disabled", _locked_disabled_sb)
		btn.add_theme_color_override("font_disabled_color", LOCKED_FONT_COLOR)
		btn.modulate = LOCKED_MODULATE
	else:
		if is_instance_valid(_unlocked_disabled_sb):
			btn.add_theme_stylebox_override("disabled", _unlocked_disabled_sb)
		btn.add_theme_color_override("font_disabled_color", InkTheme.INK_SOFT)
		btn.modulate = Color.WHITE

func _sync_unlock_state(force: bool = false) -> void:
	var unlocked := _check_unlocked()
	if not force and unlocked == _is_unlocked:
		if not unlocked:
			if panel.visible:
				panel.hide()
			if not toggle_button.disabled:
				toggle_button.disabled = true
			if not easy_button.disabled:
				easy_button.disabled = true
			if not upbeat_button.disabled:
				upbeat_button.disabled = true
		return

	_is_unlocked = unlocked
	if unlocked:
		_apply_locked_button_visuals(toggle_button, false)
		toggle_button.disabled = false
		TooltipManager.clear_tooltip(toggle_button)

		var on_cd := CooldownManager.is_on_cooldown(JukeboxManager.COOLDOWN_ID)
		_apply_locked_button_visuals(easy_button, false)
		easy_button.disabled = on_cd
		_apply_locked_button_visuals(upbeat_button, false)
		upbeat_button.disabled = on_cd
		if status_label.text == LOCKED_STATUS_TEXT:
			status_label.text = DEFAULT_STATUS_TEXT
	else:
		panel.hide()
		_apply_locked_button_visuals(toggle_button, true)
		TooltipManager.set_tooltip(toggle_button, "Unlock Jukebox in the shop.", "Jukebox Locked")

		_apply_locked_button_visuals(easy_button, true)
		_apply_locked_button_visuals(upbeat_button, true)
		status_label.text = LOCKED_STATUS_TEXT

	TextIcons.sync_control_visuals(toggle_button)
	TextIcons.sync_control_visuals(easy_button)
	TextIcons.sync_control_visuals(upbeat_button)

func _apply_ink_theme() -> void:
	theme = InkTheme.get_theme()
	InkTheme.apply_panel_variant(panel, "cream", false, Vector4(12.0, 10.0, 12.0, 10.0))
	InkTheme.apply_button_variant(toggle_button, "paper", false, 24)
	InkTheme.apply_button_variant(easy_button, "paper", false, 22)
	InkTheme.apply_button_variant(upbeat_button, "paper", false, 22)
	InkTheme.apply_button_variant(close_button, "muted", false, 22)

	if is_instance_valid(title_label):
		title_label.add_theme_stylebox_override("normal", InkTheme.make_box_style("wood", true, Vector4(8.0, 4.0, 8.0, 4.0)))
		title_label.add_theme_color_override("font_color", InkTheme.PAPER_LIGHT)
		title_label.add_theme_constant_override("outline_size", 0)
		title_label.add_theme_font_override("font", InkTheme.get_font())
	if is_instance_valid(status_label):
		status_label.add_theme_color_override("font_color", InkTheme.INK_DARK)
		status_label.add_theme_constant_override("outline_size", 0)
		status_label.add_theme_font_override("font", InkTheme.get_font())
		TextIcons.sync_control_visuals(status_label)

func _process(_delta: float) -> void:
	_sync_unlock_state()
	if not _is_unlocked or not panel.visible:
		return
	var jm := GameState.jukebox_manager
	if is_instance_valid(jm) and jm.effect_time_left > 0.0:
		status_label.text = "Playing... Effects last %ds" % ceili(jm.effect_time_left)
		_showing_live_status = true
	elif CooldownManager.is_on_cooldown(JukeboxManager.COOLDOWN_ID):
		status_label.text = "Cooldown: %ds" % ceili(CooldownManager.get_time_left(JukeboxManager.COOLDOWN_ID))
		_showing_live_status = true
	elif _showing_live_status:
		status_label.text = DEFAULT_STATUS_TEXT
		_showing_live_status = false

func _toggle_panel() -> void:
	if not _check_unlocked():
		panel.hide()
		return
	panel.visible = not panel.visible

func _close_panel() -> void:
	panel.hide()

func _on_easy_pressed() -> void:
	if not is_instance_valid(GameState.jukebox_manager):
		status_label.text = "Jukebox Unavailable"
		return
	_show_result(GameState.jukebox_manager.activate_easy_listening())

func _on_upbeat_pressed() -> void:
	if not is_instance_valid(GameState.jukebox_manager):
		status_label.text = "Jukebox Unavailable"
		return
	_show_result(GameState.jukebox_manager.activate_upbeat())

func _show_result(result: String) -> void:
	match result:
		"activated":
			_showing_live_status = true
			status_label.text = "Playing... Effects last 30 seconds"
		"cooldown":
			_showing_live_status = true
			status_label.text = "Jukebox currently not available"
		"insufficient_funds":
			_showing_live_status = false
			status_label.text = "You need at least 30 {coin} to use the jukebox"
		"locked":
			_showing_live_status = false
			status_label.text = LOCKED_STATUS_TEXT