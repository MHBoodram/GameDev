extends CanvasLayer

const BLOOD_TIME_LIMIT: float = 12.0

@export_group("Night Difficulty Scaling")
@export var easiest_time_limit: float = BLOOD_TIME_LIMIT
@export var hardest_time_limit: float = 8.0
@export_range(0.05, 5.0, 0.05) var timer_difficulty_factor: float = 1.0
@export var easiest_approach_duration: float = 2.0
@export var hardest_approach_duration: float = 1.2
@export_range(0.05, 5.0, 0.05) var approach_difficulty_factor: float = 1.0
@export var easiest_timing_tolerance: float = 2.5 # Scale distance from 0.8 before blood drops to 0
@export var hardest_timing_tolerance: float = 1.25
@export_range(0.05, 5.0, 0.05) var timing_tolerance_difficulty_factor: float = 1.0
@export var easiest_spawn_interval_min: float = 0.40
@export var hardest_spawn_interval_min: float = 0.22
@export var easiest_spawn_interval_max: float = 0.75
@export var hardest_spawn_interval_max: float = 0.42
@export_range(0.05, 5.0, 0.05) var spawn_interval_difficulty_factor: float = 1.0
@export var easiest_cell_scale: float = 2.0
@export var hardest_cell_scale: float = 1.45
@export_range(0.05, 5.0, 0.05) var cell_scale_difficulty_factor: float = 1.0
@export var easiest_cell_count: int = 10
@export var hardest_cell_count: int = 10
@export_range(0.05, 5.0, 0.05) var cell_count_difficulty_factor: float = 1.0

@onready var blood_cells_scene := load("res://Player/Drink/Minigame/Blood/blood_cells.tscn")
var blood_cells_obtain: float = 0.0
var previous_cells: float = 0.0
var blood_cells_total: int = 10
var phase: float = 0.0
var _is_finishing: bool = false
var _spawning_stopped: bool = false
var _minigame_timer: MinigameTimer = null
var _active_approach_duration: float = 2.0
var _active_timing_tolerance: float = 2.5
var _active_spawn_interval_min: float = 0.40
var _active_spawn_interval_max: float = 0.75
var _active_cell_scale: float = 2.0
var _active_cell_count: int = 10
#@onready var inside_glass = $Inside
#@onready var outside_glass = $Inside/Outside

@export var min_distance := 150.0
const MAX_ATTEMPTS := 50

func _apply_night_difficulty() -> void:
	_active_approach_duration = maxf(0.25, MinigameTimer.get_scaled_value(easiest_approach_duration, hardest_approach_duration, approach_difficulty_factor))
	_active_timing_tolerance = maxf(0.1, MinigameTimer.get_scaled_value(easiest_timing_tolerance, hardest_timing_tolerance, timing_tolerance_difficulty_factor))
	_active_spawn_interval_min = maxf(0.05, MinigameTimer.get_scaled_value(easiest_spawn_interval_min, hardest_spawn_interval_min, spawn_interval_difficulty_factor))
	_active_spawn_interval_max = maxf(_active_spawn_interval_min, MinigameTimer.get_scaled_value(easiest_spawn_interval_max, hardest_spawn_interval_max, spawn_interval_difficulty_factor))
	_active_cell_scale = maxf(0.5, MinigameTimer.get_scaled_value(easiest_cell_scale, hardest_cell_scale, cell_scale_difficulty_factor))
	_active_cell_count = maxi(1, MinigameTimer.get_scaled_int(easiest_cell_count, hardest_cell_count, cell_count_difficulty_factor))
	blood_cells_total = _active_cell_count

func _ready() -> void:
	_apply_night_difficulty()
	if GameState.minigame_host:
		var bottle = GameState.minigame_host.get_blood_bottle(GameState.main_node)
		previous_cells = bottle.current_liquid if bottle and "current_liquid" in bottle else 0.0
	set_fill(previous_cells)

	_minigame_timer = MinigameTimer.new()
	add_child(_minigame_timer)
	_minigame_timer.timed_out.connect(_on_timer_timed_out)

	SFXAudio.play_draw()
	$AnimationPlayer.play("hurt")
	await $AnimationPlayer.animation_finished
	if not is_inside_tree() or _is_finishing:
		return

	_minigame_timer.start_scaled(easiest_time_limit, hardest_time_limit, timer_difficulty_factor)

	for i in _active_cell_count:
		if not is_inside_tree() or _spawning_stopped or _is_finishing:
			return
		_spawn_blood_drops()
		await get_tree().create_timer(randf_range(_active_spawn_interval_min, _active_spawn_interval_max)).timeout
	#_finish_game()

func _input(event: InputEvent) -> void:
	if _is_finishing:
		return
	if get_tree().paused or GameState.is_dialogue_open:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		_on_timer_timed_out()
		get_viewport().set_input_as_handled()

func _check_all_finished() -> void:
	#blood_cells_total -= 1
	if blood_cells_total <= 0:
		_finish_game()

func _on_timer_timed_out() -> void:
	if _is_finishing:
		return
	_spawning_stopped = true
	for node in get_tree().get_nodes_in_group("blood_buttons"):
		if is_instance_valid(node) and not ("cutted" in node and node.cutted):
			node.queue_free()
	_finish_game()

func _finish_game() -> void:
	if _is_finishing:
		return
	_is_finishing = true
	_spawning_stopped = true
	if is_instance_valid(_minigame_timer):
		_minigame_timer.stop()
	$AnimationPlayer.play_backwards("hurt")
	await $AnimationPlayer.animation_finished
	if GameState.minigame_host:
		GameState.minigame_host.add_blood_to_bottle(GameState.main_node, blood_cells_obtain)
	queue_free()

func _return_nothing() -> void:
	blood_cells_total -= 1
	_check_all_finished()

# collects sliced blood drop and tweens particles toward vial
func _return_blood(blood: float = 0.0, node_position: Vector2 = Vector2.ZERO) -> void:
	blood_cells_total -= 1
	if blood_cells_total <= 0 and is_instance_valid(_minigame_timer):
		_minigame_timer.set_paused(true)
	var explosion := make_red_particles_2d_explsion(node_position)
	var particle := make_red_particles_2d()
	explosion.global_position = node_position
	particle.global_position = node_position
	add_child(explosion)
	add_child(particle)

	var tween := create_tween()
	tween.set_trans(Tween.TRANS_SINE)
	tween.set_ease(Tween.EASE_OUT)
	tween.tween_property(particle, "global_position", $Marker2D.global_position, 1.0)
	await tween.finished
	if is_instance_valid(particle):
		particle.queue_free()

	var shake_intensity := blood * 2.0
	var second_tween := create_tween()
	second_tween.set_trans(Tween.TRANS_SINE)
	second_tween.set_ease(Tween.EASE_OUT)
	second_tween.tween_property($Sprite2D, "rotation_degrees", shake_intensity, 0.1)
	second_tween.tween_property($Sprite2D, "rotation_degrees", -shake_intensity, 0.1)
	second_tween.tween_property($Sprite2D, "rotation_degrees", 0.0, 0.1)

	blood_cells_obtain += blood
	set_fill(blood_cells_obtain / 100.0 + previous_cells / 100.0)
	$Label.text = "{blood_drop} " + str(int(blood_cells_obtain))
	TextIcons.apply_to_control($Label)
	_check_all_finished()

func _process(delta: float) -> void:
	phase += delta * 2.0
	var mat := $Sprite2D/Sprite2D.material as ShaderMaterial
	if mat:
		mat.set_shader_parameter("wave_phase", phase)
		mat.set_shader_parameter("wave_amplitude", 0.01)

func set_fill(value: float) -> void:
	var mat := $Sprite2D/Sprite2D.material as ShaderMaterial
	if mat:
		mat.set_shader_parameter("fill_amount", value)

func make_red_particles_2d_explsion(emitter_pos: Variant = null) -> CPUParticles2D:
	SFXAudio.play_stab(emitter_pos)
	var p := CPUParticles2D.new()
	p.texture = make_tear_texture(16, 24)
	p.emitting = true
	p.amount = 15
	p.lifetime = 0.6
	p.one_shot = true
	p.explosiveness = 1.0
	# Burst outward in all directions
	p.direction = Vector2(0, -1)
	p.spread = 180.0
	p.initial_velocity_min = 100.0
	p.initial_velocity_max = 150.0
	p.gravity = Vector2(0, 400)
	# Rotate each drop so it points along its movement
	p.particle_flag_align_y = true
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.0
	p.color = Color.RED

	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1, 1))
	ramp.set_color(1, Color(1, 1, 1, 0))
	p.color_ramp = ramp
	p.finished.connect(p.queue_free)
	return p

func make_tear_texture(w: int = 16, h: int = 24) -> Texture2D:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 1, 1, 0))
	var r := w * 0.5 - 1.0
	var cx := w * 0.5 - 0.5
	var cy := h - r - 1.0
	for y in h:
		for x in w:
			var half: float
			if y < cy:
				# Tapered top: width grows from 0 at the tip to r
				half = r * pow(y / cy, 1.5)
			else:
				# Round bottom
				var dy: float = float(y) - cy
				half = sqrt(maxf(r * r - dy * dy, 0.0))
			if absf(x - cx) <= half:
				img.set_pixel(x, y, Color.WHITE)
	return ImageTexture.create_from_image(img)

func make_red_particles_2d() -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.texture = make_circle_texture(32)
	p.emitting = true
	p.amount = 25
	p.lifetime = 0.6
	p.gravity = Vector2.ZERO
	p.scale_amount_min = 0.5
	p.scale_amount_max = 0.5
	# Fade from opaque red to transparent red over each particle's life
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 0, 0, 1))
	ramp.set_color(1, Color(1, 0, 0, 0))
	p.color_ramp = ramp
	return p

func make_circle_texture(diameter: int = 32) -> Texture2D:
	var gradient := Gradient.new()
	gradient.set_color(0, Color.WHITE)
	gradient.set_color(1, Color(1, 1, 1, 0))
	gradient.set_offset(0, 0.9)  # solid until 90% of the radius, then a thin fade
	gradient.set_offset(1, 1.0)
	var tex := GradientTexture2D.new()
	tex.gradient = gradient
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = diameter
	tex.height = diameter
	return tex

func _spawn_blood_drops() -> void:
	var padding := 300.0
	var visible_size := get_viewport().get_visible_rect().size
	var pos := Vector2.ZERO
	var found := false
	for i in MAX_ATTEMPTS:
		pos = Vector2(randf_range(padding, visible_size.x - padding), randf_range(padding, visible_size.y - padding))
		if _is_position_free(pos):
			found = true
			break
	if not found:
		return
	var inst: Node = blood_cells_scene.instantiate()
	if inst.has_method("setup"):
		inst.setup(_active_approach_duration, _active_timing_tolerance, _active_cell_scale)
	add_child(inst)
	inst.position = pos
	inst.add_to_group("blood_buttons")

func _is_position_free(pos: Vector2) -> bool:
	for node in get_tree().get_nodes_in_group("blood_buttons"):
		if node.position.distance_to(pos) < min_distance:
			return false
	return true
