extends Control

const SUMMARY_FF_SCOPE := "afternight_summary"

const GAIN_COLOR := Color(0.18, 0.56, 0.14, 1.0)
const LOSS_COLOR := Color(0.82, 0.14, 0.12, 1.0)
const NEUTRAL_COLOR := InkTheme.INK_SOFT

@export var summary_fast_forward_duration: float = FastForward.DEFAULT_DURATION

@onready var item_scene = preload("res://UI/After_night/ItemButton.tscn")

@onready var info_label: Label = $TextureRect/VBoxContainer/InfoLabel
@onready var status_label: Label = $TextureRect/VBoxContainer/StatusLabel
@onready var top_species_label: Label = $TextureRect/VBoxContainer/TopSpeciesLabel
@onready var pay_quota_button: Button = $TextureRect/VBoxContainer/PayQuotaButton
@onready var buy_ingredient_button: Button = $TextureRect/VBoxContainer/BuyIngredientButton
@onready var buy_marketing_button: Button = $TextureRect/VBoxContainer/BuyMarketingButton
@onready var restart_button: Button = $TextureRect/VBoxContainer/RestartButton
@onready var next_night_button: Button = $TextureRect/VBoxContainer/NextNightButton

@onready var top_species_row: HBoxContainer = $Recipt/Recipt/VBoxContainer/Top_species
@onready var top_species_title: Label = $Recipt/Recipt/VBoxContainer/Top_species/Top_Species
@onready var top_species_sprite: Sprite2D = $Recipt/Recipt/VBoxContainer/Top_species/SpriteHolder/Top_species_sprite
@onready var top_species_name_label: Label = $Recipt/Recipt/VBoxContainer/Top_species/Label
@onready var finance_header: Label = $Recipt/Recipt/VBoxContainer/Columns/FinanceColumn/FinanceHeader
@onready var drinks_row: HBoxContainer = $Recipt/Recipt/VBoxContainer/Columns/FinanceColumn/Drinks
@onready var drinks_number: Label = $Recipt/Recipt/VBoxContainer/Columns/FinanceColumn/Drinks/Number
@onready var tips_row: HBoxContainer = $Recipt/Recipt/VBoxContainer/Columns/FinanceColumn/Tips
@onready var tips_number: Label = $Recipt/Recipt/VBoxContainer/Columns/FinanceColumn/Tips/Number
@onready var earning_row: HBoxContainer = $Recipt/Recipt/VBoxContainer/Columns/FinanceColumn/Earning
@onready var earning_number: Label = $Recipt/Recipt/VBoxContainer/Columns/FinanceColumn/Earning/Number
@onready var finance_divider_1: ColorRect = $Recipt/Recipt/VBoxContainer/Columns/FinanceColumn/FinanceDivider1
@onready var quota_row: HBoxContainer = $Recipt/Recipt/VBoxContainer/Columns/FinanceColumn/Quota
@onready var quota_number: Label = $Recipt/Recipt/VBoxContainer/Columns/FinanceColumn/Quota/Number
@onready var instant_refill_row: HBoxContainer = $Recipt/Recipt/VBoxContainer/Columns/FinanceColumn/InstantRefill
@onready var instant_refill_number: Label = $Recipt/Recipt/VBoxContainer/Columns/FinanceColumn/InstantRefill/Number
@onready var jukebox_row: HBoxContainer = $Recipt/Recipt/VBoxContainer/Columns/FinanceColumn/Jukebox
@onready var jukebox_number: Label = $Recipt/Recipt/VBoxContainer/Columns/FinanceColumn/Jukebox/Number
@onready var expenses_row: HBoxContainer = $Recipt/Recipt/VBoxContainer/Columns/FinanceColumn/Expenses
@onready var expenses_number: Label = $Recipt/Recipt/VBoxContainer/Columns/FinanceColumn/Expenses/Number
@onready var finance_divider_2: ColorRect = $Recipt/Recipt/VBoxContainer/Columns/FinanceColumn/FinanceDivider2
@onready var profits_label: Label = $Recipt/Recipt/VBoxContainer/Columns/FinanceColumn/Profits
@onready var proft_number: Label = $Recipt/Recipt/VBoxContainer/Columns/FinanceColumn/Profit_number
@onready var stats_card: PanelContainer = $Recipt/Recipt/VBoxContainer/Columns/StatsCard
@onready var stats_header: Label = $Recipt/Recipt/VBoxContainer/Columns/StatsCard/StatsVBox/StatsHeader
@onready var rep_section: VBoxContainer = $Recipt/Recipt/VBoxContainer/Columns/StatsCard/StatsVBox/RepSection
@onready var overall_rep_value: Label = $Recipt/Recipt/VBoxContainer/Columns/StatsCard/StatsVBox/RepSection/OverallRep/Value
@onready var species_rep_list: VBoxContainer = $Recipt/Recipt/VBoxContainer/Columns/StatsCard/StatsVBox/RepSection/SpeciesRepList
@onready var stats_divider: ColorRect = $Recipt/Recipt/VBoxContainer/Columns/StatsCard/StatsVBox/StatsDivider
@onready var shift_stats_section: VBoxContainer = $Recipt/Recipt/VBoxContainer/Columns/StatsCard/StatsVBox/ShiftStatsSection
@onready var shortest_wait_value: Label = $Recipt/Recipt/VBoxContainer/Columns/StatsCard/StatsVBox/ShiftStatsSection/ShortestWait/Value
@onready var timeouts_value: Label = $Recipt/Recipt/VBoxContainer/Columns/StatsCard/StatsVBox/ShiftStatsSection/Timeouts/Value
@onready var perfect_drinks_value: Label = $Recipt/Recipt/VBoxContainer/Columns/StatsCard/StatsVBox/ShiftStatsSection/PerfectDrinks/Value
@onready var longest_combo_value: Label = $Recipt/Recipt/VBoxContainer/Columns/StatsCard/StatsVBox/ShiftStatsSection/LongestCombo/Value

@onready var marketing_container: GridContainer = $Marketing/Marketing/VBoxContainer/HBoxContainer/Marketing/GridContainer
@onready var ingredient_container: GridContainer = $Marketing/Marketing/VBoxContainer/HBoxContainer/Ingredient/GridContainer


var shopping_cart: Dictionary = {
	"Drinks":
		{

		},
	"Marketing":
		{

		},
	"Ingredients":
		{

		}
}
var quota_paid: bool = false
var ingredient_bought: bool = false
var marketing_bought: bool = false
var _owns_summary_scope: bool = false
var _bold_font: FontVariation = null

const MANDATORY_INGREDIENT_COST: float = 50.0
const MANDATORY_MARKETING_COST: float = 50.0

func _ready() -> void:
	_apply_ink_theme()
	if is_instance_valid(top_species_title):
		top_species_title.text = "Top Species:"
	pay_quota_button.pressed.connect(_on_pay_quota_pressed)
	buy_ingredient_button.pressed.connect(_on_buy_ingredient_pressed)
	buy_marketing_button.pressed.connect(_on_buy_marketing_pressed)
	restart_button.pressed.connect(_on_restart_pressed)
	next_night_button.pressed.connect(_on_next_night_pressed)
	_refresh_display()

func _apply_ink_theme() -> void:
	theme = InkTheme.get_theme()
	InkTheme.ensure_color_rect_paper($TextureRect, "cream", false)
	InkTheme.ensure_color_rect_paper($Recipt/Recipt, "cream", false)
	InkTheme.ensure_color_rect_paper($Marketing/Marketing, "cream", false)

	InkTheme.apply_panel_variant(stats_card, "kraft", false, Vector4(12.0, 10.0, 12.0, 10.0))

	for div_node in [
		$Recipt/Recipt/VBoxContainer/HeaderDivider,
		finance_divider_1,
		finance_divider_2,
		stats_divider,
	]:
		if is_instance_valid(div_node):
			InkTheme.style_divider(div_node as Control, false)

	_bold_font = FontVariation.new()
	_bold_font.base_font = InkTheme.get_font()
	_bold_font.variation_embolden = 0.75
	if is_instance_valid(profits_label):
		profits_label.add_theme_font_override("font", _bold_font)
		profits_label.add_theme_color_override("font_outline_color", InkTheme.INK_DARK)
		profits_label.add_theme_constant_override("outline_size", 1)
	if is_instance_valid(proft_number):
		proft_number.add_theme_font_override("font", _bold_font)
		proft_number.add_theme_constant_override("outline_size", 1)

	InkTheme.apply_button_variant(pay_quota_button, "paper", false, 28)
	InkTheme.apply_button_variant(buy_ingredient_button, "paper", false, 28)
	InkTheme.apply_button_variant(buy_marketing_button, "paper", false, 28)
	InkTheme.apply_button_variant(restart_button, "muted", false, 28)
	InkTheme.apply_button_variant(next_night_button, "primary", false, 28)
	InkTheme.apply_button_variant($Recipt/Recipt/Reset, "primary", false, 38)
	InkTheme.apply_button_variant($Marketing/Marketing/VBoxContainer/Last/next_night, "primary", false, 40)
	InkTheme.apply_button_variant($Stats, "paper", false, 36)

func _exit_tree() -> void:
	if _owns_summary_scope:
		_owns_summary_scope = false
		FastForward.end_scope(SUMMARY_FF_SCOPE)

func _format_rep_delta(delta: float) -> String:
	var rounded_1 := snappedf(delta, 0.1)
	if absf(rounded_1) < 0.05:
		return "0"
	var num_str := str(roundi(absf(rounded_1))) if absf(rounded_1 - roundf(rounded_1)) < 0.05 else ("%.1f" % absf(rounded_1))
	return ("+" + num_str) if rounded_1 > 0.0 else ("-" + num_str)

func _rep_delta_color(delta: float) -> Color:
	if delta > 0.05:
		return GAIN_COLOR
	if delta < -0.05:
		return LOSS_COLOR
	return NEUTRAL_COLOR

func _populate_reputation_summary() -> void:
	PlayerStats.sync_species_registry()
	if is_instance_valid(overall_rep_value):
		var ov_delta := PlayerStats.night_overall_delta
		overall_rep_value.text = _format_rep_delta(ov_delta)
		overall_rep_value.add_theme_color_override("font_color", _rep_delta_color(ov_delta))

	if not is_instance_valid(species_rep_list):
		return
	for child in species_rep_list.get_children():
		species_rep_list.remove_child(child)
		child.queue_free()

	var ink_font := InkTheme.get_font()
	for sp_info in NPCRegistry.get_reputation_species_list():
		var sp_name := str(sp_info["display_name"])
		var sp_icon_key := str(sp_info["icon_key"])

		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var name_lbl := Label.new()
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.add_theme_font_override("font", ink_font)
		name_lbl.add_theme_font_size_override("font_size", 22)
		name_lbl.add_theme_color_override("font_color", InkTheme.INK_DARK)
		name_lbl.add_theme_constant_override("outline_size", 0)
		var label_str := ("{%s} %s:" % [sp_icon_key, sp_name]) if TextIcons.has_icon(sp_icon_key) else (sp_name + ":")
		TextIcons.set_text(name_lbl, label_str)
		row.add_child(name_lbl)

		var delta_val := float(PlayerStats.night_species_delta.get(sp_name, 0.0))
		var val_lbl := Label.new()
		val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		val_lbl.add_theme_font_override("font", ink_font)
		val_lbl.add_theme_font_size_override("font_size", 22)
		val_lbl.add_theme_color_override("font_color", _rep_delta_color(delta_val))
		val_lbl.add_theme_constant_override("outline_size", 0)
		val_lbl.text = _format_rep_delta(delta_val)
		row.add_child(val_lbl)

		species_rep_list.add_child(row)

func _populate_shift_stats() -> void:
	if is_instance_valid(shortest_wait_value):
		shortest_wait_value.text = "--" if PlayerStats.night_shortest_wait < 0.0 else ("%.1fs" % PlayerStats.night_shortest_wait)
	if is_instance_valid(timeouts_value):
		timeouts_value.text = str(PlayerStats.night_timeouts)
	if is_instance_valid(perfect_drinks_value):
		perfect_drinks_value.text = str(PlayerStats.night_perfect_drinks)
	if is_instance_valid(longest_combo_value):
		longest_combo_value.text = ("x%d" % PlayerStats.night_longest_combo) if PlayerStats.night_longest_combo > 0 else "0"

func prepare_receipt_paper() -> void:
	if is_instance_valid(stats_card):
		stats_card.hide()
	for ctrl in [
		top_species_row, finance_header, drinks_row, tips_row, earning_row,
		finance_divider_1, quota_row, instant_refill_row, jukebox_row, expenses_row,
		finance_divider_2, profits_label, proft_number,
		stats_header, rep_section, stats_divider, shift_stats_section
	]:
		if is_instance_valid(ctrl):
			ctrl.hide()

func _display_recipt() -> void:
	var owns_scope := not FastForward.has_scope(SUMMARY_FF_SCOPE)
	if owns_scope:
		_owns_summary_scope = true
		FastForward.begin_scope(SUMMARY_FF_SCOPE, {
			"duration": summary_fast_forward_duration,
			"allow_when_dialogue_open": true,
			"priority": 50,
		})

	prepare_receipt_paper()
	stats_card.show()

	var drinks_earned: float = PlayerStats.night_drinks_earned
	var tips_earned: float = PlayerStats.night_tips_earned
	var revenue: float = drinks_earned + tips_earned
	var quota: float = GameState.get_night_quota(GameState.night)
	var refill_unlocked: bool = UpgradeRegistry.is_unlocked("Instant Refill", PlayerStats)
	var jukebox_unlocked: bool = UpgradeRegistry.is_unlocked("Jukebox", PlayerStats)
	var refill_spent: float = PlayerStats.night_instant_refill_spent
	var jukebox_spent: float = PlayerStats.night_jukebox_spent
	var total_expenses: float = quota + refill_spent + jukebox_spent
	var total_profit: float = revenue - total_expenses
	var net_balance: float = PlayerStats.money - quota

	NumberInterpolator.set_number(drinks_number, 0.0, " {coin}")
	NumberInterpolator.set_number(tips_number, 0.0, " {coin}")
	NumberInterpolator.set_number(earning_number, 0.0, " {coin}")
	NumberInterpolator.set_number(quota_number, 0.0, " {coin}")
	NumberInterpolator.set_number(instant_refill_number, 0.0, " {coin}")
	NumberInterpolator.set_number(jukebox_number, 0.0, " {coin}")
	NumberInterpolator.set_number(expenses_number, 0.0, " {coin}")
	_populate_reputation_summary()
	_populate_shift_stats()

	_top_character_check()
	await _display_container(top_species_row)
	if not is_inside_tree():
		_finish_owned_summary_scope(owns_scope)
		return

	await _display_container(finance_header)
	if not is_inside_tree():
		_finish_owned_summary_scope(owns_scope)
		return

	await _display_container(drinks_row)
	if not is_inside_tree():
		_finish_owned_summary_scope(owns_scope)
		return
	await _display_number(drinks_number, drinks_earned, 0.0, 0.7)
	if not is_inside_tree():
		_finish_owned_summary_scope(owns_scope)
		return

	await _display_container(tips_row)
	if not is_inside_tree():
		_finish_owned_summary_scope(owns_scope)
		return
	await _display_number(tips_number, tips_earned, 0.0, 0.7)
	if not is_inside_tree():
		_finish_owned_summary_scope(owns_scope)
		return

	await _display_container(earning_row)
	if not is_inside_tree():
		_finish_owned_summary_scope(owns_scope)
		return
	await _display_number(earning_number, revenue, 0.0, 0.9)
	if not is_inside_tree():
		_finish_owned_summary_scope(owns_scope)
		return

	finance_divider_1.show()
	await _display_container(quota_row)
	if not is_inside_tree():
		_finish_owned_summary_scope(owns_scope)
		return
	await _display_number(quota_number, quota, 0.0, 0.7)
	if not is_inside_tree():
		_finish_owned_summary_scope(owns_scope)
		return

	if refill_unlocked:
		await _display_container(instant_refill_row)
		if not is_inside_tree():
			_finish_owned_summary_scope(owns_scope)
			return
		await _display_number(instant_refill_number, refill_spent, 0.0, 0.6)
		if not is_inside_tree():
			_finish_owned_summary_scope(owns_scope)
			return

	if jukebox_unlocked:
		await _display_container(jukebox_row)
		if not is_inside_tree():
			_finish_owned_summary_scope(owns_scope)
			return
		await _display_number(jukebox_number, jukebox_spent, 0.0, 0.6)
		if not is_inside_tree():
			_finish_owned_summary_scope(owns_scope)
			return

	await _display_container(expenses_row)
	if not is_inside_tree():
		_finish_owned_summary_scope(owns_scope)
		return
	await _display_number(expenses_number, total_expenses, 0.0, 0.85)
	if not is_inside_tree():
		_finish_owned_summary_scope(owns_scope)
		return

	await FastForward.wait(0.35, self, SUMMARY_FF_SCOPE)
	if not is_inside_tree():
		_finish_owned_summary_scope(owns_scope)
		return

	finance_divider_2.show()
	await _display_container(profits_label)
	if not is_inside_tree():
		_finish_owned_summary_scope(owns_scope)
		return

	var profit_col := LOSS_COLOR if total_profit < 0 else GAIN_COLOR
	proft_number.add_theme_color_override("font_color", profit_col)
	proft_number.add_theme_color_override("font_outline_color", profit_col)
	NumberInterpolator.set_number(proft_number, revenue, " {coin}")
	await _display_container(proft_number)
	if not is_inside_tree():
		_finish_owned_summary_scope(owns_scope)
		return
	await _display_number(proft_number, total_profit, revenue, 1.3)
	if not is_inside_tree():
		_finish_owned_summary_scope(owns_scope)
		return

	await FastForward.wait(0.35, self, SUMMARY_FF_SCOPE)
	if not is_inside_tree():
		_finish_owned_summary_scope(owns_scope)
		return
	await _display_container(stats_header)
	if not is_inside_tree():
		_finish_owned_summary_scope(owns_scope)
		return
	await _display_container(rep_section)
	if not is_inside_tree():
		_finish_owned_summary_scope(owns_scope)
		return

	await FastForward.wait(0.35, self, SUMMARY_FF_SCOPE)
	if not is_inside_tree():
		_finish_owned_summary_scope(owns_scope)
		return
	stats_divider.show()
	await _display_container(shift_stats_section)
	if not is_inside_tree():
		_finish_owned_summary_scope(owns_scope)
		return

	await FastForward.wait(0.65, self, SUMMARY_FF_SCOPE)
	if not is_inside_tree():
		_finish_owned_summary_scope(owns_scope)
		return

	PlayerStats._change_money(net_balance)
	_finish_owned_summary_scope(owns_scope)

func _finish_owned_summary_scope(owns_scope: bool) -> void:
	if owns_scope:
		_owns_summary_scope = false
		FastForward.end_scope(SUMMARY_FF_SCOPE)

func _move_to_in(node: ColorRect,big: bool = false):
	var tween = get_tree().create_tween()
	if(big):
		tween.tween_property(node,"global_position",Vector2(11.0,4),1)
	else:
		tween.tween_property(node,"global_position",Vector2(400.0,4),1)

func _move_to_out(node: ColorRect,big: bool = false):
	var tween = get_tree().create_tween()
	if(big):
		tween.tween_property(node,"global_position",Vector2(-1309.0,4),1)
	else:
		tween.tween_property(node,"global_position",Vector2(-906,4),1)

func _add_or_remove_from_shopping_cart(node: Button):
	var node_type = node._get_type()
	var node_name = node._get_name()
	if(shopping_cart[node_type].has(node_name)):
		shopping_cart[node_type].erase(node_name)
		return
	else:
		var temp_dic = {"name" : node_name,"cost" : 50}
		shopping_cart[node_type][node_name] = temp_dic

func _go_next(node: Button):
	var node_type = node._get_type()
	var node_name = node._get_name()
	if(shopping_cart[node_type].has(node_name)):
		shopping_cart[node_type].erase(node_name)
		return
	else:
		var temp_dic = {"name" : node_name,"cost" : 0}
		shopping_cart[node_type][node_name] = temp_dic
	if(node_type.to_lower() == "marketing"):
		$Marketing/Marketing/VBoxContainer/HBoxContainer/Marketing.hide()
		_populate_grid_container_pick_3("Ingredients",$Marketing/Marketing/VBoxContainer/HBoxContainer/Ingredient/GridContainer)
		$Marketing/Marketing/VBoxContainer/HBoxContainer/Ingredient.show()
	elif(node_type.to_lower() == "drinks"):
		$Marketing/Marketing/VBoxContainer/HBoxContainer/Drinks.hide()
		_populate_grid_container_pick_3("Ingredients",$Marketing/Marketing/VBoxContainer/HBoxContainer/Ingredient/GridContainer)
		$Marketing/Marketing/VBoxContainer/HBoxContainer/Ingredient.show()
	else:
		$Marketing/Marketing/VBoxContainer/HBoxContainer/Marketing.show()
		$Marketing/Marketing/VBoxContainer/HBoxContainer/Ingredient.show()
		$Marketing/Marketing/VBoxContainer/Last.show()
		_populate_grid_container("Marketing",$Marketing/Marketing/VBoxContainer/HBoxContainer/Marketing/GridContainer)
		_populate_grid_container("Ingredients",$Marketing/Marketing/VBoxContainer/HBoxContainer/Ingredient/GridContainer)

func _populate_grid_container_pick_3(type: String, container: GridContainer):
	while(container.get_children()):
		container.remove_child(container.get_child(0))
	var temp_array = []
	print(type)
	if(type == "Ingredients"):
		temp_array = _produce_unlocks_pick_3_ingrediants()
	elif(type == "Marketing"):
		temp_array = _produce_unlocks_marketing()
	elif(type == "Drinks"):
		temp_array = _produce_unlocks_drinks()
	print(temp_array)
	for item in temp_array:
		var target_container = container
		if item != "index":
			var item_slot = item_scene.instantiate()
			item_slot.setup(item, type,self,true)
			item_slot.size_flags_horizontal = Control.SIZE_EXPAND | Control.SIZE_FILL
			target_container.add_child(item_slot)

func _produce_unlocks_drinks() -> Array:
	var temp_array = []
	for x in PlayerStats.unlocks["Drinks"]:
		if(!PlayerStats.unlocks["Drinks"][x]):
			temp_array.push_back(x)
		if(temp_array.size() >= 3):
			break
	return temp_array

func _produce_unlocks_pick_3_ingrediants() -> Array:
	var temp_array = []
	for x in PlayerStats.unlocks["Ingredients"]:
		if(!PlayerStats.unlocks["Ingredients"][x]):
			if not PlayerStats.can_offer_ingredient_free_pick(str(x), GameState.night):
				continue
			temp_array.push_back(x)
		if(temp_array.size() >= 3):
			break
	return temp_array

func _produce_unlocks_marketing() -> Array:
	var ids: Array = []
	for ch_id in NPCRegistry.get_marketing_unlock_ids(PlayerStats):
		ids.push_back(ch_id)
	return ids

func _populate_grid_container(type: String, container: GridContainer):
	while(container.get_children()):
		container.remove_child(container.get_child(0))
	for item in PlayerStats.upgrades[type]:
		var target_container = container
		if item != "index":
			var item_slot = item_scene.instantiate()
			item_slot.setup(item, type,self,true)
			item_slot.size_flags_horizontal = Control.SIZE_EXPAND | Control.SIZE_FILL
			target_container.add_child(item_slot)

func _display_container(container: Control, fast_forward_duration: float = -1.0) -> void:
	container.show()
	await get_tree().process_frame
	if not is_instance_valid(container) or not is_inside_tree():
		return
	container.pivot_offset = container.size / 2
	container.scale = Vector2(2.0, 2.0)
	container.rotation_degrees = 0.0
	var tween := create_tween().set_parallel(true)
	tween.tween_property(container, "scale", Vector2.ONE, 1.0)
	tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var ff_opts := {"duration": fast_forward_duration} if fast_forward_duration >= 0.0 else {}
	FastForward.track_tween(tween, 1.0, SUMMARY_FF_SCOPE, ff_opts)

func _display_number(label: Label, to: float, from: float = 0.0, duration: float = NumberInterpolator.DEFAULT_SUMMARY_DURATION, fast_forward_duration: float = -1.0) -> void:
	label.show()
	var ff_opts := {"duration": fast_forward_duration} if fast_forward_duration >= 0.0 else {}
	var tween := NumberInterpolator.interpolate(label, to, from, duration, " {coin}", "", 0, SUMMARY_FF_SCOPE, ff_opts)
	if tween and tween.is_valid():
		await tween.finished

func _top_character_check() -> void:
	var top_sp := PlayerStats.get_highest_gaining_species()
	var info := NPCRegistry.get_species_info_or_default(top_sp)
	if not info.is_empty() and top_species_sprite:
		top_species_sprite.frame = int(info.get("logo_frame", 10))
	if not info.is_empty() and is_instance_valid(top_species_name_label):
		top_species_name_label.text = str(info.get("display_name", top_sp))

func _refresh_display() -> void:
	var top_sp: String = PlayerStats.get_highest_gaining_species()
	var info := NPCRegistry.get_species_info_or_default(top_sp)
	var icon_key := str(info.get("icon_key", top_sp.to_lower()))
	var sp_icon := (" {" + icon_key + "}") if TextIcons.has_icon(icon_key) else ""
	top_species_label.text = "Top Species Tonight: " + top_sp + sp_icon
	var target_quota: float = GameState.get_night_quota(GameState.night)
	info_label.text = "Night: " + str(GameState.night) + " / " + str(GameState.max_nights) + "\nMoney: " + str(int(PlayerStats.money)) + " {coin}\nQuota Due: " + str(int(target_quota)) + " {coin}"
	pay_quota_button.text = "Paid Quota" if quota_paid else "Pay Quota (" + str(int(target_quota)) + " {coin})"
	pay_quota_button.disabled = quota_paid
	buy_ingredient_button.text = "Ingredient Purchased" if ingredient_bought else "Buy Ingredient (" + str(int(MANDATORY_INGREDIENT_COST)) + " {coin})"
	buy_marketing_button.text = "Marketing Active" if marketing_bought else "Buy Marketing (" + str(int(MANDATORY_MARKETING_COST)) + " {coin})"
	restart_button.text = "Restart Night (" + str(GameState.restarts_left) + " left)"
	restart_button.disabled = GameState.restarts_left <= 0
	TextIcons.apply_to_control(top_species_label)
	TextIcons.apply_to_control(info_label)
	TextIcons.apply_to_control(pay_quota_button)
	TextIcons.apply_to_control(buy_ingredient_button)
	TextIcons.apply_to_control(buy_marketing_button)

# Deducts quota from balance
func _on_pay_quota_pressed() -> void:
	var target_quota: float = GameState.get_night_quota(GameState.night)
	if PlayerStats.money >= target_quota:
		PlayerStats._change_money(PlayerStats.money - target_quota)
		quota_paid = true
		status_label.text = "Quota paid successfully"
	else:
		status_label.text = "Cannot afford quota"
	_refresh_display()

# Purchases mandatory ingredient
func _on_buy_ingredient_pressed() -> void:
	if ingredient_bought:
		status_label.text = "Ingredient already purchased"
		return
	if PlayerStats.money >= MANDATORY_INGREDIENT_COST:
		PlayerStats._change_money(PlayerStats.money - MANDATORY_INGREDIENT_COST)
		ingredient_bought = true
		status_label.text = "Ingredient unlocked"
		buy_ingredient_button.disabled = true
	else:
		status_label.text = "Cannot afford ingredient"
	_refresh_display()

# Purchases mandatory marketing
func _on_buy_marketing_pressed() -> void:
	if marketing_bought:
		status_label.text = "Marketing already purchased"
		return
	if PlayerStats.money >= MANDATORY_MARKETING_COST:
		PlayerStats._change_money(PlayerStats.money - MANDATORY_MARKETING_COST)
		marketing_bought = true
		status_label.text = "Marketing active"
		buy_marketing_button.disabled = true
	else:
		status_label.text = "Cannot afford marketing"
	_refresh_display()

# Restarts current night shift
func _on_restart_pressed() -> void:
	if GameState.use_restart():
		GameState.restart_current_night()
	else:
		status_label.text = "No restarts remaining"

# Cehck quota and mandatory purchases before proceeding to next night
func _on_next_night_pressed() -> void:
	print(shopping_cart)
	for main_key in shopping_cart:
		for sub_key in shopping_cart[main_key]:
			match main_key:
				"Marketing":
					var ch := NPCRegistry.get_character(str(sub_key))
					if ch:
						var current_weight: float = float(PlayerStats.character_marketing.get(ch.display_name, ch.default_marketing_weight))
						PlayerStats.set_character_marketing(ch.display_name, current_weight + 1.0)
				"Ingredients":
					PlayerStats.unlocks[main_key][sub_key] = true
					NPCRegistry.on_ingredient_unlocked(str(sub_key), PlayerStats)
				_:
					PlayerStats.unlocks[main_key][sub_key] = true
					print("Main_key ",main_key)
					print("Sub_key ",sub_key)
	if GameState.night >= GameState.max_nights:
		status_label.text = "VICTORY! You survived all 7 nights"
		next_night_button.disabled = true
		return

	GameState.advance_night()
	PlayerStats.reset_night_reputation_gains()
	Transition._changing_scene("res://Main3D.tscn", Transition.TransitionType.FADE, Transition.TransitionType.FADE, 0.6, 0.85)
