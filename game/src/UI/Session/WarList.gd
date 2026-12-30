class_name WarList
extends VBoxContainer

## Buttons at the edge of the map for the player's wars and battles, and peace offers which wait for an answer.

const CountryChatPanel = preload("res://src/UI/Session/CountryChatPanel.gd")

const LIST_WIDTH: float = 230.0
# How long the results of battles are listed
const REPORT_DAYS: int = 30
const MAX_REPORTS: int = 5

const OFFER_KEYS: Dictionary = {
	WarWindow.Terms.DEMAND: &"WAR_RECEIVED_DEMAND",
	WarWindow.Terms.WHITE_PEACE: &"WAR_RECEIVED_WHITE_PEACE",
	WarWindow.Terms.CONCEDE: &"WAR_RECEIVED_CONCEDE",
}

@export var _war_window: WarWindow
@export var _battle_window: BattleWindow

# What the list shows right now
var _wars: Array[Dictionary]
var _offers: Array[Dictionary]
var _battles: Array[Dictionary]


func _init() -> void:
	custom_minimum_size.x = LIST_WIDTH
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	GameSingleton.gamestate_updated.connect(_update_info)
	# The game session is only started after this
	_update_info.call_deferred()


func _update_info() -> void:
	var wars: Array[Dictionary] = WarSingleton.get_wars()
	var offers: Array[Dictionary] = WarSingleton.get_peace_offers()
	for war: Dictionary in wars:
		war[&"score"] = roundf(war[&"score"])
	var battles: Array[Dictionary] = _get_listed_battles()
	if wars == _wars and offers == _offers and battles == _battles:
		return
	_wars = wars
	_offers = offers
	_battles = battles

	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	for war: Dictionary in wars:
		var button := Button.new()
		button.text = "%s: %s" % [war[&"title"], WarWindow._format_score(war[&"score"])]
		button.pressed.connect(_war_window.open_for_war.bind(war[&"id"]))
		_add_button(self, button)
	for battle: Dictionary in battles:
		_add_battle(battle)
	for offer: Dictionary in offers:
		_add_offer(offer)


# All which are fought now and the newest results
func _get_listed_battles() -> Array[Dictionary]:
	var current: Array[Dictionary]
	var reports: Array[Dictionary]
	for battle: Dictionary in BattleSingleton.get_player_battles(REPORT_DAYS):
		if &"result" in battle:
			reports.push_back(battle)
		else:
			current.push_back(battle)
	reports.reverse()
	current.append_array(reports.slice(0, MAX_REPORTS))
	return current


func _add_battle(battle: Dictionary) -> void:
	var key: StringName = &"BATTLE_LIST_CURRENT"
	if &"result" in battle:
		if battle[&"won"]:
			key = &"BATTLE_LIST_WON"
		elif battle[&"result"] == BattleSingleton.RESULT_NO_WINNER:
			key = &"BATTLE_LIST_NO_WINNER"
		else:
			key = &"BATTLE_LIST_LOST"
	var button := Button.new()
	button.text = tr(key).format({ "location": battle[&"location"] })
	button.pressed.connect(_battle_window.open.bind(battle[&"id"]))
	_add_button(self, button)


func _add_offer(offer: Dictionary) -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override(&"panel", CountryChatPanel._make_box(CountryChatPanel.BACKGROUND_COLOUR, 6))
	add_child(panel)
	var column := VBoxContainer.new()
	panel.add_child(column)

	var label := Label.new()
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.text = tr(OFFER_KEYS[offer[&"terms"]]).format({
		"country": offer[&"name"], "date": offer[&"expiry_date"],
	})
	label.add_theme_color_override(&"font_color", CountryChatPanel.TEXT_COLOUR)
	label.add_theme_font_size_override(&"font_size", 13)
	column.add_child(label)

	var row := HBoxContainer.new()
	column.add_child(row)
	for accept: bool in [true, false]:
		var button := Button.new()
		button.text = tr(&"WAR_ACCEPT") if accept else tr(&"WAR_REFUSE")
		button.pressed.connect(WarSingleton.answer_peace_offer.bind(offer[&"id"], offer[&"country"], accept))
		_add_button(row, button)


func _add_button(parent: Control, button: Button) -> void:
	button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	button.focus_mode = Control.FOCUS_NONE
	button.clip_text = parent == self
	button.add_theme_font_size_override(&"font_size", 13)
	parent.add_child(button)
