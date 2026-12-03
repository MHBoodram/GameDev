# Scene root
# Initialize gamestate
extends Node3D

const OPENING_FF_SCOPE := "opening_cutscene"

@onready var player: Node3D = $Player
@onready var world_environment: WorldEnvironment = $WorldEnvironment
@onready var sun: DirectionalLight3D = $WorldEnvironment/Sun
@onready var night_timer: Timer = $Night_Time
@onready var counter: Node3D = $Coutner
@onready var animation_player: AnimationPlayer = $AnimationPlayer
@onready var debug_menu: CanvasLayer = get_node_or_null("DebugMenu")
@onready var shark_spotlight: SpotLight3D = get_node_or_null("SharkSpotLight")
@onready var summary_viewport: Sprite3D = get_node_or_null("SummaryMenuMarker/SummaryViewport")

# Prepares night stats, registers bar subsystems, plays opening fade, and starts the night
func _ready() -> void:
	if is_instance_valid(debug_menu):
		debug_menu.queue_free()
		debug_menu = null
	if is_instance_valid(summary_viewport):
		summary_viewport.visible = false
	if is_instance_valid(shark_spotlight):
		shark_spotlight.light_energy = 0.0
		shark_spotlight.visible = false

	GameState.prepare_night_start()
	GameState.register_subsystems(self, player, night_timer, world_environment, sun, counter)
	GameState.save_night_start_snapshot()

	FastForward.begin_scope(OPENING_FF_SCOPE, {
		"duration": 0.25,
		"priority": 30,
	})
	animation_player.play("opening")
	FastForward.track_animation(animation_player, OPENING_FF_SCOPE)
	await animation_player.animation_finished
	FastForward.end_scope(OPENING_FF_SCOPE)

	GameState.start_night()

func _exit_tree() -> void:
	FastForward.end_scope(OPENING_FF_SCOPE)

func toggle_debug_menu() -> void:
	GameState.toggle_debug_menu()
