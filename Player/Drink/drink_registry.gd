class_name DrinkRegistry
extends RefCounted

static var _initialized: bool = false
static var _recipes_by_id: Dictionary = {}
static var _ordered_recipes: Array[DrinkRecipe] = []

static func get_all_garnishes() -> Array[String]:
	var list: Array[String] = []
	list.assign(DrinkDefinitions.GARNISHES)
	return list

static func is_valid_garnish(garnish_id: String) -> bool:
	return DrinkMix.is_valid_garnish(garnish_id)

static func ensure_loaded() -> void:
	if _initialized:
		return
	_initialized = true
	_recipes_by_id.clear()
	_ordered_recipes.clear()

	for raw_def in DrinkDefinitions.DEFINITIONS:
		var recipe := _build_recipe(raw_def)
		var key := recipe.recipe_id.to_lower().strip_edges()
		if key == "" or _recipes_by_id.has(key):
			continue
		_recipes_by_id[key] = recipe
		_ordered_recipes.append(recipe)

static func reload() -> void:
	_initialized = false
	ensure_loaded()

static func _resolve_stats(stats: Node = null) -> Node:
	if is_instance_valid(stats):
		return stats
	var tree := Engine.get_main_loop() as SceneTree
	if tree and tree.root:
		return tree.root.get_node_or_null("PlayerStats")
	return null

static func _has_ingredient_unlock(key: String, stats: Node) -> bool:
	if not is_instance_valid(stats):
		return true
	if stats.has_method("has_unlock"):
		return stats.has_unlock("Ingredients", key)
	if "unlocks" in stats and stats.unlocks.has("Ingredients"):
		var ing_dict: Dictionary = stats.unlocks["Ingredients"]
		var lower := key.to_lower().strip_edges()
		for k in ing_dict.keys():
			if str(k).to_lower().strip_edges() == lower:
				return bool(ing_dict[k])
	return true

static func is_ingredient_unlocked(ingredient_id: String, stats: Node = null) -> bool:
	var clean_ing := ingredient_id.to_lower().strip_edges()
	if clean_ing == "" or clean_ing == "beer":
		return true
	var target_stats := _resolve_stats(stats)
	if target_stats == null:
		return true
	if clean_ing == "blood":
		return _has_ingredient_unlock("Blood", target_stats)
	if clean_ing == "ice" or clean_ing == "ice_ball":
		if not _has_ingredient_unlock("Ice", target_stats):
			return false
		if clean_ing == "ice_ball" and target_stats.has_method("has_knife_unlock"):
			return target_stats.has_knife_unlock(false)
		return true
	if is_valid_garnish(clean_ing):
		if not _has_ingredient_unlock("Garnishes", target_stats):
			return false
		if (clean_ing == "lemon_half" or clean_ing == "lemon_sliced") and target_stats.has_method("has_knife_unlock"):
			if not target_stats.has_knife_unlock(false):
				return false
		if "unlocks" in target_stats and target_stats.unlocks.has("Ingredients"):
			var ing_dict: Dictionary = target_stats.unlocks["Ingredients"]
			for k in ing_dict.keys():
				if str(k).to_lower().strip_edges() == clean_ing and not bool(ing_dict[k]):
					return false
		return true

	if "unlocks" in target_stats:
		if target_stats.unlocks.has("Drinks"):
			var drinks_dict: Dictionary = target_stats.unlocks["Drinks"]
			for d in drinks_dict.keys():
				if str(d).to_lower().strip_edges() == clean_ing:
					return bool(drinks_dict[d])
		if target_stats.unlocks.has("Ingredients"):
			var ing_dict: Dictionary = target_stats.unlocks["Ingredients"]
			for k in ing_dict.keys():
				if str(k).to_lower().strip_edges() == clean_ing:
					return bool(ing_dict[k])
		if target_stats.unlocks.has("Drinks"):
			return false
	return true

static func _append_clean_string_list(target: Array[String], raw_list: Variant) -> void:
	if not (raw_list is Array):
		return
	for item in raw_list:
		var clean_item := str(item).to_lower().strip_edges()
		if clean_item != "" and not target.has(clean_item):
			target.append(clean_item)

static func _build_recipe(data: Dictionary) -> DrinkRecipe:
	var recipe := DrinkRecipe.new()
	recipe.recipe_id = str(data.get("id", data.get("recipe_id", ""))).to_lower().strip_edges()
	recipe.display_name = str(data.get("display_name", recipe.recipe_id.capitalize()))
	recipe.required_glass = str(data.get("required_glass", "")).to_lower().strip_edges()
	recipe.is_alcoholic = bool(data.get("is_alcoholic", true))
	recipe.ice_preference = int(data.get("ice_preference", DrinkRecipe.IcePreference.DONT_CARE)) as DrinkRecipe.IcePreference

	var raw_ings: Variant = data.get("ingredients", {})
	if raw_ings is Dictionary:
		for k in (raw_ings as Dictionary).keys():
			var amt := float(raw_ings[k])
			if amt > 0.0:
				recipe.ingredients[str(k).to_lower().strip_edges()] = amt

	var raw_garnishes: Variant = data.get("garnishes", [])
	if raw_garnishes is Array:
		for g in raw_garnishes:
			var clean_g := str(g).to_lower().strip_edges()
			if is_valid_garnish(clean_g):
				recipe.garnishes.append(clean_g)
	elif raw_garnishes is Dictionary:
		for g in (raw_garnishes as Dictionary).keys():
			var clean_g := str(g).to_lower().strip_edges()
			var count := int(raw_garnishes[g])
			if is_valid_garnish(clean_g) and count >= 1:
				for _i in range(count):
					recipe.garnishes.append(clean_g)

	var raw_accepted: Variant = data.get("accepted_garnishes", [])
	if raw_accepted is Array:
		for g in raw_accepted:
			var clean_g := str(g).to_lower().strip_edges()
			if is_valid_garnish(clean_g) and not recipe.accepted_garnishes.has(clean_g):
				recipe.accepted_garnishes.append(clean_g)

	var raw_tags: Variant = data.get("processing_tags", data.get("processing", []))
	if raw_tags is Array:
		for tag in raw_tags:
			var clean_tag := str(tag).to_lower().strip_edges()
			if clean_tag != "" and not recipe.processing.has(clean_tag):
				recipe.processing.append(clean_tag)

	_append_clean_string_list(recipe.allowed_species, data.get("allowed_species", []))
	_append_clean_string_list(recipe.disallowed_species, data.get("disallowed_species", data.get("excluded_species", [])))
	_append_clean_string_list(recipe.allowed_characters, data.get("allowed_characters", []))
	_append_clean_string_list(recipe.disallowed_characters, data.get("disallowed_characters", data.get("excluded_characters", [])))

	return recipe

static func get_all_recipes() -> Array[DrinkRecipe]:
	ensure_loaded()
	var list: Array[DrinkRecipe] = []
	list.assign(_ordered_recipes)
	return list

static func get_recipe(id_or_name: String) -> DrinkRecipe:
	ensure_loaded()
	var key := id_or_name.to_lower().strip_edges()
	if key == "":
		return null
	if _recipes_by_id.has(key):
		return _recipes_by_id[key] as DrinkRecipe
	for recipe in _ordered_recipes:
		if recipe.display_name.to_lower().strip_edges() == key:
			return recipe
	return null

static func is_recipe_allowed_for_species(recipe: DrinkRecipe, species_id: String = "") -> bool:
	if recipe == null:
		return false
	var clean_sp := species_id.to_lower().strip_edges()
	if clean_sp == "":
		return true
	var sp := NPCRegistry.get_species(clean_sp)
	if sp != null:
		clean_sp = sp.get_species_id().to_lower().strip_edges()
	if recipe.disallowed_species.has(clean_sp):
		return false
	if recipe.allowed_species.is_empty():
		if recipe.allowed_characters.is_empty():
			return true
		return recipe.allowed_characters.has(clean_sp)
	return recipe.allowed_species.has(clean_sp)

static func is_recipe_allowed_for_character(recipe: DrinkRecipe, character_id: String = "") -> bool:
	if recipe == null:
		return false
	var clean_id := character_id.to_lower().strip_edges()
	if clean_id == "":
		return true

	var ch := NPCRegistry.get_character(clean_id)
	var clean_sp := ""
	if ch != null:
		clean_sp = ch.get_species_id().to_lower().strip_edges()
	else:
		var sp := NPCRegistry.get_species(clean_id)
		if sp != null:
			clean_sp = sp.get_species_id().to_lower().strip_edges()

	# Character-level overrides take precedence over species rules
	if ch != null:
		if recipe.disallowed_characters.has(clean_id):
			return false
		if recipe.allowed_characters.has(clean_id):
			return true

	# Species-level rules
	if clean_sp != "" and recipe.disallowed_species.has(clean_sp):
		return false
	if clean_sp != "" and recipe.allowed_characters.has(clean_sp):
		return true
	if not recipe.allowed_species.is_empty():
		return clean_sp != "" and recipe.allowed_species.has(clean_sp)
	if not recipe.allowed_characters.is_empty():
		return recipe.allowed_characters.has(clean_id)
	return true

static func is_recipe_unlocked(recipe: DrinkRecipe, stats: Node = null) -> bool:
	if recipe == null:
		return false
	var target_stats := _resolve_stats(stats)
	if target_stats == null:
		return true

	for ing_key in recipe.ingredients.keys():
		var clean_ing := str(ing_key).to_lower().strip_edges()
		if not is_ingredient_unlocked(clean_ing, target_stats):
			return false

	for tag in recipe.processing:
		var clean_tag := str(tag).to_lower().strip_edges()
		if clean_tag == "spectral" and target_stats.has_method("has_knife_unlock"):
			if not target_stats.has_knife_unlock(false):
				return false

	var has_non_ice_garnish := false
	for g in recipe.garnishes:
		var clean_g := str(g).to_lower().strip_edges()
		if clean_g == "":
			continue
		if clean_g == "ice" or clean_g == "ice_ball":
			if not _has_ingredient_unlock("Ice", target_stats):
				return false
			if clean_g == "ice_ball" and target_stats.has_method("has_knife_unlock") and not target_stats.has_knife_unlock(false):
				return false
		else:
			has_non_ice_garnish = true
			if (clean_g == "lemon_half" or clean_g == "lemon_sliced") and target_stats.has_method("has_knife_unlock") and not target_stats.has_knife_unlock(false):
				return false

	if has_non_ice_garnish and not _has_ingredient_unlock("Garnishes", target_stats):
		return false

	if recipe.ice_preference == DrinkRecipe.IcePreference.REQUIRED and not _has_ingredient_unlock("Ice", target_stats):
		return false

	if "unlocks" in target_stats and target_stats.unlocks.has("Ingredients"):
		var ing_dict: Dictionary = target_stats.unlocks["Ingredients"]
		for g in recipe.garnishes:
			var clean_g := str(g).to_lower().strip_edges()
			for k in ing_dict.keys():
				if str(k).to_lower().strip_edges() == clean_g and not bool(ing_dict[k]):
					return false

	return true

static func get_available_recipes(stats: Node = null, character_id: String = "") -> Array[DrinkRecipe]:
	ensure_loaded()
	var target_stats := _resolve_stats(stats)
	var available: Array[DrinkRecipe] = []
	for recipe in _ordered_recipes:
		if is_recipe_unlocked(recipe, target_stats) and is_recipe_allowed_for_character(recipe, character_id):
			available.append(recipe)
	if available.is_empty():
		for recipe in _ordered_recipes:
			if is_recipe_unlocked(recipe, target_stats):
				available.append(recipe)
	return available

static func recipe_matches_ingredients(recipe: DrinkRecipe, required_ingredients: Array[String]) -> bool:
	if recipe == null:
		return false
	for req_ing in required_ingredients:
		var clean_req := str(req_ing).to_lower().strip_edges()
		if clean_req == "":
			continue
		if not recipe.ingredients.has(clean_req) or float(recipe.ingredients[clean_req]) <= 0.0:
			return false
	return true

static func recipe_matches_drinks(recipe: DrinkRecipe, required_drinks: Array[String]) -> bool:
	if recipe == null:
		return false
	if required_drinks.is_empty():
		return true
	var r_id := recipe.recipe_id.to_lower().strip_edges()
	var r_name := recipe.display_name.to_lower().strip_edges()
	var has_filter := false
	for req_drink in required_drinks:
		var clean_req := str(req_drink).to_lower().strip_edges()
		if clean_req == "":
			continue
		has_filter = true
		if r_id == clean_req or r_name == clean_req:
			return true
	return not has_filter

static func get_matching_recipes(required_ingredients: Array[String], stats: Node = null, include_locked_fallback: bool = false, character_id: String = "", required_drinks: Array[String] = []) -> Array[DrinkRecipe]:
	ensure_loaded()
	var target_stats := _resolve_stats(stats)
	var pool := get_available_recipes(target_stats, character_id)
	if required_ingredients.is_empty() and required_drinks.is_empty():
		return pool

	var matches: Array[DrinkRecipe] = []
	for recipe in pool:
		if recipe_matches_ingredients(recipe, required_ingredients) and recipe_matches_drinks(recipe, required_drinks):
			matches.append(recipe)

	if matches.is_empty() and include_locked_fallback:
		for recipe in _ordered_recipes:
			if is_recipe_allowed_for_character(recipe, character_id) and recipe_matches_ingredients(recipe, required_ingredients) and recipe_matches_drinks(recipe, required_drinks):
				matches.append(recipe)

	return matches

static func pick_random_recipe(stats: Node = null, character_id: String = "") -> DrinkRecipe:
	var target_stats := _resolve_stats(stats)
	if character_id.strip_edges() != "":
		var ch := NPCRegistry.get_character(character_id)
		if ch:
			return ch.pick_recipe_for_order(target_stats)

	var pool := get_available_recipes(target_stats, character_id)
	if pool.is_empty():
		return null
	return pool.pick_random() as DrinkRecipe

static func roll_ice_preference(base_preference: int = DrinkRecipe.IcePreference.DONT_CARE, stats: Node = null) -> int:
	var target_stats := _resolve_stats(stats)
	if target_stats != null and not _has_ingredient_unlock("Ice", target_stats):
		return DrinkRecipe.IcePreference.DONT_CARE if base_preference == DrinkRecipe.IcePreference.REQUIRED else base_preference
	if base_preference != DrinkRecipe.IcePreference.DONT_CARE:
		return base_preference
	return DrinkRecipe.IcePreference.REQUIRED if randf() < 0.5 else DrinkRecipe.IcePreference.FORBIDDEN

static func create_order_from_recipe(recipe: DrinkRecipe, character_id: String = "", roll_ice: bool = true, stats: Node = null) -> DrinkOrder:
	if recipe == null:
		return DrinkOrder.new()
	var target_stats := _resolve_stats(stats)
	var order := DrinkOrder.from_recipe(recipe)
	order.character_id = character_id
	order.species_id = NPCRegistry.get_species_id_for(character_id)
	order.accepted_garnishes = recipe.accepted_garnishes.duplicate()
	if target_stats != null and not _has_ingredient_unlock("Garnishes", target_stats):
		order.garnishes.clear()
	if roll_ice:
		order.ice_preference = roll_ice_preference(recipe.ice_preference, target_stats)
	elif target_stats != null and not _has_ingredient_unlock("Ice", target_stats) and order.ice_preference == DrinkRecipe.IcePreference.REQUIRED:
		order.ice_preference = DrinkRecipe.IcePreference.DONT_CARE
	return order