# All audio sound effects
extends Node

const UI_AUDIO_SCRIPT := preload("res://UI/Audio/UIAudio.gd")

const COIN_MEDIUM_THRESHOLD := 20.0
const COIN_MAX_LAYERS := 5
const COIN_STAGGER_SECONDS := 0.07

const COMBO_LOG_HALF_POINT := 2.2
const COMBO_PITCH_MIN := 1.0
const COMBO_PITCH_MAX := 1.95
const COMBO_PLUCK_MIN_DB := -10.0
const COMBO_PLUCK_MAX_DB := 1.5
const COMBO_STAB_MIN_DB := -32.0
const COMBO_STAB_MAX_DB := -10.0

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

static func _resolve_stream(current: AudioStream, primary_path: String, fallback_path: String) -> AudioStream:
	if current != null:
		return current
	if ResourceLoader.exists(primary_path):
		return load(primary_path) as AudioStream
	if ResourceLoader.exists(fallback_path):
		return load(fallback_path) as AudioStream
	return null

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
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
	pluck_stream = _resolve_stream(pluck_stream, "res://Audio/SFX/840529__pluck.flac", "res://Assets/Audio/SFX/840529__pluck.flac")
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
		_players[key] = UI_AUDIO_SCRIPT.create_bus_player(self, streams[key], bus_name, &"SFXAudio")

func _play_key(key: StringName) -> void:
	UI_AUDIO_SCRIPT.play_player(_players.get(key) as AudioStreamPlayer)

func _play_one_shot(stream: AudioStream, volume_db: float = 0.0, pitch_scale: float = 1.0) -> void:
	if not is_instance_valid(stream) or not is_inside_tree():
		return
	var player: AudioStreamPlayer = UI_AUDIO_SCRIPT.create_bus_player(self, stream, bus_name, &"SFXAudio")
	player.volume_db = volume_db
	player.pitch_scale = maxf(0.05, pitch_scale)
	player.finished.connect(player.queue_free)
	player.play()

func play_coin_gain(amount: float) -> void:
	if amount <= 0.005:
		return
	if amount < COIN_MEDIUM_THRESHOLD:
		_play_one_shot(coin_small_stream, 0.0, randf_range(0.97, 1.04))
		return

	var layers := 1
	if amount >= 400.0:
		layers = 5
	elif amount >= 200.0:
		layers = 4
	elif amount >= 100.0:
		layers = 3
	elif amount >= 50.0:
		layers = 2
	layers = clampi(layers, 1, COIN_MAX_LAYERS)

	var layer_db := -float(layers - 1) * 1.5
	_play_layered_coin_medium(layers, layer_db)

func _play_layered_coin_medium(layers: int, volume_db: float) -> void:
	for i in layers:
		if not is_inside_tree():
			return
		var pitch := 1.0 + float(i) * 0.035 + randf_range(-0.01, 0.01)
		_play_one_shot(coin_medium_stream, volume_db, pitch)
		if i < layers - 1:
			await get_tree().create_timer(COIN_STAGGER_SECONDS, true).timeout

func play_combo_indicator() -> void:
	_combo_indicator_step += 1
	var log_x := log(float(_combo_indicator_step))
	var curve := log_x / (log_x + COMBO_LOG_HALF_POINT)

	var pitch := lerpf(COMBO_PITCH_MIN, COMBO_PITCH_MAX, curve)
	var pluck_db := lerpf(COMBO_PLUCK_MIN_DB, COMBO_PLUCK_MAX_DB, curve)
	_play_one_shot(pluck_stream, pluck_db, pitch)

	if _combo_indicator_step >= 2:
		var stab_db := lerpf(COMBO_STAB_MIN_DB, COMBO_STAB_MAX_DB, curve)
		_play_one_shot(orchestral_stab_stream, stab_db, pitch)

func reset_combo_sound() -> void:
	_combo_indicator_step = 0

func play_draw() -> void:
	_play_key(&"draw")

func play_stab() -> void:
	_play_key(&"stab")

func play_slice() -> void:
	_play_key(&"slice")

func play_entranto() -> void:
	_play_key(&"entranto")

func play_liquidpour() -> void:
	_play_key(&"liquidpour")

func play_shakerrattle() -> void:
	_play_key(&"shakerrattle")

func play_mugpickup() -> void:
	_play_key(&"mugpickup")

func play_slime() -> void:
	_play_key(&"slime")

func play_light_switch() -> void:
	_play_key(&"light_switch")