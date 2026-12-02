class_name CooldownManager
extends RefCounted

static var _runtime: CooldownRuntime = null
static var _cooldowns: Dictionary = {}
static var _button_bindings: Dictionary = {}
static var _bindings_3d: Dictionary = {}
static var _3d_cooldown_shader: Shader = null


class CooldownEntry extends RefCounted:
	var id: String = ""
	var duration: float = 0.0
	var time_left: float = 0.0
	var group: String = "shift"
	var respect_night_pause: bool = true
	var respect_tree_pause: bool = true
	var paused: bool = false
	var on_finished: Callable = Callable()


static func install(host: Node) -> Node:
	if not is_instance_valid(host):
		return null
	var existing := host.get_node_or_null("CooldownRuntime")
	if is_instance_valid(existing):
		_runtime = existing as CooldownRuntime
		return existing
	var runtime := CooldownRuntime.new()
	runtime.name = "CooldownRuntime"
	host.add_child(runtime)
	_runtime = runtime
	return runtime


static func _ensure_runtime() -> void:
	if is_instance_valid(_runtime) and _runtime.is_inside_tree():
		return
	var tree := Engine.get_main_loop() as SceneTree
	if not tree or not tree.root:
		return
	var gs := tree.root.get_node_or_null("GameState")
	if is_instance_valid(gs):
		install(gs)
	else:
		install(tree.root)


static func get_runtime() -> Node:
	_ensure_runtime()
	return _runtime


static func _normalize_id(cooldown_id: String) -> String:
	return cooldown_id.to_lower().strip_edges()


static func start(cooldown_id: String, duration: float, options: Dictionary = {}) -> void:
	var key := _normalize_id(cooldown_id)
	if key == "":
		return
	_ensure_runtime()

	if duration <= 0.0:
		clear(key)
		return

	var entry := CooldownEntry.new()
	entry.id = key
	entry.duration = duration
	entry.time_left = duration
	entry.group = str(options.get("group", "shift")).to_lower().strip_edges()
	entry.respect_night_pause = bool(options.get("respect_night_pause", true))
	entry.respect_tree_pause = bool(options.get("respect_tree_pause", true))
	entry.paused = bool(options.get("paused", false))
	var cb: Variant = options.get("on_finished", Callable())
	if cb is Callable:
		entry.on_finished = cb as Callable

	_cooldowns[key] = entry
	if is_instance_valid(_runtime):
		_runtime.cooldown_started.emit(key, entry.duration)
		_runtime.cooldown_updated.emit(key, entry.time_left, entry.duration)
	_sync_bindings_for_id(key)


static func is_on_cooldown(cooldown_id: String) -> bool:
	return get_time_left(cooldown_id) > 0.0


static func is_ready(cooldown_id: String) -> bool:
	return not is_on_cooldown(cooldown_id)


static func get_time_left(cooldown_id: String) -> float:
	var key := _normalize_id(cooldown_id)
	var entry: CooldownEntry = _cooldowns.get(key, null) as CooldownEntry
	if entry == null:
		return 0.0
	return maxf(0.0, entry.time_left)


static func get_duration(cooldown_id: String) -> float:
	var key := _normalize_id(cooldown_id)
	var entry: CooldownEntry = _cooldowns.get(key, null) as CooldownEntry
	if entry == null:
		return 0.0
	return maxf(0.0, entry.duration)


static func get_progress(cooldown_id: String) -> float:
	var key := _normalize_id(cooldown_id)
	var entry: CooldownEntry = _cooldowns.get(key, null) as CooldownEntry
	if entry == null or entry.duration <= 0.0:
		return 1.0
	return clampf(1.0 - (entry.time_left / entry.duration), 0.0, 1.0)


static func get_remaining_ratio(cooldown_id: String) -> float:
	var key := _normalize_id(cooldown_id)
	var entry: CooldownEntry = _cooldowns.get(key, null) as CooldownEntry
	if entry == null or entry.duration <= 0.0:
		return 0.0
	return clampf(entry.time_left / entry.duration, 0.0, 1.0)


static func set_paused(cooldown_id: String, paused: bool) -> void:
	var key := _normalize_id(cooldown_id)
	var entry: CooldownEntry = _cooldowns.get(key, null) as CooldownEntry
	if entry != null:
		entry.paused = paused


static func clear(cooldown_id: String) -> void:
	var key := _normalize_id(cooldown_id)
	if key == "":
		return
	var had_entry := _cooldowns.has(key)
	_cooldowns.erase(key)
	_sync_bindings_for_id(key)
	if had_entry and is_instance_valid(_runtime):
		_runtime.cooldown_finished.emit(key)


static func clear_group(group_name: String) -> void:
	var target_group := group_name.to_lower().strip_edges()
	var to_clear: Array[String] = []
	for key in _cooldowns.keys():
		var entry: CooldownEntry = _cooldowns[key] as CooldownEntry
		if entry != null and entry.group == target_group:
			to_clear.append(str(key))
	for key in to_clear:
		clear(key)


static func clear_all() -> void:
	var keys: Array = _cooldowns.keys()
	_cooldowns.clear()
	for key in keys:
		var k_str := str(key)
		_sync_bindings_for_id(k_str)
		if is_instance_valid(_runtime):
			_runtime.cooldown_finished.emit(k_str)
	_prune_button_bindings()
	for btn_id in _button_bindings.keys():
		var binding: Dictionary = _button_bindings[btn_id] as Dictionary
		_sync_button_binding(binding)
	_prune_3d_bindings()
	for node_id in _bindings_3d.keys():
		var binding_3d: Dictionary = _bindings_3d[node_id] as Dictionary
		_sync_3d_binding(binding_3d)


static func bind_button(button: BaseButton, cooldown_id: String, options: Dictionary = {}) -> void:
	if not is_instance_valid(button):
		return
	_ensure_runtime()

	var key := _normalize_id(cooldown_id)
	if key == "":
		unbind_button(button)
		return

	var btn_id := button.get_instance_id()
	var prev: Variant = _button_bindings.get(btn_id, null)
	if prev is Dictionary:
		var prev_dict: Dictionary = prev as Dictionary
		var old_overlay: Control = prev_dict.get("overlay", null) as Control
		if is_instance_valid(old_overlay):
			old_overlay.queue_free()

	var overlay_parts: Dictionary = _create_button_overlay(button, options)
	var binding: Dictionary = {
		"button": button,
		"cooldown_id": key,
		"disable_while_cooling": bool(options.get("disable_while_cooling", true)),
		"show_progress_bar": bool(options.get("show_progress_bar", true)),
		"show_countdown": bool(options.get("show_countdown", true)),
		"fill_mode": str(options.get("fill_mode", "drain")).to_lower().strip_edges(),
		"countdown_format": str(options.get("countdown_format", "%ds")),
		"overlay": overlay_parts["overlay"],
		"progress_bar": overlay_parts["progress_bar"],
		"countdown_label": overlay_parts["countdown_label"],
	}
	_button_bindings[btn_id] = binding

	if not button.tree_exiting.is_connected(_on_bound_button_exiting):
		button.tree_exiting.connect(_on_bound_button_exiting.bind(btn_id), CONNECT_ONE_SHOT)

	_sync_button_binding(binding)


static func unbind_button(button: BaseButton) -> void:
	if not is_instance_valid(button):
		return
	var btn_id := button.get_instance_id()
	if not _button_bindings.has(btn_id):
		return
	var binding: Dictionary = _button_bindings[btn_id] as Dictionary
	_button_bindings.erase(btn_id)
	var overlay: Control = binding.get("overlay", null) as Control
	if is_instance_valid(overlay):
		overlay.queue_free()
	if bool(binding.get("disable_while_cooling", true)):
		button.disabled = false
		TextIcons.sync_control_visuals(button)


static func _on_bound_button_exiting(btn_id: int) -> void:
	_button_bindings.erase(btn_id)


static func bind_3d(target_node: Node3D, cooldown_id: String, options: Dictionary = {}) -> void:
	if not is_instance_valid(target_node):
		return
	_ensure_runtime()

	var key := _normalize_id(cooldown_id)
	if key == "":
		unbind_3d(target_node)
		return

	var node_id := target_node.get_instance_id()
	if _bindings_3d.has(node_id):
		unbind_3d(target_node)

	var mesh_root: Node3D = options.get("mesh_root", target_node) as Node3D
	if not is_instance_valid(mesh_root):
		mesh_root = target_node

	var meshes: Array[MeshInstance3D] = []
	if mesh_root is MeshInstance3D:
		meshes.append(mesh_root as MeshInstance3D)
	for child in mesh_root.find_children("*", "MeshInstance3D", true, false):
		if child is MeshInstance3D and not meshes.has(child):
			meshes.append(child as MeshInstance3D)

	var bg_col: Color = options.get("bg_color", Color(0.28, 0.25, 0.22, 0.42))
	var bar_col: Color = options.get("bar_color", Color(0.18, 0.14, 0.10, 0.68))

	var mesh_entries: Array[Dictionary] = []
	var combined_aabb := AABB()
	var has_aabb := false
	var inv_target_xf: Transform3D = target_node.global_transform.affine_inverse() if target_node.is_inside_tree() else Transform3D.IDENTITY

	for mesh_inst in meshes:
		if not is_instance_valid(mesh_inst) or mesh_inst.mesh == null:
			continue
		var aabb: AABB = mesh_inst.mesh.get_aabb()
		if target_node.is_inside_tree() and mesh_inst.is_inside_tree():
			var rel_xf := inv_target_xf * mesh_inst.global_transform
			for i in 8:
				var pt := rel_xf * aabb.get_endpoint(i)
				if not has_aabb:
					combined_aabb = AABB(pt, Vector3.ZERO)
					has_aabb = true
				else:
					combined_aabb = combined_aabb.expand(pt)
		else:
			if not has_aabb:
				combined_aabb = aabb
				has_aabb = true
			else:
				combined_aabb = combined_aabb.merge(aabb)

		var overlay_mat := ShaderMaterial.new()
		overlay_mat.shader = _get_3d_cooldown_shader()
		overlay_mat.set_shader_parameter("bg_color", bg_col)
		overlay_mat.set_shader_parameter("bar_color", bar_col)
		overlay_mat.set_shader_parameter("active", 0.0)
		mesh_entries.append({
			"mesh": mesh_inst,
			"overlay_mat": overlay_mat,
			"aabb": aabb,
		})

	var countdown_label: Label3D = null
	var show_cd := bool(options.get("show_countdown", true))
	if show_cd:
		countdown_label = target_node.get_node_or_null("__CooldownLabel3D") as Label3D
		if not is_instance_valid(countdown_label):
			countdown_label = Label3D.new()
			countdown_label.name = "__CooldownLabel3D"
			target_node.add_child(countdown_label)
		countdown_label.font = InkTheme.get_font()
		countdown_label.font_size = int(options.get("countdown_font_size", 42))
		countdown_label.pixel_size = float(options.get("countdown_pixel_size", 0.0022))
		countdown_label.modulate = InkTheme.PAPER_LIGHT
		countdown_label.outline_modulate = InkTheme.INK_DARK
		countdown_label.outline_size = 8
		countdown_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		countdown_label.no_depth_test = false
		countdown_label.shaded = false
		countdown_label.render_priority = 5
		countdown_label.visible = false

	var binding := {
		"target": target_node,
		"cooldown_id": key,
		"show_progress_bar": bool(options.get("show_progress_bar", true)),
		"show_countdown": show_cd,
		"fill_mode": str(options.get("fill_mode", "drain")).to_lower().strip_edges(),
		"countdown_format": str(options.get("countdown_format", "%ds")),
		"meshes": mesh_entries,
		"local_aabb": combined_aabb if has_aabb else AABB(Vector3(-0.05, -0.05, -0.05), Vector3(0.1, 0.1, 0.1)),
		"countdown_label": countdown_label,
	}
	_bindings_3d[node_id] = binding

	if not target_node.tree_exiting.is_connected(_on_bound_3d_exiting):
		target_node.tree_exiting.connect(_on_bound_3d_exiting.bind(node_id), CONNECT_ONE_SHOT)

	_sync_3d_binding(binding)


static func unbind_3d(target_node: Node3D) -> void:
	if not is_instance_valid(target_node):
		return
	var node_id := target_node.get_instance_id()
	if not _bindings_3d.has(node_id):
		return
	var binding: Dictionary = _bindings_3d[node_id] as Dictionary
	_bindings_3d.erase(node_id)
	for entry in binding.get("meshes", []):
		if not (entry is Dictionary):
			continue
		var mesh_inst: MeshInstance3D = entry.get("mesh", null) as MeshInstance3D
		var overlay_mat: ShaderMaterial = entry.get("overlay_mat", null) as ShaderMaterial
		if is_instance_valid(mesh_inst) and mesh_inst.material_overlay == overlay_mat:
			mesh_inst.material_overlay = null
	var lbl := binding.get("countdown_label", null) as Label3D
	if is_instance_valid(lbl):
		lbl.queue_free()


static func _on_bound_3d_exiting(node_id: int) -> void:
	_bindings_3d.erase(node_id)


static func _get_3d_cooldown_shader() -> Shader:
	if _3d_cooldown_shader == null:
		_3d_cooldown_shader = Shader.new()
		_3d_cooldown_shader.code = """shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;

uniform float active = 0.0;
uniform float show_progress = 1.0;
uniform float remaining_ratio = 0.0;
uniform vec3 progress_dir = vec3(1.0, 0.0, 0.0);
uniform float min_proj = -0.5;
uniform float max_proj = 0.5;
uniform vec4 bg_color : source_color = vec4(0.28, 0.25, 0.22, 0.42);
uniform vec4 bar_color : source_color = vec4(0.18, 0.14, 0.10, 0.68);

varying vec3 v_local_pos;

void vertex() {
	v_local_pos = VERTEX;
}

void fragment() {
	if (active < 0.5) {
		discard;
	}
	float span = max(max_proj - min_proj, 0.0001);
	float t = clamp((dot(v_local_pos, progress_dir) - min_proj) / span, 0.0, 1.0);
	bool in_fill = show_progress > 0.5 && t <= remaining_ratio;
	vec4 overlay = in_fill ? bar_color : bg_color;
	ALBEDO = overlay.rgb;
	ALPHA = overlay.a;
}
"""
	return _3d_cooldown_shader


static func _create_button_overlay(button: BaseButton, options: Dictionary) -> Dictionary:
	var existing := button.get_node_or_null("__CooldownOverlay") as Control
	if is_instance_valid(existing):
		button.remove_child(existing)
		existing.queue_free()

	var overlay := Control.new()
	overlay.name = "__CooldownOverlay"
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.offset_left = 3.0
	overlay.offset_top = 3.0
	overlay.offset_right = -3.0
	overlay.offset_bottom = -3.0
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.clip_contents = true
	overlay.visible = false
	button.add_child(overlay)
	button.move_child(overlay, 0)

	var bar := ProgressBar.new()
	bar.name = "CooldownBar"
	bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.show_percentage = false
	bar.min_value = 0.0
	bar.max_value = 1.0
	bar.step = 0.0

	var bg_col: Color = options.get("bg_color", Color(0.18, 0.14, 0.10, 0.14))
	var fill_col: Color = options.get("bar_color", Color(0.18, 0.14, 0.10, 0.35))

	var bg_style := StyleBoxFlat.new()
	bg_style.bg_color = bg_col
	bg_style.set_corner_radius_all(5)
	bar.add_theme_stylebox_override("background", bg_style)

	var fill_style := StyleBoxFlat.new()
	fill_style.bg_color = fill_col
	fill_style.set_corner_radius_all(5)
	bar.add_theme_stylebox_override("fill", fill_style)
	overlay.add_child(bar)

	var lbl := Label.new()
	lbl.name = "CooldownLabel"
	lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	lbl.offset_left = 6.0
	lbl.offset_right = -8.0
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", int(options.get("countdown_font_size", 16)))
	lbl.add_theme_color_override("font_color", InkTheme.INK_DARK)
	lbl.add_theme_color_override("font_outline_color", InkTheme.PAPER_LIGHT)
	lbl.add_theme_constant_override("outline_size", 3)
	overlay.add_child(lbl)

	return {
		"overlay": overlay,
		"progress_bar": bar,
		"countdown_label": lbl,
	}


static func _sync_bindings_for_id(cooldown_id: String) -> void:
	_prune_button_bindings()
	for btn_id in _button_bindings.keys():
		var binding: Dictionary = _button_bindings[btn_id] as Dictionary
		if str(binding.get("cooldown_id", "")) == cooldown_id:
			_sync_button_binding(binding)

	_prune_3d_bindings()
	for node_id in _bindings_3d.keys():
		var binding_3d: Dictionary = _bindings_3d[node_id] as Dictionary
		if str(binding_3d.get("cooldown_id", "")) == cooldown_id:
			_sync_3d_binding(binding_3d)


static func _prune_button_bindings() -> void:
	var dead_ids: Array[int] = []
	for btn_id in _button_bindings.keys():
		var binding: Dictionary = _button_bindings[btn_id] as Dictionary
		var btn: BaseButton = binding.get("button", null) as BaseButton
		if not is_instance_valid(btn) or btn.is_queued_for_deletion():
			dead_ids.append(int(btn_id))
	for btn_id in dead_ids:
		_button_bindings.erase(btn_id)


static func _prune_3d_bindings() -> void:
	var dead_ids: Array[int] = []
	for node_id in _bindings_3d.keys():
		var binding: Dictionary = _bindings_3d[node_id] as Dictionary
		var target_node: Node3D = binding.get("target", null) as Node3D
		if not is_instance_valid(target_node) or target_node.is_queued_for_deletion():
			dead_ids.append(int(node_id))
	for node_id in dead_ids:
		_bindings_3d.erase(node_id)


static func _sync_button_binding(binding: Dictionary) -> void:
	var button: BaseButton = binding.get("button", null) as BaseButton
	if not is_instance_valid(button) or button.is_queued_for_deletion():
		return

	var cooldown_id := str(binding.get("cooldown_id", ""))
	var time_left := get_time_left(cooldown_id)
	var duration := get_duration(cooldown_id)
	var active := time_left > 0.0 and duration > 0.0

	var overlay: Control = binding.get("overlay", null) as Control
	var bar: ProgressBar = binding.get("progress_bar", null) as ProgressBar
	var lbl: Label = binding.get("countdown_label", null) as Label

	if is_instance_valid(overlay):
		overlay.visible = active
		if active and button.get_child(0) != overlay:
			button.move_child(overlay, 0)

	if active:
		if is_instance_valid(bar):
			bar.visible = bool(binding.get("show_progress_bar", true))
			var fill_mode := str(binding.get("fill_mode", "drain"))
			bar.value = get_progress(cooldown_id) if fill_mode == "fill" else get_remaining_ratio(cooldown_id)
		if is_instance_valid(lbl):
			var show_cd := bool(binding.get("show_countdown", true))
			lbl.visible = show_cd
			if show_cd:
				var fmt := str(binding.get("countdown_format", "%ds"))
				lbl.text = fmt % ceili(time_left)

	if bool(binding.get("disable_while_cooling", true)):
		if button.disabled != active:
			button.disabled = active
			TextIcons.sync_control_visuals(button)


static func _sync_3d_binding(binding: Dictionary) -> void:
	var target_node: Node3D = binding.get("target", null) as Node3D
	if not is_instance_valid(target_node) or target_node.is_queued_for_deletion():
		return

	var cooldown_id := str(binding.get("cooldown_id", ""))
	var time_left := get_time_left(cooldown_id)
	var duration := get_duration(cooldown_id)
	var active := time_left > 0.0 and duration > 0.0
	var fill_mode := str(binding.get("fill_mode", "drain"))
	var ratio := get_progress(cooldown_id) if fill_mode == "fill" else get_remaining_ratio(cooldown_id)
	var show_progress := bool(binding.get("show_progress_bar", true))

	var cam: Camera3D = target_node.get_viewport().get_camera_3d() if target_node.is_inside_tree() else null

	for entry in binding.get("meshes", []):
		if not (entry is Dictionary):
			continue
		var mesh_inst: MeshInstance3D = entry.get("mesh", null) as MeshInstance3D
		var overlay_mat: ShaderMaterial = entry.get("overlay_mat", null) as ShaderMaterial
		if not is_instance_valid(mesh_inst) or not is_instance_valid(overlay_mat):
			continue
		if active:
			var prog_dir := Vector3.RIGHT
			if is_instance_valid(cam) and mesh_inst.is_inside_tree():
				var inv_basis := mesh_inst.global_transform.basis.inverse()
				var local_right := inv_basis * cam.global_transform.basis.x
				if local_right.length_squared() > 0.0001:
					prog_dir = local_right.normalized()
			var aabb: AABB = entry.get("aabb", AABB()) as AABB
			var min_proj := INF
			var max_proj := -INF
			for i in 8:
				var proj := aabb.get_endpoint(i).dot(prog_dir)
				min_proj = minf(min_proj, proj)
				max_proj = maxf(max_proj, proj)
			if min_proj >= max_proj:
				min_proj = -0.5
				max_proj = 0.5
			overlay_mat.set_shader_parameter("active", 1.0)
			overlay_mat.set_shader_parameter("show_progress", 1.0 if show_progress else 0.0)
			overlay_mat.set_shader_parameter("remaining_ratio", ratio)
			overlay_mat.set_shader_parameter("progress_dir", prog_dir)
			overlay_mat.set_shader_parameter("min_proj", min_proj)
			overlay_mat.set_shader_parameter("max_proj", max_proj)
			if mesh_inst.material_overlay != overlay_mat:
				mesh_inst.material_overlay = overlay_mat
		elif mesh_inst.material_overlay == overlay_mat:
			mesh_inst.material_overlay = null

	var lbl := binding.get("countdown_label", null) as Label3D
	if is_instance_valid(lbl):
		var show_cd := active and bool(binding.get("show_countdown", true))
		lbl.visible = show_cd
		if show_cd:
			var fmt := str(binding.get("countdown_format", "%ds"))
			lbl.text = fmt % ceili(time_left)
			var local_aabb: AABB = binding.get("local_aabb", AABB()) as AABB
			var center := local_aabb.get_center()
			var half_sz := local_aabb.size * 0.5
			var out_dir := Vector3.BACK
			if is_instance_valid(cam) and target_node.is_inside_tree():
				var world_center := target_node.global_transform * center
				var world_to_cam := (cam.global_position - world_center).normalized()
				var local_to_cam := (target_node.global_transform.basis.inverse() * world_to_cam)
				if local_to_cam.length_squared() > 0.0001:
					out_dir = local_to_cam.normalized()
			var push_dist := absf(out_dir.x) * half_sz.x + absf(out_dir.y) * half_sz.y + absf(out_dir.z) * half_sz.z + 0.02
			lbl.position = center + out_dir * push_dist


class CooldownRuntime extends Node:
	signal cooldown_started(cooldown_id: String, duration: float)
	signal cooldown_updated(cooldown_id: String, time_left: float, duration: float)
	signal cooldown_finished(cooldown_id: String)

	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS
		process_priority = -85

	func _process(delta: float) -> void:
		if CooldownManager._cooldowns.is_empty():
			return

		var tree := get_tree()
		var tree_paused := tree != null and tree.paused
		var night_paused := false
		if tree and tree.root:
			var gs := tree.root.get_node_or_null("GameState")
			if gs and "night_paused" in gs:
				night_paused = bool(gs.get("night_paused"))

		var finished_entries: Array[CooldownEntry] = []
		var keys: Array = CooldownManager._cooldowns.keys()
		for key in keys:
			if not CooldownManager._cooldowns.has(key):
				continue
			var entry: CooldownEntry = CooldownManager._cooldowns[key] as CooldownEntry
			if entry == null:
				CooldownManager._cooldowns.erase(key)
				continue
			if entry.paused:
				continue
			if entry.respect_tree_pause and tree_paused:
				continue
			if entry.respect_night_pause and night_paused:
				continue

			entry.time_left = maxf(0.0, entry.time_left - delta)
			if entry.time_left <= 0.0:
				finished_entries.append(entry)
			else:
				cooldown_updated.emit(entry.id, entry.time_left, entry.duration)
				CooldownManager._sync_bindings_for_id(entry.id)

		for entry in finished_entries:
			CooldownManager._cooldowns.erase(entry.id)
			CooldownManager._sync_bindings_for_id(entry.id)
			cooldown_finished.emit(entry.id)
			if entry.on_finished.is_valid():
				entry.on_finished.call()
