extends PanelContainer

## Everything the player can do to or with one country. Whatever isn't possible right now says why when the mouse is over it.

const CountryChatPanel = preload("res://src/UI/Session/CountryChatPanel.gd")

# Same numbers as diplomatic_action_t in the simulation
enum Action {
	FORM_ALLIANCE, END_ALLIANCE, CALL_ALLY, ASK_MILITARY_ACCESS, END_ASKED_MILITARY_ACCESS, GIVE_MILITARY_ACCESS,
	END_GIVEN_MILITARY_ACCESS, INCREASE_RELATIONS, DECREASE_RELATIONS, GIVE_WAR_SUBSIDIES, END_WAR_SUBSIDIES, COMMAND_UNITS,
	END_COMMAND_UNITS, DISCREDIT, EXPEL_ADVISORS, BAN_EMBASSY, INCREASE_OPINION, DECREASE_OPINION, ADD_TO_SPHERE,
	REMOVE_FROM_SPHERE,
}

# Not diplomatic actions of the simulation, these open the war window
const DECLARE_WAR: int = -1
const JUSTIFY_WAR: int = -2

# What each button does, and what it does instead once that is done
const BUTTONS: Array[Array] = [
	[Action.FORM_ALLIANCE, Action.END_ALLIANCE],
	[Action.CALL_ALLY],
	[Action.ASK_MILITARY_ACCESS, Action.END_ASKED_MILITARY_ACCESS],
	[Action.GIVE_MILITARY_ACCESS, Action.END_GIVEN_MILITARY_ACCESS],
	[Action.INCREASE_RELATIONS],
	[Action.DECREASE_RELATIONS],
	[Action.GIVE_WAR_SUBSIDIES, Action.END_WAR_SUBSIDIES],
	[Action.COMMAND_UNITS, Action.END_COMMAND_UNITS],
	[DECLARE_WAR],
	[JUSTIFY_WAR],
	[Action.DISCREDIT],
	[Action.EXPEL_ADVISORS],
	[Action.BAN_EMBASSY],
	[Action.REMOVE_FROM_SPHERE],
	[Action.INCREASE_OPINION],
	[Action.DECREASE_OPINION],
	[Action.ADD_TO_SPHERE],
]

const OBSTACLE_NONE: int = 0
# The names of diplomatic_obstacle_t in the simulation, in the same order
const OBSTACLE_KEYS: PackedStringArray = [
	"", "DIPLOMACY_OBSTACLE_NO_SUCH_COUNTRY", "DIPLOMACY_OBSTACLE_NOT_ENOUGH_POINTS",
	"DIPLOMACY_OBSTACLE_NOT_ENOUGH_INFLUENCE", "DIPLOMACY_OBSTACLE_NOT_GREAT_POWER",
	"DIPLOMACY_OBSTACLE_TARGET_IS_GREAT_POWER", "DIPLOMACY_OBSTACLE_AT_WAR", "DIPLOMACY_OBSTACLE_ALREADY_DONE",
	"DIPLOMACY_OBSTACLE_NOTHING_TO_END", "DIPLOMACY_OBSTACLE_NO_COMMON_WAR", "DIPLOMACY_OBSTACLE_NOT_AT_WAR",
	"DIPLOMACY_OBSTACLE_OPINION_TOO_LOW", "DIPLOMACY_OBSTACLE_OPINION_AT_LIMIT", "DIPLOMACY_OBSTACLE_IN_OTHER_SPHERE",
	"DIPLOMACY_OBSTACLE_NOT_IN_SPHERE", "DIPLOMACY_OBSTACLE_NO_INFLUENCE_THERE", "DIPLOMACY_OBSTACLE_RELATIONS_AT_LIMIT",
	"DIPLOMACY_OBSTACLE_RELATIONS_TOO_GOOD", "DIPLOMACY_OBSTACLE_EMBASSY_BANNED", "DIPLOMACY_OBSTACLE_INVALID_DEMAND",
	"DIPLOMACY_OBSTACLE_REFUSED",
]

const MAX_PRIORITY: int = 3
const FONT_SIZE: int = 12

var _country: String
var _is_enemy: bool = false
var _options: Dictionary

var _status_label: Label
var _priority_row: HBoxContainer
var _priority_button: OptionButton
var _repay_button: Button
var _buttons: Array[Button]
# What each button does right now
var _button_actions: PackedInt32Array
var _rival_menu: PopupMenu
var _rival_action: int = 0
var _rivals: Array[Dictionary]


func _init() -> void:
	add_theme_stylebox_override(&"panel", CountryChatPanel._make_box(CountryChatPanel.BACKGROUND_COLOUR, 6))

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override(&"separation", 4)
	scroll.add_child(column)

	_status_label = _make_label()
	column.add_child(_status_label)

	_priority_row = HBoxContainer.new()
	column.add_child(_priority_row)
	var priority_label: Label = _make_label()
	priority_label.text = tr(&"DIPLOMACY_PRIORITY")
	priority_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_priority_row.add_child(priority_label)
	_priority_button = OptionButton.new()
	_priority_button.focus_mode = Control.FOCUS_NONE
	_priority_button.tooltip_text = "DIPLOMACY_PRIORITY_TOOLTIP"
	_priority_button.add_theme_font_size_override(&"font_size", FONT_SIZE)
	for priority: int in MAX_PRIORITY + 1:
		_priority_button.add_item("DIPLOMACY_PRIORITY_%d" % priority, priority)
	_priority_button.item_selected.connect(func(priority: int) -> void:
		DiplomacySingleton.set_influence_priority(_country, priority)
	)
	_priority_row.add_child(_priority_button)

	_repay_button = _make_button()
	_repay_button.pressed.connect(func() -> void: DiplomacySingleton.repay_loans(_country))
	column.add_child(_repay_button)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override(&"h_separation", 4)
	grid.add_theme_constant_override(&"v_separation", 3)
	column.add_child(grid)
	for index: int in BUTTONS.size():
		var button: Button = _make_button()
		button.pressed.connect(_on_button_pressed.bind(index))
		grid.add_child(button)
		_buttons.push_back(button)
		_button_actions.push_back(BUTTONS[index][0])

	_rival_menu = PopupMenu.new()
	_rival_menu.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_rival_menu.id_pressed.connect(func(id: int) -> void:
		DiplomacySingleton.act(_country, _rival_action, _rivals[id][&"country"])
	)
	add_child(_rival_menu)


## [param country] is empty if it's the player's own country.
func set_country(country: String, is_enemy: bool) -> void:
	if country != _country:
		_rival_menu.hide()
	_country = country
	_is_enemy = is_enemy
	update()


# The buttons stay the same nodes, as clicks get lost when they are made again while days pass
func update() -> void:
	if not is_visible_in_tree():
		return
	_options = DiplomacySingleton.get_options(_country) if _country else {}
	_status_label.text = _describe_status()
	_priority_row.visible = _options.get(&"is_great_power", false) and not _options.get(&"is_target_great_power", true)
	if _priority_row.visible and not _priority_button.get_popup().visible:
		_priority_button.select(_options[&"priority"])
	var debt: float = _options.get(&"owed_to_them", 0.0)
	_repay_button.visible = debt > 0
	_repay_button.text = tr(&"DIPLOMACY_REPAY").format({ "money": DiplomacyDeal.format_money(debt) })
	for index: int in _buttons.size():
		_update_button(index)


func _describe_status() -> String:
	if _options.is_empty():
		return tr(&"DIPLOMACY_PICK_COUNTRY")
	var texts: PackedStringArray = [
		tr(&"DIPLOMACY_POINTS").format({ "points": _format_number(_options[&"points"]) }),
	]
	if _priority_row and _options[&"is_great_power"] and not _options[&"is_target_great_power"]:
		texts.push_back(tr(&"DIPLOMACY_INFLUENCE").format({
			"influence": _format_number(_options[&"influence"]), "gain": "%.2f" % _options[&"influence_gain"],
		}))
	if _options[&"sphere_owner"]:
		texts.push_back(tr(&"DIPLOMACY_SPHERE_OWNER").format({ "country": _options[&"sphere_owner"] }))
	if _options[&"owed_by_them"] > 0:
		texts.push_back(tr(&"DIPLOMACY_OWED_BY_THEM").format({
			"money": DiplomacyDeal.format_money(_options[&"owed_by_them"]),
		}))
	return " ".join(texts)


func _update_button(index: int) -> void:
	var button: Button = _buttons[index]
	var action: int = BUTTONS[index][0]
	if action < 0:
		var key: String = "DIPLOMACY_ACTION_DECLARE_WAR" if action == DECLARE_WAR else "DIPLOMACY_ACTION_JUSTIFY_WAR"
		button.text = tr(key)
		button.disabled = _options.is_empty() or _is_enemy
		button.tooltip_text = tr("DIPLOMACY_OBSTACLE_AT_WAR") if _is_enemy else tr(key + "_TOOLTIP")
		return

	var actions: Array = _options.get(&"actions", [])
	if BUTTONS[index].size() > 1 and actions and actions[BUTTONS[index][1]][&"obstacle"] == OBSTACLE_NONE:
		action = BUTTONS[index][1]
	_button_actions[index] = action
	var action_key: String = "DIPLOMACY_ACTION_%s" % Action.keys()[action]
	button.text = tr(action_key)
	if not actions:
		button.disabled = true
		button.tooltip_text = ""
		return

	var info: Dictionary = actions[action]
	button.disabled = info[&"obstacle"] != OBSTACLE_NONE
	var lines: PackedStringArray = [tr(action_key + "_TOOLTIP").format({
		"subsidy": DiplomacyDeal.format_money(_options[&"daily_subsidy"]),
	})]
	if info[&"points"] > 0:
		lines.push_back(tr(&"DIPLOMACY_COST_POINTS").format({ "points": _format_number(info[&"points"]) }))
	if info[&"influence"] > 0:
		lines.push_back(tr(&"DIPLOMACY_COST_INFLUENCE").format({ "influence": _format_number(info[&"influence"]) }))
	if button.disabled:
		lines.push_back(tr(OBSTACLE_KEYS[info[&"obstacle"]]))
	button.tooltip_text = "\n".join(lines)


func _on_button_pressed(index: int) -> void:
	var action: int = _button_actions[index]
	if action < 0:
		get_tree().call_group(&"war_window", &"open_for_country", _country)
	elif _options[&"actions"][action].has(&"rivals"):
		_show_rivals(action, _buttons[index])
	else:
		DiplomacySingleton.act(_country, action, "")


# The other great powers, one of which the action is against
func _show_rivals(action: int, button: Button) -> void:
	_rival_action = action
	_rivals.assign(_options[&"actions"][action][&"rivals"])
	_rival_menu.clear()
	for index: int in _rivals.size():
		var rival: Dictionary = _rivals[index]
		_rival_menu.add_item(tr(&"DIPLOMACY_RIVAL").format({
			"country": rival[&"name"], "influence": _format_number(rival[&"influence"]), "opinion": tr(rival[&"opinion"]),
		}), index)
		if rival[&"obstacle"] != OBSTACLE_NONE:
			_rival_menu.set_item_disabled(index, true)
			_rival_menu.set_item_tooltip(index, tr(OBSTACLE_KEYS[rival[&"obstacle"]]))
	_rival_menu.reset_size()
	_rival_menu.popup(Rect2i(Vector2i(button.get_screen_position() + Vector2(0, button.size.y)), Vector2i.ZERO))


static func _format_number(number: float) -> String:
	return String.num(floorf(number * 10) / 10, 1)


static func _make_label() -> Label:
	var label := Label.new()
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_color_override(&"font_color", CountryChatPanel.TEXT_COLOUR)
	label.add_theme_font_size_override(&"font_size", FONT_SIZE)
	return label


static func _make_button() -> Button:
	var button := Button.new()
	button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	button.focus_mode = Control.FOCUS_NONE
	button.clip_text = true
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override(&"font_size", FONT_SIZE)
	return button
