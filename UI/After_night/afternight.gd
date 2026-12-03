# Controls the post shift shopkeeper scene flow and upgrades
# Dialogue calls _go_next and _finished_night to step through shop phases
extends Node3D

enum ShopPhase {
	NONE,
	INTRO,
	TRANSITIONING,
	CHOOSING,
	UPGRADES,
	FINISHING
}

const BarSettingScript := preload("res://Map/bar_setting.gd")

const BASE_SHOP_SLOTS := 4
const SLOTS_PER_UPGRADE := 2
const MAX_SHOP_SLOTS := 8
const REROLL_UPGRADE_ID := "Reroll"
const REROLL_MARKER_ID := 3
const SHOP_FF_SCOPE := "afternight_shop"
const LEGACY_SHOP_LIGHT_NAMES := ["spot", "spot_002", "spot_003", "shelf_spot", "shelf_spot2"]
const SPOTLIGHT_3D_ENERGY := 3.0
const LIGHT_SWITCH_TWEEN_DURATION := 0.08
const DRAMATIC_DARKNESS_DELAY := 0.45
const EXIT_LIGHTS_GAP_DELAY := 0.35
const EXIT_DARKNESS_DELAY := 0.25

@export var shop_fast_forward_duration: float = FastForward.DEFAULT_DURATION

@onready var choices = preload("res://UI/After_night/ChoiceButton.tscn")

@onready var player: Node3D = $Player
@onready var world_environment: WorldEnvironment = $WorldEnvironment
@onready var sun: DirectionalLight3D = $WorldEnvironment/Sun
@onready var night_timer: Timer = $Night_Time
@onready var counter: Node3D = get_node_or_null("Coutner")
@onready var shopkeeper = $ShopKeeper
@onready var spotlight_3d: SpotLight3D = get_node_or_null("SpotLight3D") as SpotLight3D
var shop_phase : ShopPhase = ShopPhase.NONE # tracks current shop step to prevent double transitions
var ingredient_picked : bool = false
var drink_picked : bool = false
var upgrade_time : bool = false # true once free picks finish and paid shop upgrades spawn
var _is_advancing_shop : bool = false
var _is_finishing_night : bool = false
var _pending_choices : Array = []
var _used_shop_slots : int = 0
var _is_expanding_slots : bool = false
var upgrades

var _banner_state: Array = []
var _shopkeeper_lights: Array[Dictionary] = []
var _room_lights: Array[Dictionary] = []
var _shop_lights: Array[Dictionary] = []
var _lights_open: bool = false
var _back_lights_open: bool = false


func _ready() -> void:
	GameState.register_subsystems(self, player, night_timer, world_environment, sun, counter)
	MusicPlayer.play_afternight()
	shop_phase = ShopPhase.NONE
	if is_instance_valid(shopkeeper):
		shopkeeper.can_talk = false
		_place_shopkeeper_at_seat()
	_setup_bar_model()
	if GameState.night == 1:
		shopkeeper.speaking_title = "firstIntro"
	else:
		shopkeeper.speaking_title = "Comingback"
	_setup_shop_scene()

func _place_shopkeeper_at_seat() -> void:
	if not is_instance_valid(shopkeeper):
		return
	var seat_marker := get_node_or_null("Seat1") as Marker3D
	if is_instance_valid(seat_marker):
		if shopkeeper.has_method("set_spawn_position"):
			shopkeeper.set_spawn_position(seat_marker.global_position, true)
		else:
			shopkeeper.global_position = seat_marker.global_position

func _process(_delta: float) -> void:
	var bar_root := _get_bar_root()
	if is_instance_valid(bar_root) and not bar_root.has_method("_open_light") and not _banner_state.is_empty():
		BarSettingScript.sync_banner_nodes(_banner_state, _lights_open, bar_root, 0.35)

func _exit_tree() -> void:
	FastForward.end_scope(SHOP_FF_SCOPE)

func _get_bar_root() -> Node3D:
	var node := get_node_or_null("afternight") as Node3D
	if is_instance_valid(node):
		return node
	return get_node_or_null("new_bar") as Node3D

func _is_numbered_shop_light(node: Node, stop_root: Node) -> bool:
	var rx := RegEx.new()
	rx.compile("^light\\s*\\d+(?:\\.\\d+)?$")
	var cur: Node = node
	while is_instance_valid(cur):
		var norm := cur.name.to_lower().replace("_", " ").strip_edges()
		if rx.search(norm) != null:
			return true
		if cur == stop_root:
			break
		cur = cur.get_parent()
	return false

func _is_shopkeeper_light(node: Node, stop_root: Node) -> bool:
	var cur: Node = node
	while is_instance_valid(cur):
		if cur == stop_root:
			break
		var compact := cur.name.to_lower().replace("_", "").replace(" ", "").replace("-", "").replace(".", "")
		if compact.contains("shopkeeper"):
			return true
		cur = cur.get_parent()
	return false

func _setup_bar_model() -> void:
	if is_instance_valid(spotlight_3d):
		spotlight_3d.light_energy = 0.0
	if is_instance_valid(sun):
		sun.light_energy = 0.0

	var bar_root := _get_bar_root()
	if not is_instance_valid(bar_root):
		return
	if bar_root.has_method("_open_light"):
		return

	WorkingAreaService.setup_drag_collisions(bar_root)
	(func():
		if is_instance_valid(bar_root):
			WorkingAreaService.setup_working_area_walls(bar_root)
	).call_deferred()

	_banner_state = BarSettingScript.collect_banner_nodes(bar_root)
	BarSettingScript.set_banner_lights_energy(_banner_state, 0.0)
	BarSettingScript.sync_banner_nodes(_banner_state, false, bar_root, 0.0)

	var banner_light_ids: Dictionary = {}
	for slot in _banner_state:
		for le in slot.get("light_entries", []):
			var b_light := le.get("light") as Light3D
			if is_instance_valid(b_light):
				banner_light_ids[b_light.get_instance_id()] = true

	_shopkeeper_lights.clear()
	_room_lights.clear()
	_shop_lights.clear()
	for child in bar_root.find_children("*", "Light3D", true, false):
		if not (child is Light3D):
			continue
		var l3d := child as Light3D
		if banner_light_ids.has(l3d.get_instance_id()):
			continue
		var lower_name := l3d.name.to_lower().strip_edges()
		if lower_name == "spot_001" and not l3d.visible:
			continue
		var orig_e := l3d.light_energy
		if _is_shopkeeper_light(l3d, bar_root):
			_shopkeeper_lights.append({
				"light": l3d,
				"orig_energy": orig_e if orig_e > 0.01 else 3.0,
			})
		elif _is_numbered_shop_light(l3d, bar_root) or LEGACY_SHOP_LIGHT_NAMES.has(lower_name):
			_shop_lights.append({
				"light": l3d,
				"orig_energy": orig_e if orig_e > 0.01 else 2.0,
			})
		else:
			_room_lights.append({
				"light": l3d,
				"orig_energy": orig_e if orig_e > 0.01 else 0.087,
			})
		l3d.light_energy = 0.0

func _set_shopkeeper_lights(turn_on: bool, duration: float = LIGHT_SWITCH_TWEEN_DURATION) -> void:
	# GameState.play_sfx("play_light_switch") # light switch sfx when shopkeeper lights turn on/off
	var tween := get_tree().create_tween().set_parallel(true)
	var has_tweener := false
	if is_instance_valid(spotlight_3d):
		spotlight_3d.show()
		tween.tween_property(spotlight_3d, "light_energy", SPOTLIGHT_3D_ENERGY if turn_on else 0.0, duration)
		if not turn_on:
			var omni_light := spotlight_3d.get_node_or_null("OmniLight3D") as OmniLight3D
			if is_instance_valid(omni_light):
				tween.tween_property(omni_light, "light_energy", 0.0, duration)
		has_tweener = true
	for entry in _shopkeeper_lights:
		var l3d := entry["light"] as Light3D
		if is_instance_valid(l3d):
			l3d.show()
			var target_e := float(entry["orig_energy"]) if turn_on else 0.0
			tween.tween_property(l3d, "light_energy", target_e, duration)
			has_tweener = true
	if has_tweener:
		if FastForward.has_scope(SHOP_FF_SCOPE):
			FastForward.track_tween(tween, duration, SHOP_FF_SCOPE)
		await tween.finished
	else:
		tween.kill()

func _open_back_lights(duration: float = LIGHT_SWITCH_TWEEN_DURATION) -> void:
	if _back_lights_open:
		return
	_back_lights_open = true

	var bar_root := _get_bar_root()
	if is_instance_valid(bar_root) and bar_root.has_method("_open_light"):
		# GameState.play_sfx("play_light_switch") # light switch sfx when back lights turn on
		await bar_root._open_light()
		return

	if not is_instance_valid(bar_root):
		return

	BarSettingScript.sync_banner_nodes(_banner_state, false, bar_root, 0.0)
	_lights_open = true
	# GameState.play_sfx("play_light_switch") # light switch sfx when back lights turn on
	var tween := get_tree().create_tween().set_parallel(true)
	var has_tweener := false
	for entry in _shop_lights:
		var l3d := entry["light"] as Light3D
		if is_instance_valid(l3d):
			l3d.show()
			tween.tween_property(l3d, "light_energy", float(entry["orig_energy"]), duration)
			has_tweener = true
	for entry in _room_lights:
		var l3d := entry["light"] as Light3D
		if is_instance_valid(l3d):
			tween.tween_property(l3d, "light_energy", float(entry["orig_energy"]), duration)
			has_tweener = true
	if BarSettingScript.append_banner_light_tweens(_banner_state, tween, true):
		has_tweener = true
	if has_tweener:
		if FastForward.has_scope(SHOP_FF_SCOPE):
			FastForward.track_tween(tween, duration, SHOP_FF_SCOPE)
		await tween.finished
	else:
		tween.kill()

func _bar_open_light() -> void:
	await _open_back_lights()

func _bar_close_light(duration: float = LIGHT_SWITCH_TWEEN_DURATION) -> void:
	_back_lights_open = false
	var bar_root := _get_bar_root()
	if not is_instance_valid(bar_root):
		return
	if bar_root.has_method("_close_light"):
		# GameState.play_sfx("play_light_switch") # light switch sfx when back lights turn off
		await bar_root._close_light()
		return

	_lights_open = false
	BarSettingScript.sync_banner_nodes(_banner_state, false, bar_root, 0.0)
	# GameState.play_sfx("play_light_switch") # light switch sfx when back lights turn off
	var tween := get_tree().create_tween().set_parallel(true)
	var has_tweener := false
	for entry in _room_lights:
		var l3d := entry["light"] as Light3D
		if is_instance_valid(l3d):
			tween.tween_property(l3d, "light_energy", 0.0, duration)
			has_tweener = true
	for entry in _shop_lights:
		var l3d := entry["light"] as Light3D
		if is_instance_valid(l3d):
			tween.tween_property(l3d, "light_energy", 0.0, duration)
			has_tweener = true
	if BarSettingScript.append_banner_light_tweens(_banner_state, tween, false):
		has_tweener = true
	if has_tweener:
		if FastForward.has_scope(SHOP_FF_SCOPE):
			FastForward.track_tween(tween, duration, SHOP_FF_SCOPE)
		await tween.finished
	else:
		tween.kill()

func _bar_setup_shop_scene() -> void:
	var bar_root := _get_bar_root()
	if not is_instance_valid(bar_root):
		return
	if bar_root.has_method("_setup_shop_scene"):
		await bar_root._setup_shop_scene()
		return

	var shop_anim := bar_root.get_node_or_null("Shop") as AnimationPlayer
	if is_instance_valid(shop_anim) and shop_anim.has_animation("default"):
		shop_anim.play("default")
		if FastForward.has_scope(SHOP_FF_SCOPE):
			FastForward.track_animation(shop_anim, SHOP_FF_SCOPE)
		await shop_anim.animation_finished

func _get_marker(id: int) -> Marker3D:
	var marker_name := "Marker" + str(id)
	var markers_root := get_node_or_null("UpgradeMarkers")
	if is_instance_valid(markers_root):
		var direct := markers_root.get_node_or_null(marker_name) as Marker3D
		if is_instance_valid(direct):
			return direct
	var bar_root := _get_bar_root()
	if is_instance_valid(bar_root) and bar_root.has_method("_get_marker"):
		return bar_root._get_marker(id)
	return find_child(marker_name, true, false) as Marker3D

func _open_light():
	await _bar_open_light()

func _close_light_bar():
	await _bar_close_light()

func _hide_choice_nametags(duration: float = LIGHT_SWITCH_TWEEN_DURATION) -> void:
	var labels_to_hide: Array[Label3D] = []
	for node in get_tree().get_nodes_in_group("Choice"):
		if not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		var label_3d := node.get_node_or_null("Label3D") as Label3D
		if is_instance_valid(label_3d) and label_3d.visible:
			labels_to_hide.append(label_3d)
	if labels_to_hide.is_empty():
		return
	var tween := get_tree().create_tween().set_parallel(true)
	for label_3d in labels_to_hide:
		tween.tween_property(label_3d, "modulate:a", 0.0, duration)
		tween.tween_property(label_3d, "outline_modulate:a", 0.0, duration)
	tween.finished.connect(func() -> void:
		for label_3d in labels_to_hide:
			if is_instance_valid(label_3d):
				label_3d.hide()
	)

# Reveals the ShopKeeper in darkness then switches on only the shopkeeper lights
func _setup_shop_scene() -> void:
	FastForward.begin_scope(SHOP_FF_SCOPE, {
		"duration": shop_fast_forward_duration,
		"allow_when_dialogue_open": false,
		"priority": 40,
	})
	_place_shopkeeper_at_seat()
	$ShopKeeper.show()
	await _bar_setup_shop_scene()
	if not is_inside_tree():
		FastForward.end_scope(SHOP_FF_SCOPE)
		return
	await FastForward.wait(DRAMATIC_DARKNESS_DELAY, self, SHOP_FF_SCOPE)
	if not is_inside_tree():
		FastForward.end_scope(SHOP_FF_SCOPE)
		return
	await _set_shopkeeper_lights(true)
	if not is_inside_tree():
		FastForward.end_scope(SHOP_FF_SCOPE)
		return
	$Player.in_shop = true
	FastForward.end_scope(SHOP_FF_SCOPE)
	shop_phase = ShopPhase.INTRO
	if is_instance_valid(shopkeeper):
		shopkeeper.can_talk = true

# Advances GameState to the next night and transitions back to Main3D
func _finished_night() -> void:
	if _is_finishing_night:
		return
	_is_finishing_night = true
	shop_phase = ShopPhase.FINISHING
	FastForward.end_scope(SHOP_FF_SCOPE)
	if is_instance_valid(shopkeeper):
		shopkeeper.can_talk = false
	for node in get_tree().get_nodes_in_group("Choice"):
		if is_instance_valid(node) and node.has_method("_disable"):
			node._disable()
	_perform_finish_night()

func _perform_finish_night() -> void:
	await _wait_for_dialogue_close()
	if not is_inside_tree():
		return
	_hide_choice_nametags()
	await _close_light_bar()
	if not is_inside_tree():
		return
	await get_tree().create_timer(EXIT_LIGHTS_GAP_DELAY).timeout
	if not is_inside_tree():
		return
	await _set_shopkeeper_lights(false)
	if not is_inside_tree():
		return
	await get_tree().create_timer(EXIT_DARKNESS_DELAY).timeout
	if not is_inside_tree():
		return
	GameState.advance_night()
	PlayerStats.reset_night_reputation_gains()
	Transition._changing_scene("res://Main3D.tscn", Transition.TransitionType.FADE, Transition.TransitionType.FADE, 0.6, 0.85)

func _get_shop_options_title() -> String:
	if GameState.night > 3 or GameState.night < 1:
		return "options1"
	return "options" + str(GameState.night)

func _get_locked_unlocks(pick: String) -> Array:
	var temp_array = []
	if PlayerStats.unlocks.has(pick):
		for x in PlayerStats.unlocks[pick]:
			if(!PlayerStats.unlocks[pick][x]):
				temp_array.push_back(x)
	return temp_array

func _get_available_unlocks(pick: String) -> Array:
	var locked := _get_locked_unlocks(pick)
	if pick == "Ingredients":
		locked = locked.filter(func(item) -> bool:
			return PlayerStats.can_offer_ingredient_free_pick(str(item), GameState.night)
		)
	return locked

func _has_open_dialogue() -> bool:
	if GameState.is_dialogue_open:
		return true
	var tree := get_tree()
	if tree and tree.root:
		for balloon_name in ["Main_Ballon", "ExampleBalloon"]:
			var balloon := tree.root.find_child(balloon_name, true, false)
			if is_instance_valid(balloon) and not balloon.is_queued_for_deletion():
				return true
	return false

func _wait_for_dialogue_close() -> void:
	while is_inside_tree() and _has_open_dialogue():
		await get_tree().process_frame

func _enable_choices(choices_list: Array) -> void:
	for node in choices_list:
		if is_instance_valid(node) and not node.is_queued_for_deletion() and node.has_method("_enable"):
			node._enable()

# Advances from intro to free Drinks pick then free Ingredients pick then paid Upgrades
func _go_next() -> void:
	if shop_phase == ShopPhase.TRANSITIONING or shop_phase == ShopPhase.FINISHING:
		return
	if ingredient_picked and drink_picked and upgrade_time:
		return
	if _is_advancing_shop:
		return
	_is_advancing_shop = true
	shop_phase = ShopPhase.TRANSITIONING
	if is_instance_valid(shopkeeper):
		shopkeeper.can_talk = false

	for node in get_tree().get_nodes_in_group("Choice"):
		if is_instance_valid(node) and not node.is_queued_for_deletion() and node.has_method("_disable"):
			node._disable()

	_advance_shop_step()

func _advance_shop_step() -> void:
	await _wait_for_dialogue_close()
	if not is_inside_tree():
		return

	FastForward.begin_scope(SHOP_FF_SCOPE, {
		"duration": shop_fast_forward_duration,
		"allow_when_dialogue_open": false,
		"priority": 40,
	})

	var old_nodes = get_tree().get_nodes_in_group("Choice")
	print("Removed Nodes: ", old_nodes)

	for node in old_nodes:
		if is_instance_valid(node) and not node.is_queued_for_deletion() and node.has_method("_disable"):
			node._disable()

	var shopkeeper_position = shopkeeper.global_position
	shopkeeper_position.y -= 5

	var clear_tween: Tween = null
	for node in old_nodes:
		if not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		var tween = get_tree().create_tween()
		tween.set_trans(Tween.TRANS_SINE)
		tween.set_ease(Tween.EASE_OUT)
		tween.tween_property(node, "global_position", shopkeeper_position, 0.5)
		FastForward.track_tween(tween, 0.5, SHOP_FF_SCOPE)
		clear_tween = tween

	if is_instance_valid(clear_tween) and clear_tween.is_running():
		await clear_tween.finished
	if not is_inside_tree():
		FastForward.end_scope(SHOP_FF_SCOPE)
		return

	for node in old_nodes:
		if is_instance_valid(node) and not node.is_queued_for_deletion():
			node.queue_free()

	shopkeeper._play_animation_knocking()
	await FastForward.wait(1.0, self, SHOP_FF_SCOPE)
	if not is_inside_tree():
		FastForward.end_scope(SHOP_FF_SCOPE)
		return

	if not ingredient_picked and _get_available_unlocks("Drinks").is_empty():
		ingredient_picked = true
	if ingredient_picked and not drink_picked and _get_available_unlocks("Ingredients").is_empty():
		drink_picked = true

	_pending_choices.clear()

	if(ingredient_picked):
		if(drink_picked):
			upgrade_time = true
			if(GameState.night == 1):
				$ShopKeeper.force_dialogue("firstUpgrades")
				await _wait_for_dialogue_close()
				if not is_inside_tree():
					FastForward.end_scope(SHOP_FF_SCOPE)
					return
			if not _back_lights_open:
				await _open_back_lights()
				if not is_inside_tree():
					FastForward.end_scope(SHOP_FF_SCOPE)
					return
			await _produce_upgrades()
			await _wait_for_dialogue_close()
			if not is_inside_tree():
				FastForward.end_scope(SHOP_FF_SCOPE)
				return
			if is_instance_valid(shopkeeper):
				shopkeeper.speaking_title = _get_shop_options_title()
			shop_phase = ShopPhase.UPGRADES
		else:
			drink_picked = true
			if(GameState.night == 1):
				$ShopKeeper.force_dialogue("firstIngredients")
			await _produce_unlocks_pick_3("Ingredients")
			await _wait_for_dialogue_close()
			if not is_inside_tree():
				FastForward.end_scope(SHOP_FF_SCOPE)
				return
			if is_instance_valid(shopkeeper):
				shopkeeper.speaking_title = "firstWait1" if GameState.night == 1 else "wait"
			shop_phase = ShopPhase.CHOOSING
	else:
		ingredient_picked = true
		if(GameState.night == 1):
			$ShopKeeper.force_dialogue("firstDrinks")
		await _produce_unlocks_pick_3("Drinks")
		await _wait_for_dialogue_close()
		if not is_inside_tree():
			FastForward.end_scope(SHOP_FF_SCOPE)
			return
		if is_instance_valid(shopkeeper):
			shopkeeper.speaking_title = "firstWait1" if GameState.night == 1 else "wait"
		shop_phase = ShopPhase.CHOOSING

	FastForward.end_scope(SHOP_FF_SCOPE)
	_enable_choices(_pending_choices)
	_is_advancing_shop = false
	if is_instance_valid(shopkeeper) and shop_phase != ShopPhase.FINISHING:
		shopkeeper.can_talk = true


# Spawns up to 3 free ChoiceButton options from locked Drinks or Ingredients
func _produce_unlocks_pick_3(pick: String = "Ingredients") -> void:
	var temp_array = _get_available_unlocks(pick)
	print("Temp_array",temp_array)
	print("Temp_array:size",temp_array.size())
	var count: int = mini(3, temp_array.size())
	var slot_names: Array[String] = []
	match count:
		1:
			slot_names = ["Choice3"]
		2:
			slot_names = ["Choice2", "Choice4"]
		_:
			slot_names = ["Choice2", "Choice3", "Choice4"]
	var last_tween: Tween = null
	for x in count:
		if not is_inside_tree():
			return
		var random = randi_range(0,temp_array.size()-1)
		var obtain_node = get_node("ShopKeeper/" + slot_names[x])
		var random_object = temp_array.pop_at(random)
		var new_choice = choices.instantiate()
		new_choice.setup(self,random_object,pick)
		new_choice._disable()
		new_choice.rotation.y = PI
		add_child(new_choice)
		_pending_choices.append(new_choice)
		new_choice.global_position = $ShopKeeper.global_position
		var tween = get_tree().create_tween()
		tween.set_trans(Tween.TRANS_SINE)
		tween.set_ease(Tween.EASE_OUT)
		tween.tween_property(new_choice,"global_position",obtain_node.global_position,0.5)
		FastForward.track_tween(tween, 0.5, SHOP_FF_SCOPE)
		last_tween = tween
		if x < count - 1:
			await FastForward.wait(0.75, self, SHOP_FF_SCOPE)
	if is_instance_valid(last_tween) and last_tween.is_running():
		await last_tween.finished

func _get_shop_slot_count() -> int:
	var extra_levels: int = UpgradeRegistry.get_level("Shelf Slots Increase", PlayerStats)
	var slots_per_level: int = maxi(1, int(round(UpgradeRegistry.get_effect_step("Shelf Slots Increase", float(SLOTS_PER_UPGRADE)))))
	return mini(BASE_SHOP_SLOTS + extra_levels * slots_per_level, MAX_SHOP_SLOTS)

func _get_ingredient_shop_cost(ingredient_id: String) -> int:
	return PlayerStats.get_ingredient_shop_cost(ingredient_id, GameState.night)

func _build_upgrade_shop_pool(exclude_active_choices: bool = false) -> Array[Dictionary]:
	var active_keys: Dictionary = {}
	if exclude_active_choices and is_inside_tree():
		for node in get_tree().get_nodes_in_group("Choice"):
			if is_instance_valid(node) and not node.is_queued_for_deletion() and "id" in node and "type" in node:
				active_keys[str(node.type) + ":" + str(node.id).to_lower()] = true

	var pool: Array[Dictionary] = []
	for chosen_upgrade in UpgradeRegistry.get_available_shop_upgrades(PlayerStats, GameState.night):
		var key := "Upgrades:" + chosen_upgrade.upgrade_id.to_lower()
		if active_keys.has(key):
			continue
		pool.append({
			"id": chosen_upgrade.upgrade_id,
			"type": "Upgrades",
			"cost": chosen_upgrade.get_shop_cost(GameState.night, PlayerStats),
		})

	for ing_id in _get_locked_unlocks("Ingredients"):
		var ing_str := str(ing_id)
		if not PlayerStats.can_buy_ingredient_in_shop(ing_str, GameState.night):
			continue
		var key := "Ingredients:" + ing_str.to_lower()
		if active_keys.has(key):
			continue
		pool.append({
			"id": ing_str,
			"type": "Ingredients",
			"cost": _get_ingredient_shop_cost(ing_str),
		})

	return pool

# Populates the paid shop shelf markers using UpgradeRegistry and buyable Ingredients
func _produce_upgrades() -> void:
	var pool := _build_upgrade_shop_pool()
	print("Temp_array", pool)

	var total_slots: int = _get_shop_slot_count()
	var spawn_entries: Array[Dictionary] = []
	var available_markers: Array[int] = []
	for marker_idx in range(1, total_slots + 1):
		available_markers.append(marker_idx)

	var reroll_upg := UpgradeRegistry.get_upgrade(REROLL_UPGRADE_ID)
	if reroll_upg != null and reroll_upg.can_purchase(PlayerStats):
		available_markers.erase(REROLL_MARKER_ID)
		spawn_entries.append({
			"id": reroll_upg.upgrade_id,
			"type": "Upgrades",
			"cost": reroll_upg.get_shop_cost(GameState.night, PlayerStats),
			"marker_id": REROLL_MARKER_ID,
		})

	var random_slots: int = mini(available_markers.size(), pool.size())
	for i in random_slots:
		var random = randi_range(0, pool.size() - 1)
		var chosen_entry: Dictionary = pool.pop_at(random)
		chosen_entry["marker_id"] = available_markers[i]
		spawn_entries.append(chosen_entry)

	_used_shop_slots = 0
	var last_tween: Tween = null
	for x in spawn_entries.size():
		if not is_inside_tree():
			return
		var entry: Dictionary = spawn_entries[x]
		var obtain_node := _get_marker(int(entry["marker_id"]))
		if obtain_node == null:
			continue
		_used_shop_slots += 1
		var new_choice = choices.instantiate()

		new_choice.setup(self, str(entry["id"]), str(entry["type"]), int(entry["cost"]))
		new_choice._disable()
		new_choice.rotation.y = PI
		add_child(new_choice)
		_pending_choices.append(new_choice)
		new_choice.global_position = $ShopKeeper.global_position
		var tween = get_tree().create_tween()
		tween.set_trans(Tween.TRANS_SINE)
		tween.set_ease(Tween.EASE_OUT)
		tween.tween_property(new_choice, "global_position", obtain_node.global_position, 0.5)
		FastForward.track_tween(tween, 0.5, SHOP_FF_SCOPE)
		last_tween = tween
		if x < spawn_entries.size() - 1:
			await FastForward.wait(0.5, self, SHOP_FF_SCOPE)
	if is_instance_valid(last_tween) and last_tween.is_running():
		await last_tween.finished

# Clears current shop items and respawns a fresh set of upgrades
func _reroll_shop() -> void:
	if not upgrade_time or _is_advancing_shop or _is_finishing_night:
		return
	if shop_phase == ShopPhase.TRANSITIONING or shop_phase == ShopPhase.FINISHING:
		return
	_is_advancing_shop = true
	shop_phase = ShopPhase.TRANSITIONING
	if is_instance_valid(shopkeeper):
		shopkeeper.can_talk = false
	_perform_reroll_shop()

func _perform_reroll_shop() -> void:
	if not is_inside_tree():
		return

	FastForward.begin_scope(SHOP_FF_SCOPE, {
		"duration": shop_fast_forward_duration,
		"allow_when_dialogue_open": false,
		"priority": 40,
	})

	var old_nodes = get_tree().get_nodes_in_group("Choice")
	for node in old_nodes:
		if is_instance_valid(node) and not node.is_queued_for_deletion() and node.has_method("_disable"):
			node._disable()

	var shopkeeper_position = shopkeeper.global_position
	shopkeeper_position.y -= 5

	var clear_tween: Tween = null
	for node in old_nodes:
		if not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		var tween = get_tree().create_tween()
		tween.set_trans(Tween.TRANS_SINE)
		tween.set_ease(Tween.EASE_OUT)
		tween.tween_property(node, "global_position", shopkeeper_position, 0.5)
		FastForward.track_tween(tween, 0.5, SHOP_FF_SCOPE)
		clear_tween = tween

	if is_instance_valid(clear_tween) and clear_tween.is_running():
		await clear_tween.finished
	if not is_inside_tree():
		FastForward.end_scope(SHOP_FF_SCOPE)
		return

	for node in old_nodes:
		if is_instance_valid(node) and not node.is_queued_for_deletion():
			node.queue_free()

	shopkeeper._play_animation_knocking()
	await FastForward.wait(1.0, self, SHOP_FF_SCOPE)
	if not is_inside_tree():
		FastForward.end_scope(SHOP_FF_SCOPE)
		return

	_pending_choices.clear()
	await _produce_upgrades()
	if not is_inside_tree():
		FastForward.end_scope(SHOP_FF_SCOPE)
		return

	FastForward.end_scope(SHOP_FF_SCOPE)
	if _is_finishing_night:
		return
	_enable_choices(_pending_choices)
	shop_phase = ShopPhase.UPGRADES
	_is_advancing_shop = false
	if is_instance_valid(shopkeeper):
		shopkeeper.can_talk = true

func _expand_shop_slots() -> void:
	_reroll_shop()

#Temporary Functions
func _on_button_pressed() -> void:
	_finished_night()