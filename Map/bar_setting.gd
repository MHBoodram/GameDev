@tool
extends Node3D

const BANNER_SLOT_UPGRADES := [
	"Human Banner",
	"Vampire Banner",
	"Slime Banner",
]

var _banner_state: Array = []
var _lights_dimmed: bool = false

func _ready() -> void:
	_clear_pixel_shader()
	WorkingAreaService.setup_bar_area(self)
	if not Engine.is_editor_hint():
		JukeboxButton.setup_bar_jukebox_buttons(self)
		_banner_state = collect_banner_nodes(self)
		sync_banner_nodes(_banner_state, true, self, 0.0)

func _process(_delta: float) -> void:
	if Engine.is_editor_hint() or _lights_dimmed:
		return
	sync_banner_nodes(_banner_state, true, self, 0.35)

func _clear_pixel_shader() -> void:
	for mesh in find_children("*", "GeometryInstance3D"):
		if mesh is GeometryInstance3D and mesh.material_overlay != null:
			mesh.material_overlay = null

func _spotlight_dim() -> void:
	_lights_dimmed = true
	for spotlight in 7:
		var name_spotlight = "SpotLight3D" + str(spotlight+1)
		var spotlight_node = get_node_or_null(name_spotlight)
		if is_instance_valid(spotlight_node):
			var tween = get_tree().create_tween()
			tween.tween_property(spotlight_node,"light_energy",0,0.5)
	var bar_node := get_node_or_null("bar")
	if is_instance_valid(bar_node):
		for child in bar_node.find_children("*", "Light3D", true, false):
			if child is Light3D and is_instance_valid(child):
				var l_tween = get_tree().create_tween()
				l_tween.tween_property(child, "light_energy", 0.0, 0.5)
	dim_banner_lights(_banner_state, self, 0.5)

static func _get_player_stats() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree and tree.root:
		return tree.root.get_node_or_null("PlayerStats")
	return null

static func is_banner_unlocked(upgrade_id: String, stats: Node = null) -> bool:
	if upgrade_id == "":
		return false
	var target_stats := stats if is_instance_valid(stats) else _get_player_stats()
	if not is_instance_valid(target_stats):
		return false
	return UpgradeRegistry.is_unlocked(upgrade_id, target_stats) or UpgradeRegistry.get_level(upgrade_id, target_stats) > 0

static func _collect_light3d_entries(node3d: Node3D, out_entries: Array, seen_lights: Dictionary) -> void:
	if node3d is Light3D:
		var l3d := node3d as Light3D
		var lid := l3d.get_instance_id()
		if not seen_lights.has(lid):
			seen_lights[lid] = true
			out_entries.append({
				"light": l3d,
				"orig_energy": l3d.light_energy,
			})
	for sub in node3d.find_children("*", "Light3D", true, false):
		if sub is Light3D:
			var sub_l3d := sub as Light3D
			var sub_id := sub_l3d.get_instance_id()
			if not seen_lights.has(sub_id):
				seen_lights[sub_id] = true
				out_entries.append({
					"light": sub_l3d,
					"orig_energy": sub_l3d.light_energy,
				})

static func collect_banner_nodes(root: Node3D) -> Array:
	var slots: Array = []
	for i in BANNER_SLOT_UPGRADES.size():
		var slot_num: int = i + 1
		var banner_rx := RegEx.new()
		banner_rx.compile("^banner[\\s_]*%d(?:[\\s_.]+\\d+)?$" % slot_num)
		var light_rx := RegEx.new()
		light_rx.compile("^banner[\\s_]*%d[\\s_]*lights?(?:[\\s_.]+\\d+)?$" % slot_num)
		slots.append({
			"slot_num": slot_num,
			"upgrade_id": BANNER_SLOT_UPGRADES[i],
			"banner_rx": banner_rx,
			"light_rx": light_rx,
			"banners": [],
			"lights": [],
			"light_entries": [],
			"initialized": false,
			"unlocked": false,
			"tween": null,
		})

	if not is_instance_valid(root):
		return slots

	var seen_lights: Dictionary = {}
	for child in root.find_children("*", "Node3D", true, false):
		if not (child is Node3D):
			continue
		var node3d := child as Node3D
		var lower_name := node3d.name.to_lower().strip_edges()
		if lower_name.contains("holder"):
			continue

		for slot in slots:
			var b_rx: RegEx = slot["banner_rx"] as RegEx
			var l_rx: RegEx = slot["light_rx"] as RegEx
			if b_rx.search(lower_name) != null:
				slot["banners"].append(node3d)
			elif l_rx.search(lower_name) != null:
				slot["lights"].append(node3d)
				_collect_light3d_entries(node3d, slot["light_entries"], seen_lights)

	return slots

static func set_banner_lights_energy(slots: Array, energy: float) -> void:
	for slot in slots:
		for le in slot["light_entries"]:
			var l3d := le["light"] as Light3D
			if is_instance_valid(l3d):
				l3d.light_energy = energy

static func hide_all_banners(root: Node3D) -> Array:
	var slots := collect_banner_nodes(root)
	for slot in slots:
		slot["initialized"] = true
		slot["unlocked"] = false
		for b_node in slot["banners"]:
			if b_node is Node3D and is_instance_valid(b_node):
				(b_node as Node3D).visible = false
		for l_node in slot["lights"]:
			if l_node is Node3D and is_instance_valid(l_node):
				(l_node as Node3D).visible = false
		for le in slot["light_entries"]:
			var l3d := le["light"] as Light3D
			if is_instance_valid(l3d):
				l3d.light_energy = 0.0
	return slots

static func sync_banner_nodes(
	slots: Array,
	lights_open: bool,
	context_node: Node = null,
	fade_duration: float = 0.0,
	stats: Node = null
) -> void:
	var target_stats := stats if is_instance_valid(stats) else _get_player_stats()
	for slot in slots:
		var unlocked := is_banner_unlocked(str(slot["upgrade_id"]), target_stats)
		if bool(slot["initialized"]) and bool(slot["unlocked"]) == unlocked:
			continue
		slot["initialized"] = true
		slot["unlocked"] = unlocked

		var prev_tween: Variant = slot.get("tween", null)
		if prev_tween is Tween and (prev_tween as Tween).is_valid():
			(prev_tween as Tween).kill()
		slot["tween"] = null

		for b_node in slot["banners"]:
			if b_node is Node3D and is_instance_valid(b_node):
				(b_node as Node3D).visible = unlocked
		for l_node in slot["lights"]:
			if l_node is Node3D and is_instance_valid(l_node):
				(l_node as Node3D).visible = unlocked

		var entries: Array = slot["light_entries"]
		if unlocked and lights_open and fade_duration > 0.0 and is_instance_valid(context_node) and context_node.is_inside_tree() and not entries.is_empty():
			var tween := context_node.create_tween().set_parallel(true)
			slot["tween"] = tween
			for le in entries:
				var l3d := le["light"] as Light3D
				if is_instance_valid(l3d):
					l3d.light_energy = 0.0
					tween.tween_property(l3d, "light_energy", float(le["orig_energy"]), fade_duration)
		else:
			for le in entries:
				var l3d := le["light"] as Light3D
				if is_instance_valid(l3d):
					l3d.light_energy = float(le["orig_energy"]) if (unlocked and lights_open) else 0.0

static func append_banner_light_tweens(slots: Array, tween: Tween, turn_on: bool) -> bool:
	if not is_instance_valid(tween):
		return false
	var added := false
	for slot in slots:
		if not bool(slot["unlocked"]):
			continue
		var prev_tween: Variant = slot.get("tween", null)
		if prev_tween is Tween and (prev_tween as Tween).is_valid():
			(prev_tween as Tween).kill()
		slot["tween"] = null
		for le in slot["light_entries"]:
			var l3d := le["light"] as Light3D
			if is_instance_valid(l3d):
				var target_energy: float = float(le["orig_energy"]) if turn_on else 0.0
				tween.tween_property(l3d, "light_energy", target_energy, 0.5)
				added = true
	return added

static func dim_banner_lights(slots: Array, context_node: Node, duration: float = 0.5) -> void:
	if not is_instance_valid(context_node) or not context_node.is_inside_tree():
		return
	for slot in slots:
		if not bool(slot["unlocked"]):
			continue
		var prev_tween: Variant = slot.get("tween", null)
		if prev_tween is Tween and (prev_tween as Tween).is_valid():
			(prev_tween as Tween).kill()
		slot["tween"] = null
		var entries: Array = slot["light_entries"]
		if entries.is_empty():
			continue
		var tween := context_node.create_tween().set_parallel(true)
		slot["tween"] = tween
		for le in entries:
			var l3d := le["light"] as Light3D
			if is_instance_valid(l3d):
				tween.tween_property(l3d, "light_energy", 0.0, duration)
