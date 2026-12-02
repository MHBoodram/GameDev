@tool
class_name UpgradeMarkers
extends Node3D

@export var marker_offset: Vector3 = Vector3(0.0, -0.4, 0.0)
@export var snap_to_lights: bool = true:
	set(value):
		snap_to_lights = value
		if value and is_inside_tree():
			align_markers_to_lights()

var _light_rx: RegEx = null


func _ready() -> void:
	if snap_to_lights:
		call_deferred("align_markers_to_lights")


func _get_light_regex() -> RegEx:
	if _light_rx == null:
		_light_rx = RegEx.new()
		_light_rx.compile("^light\\s*(\\d+)(?:\\.\\d+)?$")
	return _light_rx


func _extract_light_index(node_name: String) -> int:
	var norm := node_name.to_lower().replace("_", " ").strip_edges()
	var m := _get_light_regex().search(norm)
	if m != null:
		return m.get_string(1).to_int()
	return -1


func _find_light_nodes() -> Dictionary:
	var found: Dictionary = {}
	var search_root: Node = get_parent()
	if not is_instance_valid(search_root):
		return found

	for child in search_root.find_children("*", "Node3D", true, false):
		if not (child is Node3D):
			continue
		var node3d := child as Node3D
		var idx := _extract_light_index(node3d.name)
		if idx <= 0:
			continue
		if not found.has(idx) or node3d is Light3D:
			found[idx] = node3d
	return found


func align_markers_to_lights() -> void:
	if not is_inside_tree():
		return
	var lights := _find_light_nodes()
	if lights.is_empty():
		return

	var aligned_any := false
	for child in get_children():
		if not (child is Marker3D):
			continue
		var marker := child as Marker3D
		if not marker.name.begins_with("Marker"):
			continue
		var suffix := marker.name.substr(6)
		if not suffix.is_valid_int():
			continue
		var idx := suffix.to_int()
		if lights.has(idx):
			var light_node := lights[idx] as Node3D
			if is_instance_valid(light_node) and light_node.is_inside_tree():
				marker.global_position = light_node.global_position + marker_offset
				aligned_any = true

	if aligned_any:
		snap_to_lights = false