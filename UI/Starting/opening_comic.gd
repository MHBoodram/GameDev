extends Control
var dialogue_resource: DialogueResource = load("res://UI/Starting/Opening.dialogue")
var speaking_title: String = "start"
@onready var custom_balloon = load("res://addons/dialogue_manager/example_balloon/main_balloon.tscn")
var frame: int = 1
var scene: int = 1
const GAME_SCENE := "res://Main3D.tscn"
var skipped: bool = false

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ENTER and not skipped:
		skipped = true
		print("true")
		_into_game()
		get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	$CanvasLayer/Hand.global_position = get_viewport().get_mouse_position()

func _update_hand(change: String) -> void:
	ToolController.apply_hand_animation($CanvasLayer/Hand, change)

func _ready() -> void:
	DialogueManager.show_dialogue_balloon_scene(custom_balloon, dialogue_resource, speaking_title, [self])
	var tween = get_tree().create_tween()
	tween.tween_property($CanvasLayer/ColorRect,"modulate:a",0,1)

func _change_frame() -> void:
	frame += 1
	var string_frame = "res://Assets/CGS/StoryBoard"+ str(scene) +"_"+ str(frame)+".png"
	$TextureRect.texture = load(string_frame)

func _change_scene() -> void:
	frame = 1
	scene += 1
	var string_frame = "res://Assets/CGS/StoryBoard"+ str(scene) +"_"+ str(frame)+".png"
	$TextureRect.texture = load(string_frame)
	DialogueManager.show_dialogue_balloon_scene(custom_balloon, dialogue_resource, speaking_title, [self])

func _alley_animation() -> void:
	for i in 5:
		_change_frame()
		await get_tree().create_timer(0.5).timeout
	var tween = get_tree().create_tween()
	tween.tween_property($CanvasLayer/ColorRect,"modulate:a",1,1)

func _open_light() -> void:
	var tween = get_tree().create_tween()
	tween.tween_property($CanvasLayer/ColorRect,"modulate:a",0,1)

func _into_game() -> void:
	skipped = true
	MusicPlayer.play_game()
	GameState.reset_game()
	Transition._changing_scene(GAME_SCENE, Transition.TransitionType.CROSSFADE, Transition.TransitionType.CROSSFADE, 0.0, 1.0)
