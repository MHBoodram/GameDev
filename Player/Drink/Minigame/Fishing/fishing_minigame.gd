extends CanvasLayer
class_name FishingMinigame

signal finished(result: String)

const FONT_PATH := "res://Assets/Font/Merchant Copy.ttf"

@export var time_limit: float = 1.0

var _done: bool = false
var _ui: Control
var _dim: ColorRect
var _title_label: Label
var _hint_label: Label
var _result_label: Label
var _timer: MinigameTimer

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
	_update_minigame(delta)

func start_minigame() -> void:
	# Add stuff here
	if is_instance_valid(_timer):
		_timer.start(time_limit)

func _update_minigame(_delta: float) -> void:
	# Placeholder for loop
	pass

func _on_timer_timed_out() -> void:
	if not _done:
		_finish("success", "Caught!", Color(0.4, 1.0, 0.5))

func _build_ui() -> void:
	var screen := get_viewport().get_visible_rect().size
	if screen.x <= 1.0 or screen.y <= 1.0:
		screen = Vector2(1280.0, 720.0)
	var font: Font = load(FONT_PATH) if ResourceLoader.exists(FONT_PATH) else null

	_ui = Control.new()
	_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui.size = screen
	_ui.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_ui)

	_dim = ColorRect.new()
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.color = Color(0.0, 0.0, 0.0, 0.35)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_ui.add_child(_dim)

	_title_label = _make_label("Fishing...", 56, font)
	_title_label.position = Vector2(0.0, 32.0)
	_title_label.size = Vector2(screen.x, 60.0)
	_ui.add_child(_title_label)

	_hint_label = _make_label("Reeling in...\nRight-click to cancel", 28, font)
	_hint_label.position = Vector2(0.0, screen.y - 96.0)
	_hint_label.size = Vector2(screen.x, 76.0)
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