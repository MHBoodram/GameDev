class_name FailStoryCutscene
extends CanvasLayer

signal finished

const FAIL_STORY_PATHS: Array[String] = [
	"res://Assets/CGS/FailStory.png"
]

const FADE_IN_DURATION := 0.8
const FADE_OUT_DURATION := 0.6

var _bg_rect: ColorRect
var _story_rect: TextureRect
var _prompt_label: Label
var _fade_rect: ColorRect
var _prompt_tween: Tween

var _can_continue: bool = false
var _finishing: bool = false

func _ready() -> void:
	layer = 100
	if is_instance_valid(Transition) and "layer" in Transition:
		layer = mini(int(Transition.get("layer")) - 1, 100)
	_build_ui()

func _build_ui() -> void:
	_bg_rect = ColorRect.new()
	_bg_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg_rect.color = Color.BLACK
	_bg_rect.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_bg_rect)

	_story_rect = TextureRect.new()
	_story_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_story_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_story_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_story_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_story_rect.texture = _load_fail_story_texture()
	add_child(_story_rect)

	_prompt_label = Label.new()
	_prompt_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_prompt_label.offset_top = -58.0
	_prompt_label.offset_bottom = -18.0
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_prompt_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_label.text = "Click or press Space to continue"
	_prompt_label.add_theme_font_override("font", InkTheme.get_font())
	_prompt_label.add_theme_font_size_override("font_size", 28)
	_prompt_label.add_theme_color_override("font_color", InkTheme.PAPER_LIGHT)
	_prompt_label.add_theme_color_override("font_outline_color", InkTheme.INK_DARK)
	_prompt_label.add_theme_constant_override("outline_size", 6)
	_prompt_label.modulate.a = 0.0
	add_child(_prompt_label)

	_fade_rect = ColorRect.new()
	_fade_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade_rect.color = Color.BLACK
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_rect.modulate.a = 1.0
	add_child(_fade_rect)

func _load_fail_story_texture() -> Texture2D:
	for path in FAIL_STORY_PATHS:
		if ResourceLoader.exists(path):
			var tex := load(path) as Texture2D
			if tex != null:
				return tex
	push_warning("FailStoryCutscene: FailStory.png not found.")
	return null

func play_cutscene() -> void:
	if not is_inside_tree():
		return

	_cleanup_active_overlays()

	if _story_rect.texture == null:
		return

	var fade_in := create_tween()
	fade_in.set_trans(Tween.TRANS_SINE)
	fade_in.set_ease(Tween.EASE_OUT)
	fade_in.tween_property(_fade_rect, "modulate:a", 0.0, FADE_IN_DURATION)
	await fade_in.finished
	if not is_inside_tree():
		return

	_can_continue = true
	_start_prompt_pulse()

	await finished
	if not is_inside_tree():
		return

	if _prompt_tween and _prompt_tween.is_valid():
		_prompt_tween.kill()
	_prompt_label.modulate.a = 0.0

	var fade_out := create_tween()
	fade_out.set_trans(Tween.TRANS_SINE)
	fade_out.set_ease(Tween.EASE_IN)
	fade_out.tween_property(_fade_rect, "modulate:a", 1.0, FADE_OUT_DURATION)
	await fade_out.finished

func _cleanup_active_overlays() -> void:
	TooltipManager.hide_all()
	GameState.is_dialogue_open = false
	GameState.character_talking = null

	var tree := get_tree()
	if tree and tree.root:
		for balloon_name in ["Main_Ballon", "ExampleBalloon"]:
			var balloon := tree.root.find_child(balloon_name, true, false)
			if is_instance_valid(balloon) and not balloon.is_queued_for_deletion():
				balloon.queue_free()

	if is_instance_valid(GameState.gameplay_ui):
		GameState.gameplay_ui.visible = false

func _start_prompt_pulse() -> void:
	if not is_instance_valid(_prompt_label):
		return
	if _prompt_tween and _prompt_tween.is_valid():
		_prompt_tween.kill()
	_prompt_tween = create_tween().set_loops()
	_prompt_tween.tween_property(_prompt_label, "modulate:a", 0.9, 0.7).set_trans(Tween.TRANS_SINE)
	_prompt_tween.tween_property(_prompt_label, "modulate:a", 0.35, 0.7).set_trans(Tween.TRANS_SINE)

func _input(event: InputEvent) -> void:
	if not is_inside_tree() or get_tree().paused:
		return

	if event is InputEventMouseButton and is_instance_valid(GameState.debug_menu) and GameState.debug_menu.visible:
		var box := GameState.debug_menu.get_node_or_null("TextureRect") as Control
		if is_instance_valid(box) and box.get_global_rect().has_point(get_viewport().get_mouse_position()):
			return

	var should_advance := false
	if event is InputEventMouseButton and event.pressed and not event.is_echo():
		if (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			should_advance = true
	elif event is InputEventKey and event.pressed and not event.echo:
		var key_ev := event as InputEventKey
		if key_ev.keycode == KEY_SPACE or key_ev.keycode == KEY_ENTER or key_ev.keycode == KEY_KP_ENTER:
			should_advance = true
		elif InputMap.has_action("ui_accept") and event.is_action_pressed("ui_accept"):
			should_advance = true
		elif InputMap.has_action("ContinueDialog") and event.is_action_pressed("ContinueDialog"):
			should_advance = true

	if _can_continue and not _finishing and should_advance:
		_finishing = true
		_can_continue = false
		get_viewport().set_input_as_handled()
		finished.emit()
		return

	if event is InputEventMouseButton and event.pressed:
		get_viewport().set_input_as_handled()