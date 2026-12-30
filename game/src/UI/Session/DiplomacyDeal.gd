class_name DiplomacyDeal
extends RefCounted

## What the player and another country would give each other, and a reader which finds a deal in what the player types.
##
## The reader only knows common phrases. Nothing it finds is done before the player has seen it and signs it.

# Same numbers as deal_item_type_t in the simulation
enum Type {
	NONE, MONEY, LOAN, STATE, MILITARY_ACCESS, ALLIANCE,
}
# Same numbers as deal_answer_t in the simulation
enum Answer {
	ACCEPTED, TOO_LITTLE, NEVER, RELATIONS_TOO_BAD, AT_WAR, INVALID, SENDER_CANT_PAY, RECEIVER_CANT_PAY, TOO_MUCH_DEBT,
	NOT_ENOUGH_POINTS, ASK_THE_PLAYER,
}

## The simulation doesn't take more for each side
const MAX_ITEMS: int = 5
const MAX_AMOUNT: int = 1000000000

const ANSWER_KEYS: Array[StringName] = [
	&"DEAL_ANSWER_ACCEPTED", &"DEAL_ANSWER_TOO_LITTLE", &"DEAL_ANSWER_NEVER", &"DEAL_ANSWER_RELATIONS_TOO_BAD",
	&"DEAL_ANSWER_AT_WAR", &"DEAL_ANSWER_INVALID", &"DEAL_ANSWER_SENDER_CANT_PAY", &"DEAL_ANSWER_RECEIVER_CANT_PAY",
	&"DEAL_ANSWER_TOO_MUCH_DEBT", &"DEAL_ANSWER_NOT_ENOUGH_POINTS", &"DEAL_ANSWER_ASK_THE_PLAYER",
]

const _GIVE: String = "give"
const _WANT: String = "want"
const _SWAP: String = "swap"

# Whose turn it is to give something, longer phrases have to come before those that they start with or contain
const _DIRECTIONS: Array[Array] = [
	[_SWAP, [
		"in return for", "in exchange for", "in return", "in exchange", "if you", "and you", "but you", "you must",
		"as long as you",
	]],
	[_WANT, [
		"you give me", "you give us", "you will give", "youll give", "you give", "you let", "you pay", "you lend", "give me",
		"give us", "gimme", "hand over", "lend me", "lend us", "let me", "let us", "let my", "let our", "allow me", "allow us",
		"allow my", "allow our", "pay me", "pay us", "send me", "send us", "sell me", "sell us", "grant me", "grant us",
		"i want", "we want", "i need", "we need", "i demand", "we demand", "i get", "we get", "i would like", "id like",
		"we would like", "can i", "can we", "could i", "could we", "may i", "may we", "i will take", "ill take", "i take",
	]],
	[_GIVE, [
		"i will give", "we will give", "ill give", "i can give", "we can give", "i give", "we give", "i will pay",
		"we will pay", "ill pay", "i can pay", "i pay", "we pay", "i will lend", "we will lend", "ill lend", "i can lend",
		"i lend", "i will let", "ill let", "i let", "i offer", "we offer", "i will offer", "ill offer", "i will send",
		"ill send", "i will trade", "ill trade", "you can have", "you can take", "you can borrow", "you will get",
		"youll get", "you get", "you may", "you receive", "take my", "have my", "giving you",
	]],
]
const _LOAN_WORDS: PackedStringArray = ["loan", "loans", "lend", "borrow", "credit"]
const _ACCESS_PHRASES: PackedStringArray = [
	"military access", "army access", "access", "passage", "troops through", "army through", "armies through",
	"soldiers through",
]
const _ALLIANCE_PHRASES: PackedStringArray = [
	"alliance", "ally with", "be allies", "become allies", "be allied", "be my ally", "be our ally",
]
const _LAND_WORDS: PackedStringArray = ["province", "state", "land", "territory", "region"]
const _MONEY_WORDS: PackedStringArray = ["money", "gold", "cash", "pounds", "loan"]
const _REFUSALS: PackedStringArray = ["wont", "will not", "never", "refuse to", "not going to"]
# A number before one of these isn't money
const _OTHER_UNITS: PackedStringArray = [
	"year", "years", "month", "months", "day", "days", "percent", "men", "troops", "soldiers", "armies", "brigades", "times",
	"provinces", "states", "ships",
]
const _MULTIPLIERS: Dictionary = {
	"k": 1000, "thousand": 1000, "m": 1000000, "mil": 1000000, "million": 1000000,
}

## Dictionaries with type, amount for money and loans, province and state (its name) for states
var given: Array[Dictionary]
var wanted: Array[Dictionary]
## True if the player talked about land or money without saying which or how much
var is_unclear: bool = false


func is_empty() -> bool:
	return given.is_empty() and wanted.is_empty()


func add_item(items: Array[Dictionary], item: Dictionary) -> void:
	for other: Dictionary in items:
		if other["type"] == item["type"] and other.get("province", 0) == item.get("province", 0):
			if item.has("amount"):
				other["amount"] = mini(other["amount"] + item["amount"], MAX_AMOUNT)
			return
	if items.size() < MAX_ITEMS:
		items.push_back(item)


static func find_item(items: Array[Dictionary], type: Type) -> Dictionary:
	for item: Dictionary in items:
		if item["type"] == type:
			return item
	return {}


## The player offers that much more money, or asks for less.
func add_money(amount: int) -> void:
	var wanted_money: Dictionary = find_item(wanted, Type.MONEY)
	if wanted_money:
		var difference: int = mini(amount, wanted_money["amount"])
		wanted_money["amount"] -= difference
		amount -= difference
		if wanted_money["amount"] <= 0:
			wanted.erase(wanted_money)
	if amount > 0:
		add_item(given, { "type": Type.MONEY, "amount": amount })


static func describe_items(items: Array[Dictionary]) -> String:
	var texts: PackedStringArray
	for item: Dictionary in items:
		match item["type"]:
			Type.MONEY:
				texts.push_back(format_money(item["amount"]))
			Type.LOAN:
				texts.push_back(_translate(&"DEAL_ITEM_LOAN").format({ "amount": format_money(item["amount"]) }))
			Type.STATE:
				texts.push_back(item["state"])
			Type.MILITARY_ACCESS:
				texts.push_back(_translate(&"DEAL_ITEM_ACCESS"))
			Type.ALLIANCE:
				texts.push_back(_translate(&"DEAL_ITEM_ALLIANCE"))
	return ", ".join(texts) if texts else _translate(&"DEAL_ITEM_NOTHING")


static func format_money(amount: float) -> String:
	var digits: String = str(absi(roundi(amount)))
	var text: String = ""
	while digits.length() > 3:
		text = "," + digits.right(3) + text
		digits = digits.left(-3)
	return ("-" if roundi(amount) < 0 else "") + "£" + digits + text


static func _translate(key: StringName) -> String:
	return TranslationServer.translate(key)


## Finds what the player offers and asks for. The states are those of DiplomacySingleton.get_tradable_states.
static func read(message: String, own_states: Array[Dictionary], their_states: Array[Dictionary]) -> DiplomacyDeal:
	var deal := DiplomacyDeal.new()
	var text: String = _simplify(message)
	for refusal: String in _REFUSALS:
		if text.contains(" %s " % refusal):
			return deal

	# Every phrase that was found is replaced by a word with a # and its number in this list
	var finds: Array[Dictionary]
	# Names first, as they can contain any of the other words, and longer ones before those they contain
	var names: Array[Dictionary]
	for state: Dictionary in own_states + their_states:
		for state_name: String in state[&"names"]:
			names.push_back({
				"name": _simplify(state_name).strip_edges(),
				"type": Type.STATE, "province": state[&"province"], "state": state[&"state"],
				"is_own": own_states.has(state),
			})
	names.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["name"].length() > b["name"].length())
	for state_name: Dictionary in names:
		text = _replace_find(text, state_name["name"], state_name, finds)

	for direction_phrases: Array in _DIRECTIONS:
		for phrase: String in direction_phrases[1]:
			text = _replace_find(text, phrase, {
				"direction": direction_phrases[0], "is_loan": phrase.contains("lend") or phrase.contains("borrow"),
			}, finds)
	for phrase: String in _ACCESS_PHRASES:
		text = _replace_find(text, phrase, { "type": Type.MILITARY_ACCESS }, finds)
	for phrase: String in _ALLIANCE_PHRASES:
		text = _replace_find(text, phrase, { "type": Type.ALLIANCE }, finds)

	var words: PackedStringArray = text.split(" ", false)
	var direction: String = ""
	var is_loan: bool = _is_loan_before_swap(words, 0, finds)
	var has_item: bool = false
	var has_direction: bool = false
	var mentions_land: bool = false
	var mentions_money: bool = false
	var index: int = 0
	while index < words.size():
		var word: String = words[index]
		index += 1
		var item: Dictionary = {}
		var is_swap: bool = word == "for" and has_item
		if word.begins_with("#"):
			var find: Dictionary = finds[word.substr(1).to_int()]
			if not find.has("direction"):
				item = find
			elif find["direction"] == _SWAP:
				# "in return" says something new only once there is something to return
				is_swap = has_item or direction.is_empty()
			else:
				direction = find["direction"]
				has_direction = true
				is_loan = _is_loan_before_swap(words, index - 1, finds)
		elif word.is_valid_int() or word.is_valid_float():
			var amount: float = word.to_float()
			if index < words.size() and _MULTIPLIERS.has(words[index]):
				amount *= _MULTIPLIERS[words[index]]
				index += 1
			var is_money: bool = index >= words.size() or not words[index] in _OTHER_UNITS
			if is_money and amount >= 1:
				item = { "type": Type.LOAN if is_loan else Type.MONEY, "amount": int(minf(amount, MAX_AMOUNT)) }
		elif word in _LAND_WORDS:
			mentions_land = true
		elif word in _MONEY_WORDS:
			mentions_money = true

		if is_swap:
			direction = _WANT if direction == _GIVE else _GIVE
			has_direction = true
			has_item = false
			is_loan = _is_loan_before_swap(words, index, finds)
		if item.is_empty():
			continue

		has_item = true
		var is_given: bool = direction == _GIVE
		if item["type"] == Type.STATE:
			# Nobody can give what belongs to the other one, so the owner says more than the words
			is_given = item["is_own"]
			if direction.is_empty():
				direction = _GIVE if is_given else _WANT
			item = { "type": Type.STATE, "province": item["province"], "state": item["state"] }
		elif direction.is_empty():
			# "5000 for Alsace", but "an alliance for 5000"
			direction = _GIVE if item["type"] == Type.MONEY else _WANT
			is_given = direction == _GIVE
		if item["type"] == Type.ALLIANCE and (
			find_item(deal.given, Type.ALLIANCE) or find_item(deal.wanted, Type.ALLIANCE)
		):
			continue
		deal.add_item(deal.given if is_given else deal.wanted, item.duplicate())

	var has_state: bool = not (find_item(deal.given, Type.STATE).is_empty() and find_item(deal.wanted, Type.STATE).is_empty())
	var has_amount: bool = false
	for item: Dictionary in deal.given + deal.wanted:
		has_amount = has_amount or item.has("amount")
	deal.is_unclear = has_direction and ((mentions_land and not has_state) or (mentions_money and not has_amount))
	# Without any of these it's only talk that happens to have a name or number in it
	if not has_direction and not find_item(deal.wanted, Type.ALLIANCE):
		deal.given.clear()
		deal.wanted.clear()
	return deal


static func _replace_find(text: String, phrase: String, find: Dictionary, finds: Array[Dictionary]) -> String:
	if phrase.is_empty() or not text.contains(" %s " % phrase):
		return text
	finds.push_back(find)
	return text.replace(" %s " % phrase, " #%d " % (finds.size() - 1))


# Lower case words between single spaces, with numbers like "£5,000.50" and "10k" taken apart
static func _simplify(message: String) -> String:
	var text: String = message.to_lower().replace("'", "").replace("’", "")
	text = RegEx.create_from_string("(\\d)[,. ](?=\\d{3}(\\D|$))").sub(text, "$1", true)
	text = RegEx.create_from_string("(\\d)(k|m|mil)\\b").sub(text, "$1 $2", true)
	# Keeps the points inside numbers
	text = RegEx.create_from_string("(?<!\\d)\\.|\\.(?!\\d)").sub(text, " ", true)
	text = RegEx.create_from_string("[^\\p{L}\\p{N}.]+").sub(text, " ", true)
	return " " + " ".join(text.split(" ", false)) + " "


static func _is_loan_before_swap(words: PackedStringArray, from: int, finds: Array[Dictionary]) -> bool:
	for index: int in range(from, words.size()):
		var word: String = words[index]
		var find: Dictionary = finds[word.substr(1).to_int()] if word.begins_with("#") else {}
		if word in _LOAN_WORDS or (index == from and find.get("is_loan", false)):
			return true
		if index == from:
			continue
		if word == "for" or find.has("direction"):
			return false
	return false


## What the rules of the game say about it, see DiplomacySingleton.evaluate_deal.
func evaluate(country: String) -> Dictionary:
	return DiplomacySingleton.evaluate_deal(country, given, wanted)


func propose(country: String) -> void:
	DiplomacySingleton.propose_deal(country, given, wanted)


func describe() -> String:
	return _translate(&"DEAL_TERMS").format({ "given": describe_items(given), "wanted": describe_items(wanted) })


static func describe_answer(evaluation: Dictionary) -> String:
	if evaluation["answer"] == Answer.TOO_LITTLE and evaluation["missing_money"] > 0:
		return _translate(&"DEAL_ANSWER_MISSING_MONEY").format({ "money": format_money(evaluation["missing_money"]) })
	return _translate(ANSWER_KEYS[evaluation["answer"]])
