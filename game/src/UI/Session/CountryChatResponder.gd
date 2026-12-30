extends RefCounted

## Decides what a country says back to the player.
##
## This version only recognises common words and picks a prepared answer that fits the country's
## personality, plans and mood. To use a language model instead, write another script with the same
## [method respond] and [signal replied], and give it to CountryChatPanel. The answer arrives through a
## signal so that it can take as long as it needs.

## [param mood_change] is how much better or worse the country now feels about the player in this
## conversation. [param relation_change] is the lasting effect on the relation between the countries.
signal replied(country: String, text: String, mood_change: int, relation_change: int)

const MOOD_FURIOUS: int = -60
const MOOD_COLD: int = -15
const MOOD_WARM: int = 25

const TRAITS: PackedStringArray = ["ambition", "militarism", "curiosity", "compassion", "thrift"]

# The first topic with a matching word or phrase is used, so the order matters: "sorry I called you an
# idiot" is an apology, not an insult. Phrases are compared in lower case and without punctuation.
const TOPIC_PHRASES: Array[Array] = [
	["APOLOGY", ["sorry", "apologise", "apologize", "apologies", "apology", "forgive me", "my mistake"]],
	["INSULT", [
		"fuck", "fucking", "fucker", "fucked", "fuk", "fck", "motherfucker", "shit", "shitty", "bullshit", "bitch",
		"bastard", "bastards", "asshole", "arsehole", "ass", "arse", "dick", "dickhead", "cunt", "wanker", "twat",
		"prick", "piss off", "idiot", "idiots", "stupid", "moron", "dumb", "dumbass", "fool", "fools", "loser",
		"losers", "pathetic", "ugly", "coward", "cowards", "weakling", "scum", "trash", "garbage", "screw you",
		"go to hell", "i hate you", "you suck", "shut up", "hate you", "worthless", "useless", "pig", "pigs", "clown",
	]],
	["THREAT", [
		"declare war", "destroy you", "crush you", "kill you", "invade", "conquer you", "conquer your", "annex",
		"burn your", "attack you", "surrender", "or else", "you will regret", "youll regret", "wipe you out",
		"end you", "nuke you",
	]],
	["ALLIANCE", ["alliance", "ally", "allies", "allied", "join me", "join us", "work together", "pact", "treaty"]],
	["PEACE", ["peace", "truce", "ceasefire", "stop fighting", "end the war", "friends", "friendship"]],
	["WAR", ["war", "wars", "army", "armies", "fight", "battle", "soldiers", "navy", "military"]],
	["TRADE", ["trade", "buy", "sell", "money", "gold", "coal", "iron", "tariff", "tariffs", "market", "goods", "loan"]],
	["LAND", [
		"give me your", "your land", "province", "provinces", "territory", "border", "borders", "colony", "colonies",
	]],
	["PLANS", [
		"your plan", "your plans", "your goal", "your goals", "what are you doing", "what will you do",
		"what do you want", "you up to", "your intentions",
	]],
	["IDENTITY", ["who are you", "your name", "are you real", "are you a bot", "are you an ai", "about yourself"]],
	["FEELINGS", ["how are you", "how do you feel", "do you like me", "do you hate me", "what do you think of me"]],
	["THANKS", ["thanks", "thank you", "thx", "cheers", "grateful"]],
	["FAREWELL", ["bye", "goodbye", "farewell", "see you", "good night"]],
	["GREETING", ["hello", "hi", "hey", "greetings", "good morning", "good day", "good evening", "yo", "sup"]],
	["PRAISE", [
		"great", "good", "nice", "love", "admire", "respect", "beautiful", "brilliant", "amazing", "impressive",
		"wonderful", "magnificent", "awesome", "cool", "best", "well done", "congratulations",
	]],
]

const MOOD_CHANGES: Dictionary = {
	"APOLOGY": 10,
	"INSULT": -15,
	"THREAT": -12,
	"ALLIANCE": 1,
	"PEACE": 2,
	"THANKS": 3,
	"PRAISE": 6,
	"GREETING": 1,
}

# There is no reward for praise, otherwise repeating it would be the best diplomacy in the game
const RELATION_CHANGES: Dictionary = {
	"APOLOGY": 5,
	"INSULT": -15,
	"THREAT": -10,
}

var _punctuation := RegEx.create_from_string("[^\\p{L}\\p{N}]+")


## How a country feels about the player before they have said anything, from -100 to 100.
static func get_starting_mood(relation: int, is_ally: bool, is_enemy: bool) -> int:
	@warning_ignore("integer_division")
	var mood: int = relation / 4
	if is_ally:
		mood += 30
	if is_enemy:
		mood -= 50
	return clampi(mood, -100, 100)


static func get_tone(mood: int) -> String:
	if mood <= MOOD_FURIOUS:
		return "FURIOUS"
	if mood <= MOOD_COLD:
		return "COLD"
	return "WARM" if mood >= MOOD_WARM else "CALM"


## [param context] describes the country and the conversation so far:
## country, country_name, player_name, mood, goal, personality, is_ally, is_enemy and lines, an Array with a
## Dictionary (from_player, text) for each earlier message.
## If the message offers a deal it also has deal_given and deal_wanted, the terms as text, and deal_answer
## (DiplomacyDeal.Answer) and deal_missing_money, which the rules of the game decided. is_deal_unclear is true if the
## player didn't say how much money or which land they mean.
func respond(context: Dictionary, message: String) -> void:
	var topic: String = find_topic(message)
	var mood_change: int = MOOD_CHANGES.get(topic, 0)
	var key: String = _choose_reply_key(context, topic)
	var text: String = tr(key).format({
		"country": context.get("country_name", ""), "player": context.get("player_name", ""),
		"money": DiplomacyDeal.format_money(context.get("deal_missing_money", 0)),
	})
	replied.emit(context.get("country", ""), text, mood_change, RELATION_CHANGES.get(topic, 0))


func find_topic(message: String) -> String:
	var plain_message: String = message.to_lower().replace("'", "").replace("’", "")
	plain_message = " %s " % _punctuation.sub(plain_message, " ", true).strip_edges()
	for topic: Array in TOPIC_PHRASES:
		for phrase: String in topic[1]:
			if plain_message.contains(" %s " % phrase):
				return topic[0]
	return "UNKNOWN"


func _choose_reply_key(context: Dictionary, topic: String) -> String:
	var tone: String = get_tone(context.get("mood", 0))
	var trait_name: String = _get_strongest_trait(context.get("personality", {}))

	if topic == "APOLOGY":
		return "CHAT_APOLOGY_%s" % tone
	if tone == "FURIOUS":
		return "CHAT_FURIOUS_%d" % randi_range(1, 3)

	match topic:
		"INSULT", "THREAT":
			return "CHAT_%s_%s" % [topic, trait_name.to_upper()]
	if context.has("deal_answer"):
		return _get_deal_key(context)
	if context.get("is_deal_unclear", false):
		return "CHAT_DEAL_UNCLEAR"

	match topic:
		"UNKNOWN":
			return "CHAT_UNKNOWN_%s_%d" % [trait_name.to_upper(), randi_range(1, 2)]
		"PLANS":
			return "CHAT_PLANS_COLD" if tone == "COLD" else "CHAT_PLANS_%s" % context.get("goal", "balanced")
		"ALLIANCE":
			if context.get("is_ally", false):
				return "CHAT_ALLIANCE_ALREADY"
		"PEACE":
			if context.get("is_enemy", false):
				return "CHAT_PEACE_AT_WAR"
	return "CHAT_%s_%s" % [topic, tone]


func _get_deal_key(context: Dictionary) -> String:
	match context["deal_answer"]:
		DiplomacyDeal.Answer.ACCEPTED:
			return "CHAT_DEAL_ACCEPTED"
		DiplomacyDeal.Answer.TOO_LITTLE:
			return "CHAT_DEAL_MISSING_MONEY" if context["deal_missing_money"] > 0 else "CHAT_DEAL_TOO_LITTLE"
		DiplomacyDeal.Answer.NEVER:
			return "CHAT_DEAL_NEVER"
		DiplomacyDeal.Answer.RELATIONS_TOO_BAD:
			return "CHAT_DEAL_RELATIONS_TOO_BAD"
		DiplomacyDeal.Answer.AT_WAR:
			return "CHAT_PEACE_AT_WAR"
		DiplomacyDeal.Answer.SENDER_CANT_PAY:
			return "CHAT_DEAL_SENDER_CANT_PAY"
		DiplomacyDeal.Answer.RECEIVER_CANT_PAY:
			return "CHAT_DEAL_RECEIVER_CANT_PAY"
		DiplomacyDeal.Answer.TOO_MUCH_DEBT:
			return "CHAT_DEAL_TOO_MUCH_DEBT"
	return "CHAT_DEAL_IMPOSSIBLE"


func _get_strongest_trait(personality: Dictionary) -> String:
	var strongest: String = TRAITS[0]
	for trait_name: String in TRAITS:
		if personality.get(trait_name, 0.0) > personality.get(strongest, 0.0):
			strongest = trait_name
	return strongest
