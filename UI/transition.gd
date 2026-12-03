extends CanvasLayer

enum TransitionType {
	SUDDEN,
	FADE,
	CROSSFADE,
}

var scene_going: String = ""
var progress: Array = []

var _start_type: int = TransitionType.SUDDEN
var _end_type: int = TransitionType.SUDDEN
var _start_duration: float = 0.6
var _end_duration: float = 0.75
var _transition_color: Color = Color.BLACK

var _fade_tween: Tween = null
var _crossfade_rect: TextureRect = null
var _start_finished: bool = false
var _is_crossfading: bool = false
var _transition_id: int = 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)
	_ensure_crossfade_rect()

func _ensure_crossfade_rect() -> void:
	if is_instance_valid(_crossfade_rect):
		return
	_crossfade_rect = TextureRect.new()
	_crossfade_rect.name = "CrossfadeRect"
	_crossfade_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_crossfade_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_crossfade_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_crossfade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crossfade_rect.visible = false
	add_child(_crossfade_rect)

func _process(_delta: float) -> void:
	if scene_going == "":
		set_process(false)
		return
	var status = ResourceLoader.load_threaded_get_status(scene_going, progress)

	match status:
		ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			print("Loading: ", progress[0] * 100, "%")
		ResourceLoader.THREAD_LOAD_LOADED:
			if not _start_finished:
				return
			set_process(false)
			var my_id := _transition_id
			var new_scene = ResourceLoader.load_threaded_get(scene_going)
			get_tree().change_scene_to_packed(new_scene)
			_got_to_scene(my_id)
		ResourceLoader.THREAD_LOAD_FAILED, ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			set_process(false)
			$ColorRect2.hide()
			$ColorRect2.modulate.a = 1.0
			if is_instance_valid(_crossfade_rect):
				_crossfade_rect.hide()
				_crossfade_rect.texture = null
				_crossfade_rect.modulate.a = 1.0

func _changing_scene(
	scene_to: String,
	start_type: Variant = TransitionType.SUDDEN,
	end_type: Variant = TransitionType.SUDDEN,
	start_duration: float = 0.6,
	end_duration: float = 0.75,
	transition_color: Color = Color.BLACK
) -> void:
	_ensure_crossfade_rect()
	_transition_id += 1
	var my_id := _transition_id

	scene_going = scene_to
	progress = []
	_transition_color = transition_color
	_start_duration = maxf(0.05, start_duration)
	_end_duration = maxf(0.05, end_duration)

	if start_type is bool:
		_start_type = TransitionType.SUDDEN
		_end_type = TransitionType.FADE if bool(start_type) else TransitionType.SUDDEN
		if end_type is float or end_type is int:
			_end_duration = maxf(0.05, float(end_type))
	else:
		_start_type = int(start_type)
		_end_type = int(end_type)

	if _fade_tween and _fade_tween.is_valid():
		_fade_tween.kill()
		_fade_tween = null

	_is_crossfading = (_start_type == TransitionType.CROSSFADE or _end_type == TransitionType.CROSSFADE)
	_start_finished = false
	set_process(false)

	if _is_crossfading:
		$ColorRect2.hide()
		$ColorRect2.modulate.a = 1.0
		_crossfade_rect.hide()
		_crossfade_rect.texture = null
		await get_tree().process_frame
		if my_id != _transition_id or not is_inside_tree():
			return
		var vp := get_viewport()
		var vp_tex := vp.get_texture() if is_instance_valid(vp) else null
		var img := vp_tex.get_image() if is_instance_valid(vp_tex) else null
		if img != null and not img.is_empty():
			_crossfade_rect.texture = ImageTexture.create_from_image(img)
			_crossfade_rect.modulate = Color(1.0, 1.0, 1.0, 1.0)
			_crossfade_rect.show()
		else:
			_is_crossfading = false
			$ColorRect2.color = _transition_color
			$ColorRect2.modulate.a = 1.0
			$ColorRect2.show()
		_start_finished = true
		ResourceLoader.load_threaded_request(scene_going)
		set_process(true)
		return

	_crossfade_rect.hide()
	_crossfade_rect.texture = null
	_crossfade_rect.modulate.a = 1.0

	$ColorRect2.color = _transition_color
	$ColorRect2.show()

	if _start_type == TransitionType.FADE:
		$ColorRect2.modulate.a = 0.0
		ResourceLoader.load_threaded_request(scene_going)
		set_process(true)
		_fade_tween = create_tween()
		_fade_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_fade_tween.set_trans(Tween.TRANS_SINE)
		_fade_tween.set_ease(Tween.EASE_IN)
		_fade_tween.tween_property($ColorRect2, "modulate:a", 1.0, _start_duration)
		_fade_tween.finished.connect(func() -> void:
			if my_id == _transition_id:
				_start_finished = true
		)
	else:
		$ColorRect2.modulate.a = 1.0
		_start_finished = true
		ResourceLoader.load_threaded_request(scene_going)
		set_process(true)

func _got_to_scene(expected_id: int) -> void:
	if _is_crossfading:
		await get_tree().create_timer(0.1, true, false, true).timeout
		if expected_id != _transition_id or not is_inside_tree():
			return
		if _fade_tween and _fade_tween.is_valid():
			_fade_tween.kill()
		_fade_tween = create_tween()
		_fade_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_fade_tween.set_trans(Tween.TRANS_SINE)
		_fade_tween.set_ease(Tween.EASE_OUT)
		_fade_tween.tween_property(_crossfade_rect, "modulate:a", 0.0, _end_duration)
		await _fade_tween.finished
		if expected_id != _transition_id:
			return
		_crossfade_rect.hide()
		_crossfade_rect.texture = null
		_crossfade_rect.modulate.a = 1.0
		_is_crossfading = false
		return

	await get_tree().create_timer(0.25, true, false, true).timeout
	if expected_id != _transition_id or not is_inside_tree():
		return

	if _end_type == TransitionType.FADE:
		if _fade_tween and _fade_tween.is_valid():
			_fade_tween.kill()
		_fade_tween = create_tween()
		_fade_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_fade_tween.set_trans(Tween.TRANS_SINE)
		_fade_tween.set_ease(Tween.EASE_OUT)
		_fade_tween.tween_property($ColorRect2, "modulate:a", 0.0, _end_duration)
		await _fade_tween.finished
		if expected_id != _transition_id:
			return
		$ColorRect2.hide()
		$ColorRect2.modulate.a = 1.0
	else:
		$ColorRect2.hide()
		$ColorRect2.modulate.a = 1.0
