# Persistent run stats autoload holding money reputation unlocks and spawn modifiers
# Synced with NPCRegistry and UpgradeRegistry so new characters and upgrades register automatically
extends Node

signal money_changed(new_value: float, delta: float)
signal overall_reputation_changed(new_value: float, delta: float)
signal species_reputation_changed(species_name: String, new_value: float, delta: float)
signal character_reputation_changed(character_name: String, new_value: float, delta: float)

const MIN_INGREDIENT_UNLOCK_NIGHT: int = 3 # earliest night garnishes or ice appear as picks
const INITIAL_MONEY: float = 0.0

const INGREDIENT_UNLOCK_NIGHTS := { # displays unlock night hints in UI
	"Hand": 1,
	"Knife": 2,
	"Blood": 2,
	"Garnishes": 3,
	"Ice": 3,
}

const INGREDIENT_BASE_COST: int = 40
const INGREDIENT_COST_OVERRIDES := {}
const INGREDIENT_COST_PER_NIGHT_ADD: float = 0.0
const INGREDIENT_COST_PER_NIGHT_MULT: float = 1.25

const DEFAULT_UNLOCKS := { # starting unlock state copied on every new run
	"Drinks" :{
		"gin" : true,
		"rum" : false,
		"vodka" : false,
		"spirit" : false,
		"tequila" : false,
		"whiskey" : false,
	},
	"Ingredients":{
		"Knife" : false,
		"Blood" : false,
		"Fishing_Rod" : false,
		"Mag" : false,
		"Garnishes" : false,
		"Ice" : false
	},
	"Tools":{
		"Hand" : false,
		"Knife" : false,
		"Mag" : false,
		"Fishing_Rod" : false
	},
	"Upgrades":{},
	"Recipes":{
		"BLOODY MARY" : false,
		"Classic Mojito" : false,
	}
}

var previous_money : float = 0 # saved at shift start so restarts restore prior coins
var money : float = INITIAL_MONEY # current player coins
var overall_reputation : float = 0.0 # global tip bonus multiplier
var reputation_species : Dictionary = {} # total reputation per species display name
var night_species_delta : Dictionary = {} # species rep gained or lost this night
var reputation_characters : Dictionary = {}
var night_character_delta : Dictionary = {}
var night_overall_delta : float = 0.0
var overall_marketing : float = 1.0 # scales overall customer spawn speed
var character_marketing : Dictionary = {} # per character spawn weight multiplier
var species_banners : Dictionary = {} # banner upgrade levels keyed by species name
var character_banners : Dictionary = {} # banner upgrade levels keyed by character name

var night_drinks_earned: float = 0.0
var night_tips_earned: float = 0.0
var night_instant_refill_spent: float = 0.0
var night_jukebox_spent: float = 0.0
var night_shortest_wait: float = -1.0
var night_timeouts: int = 0
var night_perfect_drinks: int = 0
var night_longest_combo: int = 0

var unlocks : Dictionary = DEFAULT_UNLOCKS.duplicate(true) # unlocked drinks tools and upgrades

var unlock_passive: Dictionary = {} # level counters for repeatable upgrades
var _night_start_snapshot: Dictionary = {}

var last_night_ingredient: String = ""

func _ready() -> void:
	sync_species_registry()
	sync_character_registry()
	sync_upgrade_registry()

# Clears all progression unlocks and reputation when starting a new game
func reset_for_new_game() -> void:
	previous_money = 0.0
	money = INITIAL_MONEY
	overall_reputation = 0.0
	reputation_species.clear()
	night_species_delta.clear()
	reputation_characters.clear()
	night_character_delta.clear()
	overall_marketing = 1.0
	character_marketing.clear()
	species_banners.clear()
	character_banners.clear()
	unlocks = DEFAULT_UNLOCKS.duplicate(true)
	unlock_passive.clear()
	clear_night_start_snapshot()
	UpgradeRegistry.reset_all_upgrades(self)
	sync_species_registry()
	sync_character_registry()
	sync_upgrade_registry()
	reset_night_stats()

func has_night_start_snapshot() -> bool:
	return not _night_start_snapshot.is_empty()

func clear_night_start_snapshot() -> void:
	_night_start_snapshot.clear()

func save_night_start_snapshot() -> void:
	previous_money = money
	_night_start_snapshot = {
		"money": money,
		"previous_money": previous_money,
		"overall_reputation": overall_reputation,
		"reputation_species": reputation_species.duplicate(true),
		"reputation_characters": reputation_characters.duplicate(true),
		"overall_marketing": overall_marketing,
		"character_marketing": character_marketing.duplicate(true),
		"species_banners": species_banners.duplicate(true),
		"character_banners": character_banners.duplicate(true),
		"unlocks": unlocks.duplicate(true),
		"unlock_passive": unlock_passive.duplicate(true),
	}

func restore_night_start_snapshot() -> bool:
	if _night_start_snapshot.is_empty():
		money = previous_money
		reset_night_stats()
		return false
	money = float(_night_start_snapshot.get("money", previous_money))
	previous_money = float(_night_start_snapshot.get("previous_money", money))
	overall_reputation = float(_night_start_snapshot.get("overall_reputation", 0.0))
	reputation_species = (_night_start_snapshot.get("reputation_species", {}) as Dictionary).duplicate(true)
	reputation_characters = (_night_start_snapshot.get("reputation_characters", {}) as Dictionary).duplicate(true)
	overall_marketing = float(_night_start_snapshot.get("overall_marketing", 1.0))
	character_marketing = (_night_start_snapshot.get("character_marketing", {}) as Dictionary).duplicate(true)
	species_banners = (_night_start_snapshot.get("species_banners", {}) as Dictionary).duplicate(true)
	character_banners = (_night_start_snapshot.get("character_banners", {}) as Dictionary).duplicate(true)
	unlocks = (_night_start_snapshot.get("unlocks", DEFAULT_UNLOCKS) as Dictionary).duplicate(true)
	unlock_passive = (_night_start_snapshot.get("unlock_passive", {}) as Dictionary).duplicate(true)
	reset_night_stats()
	return true

# Ensures every reputation species from NPCRegistry has dictionary keys
func sync_species_registry() -> void:
	for sp_info in NPCRegistry.get_reputation_species_list():
		_ensure_species_entry(str(sp_info["display_name"]))

# Ensures every registered character has marketing and reputation entries
func sync_character_registry() -> void:
	sync_species_registry()
	for ch in NPCRegistry.get_all_characters():
		if not ch.can_have_reputation and not ch.can_spawn_randomly and not ch.can_be_marketed:
			continue
		_ensure_character_entry(ch.display_name, ch.default_marketing_weight)

func sync_upgrade_registry() -> void:
	UpgradeRegistry.sync_with_player_stats(self)

func get_all_upgrades() -> Array[UpgradeDef]:
	return UpgradeRegistry.get_all_upgrades()

func get_upgrade_level(upgrade_id: String) -> int:
	return UpgradeRegistry.get_level(upgrade_id, self)

# Purchases or increments an upgrade through UpgradeRegistry
func unlock_upgrade(upgrade_id: String, levels: int = 1) -> bool:
	return UpgradeRegistry.unlock_upgrade(upgrade_id, self, levels)

func unlock_all_upgrades() -> void:
	sync_species_registry()
	sync_character_registry()
	UpgradeRegistry.unlock_all_upgrades(self)

func _ensure_species_entry(key: String) -> void:
	if not reputation_species.has(key):
		reputation_species[key] = 0.0
	if not night_species_delta.has(key):
		night_species_delta[key] = 0.0
	if not species_banners.has(key):
		species_banners[key] = 0

func _ensure_character_entry(key: String, default_marketing: float = 1.0) -> void:
	if not reputation_characters.has(key):
		reputation_characters[key] = 0.0
	if not night_character_delta.has(key):
		night_character_delta[key] = 0.0
	if not character_marketing.has(key):
		character_marketing[key] = default_marketing
	if not character_banners.has(key):
		character_banners[key] = 0

func has_unlock(category: String, key: String) -> bool:
	if not unlocks.has(category):
		return false
	var cat_dict: Dictionary = unlocks[category]
	if cat_dict.has(key):
		return bool(cat_dict[key])
	var target_lower := key.to_lower()
	for k in cat_dict.keys():
		if str(k).to_lower() == target_lower:
			return bool(cat_dict[k])
	return false

func is_tool_ingredient(item_id: String) -> bool:
	var target_lower := item_id.to_lower().strip_edges()
	if target_lower == "knife" or target_lower == "mag" or target_lower == "fishing_rod" or target_lower == "hand":
		return true
	if unlocks.has("Tools"):
		for k in unlocks["Tools"].keys():
			if str(k).to_lower().strip_edges() == target_lower:
				return true
	return false

func get_ingredient_unlock_night(item_id: String) -> int:
	var target_lower := item_id.to_lower().strip_edges()
	for k in INGREDIENT_UNLOCK_NIGHTS.keys():
		if str(k).to_lower().strip_edges() == target_lower:
			return int(INGREDIENT_UNLOCK_NIGHTS[k])
	if is_tool_ingredient(item_id):
		return 0
	return MIN_INGREDIENT_UNLOCK_NIGHT

func can_offer_ingredient_free_pick(item_id: String, night_number: int) -> bool:
	var target_lower := item_id.to_lower().strip_edges()
	if night_number == 1:
		return target_lower == "knife"
	if is_tool_ingredient(item_id):
		return true
	if target_lower == "garnishes" or target_lower == "ice":
		return night_number >= MIN_INGREDIENT_UNLOCK_NIGHT
	return true

func can_buy_ingredient_in_shop(item_id: String, night_number: int) -> bool:
	var target_lower := item_id.to_lower().strip_edges()
	if night_number == 1:
		return target_lower == "knife"
	if is_tool_ingredient(item_id):
		return true
	if target_lower == "garnishes" or target_lower == "ice":
		return night_number >= MIN_INGREDIENT_UNLOCK_NIGHT
	return true

func get_ingredient_shop_cost(item_id: String, night_number: int) -> int:
	var base_cost := INGREDIENT_BASE_COST
	var target_lower := item_id.to_lower().strip_edges()
	for k in INGREDIENT_COST_OVERRIDES.keys():
		if str(k).to_lower().strip_edges() == target_lower:
			base_cost = int(INGREDIENT_COST_OVERRIDES[k])
			break
	var night_idx := float(maxi(0, night_number - 1))
	var cost := (float(base_cost) + INGREDIENT_COST_PER_NIGHT_ADD * night_idx) * pow(maxf(INGREDIENT_COST_PER_NIGHT_MULT, 0.01), night_idx)
	return maxi(1, roundi(cost))

func has_knife_unlock(fallback_when_missing: bool = true) -> bool:
	if unlocks.has("Ingredients") and unlocks["Ingredients"].has("Knife"):
		return has_unlock("Ingredients", "Knife")
	if unlocks.has("Tools") and unlocks["Tools"].has("Knife"):
		return has_unlock("Tools", "Knife")
	return fallback_when_missing

func is_tool_unlocked(tool_id: String) -> bool:
	var clean_id := tool_id.to_lower().strip_edges()
	if clean_id == "" or clean_id == "hand":
		return true
	return has_unlock("Tools", clean_id) or has_unlock("Ingredients", clean_id)

# Unlocks a tool and syncs matching ingredient entries like Blood for Knife
func unlock_tool(tool_id: String) -> void:
	var clean_id := tool_id.to_lower().strip_edges()
	if clean_id == "":
		return
	if not unlocks.has("Tools"):
		unlocks["Tools"] = {}
	var tools_dict: Dictionary = unlocks["Tools"]
	var matched_key := ""
	for k in tools_dict.keys():
		if str(k).to_lower() == clean_id:
			matched_key = str(k)
			break
	if matched_key == "":
		matched_key = tool_id
	tools_dict[matched_key] = true

	if unlocks.has("Ingredients"):
		var ing_dict: Dictionary = unlocks["Ingredients"]
		for k in ing_dict.keys():
			if str(k).to_lower() == clean_id:
				var was_unlocked := bool(ing_dict[k])
				ing_dict[k] = true
				if not was_unlocked:
					NPCRegistry.on_ingredient_unlocked(str(k), self)
		if clean_id == "knife" and ing_dict.has("Blood"):
			var had_blood := bool(ing_dict["Blood"])
			ing_dict["Blood"] = true
			if not had_blood:
				NPCRegistry.on_ingredient_unlocked("Blood", self)

func reset_tool_unlocks() -> void:
	if unlocks.has("Tools"):
		for k in unlocks["Tools"].keys():
			unlocks["Tools"][k] = (str(k).to_lower() == "hand")
	if unlocks.has("Ingredients"):
		for tool_key in ["Knife", "Mag", "Fishing_Rod"]:
			for k in unlocks["Ingredients"].keys():
				if str(k).to_lower() == tool_key.to_lower():
					unlocks["Ingredients"][k] = false

func set_character_marketing(character_name: String, value: float) -> void:
	var key := _find_character_key(character_name)
	character_marketing[key] = value

# Updates money notifies gameplay_ui and emits money_changed for HUD popups
func _change_money(new_value: float, source: Variant = null) -> void:
	var old_money: float = money
	var delta: float = new_value - old_money
	money = new_value
	print("[money]: ", money)
	if GameState.gameplay_ui:
		GameState.gameplay_ui._change_money(new_value, source)
	if not is_zero_approx(delta):
		money_changed.emit(money, delta)

func _find_species_key(species_or_character: String) -> String:
	sync_species_registry()
	var info := NPCRegistry.get_species_info(species_or_character)
	if not info.is_empty():
		var sp_name := str(info["display_name"])
		_ensure_species_entry(sp_name)
		return sp_name
	var clean_lower := species_or_character.to_lower().strip_edges()
	for key: String in reputation_species.keys():
		if key.to_lower() == clean_lower:
			return key
	var fallback_info := NPCRegistry.get_species_info_or_default("HUMAN")
	var fallback_name := str(fallback_info.get("display_name", "Human"))
	_ensure_species_entry(fallback_name)
	return fallback_name

func _find_character_key(character_name: String) -> String:
	var ch := NPCRegistry.get_character(character_name)
	if ch:
		_ensure_character_entry(ch.display_name, ch.default_marketing_weight)
		return ch.display_name
	for key: String in reputation_characters.keys():
		if key.to_lower() == character_name.to_lower():
			return key
	var fallback_ch := NPCRegistry.get_character_or_default("scott")
	if fallback_ch:
		_ensure_character_entry(fallback_ch.display_name, fallback_ch.default_marketing_weight)
		return fallback_ch.display_name
	return "Scott"

func add_overall_reputation(amount: float) -> void:
	var old_rep: float = overall_reputation
	if amount > 0.0:
		overall_reputation += amount
	var applied_delta: float = overall_reputation - old_rep
	night_overall_delta += applied_delta
	print("[overall_reputation]: ", overall_reputation)
	if not is_zero_approx(applied_delta):
		overall_reputation_changed.emit(overall_reputation, applied_delta)

func change_overall_reputation(delta: float) -> void:
	var old_rep: float = overall_reputation
	var updated_rep: float = maxf(0.0, old_rep + delta)
	var applied_delta: float = updated_rep - old_rep
	overall_reputation = updated_rep
	night_overall_delta += applied_delta
	print("[overall_reputation]: ", overall_reputation)
	var display_delta: float = applied_delta if not is_zero_approx(applied_delta) else delta
	if not is_zero_approx(display_delta):
		overall_reputation_changed.emit(overall_reputation, display_delta)

func get_species_reputation(species_or_character: String) -> float:
	var key: String = _find_species_key(species_or_character)
	return float(reputation_species.get(key, 0.0))

# Adjusts reputation for a species and records the night delta for summary screen
func change_species_reputation(species_or_character: String, delta: float) -> void:
	var key: String = _find_species_key(species_or_character)
	var current_rep: float = float(reputation_species.get(key, 0.0))
	var updated_rep: float = maxf(0.0, current_rep + delta)
	var applied_delta: float = updated_rep - current_rep
	reputation_species[key] = updated_rep
	night_species_delta[key] = float(night_species_delta.get(key, 0.0)) + applied_delta
	print("[species_reputation]: ", key, " = ", reputation_species[key])
	print("[night_species_delta]: ", key, " = ", night_species_delta[key])
	var display_delta: float = applied_delta if not is_zero_approx(applied_delta) else delta
	if not is_zero_approx(display_delta):
		species_reputation_changed.emit(key, updated_rep, display_delta)
		character_reputation_changed.emit(key, updated_rep, display_delta)

func get_character_reputation(character_name: String) -> float:
	return get_species_reputation(character_name)

func change_character_reputation(character_name: String, delta: float) -> void:
	change_species_reputation(character_name, delta)

# Returns species with largest reputation gain during current night
func get_highest_gaining_species() -> String:
	sync_species_registry()
	var species_list := NPCRegistry.get_reputation_species_list()
	var highest_sp: String = str(species_list[0]["display_name"]) if not species_list.is_empty() else "Human"
	var highest_gain: float = -INF
	for sp_key: String in night_species_delta.keys():
		var gain: float = float(night_species_delta[sp_key])
		if gain > highest_gain:
			highest_gain = gain
			highest_sp = sp_key
	return highest_sp

# Returns species with largest reputation gain during current night
func get_highest_gaining_character() -> String:
	return get_highest_gaining_species()

func reset_night_reputation_gains() -> void:
	night_overall_delta = 0.0
	for sp_key: String in night_species_delta.keys():
		night_species_delta[sp_key] = 0.0
	for char_key: String in night_character_delta.keys():
		night_character_delta[char_key] = 0.0

func reset_night_stats() -> void:
	reset_night_reputation_gains()
	night_drinks_earned = 0.0
	night_tips_earned = 0.0
	night_instant_refill_spent = 0.0
	night_jukebox_spent = 0.0
	night_shortest_wait = -1.0
	night_timeouts = 0
	night_perfect_drinks = 0
	night_longest_combo = 0

func record_night_earnings(drinks_amt: float, tips_amt: float, total_paid: float) -> void:
	var safe_total := maxf(0.0, total_paid)
	var safe_drinks := maxf(0.0, drinks_amt)
	var safe_tips := maxf(0.0, tips_amt)
	var sum_parts := safe_drinks + safe_tips
	if safe_total <= 0.001:
		return
	if sum_parts <= 0.001:
		night_drinks_earned += safe_total
	else:
		var scale := safe_total / sum_parts
		night_drinks_earned += safe_drinks * scale
		night_tips_earned += safe_tips * scale

func record_instant_refill_expense(cost: float) -> void:
	if cost > 0.0:
		night_instant_refill_spent += cost

func record_jukebox_expense(cost: float) -> void:
	if cost > 0.0:
		night_jukebox_spent += cost

func record_customer_wait(wait_seconds: float) -> void:
	if wait_seconds < 0.0:
		return
	if night_shortest_wait < 0.0 or wait_seconds < night_shortest_wait:
		night_shortest_wait = wait_seconds

func record_customer_timeout() -> void:
	night_timeouts += 1

func record_perfect_drink() -> void:
	night_perfect_drinks += 1

func record_combo_streak(streak: int) -> void:
	if streak > night_longest_combo:
		night_longest_combo = streak

func get_spawn_rate() -> float:
	var rate: float = 1.0 * overall_marketing
	return rate

# Computes a character final spawn weight using base weight marketing and banners
func get_character_spawn_weight(character_name: String) -> float:
	var ch := NPCRegistry.get_character(character_name)
	var key: String = ch.display_name if ch else _find_character_key(character_name)
	if ch:
		_ensure_character_entry(ch.display_name, ch.default_marketing_weight)
	var base_weight: float = ch.get_base_spawn_weight() if ch else 5.0

	var marketing_multiplier: float = float(character_marketing.get(key, 1.0))
	var species_name: String = ch.get_species_display_name() if ch else _find_species_key(character_name)
	var species_key: String = _find_species_key(species_name)
	var banner_val: Variant = species_banners.get(species_key, 0)
	var banner_level: int = 0
	if banner_val is bool:
		banner_level = 1 if (banner_val as bool) else 0
	elif banner_val is int or banner_val is float:
		banner_level = int(banner_val)

	var banner_step: float = 1.0
	var banner_upgrade_id := species_key + " Banner"
	if UpgradeRegistry.get_upgrade(banner_upgrade_id) != null:
		banner_step = UpgradeRegistry.get_effect_step(banner_upgrade_id, 1.0)

	var banner_multiplier: float = 1.0 + float(banner_level) * banner_step
	var final_weight: float = base_weight * marketing_multiplier * banner_multiplier
	print("[character_weight]: ", key, " = ", final_weight)
	return final_weight

func _check_upgrades(id: String, type: String):
	if type == "Upgrades":
		return has_unlock("Upgrades", id)
	return unlocks[type][id]
