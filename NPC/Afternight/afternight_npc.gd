extends Sprite3D
var emo : String = "netural"
var can_talk : bool = true:
	set(value):
		can_talk = value
		_sync_interactable()
var speaking_title = "afternight_1"
var dialogue_resource: DialogueResource
var _last_dialogue_end_ms: int = -1000
@onready var custom_balloon = load("res://addons/dialogue_manager/example_balloon/main_balloon.tscn")
@export var npc_resource: NPC

func _ready() -> void:
	if npc_resource:
		texture = npc_resource.sprite_sheet
		hframes = npc_resource.hframe
		dialogue_resource = npc_resource.dialogue_resource
	if not DialogueManager.dialogue_ended.is_connected(_on_dialogue_ended):
		DialogueManager.dialogue_ended.connect(_on_dialogue_ended)
	_sync_interactable()
	_base_position = position
	_base_scale = scale
	if random_start_delay:
		await get_tree().create_timer(randf_range(0.0, bounce_duration)).timeout
		if not is_inside_tree():
			return
	start_idle()

func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED:
		_sync_interactable()

func _sync_interactable() -> void:
	var col := get_node_or_null("Area3D/CollisionShape3D") as CollisionShape3D
	if col:
		col.disabled = not (can_talk and visible)

func _on_dialogue_ended(_resource: DialogueResource) -> void:
	_last_dialogue_end_ms = Time.get_ticks_msec()

func _is_dialogue_busy() -> bool:
	if GameState.is_dialogue_open:
		return true
	var tree := get_tree()
	if tree and tree.root:
		for balloon_name in ["Main_Ballon", "ExampleBalloon"]:
			var balloon := tree.root.find_child(balloon_name, true, false)
			if is_instance_valid(balloon) and not balloon.is_queued_for_deletion():
				return true
	return false

func _money_checking():
	print("Money: ",PlayerStats.money)
	print(PlayerStats.money>0)
	#if(PlayerStats.money > 0):

func _play_animation_knocking():
	$AnimationPlayer.play("knocking")
	
@export var bounce_height := 0.03      # world units
@export var bounce_duration := 1     # seconds for one full up-and-down
@export var squash_amount := 0.02      # 0 = no squash/stretch
@export var random_start_delay := true # desyncs multiple sprites

var _base_position: Vector3
var _base_scale: Vector3
var _idle_tween: Tween

func get_sprite_bottom_offset_y() -> float:
	if texture == null:
		return 0.0
	var dims: Rect2 = get_item_rect()
	if dims.size.y <= 0.0 or pixel_size <= 0.000001:
		return 0.0
	var v_cnt := maxi(1, vframes)
	var frame_h: int = maxi(1, roundi(dims.size.y))
	var min_y_in_frame: int = 0
	var max_y_in_frame: int = frame_h - 1

	var img: Image = texture.get_image()
	if img != null and not img.is_empty():
		if img.is_compressed():
			img = img.duplicate() as Image
			img.decompress()
		var img_w := img.get_width()
		var img_h := img.get_height()
		var rx0 := clampi(int(region_rect.position.x), 0, img_w) if region_enabled else 0
		var ry0 := clampi(int(region_rect.position.y), 0, img_h) if region_enabled else 0
		var rx1 := clampi(int(region_rect.end.x), rx0, img_w) if region_enabled else img_w
		var ry1 := clampi(int(region_rect.end.y), ry0, img_h) if region_enabled else img_h
		frame_h = maxi(1, (ry1 - ry0) / v_cnt)
		min_y_in_frame = frame_h
		max_y_in_frame = -1
		for y in range(ry0, ry1):
			var y_in_f := (y - ry0) % frame_h
			for x in range(rx0, rx1):
				if img.get_pixel(x, y).a > 0.05:
					if y_in_f < min_y_in_frame:
						min_y_in_frame = y_in_f
					if y_in_f > max_y_in_frame:
						max_y_in_frame = y_in_f
					break
		if max_y_in_frame < min_y_in_frame:
			min_y_in_frame = 0
			max_y_in_frame = frame_h - 1

	var sy: float = dims.size.y / float(maxi(1, frame_h))
	var pad_bottom_px: float = float(min_y_in_frame) if flip_v else float(maxi(0, frame_h - 1 - max_y_in_frame))
	var bottom_local_y: float = (dims.position.y + pad_bottom_px * sy) * pixel_size
	var ref_scale_y: float = absf(_base_scale.y) if _base_scale != Vector3.ZERO else absf(scale.y)
	return -bottom_local_y * ref_scale_y

func set_spawn_position(world_pos: Vector3, align_bottom: bool = false) -> void:
	stop_idle()
	var target_pos := world_pos
	if align_bottom:
		target_pos.y += get_sprite_bottom_offset_y()
	global_position = target_pos
	_base_position = position
	if is_inside_tree():
		start_idle()

func start_idle() -> void:
	stop_idle()
	var half := bounce_duration / 2.0

	_idle_tween = create_tween().set_loops()

	# Up (stretch tall)
	_idle_tween.tween_property(self, "position:y", _base_position.y + bounce_height, half) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_idle_tween.parallel().tween_property(self, "scale",
		_base_scale * Vector3(1.0 - squash_amount, 1.0 + squash_amount, 1.0), half) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

	# Down (squash flat)
	_idle_tween.tween_property(self, "position:y", _base_position.y, half) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_idle_tween.parallel().tween_property(self, "scale",
		_base_scale * Vector3(1.0 + squash_amount, 1.0 - squash_amount, 1.0), half) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)

func stop_idle() -> void:
	if _idle_tween and _idle_tween.is_valid():
		_idle_tween.kill()
	position = _base_position
	scale = _base_scale

func _on_interaction_input_event(camera_node: Node, event: InputEvent, _pos: Vector3, _norm: Vector3, _shape: int) -> void:
	if not is_visible_in_tree() or not can_talk or speaking_title == "" or speaking_title == null:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if abs(camera_node.global_position.x - global_position.x) < 2:
			talk()

func talk() -> void:
	if _is_dialogue_busy():
		return
	if not is_visible_in_tree() or not can_talk or speaking_title == "" or speaking_title == null:
		return
	if Time.get_ticks_msec() - _last_dialogue_end_ms < 200:
		return
	if GameState.main_node and "_is_advancing_shop" in GameState.main_node and GameState.main_node._is_advancing_shop:
		return
	if GameState.main_node and "upgrade_time" in GameState.main_node and GameState.main_node.upgrade_time and GameState.main_node.has_method("_get_shop_options_title"):
		speaking_title = GameState.main_node._get_shop_options_title()
	if dialogue_resource and dialogue_resource.get_titles().has(speaking_title):
		GameState.character_talking = self
		GameState.is_dialogue_open = true
		var balloon = DialogueManager.show_dialogue_balloon_scene(custom_balloon, dialogue_resource, speaking_title, [self])
		if balloon == null:
			GameState.is_dialogue_open = false

func force_dialogue(speaking: String) -> void:
	if not is_inside_tree() or not dialogue_resource:
		return
	if not dialogue_resource.get_titles().has(speaking):
		return
	while is_inside_tree() and _is_dialogue_busy():
		await get_tree().process_frame
	if not is_inside_tree():
		return
	GameState.character_talking = self
	GameState.is_dialogue_open = true
	var balloon = DialogueManager.show_dialogue_balloon_scene(custom_balloon, dialogue_resource, speaking, [self])
	if balloon == null:
		GameState.is_dialogue_open = false

func _talking(open_mouth: bool = false) -> void:
	var frame_check := 0
	match emo:
		"netural": frame_check = 0
		"happy": frame_check = 2
		"mad": frame_check = 4
		_: frame_check = 0
	if open_mouth:
		frame_check += 1
	var total_frames := hframes * vframes
	if frame_check < total_frames:
		frame = frame_check

func _reset_night() -> void:
	if is_instance_valid(GameState.main_node) and GameState.main_node.has_method("_reset_night"):
		GameState.main_node._reset_night()