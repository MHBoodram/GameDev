extends CanvasLayer
class_name FishingMinigame

signal finished(result: String)

const FONT_PATH := "res://Assets/Font/Merchant Copy.ttf"

@export var time_limit: float = 20.0
@export_range(1, 10, 1) var reels_required: int = 5
@export_range(0.5, 8.0, 0.1) var sweep_speed: float = 2.8
@export_range(5.0, 45.0, 1.0) var target_half_width_degrees: float = 17.0
@export var dial_max_size: float = 360.0

var _done: bool = false
var _ui: Control
var _dim: ColorRect

var _dial: _FishingDial
var _title_label: Label
var _hint_label: Label
var _result_label: Label
var _progress_label: Label
var _status_label: Label
var _progress_track: ColorRect
var _progress_fill: ColorRect
var _timer: MinigameTimer
var _marker_angle: float = -PI * 0.5
var _target_angle: float = 0.0
var _scored_target_angle: float = 0.0
var _reels_completed: int = 0
var _must_leave_target: bool = false
var _feedback_time: float = 0.0

const FEEDBACK_DURATION := 0.32


class _FishingDial extends Control:
	var marker_angle: float = 0.0
	var target_angle: float = 0.0
	var target_half_width: float = 0.3
	var marker_color: Color = Color(1.0, 0.25, 0.20)
	var target_color: Color = Color(0.92, 0.90, 0.70)

	func _draw() -> void:
		var center := size * 0.5
		var radius := minf(size.x, size.y) * 0.39
		draw_circle(center, radius * 0.72, Color(0.025, 0.025, 0.035, 0.94))
		draw_arc(center, radius, 0.0, TAU, 112, Color(0.78, 0.80, 0.77, 0.95), 4.0, true)
		draw_arc(center, radius, target_angle - target_half_width, target_angle + target_half_width, 32, target_color, 17.0, true)

		var needle_end := center + Vector2.from_angle(marker_angle) * (radius + 8.0)
		draw_line(center, needle_end, marker_color, 4.0, true)
		draw_circle(needle_end, 6.0, marker_color)
		draw_circle(center, 5.0, Color(0.94, 0.94, 0.87))

func setup(p_time_limit: float = -1.0) -> void:
	if p_time_limit > 0.0:
		time_limit = p_time_limit

func _ready() -> void:
	layer = 5
	_build_ui()
	start_minigame()

func _exit_tree() -> void:
	if not _done:
		_done = true
		finished.emit("cancelled")

func _process(delta: float) -> void:
	if _done or get_tree().paused or GameState.is_dialogue_open:
		return
	_marker_angle = fposmod(_marker_angle + sweep_speed * delta, TAU)
	if _must_leave_target and not _is_in_zone(_marker_angle, _scored_target_angle):
		_must_leave_target = false
	if _feedback_time > 0.0:
		_feedback_time = maxf(0.0, _feedback_time - delta)
		if _feedback_time <= 0.0:
			_dial.marker_color = Color(1.0, 0.25, 0.20)
	_dial.marker_angle = _marker_angle
	_dial.queue_redraw()

func start_minigame() -> void:
	if is_instance_valid(_timer):
		_timer.start(time_limit)

func _on_timer_timed_out() -> void:
	if not _done:
		_finish("failed", "THE FISH GOT AWAY", Color(1.0, 0.35, 0.28))

func _is_in_zone(angle: float, zone_angle: float) -> bool:
	var half_width := deg_to_rad(target_half_width_degrees)
	return _angle_distance(angle, zone_angle) <= half_width

func _choose_new_target_angle(previous_angle: float) -> float:
	var min_separation := deg_to_rad(100.0)
	for _attempt in range(24):
		var candidate := randf_range(0.0, TAU)
		if _angle_distance(candidate, previous_angle) >= min_separation and _angle_distance(candidate, _marker_angle) >= min_separation:
			return candidate
	return fposmod(previous_angle + PI, TAU)

func _angle_distance(from_angle: float, to_angle: float) -> float:
	return absf(wrapf(from_angle - to_angle + PI, 0.0, TAU) - PI)

func _attempt_reel() -> void:
	if _done or _must_leave_target:
		return
	if _is_in_zone(_marker_angle, _target_angle):
		_reels_completed += 1
		GameState.player.camera_rig.add_shake(3)
		_scored_target_angle = _target_angle
		_must_leave_target = true
		_target_angle = _choose_new_target_angle(_target_angle)
		_dial.target_angle = _target_angle
		_dial.marker_color = Color(0.38, 1.0, 0.62)
		_status_label.text = "REEL!"
		_status_label.add_theme_color_override("font_color", Color(0.55, 1.0, 0.68))
		_feedback_time = FEEDBACK_DURATION
		_refresh_progress()
		if _reels_completed >= reels_required:
			_finish("success", "FISH CAUGHT!", Color(0.55, 1.0, 0.68))
	else:
		_dial.marker_color = Color(1.0, 0.28, 0.22)
		_status_label.text = "MISS"
		_status_label.add_theme_color_override("font_color", Color(1.0, 0.45, 0.35))
		_feedback_time = FEEDBACK_DURATION
	_dial.queue_redraw()

func _refresh_progress() -> void:
	if not is_instance_valid(_progress_label) or not is_instance_valid(_progress_fill):
		return
	_progress_label.text = "%d / %d REELS" % [_reels_completed, reels_required]
	var ratio := clampf(float(_reels_completed) / float(maxi(1, reels_required)), 0.0, 1.0)
	_progress_fill.size = Vector2(_progress_track.size.x * ratio, _progress_track.size.y)

func _build_ui() -> void:
	var screen := get_viewport().get_visible_rect().size
	if screen.x <= 1.0 or screen.y <= 1.0:
		screen = Vector2(1280.0, 720.0)
	var font: Font = load(FONT_PATH) if ResourceLoader.exists(FONT_PATH) else null
	var dial_size := minf(dial_max_size, minf(screen.y * 0.52, screen.x * 0.72))

	_ui = Control.new()
	_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui.size = screen
	_ui.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_ui)

	_dim = ColorRect.new()
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.color = Color(0.015, 0.015, 0.025, 0.72)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_ui.add_child(_dim)

	_title_label = _make_label("REEL IN", 38, font)
	_title_label.position = Vector2(0.0, screen.y * 0.08)
	_title_label.size = Vector2(screen.x, 52.0)
	_ui.add_child(_title_label)

	_dial = _FishingDial.new()
	_dial.size = Vector2(dial_size, dial_size)
	_dial.position = Vector2((screen.x - dial_size) * 0.5, screen.y * 0.47 - dial_size * 0.5)
	_dial.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dial.target_half_width = deg_to_rad(target_half_width_degrees)
	_target_angle = randf_range(0.0, TAU)
	_dial.target_angle = _target_angle
	_ui.add_child(_dial)

	_progress_label = _make_label("", 22, font)
	_progress_label.position = Vector2(0.0, _dial.position.y + dial_size + 2.0)
	_progress_label.size = Vector2(screen.x, 34.0)
	_ui.add_child(_progress_label)

	_progress_track = ColorRect.new()
	_progress_track.color = Color(0.25, 0.25, 0.27, 0.95)
	_progress_track.size = Vector2(minf(250.0, screen.x * 0.55), 8.0)
	_progress_track.position = Vector2((screen.x - _progress_track.size.x) * 0.5, _progress_label.position.y + 38.0)
	_progress_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_progress_track)

	_progress_fill = ColorRect.new()
	_progress_fill.color = Color(0.9, 0.83, 0.52)
	_progress_fill.size = Vector2.ZERO
	_progress_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_progress_track.add_child(_progress_fill)
	_refresh_progress()

	_status_label = _make_label("", 26, font)
	_status_label.position = Vector2(0.0, _progress_track.position.y + 20.0)
	_status_label.size = Vector2(screen.x, 36.0)
	_ui.add_child(_status_label)

	_hint_label = _make_label("SPACE  /  LEFT CLICK     |     RIGHT CLICK: CANCEL", 20, font)
	_hint_label.position = Vector2(0.0, screen.y - 62.0)
	_hint_label.size = Vector2(screen.x, 34.0)
	_ui.add_child(_hint_label)

	_result_label = _make_label("", 68, font)
	_result_label.position = Vector2(0.0, screen.y * 0.5 - 44.0)
	_result_label.size = Vector2(screen.x, 90.0)
	_ui.add_child(_result_label)

	_timer = MinigameTimer.new()
	_ui.add_child(_timer)
	_timer.timed_out.connect(_on_timer_timed_out)

func _make_label(text_val: String, font_size: int, font: Font) -> Label:
	var lbl := Label.new()
	lbl.text = text_val
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_constant_override("outline_size", 7)
	lbl.add_theme_color_override("font_outline_color", Color.BLACK)
	if font:
		lbl.add_theme_font_override("font", font)
	return lbl

func _input(event: InputEvent) -> void:
	if _done:
		return
	if get_tree().paused or GameState.is_dialogue_open:
		return

	if event is InputEventKey:
		if event.pressed and not event.echo and event.keycode == KEY_SPACE:
			_attempt_reel()
			get_viewport().set_input_as_handled()
			return
		for action in ["Up", "Down", "Left", "Right"]:
			if InputMap.has_action(action) and event.is_action(action):
				get_viewport().set_input_as_handled()
				return
		return

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			_finish("cancelled", "", Color.WHITE)
			get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			_attempt_reel()
			get_viewport().set_input_as_handled()

func _finish(result: String, message: String = "", color: Color = Color.WHITE) -> void:
	if _done:
		return
	_done = true
	if is_instance_valid(_timer):
		_timer.stop()
	if is_instance_valid(_dim):
		_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if is_instance_valid(_result_label):
		_result_label.text = message
		_result_label.add_theme_color_override("font_color", color)
	finished.emit(result)
	if message != "" and is_inside_tree():
		await get_tree().create_timer(0.35, false).timeout
	if is_instance_valid(self):
		queue_free()
