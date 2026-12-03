# Auto discovers all SpeciesBase scripts in NPC/Species character scripts in NPC/Characters and modifiers in NPC/Modifiers
# Just drop a new gd file into those folders and it registers automatically for spawning scoring and tool hooks
class_name NPCRegistry
extends RefCounted

const SPECIES_DIR := "res://NPC/Species" # folder scanned for species template classes
const CHARACTERS_DIR := "res://NPC/Characters" # folder scanned for playable character classes
const MODIFIERS_DIR := "res://NPC/Modifiers" # folder scanned for customer modifiers
const TINY_SPAWN_COOLDOWN_ID := "mag_spawn_tiny"
const TINY_SPAWN_COOLDOWN_SECONDS := 15.0
const FISH_SPAWN_COOLDOWN_ID := "fishing_rod_spawn_fish"
const FISH_SPAWN_COOLDOWN_SECONDS := 15.0

static var _initialized: bool = false
static var _species_by_id: Dictionary = {} # species_id to template instance
static var _ordered_species: Array[SpeciesBase] = []
static var _characters_by_id: Dictionary = {} # npc_id to character instance
static var _ordered_characters: Array[SpeciesBase] = []
static var _characters_by_resource_path: Dictionary = {} # tres path lookup cache
static var _wrapped_resource_cache: Dictionary = {}
static var _modifiers_by_id: Dictionary = {} # modifier_id to prototype instance
static var _ordered_modifiers: Array[ModifierBase] = []

# Scans species characters and modifiers folders once and sorts them by sort_order
static func ensure_loaded() -> void:
	if _initialized:
		return
	_initialized = true
	_species_by_id.clear()
	_ordered_species.clear()
	_characters_by_id.clear()
	_ordered_characters.clear()
	_characters_by_resource_path.clear()
	_modifiers_by_id.clear()
	_ordered_modifiers.clear()

	var loaded_species: Array[SpeciesBase] = []
	for sp_path in _discover_scripts(SPECIES_DIR, ["species_base.gd", "species_registry.gd"]):
		var sp_res = load(sp_path)
		if sp_res is GDScript and sp_res.can_instantiate():
			var sp_inst = sp_res.new()
			if sp_inst is SpeciesBase and (sp_inst as SpeciesBase).is_species_template():
				var sp_def := sp_inst as SpeciesBase
				var sp_key := sp_def.get_species_id()
				if sp_key != "" and not _species_by_id.has(sp_key):
					_species_by_id[sp_key] = sp_def
					loaded_species.append(sp_def)

	loaded_species.sort_custom(func(a: SpeciesBase, b: SpeciesBase) -> bool:
		if a.species_sort_order != b.species_sort_order:
			return a.species_sort_order < b.species_sort_order
		return a.get_species_id() < b.get_species_id()
	)
	_ordered_species = loaded_species

	var loaded: Array[SpeciesBase] = []
	for script_path in _discover_scripts(CHARACTERS_DIR, ["npc_character_base.gd", "npc_registry.gd"]):
		var res = load(script_path)
		if res is GDScript and res.can_instantiate():
			var inst = res.new()
			if inst is SpeciesBase:
				var char_def := inst as SpeciesBase
				var key := char_def.npc_id.to_lower().strip_edges()
				if key == "":
					key = script_path.get_file().get_basename().to_lower()
					char_def.npc_id = key
				if not _characters_by_id.has(key):
					_characters_by_id[key] = char_def
					loaded.append(char_def)
					if char_def.npc_resource_path != "":
						_characters_by_resource_path[char_def.npc_resource_path] = char_def

	loaded.sort_custom(func(a: SpeciesBase, b: SpeciesBase) -> bool:
		if a.sort_order != b.sort_order:
			return a.sort_order < b.sort_order
		return a.npc_id < b.npc_id
	)
	_ordered_characters = loaded

	var loaded_mods: Array[ModifierBase] = []
	for mod_path in _discover_scripts(MODIFIERS_DIR, ["modifier_base.gd", "modifier_registry.gd"]):
		var mod_res = load(mod_path)
		if mod_res is GDScript and mod_res.can_instantiate():
			var mod_inst = mod_res.new()
			if mod_inst is ModifierBase:
				var mod_def := mod_inst as ModifierBase
				var mod_key := mod_def.modifier_id.to_upper().strip_edges()
				if mod_key != "" and mod_key != "NONE" and not _modifiers_by_id.has(mod_key):
					_modifiers_by_id[mod_key] = mod_def
					loaded_mods.append(mod_def)

	loaded_mods.sort_custom(func(a: ModifierBase, b: ModifierBase) -> bool:
		if a.sort_order != b.sort_order:
			return a.sort_order < b.sort_order
		return a.modifier_id < b.modifier_id
	)
	_ordered_modifiers = loaded_mods

static func reload() -> void:
	_initialized = false
	_wrapped_resource_cache.clear()
	ensure_loaded()

static func _discover_scripts(dir_path: String, excluded_files: Array[String]) -> Array[String]:
	var found: Array[String] = []
	var filenames: PackedStringArray = PackedStringArray()

	if ResourceLoader.has_method("list_directory"):
		filenames = ResourceLoader.list_directory(dir_path)

	if filenames.is_empty():
		var dir := DirAccess.open(dir_path)
		if dir:
			dir.list_dir_begin()
			var entry := dir.get_next()
			while entry != "":
				if not dir.current_is_dir():
					filenames.append(entry)
				entry = dir.get_next()
			dir.list_dir_end()

	for raw_name in filenames:
		var clean_name := raw_name
		if clean_name.ends_with(".remap"):
			clean_name = clean_name.trim_suffix(".remap")
		if clean_name.ends_with(".gdc"):
			clean_name = clean_name.trim_suffix(".gdc") + ".gd"
		if not clean_name.ends_with(".gd"):
			continue
		if excluded_files.has(clean_name):
			continue
		var full_path := dir_path + "/" + clean_name
		if not found.has(full_path):
			found.append(full_path)

	return found

static func get_all_species() -> Array[SpeciesBase]:
	ensure_loaded()
	var list: Array[SpeciesBase] = []
	list.assign(_ordered_species)
	return list

static func get_species(species_name: String) -> SpeciesBase:
	ensure_loaded()
	var key := species_name.to_upper().strip_edges()
	if key == "":
		return null
	if _species_by_id.has(key):
		return _species_by_id[key] as SpeciesBase
	for sp in _ordered_species:
		if sp.get_species_display_name().to_upper() == key:
			return sp
	return null

static func get_species_id_for(id_or_name: String) -> String:
	var clean := id_or_name.strip_edges()
	if clean == "":
		return ""
	var ch := get_character(clean)
	if ch != null:
		return ch.get_species_id()
	var sp := get_species(clean)
	if sp != null:
		return sp.get_species_id()
	return ""

static func get_all_characters() -> Array[SpeciesBase]:
	ensure_loaded()
	var list: Array[SpeciesBase] = []
	list.assign(_ordered_characters)
	return list

static func get_character(id_or_name: String) -> SpeciesBase:
	ensure_loaded()
	var key := id_or_name.to_lower().strip_edges()
	if key == "":
		return null
	if _characters_by_id.has(key):
		return (_characters_by_id[key] as SpeciesBase).create_instance()
	for ch in _ordered_characters:
		if ch.display_name.to_lower().strip_edges() == key:
			return ch.create_instance()
	return null

static func get_character_or_default(id_or_name: String) -> SpeciesBase:
	var ch := get_character(id_or_name)
	if ch != null:
		return ch
	ch = get_character("scott")
	if ch != null:
		return ch
	return _ordered_characters[0].create_instance() if not _ordered_characters.is_empty() else SpeciesBase.new()

static func get_reputation_species_list() -> Array[Dictionary]:
	ensure_loaded()
	var list: Array[Dictionary] = []
	var seen: Dictionary = {}
	for sp in _ordered_species:
		if not sp.can_have_reputation:
			continue
		var sid := sp.get_species_id()
		if seen.has(sid):
			continue
		seen[sid] = true
		list.append({
			"species_id": sid,
			"display_name": sp.get_species_display_name(),
			"icon_key": sid.to_lower(),
			"icon_texture": sp.get_icon_texture(),
			"logo_frame": sp.get_effective_logo_frame(),
			"sort_order": sp.species_sort_order,
		})
	for ch in _ordered_characters:
		if not ch.can_have_reputation:
			continue
		var sid := ch.get_species_id()
		if seen.has(sid):
			continue
		seen[sid] = true
		list.append({
			"species_id": sid,
			"display_name": ch.get_species_display_name(),
			"icon_key": sid.to_lower(),
			"icon_texture": ch.get_icon_texture(),
			"logo_frame": ch.get_effective_logo_frame(),
			"sort_order": ch.species_sort_order,
		})
	return list

static func get_species_info(species_or_character: String) -> Dictionary:
	ensure_loaded()
	var clean := species_or_character.strip_edges()
	var upper := clean.to_upper()
	var lower := clean.to_lower()
	if clean == "":
		return {}

	var species_list := get_reputation_species_list()
	for entry in species_list:
		if str(entry["species_id"]).to_upper() == upper or str(entry["display_name"]).to_lower() == lower:
			return entry

	var ch := get_character(clean)
	if ch != null:
		var ch_sid := ch.get_species_id()
		for entry in species_list:
			if str(entry["species_id"]) == ch_sid:
				return entry
		return {
			"species_id": ch_sid,
			"display_name": ch.get_species_display_name(),
			"icon_key": ch_sid.to_lower(),
			"logo_frame": ch.get_effective_logo_frame(),
			"sort_order": ch.species_sort_order,
		}

	var sp := get_species(clean)
	if sp != null:
		var sp_id := sp.get_species_id()
		for entry in species_list:
			if str(entry["species_id"]) == sp_id:
				return entry
		return {
			"species_id": sp_id,
			"display_name": sp.get_species_display_name(),
			"icon_key": sp_id.to_lower(),
			"logo_frame": sp.get_effective_logo_frame(),
			"sort_order": sp.species_sort_order,
		}

	return {}

static func get_species_info_or_default(species_or_character: String) -> Dictionary:
	var info := get_species_info(species_or_character)
	if not info.is_empty():
		return info
	var species_list := get_reputation_species_list()
	if not species_list.is_empty():
		return species_list[0]
	return {
		"species_id": "HUMAN",
		"display_name": "Human",
		"icon_key": "human",
		"logo_frame": 10,
		"sort_order": 1,
	}

static func is_species_unlocked(species_id_or_name: String, stats: Node = null) -> bool:
	ensure_loaded()
	var info := get_species_info(species_id_or_name)
	var sid := str(info.get("species_id", species_id_or_name.to_upper().strip_edges()))
	var found_character := false
	for ch in _ordered_characters:
		if ch.can_have_reputation and ch.get_species_id() == sid:
			found_character = true
			if ch.is_unlocked(stats):
				return true
	if not found_character:
		var sp := get_species(sid)
		if sp != null:
			return sp.is_unlocked(stats)
	return false

# Builds the weighted random customer pool filtered by night unlocks and seated exclusions
static func get_spawnable_character_weights(stats: Node = null, excluded_ids: Array[String] = []) -> Array[Dictionary]:
	ensure_loaded()
	var current_night := GameState.night if GameState else 1
	var excluded_lower: Array[String] = []
	for eid in excluded_ids:
		var clean := str(eid).to_lower().strip_edges()
		if clean != "":
			excluded_lower.append(clean)

	var entries: Array[Dictionary] = []
	for ch in _ordered_characters:
		var cid := ch.npc_id.to_lower().strip_edges()
		if excluded_lower.has(cid):
			continue
		if ch.can_spawn_on_night(current_night, stats):
			var w: float = maxf(0.0, ch.get_spawn_weight(stats))
			if w > 0.0:
				entries.append({"character": ch.create_instance(), "weight": w})
	return entries

# Matches a tres NPC resource back to its character script or wraps it in a SpeciesBase
static func from_npc_resource(npc_res: NPC) -> SpeciesBase:
	ensure_loaded()
	if npc_res == null:
		return get_character_or_default("scott")

	if npc_res.has_meta("npc_id"):
		var meta_id := str(npc_res.get_meta("npc_id")).strip_edges()
		if meta_id != "":
			var by_meta := get_character(meta_id)
			if by_meta != null:
				return by_meta

	if "npc_id" in npc_res and str(npc_res.get("npc_id")).strip_edges() != "":
		var existing := get_character(str(npc_res.get("npc_id")))
		if existing != null:
			return existing

	var res_path := npc_res.resource_path
	if res_path != "" and _characters_by_resource_path.has(res_path):
		return (_characters_by_resource_path[res_path] as SpeciesBase).create_instance()

	if npc_res.npc_name.strip_edges() != "":
		var by_name := get_character(npc_res.npc_name)
		if by_name != null:
			return by_name

	var cache_key := res_path if res_path != "" else str(npc_res.get_instance_id())
	if _wrapped_resource_cache.has(cache_key):
		return (_wrapped_resource_cache[cache_key] as SpeciesBase).create_instance()

	var base_sp := get_species(npc_res.race)
	var ch: SpeciesBase = base_sp.create_instance() if base_sp != null else SpeciesBase.new()
	ch.npc_id = str(npc_res.get("npc_id")) if ("npc_id" in npc_res and str(npc_res.get("npc_id")) != "") else (res_path.get_file().get_basename().to_lower() if res_path != "" else "resource_npc")
	ch.species_id = npc_res.race.to_upper().strip_edges() if npc_res.race.strip_edges() != "" else ch.species_id
	ch.display_name = npc_res.npc_name if npc_res.npc_name != "" else ch.npc_id.capitalize()
	ch.is_named = npc_res.is_named
	ch.sprite_sheet = npc_res.sprite_sheet
	ch.hframes = npc_res.hframe
	ch.vframes = int(npc_res.get("vframe")) if "vframe" in npc_res and int(npc_res.get("vframe")) > 0 else 1
	ch.dialogue_resource = npc_res.dialogue_resource
	ch.patience_time = npc_res.patience_time
	if "is_ghost" in npc_res:
		ch.is_ghost = bool(npc_res.get("is_ghost"))
	if "use_ghost_overlay" in npc_res:
		ch.use_ghost_overlay = bool(npc_res.get("use_ghost_overlay"))
	if npc_res.expressions is Dictionary:
		ch.expressions = npc_res.expressions.duplicate(true)
	if "icon_texture" in npc_res and npc_res.get("icon_texture") is Texture2D:
		ch.icon_texture = npc_res.get("icon_texture") as Texture2D
	if "logo_frame" in npc_res:
		ch.logo_frame = int(npc_res.get("logo_frame"))
	if "npc_scale" in npc_res and npc_res.get("npc_scale") is Vector3:
		ch.npc_scale = npc_res.get("npc_scale") as Vector3
	if "seat_y_offset" in npc_res:
		ch.seat_y_offset = float(npc_res.get("seat_y_offset"))
	if res_path != "":
		ch.npc_resource_path = res_path
		_wrapped_resource_cache[cache_key] = ch
	return ch

# Collects and sorts all character story appearances matching a night and NightPhase
static func get_scheduled_appearances(night: int, phase: int, stats: Node = null) -> Array[Dictionary]:
	ensure_loaded()
	var result: Array[Dictionary] = []
	for ch in _ordered_characters:
		var entries := ch.get_appearances_for(night, phase, stats)
		for entry in entries:
			entry["character"] = ch.create_instance()
			result.append(entry)

	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var opts_a: Dictionary = a.get("options", {})
		var opts_b: Dictionary = b.get("options", {})
		var prio_a := int(opts_a.get("priority", 0))
		var prio_b := int(opts_b.get("priority", 0))
		if prio_a != prio_b:
			return prio_a > prio_b
		var time_a := float(a.get("trigger_time", 0.0))
		var time_b := float(b.get("trigger_time", 0.0))
		if not is_equal_approx(time_a, time_b):
			return time_a < time_b
		var sort_a := int(opts_a.get("sort_order", (a["character"] as SpeciesBase).sort_order))
		var sort_b := int(opts_b.get("sort_order", (b["character"] as SpeciesBase).sort_order))
		return sort_a < sort_b
	)
	return result

static func get_all_modifiers() -> Array[ModifierBase]:
	ensure_loaded()
	var list: Array[ModifierBase] = []
	list.assign(_ordered_modifiers)
	return list

static func get_modifier(mod_name: String) -> ModifierBase:
	ensure_loaded()
	var key := mod_name.to_upper().strip_edges()
	if _modifiers_by_id.has(key):
		return _modifiers_by_id[key] as ModifierBase
	for mod in _ordered_modifiers:
		if mod.display_name.to_upper() == key:
			return mod
	return null

# Rolls an eligible modifier such as Ghost when a customer spawns
static func roll_modifier(character_id: String, is_unique: bool = false, stats: Node = null, char_def: SpeciesBase = null) -> ModifierBase:
	ensure_loaded()
	var resolved_ch := char_def if is_instance_valid(char_def) else get_character(character_id)
	if resolved_ch != null and resolved_ch.is_ghost:
		var ghost_proto := get_modifier("GHOST")
		return ghost_proto.create_instance() if ghost_proto != null else GhostModifier.new()
	if is_unique:
		return ModifierBase.new()
	for proto in _ordered_modifiers:
		if proto.can_apply_to_character(character_id, is_unique, stats):
			var chance := clampf(proto.get_spawn_chance(character_id, stats), 0.0, 1.0)
			if chance > 0.0 and randf() < chance:
				return proto.create_instance()
	return ModifierBase.new()

static func create_modifier_for_character(mod_name: String, character_id: String, is_unique: bool = false, stats: Node = null, char_def: SpeciesBase = null) -> ModifierBase:
	ensure_loaded()
	var proto := get_modifier(mod_name)
	if proto == null:
		return ModifierBase.new()
	var resolved_ch := char_def if is_instance_valid(char_def) else get_character(character_id)
	if proto.modifier_id == "GHOST" and resolved_ch != null and resolved_ch.is_ghost:
		return proto.create_instance()
	if proto.can_apply_to_character(character_id, is_unique, stats):
		return proto.create_instance()
	return ModifierBase.new()

static func clear_npc_visuals(npc: Sprite3D) -> void:
	ensure_loaded()
	for proto in _ordered_modifiers:
		proto.on_npc_clear(npc)
	for ch in _ordered_characters:
		ch.on_npc_clear(npc)

# Runs species character and modifier drink scoring overrides after base DrinkScorer math
static func apply_drink_scoring_hooks(served: DrinkMix, wanted: DrinkOrder, score_data: Dictionary) -> void:
	ensure_loaded()
	for sp in _ordered_species:
		sp.on_score_drink_global(served, wanted, score_data)
	for ch in _ordered_characters:
		ch.on_score_drink_global(served, wanted, score_data)
	if wanted and wanted.character_id != "":
		var target_ch := get_character(wanted.character_id)
		if target_ch:
			target_ch.on_score_drink(served, wanted, score_data)
		elif wanted.species_id != "":
			var target_sp := get_species(wanted.species_id)
			if target_sp:
				target_sp.on_score_drink(served, wanted, score_data)
	elif wanted and wanted.species_id != "":
		var target_sp := get_species(wanted.species_id)
		if target_sp:
			target_sp.on_score_drink(served, wanted, score_data)
	for proto in _ordered_modifiers:
		proto.on_score_drink_global(served, wanted, score_data)

static func get_glass_resource_multiplier(glass: Area3D, liquid_id: String = "") -> float:
	ensure_loaded()
	var ch_mult := 1.0
	for ch in _ordered_characters:
		ch_mult *= ch.get_glass_resource_multiplier(glass, liquid_id)
	var mod_mult := 1.0
	for proto in _ordered_modifiers:
		mod_mult *= proto.get_glass_resource_multiplier(glass, liquid_id)
	return maxf(0.05, maxf(0.05, ch_mult) * maxf(0.05, mod_mult))

static func handle_counter_edge_tool(tool_id: String, player: Node3D, main_node: Node3D) -> bool:
	ensure_loaded()
	var normalized_tool := tool_id.to_lower().strip_edges()
	for ch in _ordered_characters:
		if ch.on_tool_counter_action(normalized_tool, player, main_node):
			return true
	for proto in _ordered_modifiers:
		if proto.on_tool_counter_action(normalized_tool, player, main_node):
			return true
	return false

# Routes empty world tool clicks such as Mag summoning Tiny or Fishing_Rod summoning Fish
static func handle_world_tool_click(tool_id: String, player: Node3D) -> bool:
	ensure_loaded()
	var normalized_tool := tool_id.to_lower().strip_edges()
	if normalized_tool == "mag":
		return _handle_mag_summon()
	if normalized_tool == "fishing_rod":
		return _handle_fishing_rod_summon(player)
	for ch in _ordered_characters:
		if ch.on_tool_world_click(normalized_tool, player):
			return true
	return false

static func _get_player_stats() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree and tree.root:
		return tree.root.get_node_or_null("PlayerStats")
	return null

static func _get_summonable_tiny_candidates(stats: Node = null) -> Array[SpeciesBase]:
	var candidates: Array[SpeciesBase] = []
	if not GameState or not GameState.seat_manager:
		return candidates
	var seated_ids := GameState.seat_manager.get_seated_character_ids()
	for ch in _ordered_characters:
		if not ch.is_tiny_summonable:
			continue
		if not ch.is_unlocked(stats):
			continue
		if seated_ids.has(ch.npc_id.to_lower().strip_edges()):
			continue
		candidates.append(ch)
	return candidates

static func _spawn_summoned_tiny_at_seat(seat_number: int, stats: Node = null) -> Base_NPC:
	if not GameState or not GameState.seat_manager:
		return null
	if GameState.night_manager and GameState.night_manager.is_shift_ended:
		GameState.seat_manager.release_seat(seat_number)
		return null

	var candidates := _get_summonable_tiny_candidates(stats)
	if candidates.is_empty():
		GameState.seat_manager.release_seat(seat_number)
		return null

	var chosen := candidates.pick_random() as SpeciesBase
	var spawned := GameState.seat_manager.spawn_reserved_customer_at_seat(
		seat_number,
		chosen.build_runtime_npc_resource(),
		chosen.get_effective_patience()
	)
	if is_instance_valid(spawned):
		CooldownManager.start(TINY_SPAWN_COOLDOWN_ID, TINY_SPAWN_COOLDOWN_SECONDS, {
			"group": "shift",
			"respect_night_pause": true,
		})
	else:
		GameState.seat_manager.release_seat(seat_number)
	return spawned

static func _handle_mag_summon() -> bool:
	var stats := _get_player_stats()
	if stats and not stats.is_tool_unlocked("mag"):
		return false
	if CooldownManager.is_on_cooldown(TINY_SPAWN_COOLDOWN_ID):
		return true
	if not GameState or not GameState.seat_manager or not GameState.gameplay_ui:
		return false
	if GameState.gameplay_ui.down:
		return false
	if GameState.night_manager and GameState.night_manager.is_shift_ended:
		return true
	if _get_summonable_tiny_candidates(stats).is_empty():
		return true
	var seat_number: int = 4 - int(GameState.gameplay_ui.current_position)
	var seats := GameState.seat_manager
	var host := GameState.main_node
	if not is_instance_valid(host) or not seats.reserve_empty_seat(seat_number):
		return true
	_spawn_summoned_tiny_at_seat(seat_number, _get_player_stats())
	return true

static func _get_summonable_fish_candidates(stats: Node = null) -> Array[SpeciesBase]:
	var candidates: Array[SpeciesBase] = []
	if not GameState or not GameState.seat_manager:
		return candidates
	var seated_ids := GameState.seat_manager.get_seated_character_ids()
	for ch in _ordered_characters:
		if not ch.is_fish_summonable:
			continue
		if not ch.is_unlocked(stats):
			continue
		if seated_ids.has(ch.npc_id.to_lower().strip_edges()):
			continue
		candidates.append(ch)
	return candidates

static func _spawn_summoned_fish(stats: Node = null) -> Base_NPC:
	if not GameState or not GameState.seat_manager:
		return null
	if not is_instance_valid(GameState.main_node) or not GameState.seat_manager.is_inside_tree():
		return null
	if GameState.night_manager and GameState.night_manager.is_shift_ended:
		return null
	if GameState.seat_manager.get_empty_seat_count() <= 0:
		return null

	var candidates := _get_summonable_fish_candidates(stats)
	if candidates.is_empty():
		return null

	var chosen := candidates.pick_random() as SpeciesBase
	var spawned := GameState.seat_manager.spawn_customer_by_character(chosen.create_instance())
	if is_instance_valid(spawned):
		CooldownManager.start(FISH_SPAWN_COOLDOWN_ID, FISH_SPAWN_COOLDOWN_SECONDS, {
			"group": "shift",
			"respect_night_pause": true,
		})
	return spawned

static func _spawn_summoned_fish_at_seat(seat_number: int, stats: Node = null) -> Base_NPC:
	if not GameState or not GameState.seat_manager:
		return null
	if GameState.night_manager and GameState.night_manager.is_shift_ended:
		GameState.seat_manager.release_seat(seat_number)
		return null

	var candidates := _get_summonable_fish_candidates(stats)
	if candidates.is_empty():
		GameState.seat_manager.release_seat(seat_number)
		return null

	var chosen := candidates.pick_random() as SpeciesBase
	var spawned := GameState.seat_manager.spawn_reserved_customer_at_seat(
		seat_number,
		chosen.build_runtime_npc_resource(),
		chosen.get_effective_patience()
	)
	if is_instance_valid(spawned):
		CooldownManager.start(FISH_SPAWN_COOLDOWN_ID, FISH_SPAWN_COOLDOWN_SECONDS, {
			"group": "shift",
			"respect_night_pause": true,
		})
	else:
		GameState.seat_manager.release_seat(seat_number)
	return spawned

static func _handle_fishing_rod_summon(player: Node3D) -> bool:
	var stats := _get_player_stats()
	if stats and not stats.is_tool_unlocked("fishing_rod"):
		return false
	if CooldownManager.is_on_cooldown(FISH_SPAWN_COOLDOWN_ID):
		return true
	if not GameState or not GameState.seat_manager or not GameState.gameplay_ui:
		return false
	if GameState.night_manager and GameState.night_manager.is_shift_ended:
		return true
	if not is_instance_valid(GameState.minigame_host) or GameState.minigame_host.is_minigame_active:
		return true
	if _get_summonable_fish_candidates(stats).is_empty():
		return true
	var seat_number: int = 4 - int(GameState.gameplay_ui.current_position)
	var seats := GameState.seat_manager
	var host := GameState.main_node
	if not is_instance_valid(host) or not seats.reserve_empty_seat(seat_number):
		return true
	GameState.minigame_host.start_fishing_minigame(
	host,
	player,
	func(result: String) -> void:
		if result == "success":
			_spawn_summoned_fish_at_seat(seat_number, _get_player_stats())
		else:
			seats.release_seat(seat_number)
	)
	return true

#static func _handle_fishing_rod_summon(player: Node3D) -> bool:
	#var stats := _get_player_stats()
	#if is_instance_valid(stats) and stats.has_method("is_tool_unlocked") and not stats.is_tool_unlocked("fishing_rod"):
		#return false
	#if CooldownManager.is_on_cooldown(FISH_SPAWN_COOLDOWN_ID):
		#return true
	#if not GameState or not GameState.seat_manager or not GameState.gameplay_ui:
		#return false
	#if GameState.night_manager and GameState.night_manager.is_shift_ended:
		#return false
	#if GameState.seat_manager.get_empty_seat_count() <= 0:
		#return false
	#if _get_summonable_fish_candidates(stats).is_empty():
		#return false
	#
	#var seat_number := 4 - GameState.seat_manager.current_position
	#var seats := GameState.seat_manager
	#var host := GameState.main_node
	#
#
	#var host_node: Node = GameState.main_node if is_instance_valid(GameState.main_node) else (player.get_tree().current_scene if is_instance_valid(player) and player.is_inside_tree() else null)
	#if is_instance_valid(GameState.minigame_host) and is_instance_valid(host_node):
		#GameState.minigame_host.start_fishing_minigame(host_node, player, func(result: String) -> void:
			#if result == "success":
				#_spawn_summoned_fish(_get_player_stats())
		#)
		#return true

	return is_instance_valid(_spawn_summoned_fish(stats))

# Routes clicking a glass with a non hand tool such as Knife for spectral
static func handle_glass_tool_click(tool_id: String, glass: Area3D, player: Node3D) -> bool:
	ensure_loaded()
	var normalized_tool := tool_id.to_lower().strip_edges()
	for ch in _ordered_characters:
		if ch.on_tool_interact_glass(normalized_tool, glass, player):
			return true
	for proto in _ordered_modifiers:
		if proto.on_tool_interact_glass(normalized_tool, glass, player):
			return true
	return false

static func should_consume_glass_click(tool_id: String, glass: Area3D) -> bool:
	ensure_loaded()
	var normalized_tool := tool_id.to_lower().strip_edges()
	for proto in _ordered_modifiers:
		if proto.should_consume_glass_click(normalized_tool, glass):
			return true
	for ch in _ordered_characters:
		if ch.should_consume_glass_click(normalized_tool, glass):
			return true
	return false

static func can_highlight_glass(tool_id: String, glass: Area3D) -> bool:
	ensure_loaded()
	var normalized_tool := tool_id.to_lower().strip_edges()
	for proto in _ordered_modifiers:
		var mod_verdict := proto.can_highlight_glass(normalized_tool, glass)
		if mod_verdict != -1:
			return mod_verdict == 1
	for ch in _ordered_characters:
		var ch_verdict := ch.can_highlight_glass(normalized_tool, glass)
		if ch_verdict != -1:
			return ch_verdict == 1
	return true

# Routes clicking a seated customer with a tool such as slicing Slimes with Knife
static func handle_npc_tool_click(npc: Sprite3D, tool_id: String, player: Node3D) -> bool:
	ensure_loaded()
	var normalized_tool := tool_id.to_lower().strip_edges()
	var primary_ch: SpeciesBase = npc.get("character_def") as SpeciesBase if npc else null
	if primary_ch and primary_ch.on_npc_tool_click(npc, normalized_tool, player):
		return true
	for ch in _ordered_characters:
		if primary_ch and ch.get_script() == primary_ch.get_script():
			continue
		if ch.on_npc_tool_click(npc, normalized_tool, player):
			return true
	var npc_mod: ModifierBase = npc.get("modifier") as ModifierBase if npc else null
	if npc_mod and npc_mod.on_npc_tool_click(npc, normalized_tool, player):
		return true
	for proto in _ordered_modifiers:
		if npc_mod and proto.get_script() == npc_mod.get_script():
			continue
		if proto.on_npc_tool_click(npc, normalized_tool, player):
			return true
	return false

static func on_ingredient_unlocked(ingredient_key: String, stats: Node = null) -> void:
	ensure_loaded()
	for ch in _ordered_characters:
		ch.on_ingredient_unlocked(ingredient_key, stats)

static func get_marketing_unlock_ids(stats: Node = null) -> Array[String]:
	ensure_loaded()
	var ids: Array[String] = []
	for ch in _ordered_characters:
		if ch.is_unlocked_for_marketing(stats):
			ids.append(ch.npc_id.to_lower())
	return ids