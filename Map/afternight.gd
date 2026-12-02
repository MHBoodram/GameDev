extends Node3D

const BarSettingScript := preload("res://Map/bar_setting.gd")

var _banner_state: Array = []
var _lights_open: bool = false

func _ready() -> void:
	if not Engine.is_editor_hint():
		WorkingAreaService.setup_drag_collisions(self)
		(func():
			if is_instance_valid(self):
				WorkingAreaService.setup_working_area_walls(self)
		).call_deferred()
		_banner_state = BarSettingScript.collect_banner_nodes(self)
		BarSettingScript.set_banner_lights_energy(_banner_state, 0.0)
		BarSettingScript.sync_banner_nodes(_banner_state, _lights_open, self, 0.0)

func _process(_delta: float) -> void:
	if Engine.is_editor_hint():
		return
	BarSettingScript.sync_banner_nodes(_banner_state, _lights_open, self, 0.35)

func _get_scene_node(node_name: String) -> Node:
	var direct := get_node_or_null(node_name)
	if is_instance_valid(direct):
		return direct
	return find_child(node_name, true, false)

func _tween_light_energy(node_name: String, tween: Tween, target_energy: float, duration: float = 0.5) -> bool:
	var light := _get_scene_node(node_name)
	if is_instance_valid(light):
		tween.tween_property(light, "light_energy", target_energy, duration)
		return true
	return false

func _open_light() -> void:
	BarSettingScript.sync_banner_nodes(_banner_state, false, self, 0.0)
	_lights_open = true
	var tween = get_tree().create_tween().set_parallel(true)
	var has_tweener := false
	for light_name in ["Point_001", "Point_003", "Point_004", "Point_005"]:
		if _tween_light_energy(light_name, tween, 0.087, 0.5):
			has_tweener = true
	if BarSettingScript.append_banner_light_tweens(_banner_state, tween, true):
		has_tweener = true
	if has_tweener:
		if FastForward.has_scope("afternight_shop"):
			FastForward.track_tween(tween, 0.5, "afternight_shop")
		await tween.finished
	else:
		tween.kill()
	#$Spot_003.light_energy = 

func _close_light() -> void:
	_lights_open = false
	BarSettingScript.sync_banner_nodes(_banner_state, false, self, 0.0)
	var tween = get_tree().create_tween().set_parallel(true)
	var has_tweener := false
	for light_name in ["Spot", "shelf_spot", "shelf_spot2", "Spot_001", "Spot_003", "Point_001", "Point_003", "Point_004", "Point_005"]:
		if _tween_light_energy(light_name, tween, 0.0, 0.5):
			has_tweener = true
	if BarSettingScript.append_banner_light_tweens(_banner_state, tween, false):
		has_tweener = true
	if has_tweener:
		if FastForward.has_scope("afternight_shop"):
			FastForward.track_tween(tween, 0.5, "afternight_shop")
		await tween.finished
	else:
		tween.kill()

func _setup_shop_scene() -> void:

	$Shop.play("default")
	if FastForward.has_scope("afternight_shop"):
		FastForward.track_animation($Shop, "afternight_shop")
	await $Shop.animation_finished
	var tween = get_tree().create_tween().set_parallel(true)

	var has_tweener := false
	var spot_003 := _get_scene_node("Spot_003") as Light3D
	
	if is_instance_valid(spot_003):
		spot_003.light_color = Color(1.0, 1.0, 1.0, 1.0)
		tween.tween_property(spot_003,"light_energy",4,0.5)
		has_tweener = true
	if _tween_light_energy("shelf_spot", tween, 4, 0.5):
		has_tweener = true
	if _tween_light_energy("shelf_spot2", tween, 4, 0.5):
		has_tweener = true
	if _tween_light_energy("Spot", tween, 4, 0.5):
		has_tweener = true
	if has_tweener:
		if FastForward.has_scope("afternight_shop"):
			FastForward.track_tween(tween, 0.5, "afternight_shop")
	else:
		tween.kill()
	var spot := _get_scene_node("Spot") as Node3D
	if is_instance_valid(spot):
		spot.show()
	var spot_002 := _get_scene_node("Spot_002") as Node3D
	if is_instance_valid(spot_002):
		spot_002.show()

	

func _get_marker(id: int) -> Marker3D:
	var string_node = str("Marker",id)
	var marker3d_node = get_node_or_null(string_node) as Marker3D
	return marker3d_node
