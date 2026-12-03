extends AudioStreamPlayer
# Autoload "MusicPlayer" (MusicPlayer.tscn) Keeps playing across scene changes

const UI_AUDIO_SCRIPT := preload("res://UI/Audio/UIAudio.gd")

const MENU_MUSIC = preload("res://Audio/Music/Piano Solo 1.ogg")
const GAME_MUSIC = preload("res://Audio/Music/Piano Saxophone.ogg")
const AFTER_NIGHT_MUSIC = preload("res://Audio/Music/ShopTheme.ogg")

const SILENT_DB := -60.0 # volume_db at the bottom of the fade (low taper fade is still massive 0.0 )
const FADE_OUT := 0.5 # seconds to fade out the old song
const FADE_IN := 1.15 # secongs to fade in new song

const TRACK_GAIN_DB := {
	"menu": -1.5,
	"game": -2.0,
	"afternight": -1.5,
}

var _target: AudioStream # track we're going into/out of
var _tween: Tween

func _ready() -> void:
	UI_AUDIO_SCRIPT.ensure_audio_setup()
	if AudioServer.get_bus_index(&"Music") != -1:
		bus = &"Music"

func play_menu() -> void:
	_play(MENU_MUSIC, float(TRACK_GAIN_DB["menu"]))

func play_game() -> void:
	_play(GAME_MUSIC, float(TRACK_GAIN_DB["game"]))

func play_afternight() -> void:
	_play(AFTER_NIGHT_MUSIC, float(TRACK_GAIN_DB["afternight"]))

func _play(track: AudioStream, target_db: float = -1.5) -> void:
	if track == _target:
		return # alr playing into the right song
	_target = track

	if _tween:
		_tween.kill() #cancel song transition
	_tween = create_tween()

	if playing:
		_tween.tween_property(self, "volume_db", SILENT_DB, FADE_OUT)
	var start_track := func() -> void:
		stream = track
		volume_db = SILENT_DB
		play()
	_tween.tween_callback(start_track)
	_tween.tween_property(self, "volume_db", target_db, FADE_IN)