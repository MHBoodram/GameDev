class_name TooltipManager
extends RefCounted

const MAX_TOOLTIP_WIDTH := 300.0
const SHOW_DELAY := 0.30
const FADE_DURATION := 0.10
const TOOLTIP_LAYER := 206
const SHOW_META_BY_DEFAULT := false

const META_TOOLTIP_DATA := "_std_tooltip_data"
const META_TOOLTIP_SIG := "_std_tooltip_sig"
const META_SUBVP_BOUND := "_std_tooltip_subvp_bound"

static var _runtime: TooltipRuntime = null


static func install(host: Node) -> Node:
	if not is_instance_valid(host):
		return null
	var existing := host.get_node_or_null("TooltipRuntime")
	if is_instance_valid(existing):
		_runtime = existing as TooltipRuntime
		return existing
	var runtime := TooltipRuntime.new()
	runtime.name = "TooltipRuntime"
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


static func set_tooltip(ctrl: Control, body: String, title: String = "", meta: String = "") -> void:
	set_tooltip_data(ctrl, {
		"title": title,
		"meta": meta,
		"body": body,
	})


static func set_tooltip_data(ctrl: Control, data: Dictionary) -> void:
	if not is_instance_valid(ctrl):
		return
	_ensure_runtime()

	var clean := _normalize_data(data)
	if clean.is_empty():
		clear_tooltip(ctrl)
		return

	var sig := _compute_data_sig(clean)
	ctrl.set_meta(META_TOOLTIP_DATA, clean)
	ctrl.set_meta(META_TOOLTIP_SIG, sig)
	if "tooltip_text" in ctrl and ctrl.tooltip_text != "":
		ctrl.tooltip_text = ""

	if ctrl.is_inside_tree() and is_instance_valid(_runtime) and ctrl.get_viewport() != _runtime.get_viewport():
		_bind_subviewport_control(ctrl)

	if is_instance_valid(_runtime):
		_runtime.refresh_if_active_source(ctrl, clean, sig)


static func clear_tooltip(ctrl: Control) -> void:
	if not is_instance_valid(ctrl):
		return
	ctrl.remove_meta(META_TOOLTIP_DATA)
	ctrl.remove_meta(META_TOOLTIP_SIG)
	if "tooltip_text" in ctrl and ctrl.tooltip_text != "":
		ctrl.tooltip_text = ""
	if is_instance_valid(_runtime):
		_runtime.hide_source(ctrl)


static func adopt_native_tooltip(ctrl: Control) -> void:
	if not is_instance_valid(ctrl) or not ("tooltip_text" in ctrl):
		return
	var raw := ctrl.tooltip_text.strip_edges()
	if raw == "":
		return
	ctrl.tooltip_text = ""
	if ctrl.has_meta(META_TOOLTIP_DATA):
		return
	set_tooltip(ctrl, raw)


static func show_target_tooltip(target: Object, data: Variant) -> void:
	if not is_instance_valid(target):
		return
	_ensure_runtime()
	var dict_data: Dictionary = data if data is Dictionary else {"body": str(data)}
	var clean := _normalize_data(dict_data)
	if clean.is_empty():
		hide_target_tooltip(target)
		return
	if is_instance_valid(_runtime):
		_runtime.set_3d_target(target, clean, _compute_data_sig(clean))


static func hide_target_tooltip(target: Object = null) -> void:
	if not is_instance_valid(_runtime):
		return
	if target == null:
		_runtime.clear_3d_target()
	else:
		_runtime.hide_source(target)


static func hide_all() -> void:
	if is_instance_valid(_runtime):
		_runtime.reset_state()


static func _bind_subviewport_control(ctrl: Control) -> void:
	if ctrl.get_meta(META_SUBVP_BOUND, false):
		return
	ctrl.set_meta(META_SUBVP_BOUND, true)
	ctrl.mouse_entered.connect(func() -> void:
		if is_instance_valid(ctrl) and ctrl.has_meta(META_TOOLTIP_DATA):
			show_target_tooltip(ctrl, ctrl.get_meta(META_TOOLTIP_DATA))
	)
	ctrl.mouse_exited.connect(func() -> void:
		hide_target_tooltip(ctrl)
	)
	ctrl.tree_exiting.connect(func() -> void:
		hide_target_tooltip(ctrl)
	, CONNECT_ONE_SHOT)


static func _normalize_data(data: Dictionary) -> Dictionary:
	var title := str(data.get("title", "")).strip_edges()
	var meta := str(data.get("meta", "")).strip_edges()
	var body := str(data.get("body", "")).strip_edges()
	var show_meta := bool(data.get("show_meta", SHOW_META_BY_DEFAULT))
	if title == "" and body == "" and (not show_meta or meta == ""):
		return {}
	return {
		"title": title,
		"meta": meta,
		"show_meta": show_meta,
		"body": body,
	}


static func _compute_data_sig(data: Dictionary) -> String:
	return "%s|%s|%s|%s" % [
		str(data.get("title", "")),
		str(data.get("meta", "")),
		str(data.get("show_meta", false)),
		str(data.get("body", "")),
	]


static func get_shop_item_tooltip_data(item_id: String, item_type: String, _cost: int = 0, _stats: Node = null) -> Dictionary:
	var clean_type := item_type.strip_edges().to_lower()
	var clean_id := item_id.strip_edges()
	var lower_id := clean_id.to_lower()

	if clean_type == "upgrades":
		var upg := UpgradeRegistry.get_upgrade(clean_id)
		if upg != null:
			var body_str := upg.description.strip_edges()
			if body_str != "" and not body_str.ends_with(".") and not body_str.ends_with("!"):
				body_str += "."
			return {
				"title": upg.get_display_name(),
				"body": body_str,
			}

	if clean_type == "drinks":
		var title_str := clean_id.replace("_", " ").capitalize()
		return {
			"title": title_str,
			"body": "Unlocks %s on your shelf." % title_str,
		}

	if clean_type == "marketing":
		var sp := SpeciesRegistry.get_species(clean_id)
		var sp_name := sp.display_name if sp else clean_id.replace("_", " ").capitalize()
		return {
			"title": sp_name + " Marketing",
			"body": "Increase %s customer spawn rate." % sp_name,
		}

	match lower_id:
		"hand":
			return {
				"title": "Hand",
				"body": "Grab, pour, shake, and serve drinks.",
			}
		"knife":
			return {
				"title": "Knife",
				"body": "Draw blood, slice lemons and ice, split slimes, and make drinks spectral.",
			}
		"blood":
			return {
				"title": "Blood",
				"body": "Unlocks Blood on your shelf and Vampire customers.",
			}
		"fishing_rod":
			return {
				"title": "Fishing Rod",
				"body": "Equip for fishing interactions.",
			}
		"mag":
			return {
				"title": "Magnifying Glass",
				"body": "Inspect drinks or summon Tiny customers.",
			}
		"garnishes", "garnish":
			return {
				"title": "Garnishes",
				"body": "Unlocks lemons, herbs, olives, and cherries.",
			}
		"ice":
			return {
				"title": "Ice",
				"body": "Unlocks ice cubes and ice balls.",
			}
		_:
			var pretty_name := clean_id.replace("_", " ").capitalize()
			return {
				"title": pretty_name,
				"body": "Unlocks %s." % pretty_name,
			}


class TooltipRuntime extends Node:
	var _layer: CanvasLayer = null
	var _card: PanelContainer = null
	var _vbox: VBoxContainer = null
	var _header_box: VBoxContainer = null
	var _title_label: Label = null
	var _meta_label: Label = null
	var _body_label: Label = null

	var _tracked_popups: Array[Popup] = []
	var _current_source: Object = null
	var _current_sig: String = ""
	var _current_data: Dictionary = {}
	var _3d_target: Object = null
	var _3d_sig: String = ""
	var _3d_data: Dictionary = {}
	var _hover_elapsed: float = 0.0
	var _is_shown: bool = false
	var _fade_tween: Tween = null

	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS
		process_priority = -65
		_build_ui()
		var tree := get_tree()
		if tree:
			if not tree.node_added.is_connected(_on_node_added):
				tree.node_added.connect(_on_node_added)
			if tree.root:
				_scan_existing(tree.root)

	func _build_ui() -> void:
		_layer = CanvasLayer.new()
		_layer.name = "TooltipLayer"
		_layer.layer = TOOLTIP_LAYER
		_layer.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(_layer)

		_card = PanelContainer.new()
		_card.name = "TooltipCard"
		_card.visible = false
		_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_card.set_meta("ink_paper_ignore", true)
		_card.add_theme_stylebox_override("panel", InkTheme.make_box_style("paper", true, Vector4(10.0, 6.0, 10.0, 6.0)))
		_layer.add_child(_card)

		_vbox = VBoxContainer.new()
		_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_vbox.add_theme_constant_override("separation", 2)
		_card.add_child(_vbox)

		_header_box = VBoxContainer.new()
		_header_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_header_box.add_theme_constant_override("separation", 1)
		_vbox.add_child(_header_box)

		var font := InkTheme.get_font()
		_title_label = _make_label(22, InkTheme.INK_SEPIA_TITLE, font)
		_header_box.add_child(_title_label)

		_meta_label = _make_label(18, InkTheme.INK_SOFT, font)
		_meta_label.visible = false
		_header_box.add_child(_meta_label)

		_body_label = _make_label(20, InkTheme.INK_DARK, font)
		_vbox.add_child(_body_label)

	func _make_label(font_size: int, font_color: Color, font: Font) -> Label:
		var lbl := Label.new()
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lbl.set_meta("ink_paper_ignore", true)
		lbl.add_theme_font_override("font", font)
		lbl.add_theme_font_size_override("font_size", font_size)
		lbl.add_theme_color_override("font_color", font_color)
		lbl.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.0))
		lbl.add_theme_constant_override("outline_size", 0)
		lbl.add_theme_constant_override("line_separation", 2)
		return lbl

	func _scan_existing(root: Node) -> void:
		_on_node_added(root)
		for child in root.get_children():
			_scan_existing(child)

	func _on_node_added(node: Node) -> void:
		if not is_instance_valid(node):
			return
		if node is Popup:
			_tracked_popups.append(node as Popup)
			return
		if node is Control:
			var ctrl := node as Control
			if ctrl.has_meta("ink_paper_ignore"):
				return
			if "tooltip_text" in ctrl and ctrl.tooltip_text != "":
				call_deferred("_adopt_deferred", ctrl)

	func _adopt_deferred(ctrl: Control) -> void:
		if is_instance_valid(ctrl):
			TooltipManager.adopt_native_tooltip(ctrl)

	func set_3d_target(target: Object, data: Dictionary, sig: String) -> void:
		_3d_target = target
		_3d_data = data
		_3d_sig = sig

	func clear_3d_target() -> void:
		_3d_target = null
		_3d_data = {}
		_3d_sig = ""

	func refresh_if_active_source(source: Object, data: Dictionary, sig: String) -> void:
		if _3d_target == source:
			_3d_data = data
			_3d_sig = sig
		if _current_source == source:
			_current_data = data
			if _current_sig != sig:
				_current_sig = sig
				if _is_shown:
					_apply_card_content(_current_data)
					_position_tooltip()

	func hide_source(source: Object) -> void:
		if _3d_target == source:
			clear_3d_target()
		if _current_source == source:
			_clear_active()

	func reset_state() -> void:
		clear_3d_target()
		_clear_active()

	func _input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.is_pressed():
			_hover_elapsed = 0.0
			_hide_card()

	func _process(delta: float) -> void:
		if _is_globally_blocked():
			_clear_active()
			return

		var tree := get_tree()
		var paused := tree != null and tree.paused
		var unscaled_delta := delta / maxf(Engine.time_scale, 0.0001)

		var target_source: Object = null
		var target_data: Dictionary = {}
		var target_sig: String = ""

		var vp := get_viewport()
		var hovered_ctrl := vp.gui_get_hovered_control() if is_instance_valid(vp) else null
		if is_instance_valid(hovered_ctrl) and hovered_ctrl.is_visible_in_tree() and (not paused or hovered_ctrl.can_process()):
			var found := _find_control_tooltip(hovered_ctrl)
			if not found.is_empty():
				target_source = found["node"]
				target_data = found["data"]
				target_sig = found["sig"]

		if target_source == null and not paused and _is_3d_target_valid():
			target_source = _3d_target
			target_data = _3d_data
			target_sig = _3d_sig

		if target_source == null:
			_clear_active()
			return

		if target_sig != _current_sig:
			_current_source = target_source
			_current_sig = target_sig
			_current_data = target_data
			_hover_elapsed = 0.0
			_hide_card()
		else:
			_current_source = target_source
			_current_data = target_data

		if not _is_shown:
			_hover_elapsed += unscaled_delta
			if _hover_elapsed >= SHOW_DELAY:
				_show_card()
		else:
			_position_tooltip()

	func _is_3d_target_valid() -> bool:
		if not is_instance_valid(_3d_target):
			clear_3d_target()
			return false
		if GameState and GameState.is_dialogue_open:
			return false
		if _3d_target is Node:
			var n := _3d_target as Node
			if not n.is_inside_tree():
				clear_3d_target()
				return false
			if n is CanvasItem and not (n as CanvasItem).is_visible_in_tree():
				return false
			if n is Node3D and not (n as Node3D).is_visible_in_tree():
				return false
			if "is_interactable" in n and not bool(n.get("is_interactable")):
				return false
		return true

	func _is_globally_blocked() -> bool:
		if SettingState and SettingState.waiting_keybind:
			return true
		if Ingredients.active_dragging_item != null:
			return true
		if ShakerMinigame.active or PourStreamVisual.is_pour_session_active():
			return true
		if GameState:
			if GameState.minigame_host and GameState.minigame_host.is_minigame_active:
				return true
			if is_instance_valid(GameState.gameplay_ui):
				var tc := GameState.gameplay_ui.get_node_or_null("ToolCircle") as Control
				if is_instance_valid(tc) and tc.visible:
					return true
		if _has_visible_popup():
			return true
		return false

	func _has_visible_popup() -> bool:
		for i in range(_tracked_popups.size() - 1, -1, -1):
			var p := _tracked_popups[i]
			if not is_instance_valid(p) or p.is_queued_for_deletion():
				_tracked_popups.remove_at(i)
			elif p.visible:
				return true
		return false

	func _find_control_tooltip(hovered: Control) -> Dictionary:
		var cur: Node = hovered
		while cur is Control:
			var c := cur as Control
			if not c.is_visible_in_tree():
				break
			if c is OptionButton and (c as OptionButton).get_popup().visible:
				return {}
			if "tooltip_text" in c and c.tooltip_text != "":
				TooltipManager.adopt_native_tooltip(c)
			if c.has_meta(META_TOOLTIP_DATA):
				var data: Dictionary = c.get_meta(META_TOOLTIP_DATA) as Dictionary
				var sig := str(c.get_meta(META_TOOLTIP_SIG, ""))
				return {
					"node": c,
					"data": data,
					"sig": sig,
				}
			if c != hovered and hovered is BaseButton:
				break
			cur = cur.get_parent()
		return {}

	func _show_card() -> void:
		if _current_data.is_empty():
			return
		_apply_card_content(_current_data)
		_is_shown = true
		_card.visible = true
		_position_tooltip()
		if _fade_tween and _fade_tween.is_valid():
			_fade_tween.kill()
		_card.modulate.a = 0.0
		_fade_tween = _card.create_tween()
		_fade_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_fade_tween.set_trans(Tween.TRANS_QUAD)
		_fade_tween.set_ease(Tween.EASE_OUT)
		_fade_tween.tween_property(_card, "modulate:a", 1.0, FADE_DURATION)

	func _hide_card() -> void:
		if _fade_tween and _fade_tween.is_valid():
			_fade_tween.kill()
			_fade_tween = null
		_is_shown = false
		if is_instance_valid(_card):
			_card.visible = false
			_card.modulate.a = 1.0

	func _clear_active() -> void:
		_current_source = null
		_current_sig = ""
		_current_data = {}
		_hover_elapsed = 0.0
		_hide_card()

	func _apply_card_content(data: Dictionary) -> void:
		var title_text := str(data.get("title", "")).strip_edges()
		var meta_text := str(data.get("meta", "")).strip_edges()
		var show_meta := bool(data.get("show_meta", SHOW_META_BY_DEFAULT)) and meta_text != ""
		var body_text := str(data.get("body", "")).strip_edges()
		var has_header := title_text != "" or show_meta

		_header_box.visible = has_header

		_title_label.visible = title_text != ""
		_set_wrapped_label_text(_title_label, title_text, 22, MAX_TOOLTIP_WIDTH)

		_meta_label.visible = show_meta
		_set_wrapped_label_text(_meta_label, meta_text if show_meta else "", 18, MAX_TOOLTIP_WIDTH)

		_body_label.visible = body_text != ""
		_set_wrapped_label_text(_body_label, body_text, 20, MAX_TOOLTIP_WIDTH)

		_card.reset_size()
		_card.size = _card.get_combined_minimum_size()

	func _set_wrapped_label_text(lbl: Label, text_val: String, font_size: int, max_width: float) -> void:
		TextIcons.apply_to_control(lbl, "")
		lbl.custom_minimum_size = Vector2.ZERO
		lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
		lbl.size = Vector2.ZERO
		if text_val == "":
			lbl.text = ""
			return

		var font := InkTheme.get_font()
		var icon_h := TextIcons.get_default_icon_height(font, font_size)
		var single_sz := TextIcons._measure_text_size(text_val, font, font_size, 2.0, 0.0, icon_h)
		if single_sz.x > max_width:
			lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			lbl.custom_minimum_size = Vector2(max_width, 0.0)
			lbl.size = Vector2(max_width, 0.0)
		TextIcons.apply_to_control(lbl, text_val)

	func _position_tooltip() -> void:
		if not is_instance_valid(_card) or not _card.visible:
			return
		var vp := get_viewport()
		if not is_instance_valid(vp):
			return
		var vp_size := vp.get_visible_rect().size
		if vp_size.x <= 1.0 or vp_size.y <= 1.0:
			vp_size = Vector2(1280.0, 720.0)

		var card_size := _card.get_combined_minimum_size()
		_card.size = card_size
		var mouse_pos := vp.get_mouse_position()
		var margin := 12.0

		var pos := mouse_pos + Vector2(18.0, 22.0)
		if pos.x + card_size.x > vp_size.x - margin:
			pos.x = mouse_pos.x - card_size.x - 16.0
		if pos.y + card_size.y > vp_size.y - margin:
			pos.y = mouse_pos.y - card_size.y - 14.0

		pos.x = clampf(pos.x, margin, maxf(margin, vp_size.x - card_size.x - margin))
		pos.y = clampf(pos.y, margin, maxf(margin, vp_size.y - card_size.y - margin))
		_card.position = pos
