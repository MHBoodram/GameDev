extends Node
## Autoload that plays menu sound effects on the "UI" audio bus.
## Assign the two WAV files in the Inspector on UIAudio.tscn

@export var click_stream: AudioStream # button clicks
@export var pause_stream: AudioStream # pressing Esc to pause / unpause
@export var bus_name: StringName = &"UI"

const PAN_STEPS := 4 # -0.4 to +0.4 in 0.1 increments for UI clicks
const UI_CLICK_MAX_PAN := 0.45
const UI_CLICK_BASE_DB := 1.0
const UI_PAUSE_BASE_DB := 0.5
const EFFECT_EQ_NAME := "InkAudioEQ"
const EFFECT_COMP_NAME := "InkAudioComp"
const EFFECT_LIMIT_NAME := "InkAudioLimit"

static var _buses_configured: bool = false

var _click_player: AudioStreamPlayer
var _pause_player: AudioStreamPlayer
var _ui_pan_buses_ready: bool = false

func _ready() -> void:
	# AudioStreamPlayers stop when the tree is paused unless they can process
	# while paused, so this node (and all it's children nodes) must always process
	ensure_audio_setup()
	_ensure_ui_pan_buses()
	_click_player = create_bus_player(self, click_stream, bus_name, &"UIAudio")
	_pause_player = create_bus_player(self, pause_stream, bus_name, &"UIAudio")

static func ensure_audio_setup() -> void:
	if _buses_configured:
		return
	_buses_configured = true

	_ensure_bus(&"Music", &"Master")
	_ensure_bus(&"SFX", &"Master")
	_ensure_bus(&"UI", &"Master")

	_configure_master_bus()
	_configure_music_bus()
	_configure_sfx_bus()
	_configure_ui_bus()

static func _ensure_bus(target_bus: StringName, send_to: StringName = &"Master") -> int:
	var idx := AudioServer.get_bus_index(target_bus)
	if idx == -1:
		AudioServer.add_bus(-1)
		idx = AudioServer.bus_count - 1
		AudioServer.set_bus_name(idx, String(target_bus))
		if AudioServer.get_bus_index(send_to) != -1:
			AudioServer.set_bus_send(idx, send_to)
	return idx

static func _has_named_effect(bus_idx: int, effect_name: String) -> bool:
	for i in AudioServer.get_bus_effect_count(bus_idx):
		var eff := AudioServer.get_bus_effect(bus_idx, i)
		if eff and eff.resource_name == effect_name:
			return true
	return false

static func _add_eq10(bus_idx: int, gains_db: Array[float]) -> void:
	if bus_idx == -1 or _has_named_effect(bus_idx, EFFECT_EQ_NAME):
		return
	var eq := AudioEffectEQ10.new()
	eq.resource_name = EFFECT_EQ_NAME
	for i in mini(gains_db.size(), 10):
		eq.set_band_gain_db(i, gains_db[i])
	AudioServer.add_bus_effect(bus_idx, eq)

static func _add_compressor(bus_idx: int, threshold: float, ratio: float, attack_us: float, release_ms: float, makeup_gain: float) -> void:
	if bus_idx == -1 or _has_named_effect(bus_idx, EFFECT_COMP_NAME):
		return
	var comp := AudioEffectCompressor.new()
	comp.resource_name = EFFECT_COMP_NAME
	comp.threshold = threshold
	comp.ratio = ratio
	comp.attack_us = clampf(attack_us, 20.0, 2000.0)
	comp.release_ms = clampf(release_ms, 20.0, 2000.0)
	comp.gain = makeup_gain
	AudioServer.add_bus_effect(bus_idx, comp)

static func _add_limiter(bus_idx: int, ceiling_db: float, threshold_db: float, soft_clip_db: float = 2.0) -> void:
	if bus_idx == -1 or _has_named_effect(bus_idx, EFFECT_LIMIT_NAME):
		return
	var lim := AudioEffectLimiter.new()
	lim.resource_name = EFFECT_LIMIT_NAME
	lim.ceiling_db = ceiling_db
	lim.threshold_db = threshold_db
	lim.soft_clip_db = soft_clip_db
	AudioServer.add_bus_effect(bus_idx, lim)

static func _configure_master_bus() -> void:
	var idx := AudioServer.get_bus_index(&"Master")
	if idx == -1:
		return
	_add_limiter(idx, -0.5, -1.5, 1.5)

static func _configure_music_bus() -> void:
	var idx := AudioServer.get_bus_index(&"Music")
	if idx == -1:
		return
	# Warm bar-jazz EQ: clean sub-bass, warm body, pocket in upper-mids for SFX/dialogue clarity
	_add_eq10(idx, [-6.0, -1.5, 0.5, -2.0, -1.5, -2.5, -3.0, -1.5, 1.0, -1.0])
	_add_compressor(idx, -18.0, 3.5, 1500.0, 260.0, 4.5)
	_add_limiter(idx, -3.0, -4.0, 2.0)

static func _configure_sfx_bus() -> void:
	var idx := AudioServer.get_bus_index(&"SFX")
	if idx == -1:
		return
	# Crisp Foley/combo EQ: tight low-cut, body at 125Hz, clear attack/presence at 1-4kHz
	_add_eq10(idx, [-8.0, -2.0, 1.0, -1.5, 0.0, 1.5, 2.5, 2.0, 0.5, -2.0])
	_add_compressor(idx, -16.0, 4.0, 700.0, 140.0, 5.0)
	_add_limiter(idx, -1.0, -2.0, 2.0)

static func _configure_ui_bus() -> void:
	var idx := AudioServer.get_bus_index(&"UI")
	if idx == -1:
		return
	_add_eq10(idx, [-10.0, -6.0, -2.0, -1.0, 0.0, 1.5, 2.0, 1.0, 0.0, -2.5])
	_add_compressor(idx, -14.0, 3.0, 400.0, 100.0, 3.0)
	_add_limiter(idx, -1.5, -2.5, 1.5)

static func ensure_pan_buses(base_bus: StringName, prefix: String, max_step: int) -> void:
	var parent_idx := _ensure_bus(base_bus, &"Master")
	if parent_idx == -1:
		return
	for step in range(-max_step, max_step + 1):
		var pan_bus := StringName("%s_%d" % [prefix, step])
		var idx := AudioServer.get_bus_index(pan_bus)
		if idx == -1:
			AudioServer.add_bus(-1)
			idx = AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, String(pan_bus))
			AudioServer.set_bus_send(idx, base_bus)
		else:
			AudioServer.set_bus_send(idx, base_bus)
		if AudioServer.get_bus_effect_count(idx) == 0:
			var panner := AudioEffectPanner.new()
			panner.pan = clampf(float(step) * 0.1, -1.0, 1.0)
			AudioServer.add_bus_effect(idx, panner)

static func get_panned_bus_name(base_bus: StringName, prefix: String, pan: float, max_step: int) -> StringName:
	var step := clampi(roundi(pan * 10.0), -max_step, max_step)
	if step == 0:
		return base_bus
	var candidate := StringName("%s_%d" % [prefix, step])
	if AudioServer.get_bus_index(candidate) != -1:
		return candidate
	return base_bus

static func compute_emitter_spatial(emitter: Variant, viewport: Viewport, max_2d_pan: float = 0.75, max_3d_pan: float = 0.85, apply_3d_distance: bool = true) -> Dictionary:
	var out := {"pan": 0.0, "dist_db": 0.0}
	if emitter == null:
		return out
	if emitter is float or emitter is int:
		out["pan"] = clampf(float(emitter), -max_3d_pan, max_3d_pan)
		return out

	var vp_size := Vector2(1280.0, 720.0)
	if is_instance_valid(viewport):
		var rect_size := viewport.get_visible_rect().size
		if rect_size.x > 1.0 and rect_size.y > 1.0:
			vp_size = rect_size

	if emitter is Vector2:
		var sx := (emitter as Vector2).x
		out["pan"] = clampf((sx / vp_size.x) * 2.0 - 1.0, -max_2d_pan, max_2d_pan)
		return out

	if emitter is Control:
		var ctrl := emitter as Control
		if is_instance_valid(ctrl) and ctrl.is_inside_tree():
			var center_x := ctrl.get_global_rect().get_center().x
			out["pan"] = clampf((center_x / vp_size.x) * 2.0 - 1.0, -max_2d_pan, max_2d_pan)
		return out

	if emitter is Node2D:
		var n2d := emitter as Node2D
		if is_instance_valid(n2d) and n2d.is_inside_tree():
			var screen_x := n2d.get_global_transform_with_canvas().origin.x
			out["pan"] = clampf((screen_x / vp_size.x) * 2.0 - 1.0, -max_2d_pan, max_2d_pan)
		return out

	var world_pos: Variant = null
	if emitter is Vector3:
		world_pos = emitter
	elif emitter is Node3D:
		var n3d := emitter as Node3D
		if is_instance_valid(n3d) and n3d.is_inside_tree():
			world_pos = n3d.global_position

	if world_pos is Vector3 and is_instance_valid(viewport):
		var cam := viewport.get_camera_3d()
		if is_instance_valid(cam):
			var delta_vec := (world_pos as Vector3) - cam.global_position
			var dist := delta_vec.length()
			if dist > 0.001:
				var dir := delta_vec / dist
				var right_dot := dir.dot(cam.global_transform.basis.x)
				out["pan"] = clampf(right_dot * 1.15, -max_3d_pan, max_3d_pan)
			if apply_3d_distance:
				out["dist_db"] = -clampf(maxf(0.0, dist - 2.2) * 0.45, 0.0, 3.5)

	return out

func _ensure_ui_pan_buses() -> void:
	if _ui_pan_buses_ready:
		return
	_ui_pan_buses_ready = true
	ensure_pan_buses(bus_name, "UI_Pan", PAN_STEPS)

static func create_bus_player(parent: Node, stream: AudioStream, target_bus: StringName, owner_tag: StringName = &"Audio") -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.stream = stream
	if AudioServer.get_bus_index(target_bus) != -1:
		player.bus = target_bus
	else:
		push_warning("%s: bus '%s' not found, falling back to Master." % [owner_tag, target_bus])
		player.bus = &"Master"
	if is_instance_valid(parent):
		parent.add_child(player)
	return player

static func play_player(player: AudioStreamPlayer) -> void:
	if player and player.stream:
		player.play()

func play_click(emitter: Variant = null) -> void:
	if not is_instance_valid(click_stream) or not is_inside_tree():
		return
	_ensure_ui_pan_buses()
	var resolved_emitter: Variant = emitter
	if resolved_emitter == null:
		var vp := get_viewport()
		if is_instance_valid(vp):
			resolved_emitter = vp.get_mouse_position()
	var spatial := compute_emitter_spatial(resolved_emitter, get_viewport(), UI_CLICK_MAX_PAN, UI_CLICK_MAX_PAN, false)
	var pan_bus := get_panned_bus_name(bus_name, "UI_Pan", float(spatial["pan"]), PAN_STEPS)
	if is_instance_valid(_click_player):
		_click_player.bus = pan_bus if AudioServer.get_bus_index(pan_bus) != -1 else &"Master"
		_click_player.volume_db = UI_CLICK_BASE_DB
		_click_player.pitch_scale = randf_range(0.98, 1.03)
		play_player(_click_player)

func play_pause() -> void:
	if is_instance_valid(_pause_player):
		_pause_player.bus = bus_name if AudioServer.get_bus_index(bus_name) != -1 else &"Master"
		_pause_player.volume_db = UI_PAUSE_BASE_DB
	play_player(_pause_player)

func hook_buttons(root: Node) -> void:
	for node in root.find_children("*", "BaseButton", true, false):
		var button := node as BaseButton
		if not button.has_meta("_uiaudio_hooked"):
			button.set_meta("_uiaudio_hooked", true)
			button.pressed.connect(play_click.bind(button))
