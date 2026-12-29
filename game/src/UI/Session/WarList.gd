class_name WarList
extends VBoxContainer

## Buttons at the edge of the map for the player's wars, and peace offers which wait for an answer.

const CountryChatPanel = preload("res://src/UI/Session/CountryChatPanel.gd")

const LIST_WIDTH: float = 230.0

const OFFER_KEYS: Dictionary = {
	WarWindow.Terms.DEMAND: &"WAR_RECEIVED_DEMAND",
	WarWindow.Terms.WHITE_PEACE: &"WAR_RECEIVED_WHITE_PEACE",
	WarWindow.Terms.CONCEDE: &"WAR_RECEIVED_CONCEDE",
}

@export var _war_window: WarWindow

# What the list shows right now
var _wars: Array[Dictionary]
var _offers: Array[Dictionary]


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
	if wars == _wars and offers == _offers:
		return
	_wars = wars
	_offers = offers

	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	for war: Dictionary in wars:
		var button := Button.new()
		button.text = "%s: %s" % [war[&"title"], WarWindow._format_score(war[&"score"])]
		button.pressed.connect(_war_window.open_for_war.bind(war[&"id"]))
		_add_button(self, button)
	for offer: Dictionary in offers:
		_add_offer(offer)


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
