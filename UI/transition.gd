extends CanvasLayer
var scene_going : String = ""
var progress : Array = []
var _fade_in: bool = false
var _fade_in_duration: float = 0.75
var _fade_tween: Tween = null

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)

func _process(_delta: float) -> void:
	var status = ResourceLoader.load_threaded_get_status(scene_going, progress)

	match status:
		ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			print("Loading: ", progress[0] * 100, "%")
		ResourceLoader.THREAD_LOAD_LOADED:
			set_process(false)
			var new_scene = ResourceLoader.load_threaded_get(scene_going)
			get_tree().change_scene_to_packed(new_scene)
			_got_to_scene()

func _changing_scene(scene_to, fade_in: bool = false, fade_in_duration: float = 0.75):
	scene_going = scene_to
	_fade_in = fade_in
	_fade_in_duration = maxf(0.05, fade_in_duration)
	if _fade_tween and _fade_tween.is_valid():
		_fade_tween.kill()
		_fade_tween = null
	$ColorRect2.modulate.a = 1.0
	$ColorRect2.show()
	ResourceLoader.load_threaded_request(scene_going)
	set_process(true)

func _got_to_scene():
	await get_tree().create_timer(0.3).timeout
	if _fade_in:
		if _fade_tween and _fade_tween.is_valid():
			_fade_tween.kill()
		_fade_tween = create_tween()
		_fade_tween.set_trans(Tween.TRANS_SINE)
		_fade_tween.set_ease(Tween.EASE_OUT)
		_fade_tween.tween_property($ColorRect2, "modulate:a", 0.0, _fade_in_duration)
		await _fade_tween.finished
		$ColorRect2.hide()
		$ColorRect2.modulate.a = 1.0
	else:
		$ColorRect2.hide()
		$ColorRect2.modulate.a = 1.0