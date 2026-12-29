class_name WarWindow
extends PanelContainer

## Either a war of the player's, with peace offers, or the choice of what to demand before declaring one.
## Opened by WarList and the diplomacy screen.

## The diplomacy screen is made without knowing this window, so it calls open_for_country through this group
const GROUP: StringName = &"war_window"

const CountryChatPanel = preload("res://src/UI/Session/CountryChatPanel.gd")

# Same numbers as war_demand_t and peace_terms_t in the simulation
enum Demand {
	STATUS_QUO, HUMILIATE, TAKE_STATE, ANNEX,
}
enum Terms {
	DEMAND, WHITE_PEACE, CONCEDE,
}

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

const WINDOW_SIZE := Vector2(520, 440)
const GOOD_COLOUR := Color(0.13, 0.42, 0.15)
const BAD_COLOUR := Color(0.62, 0.12, 0.1)
const MAX_NAMES: int = 8

# Only one of these is set while the window is open
var _war_id: int = 0
var _country: String = ""

# The country in the war which the player deals with, and the demand which is picked
var _enemy: String = ""
var _picked_demand: Dictionary
# What is shown right now, to only make everything new if it changed
var _shown: Dictionary

var _title_label: Label
var _column: VBoxContainer


func _init() -> void:
	add_to_group(GROUP)
	hide()
	custom_minimum_size = WINDOW_SIZE
	add_theme_stylebox_override(&"panel", CountryChatPanel._make_box(CountryChatPanel.BACKGROUND_COLOUR, 10))

	var rows := VBoxContainer.new()
	add_child(rows)
	var title_row := HBoxContainer.new()
	rows.add_child(title_row)
	_title_label = _add_label(title_row, "", CountryChatPanel.TEXT_COLOUR, 18)
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_title_label.clip_text = true
	_add_button(title_row, "X", close)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	rows.add_child(scroll)
	_column = VBoxContainer.new()
	_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_column.add_theme_constant_override(&"separation", 5)
	scroll.add_child(_column)


func _ready() -> void:
	GameSingleton.gamestate_updated.connect(_update)


func open_for_war(war_id: int) -> void:
	_open(war_id, "")


func open_for_country(country: String) -> void:
	_open(0, country)


func close() -> void:
	hide()
	_shown = {}


func _open(war_id: int, country: String) -> void:
	_war_id = war_id
	_country = country
	_enemy = ""
	_picked_demand = {}
	_shown = {}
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
		if options != _shown:
			_shown = options
			_show_options(options)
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


func _clear() -> void:
	for child: Node in _column.get_children():
		_column.remove_child(child)
		child.queue_free()

# Declaring war


func _show_options(options: Dictionary) -> void:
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

	_add_text(tr(&"WAR_PICK_DEMAND").format({ "infamy": "%.1f" % options[&"infamy"] }), CountryChatPanel.TEXT_COLOUR)
	_add_demands(options[&"demands"], options[&"name"], &"WAR_DECLARE", func() -> void:
		WarSingleton.declare_war(_country, _picked_demand[&"demand"], _picked_demand[&"province"])
		close()
	)


# A list to pick one from, and a button which does something with it
func _add_demands(demands: Array[Dictionary], target: String, button_key: StringName, action: Callable) -> void:
	var button: Button = _add_button(null, tr(button_key), action)
	button.disabled = true

	var group := ButtonGroup.new()
	for demand: Dictionary in demands:
		var row := CheckBox.new()
		row.button_group = group
		row.text = tr(&"WAR_DEMAND_ROW").format({
			"demand": _describe_demand(demand, target),
			"infamy": "%.1f" % demand[&"infamy"],
			"cost": roundi(demand[&"cost"]),
		})
		_style_button(row)
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.clip_text = true
		row.pressed.connect(func() -> void:
			_picked_demand = demand
			button.disabled = false
		)
		# The list is made again every time something changed
		if (
			demand[&"demand"] == _picked_demand.get(&"demand", -1)
			and demand[&"province"] == _picked_demand.get(&"province", -1)
		):
			row.set_pressed_no_signal(true)
			button.disabled = false
		_column.add_child(row)
	_column.add_child(button)

# A war


func _show_war(war: Dictionary) -> void:
	_clear()
	_title_label.text = war[&"title"]
	_add_text(
		tr(&"WAR_SCORE").format({ "score": _format_score(war[&"score"]), "date": war[&"start_date"] }),
		_get_score_colour(war[&"score"]), 15
	)
	_add_text(tr(&"WAR_FRIENDS").format({ "countries": _join(war[&"friends"]) }), CountryChatPanel.TEXT_COLOUR)

	_add_text(tr(&"WAR_GOALS"), CountryChatPanel.TEXT_COLOUR, 15)
	for goal: Dictionary in war[&"goals"]:
		_add_text(tr(&"WAR_GOAL").format({
			"country": goal[&"country"], "demand": _describe_demand(goal, goal[&"target"]),
		}), CountryChatPanel.TEXT_COLOUR)

	_add_text(tr(&"WAR_ENEMIES"), CountryChatPanel.TEXT_COLOUR, 15)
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
		enemy_button.disabled = enemy == picked_enemy

	_add_peace_offers(picked_enemy)

	if picked_enemy[&"demands"]:
		_add_text(tr(&"WAR_ADD_GOAL_HINT"), CountryChatPanel.TEXT_COLOUR, 15)
		_add_demands(picked_enemy[&"demands"], picked_enemy[&"name"], &"WAR_ADD_GOAL", func() -> void:
			WarSingleton.add_war_goal(_war_id, _enemy, _picked_demand[&"demand"], _picked_demand[&"province"])
			_picked_demand = {}
		)


func _add_peace_offers(enemy: Dictionary) -> void:
	var offers: Array[Dictionary] = enemy[&"offers"]
	if offers.is_empty():
		_add_text(tr(&"WAR_NOT_LEADER"), CountryChatPanel.NOTE_COLOUR)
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
			row, text, BAD_COLOUR if button.disabled else CountryChatPanel.TEXT_COLOUR, 13
		)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _pick_enemy(country: String) -> void:
	_enemy = country
	_picked_demand = {}
	_show_war(_shown)

# Helpers


func _describe_demand(demand: Dictionary, target: String) -> String:
	return tr(DEMAND_KEYS[demand[&"demand"]]).format({ "state": demand[&"state"], "target": target })


static func _format_score(score: float) -> String:
	return "%+d" % roundi(score)


static func _get_score_colour(score: float) -> Color:
	return BAD_COLOUR if roundi(score) < 0 else GOOD_COLOUR


static func _join(names: PackedStringArray) -> String:
	if names.size() <= MAX_NAMES:
		return ", ".join(names)
	return ", ".join(names.slice(0, MAX_NAMES)) + " +%d" % (names.size() - MAX_NAMES)


func _add_text(text: String, colour: Color, font_size: int = 13) -> void:
	_add_label(_column, text, colour, font_size)


func _add_label(parent: Control, text: String, colour: Color, font_size: int) -> Label:
	var label := Label.new()
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.text = text
	label.add_theme_color_override(&"font_color", colour)
	label.add_theme_font_size_override(&"font_size", font_size)
	parent.add_child(label)
	return label


# Without parent the button has to be added by the caller
func _add_button(parent: Control, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	_style_button(button)
	button.pressed.connect(action)
	if parent:
		parent.add_child(button)
	return button


func _style_button(button: Button) -> void:
	button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override(&"font_size", 13)
	if button is CheckBox:
		for colour_name: StringName in [
			&"font_color", &"font_hover_color", &"font_pressed_color", &"font_hover_pressed_color",
		]:
			button.add_theme_color_override(colour_name, CountryChatPanel.TEXT_COLOUR)
