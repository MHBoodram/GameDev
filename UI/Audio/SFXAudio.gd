# All audio sound effects
extends Node

const UI_AUDIO_SCRIPT := preload("res://UI/Audio/UIAudio.gd")

const PAN_STEPS := 8 # -0.8 to +0.8 in 0.1 increments
const SFX_MAX_2D_PAN := 0.75
const SFX_MAX_HUD_PAN := 0.50
const SFX_MAX_3D_PAN := 0.85

const COIN_MEDIUM_THRESHOLD := 30.0
const COIN_MAX_LAYERS := 5
const COIN_STAGGER_SECONDS := 0.07

const COMBO_LOG_HALF_POINT := 1.6
const COMBO_PITCH_MIN := 1.0
const COMBO_PITCH_MAX := 1.85
const COMBO_PLUCK_MIN_DB := -3.5
const COMBO_PLUCK_MAX_DB := 6.0
const COMBO_ORCHESTRA_START_STEP := 5
const COMBO_ORCHESTRA_LOG_HALF_POINT := 1.6
const COMBO_STAB_PITCH_MIN := 0.65
const COMBO_STAB_PITCH_MAX := 1.35
const COMBO_STAB_MIN_DB := -14.0
const COMBO_STAB_MAX_DB := 1.0

const STREAM_GAIN_DB := {
	&"draw": 0.0,
	&"stab": -1.0,
	&"slice": 1.0,
	&"entranto": -1.5,
	&"liquidpour": 2.0,
	&"shakerrattle": 0.5,
	&"mugpickup": 1.5,
	&"slime": 0.0,
	&"light_switch": -1.0,
	&"coin_small": 4.0,
	&"coin_medium": 1.5,
}

@export var knifedraw_stream: AudioStream
@export var knifestab_stream: AudioStream
@export var knifeslice_stream: AudioStream
@export var entranto_stream: AudioStream
@export var liquidpour_stream: AudioStream
@export var shakerrattle_stream: AudioStream
@export var mugpickup_stream: AudioStream
@export var slime_stream: AudioStream
@export var light_switch_stream: AudioStream
@export var coin_small_stream: AudioStream
@export var coin_medium_stream: AudioStream
@export var pluck_stream: AudioStream
@export var orchestral_stab_stream: AudioStream
@export var bus_name: StringName = &"SFX"

var _players: Dictionary = {}
var _combo_indicator_step: int = 0
var _pan_buses_ready: bool = false

static func _resolve_stream(current: AudioStream, primary_path: String, fallback_path: String) -> AudioStream:
	if current != null:
		return current
	if ResourceLoader.exists(primary_path):
		return load(primary_path) as AudioStream
	if ResourceLoader.exists(fallback_path):
		return load(fallback_path) as AudioStream
	return null

static func _resolve_stream_candidates(current: AudioStream, paths: Array[String]) -> AudioStream:
	if current != null:
		return current
	for path in paths:
		if ResourceLoader.exists(path):
			var loaded := load(path) as AudioStream
			if loaded != null:
				return loaded
	return null

static func _create_fallback_pluck_stream() -> AudioStreamWAV:
	const SAMPLE_RATE := 44100
	const DURATION := 0.45
	const FREQ := 440.0
	var total_samples := int(SAMPLE_RATE * DURATION)
	var delay_len := maxi(8, roundi(float(SAMPLE_RATE) / FREQ))
	var ring := PackedFloat32Array()
	ring.resize(delay_len)
	var rng := RandomNumberGenerator.new()
	rng.seed = 840529
	for i in delay_len:
		var phase := float(i) / float(delay_len)
		var body := sin(phase * TAU) * 0.55 + sin(phase * TAU * 2.0) * 0.25
		ring[i] = clampf(body + rng.randf_range(-0.65, 0.65), -1.0, 1.0)

	var samples := PackedFloat32Array()
	samples.resize(total_samples)
	var max_amp := 0.001
	var idx := 0
	for n in total_samples:
		var prev_idx := (idx - 1 + delay_len) % delay_len
		var cur := ring[idx]
		samples[n] = cur
		max_amp = maxf(max_amp, absf(cur))
		ring[idx] = 0.994 * (0.52 * cur + 0.48 * ring[prev_idx])
		idx = (idx + 1) % delay_len

	var fade_in := mini(66, total_samples)
	var fade_out := mini(2205, total_samples)
	var norm_scale := 0.92 / max_amp
	var pcm := PackedByteArray()
	pcm.resize(total_samples * 2)
	for n in total_samples:
		var env := 1.0
		if n < fade_in:
			env *= float(n) / float(fade_in)
		if n >= total_samples - fade_out:
			env *= float(total_samples - 1 - n) / float(fade_out)
		var val := clampi(roundi(samples[n] * norm_scale * env * 32767.0), -32767, 32767)
		pcm.encode_s16(n * 2, val)

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = pcm
	return wav

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	UI_AUDIO_SCRIPT.ensure_audio_setup()
	_ensure_pan_buses()

	knifedraw_stream = _resolve_stream(knifedraw_stream, "res://Audio/SFX/Knifesheaf.wav", "res://Assets/Audio/SFX/Knifesheaf.wav")
	knifestab_stream = _resolve_stream(knifestab_stream, "res://Audio/SFX/KnifeStab.wav", "res://Assets/Audio/SFX/KnifeStab.wav")
	knifeslice_stream = _resolve_stream(knifeslice_stream, "res://Audio/SFX/344665__daymonjlong__knife-slide.mp3", "res://Assets/Audio/SFX/344665__daymonjlong__knife-slide.mp3")
	entranto_stream = _resolve_stream(entranto_stream, "res://Audio/SFX/842380__mihacappy__entrance_open1.wav", "res://Assets/Audio/SFX/842380__mihacappy__entrance_open1.wav")
	liquidpour_stream = _resolve_stream(liquidpour_stream, "res://Audio/SFX/liquidpour.wav", "res://Assets/Audio/SFX/liquidpour.wav")
	shakerrattle_stream = _resolve_stream(shakerrattle_stream, "res://Audio/SFX/Shaker1.mp3", "res://Assets/Audio/SFX/Shaker1.mp3")
	mugpickup_stream = _resolve_stream(mugpickup_stream, "res://Audio/SFX/Pickupglass.wav", "res://Assets/Audio/SFX/Pickupglass.wav")
	slime_stream = _resolve_stream(slime_stream, "res://Audio/SFX/Slime.wav", "res://Assets/Audio/SFX/Slime.wav")
	light_switch_stream = _resolve_stream(light_switch_stream, "res://Audio/SFX/338083__ericssoundschmiede__spotlight_reverb.wav", "res://Assets/Audio/SFX/338083__ericssoundschmiede__spotlight_reverb.wav")
	coin_small_stream = _resolve_stream(coin_small_stream, "res://Audio/SFX/699534__coin_small.wav", "res://Assets/Audio/SFX/699534__coin_small.wav")
	coin_medium_stream = _resolve_stream(coin_medium_stream, "res://Audio/SFX/213988__coin_medium.wav", "res://Assets/Audio/SFX/213988__coin_medium.wav")
	pluck_stream = _resolve_stream_candidates(pluck_stream, [
		"res://Audio/SFX/840529__pluck.wav",
		"res://Audio/SFX/840529__pluck.ogg",
		"res://Audio/SFX/840529__pluck.mp3",
		"res://Audio/SFX/840529__pluck.flac",
		"res://Assets/Audio/SFX/840529__pluck.wav",
		"res://Assets/Audio/SFX/840529__pluck.ogg",
		"res://Assets/Audio/SFX/840529__pluck.mp3",
		"res://Assets/Audio/SFX/840529__pluck.flac",
	])
	if pluck_stream == null:
		push_warning("SFXAudio: Godot 4 cannot import 840529__pluck.flac; using synthesized pluck fallback. Convert to .wav/.ogg/.mp3 to use the file.")
		pluck_stream = _create_fallback_pluck_stream()
	orchestral_stab_stream = _resolve_stream(orchestral_stab_stream, "res://Audio/SFX/165599__orchestral-stab.mp3", "res://Assets/Audio/SFX/165599__orchestral-stab.mp3")

	var streams := {
		&"draw": knifedraw_stream,
		&"stab": knifestab_stream,
		&"slice": knifeslice_stream,
		&"entranto": entranto_stream,
		&"liquidpour": liquidpour_stream,
		&"shakerrattle": shakerrattle_stream,
		&"mugpickup": mugpickup_stream,
		&"slime": slime_stream,
		&"light_switch": light_switch_stream,
	}
	for key in streams:
		var p: AudioStreamPlayer = UI_AUDIO_SCRIPT.create_bus_player(self, streams[key], bus_name, &"SFXAudio")
		p.volume_db = float(STREAM_GAIN_DB.get(key, 0.0))
		_players[key] = p

func _ensure_pan_buses() -> void:
	if _pan_buses_ready:
		return
	_pan_buses_ready = true
	UI_AUDIO_SCRIPT.ensure_pan_buses(bus_name, "SFX_Pan", PAN_STEPS)

func _resolve_spatial(emitter: Variant, max_2d_pan: float = SFX_MAX_2D_PAN) -> Dictionary:
	_ensure_pan_buses()
	var vp := get_viewport() if is_inside_tree() else null
	return UI_AUDIO_SCRIPT.compute_emitter_spatial(emitter, vp, max_2d_pan, SFX_MAX_3D_PAN, true)

func _get_bus_for_pan(pan: float) -> StringName:
	return UI_AUDIO_SCRIPT.get_panned_bus_name(bus_name, "SFX_Pan", pan, PAN_STEPS)

func _play_key(key: StringName, emitter: Variant = null, pitch_jitter: float = 0.0, use_one_shot: bool = false) -> void:
	var base_db := float(STREAM_GAIN_DB.get(key, 0.0))
	var spatial := _resolve_spatial(emitter)
	var pan := float(spatial["pan"])
	var dist_db := float(spatial["dist_db"])
	var pitch := 1.0 + (randf_range(-pitch_jitter, pitch_jitter) if pitch_jitter > 0.0 else 0.0)
	var player := _players.get(key) as AudioStreamPlayer
	if use_one_shot:
		var stream: AudioStream = player.stream if is_instance_valid(player) else null
		if stream != null:
			_play_one_shot(stream, base_db + dist_db, pitch, pan)
			return
	if is_instance_valid(player):
		var target_bus := _get_bus_for_pan(pan)
		player.bus = target_bus if AudioServer.get_bus_index(target_bus) != -1 else &"Master"
		player.volume_db = base_db + dist_db
		player.pitch_scale = maxf(0.05, pitch)
		UI_AUDIO_SCRIPT.play_player(player)

func _play_one_shot(stream: AudioStream, volume_db: float = 0.0, pitch_scale: float = 1.0, emitter: Variant = null, max_2d_pan: float = SFX_MAX_2D_PAN) -> void:
	if not is_instance_valid(stream) or not is_inside_tree():
		return
	var spatial := _resolve_spatial(emitter, max_2d_pan)
	var target_bus := _get_bus_for_pan(float(spatial["pan"]))
	var player: AudioStreamPlayer = UI_AUDIO_SCRIPT.create_bus_player(self, stream, target_bus, &"SFXAudio")
	player.volume_db = volume_db + float(spatial["dist_db"])
	player.pitch_scale = maxf(0.05, pitch_scale)
	player.finished.connect(player.queue_free)
	player.play()

func play_coin_gain(amount: float, emitter: Variant = null) -> void:
	var abs_amount := absf(amount)
	if abs_amount <= 0.005:
		return
	var is_loss := amount < 0.0
	if abs_amount < COIN_MEDIUM_THRESHOLD:
		var small_db := float(STREAM_GAIN_DB.get(&"coin_small", 4.0))
		var small_pitch := randf_range(0.88, 0.94) if is_loss else randf_range(0.98, 1.05)
		_play_one_shot(coin_small_stream, small_db, small_pitch, emitter, SFX_MAX_HUD_PAN)
		return

	var layers := 1
	if abs_amount >= 400.0:
		layers = 5
	elif abs_amount >= 200.0:
		layers = 4
	elif abs_amount >= 100.0:
		layers = 3
	elif abs_amount >= 50.0:
		layers = 2
	layers = clampi(layers, 1, COIN_MAX_LAYERS)

	var base_med_db := float(STREAM_GAIN_DB.get(&"coin_medium", 1.5))
	var layer_db := base_med_db - float(layers - 1) * 0.8
	_play_layered_coin_medium(layers, layer_db, is_loss, emitter)

func _play_layered_coin_medium(layers: int, volume_db: float, is_loss: bool = false, emitter: Variant = null) -> void:
	for i in layers:
		if not is_inside_tree():
			return
		var base_pitch := 0.90 if is_loss else 1.0
		var step_pitch := (-0.025 if is_loss else 0.035) * float(i)
		var pitch := base_pitch + step_pitch + randf_range(-0.01, 0.01)
		_play_one_shot(coin_medium_stream, volume_db, pitch, emitter, SFX_MAX_HUD_PAN)
		if i < layers - 1:
			await get_tree().create_timer(COIN_STAGGER_SECONDS, true).timeout

func play_combo_indicator(emitter: Variant = null) -> void:
	_combo_indicator_step += 1
	var log_x := log(float(_combo_indicator_step))
	var curve := log_x / (log_x + COMBO_LOG_HALF_POINT)

	var pitch := lerpf(COMBO_PITCH_MIN, COMBO_PITCH_MAX, curve)
	var pluck_db := lerpf(COMBO_PLUCK_MIN_DB, COMBO_PLUCK_MAX_DB, curve)
	_play_one_shot(pluck_stream, pluck_db, pitch, emitter, SFX_MAX_HUD_PAN)

	if _combo_indicator_step >= COMBO_ORCHESTRA_START_STEP:
		var orch_step := _combo_indicator_step - COMBO_ORCHESTRA_START_STEP + 1
		var orch_log := log(float(orch_step))
		var orch_curve := orch_log / (orch_log + COMBO_ORCHESTRA_LOG_HALF_POINT)
		var stab_pitch := lerpf(COMBO_STAB_PITCH_MIN, COMBO_STAB_PITCH_MAX, orch_curve)
		var stab_db := lerpf(COMBO_STAB_MIN_DB, COMBO_STAB_MAX_DB, orch_curve)
		_play_one_shot(orchestral_stab_stream, stab_db, stab_pitch, emitter, SFX_MAX_HUD_PAN)

func reset_combo_sound() -> void:
	_combo_indicator_step = 0

func play_draw(emitter: Variant = null) -> void:
	_play_key(&"draw", emitter, 0.03, false)

func play_stab(emitter: Variant = null) -> void:
	_play_key(&"stab", emitter, 0.04, true)

func play_slice(emitter: Variant = null) -> void:
	_play_key(&"slice", emitter, 0.04, true)

func play_entranto(emitter: Variant = null) -> void:
	_play_key(&"entranto", emitter, 0.02, true)

func play_liquidpour(emitter: Variant = null) -> void:
	_play_key(&"liquidpour", emitter, 0.04, false)

func play_shakerrattle(emitter: Variant = null) -> void:
	_play_key(&"shakerrattle", emitter, 0.04, false)

func play_mugpickup(emitter: Variant = null) -> void:
	_play_key(&"mugpickup", emitter, 0.04, true)

func play_slime(emitter: Variant = null) -> void:
	_play_key(&"slime", emitter, 0.05, true)

func play_light_switch(emitter: Variant = null) -> void:
	_play_key(&"light_switch", emitter, 0.02, true)