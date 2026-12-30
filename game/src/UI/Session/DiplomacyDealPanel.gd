extends PanelContainer

## Puts together a deal with one country, item by item. Deals from the chat can be changed here too.

signal deal_signed(terms: String)

const CountryChatPanel = preload("res://src/UI/Session/CountryChatPanel.gd")
const DiplomacyActionsPanel = preload("res://src/UI/Session/DiplomacyActionsPanel.gd")

const ITEM_KEYS: Dictionary = {
	DiplomacyDeal.Type.MONEY: "DEAL_ADD_MONEY",
	DiplomacyDeal.Type.LOAN: "DEAL_ADD_LOAN",
	DiplomacyDeal.Type.STATE: "DEAL_ADD_STATE",
	DiplomacyDeal.Type.MILITARY_ACCESS: "DEAL_ITEM_ACCESS",
	DiplomacyDeal.Type.ALLIANCE: "DEAL_ITEM_ALLIANCE",
}
const STARTING_AMOUNT: int = 1000
const FONT_SIZE: int = 12

var _country: String
var _country_name: String
var _player_country: String
var _deal := DiplomacyDeal.new()
var _missing_money: int = 0

var _add_buttons: Array[MenuButton]
var _given_rows: VBoxContainer
var _wanted_rows: VBoxContainer
var _answer_label: Label
var _more_button: Button
var _sign_button: Button


func _init() -> void:
	add_theme_stylebox_override(&"panel", CountryChatPanel._make_box(CountryChatPanel.BACKGROUND_COLOUR, 6))
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 4)
	add_child(column)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(scroll)
	var items := VBoxContainer.new()
	items.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(items)
	_given_rows = _add_side(items, &"DEAL_YOU_GIVE", true)
	_wanted_rows = _add_side(items, &"DEAL_YOU_GET", false)

	_answer_label = DiplomacyActionsPanel._make_label()
	column.add_child(_answer_label)
	var row := HBoxContainer.new()
	column.add_child(row)
	_more_button = DiplomacyActionsPanel._make_button()
	_more_button.pressed.connect(func() -> void:
		_deal.add_money(_missing_money)
		_update_rows()
	)
	row.add_child(_more_button)
	_sign_button = DiplomacyActionsPanel._make_button()
	_sign_button.text = tr(&"DEAL_SIGN")
	_sign_button.pressed.connect(_sign)
	row.add_child(_sign_button)


## [param country] is empty if there is nobody to make a deal with.
func set_country(country: String, country_name: String, player_country: String) -> void:
	_country_name = country_name
	_player_country = player_country
	if country != _country:
		_country = country
		_deal = DiplomacyDeal.new()
		_update_rows()
	else:
		update()


func set_deal(deal: DiplomacyDeal) -> void:
	_deal = deal
	_update_rows()


## Asks the rules again, as the answer changes with everything else in the game.
func update() -> void:
	if not is_visible_in_tree():
		return
	for button: MenuButton in _add_buttons:
		button.disabled = _country.is_empty()
	_missing_money = 0
	_sign_button.disabled = true
	if _country.is_empty():
		_answer_label.text = tr(&"DIPLOMACY_PICK_COUNTRY")
	elif _deal.is_empty():
		_answer_label.text = tr(&"DEAL_EMPTY").format({ "country": _country_name })
	else:
		var evaluation: Dictionary = _deal.evaluate(_country)
		_missing_money = evaluation["missing_money"]
		_sign_button.disabled = evaluation["answer"] != DiplomacyDeal.Answer.ACCEPTED
		_answer_label.text = DiplomacyDeal.describe_answer(evaluation)
	_more_button.visible = _missing_money > 0
	_more_button.text = tr(&"DEAL_ADD_MISSING").format({ "money": DiplomacyDeal.format_money(_missing_money) })


func _add_side(parent: Control, title: StringName, is_given: bool) -> VBoxContainer:
	var heading := HBoxContainer.new()
	parent.add_child(heading)
	var label: Label = DiplomacyActionsPanel._make_label()
	label.text = tr(title)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(label)

	var add_button := MenuButton.new()
	add_button.text = "DEAL_ADD"
	add_button.flat = false
	add_button.add_theme_font_size_override(&"font_size", FONT_SIZE)
	for type: int in ITEM_KEYS:
		add_button.get_popup().add_item(ITEM_KEYS[type], type)
	add_button.get_popup().id_pressed.connect(_add_item.bind(is_given))
	heading.add_child(add_button)
	_add_buttons.push_back(add_button)

	var rows := VBoxContainer.new()
	parent.add_child(rows)
	return rows


func _add_item(type: int, is_given: bool) -> void:
	if type == DiplomacyDeal.Type.STATE:
		_pick_state(is_given)
		return
	var item: Dictionary = { "type": type }
	if type == DiplomacyDeal.Type.MONEY or type == DiplomacyDeal.Type.LOAN:
		item["amount"] = STARTING_AMOUNT
	_deal.add_item(_get_items(is_given), item)
	_update_rows()


# The screen makes room for the map until a state is picked
func _pick_state(is_given: bool) -> void:
	var picker: StatePicker = get_tree().get_first_node_in_group(StatePicker.GROUP)
	var owner_country: String = _player_country if is_given else _country
	var receiver: String = _country if is_given else _player_country
	var states: Array[Dictionary] = DiplomacySingleton.get_tradable_states(owner_country, receiver)
	if states.is_empty() or not picker:
		_answer_label.text = tr(&"DEAL_NO_STATES")
		return
	var country: String = _country
	var deal: DiplomacyDeal = _deal
	picker.start(
		states, tr(&"DEAL_PICK_HINT_GIVE" if is_given else &"DEAL_PICK_HINT_GET").format({ "country": _country_name }),
		func(state: Dictionary) -> String: return state[&"state"],
		func(picked: Dictionary) -> void:
			if picked:
				deal.add_item(deal.given if is_given else deal.wanted, {
					"type": DiplomacyDeal.Type.STATE, "province": picked[&"province"], "state": picked[&"state"],
				})
			Events.NationManagementScreens.open_nation_management_screen(NationManagement.Screen.DIPLOMACY)
			get_tree().call_group(&"diplomacy_menu", &"show_deal", country, deal)
	)


func _get_items(is_given: bool) -> Array[Dictionary]:
	return _deal.given if is_given else _deal.wanted


func _update_rows() -> void:
	for is_given: bool in [true, false]:
		var rows: VBoxContainer = _given_rows if is_given else _wanted_rows
		for row: Node in rows.get_children():
			rows.remove_child(row)
			row.queue_free()
		for item: Dictionary in _get_items(is_given):
			rows.add_child(_make_row(item, is_given))
	update()


func _make_row(item: Dictionary, is_given: bool) -> HBoxContainer:
	var row := HBoxContainer.new()
	var label: Label = DiplomacyActionsPanel._make_label()
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	if item.has("amount"):
		label.text = tr(ITEM_KEYS[item["type"]])
		var amount := SpinBox.new()
		amount.min_value = 1
		amount.max_value = DiplomacyDeal.MAX_AMOUNT
		amount.prefix = "£"
		amount.custom_minimum_size.x = 120
		amount.set_value_no_signal(item["amount"])
		amount.value_changed.connect(func(value: float) -> void:
			item["amount"] = roundi(value)
			update()
		)
		row.add_child(amount)
	else:
		var items: Array[Dictionary] = [item]
		label.text = DiplomacyDeal.describe_items(items)
	var remove_button := Button.new()
	remove_button.text = "×"
	remove_button.focus_mode = Control.FOCUS_NONE
	remove_button.pressed.connect(func() -> void:
		_get_items(is_given).erase(item)
		_update_rows()
	)
	row.add_child(remove_button)
	return row


func _sign() -> void:
	update()
	if _sign_button.disabled:
		return
	_deal.propose(_country)
	var terms: String = _deal.describe()
	_deal = DiplomacyDeal.new()
	_update_rows()
	deal_signed.emit(terms)
