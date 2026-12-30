class_name WarWindow
extends InfoWindow

## Either a war of the player's, with peace offers, or the choice of what to demand before declaring one.
## Opened by WarList and the diplomacy screen.

## The diplomacy screen is made without knowing this window, so it calls open_for_country through this group
const GROUP: StringName = &"war_window"

# Same numbers as war_demand_t and peace_terms_t in the simulation
enum Demand {
	STATUS_QUO, HUMILIATE, TAKE_STATE, ANNEX,
}
enum Terms {
	DEMAND, WHITE_PEACE, CONCEDE,
}

const DiplomacyActionsPanel = preload("res://src/UI/Session/DiplomacyActionsPanel.gd")

const DEMAND_KEYS: Dictionary = {
	Demand.STATUS_QUO: &"WAR_DEMAND_STATUS_QUO",
	Demand.HUMILIATE: &"WAR_DEMAND_HUMILIATE",
	Demand.TAKE_STATE: &"WAR_DEMAND_TAKE_STATE",
	Demand.ANNEX: &"WAR_DEMAND_ANNEX",
}
const TERMS_KEYS: Dictionary = {
	Terms.DEMAND: &"WAR_OFFER_DEMAND",
	Terms.WHITE_PEACE: &"WAR_OFFER_WHITE_PEACE",
	Terms.CONCEDE: &"WAR_OFFER_CONCEDE",
}

const WINDOW_SIZE := Vector2(570, 530)
const MAX_NAMES: int = 8

@export var _state_picker: StatePicker

# Only one of these is set while the window is open
var _war_id: int = 0
var _country: String = ""

# The country in the war which the player deals with, and the demand which is picked
var _enemy: String = ""
var _picked_demand: Dictionary
# To look for a reason before declaring war, only while there is no war yet
var _justify_button: Button
# What is shown right now, to only make everything new if it changed
var _shown: Dictionary


func _init() -> void:
	super(WINDOW_SIZE)
	add_to_group(GROUP)


func open_for_war(war_id: int) -> void:
	_open(war_id, "")


func open_for_country(country: String) -> void:
	_open(0, country)


func close() -> void:
	super()
	_shown = {}


func _open(war_id: int, country: String) -> void:
	_war_id = war_id
	_country = country
	_enemy = ""
	_picked_demand = {}
	_shown = {}
	_state_picker.stop()
	show()
	_update()


func _update() -> void:
	if not visible:
		return
	if _war_id == 0:
		# Continue with the war once it's declared
		var options: Dictionary = WarSingleton.get_war_options(_country)
		if options.is_empty():
			close()
			return
		# Only what can be seen should count as a change, as clicks get lost when the buttons are made again
		options[&"infamy"] = snappedf(options[&"infamy"], 0.1)
		options[&"justifications"] = DiplomacySingleton.get_justifications().filter(
			func(justification: Dictionary) -> bool:
				return justification[&"is_own"] and justification[&"target"] == _country
		)
		if options != _shown:
			_shown = options
			_show_options(options)
		_update_justify_button()
		return

	var war: Dictionary = WarSingleton.get_war(_war_id)
	if war.is_empty():
		close()
		return
	war[&"score"] = roundf(war[&"score"])
	for enemy: Dictionary in war[&"enemies"]:
		enemy[&"score"] = roundf(enemy[&"score"])
	if war != _shown:
		_shown = war
		_show_war(war)

# Declaring war


func _show_options(options: Dictionary) -> void:
	_justify_button = null
	_clear()
	_title_label.text = tr(&"WAR_DECLARE_TITLE").format({ "country": options[&"name"] })
	if options[&"obstacle"]:
		_add_text(tr(options[&"obstacle"]), BAD_COLOUR)
		return
	if options[&"truce_end"]:
		_add_text(tr(&"WAR_TRUCE").format({ "date": options[&"truce_end"] }), BAD_COLOUR)
	if options[&"target_allies"]:
		_add_text(tr(&"WAR_TARGET_ALLIES").format({ "countries": _join(options[&"target_allies"]) }), BAD_COLOUR)
	if options[&"player_allies"]:
		_add_text(tr(&"WAR_PLAYER_ALLIES").format({ "countries": _join(options[&"player_allies"]) }), GOOD_COLOUR)

	_add_heading(tr(&"WAR_PICK_DEMAND").format({ "infamy": "%.1f" % options[&"infamy"] }))
	_add_demands(options[&"demands"], options[&"name"], &"WAR_DECLARE", func() -> void:
		WarSingleton.declare_war(_country, _picked_demand[&"demand"], _picked_demand[&"province"])
		close()
	)

	for justification: Dictionary in options[&"justifications"]:
		_add_text(describe_justification(justification), GOOD_COLOUR)
	if options[&"justifications"]:
		_add_button(_column, tr(&"JUSTIFY_CANCEL"), func() -> void: DiplomacySingleton.cancel_justification(_country))
	_add_text(tr(&"JUSTIFY_HINT"), NOTE_COLOUR)
	_justify_button = _add_button(_column, "", func() -> void:
		DiplomacySingleton.start_justification(_country, _picked_demand[&"demand"], _picked_demand[&"province"])
	)


func _update_justify_button() -> void:
	if not _justify_button:
		return
	_justify_button.disabled = true
	_justify_button.text = tr(&"JUSTIFY_BUTTON").format({ "days": DiplomacySingleton.get_justification_days() })
	if _picked_demand:
		var obstacle: int = DiplomacySingleton.get_justification_obstacle(
			_country, _picked_demand[&"demand"], _picked_demand[&"province"]
		)
		if obstacle == DiplomacyActionsPanel.OBSTACLE_NONE:
			_justify_button.disabled = false
		else:
			_justify_button.text = tr(DiplomacyActionsPanel.OBSTACLE_KEYS[obstacle])


# Rows to pick a demand from, and a button which does something with it. The state is picked on the map.
func _add_demands(demands: Array[Dictionary], target: String, button_key: StringName, action: Callable) -> void:
	var button: Button = _add_button(null, tr(button_key), action)
	button.disabled = true
	var group := ButtonGroup.new()

	var land_demands: Array[Dictionary]
	for demand: Dictionary in demands:
		if demand[&"provinces"].is_empty():
			var row: CheckBox = _add_demand_row(group, _describe_demand_row(demand, target))
			row.pressed.connect(func() -> void:
				_picked_demand = demand
				button.disabled = false
				_update_justify_button()
			)
			if _is_picked(demand):
				row.set_pressed_no_signal(true)
				button.disabled = false
		else:
			land_demands.push_back(demand)

	var land_text: String = tr(&"WAR_ACQUIRE_STATE")
	var is_land_picked: bool = false
	for demand: Dictionary in land_demands:
		# The list is made again every time something changed
		if _is_picked(demand):
			land_text = tr(&"WAR_ACQUIRE_PICKED").format({ "demand": _describe_demand_row(demand, target) })
			is_land_picked = true
			button.disabled = false
	var land_row: CheckBox = _add_demand_row(group, land_text)
	land_row.set_pressed_no_signal(is_land_picked)
	land_row.disabled = land_demands.is_empty()
	# Also when it's clicked again, to pick another one
	land_row.pressed.connect(_pick_state.bind(land_demands, target))
	if land_demands.is_empty():
		_add_text(tr(&"WAR_NOTHING_IN_REACH").format({ "target": target }), NOTE_COLOUR)
	_column.add_child(button)


func _add_demand_row(group: ButtonGroup, text: String) -> CheckBox:
	var row := CheckBox.new()
	row.button_group = group
	row.text = text
	_style_button(row)
	row.alignment = HORIZONTAL_ALIGNMENT_LEFT
	row.clip_text = true
	_column.add_child(row)
	return row


func _is_picked(demand: Dictionary) -> bool:
	return (
		demand[&"demand"] == _picked_demand.get(&"demand", -1)
		and demand[&"province"] == _picked_demand.get(&"province", -1)
	)


# The window makes room for the map until a state is picked
func _pick_state(demands: Array[Dictionary], target: String) -> void:
	hide()
	_state_picker.start(
		demands, tr(&"WAR_PICK_HINT").format({ "target": target }), _describe_demand_row.bind(target),
		func(picked: Dictionary) -> void:
			if not picked.is_empty():
				_picked_demand = picked
			_shown = {}
			show()
			_update()
	)

# A war


func _show_war(war: Dictionary) -> void:
	_clear()
	_title_label.text = war[&"title"]
	_add_text(
		tr(&"WAR_SCORE").format({ "score": _format_score(war[&"score"]), "date": war[&"start_date"] }),
		_get_score_colour(war[&"score"]), HEADING_SIZE
	)
	_add_text(tr(&"WAR_FRIENDS").format({ "countries": _join(war[&"friends"]) }), TEXT_COLOUR)

	_add_heading(tr(&"WAR_GOALS"))
	for goal: Dictionary in war[&"goals"]:
		_add_text(tr(&"WAR_GOAL").format({
			"country": goal[&"country"], "demand": _describe_demand(goal, goal[&"target"]),
		}), TEXT_COLOUR)

	_add_heading(tr(&"WAR_ENEMIES"))
	var enemies: Array[Dictionary] = war[&"enemies"]
	var picked_enemy: Dictionary = {}
	for enemy: Dictionary in enemies:
		if enemy[&"country"] == _enemy:
			picked_enemy = enemy
	if picked_enemy.is_empty():
		picked_enemy = enemies[0]
		_enemy = picked_enemy[&"country"]
		_picked_demand = {}

	var enemy_row := HFlowContainer.new()
	_column.add_child(enemy_row)
	for enemy: Dictionary in enemies:
		var enemy_button: Button = _add_button(enemy_row, "%s (%s)" % [
			enemy[&"name"], _format_score(enemy[&"score"]),
		], _pick_enemy.bind(enemy[&"country"]))
		if enemy == picked_enemy:
			enemy_button.disabled = true
			style_open_tab(enemy_button)

	_add_peace_offers(picked_enemy)

	if picked_enemy[&"demands"]:
		_add_heading(tr(&"WAR_ADD_GOAL_HINT"))
		_add_demands(picked_enemy[&"demands"], picked_enemy[&"name"], &"WAR_ADD_GOAL", func() -> void:
			WarSingleton.add_war_goal(_war_id, _enemy, _picked_demand[&"demand"], _picked_demand[&"province"])
			_picked_demand = {}
		)


func _add_peace_offers(enemy: Dictionary) -> void:
	var offers: Array[Dictionary] = enemy[&"offers"]
	if offers.is_empty():
		_add_text(tr(&"WAR_NOT_LEADER"), NOTE_COLOUR)
		return
	for offer: Dictionary in offers:
		var row := HBoxContainer.new()
		_column.add_child(row)
		var button: Button = _add_button(row, tr(TERMS_KEYS[offer[&"terms"]]), func() -> void:
			WarSingleton.offer_peace(_war_id, _enemy, offer[&"terms"])
		)
		var note: StringName = &"WAR_WILL_ANSWER"
		if enemy[&"is_ai"]:
			note = &"WAR_WILL_ACCEPT" if offer[&"is_accepted"] else &"WAR_WILL_REFUSE"
			button.disabled = not offer[&"is_accepted"]
		var text: String = tr(note)
		if offer[&"terms"] == Terms.DEMAND:
			text += " " + tr(&"WAR_OFFER_COST").format({ "cost": roundi(offer[&"cost"]) })
		var label: Label = _add_label(
			row, text, BAD_COLOUR if button.disabled else TEXT_COLOUR, TEXT_SIZE
		)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _pick_enemy(country: String) -> void:
	_enemy = country
	_picked_demand = {}
	_show_war(_shown)

# Helpers


func _describe_demand_row(demand: Dictionary, target: String) -> String:
	return tr(&"WAR_DEMAND_ROW").format({
		"demand": _describe_demand(demand, target),
		"infamy": "%.1f" % demand[&"infamy"],
		"cost": roundi(demand[&"cost"]),
	})


func _describe_demand(demand: Dictionary, target: String) -> String:
	return tr(DEMAND_KEYS[demand[&"demand"]]).format({ "state": demand[&"state"], "target": target })


static func describe_justification(justification: Dictionary) -> String:
	var demand: String = TranslationServer.translate(DEMAND_KEYS[justification[&"demand"]]).format({
		"state": justification[&"state"], "target": justification[&"target_name"],
	})
	var is_ready: bool = justification[&"is_ready"]
	return TranslationServer.translate(&"JUSTIFY_READY" if is_ready else &"JUSTIFY_IN_PROGRESS").format({
		"country": justification[&"name"], "demand": demand,
		"date": justification[&"end_date" if is_ready else &"ready_date"],
	})


static func _format_score(score: float) -> String:
	return "%+d" % roundi(score)


static func _get_score_colour(score: float) -> Color:
	return BAD_COLOUR if roundi(score) < 0 else GOOD_COLOUR


static func _join(names: PackedStringArray) -> String:
	if names.size() <= MAX_NAMES:
		return ", ".join(names)
	return ", ".join(names.slice(0, MAX_NAMES)) + " +%d" % (names.size() - MAX_NAMES)
