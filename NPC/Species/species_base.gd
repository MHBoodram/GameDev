class_name SpeciesBase
extends RefCounted

# Base class for all Species and Characters (Characters extend their Species)
# To add a new character create a gd file in NPC/Characters extending HumanSpecies or another species
# Set npc_id display_name can_spawn_randomly sprites and dialogue_path inside _init
# Use add_appearance and GameState story_flags for branching multi night stories

enum NightPhase { BEFORE_NIGHT, DURING_NIGHT, AFTER_NIGHT }

const TINY_IDEAL_FILL_RATIO := 0.25

const SPECIES_DISPLAY_NAMES := {
	"HUMAN": "Human",
	"VAMPIRE": "Vampire",
	"SLIME": "Slime",
	"TINY": "Tiny",
	"FISH": "Fish",
}

const GARNISH_DISPLAY_NAMES := {
	"herbs": "Herb",
	"cherries": "Cherry",
	"olives": "Olive",
	"lemon_whole": "Lemon Whole",
	"lemon_half": "Lemon Half",
	"lemon_sliced": "Lemon Sliced",
	"lemon whole": "Lemon Whole",
	"lemon half": "Lemon Half",
	"lemon sliced": "Lemon Sliced",
	"ice_ball": "Ice Ball",
	"ice ball": "Ice Ball",
}

# Species properties
var species_id: String = "HUMAN" # shared group key used for reputation and banners
var species_display_name: String = ""
var species_sort_order: int = 100

# Character identity
var npc_id: String = "" # unique lowercase id leaving this empty marks a species template
var display_name: String = "" # name shown in dialogue and debug menus
var is_named: bool = true
var sort_order: int = 100

# Spawning & progression
var can_spawn_randomly: bool = false # must be true for SeatManager random spawns
var spawn_weight: float = 1.0 # fallback spawn weight if base_spawn_weight is negative
var base_spawn_weight: float = -1.0 # relative chance compared to other spawnable characters
var default_marketing_weight: float = 1.0
var can_be_marketed: bool = true
var can_have_reputation: bool = true
var min_night: int = 1 # earliest night this character can randomly appear
var max_night: int = 999 # latest night this character can randomly appear

# Visuals & placement
var npc_resource_path: String = "" # optional tres NPC resource path
var sprite_sheet_path: String = "" # direct texture path used if npc_resource_path is empty
var sprite_sheet: Texture2D = null
var hframes: int = -1 # negative 1 auto detects frame count from square frames
var vframes: int = 1
var npc_scale: Vector3 = Vector3(0.5, 0.5, 0.5)
var patience_scale: float = 1.0
var seat_y_offset: float = 0.0
var seat_offset: Vector3 = Vector3.ZERO
var patience_y_offset: float = 0.0
var patience_offset: Vector3 = Vector3.ZERO
var tint: Color = Color.WHITE
var flip_h: bool = false

var logo_frame: int = 10
var icon_texture_path: String = ""
var icon_texture: Texture2D = null

# Expression map: {"happy": 2} or {"happy": {"closed": 2, "open": 3}} or {"rage": {"texture": "res://...", "frame": 0}}
var expressions: Dictionary = {}
# Alternate spritesheets/textures: {"monster": {"texture": "res://...", "hframes": 4, "vframes": 1, "expressions": {...}}}
var sprite_variants: Dictionary = {}
# Optional visual/stat variations
var random_variants: Array[Dictionary] = []

# Dialogue
var dialogue_path: String = "" # path to dialogue file leave empty for fallback lines
var dialogue_resource: DialogueResource = null
var default_dialogue_title: String = "start"
var next_order_title: String = "next_order"
var waiting_title: String = "mid"
var positive_title: String = "Positive"
var mid_title: String = "Mid"
var negative_title: String = "Negative"
var afternight_title: String = "afternight_1"

# Patience & behavior
var patience_time: float = -1.0 # positive value overrides default_patience
var default_patience: float = 90.0
var talk_only: bool = false
var leave_on_timeout: bool = true

# Modifiers & Ghost settings
var is_ghost: bool = false # forces GhostModifier on every spawn when true
var use_ghost_overlay: bool = true
var can_be_ghost: bool = true
var can_be_wanted: bool = true
var disallowed_modifiers: Array[String] = [] # modifier ids blocked for this character

# Orders & summoning
var liked_drinks: Dictionary = {} # recipe id to weight multiplier 0 blocks a drink
var hated_drinks: Array[String] = [] # recipe ids given 0 weight
var inherit_species_drinks: bool = true
var required_ingredients: Array[String] = [] # recipes must contain all of these
var required_drinks: Array[String] = [] # restricts random orders to these recipe ids
var custom_drink_pool: Array[String] = [] # bypasses DrinkRegistry filtering when non empty
var default_order_count: int = -1
var is_tiny_summonable: bool = false # lets Mag tool summon this character
var is_fish_summonable: bool = false # lets Fishing_Rod summon this character

var appearances: Array[Dictionary] = [] # scripted story entries added via add_appearance

var _cached_npc_resource: NPC = null
var _cached_dialogue_resource: DialogueResource = null

func create_instance() -> SpeciesBase:
	var script_res: Script = get_script()
	if script_res and script_res.can_instantiate():
		return script_res.new() as SpeciesBase
	return SpeciesBase.new()

# Returns true for species base classes that do not represent a specific character
func is_species_template() -> bool:
	return npc_id.strip_edges() == ""

func get_species_id() -> String:
	var clean := species_id.to_upper().strip_edges()
	if clean != "":
		return clean
	var res_npc := get_loaded_npc_resource()
	if res_npc and res_npc.race.strip_edges() != "":
		return res_npc.race.to_upper().strip_edges()
	var lower_icon := icon_texture_path.to_lower()
	if lower_icon.contains("vampire"):
		return "VAMPIRE"
	if lower_icon.contains("slime"):
		return "SLIME"
	if lower_icon.contains("tiny"):
		return "TINY"
	if lower_icon.contains("fish"):
		return "FISH"
	if lower_icon.contains("human"):
		return "HUMAN"
	return "HUMAN"

func get_species_display_name() -> String:
	if species_display_name.strip_edges() != "":
		return species_display_name
	var sid := get_species_id()
	if SPECIES_DISPLAY_NAMES.has(sid):
		return str(SPECIES_DISPLAY_NAMES[sid])
	return sid.capitalize()

# Schedules a story appearance with optional condition Callable in options for branching paths
func add_appearance(phase: int, night_num: int = -1, dialogue_title: String = "", trigger_time: float = 0.0, options: Dictionary = {}) -> void:
	var resolved_title := dialogue_title
	if resolved_title == "":
		resolved_title = afternight_title if phase == NightPhase.AFTER_NIGHT else default_dialogue_title
	appearances.append({
		"phase": phase,
		"night": night_num,
		"dialogue_title": resolved_title,
		"trigger_time": trigger_time,
		"options": options.duplicate(true)
	})

func get_seat_offset() -> Vector3:
	return Vector3(seat_offset.x, seat_offset.y + seat_y_offset, seat_offset.z)

func get_patience_offset() -> Vector3:
	return Vector3(patience_offset.x, patience_offset.y + patience_y_offset, patience_offset.z)

func _get_script_chain() -> Array[Script]:
	var chain: Array[Script] = []
	var script_res := get_script() as Script
	while script_res != null:
		chain.push_front(script_res)
		script_res = script_res.get_base_script()
	return chain

func _get_character_constant(const_name: String, fallback: Variant) -> Variant:
	var script_res := get_script() as Script
	while script_res != null:
		var const_map := script_res.get_script_constant_map()
		if const_map.has(const_name):
			return const_map[const_name]
		script_res = script_res.get_base_script()
	return fallback

# Combines LIKED_DRINKS and HATED_DRINKS across the species and character inheritance chain
func get_liked_drinks() -> Dictionary:
	var cleaned: Dictionary = {}
	var chain := _get_script_chain()
	if not inherit_species_drinks and not chain.is_empty():
		chain = [chain[chain.size() - 1]]

	for s in chain:
		var parent_s := s.get_base_script()
		var parent_consts := parent_s.get_script_constant_map() if parent_s != null else {}
		var const_map := s.get_script_constant_map()

		if const_map.has("LIKED_DRINKS"):
			var raw_liked: Variant = const_map["LIKED_DRINKS"]
			var is_own_liked := (not parent_consts.has("LIKED_DRINKS")) or (not is_same(raw_liked, parent_consts["LIKED_DRINKS"]))
			if is_own_liked and raw_liked is Dictionary:
				for k in (raw_liked as Dictionary).keys():
					var clean_key := str(k).to_lower().strip_edges()
					if clean_key != "":
						cleaned[clean_key] = maxf(0.0, float(raw_liked[k]))

		if const_map.has("HATED_DRINKS"):
			var raw_hated: Variant = const_map["HATED_DRINKS"]
			var is_own_hated := (not parent_consts.has("HATED_DRINKS")) or (not is_same(raw_hated, parent_consts["HATED_DRINKS"]))
			if is_own_hated and raw_hated is Array:
				for k in (raw_hated as Array):
					var clean_key := str(k).to_lower().strip_edges()
					if clean_key != "":
						cleaned[clean_key] = 0.0

	for k in liked_drinks.keys():
		var clean_key := str(k).to_lower().strip_edges()
		if clean_key != "":
			cleaned[clean_key] = maxf(0.0, float(liked_drinks[k]))

	for k in hated_drinks:
		var clean_key := str(k).to_lower().strip_edges()
		if clean_key != "":
			cleaned[clean_key] = 0.0

	return cleaned

func get_hated_drinks() -> Array[String]:
	var hated: Array[String] = []
	var liked := get_liked_drinks()
	for k in liked.keys():
		if float(liked[k]) <= 0.0:
			hated.append(str(k))
	return hated

func get_required_ingredients() -> Array[String]:
	var raw_reqs: Variant = required_ingredients if not required_ingredients.is_empty() else _get_character_constant("REQUIRED_INGREDIENTS", [])
	var cleaned: Array[String] = []
	if raw_reqs is Array:
		for item in raw_reqs:
			var ing_id := str(item).to_lower().strip_edges()
			if ing_id != "" and not cleaned.has(ing_id):
				cleaned.append(ing_id)
	return cleaned

func get_required_drinks() -> Array[String]:
	var raw_reqs: Variant = required_drinks if not required_drinks.is_empty() else _get_character_constant("REQUIRED_DRINKS", [])
	var cleaned: Array[String] = []
	if raw_reqs is Array:
		for item in raw_reqs:
			var drink_id := str(item).to_lower().strip_edges()
			if drink_id != "" and not cleaned.has(drink_id):
				cleaned.append(drink_id)
	return cleaned

func is_unlocked(stats: Node = null) -> bool:
	if is_ghost and stats != null and stats.has_method("has_knife_unlock") and not stats.has_knife_unlock(false):
		return false
	return true

func is_unlocked_for_marketing(stats: Node = null) -> bool:
	if not can_be_marketed:
		return false
	return is_unlocked(stats)

# Checks whether SeatManager may include this character in random spawns on a given night
func can_spawn_on_night(night: int, stats: Node = null) -> bool:
	if is_species_template() or not can_spawn_randomly:
		return false
	if night < min_night or night > max_night:
		return false
	if is_ghost and stats != null and stats.has_method("has_knife_unlock") and not stats.has_knife_unlock(false):
		return false
	return is_unlocked(stats)

func can_appear(_night: int, _phase: int, _stats: Node = null) -> bool:
	return true

func can_accept_modifier(mod_id: String) -> bool:
	var normalized := mod_id.to_upper().strip_edges()
	if normalized == "GHOST" and is_ghost:
		return true
	for blocked in disallowed_modifiers:
		if blocked.to_upper().strip_edges() == normalized:
			return false
	if normalized == "GHOST" and not can_be_ghost:
		return false
	if normalized == "WANTED" and not can_be_wanted:
		return false
	return true

func get_base_spawn_weight() -> float:
	if base_spawn_weight >= 0.0:
		return base_spawn_weight
	return maxf(0.0, spawn_weight)

# Pulls final spawn weight from PlayerStats including marketing and banners
func get_spawn_weight(stats: Node = null) -> float:
	if stats and stats.has_method("get_character_spawn_weight"):
		return float(stats.get_character_spawn_weight(npc_id if npc_id != "" else display_name))
	return get_base_spawn_weight()

func on_ingredient_unlocked(_ingredient_key: String, _stats: Node = null) -> void:
	pass

func get_speaker_name() -> String:
	if display_name.strip_edges() != "":
		return display_name
	if npc_id.strip_edges() != "":
		return npc_id.capitalize()
	if species_display_name.strip_edges() != "":
		return species_display_name
	return "Patron"

func get_loaded_npc_resource() -> NPC:
	if _cached_npc_resource != null:
		return _cached_npc_resource
	if npc_resource_path != "" and ResourceLoader.exists(npc_resource_path):
		var loaded = load(npc_resource_path)
		if loaded is NPC:
			_cached_npc_resource = loaded as NPC
			return _cached_npc_resource
	return null

func get_sprite_sheet() -> Texture2D:
	if sprite_sheet != null:
		return sprite_sheet
	var res_npc := get_loaded_npc_resource()
	if res_npc and res_npc.sprite_sheet != null:
		return res_npc.sprite_sheet
	if sprite_sheet_path != "" and ResourceLoader.exists(sprite_sheet_path):
		return load(sprite_sheet_path) as Texture2D
	return null

func get_effective_hframes() -> int:
	if hframes > 0:
		return hframes
	var res_npc := get_loaded_npc_resource()
	if res_npc and res_npc.hframe > 0:
		return res_npc.hframe
	var tex := get_sprite_sheet()
	if tex != null:
		var tw := tex.get_width()
		var th := tex.get_height()
		if th > 0 and tw > th and tw % th == 0:
			var ratio := tw / th
			if ratio in [2, 3, 4, 5, 6, 8, 10, 12]:
				return ratio
	if sprite_sheet_path.to_lower().contains("-sheet"):
		return 6
	return 1

func get_effective_vframes() -> int:
	var res_npc := get_loaded_npc_resource()
	if vframes > 0:
		if vframes == 1 and res_npc and "vframe" in res_npc and int(res_npc.get("vframe")) > 1:
			return int(res_npc.get("vframe"))
		return vframes
	return 1

func get_effective_patience() -> float:
	if patience_time > 0.0:
		return patience_time
	var res_npc := get_loaded_npc_resource()
	if res_npc and res_npc.patience_time > 0.0:
		return res_npc.patience_time
	return default_patience if default_patience > 0.0 else 90.0

func get_effective_scale() -> Vector3:
	if npc_scale != Vector3.ZERO:
		return npc_scale
	var res_npc := get_loaded_npc_resource()
	if res_npc and "npc_scale" in res_npc:
		var res_scale: Variant = res_npc.get("npc_scale")
		if res_scale is Vector3 and (res_scale as Vector3) != Vector3.ZERO:
			return res_scale as Vector3
	return Vector3(0.5, 0.5, 0.5)

func get_effective_seat_offset() -> Vector3:
	return get_seat_offset()

func get_effective_patience_offset() -> Vector3:
	return get_patience_offset()

func get_effective_seat_y_offset() -> float:
	return get_effective_seat_offset().y

func get_effective_logo_frame() -> int:
	if logo_frame >= 0:
		return logo_frame
	var res_npc := get_loaded_npc_resource()
	if res_npc and "logo_frame" in res_npc and int(res_npc.get("logo_frame")) >= 0:
		return int(res_npc.get("logo_frame"))
	return 10

func get_icon_texture() -> Texture2D:
	if icon_texture != null:
		return icon_texture
	if icon_texture_path != "" and ResourceLoader.exists(icon_texture_path):
		return load(icon_texture_path) as Texture2D
	var res_npc := get_loaded_npc_resource()
	if res_npc and "icon_texture" in res_npc and res_npc.get("icon_texture") is Texture2D:
		return res_npc.get("icon_texture") as Texture2D
	return TextIcons.get_icon_texture(get_species_id().to_lower())

# Loads the character dialogue file or creates generic fallback dialogue automatically
func get_dialogue_resource() -> DialogueResource:
	if dialogue_resource != null:
		return dialogue_resource
	if _cached_dialogue_resource != null:
		return _cached_dialogue_resource
	var res_npc := get_loaded_npc_resource()
	if res_npc and res_npc.dialogue_resource != null:
		_cached_dialogue_resource = res_npc.dialogue_resource
		return _cached_dialogue_resource
	if dialogue_path != "" and ResourceLoader.exists(dialogue_path):
		var loaded = load(dialogue_path)
		if loaded is DialogueResource:
			_cached_dialogue_resource = loaded as DialogueResource
			return _cached_dialogue_resource
	var fallback_text := get_fallback_dialogue_text()
	if fallback_text != "":
		_cached_dialogue_resource = DialogueManager.create_resource_from_text(fallback_text)
	return _cached_dialogue_resource

func get_fallback_dialogue_text() -> String:
	var speaker := get_speaker_name()
	return """~ start
%s: [[Hi|Hello|Evening]], I'd like {{_current_order_text()}}
do _add_recipt()
set speaking_title = "%s"
=> END
~ next_order
%s: [[Another one|One more]], I want {{_current_order_text()}}
do _add_recipt()
set speaking_title = "%s"
=> END
~ mid
%s: Still waiting on my drink!
=> END
~ Positive
set emo = "happy"
%s: Great drink, thanks!
do _give_payment()
=> END
~ Mid
%s: Not bad.
do _give_payment()
=> END
~ Negative
set emo = "mad"
%s: This tastes awful.
do _give_payment()
=> END
~ TimeWarning1
%s: How much longer on that drink?
=> END
~ afternight_1
%s: Good evening.
=> END
""" % [speaker, waiting_title, speaker, waiting_title, speaker, speaker, speaker, speaker, speaker, speaker]

func build_runtime_npc_resource() -> NPC:
	var existing := get_loaded_npc_resource()
	var runtime := (existing.duplicate() as NPC) if existing != null else NPC.new()
	runtime.sprite_sheet = get_sprite_sheet()
	runtime.hframe = get_effective_hframes()
	runtime.patience_time = get_effective_patience()
	runtime.dialogue_resource = get_dialogue_resource()
	if display_name != "":
		runtime.npc_name = display_name
	runtime.is_named = is_named
	runtime.npc_id = npc_id
	runtime.race = get_species_id()
	runtime.is_ghost = is_ghost
	runtime.use_ghost_overlay = use_ghost_overlay
	runtime.set_meta("npc_id", npc_id)
	if not expressions.is_empty():
		var flat_expressions: Dictionary = {}
		for k in expressions.keys():
			var val: Variant = expressions[k]
			if val is int:
				flat_expressions[k] = val
			elif val is Dictionary and ((val as Dictionary).has("frame") or (val as Dictionary).has("closed")):
				flat_expressions[k] = int((val as Dictionary).get("closed", (val as Dictionary).get("frame", 0)))
		if not flat_expressions.is_empty():
			runtime.expressions = flat_expressions
	return runtime

func resolve_variant() -> Dictionary:
	if random_variants.is_empty():
		return {}
	var total_w := 0.0
	for v in random_variants:
		total_w += maxf(0.01, float(v.get("weight", 1.0)))
	var roll := randf_range(0.0, total_w)
	var acc := 0.0
	for v in random_variants:
		acc += maxf(0.01, float(v.get("weight", 1.0)))
		if roll <= acc:
			return v.duplicate(true)
	return (random_variants[0] as Dictionary).duplicate(true)

# Maps an emotion name and mouth state to a spritesheet frame or override texture
func resolve_expression(expr_name: String, open_mouth: bool, total_hframes: int, total_vframes: int, active_expressions: Dictionary = {}) -> Dictionary:
	var total_frames := maxi(1, total_hframes * total_vframes)
	var key := expr_name.to_lower().strip_edges()
	var lookup_keys: Array[String] = [key]
	if key == "neutral" or key == "netural" or key == "default" or key == "idle":
		lookup_keys = [key, "neutral", "netural", "default", "idle"]
	elif key == "mad" or key == "angry":
		lookup_keys = [key, "mad", "angry"]

	var active_map: Dictionary = active_expressions if not active_expressions.is_empty() else expressions
	var matched_val: Variant = null
	for candidate in lookup_keys:
		for map_key in active_map.keys():
			if str(map_key).to_lower().strip_edges() == candidate:
				matched_val = active_map[map_key]
				break
		if matched_val != null:
			break

	var out_tex: Texture2D = null
	var out_hframes: int = -1
	var out_vframes: int = -1
	var target_frame: int = 0

	if matched_val is int:
		var base_f := int(matched_val)
		var mouth_off := 1 if (open_mouth and total_hframes > 1 and base_f + 1 < total_frames) else 0
		target_frame = base_f + mouth_off
	elif matched_val is Dictionary:
		var d: Dictionary = matched_val
		if d.has("texture") and d["texture"] is Texture2D:
			out_tex = d["texture"] as Texture2D
		elif d.has("texture_path") and ResourceLoader.exists(str(d["texture_path"])):
			out_tex = load(str(d["texture_path"])) as Texture2D
		if d.has("hframes"):
			out_hframes = int(d["hframes"])
		if d.has("vframes"):
			out_vframes = int(d["vframes"])
		var eff_h := out_hframes if out_hframes > 0 else total_hframes
		var eff_v := out_vframes if out_vframes > 0 else total_vframes
		var eff_total := maxi(1, eff_h * eff_v)
		var closed_f := int(d.get("closed", d.get("frame", 0)))
		var default_off := 1 if eff_h > 1 else 0
		var mouth_off := int(d.get("mouth_offset", default_off))
		var open_f := int(d.get("open", closed_f + mouth_off))
		if open_f >= eff_total:
			open_f = closed_f
		target_frame = open_f if open_mouth else closed_f
		target_frame = clampi(target_frame, 0, eff_total - 1)
		return {"frame": target_frame, "texture": out_tex, "hframes": out_hframes, "vframes": out_vframes}
	else:
		var base_idx := 0
		match key:
			"netural", "neutral", "default", "idle":
				base_idx = 0
			"happy":
				base_idx = 2
			"mad", "angry":
				base_idx = 4
			"surprised", "alt1":
				base_idx = 6
			"alt2":
				base_idx = 8
			_:
				if key.is_valid_int():
					base_idx = key.to_int()
		var mouth_off := 1 if (open_mouth and total_hframes > 1 and base_idx + 1 < total_frames) else 0
		target_frame = base_idx + mouth_off

	target_frame = clampi(target_frame, 0, total_frames - 1)
	return {"frame": target_frame, "texture": out_tex, "hframes": out_hframes, "vframes": out_vframes}

# Evaluates scheduled appearances and runs night range chance and condition checks
func get_appearances_for(night: int, phase: int, stats: Node = null) -> Array[Dictionary]:
	var matched: Array[Dictionary] = []
	if not is_unlocked(stats) or not can_appear(night, phase, stats):
		return matched

	for app in appearances:
		if int(app.get("phase", -1)) != phase:
			continue
		var app_night: int = int(app.get("night", -1))
		var opts: Dictionary = app.get("options", {})
		if app_night != -1 and app_night != night:
			continue
		if opts.has("nights") and opts["nights"] is Array:
			if not (opts["nights"] as Array).has(night):
				continue
		if opts.has("min_night") and night < int(opts["min_night"]):
			continue
		if opts.has("max_night") and night > int(opts["max_night"]):
			continue
		if opts.has("chance") and randf() > clampf(float(opts["chance"]), 0.0, 1.0):
			continue
		if opts.has("condition") and opts["condition"] is Callable:
			var cond := opts["condition"] as Callable
			if cond.is_valid() and not bool(cond.call(night, phase)):
				continue
		var copy := app.duplicate(true)
		copy["character"] = self
		matched.append(copy)
	return matched

func get_drink_pool(stats: Node = null) -> Array[String]:
	var target_stats := DrinkRegistry._resolve_stats(stats)
	if not custom_drink_pool.is_empty():
		var unlocked_custom: Array[String] = []
		for raw_d in custom_drink_pool:
			var d_name := str(raw_d).strip_edges()
			var r := DrinkRegistry.get_recipe(d_name)
			if r != null:
				if DrinkRegistry.is_recipe_unlocked(r, target_stats):
					unlocked_custom.append(d_name)
			elif DrinkRegistry.is_ingredient_unlocked(d_name, target_stats):
				unlocked_custom.append(d_name)
		if not unlocked_custom.is_empty():
			return unlocked_custom
	var pool: Array[String] = ["beer", "gin"]
	if target_stats and "unlocks" in target_stats and target_stats.unlocks.has("Drinks"):
		for d in target_stats.unlocks["Drinks"]:
			var key := str(d)
			if target_stats.unlocks["Drinks"][d] and not pool.has(key):
				pool.append(key)
	return pool

func get_order_count(_npc: Sprite3D, _modifier: RefCounted = null) -> int:
	return default_order_count if default_order_count > 0 else 1

func _get_order_character_key() -> String:
	if npc_id != "" and NPCRegistry.get_character(npc_id) != null:
		return npc_id
	return get_species_id().to_lower()

# Chooses an unlocked recipe weighted by LIKED_DRINKS and HATED_DRINKS
func pick_recipe_for_order(stats: Node = null) -> DrinkRecipe:
	var target_stats := DrinkRegistry._resolve_stats(stats)
	var req_ingredients := get_required_ingredients()
	var req_drinks := get_required_drinks()
	var char_key := _get_order_character_key()
	var matching_recipes := DrinkRegistry.get_matching_recipes(req_ingredients, target_stats, false, char_key, req_drinks)
	if matching_recipes.is_empty():
		matching_recipes = DrinkRegistry.get_available_recipes(target_stats, char_key)
	if matching_recipes.is_empty():
		return null

	var liked := get_liked_drinks()
	if liked.is_empty():
		return matching_recipes.pick_random() as DrinkRecipe

	var weights: Array[float] = []
	var total_weight := 0.0
	for recipe in matching_recipes:
		var w := 1.0
		var r_id := recipe.recipe_id.to_lower().strip_edges()
		var r_name := recipe.display_name.to_lower().strip_edges()
		if liked.has(r_id):
			w = float(liked[r_id])
		elif liked.has(r_name):
			w = float(liked[r_name])
		weights.append(w)
		total_weight += w

	if total_weight <= 0.0:
		return matching_recipes.pick_random() as DrinkRecipe

	var roll := randf_range(0.0, total_weight)
	var acc := 0.0
	var last_positive: DrinkRecipe = null
	for i in range(matching_recipes.size()):
		var w := weights[i]
		if w <= 0.0:
			continue
		last_positive = matching_recipes[i]
		acc += w
		if roll <= acc:
			return last_positive

	return last_positive if last_positive != null else matching_recipes.pick_random() as DrinkRecipe

# Creates the DrinkOrder list for a newly spawned Base_NPC
func generate_orders(npc: Sprite3D, modifier: RefCounted = null, stats: Node = null) -> Array[DrinkOrder]:
	var target_stats := DrinkRegistry._resolve_stats(stats)
	var orders: Array[DrinkOrder] = []
	var count := maxi(1, get_order_count(npc, modifier))
	if modifier and modifier.has_method("modify_order_count"):
		count = maxi(1, int(modifier.modify_order_count(npc, count)))
	var sp_id := get_species_id()

	if not custom_drink_pool.is_empty():
		var unlocked_pool: Array[String] = []
		for raw_d in custom_drink_pool:
			var d_name := str(raw_d).strip_edges()
			var r := DrinkRegistry.get_recipe(d_name)
			if r != null:
				if DrinkRegistry.is_recipe_unlocked(r, target_stats):
					unlocked_pool.append(d_name)
			elif DrinkRegistry.is_ingredient_unlocked(d_name, target_stats):
				unlocked_pool.append(d_name)
		if not unlocked_pool.is_empty():
			for _i in range(count):
				var drink_name := str(unlocked_pool.pick_random())
				var recipe := DrinkRegistry.get_recipe(drink_name)
				if recipe:
					var custom_order := DrinkRegistry.create_order_from_recipe(recipe, npc_id, true, target_stats)
					if custom_order.species_id == "":
						custom_order.species_id = sp_id
					orders.append(custom_order)
				else:
					var order := DrinkOrder.new()
					order.character_id = npc_id
					order.species_id = sp_id
					order.ingredients[drink_name.to_lower().strip_edges()] = 1.0
					order.ice_preference = DrinkRegistry.roll_ice_preference(DrinkRecipe.IcePreference.DONT_CARE, target_stats)
					orders.append(order)
			return orders

	var req_ingredients := get_required_ingredients()
	var req_drinks := get_required_drinks()
	var all_req_ingredients_unlocked := not req_ingredients.is_empty()
	for ing_id in req_ingredients:
		if not DrinkRegistry.is_ingredient_unlocked(ing_id, target_stats):
			all_req_ingredients_unlocked = false
			break

	var unlocked_req_drinks: Array[String] = []
	for d_id in req_drinks:
		var req_recipe := DrinkRegistry.get_recipe(d_id)
		if req_recipe != null:
			if DrinkRegistry.is_recipe_unlocked(req_recipe, target_stats):
				unlocked_req_drinks.append(d_id)
		elif DrinkRegistry.is_ingredient_unlocked(d_id, target_stats):
			unlocked_req_drinks.append(d_id)

	for _i in range(count):
		var recipe := pick_recipe_for_order(target_stats)
		if recipe:
			var recipe_order := DrinkRegistry.create_order_from_recipe(recipe, npc_id, true, target_stats)
			if recipe_order.species_id == "":
				recipe_order.species_id = sp_id
			orders.append(recipe_order)
		else:
			var fallback := DrinkOrder.new()
			fallback.character_id = npc_id
			fallback.species_id = sp_id
			if all_req_ingredients_unlocked:
				var share := 1.0 / float(req_ingredients.size())
				for ing_id in req_ingredients:
					fallback.ingredients[ing_id] = share
			elif not unlocked_req_drinks.is_empty():
				fallback.ingredients[str(unlocked_req_drinks.pick_random())] = 1.0
			else:
				var unlocked_pool := get_drink_pool(target_stats)
				fallback.ingredients[str(unlocked_pool.pick_random()).to_lower().strip_edges() if not unlocked_pool.is_empty() else "gin"] = 1.0
			fallback.ice_preference = DrinkRegistry.roll_ice_preference(DrinkRecipe.IcePreference.DONT_CARE, target_stats)
			orders.append(fallback)
	return orders

func format_garnish_name(garnish_id: String) -> String:
	var clean_g := garnish_id.to_lower().strip_edges()
	if GARNISH_DISPLAY_NAMES.has(clean_g):
		return str(GARNISH_DISPLAY_NAMES[clean_g])
	return clean_g.replace("_", " ").capitalize()

func format_order_text(order: DrinkOrder, base_text: String) -> String:
	if order == null:
		return base_text
	var out := base_text
	if order.recipe_name != "":
		out += order.recipe_name + "\n"
	if not order.garnishes.is_empty():
		var garnish_counts: Dictionary = {}
		var garnish_order: Array[String] = []
		for g in order.garnishes:
			var clean_g := str(g).to_lower().strip_edges()
			if clean_g == "":
				continue
			if not garnish_counts.has(clean_g):
				garnish_counts[clean_g] = 0
				garnish_order.append(clean_g)
			garnish_counts[clean_g] = int(garnish_counts[clean_g]) + 1
		if not garnish_order.is_empty():
			var garnish_names := PackedStringArray()
			for g_key in garnish_order:
				var count := int(garnish_counts[g_key])
				garnish_names.append(format_garnish_name(g_key) + " x" + str(count))
			out += "Garnish: " + ", ".join(garnish_names) + "\n"
	if order.ice_preference == DrinkRecipe.IcePreference.REQUIRED:
		out += "Ice\n"
	if not order.required_processing.is_empty():
		var tags := PackedStringArray()
		for tag in order.required_processing:
			tags.append(str(tag).capitalize())
		out += "(" + ", ".join(tags) + ")\n"
	return out

func modify_receipt_appearance(_receipt: Node, _receipt_2d: Control) -> void:
	pass

func apply_to_preview_cup(_cup: Area3D, _order: DrinkOrder) -> void:
	pass

func on_score_drink(_served: DrinkMix, _wanted: DrinkOrder, _score_data: Dictionary) -> void:
	pass

func on_score_drink_global(_served: DrinkMix, _wanted: DrinkOrder, _score_data: Dictionary) -> void:
	pass

func get_glass_resource_multiplier(_glass: Area3D, _liquid_id: String = "") -> float:
	return 1.0

func can_accept_drink(_npc: Sprite3D) -> bool:
	return true

func prepare_cup_delivery(_npc: Sprite3D, _drink: Area3D, default_target_pos: Vector3) -> Vector3:
	return default_target_pos

func evaluate_drink_attempt(_npc: Sprite3D, _mix: DrinkMix, _wanted: DrinkOrder) -> Dictionary:
	return {}

func consume_delivered_cup(_npc: Sprite3D, _drink: Area3D) -> bool:
	return false

func on_drink_served(_npc: Sprite3D, _mix: DrinkMix, _wanted: DrinkOrder, _score_data: Dictionary) -> void:
	pass

func modify_overall_reputation_delta(_npc: Sprite3D, base_delta: float, _is_satisfactory: bool, _drink_score: float) -> float:
	return base_delta

func modify_character_reputation_delta(_npc: Sprite3D, _char_name: String, base_delta: float, _is_satisfactory: bool, _drink_score: float) -> float:
	return base_delta

func modify_payout(_npc: Sprite3D, _base_price: float, _is_satisfactory: bool, _drink_score: float, current_payment: float) -> float:
	return current_payment

func modify_tip(_npc: Sprite3D, current_tip: float, _is_satisfactory: bool, _drink_score: float) -> float:
	return current_tip

func modify_patience_replenish(_npc: Sprite3D, base_replenish: float, _drink_score: float) -> float:
	return base_replenish

func on_npc_setup(_npc: Sprite3D) -> void:
	pass

func on_npc_clear(_npc: Sprite3D) -> void:
	pass

func on_npc_process(_npc: Sprite3D, _delta: float, _active_tool: String = "") -> void:
	pass

func on_dialogue_started(_npc: Node, _title: String) -> void:
	pass

func on_dialogue_ended(_npc: Node, _title: String) -> void:
	pass

func can_interact_with_tool(_npc: Sprite3D, _tool_id: String, _interaction_type: String) -> bool:
	return true

func on_npc_tool_click(_npc: Sprite3D, _tool_id: String, _player: Node3D) -> bool:
	return false

func on_npc_tool_hover(_npc: Sprite3D, _tool_id: String, _is_hovered: bool) -> void:
	pass

func on_tool_interact_glass(_tool_id: String, _glass: Area3D, _player: Node3D) -> bool:
	return false

func should_consume_glass_click(_tool_id: String, _glass: Area3D) -> bool:
	return false

func can_highlight_glass(_tool_id: String, _glass: Area3D) -> int:
	# -1 = no opinion, 0 = force false, 1 = force true
	return -1

func on_tool_counter_action(_tool_id: String, _player: Node3D, _main_node: Node3D) -> bool:
	return false

func on_tool_world_click(_tool_id: String, _player: Node3D) -> bool:
	return false