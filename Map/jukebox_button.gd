class_name JukeboxButton
extends Area3D

enum TrackType { EASY_LISTENING, UPBEAT }

const HIGHLIGHT_COLOR := Color(1.5, 1.5, 0.4, 1.0)
const COOLDOWN_GRAY_COLOR := Color(0.45, 0.43, 0.41, 1.0)
const LOCKED_GRAY_COLOR := Color(0.16, 0.16, 0.16, 1.0)
const DENY_FLASH_COLOR := Color(2.5, 0.35, 0.35, 1.0)

static var _locked_overlay_mat: ShaderMaterial = null

@export var track_type: TrackType = TrackType.EASY_LISTENING

var is_interactable: bool = true
var _target_node: Node3D = null
var _meshes: Array[MeshInstance3D] = []
var _surface_records: Array[Dictionary] = []
var _local_aabb: AABB = AABB(Vector3(-0.05, -0.05, -0.05), Vector3(0.1, 0.1, 0.1))
var _collision_shape: CollisionShape3D = null

var _is_hovered: bool = false
var _is_cooling: bool = false
var _is_unlocked_cached: bool = false
var _deny_flash_t: float = 0.0
var _deny_tween: Tween = null


class JukeboxBodyGrayer extends Node:
	var _meshes: Array[MeshInstance3D] = []
	var _surface_records: Array[Dictionary] = []
	var _last_unlocked: bool = true

	func setup(body_meshes: Array[MeshInstance3D]) -> void:
		_meshes = body_meshes
		_surface_records = JukeboxButton._prepare_mesh_records(_meshes)
		_last_unlocked = UpgradeRegistry.is_unlocked("Jukebox", PlayerStats)
		_apply_state(_last_unlocked)

	func _process(_delta: float) -> void:
		var unlocked := UpgradeRegistry.is_unlocked("Jukebox", PlayerStats)
		if unlocked != _last_unlocked:
			_last_unlocked = unlocked
			_apply_state(unlocked)

	func _apply_state(unlocked: bool) -> void:
		var locked_mat := JukeboxButton._get_locked_overlay_material()
		for mesh_inst in _meshes:
			if not is_instance_valid(mesh_inst):
				continue
			if not unlocked:
				mesh_inst.material_overlay = locked_mat
			elif mesh_inst.material_overlay == locked_mat:
				mesh_inst.material_overlay = null

		for rec in _surface_records:
			var mat := rec["material"] as BaseMaterial3D
			if not is_instance_valid(mat):
				continue
			var orig_albedo: Color = rec["orig_albedo"]
			if not unlocked:
				mat.albedo_color = JukeboxButton._to_locked_gray_color(orig_albedo)
				mat.emission_enabled = false
				mat.emission = Color.BLACK
				mat.emission_energy_multiplier = 0.0
			else:
				mat.albedo_color = orig_albedo
				mat.emission_enabled = bool(rec["orig_emission_enabled"])
				mat.emission = rec["orig_emission"]
				mat.emission_energy_multiplier = float(rec["orig_emission_energy"])


static func _get_locked_overlay_material() -> ShaderMaterial:
	if not is_instance_valid(_locked_overlay_mat):
		var sh := Shader.new()
		sh.code = """shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled;

void fragment() {
	ALBEDO = vec3(0.11, 0.11, 0.11);
	ALPHA = 0.82;
}
"""
		_locked_overlay_mat = ShaderMaterial.new()
		_locked_overlay_mat.shader = sh
	return _locked_overlay_mat


static func _to_locked_gray_color(orig_albedo: Color) -> Color:
	var luma := orig_albedo.r * 0.299 + orig_albedo.g * 0.587 + orig_albedo.b * 0.114
	return Color(luma, luma, luma, orig_albedo.a) * LOCKED_GRAY_COLOR


static func _prepare_mesh_records(meshes: Array[MeshInstance3D]) -> Array[Dictionary]:
	var records: Array[Dictionary] = []
	for mesh_inst in meshes:
		if not is_instance_valid(mesh_inst) or mesh_inst.mesh == null:
			continue
		var surf_count := mesh_inst.mesh.get_surface_count()
		for s in surf_count:
			var orig_mat := mesh_inst.get_active_material(s)
			var mat_copy: BaseMaterial3D = null
			if orig_mat is BaseMaterial3D:
				mat_copy = orig_mat.duplicate() as BaseMaterial3D
			elif orig_mat == null:
				mat_copy = StandardMaterial3D.new()
			if mat_copy != null:
				mesh_inst.set_surface_override_material(s, mat_copy)
				records.append({
					"material": mat_copy,
					"orig_albedo": mat_copy.albedo_color,
					"orig_emission_enabled": mat_copy.emission_enabled,
					"orig_emission": mat_copy.emission,
					"orig_emission_energy": mat_copy.emission_energy_multiplier,
				})
	return records


static func _has_jukebox_ancestor(node: Node, stop_root: Node) -> bool:
	var cur: Node = node
	while is_instance_valid(cur):
		if cur.name.to_lower().contains("jukebox"):
			return true
		if cur == stop_root:
			break
		cur = cur.get_parent()
	return false


static func setup_bar_jukebox_buttons(root: Node3D) -> void:
	if not is_instance_valid(root):
		return

	var top_node := _find_jukebox_button_node(root, "jukebox top button")
	if is_instance_valid(top_node):
		_attach_button(top_node, TrackType.EASY_LISTENING)

	var bottom_node := _find_jukebox_button_node(root, "jukebox bottom button")
	if is_instance_valid(bottom_node):
		_attach_button(bottom_node, TrackType.UPBEAT)

	_setup_jukebox_body_grayer(root, top_node, bottom_node)


static func _setup_jukebox_body_grayer(root: Node3D, top_node: Node3D, bottom_node: Node3D) -> void:
	if not is_instance_valid(root) or root.get_node_or_null("JukeboxBodyGrayer") != null:
		return

	var body_meshes: Array[MeshInstance3D] = []
	for child in root.find_children("*", "MeshInstance3D", true, false):
		if not (child is MeshInstance3D):
			continue
		var mesh_inst := child as MeshInstance3D
		if is_instance_valid(top_node) and (mesh_inst == top_node or top_node.is_ancestor_of(mesh_inst)):
			continue
		if is_instance_valid(bottom_node) and (mesh_inst == bottom_node or bottom_node.is_ancestor_of(mesh_inst)):
			continue
		if _has_jukebox_ancestor(mesh_inst, root):
			body_meshes.append(mesh_inst)

	if body_meshes.is_empty():
		return

	var grayer := JukeboxBodyGrayer.new()
	grayer.name = "JukeboxBodyGrayer"
	root.add_child(grayer)
	grayer.setup(body_meshes)


static func _find_jukebox_button_node(root: Node3D, target_normalized: String) -> Node3D:
	var compact_target := target_normalized.replace(" ", "")
	for child in root.find_children("*", "Node3D", true, false):
		var norm: String = child.name.to_lower().replace("_", " ").strip_edges()
		if norm == target_normalized or norm.replace(" ", "") == compact_target:
			return child as Node3D
	for child in root.find_children("*", "Node3D", true, false):
		var norm: String = child.name.to_lower().replace("_", " ").strip_edges()
		if norm.begins_with(target_normalized) or norm.replace(" ", "").begins_with(compact_target):
			return child as Node3D
	return null


static func _attach_button(target_node: Node3D, p_track_type: TrackType) -> JukeboxButton:
	var existing := target_node.get_node_or_null("JukeboxButton") as JukeboxButton
	if is_instance_valid(existing):
		return existing
	var btn := JukeboxButton.new()
	btn.name = "JukeboxButton"
	btn.track_type = p_track_type
	target_node.add_child(btn)
	btn.setup(target_node, p_track_type)
	return btn


func _ready() -> void:
	input_ray_pickable = false
	monitoring = false
	monitorable = false
	add_to_group("visual_pickable")
	Ingredients._ensure_cup_picker_runtime()

	if not input_event.is_connected(_on_input_event):
		input_event.connect(_on_input_event)
	if not mouse_entered.is_connected(_on_mouse_entered):
		mouse_entered.connect(_on_mouse_entered)
	if not mouse_exited.is_connected(_on_mouse_exited):
		mouse_exited.connect(_on_mouse_exited)


func _process(_delta: float) -> void:
	var unlocked_now := _is_unlocked()
	if unlocked_now != _is_unlocked_cached:
		_is_unlocked_cached = unlocked_now
		if not unlocked_now:
			_is_hovered = false
			TooltipManager.hide_target_tooltip(self)
		_sync_visual_state()


func _exit_tree() -> void:
	TooltipManager.hide_target_tooltip(self)
	CooldownManager.unbind_3d(self)
	var runtime := CooldownManager.get_runtime()
	if is_instance_valid(runtime):
		if runtime.has_signal("cooldown_started") and runtime.cooldown_started.is_connected(_on_cooldown_changed):
			runtime.cooldown_started.disconnect(_on_cooldown_changed)
		if runtime.has_signal("cooldown_finished") and runtime.cooldown_finished.is_connected(_on_cooldown_finished):
			runtime.cooldown_finished.disconnect(_on_cooldown_finished)


func setup(target_node: Node3D, p_track_type: TrackType) -> void:
	_target_node = target_node
	track_type = p_track_type
	_collect_meshes_and_bounds()
	_ensure_collision_shape()

	CooldownManager.bind_3d(self, JukeboxManager.COOLDOWN_ID, {
		"mesh_root": _target_node,
		"show_progress_bar": true,
		"show_countdown": true,
		"fill_mode": "drain",
	})

	var runtime := CooldownManager.get_runtime()
	if is_instance_valid(runtime):
		if runtime.has_signal("cooldown_started") and not runtime.cooldown_started.is_connected(_on_cooldown_changed):
			runtime.cooldown_started.connect(_on_cooldown_changed)
		if runtime.has_signal("cooldown_finished") and not runtime.cooldown_finished.is_connected(_on_cooldown_finished):
			runtime.cooldown_finished.connect(_on_cooldown_finished)

	_is_unlocked_cached = _is_unlocked()
	_is_cooling = CooldownManager.is_on_cooldown(JukeboxManager.COOLDOWN_ID)
	_sync_visual_state()


func _collect_meshes_and_bounds() -> void:
	_meshes.clear()
	_surface_records.clear()
	if not is_instance_valid(_target_node):
		return

	if _target_node is MeshInstance3D:
		_meshes.append(_target_node as MeshInstance3D)
	for child in _target_node.find_children("*", "MeshInstance3D", true, false):
		if child is MeshInstance3D and not _meshes.has(child):
			_meshes.append(child as MeshInstance3D)

	var combined := AABB()
	var has_bounds := false
	var inv_self_xf := global_transform.affine_inverse() if is_inside_tree() else Transform3D.IDENTITY

	for mesh_inst in _meshes:
		if not is_instance_valid(mesh_inst) or mesh_inst.mesh == null:
			continue
		var m_aabb := mesh_inst.mesh.get_aabb()
		var rel_xf := inv_self_xf * mesh_inst.global_transform if (is_inside_tree() and mesh_inst.is_inside_tree()) else Transform3D.IDENTITY
		for i in 8:
			var pt := rel_xf * m_aabb.get_endpoint(i)
			if not has_bounds:
				combined = AABB(pt, Vector3.ZERO)
				has_bounds = true
			else:
				combined = combined.expand(pt)

	_surface_records = _prepare_mesh_records(_meshes)

	if has_bounds:
		_local_aabb = combined


func _ensure_collision_shape() -> void:
	if not is_instance_valid(_collision_shape):
		_collision_shape = get_node_or_null("CollisionShape3D") as CollisionShape3D
	if not is_instance_valid(_collision_shape):
		_collision_shape = CollisionShape3D.new()
		_collision_shape.name = "CollisionShape3D"
		add_child(_collision_shape)

	var box := BoxShape3D.new()
	box.size = Vector3(
		maxf(_local_aabb.size.x, 0.04),
		maxf(_local_aabb.size.y, 0.04),
		maxf(_local_aabb.size.z, 0.04)
	)
	_collision_shape.shape = box
	_collision_shape.position = _local_aabb.get_center()


func _is_unlocked() -> bool:
	return UpgradeRegistry.is_unlocked("Jukebox", PlayerStats)


func _is_interaction_blocked() -> bool:
	if not _is_unlocked():
		return true
	if not is_inside_tree() or not is_visible_in_tree():
		return true
	if get_tree().paused or GameState.is_dialogue_open or ShakerMinigame.active:
		return true
	if PourStreamVisual.is_pour_session_active():
		return true
	if Ingredients.active_dragging_item != null:
		return true
	if GameState.minigame_host and GameState.minigame_host.is_minigame_active:
		return true
	if GameState.player and "in_game" in GameState.player and GameState.player.in_game:
		return true
	if is_instance_valid(GameState.gameplay_ui):
		var tc := GameState.gameplay_ui.get_node_or_null("ToolCircle") as Control
		if is_instance_valid(tc) and tc.visible:
			return true
	return false


func _get_visual_hit(viewport: Viewport, screen_pos: Vector2) -> Dictionary:
	if _is_interaction_blocked():
		return {}
	var active_cam := viewport.get_camera_3d()
	if not is_instance_valid(active_cam):
		return {}

	var ray_pos := Ingredients._unwarp_fisheye_screen_pos(viewport, screen_pos)
	var from := active_cam.project_ray_origin(ray_pos)
	var dir := active_cam.project_ray_normal(ray_pos)
	var inv_xf := global_transform.affine_inverse()
	var local_from := inv_xf * from
	var local_dir := (inv_xf.basis * dir)
	if local_dir.length_squared() <= 0.000001:
		return {}
	local_dir = local_dir.normalized()

	var hit_box := _local_aabb.grow(0.01)
	var hit_local = hit_box.intersects_ray(local_from, local_dir)
	if hit_local == null:
		return {}

	var hit_world := global_transform * (hit_local as Vector3)
	if (hit_world - from).dot(dir) <= 0.0:
		return {}

	var normal_world := (active_cam.global_position - hit_world).normalized()
	return {
		"pos": hit_world,
		"normal": normal_world,
		"distance": from.distance_to(hit_world),
		"ray_from": from,
		"ray_dir": dir,
	}


func get_tooltip_data() -> Dictionary:
	if track_type == TrackType.EASY_LISTENING:
		var pat_pct := roundi(JukeboxManager.EASY_PATIENCE_MULT * 100.0)
		var pay_delta := roundi((JukeboxManager.EASY_PAYOUT_MULT - 1.0) * 100.0)
		return {
			"title": "Easy Listening - %d {coin}" % JukeboxManager.COST,
			"body": "New customers get %d%% patience and %d%% payout for %ds." % [pat_pct, pay_delta, JukeboxManager.EFFECT_SECONDS],
		}
	var up_pat_pct := roundi(JukeboxManager.UPBEAT_PATIENCE_MULT * 100.0)
	var up_pay_delta := roundi((JukeboxManager.UPBEAT_PAYOUT_MULT - 1.0) * 100.0)
	return {
		"title": "Upbeat - %d {coin}" % JukeboxManager.COST,
		"body": "New customers get %d%% patience and +%d%% payout for %ds." % [up_pat_pct, up_pay_delta, JukeboxManager.EFFECT_SECONDS],
	}


func _on_cooldown_changed(cooldown_id: String, _duration: float) -> void:
	if cooldown_id == JukeboxManager.COOLDOWN_ID:
		_is_cooling = true
		_sync_visual_state()


func _on_cooldown_finished(cooldown_id: String) -> void:
	if cooldown_id == JukeboxManager.COOLDOWN_ID:
		_is_cooling = false
		_sync_visual_state()
		if _is_hovered and not _is_interaction_blocked() and GameState.player:
			GameState.player._update_hand("interact")


func _sync_visual_state() -> void:
	var unlocked := _is_unlocked()
	var locked_mat := _get_locked_overlay_material()
	for mesh_inst in _meshes:
		if not is_instance_valid(mesh_inst):
			continue
		if not unlocked:
			mesh_inst.material_overlay = locked_mat
		elif mesh_inst.material_overlay == locked_mat:
			mesh_inst.material_overlay = null

	for rec in _surface_records:
		var mat := rec["material"] as BaseMaterial3D
		if not is_instance_valid(mat):
			continue
		var orig_albedo: Color = rec["orig_albedo"]
		var orig_em_enabled: bool = bool(rec["orig_emission_enabled"])
		var orig_em: Color = rec["orig_emission"]
		var orig_em_energy: float = float(rec["orig_emission_energy"])

		if not unlocked:
			mat.albedo_color = _to_locked_gray_color(orig_albedo)
			mat.emission_enabled = false
			mat.emission = Color.BLACK
			mat.emission_energy_multiplier = 0.0
		elif _deny_flash_t > 0.0:
			var base_tint := COOLDOWN_GRAY_COLOR if _is_cooling else Color.WHITE
			var flash_tint := base_tint.lerp(DENY_FLASH_COLOR, _deny_flash_t)
			mat.albedo_color = orig_albedo * flash_tint
			mat.emission_enabled = orig_em_enabled
			mat.emission = orig_em
			mat.emission_energy_multiplier = orig_em_energy
		elif _is_cooling:
			mat.albedo_color = orig_albedo * COOLDOWN_GRAY_COLOR
			mat.emission_enabled = false
			mat.emission = Color.BLACK
			mat.emission_energy_multiplier = 0.0
		elif _is_hovered:
			mat.albedo_color = orig_albedo * HIGHLIGHT_COLOR
			mat.emission_enabled = true
			mat.emission = HIGHLIGHT_COLOR
			mat.emission_energy_multiplier = 0.25
		else:
			mat.albedo_color = orig_albedo
			mat.emission_enabled = orig_em_enabled
			mat.emission = orig_em
			mat.emission_energy_multiplier = orig_em_energy


func _play_deny() -> void:
	if _deny_tween and _deny_tween.is_valid():
		_deny_tween.kill()
	_deny_flash_t = 1.0
	_sync_visual_state()
	_deny_tween = create_tween()
	_deny_tween.tween_method(func(val: float) -> void:
		_deny_flash_t = val
		_sync_visual_state()
	, 1.0, 0.0, 0.35)


@warning_ignore("unused_parameter")
func _on_input_event(camera: Node, event: InputEvent, event_position: Vector3, normal: Vector3, shape_idx: int) -> void:
	if _is_interaction_blocked():
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		get_viewport().set_input_as_handled()
		var jm := GameState.jukebox_manager
		if not is_instance_valid(jm):
			_play_deny()
			return
		var result: String = jm.activate_easy_listening() if track_type == TrackType.EASY_LISTENING else jm.activate_upbeat()
		if result == "activated":
			UIAudio.play_click(self)
			_is_cooling = CooldownManager.is_on_cooldown(JukeboxManager.COOLDOWN_ID)
			_sync_visual_state()
			if GameState.player:
				GameState.player._update_hand("idle")
		else:
			_play_deny()


func _on_mouse_entered() -> void:
	if _is_interaction_blocked():
		return
	_is_hovered = true
	_is_cooling = CooldownManager.is_on_cooldown(JukeboxManager.COOLDOWN_ID)
	_sync_visual_state()
	TooltipManager.show_target_tooltip(self, get_tooltip_data())
	if not _is_cooling and GameState.player:
		GameState.player._update_hand("interact")


func _on_mouse_exited() -> void:
	_is_hovered = false
	_sync_visual_state()
	TooltipManager.hide_target_tooltip(self)
	if Ingredients.active_dragging_item == null and GameState.player:
		GameState.player._update_hand("idle")