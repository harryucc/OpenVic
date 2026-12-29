extends RefCounted

## Lets a language model on the player's computer speak for the countries, see ChatModelServer.
##
## The model only chooses the words. How the country's mood and relation change is still decided by
## CountryChatResponder, which also answers whenever the model can't.

signal replied(country: String, text: String, mood_change: int, relation_change: int)

const ChatModelServer = preload("res://src/UI/Session/ChatModelServer.gd")
const CountryChatResponder = preload("res://src/UI/Session/CountryChatResponder.gd")

const MAX_EARLIER_LINES: int = 12
const MAX_ANSWER_LENGTH: int = 500

# These are instructions to the model and never shown, so they aren't translated
const RULES: String = """You play the ruler of a country in a grand strategy game set between 1836 and 1936. The player rules another country and is writing to you.
Rules:
- Answer only with the words your character says, in one to three short sentences. No narration, no quotation marks, no lists.
- Always stay in character. You are never an AI, a program or an assistant, and you know nothing after 1936.
- Answer what the player actually said, and let your personality show.
- You are proud and have your own interests. Refuse bad offers and bargain hard.
- If the player insults or swears at you, hit back with a sharp, personal insult of your own that fits your personality. Rough language is fine. Never lecture them about manners.
- You can't make binding deals in this conversation. Discuss offers, but never say that something is signed, paid or handed over.
- Don't invent wars, treaties, armies or names that aren't listed below."""

const HIGH_TRAITS: Dictionary = {
	"ambition": "hungry for power and glory",
	"militarism": "warlike and quick to threaten",
	"curiosity": "curious and in love with science and new ideas",
	"compassion": "warm-hearted and protective of ordinary people",
	"thrift": "careful with money and always counting costs",
}
const LOW_TRAITS: Dictionary = {
	"ambition": "content with what you have",
	"militarism": "tired of war",
	"curiosity": "suspicious of anything new",
	"compassion": "cold towards ordinary people",
	"thrift": "careless with money",
}
const GOALS: Dictionary = {
	"balanced": "a bit of everything",
	"industry": "building up industry",
	"military": "building a stronger army",
	"learning": "schools and science",
	"welfare": "a better life for the people",
	"savings": "filling the treasury",
}
const FEELINGS: Dictionary = {
	"FURIOUS": "You are furious with the player and despise them.",
	"COLD": "You dislike and distrust the player.",
	"CALM": "You are polite to the player, but careful.",
	"WARM": "You like the player.",
}

var _server: ChatModelServer
var _fallback := CountryChatResponder.new()
# Request id - { context: Dictionary, message: String }
var _requests: Dictionary


func _init(server: ChatModelServer) -> void:
	_server = server
	_server.answered.connect(_on_answered)
	_fallback.replied.connect(replied.emit)


## Loads the model, so that the first answer doesn't take longer than the others.
func prepare() -> void:
	_server.start()


## See CountryChatResponder.respond.
func respond(context: Dictionary, message: String) -> void:
	_requests[_server.ask(make_messages(context, message))] = { "context": context, "message": message }


func make_messages(context: Dictionary, message: String) -> Array:
	var messages: Array = [{ "role": "system", "content": _describe_ruler(context) }]
	var lines: Array = context.get("lines", [])
	lines = lines.slice(maxi(lines.size() - MAX_EARLIER_LINES, 0))
	# Models expect the player to speak first
	if not lines.is_empty() and not lines[0]["from_player"]:
		lines.pop_front()
	for line: Dictionary in lines:
		messages.push_back({ "role": "user" if line["from_player"] else "assistant", "content": line["text"] })
	# The mood changes all the time. It comes last because the model only has to read again what comes after
	# the first change.
	var feelings: String = FEELINGS[CountryChatResponder.get_tone(context.get("mood", 0))]
	messages.push_back({ "role": "user", "content": "(%s)\n%s" % [feelings, message] })
	return messages


func _describe_ruler(context: Dictionary) -> String:
	var status: String = "You are not allied and not at war."
	if context.get("is_enemy", false):
		status = "You are at war with each other."
	elif context.get("is_ally", false):
		status = "You are allies."
	return "%s\n\nYour country: %s\nThe player's country: %s\nYour personality: %s\nYour country is working on: %s\n%s" % [
		RULES, context.get("country_name", ""), context.get("player_name", ""),
		_describe_personality(context.get("personality", {})), GOALS.get(context.get("goal", ""), GOALS["balanced"]),
		status + " A note in brackets before a message tells you how you feel. Never repeat it.",
	]


func _describe_personality(personality: Dictionary) -> String:
	var traits: Array = Array(CountryChatResponder.TRAITS)
	traits.sort_custom(func(a: String, b: String) -> bool: return personality.get(a, 0.0) > personality.get(b, 0.0))
	return "%s, %s, but %s" % [HIGH_TRAITS[traits[0]], HIGH_TRAITS[traits[1]], LOW_TRAITS[traits[-1]]]


func _on_answered(request_id: int, text: String) -> void:
	if not _requests.has(request_id):
		return
	var context: Dictionary = _requests[request_id]["context"]
	var message: String = _requests[request_id]["message"]
	_requests.erase(request_id)

	text = _clean_answer(text, context.get("country_name", ""))
	if text.is_empty():
		_fallback.respond(context, message)
		return
	var topic: String = _fallback.find_topic(message)
	replied.emit(
		context.get("country", ""), text, CountryChatResponder.MOOD_CHANGES.get(topic, 0),
		CountryChatResponder.RELATION_CHANGES.get(topic, 0)
	)


func _clean_answer(text: String, country_name: String) -> String:
	text = text.replace("*", "").replace("\n", " ").strip_edges().trim_prefix(country_name + ":").strip_edges()
	if text.length() > 1 and text.begins_with("\"") and text.ends_with("\"") and text.count("\"") == 2:
		text = text.substr(1, text.length() - 2)
	text = text.left(MAX_ANSWER_LENGTH)
	# The model is stopped when an answer gets too long, so leave out a sentence that it couldn't finish
	var end: int = maxi(text.rfind("."), maxi(text.rfind("!"), text.rfind("?")))
	return text.left(end + 1) if end > 0 else text
