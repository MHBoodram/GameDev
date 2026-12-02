class_name DrinkDefinitions
extends RefCounted

# - id / recipe_id (String)
# - display_name (String)
# - ingredients (Dictionary: ingredient_id -> ratio/amount)
# - garnishes (Array[String])
# - accepted_garnishes (Array[String])
# - processing_tags / processing (Array[String])
# - required_glass (String: "", "beer", "shot")
# - ice_preference (DrinkRecipe.IcePreference, defaults to DONT_CARE which allows Ice or No Ice)
# - is_alcoholic (bool)
# - allowed_species (Array[String], empty means any species)
# - disallowed_species (Array[String], species excluded from ordering)
# - allowed_characters (Array[String], character overrides allowed to order even if species is excluded)
# - disallowed_characters (Array[String], character overrides blocked from ordering even if species is allowed)

const GARNISHES: Array[String] = [
	"herb",
	"cherry",
	"olive",
	"lemon_whole",
	"lemon_half",
	"lemon_sliced",
	"ice_ball",
]

const DEFINITIONS: Array[Dictionary] = [
	{
		"id": "gum",
		"display_name": "Gum",
		"ingredients": {"gin": 0.5, "rum": 0.5},
		"garnishes": [],
		"processing_tags": ["shaken"],
		"ice_preference": DrinkRecipe.IcePreference.DONT_CARE,
	},
	{
		"id": "luigi_weggy",
		"display_name": "Luigi Weggy",
		"ingredients": {"blood": 1.0 / 3.0, "spirit": 1.0 / 3.0, "gin": 1.0 / 3.0},
		"garnishes": [],
		"processing_tags": [],
		"ice_preference": DrinkRecipe.IcePreference.DONT_CARE,
	},
	{
		"id": "golden_shot",
		"display_name": "Golden Shot",
		"ingredients": {"tequila": 0.5, "whiskey": 0.5},
		"garnishes": [],
		"processing_tags": [],
		"ice_preference": DrinkRecipe.IcePreference.DONT_CARE,
	},
	{
		"id": "silver_bullet",
		"display_name": "Silver Bullet",
		"ingredients": {"vodka": 0.5, "whiskey": 0.5},
		"garnishes": [],
		"processing_tags": [],
		"ice_preference": DrinkRecipe.IcePreference.DONT_CARE,
	},
	{
		"id": "brownie",
		"display_name": "Brownie",
		"ingredients": {"beer": 0.5, "rum": 0.5},
		"garnishes": [],
		"processing_tags": ["shaken"],
		"ice_preference": DrinkRecipe.IcePreference.DONT_CARE,
	},
	{
		"id": "exorcist",
		"display_name": "Exorcist",
		"ingredients": {"spirit": 0.5, "vodka": 0.5},
		"garnishes": [],
		"processing_tags": [],
		"ice_preference": DrinkRecipe.IcePreference.DONT_CARE,
	},
	{
		"id": "benny_drown",
		"display_name": "Benny Drown",
		"ingredients": {"blood": 0.5, "gin": 0.5},
		"garnishes": [],
		"processing_tags": [],
		"ice_preference": DrinkRecipe.IcePreference.DONT_CARE,
		"allowed_species": ["vampire"],
	},
	{
		"id": "charlie_charlie",
		"display_name": "Charlie Charlie",
		"ingredients": {"blood": 0.5, "spirit": 0.5},
		"garnishes": [],
		"processing_tags": ["shaken"],
		"ice_preference": DrinkRecipe.IcePreference.DONT_CARE,
		"allowed_species": ["vampire"],
	},
	{
		"id": "ginger",
		"display_name": "Ginger",
		"ingredients": {"beer": 0.5, "gin": 0.5},
		"garnishes": [],
		"processing_tags": [],
		"ice_preference": DrinkRecipe.IcePreference.DONT_CARE,
	},
	{
		"id": "the_old_man",
		"display_name": "The Old Man",
		"ingredients": {"whiskey": 0.5, "spirit": 0.5},
		"garnishes": [],
		"processing_tags": [],
		"ice_preference": DrinkRecipe.IcePreference.DONT_CARE,
	},
	{
		"id": "martini",
		"display_name": "Martini",
		"ingredients": {"gin": 0.5, "vodka": 0.5},
		"garnishes": [],
		"processing_tags": ["shaken"],
		"ice_preference": DrinkRecipe.IcePreference.DONT_CARE,
	},
	{
		"id": "fish_oil",
		"display_name": "\"Fish Oil\"",
		"ingredients": {"tequila": 0.5, "whiskey": 0.5},
		"garnishes": ["olive"],
		"processing_tags": [],
		"ice_preference": DrinkRecipe.IcePreference.DONT_CARE,
	},
	{
		"id": "the_king_slime",
		"display_name": "The King Slime",
		"ingredients": {
			"gin": 1.0 / 7.0,
			"spirit": 1.0 / 7.0,
			"beer": 1.0 / 7.0,
			"vodka": 1.0 / 7.0,
			"rum": 1.0 / 7.0,
			"whiskey": 1.0 / 7.0,
			"tequila": 1.0 / 7.0,
		},
		"garnishes": [],
		"processing_tags": [],
		"ice_preference": DrinkRecipe.IcePreference.DONT_CARE,
	},
	{
		"id": "the_king",
		"display_name": "The King",
		"ingredients": {"rum": 1.0 / 3.0, "vodka": 1.0 / 3.0, "tequila": 1.0 / 3.0},
		"garnishes": [],
		"processing_tags": ["shaken"],
		"ice_preference": DrinkRecipe.IcePreference.DONT_CARE,
	},
	{
		"id": "cherry_bomb",
		"display_name": "Cherry Bomb",
		"ingredients": {"spirit": 0.5, "rum": 0.5},
		"garnishes": ["cherry", "cherry"],
		"processing_tags": ["shaken"],
		"ice_preference": DrinkRecipe.IcePreference.DONT_CARE,
	},
	{
		"id": "the_queen",
		"display_name": "The Queen",
		"ingredients": {"gin": 1.0 / 3.0, "whiskey": 1.0 / 3.0, "tequila": 1.0 / 3.0},
		"garnishes": [],
		"processing_tags": [],
		"ice_preference": DrinkRecipe.IcePreference.DONT_CARE,
	},
	{
		"id": "bishop",
		"display_name": "Bishop",
		"ingredients": {"spirit": 0.5, "gin": 0.5},
		"garnishes": [],
		"processing_tags": ["shaken"],
		"ice_preference": DrinkRecipe.IcePreference.REQUIRED,
	},
	{
		"id": "rook",
		"display_name": "Rook",
		"ingredients": {"spirit": 1.0},
		"garnishes": ["lemon_half"],
		"processing_tags": [],
		"ice_preference": DrinkRecipe.IcePreference.DONT_CARE,
	},
	{
		"id": "the_knight",
		"display_name": "The knight",
		"ingredients": {"beer": 1.0 / 3.0, "vodka": 1.0 / 3.0, "tequila": 1.0 / 3.0},
		"garnishes": ["olive"],
		"processing_tags": ["shaken"],
		"ice_preference": DrinkRecipe.IcePreference.REQUIRED,
	},
	{
		"id": "pawn",
		"display_name": "Pawn",
		"ingredients": {"gin": 1.0},
		"garnishes": ["olive"],
		"processing_tags": [],
		"ice_preference": DrinkRecipe.IcePreference.DONT_CARE,
	},
	{
		"id": "bloody_mary",
		"display_name": "Bloody Mary",
		"ingredients": {"blood": 0.5, "vodka": 0.5},
		"garnishes": ["olive"],
		"processing_tags": ["shaken"],
		"ice_preference": DrinkRecipe.IcePreference.DONT_CARE,
	},
	{
		"id": "gege",
		"display_name": "GeGe",
		"ingredients": {"beer": 0.5, "gin": 0.5},
		"garnishes": [],
		"processing_tags": ["shaken"],
		"ice_preference": DrinkRecipe.IcePreference.DONT_CARE,
	},
	{
		"id": "pot_of_greed",
		"display_name": "Pot of Greed",
		"ingredients": {"gin": 0.5, "spirit": 0.5},
		"garnishes": [],
		"processing_tags": ["shaken"],
		"ice_preference": DrinkRecipe.IcePreference.DONT_CARE,
	},
	{
		"id": "blue_baby",
		"display_name": "Blue Baby",
		"ingredients": {"spirit": 0.5, "beer": 0.5},
		"garnishes": [],
		"processing_tags": [],
		"ice_preference": DrinkRecipe.IcePreference.DONT_CARE,
	},
	{
		"id": "bingo",
		"display_name": "BINGO",
		"ingredients": {"rum": 0.25, "whiskey": 0.25, "gin": 0.25, "vodka": 0.25},
		"garnishes": [],
		"processing_tags": ["shaken"],
		"ice_preference": DrinkRecipe.IcePreference.REQUIRED,
	},
	{
		"id": "pirate_token",
		"display_name": "Pirate Token",
		"ingredients": {"rum": 0.5, "tequila": 0.5},
		"garnishes": [],
		"processing_tags": ["shaken"],
		"ice_preference": DrinkRecipe.IcePreference.DONT_CARE,
	},
]