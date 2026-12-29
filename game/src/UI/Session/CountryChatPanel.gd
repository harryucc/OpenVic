extends PanelContainer

## A conversation with one country at a time. Conversations last until the game session ends.

const ChatModelServer = preload("res://src/UI/Session/ChatModelServer.gd")
const CountryChatModelResponder = preload("res://src/UI/Session/CountryChatModelResponder.gd")
const CountryChatResponder = preload("res://src/UI/Session/CountryChatResponder.gd")

const MAX_MESSAGE_LENGTH: int = 300
const MAX_LINES: int = 100

const BACKGROUND_COLOUR := Color(0.87, 0.85, 0.79)
const BORDER_COLOUR := Color(0.35, 0.3, 0.24)
const TEXT_COLOUR := Color(0.1, 0.08, 0.06)
const PLAYER_COLOUR := Color(0.1, 0.2, 0.5)
const COUNTRY_COLOUR := Color(0.45, 0.08, 0.15)
const NOTE_COLOUR := Color(0.4, 0.36, 0.3)

## Whatever answers for the countries, see CountryChatResponder for what it has to provide.
var responder: RefCounted:
	set = set_responder

var _title_label: Label
var _log: RichTextLabel
var _line_edit: LineEdit
var _send_button: Button

# What the responder needs to know about the current country, empty if there is nobody to talk to
var _context: Dictionary
# Country identifier - Array of { from_player: bool, text: String }
var _conversations: Dictionary
# Country identifier - int, only what was said in this chat, relations are added on top
var _mood_changes: Dictionary
# Country identifier - int, how much relation was lost in this chat, which is the most that it can win back
var _lost_relations: Dictionary
# Country identifier - true while the country is thinking about an answer
var _waiting: Dictionary


func _init() -> void:
	add_theme_stylebox_override(&"panel", _make_box(BACKGROUND_COLOUR, 6))

	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 4)
	add_child(column)

	_title_label = Label.new()
	_title_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_title_label.clip_text = true
	_title_label.add_theme_color_override(&"font_color", TEXT_COLOUR)
	_title_label.add_theme_font_size_override(&"font_size", 14)
	column.add_child(_title_label)

	_log = RichTextLabel.new()
	# Messages are only ever added as plain text, so nothing the player types is treated as formatting
	_log.bbcode_enabled = false
	_log.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_log.scroll_following = true
	_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log.add_theme_color_override(&"default_color", TEXT_COLOUR)
	_log.add_theme_font_size_override(&"normal_font_size", 13)
	column.add_child(_log)

	var row := HBoxContainer.new()
	column.add_child(row)

	_line_edit = LineEdit.new()
	_line_edit.max_length = MAX_MESSAGE_LENGTH
	_line_edit.placeholder_text = "CHAT_PLACEHOLDER"
	_line_edit.keep_editing_on_text_submit = true
	_line_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_line_edit.add_theme_font_size_override(&"font_size", 13)
	_line_edit.text_submitted.connect(_send.unbind(1))
	row.add_child(_line_edit)

	_send_button = Button.new()
	_send_button.text = "CHAT_SEND"
	_send_button.focus_mode = Control.FOCUS_NONE
	_send_button.add_theme_font_size_override(&"font_size", 13)
	_send_button.pressed.connect(_send)
	row.add_child(_send_button)

	var model_server: ChatModelServer = ChatModelServer.find()
	if model_server:
		responder = CountryChatModelResponder.new(model_server)
	else:
		responder = CountryChatResponder.new()
	set_country({})


func set_responder(new_responder: RefCounted) -> void:
	if responder:
		responder.replied.disconnect(_on_replied)
	responder = new_responder
	responder.replied.connect(_on_replied)
	_waiting.clear()


## [param context] has everything CountryChatResponder.respond needs except for lines and mood, plus relation.
## Pass an empty Dictionary if there is nobody to talk to.
func set_country(context: Dictionary) -> void:
	var is_other_country: bool = context.get("country", "") != _context.get("country", "")
	_context = context
	if is_other_country:
		_line_edit.clear()
		_line_edit.release_focus()
	_line_edit.editable = not context.is_empty()
	_send_button.disabled = context.is_empty()
	if not context.is_empty() and responder is CountryChatModelResponder:
		responder.prepare()
	_update_title()
	if is_other_country or context.is_empty():
		_update_log()


func _send() -> void:
	var message: String = _line_edit.text.strip_edges()
	if message.is_empty() or _context.is_empty():
		return
	var country: String = _context["country"]
	if _waiting.has(country):
		return
	_line_edit.clear()

	var request: Dictionary = _context.duplicate()
	request["mood"] = _get_mood()
	request["lines"] = _conversations.get(country, []).duplicate()

	_add_line(country, true, message)
	_waiting[country] = true
	_update_log()
	responder.respond(request, message)


func _on_replied(country: String, text: String, mood_change: int, relation_change: int) -> void:
	_waiting.erase(country)
	_mood_changes[country] = clampi(_mood_changes.get(country, 0) + mood_change, -100, 100)
	_add_line(country, false, text)
	_update_title()

	var lost_relation: int = _lost_relations.get(country, 0)
	relation_change = mini(relation_change, lost_relation)
	if relation_change != 0:
		_lost_relations[country] = lost_relation - relation_change
		PlayerSingleton.change_relation_of(country, relation_change)


func _add_line(country: String, from_player: bool, text: String) -> void:
	var lines: Array = _conversations.get_or_add(country, [])
	lines.push_back({ "from_player": from_player, "text": text })
	if lines.size() > MAX_LINES:
		lines.pop_front()
	if country == _context.get("country", ""):
		_update_log()


func _get_mood() -> int:
	return clampi(
		CountryChatResponder.get_starting_mood(
			_context.get("relation", 0), _context.get("is_ally", false), _context.get("is_enemy", false)
		) + _mood_changes.get(_context.get("country", ""), 0),
		-100, 100
	)


func _update_title() -> void:
	if _context.is_empty():
		_title_label.text = tr(&"CHAT_TITLE_NOBODY")
	else:
		_title_label.text = tr(&"CHAT_TITLE").format({
			"country": _context["country_name"],
			"mood": tr("CHAT_MOOD_%s" % CountryChatResponder.get_tone(_get_mood())),
		})


func _update_log() -> void:
	_log.clear()
	if _context.is_empty():
		_add_log_text(tr(&"CHAT_NOBODY"), NOTE_COLOUR)
		return
	_add_log_text(tr(&"CHAT_NOTE_AI" if responder is CountryChatModelResponder else &"CHAT_NOTE"), NOTE_COLOUR)
	for line: Dictionary in _conversations.get(_context["country"], []):
		_log.newline()
		if line["from_player"]:
			_add_log_text(tr(&"CHAT_YOU") + ": ", PLAYER_COLOUR)
		else:
			_add_log_text(_context["country_name"] + ": ", COUNTRY_COLOUR)
		_log.add_text(line["text"])
	if _waiting.has(_context["country"]):
		_log.newline()
		_add_log_text(tr(&"CHAT_WAITING").format({ "country": _context["country_name"] }), NOTE_COLOUR)


func _add_log_text(text: String, colour: Color) -> void:
	_log.push_color(colour)
	_log.add_text(text)
	_log.pop()


static func _make_box(colour: Color, margin: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = colour
	box.border_color = BORDER_COLOUR
	box.set_border_width_all(1)
	box.set_content_margin_all(margin)
	return box
