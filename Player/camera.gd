class_name Camera
extends Camera3D

# handles camera movement

signal marker_returned

@export var use_bar_stool_rig: bool = true
@export var max_offset := Vector2(0.15, 0.15)
@export var max_roll := 0.05
@export var decay := 1.5
@export var noise_speed := 40.0

var trauma := 0.0
var noise := FastNoiseLite.new()
var noise_time := 0.0

var current_position: int = 3
var match_position_counter: Dictionary = {1: 3.17, 2: 0.17, 3: -2.83}
var down: bool = false
var is_transitioning: bool = false
var is_moving: bool = false
var default_camera_local_pos: Vector3 = Vector3.ZERO
var default_fov: float = 75.0

var _marker_tween: Tween = null
var _is_at_marker: bool = false
var _lock_mouse_tilt: bool = false
var _override_camera_transform: bool = false
var _has_saved_marker_return: bool = false
var _saved_marker_return_pos: Vector3 = Vector3.ZERO
var _saved_marker_return_rot: Vector3 = Vector3.ZERO
var _saved_marker_return_fov: float = 75.0

const CAMERA_Y_OFFSET: float = 0.3
const FRONT_CAMERA_Y_OFFSET: float = 0.06
const FRONT_CAMERA_Z_OFFSET: float = 0.6
const CAMERA_TILT_OFFSET: float = 5.0
const BASE_FRONT_CAMERA_ROTATION: Vector3 = Vector3(-10.0, 0.0, 0.0)
const BASE_BACK_CAMERA_ROTATION: Vector3 = Vector3(-12.0, 180.0, 0.0)

var base_camera_rotation: Vector3 = BASE_FRONT_CAMERA_ROTATION + Vector3(CAMERA_TILT_OFFSET, 0.0, 0.0)
var current_tilt_yaw: float = 0.0
var current_tilt_pitch: float = 0.0
const MAX_TILT_YAW: float = 3.0
const MAX_TILT_PITCH: float = 2.0

@onready var player_node: Node3D = get_parent() as Node3D

func _ready() -> void:
	noise.seed = randi()
	noise.frequency = 1.0
	default_fov = fov
	_saved_marker_return_fov = default_fov
	if use_bar_stool_rig:
		position.y += CAMERA_Y_OFFSET + FRONT_CAMERA_Y_OFFSET
		position.z += FRONT_CAMERA_Z_OFFSET
		default_camera_local_pos = position
		call_deferred("_setup_stool_markers")
	else:
		default_camera_local_pos = position
		base_camera_rotation = rotation_degrees

# aligns stool movement offsets to match the 3D scene seat markers
func _setup_stool_markers() -> void:
	var scene_root: Node = get_tree().current_scene
	if not scene_root:
		return
	var seat1 := scene_root.get_node_or_null("Seat1") as Node3D
	var seat2 := scene_root.get_node_or_null("Seat2") as Node3D
	var seat3 := scene_root.get_node_or_null("Seat3") as Node3D
	var cam_x_offset: float = position.x

	if seat3:
		match_position_counter[1] = seat3.global_position.x - cam_x_offset
	if seat2:
		match_position_counter[2] = seat2.global_position.x - cam_x_offset
	if seat1:
		match_position_counter[3] = seat1.global_position.x - cam_x_offset
		if player_node:
			position.z = (seat1.global_position.z + 1.6 + FRONT_CAMERA_Z_OFFSET) - player_node.global_position.z
			default_camera_local_pos = position

	if player_node and match_position_counter.has(current_position):
		player_node.position.x = match_position_counter[current_position]

func add_shake(amount: float) -> void:
	trauma = clampf(trauma + amount, 0.0, 1.0)

func _process(delta: float) -> void:
	_update_shake(delta)
	_update_mouse_tilt(delta)

# screenshake
func _update_shake(delta: float) -> void:
	if trauma > 0.0:
		trauma = maxf(trauma - decay * delta, 0.0)
		noise_time += delta * noise_speed
		var shake := trauma * trauma
		h_offset = max_offset.x * shake * noise.get_noise_2d(noise_time, 0.0)
		v_offset = max_offset.y * shake * noise.get_noise_2d(0.0, noise_time)
		rotation.z = max_roll * shake * noise.get_noise_2d(noise_time, noise_time)
	else:
		h_offset = 0.0
		v_offset = 0.0
		if not _override_camera_transform:
			rotation.z = 0.0

# tilts camera angles towards cursor
func _update_mouse_tilt(delta: float) -> void:
	if _override_camera_transform:
		return
	if _lock_mouse_tilt:
		current_tilt_yaw = lerpf(current_tilt_yaw, 0.0, 1.0 - exp(-12.0 * delta))
		current_tilt_pitch = lerpf(current_tilt_pitch, 0.0, 1.0 - exp(-12.0 * delta))
		rotation_degrees.x = base_camera_rotation.x + current_tilt_pitch
		rotation_degrees.y = base_camera_rotation.y + current_tilt_yaw
		return
	var viewport_rect := get_viewport().get_visible_rect()
	var center := viewport_rect.size * 0.5
	if center.x <= 0.0 or center.y <= 0.0:
		return
	var mouse_pos := get_viewport().get_mouse_position()
	var norm_x := clampf((mouse_pos.x - center.x) / center.x, -1.0, 1.0)
	var norm_y := clampf((mouse_pos.y - center.y) / center.y, -1.0, 1.0)
	var target_yaw := -norm_x * MAX_TILT_YAW
	var target_pitch := -norm_y * MAX_TILT_PITCH
	current_tilt_yaw = lerpf(current_tilt_yaw, target_yaw, 1.0 - exp(-10.0 * delta))
	current_tilt_pitch = lerpf(current_tilt_pitch, target_pitch, 1.0 - exp(-10.0 * delta))
	rotation_degrees.x = base_camera_rotation.x + current_tilt_pitch
	rotation_degrees.y = base_camera_rotation.y + current_tilt_yaw

# slides the player between the 3 stools
func moving_around(right: bool) -> void:
	if GameState.after_night_locked:
		return
	if not use_bar_stool_rig or down or is_transitioning or is_moving or not player_node:
		return
	if right:
		if current_position > 1:
			current_position -= 1
			_tween_to_stool(match_position_counter[current_position])
	else:
		if current_position < 3:
			current_position += 1
			_tween_to_stool(match_position_counter[current_position])

func _tween_to_stool(target_x: float) -> void:
	is_moving = true
	var tween := get_tree().create_tween()
	tween.set_trans(Tween.TRANS_SINE)
	tween.set_ease(Tween.EASE_OUT)
	tween.tween_property(player_node, "position:x", target_x, 0.15)
	tween.finished.connect(_on_stool_move_finished)

func _on_stool_move_finished() -> void:
	is_moving = false

# toggles between facing front or back counter
func bendover() -> void:
	if GameState.after_night_locked:
		return
	if not use_bar_stool_rig or is_transitioning or is_moving or _is_at_marker:
		return
	is_transitioning = true
	if down:
		_look_forward()
	else:
		_look_behind()
	down = !down

func _look_behind() -> void:
	var tween := get_tree().create_tween().set_parallel(true)
	tween.set_trans(Tween.TRANS_SINE)
	tween.set_ease(Tween.EASE_OUT)
	var back_pos := Vector3(3.28, 2.75, 0.85)
	var camera_mark := get_tree().get_first_node_in_group("counter_mark") as Node3D
	if not camera_mark and player_node and "counter" in player_node and player_node.counter:
		camera_mark = player_node.counter.get_node_or_null("Camera mark") as Node3D
	if camera_mark:
		back_pos = camera_mark.global_position
	back_pos.y += CAMERA_Y_OFFSET

	var target_rot := BASE_BACK_CAMERA_ROTATION + Vector3(CAMERA_TILT_OFFSET, 0.0, 0.0)
	tween.tween_property(self, "base_camera_rotation", target_rot, 0.5)
	tween.tween_property(self, "global_position", back_pos, 0.5)
	tween.chain().tween_callback(_on_bendover_finished)

func _look_forward() -> void:
	var tween := get_tree().create_tween().set_parallel(true)
	tween.set_trans(Tween.TRANS_SINE)
	tween.set_ease(Tween.EASE_OUT)
	var target_rot := BASE_FRONT_CAMERA_ROTATION + Vector3(CAMERA_TILT_OFFSET, 0.0, 0.0)
	tween.tween_property(self, "base_camera_rotation", target_rot, 0.5)
	tween.tween_property(self, "position", default_camera_local_pos, 0.5)
	tween.chain().tween_callback(_on_bendover_finished)

func _on_bendover_finished() -> void:
	is_transitioning = false

func move_to_seat_for_after_night(seat_num: int = 2, duration: float = 0.55) -> void:
	if not use_bar_stool_rig or not player_node:
		return
	if _marker_tween and _marker_tween.is_valid():
		_marker_tween.kill()
	_is_at_marker = false
	_lock_mouse_tilt = false
	_override_camera_transform = false
	_has_saved_marker_return = false
	_saved_marker_return_fov = default_fov

	var target_stool_idx := 4 - clampi(seat_num, 1, 3)
	var target_x: float = float(match_position_counter.get(target_stool_idx, player_node.position.x))
	var target_rot := BASE_FRONT_CAMERA_ROTATION + Vector3(CAMERA_TILT_OFFSET, 0.0, 0.0)

	var was_down := down
	down = false
	current_position = target_stool_idx
	is_transitioning = true
	is_moving = true

	var tween := get_tree().create_tween().set_parallel(true)
	tween.set_trans(Tween.TRANS_SINE)
	tween.set_ease(Tween.EASE_OUT)
	tween.tween_property(player_node, "position:x", target_x, duration)
	if was_down or position.distance_to(default_camera_local_pos) > 0.005:
		tween.tween_property(self, "position", default_camera_local_pos, duration)
	tween.tween_property(self, "base_camera_rotation", target_rot, duration)
	if not is_equal_approx(fov, default_fov):
		tween.tween_property(self, "fov", default_fov, duration)
	await tween.finished
	is_transitioning = false
	is_moving = false

func focus_on_npc_face(target_world_pos: Vector3, target_fov: float = 58.0, duration: float = 0.85, dolly_distance: float = 0.65) -> Tween:
	if _marker_tween and _marker_tween.is_valid():
		_marker_tween.kill()
	if not _has_saved_marker_return:
		_saved_marker_return_pos = global_position
		_saved_marker_return_rot = base_camera_rotation
		_saved_marker_return_fov = fov
		_has_saved_marker_return = true
	_is_at_marker = true
	_lock_mouse_tilt = true
	_override_camera_transform = true

	var start_pos := global_position
	var start_quat := global_transform.basis.orthonormalized().get_rotation_quaternion()
	var start_fov := fov

	var to_target := target_world_pos - start_pos
	var d_start := maxf(to_target.length(), 0.1)
	var view_dir := (to_target / d_start) if d_start > 0.001 else -global_transform.basis.z.normalized()
	var flat_back := Vector3(-view_dir.x, 0.0, -view_dir.z)
	if flat_back.length_squared() > 0.0001:
		flat_back = flat_back.normalized()
	else:
		flat_back = Vector3.BACK

	var end_pos := start_pos + flat_back * dolly_distance
	end_pos.y = lerpf(start_pos.y, target_world_pos.y + 0.06, 0.35)

	var end_quat := start_quat
	if end_pos.distance_squared_to(target_world_pos) > 0.0001:
		var look_xf := Transform3D(Basis.IDENTITY, end_pos).looking_at(target_world_pos, Vector3.UP)
		end_quat = look_xf.basis.orthonormalized().get_rotation_quaternion()

	var d_end := maxf(end_pos.distance_to(target_world_pos), 0.1)
	var half_h_start := d_start * tan(deg_to_rad(clampf(start_fov, 20.0, 120.0) * 0.5))
	var half_h_end := d_end * tan(deg_to_rad(clampf(target_fov, 20.0, 120.0) * 0.5))

	_marker_tween = get_tree().create_tween()
	_marker_tween.set_trans(Tween.TRANS_SINE)
	_marker_tween.set_ease(Tween.EASE_IN_OUT)
	_marker_tween.tween_method(func(t: float) -> void:
		var cur_pos := start_pos.lerp(end_pos, t)
		var cur_quat := start_quat.slerp(end_quat, t)
		global_transform = Transform3D(Basis(cur_quat), cur_pos)
		var cur_dist := maxf(cur_pos.distance_to(target_world_pos), 0.1)
		var cur_half_h := lerpf(half_h_start, half_h_end, t)
		fov = clampf(rad_to_deg(2.0 * atan(cur_half_h / cur_dist)), 25.0, 110.0)
	, 0.0, 1.0, maxf(duration, 0.05))
	return _marker_tween

func focus_on_summary(marker: Node3D, duration: float = 1.05) -> Tween:
	if not is_instance_valid(marker):
		return null
	if _marker_tween and _marker_tween.is_valid():
		_marker_tween.kill()
	if not _has_saved_marker_return:
		_saved_marker_return_pos = global_position
		_saved_marker_return_rot = base_camera_rotation
		_saved_marker_return_fov = fov
		_has_saved_marker_return = true
	_is_at_marker = true
	_lock_mouse_tilt = true
	_override_camera_transform = true

	var start_pos := global_position
	var start_quat := global_transform.basis.orthonormalized().get_rotation_quaternion()
	var end_pos := marker.global_position
	var end_quat := marker.global_transform.basis.orthonormalized().get_rotation_quaternion()

	_marker_tween = get_tree().create_tween()
	_marker_tween.set_trans(Tween.TRANS_SINE)
	_marker_tween.set_ease(Tween.EASE_IN_OUT)
	_marker_tween.tween_method(func(t: float) -> void:
		var cur_pos := start_pos.lerp(end_pos, t)
		var cur_quat := start_quat.slerp(end_quat, t)
		global_transform = Transform3D(Basis(cur_quat), cur_pos)
	, 0.0, 1.0, maxf(duration, 0.05))
	return _marker_tween

func focus_on_marker(marker: Node3D, duration: float = 0.5) -> void:
	if not is_instance_valid(marker):
		return
	if _marker_tween and _marker_tween.is_valid():
		_marker_tween.kill()
	if not _has_saved_marker_return:
		_saved_marker_return_pos = global_position
		_saved_marker_return_rot = base_camera_rotation
		_saved_marker_return_fov = fov
		_has_saved_marker_return = true
	_is_at_marker = true
	_override_camera_transform = false

	var target_rot := BASE_BACK_CAMERA_ROTATION + Vector3(CAMERA_TILT_OFFSET, 0.0, 0.0)
	_marker_tween = get_tree().create_tween().set_parallel(true)
	_marker_tween.set_trans(Tween.TRANS_CUBIC)
	_marker_tween.set_ease(Tween.EASE_IN_OUT)
	_marker_tween.tween_property(self, "global_position", marker.global_position, duration)
	_marker_tween.tween_property(self, "base_camera_rotation", target_rot, duration)

func return_from_marker(duration: float = 0.5) -> void:
	if not _is_at_marker:
		marker_returned.emit()
		return
	if _marker_tween and _marker_tween.is_valid():
		_marker_tween.kill()
	if _override_camera_transform:
		_override_camera_transform = false
		base_camera_rotation = rotation_degrees
		current_tilt_yaw = 0.0
		current_tilt_pitch = 0.0
	var target_pos := _saved_marker_return_pos
	var target_rot := _saved_marker_return_rot
	var target_fov := _saved_marker_return_fov
	_marker_tween = get_tree().create_tween().set_parallel(true)
	_marker_tween.set_trans(Tween.TRANS_CUBIC)
	_marker_tween.set_ease(Tween.EASE_IN_OUT)
	_marker_tween.tween_property(self, "global_position", target_pos, duration)
	_marker_tween.tween_property(self, "base_camera_rotation", target_rot, duration)
	_marker_tween.tween_property(self, "fov", target_fov, duration)
	_marker_tween.chain().tween_callback(_on_marker_return_finished)

func _on_marker_return_finished() -> void:
	_is_at_marker = false
	_lock_mouse_tilt = false
	_override_camera_transform = false
	_has_saved_marker_return = false
	marker_returned.emit()
