extends Button
var cutted : bool = false
var approach_duration: float = 2.0
var timing_tolerance: float = 2.5

func setup(p_approach_duration: float, p_timing_tolerance: float, p_cell_scale: float = 2.0) -> void:
	approach_duration = maxf(0.2, p_approach_duration)
	timing_tolerance = maxf(0.1, p_timing_tolerance)
	scale = Vector2(p_cell_scale, p_cell_scale)

func _ready() -> void:
	var parent = get_parent()
	$Button.scale = Vector2(4,4)
	var tween = get_tree().create_tween()
	tween.tween_property($Button,"scale",Vector2(0.5,0.5),approach_duration)
	await tween.finished
	if(!cutted):
		parent._return_nothing()
		parent._check_all_finished()
		queue_free()

func _on_pressed() -> void:
	cutted = true
	disabled =true
	GameState.player.camera_rig.add_shake(0.3)
	var parent = get_parent()
	#print($Button.scale.x)
	#$AnimatedSprite2D.play("Cut")
	var penalty_mult: float = 5.0 / maxf(timing_tolerance, 0.05)
	var blood_donation = maxf(0, 5 - abs($Button.scale.x - 0.8) * penalty_mult) #Screw the players
	parent._check_all_finished()
	parent._return_blood(blood_donation,global_position)
	#await $AnimatedSprite2D.animation_finished
	queue_free()
