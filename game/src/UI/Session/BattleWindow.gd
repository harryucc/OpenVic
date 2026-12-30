class_name BattleWindow
extends InfoWindow

## One battle while it is fought, and its result afterwards. Opened by the markers on the map and by WarList.

const WINDOW_SIZE := Vector2(600, 540)

# See BattleSingleton.get_battle, 0 is none
var _battle_id: int = 0


func _init() -> void:
	super(WINDOW_SIZE)


func open(battle_id: int) -> void:
	_battle_id = battle_id
	show()
	_update()


func _update() -> void:
	if not visible:
		return
	var battle: Dictionary = BattleSingleton.get_battle(_battle_id)
	if battle.is_empty():
		close()
		return

	_clear()
	_title_label.text = tr(&"BATTLE_TITLE").format({ "location": battle[&"location"] })
	var attacker: Dictionary = battle[&"attacker"]
	var defender: Dictionary = battle[&"defender"]
	if battle[&"is_over"]:
		_add_result(battle)
	else:
		_add_text(
			tr(&"BATTLE_SINCE").format({ "date": battle[&"start_date"], "days": battle[&"days"] }), NOTE_COLOUR
		)

	var sides := HBoxContainer.new()
	sides.add_theme_constant_override(&"separation", 16)
	_column.add_child(sides)
	_add_side(sides, attacker, &"BATTLE_ATTACKER", battle[&"is_over"])
	_add_side(sides, defender, &"BATTLE_DEFENDER", battle[&"is_over"])
	if battle[&"is_over"]:
		return

	_add_heading(tr(&"BATTLE_LINES"))
	var lines := BattleLines.new()
	lines.show_lines(attacker, defender)
	_column.add_child(lines)
	_add_text(tr(&"BATTLE_LINES_HINT"), NOTE_COLOUR)
	if attacker[&"is_player"] or defender[&"is_player"]:
		_add_text(tr(&"BATTLE_RETREAT_HINT"), NOTE_COLOUR)


func _add_result(battle: Dictionary) -> void:
	var player_side: StringName = &""
	for side: StringName in [&"attacker", &"defender"]:
		if battle[side][&"is_player"]:
			player_side = side
	var winner: StringName = &""
	match battle[&"result"]:
		BattleSingleton.RESULT_ATTACKER_WON:
			winner = &"attacker"
		BattleSingleton.RESULT_DEFENDER_WON:
			winner = &"defender"

	if winner == &"":
		_add_text(tr(&"BATTLE_NO_WINNER"), TEXT_COLOUR, HEADING_SIZE)
	elif player_side == &"":
		_add_text(
			tr(&"BATTLE_WINNER").format({ "country": battle[winner][&"countries"][0] }), TEXT_COLOUR, HEADING_SIZE
		)
	elif player_side == winner:
		_add_text(tr(&"BATTLE_WON"), GOOD_COLOUR, HEADING_SIZE)
	else:
		_add_text(tr(&"BATTLE_LOST"), BAD_COLOUR, HEADING_SIZE)
	_add_text(
		tr(&"BATTLE_DATES").format({ "start": battle[&"start_date"], "end": battle[&"end_date"] }), NOTE_COLOUR
	)


func _add_side(parent: Control, side: Dictionary, title_key: StringName, is_over: bool) -> void:
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Both sides get the same width
	column.custom_minimum_size.x = 1.0
	parent.add_child(column)

	var stripe := ColorRect.new()
	stripe.color = side[&"colour"]
	stripe.custom_minimum_size.y = 6.0
	column.add_child(stripe)
	_add_label(column, tr(title_key), NOTE_COLOUR, TEXT_SIZE)
	_add_label(column, ", ".join(side[&"countries"]), TEXT_COLOUR, HEADING_SIZE)
	if not is_over:
		var leader: String = side[&"leader"]
		_add_label(
			column, tr(&"ARMY_LEADER").format({ "name": leader }) if leader else tr(&"ARMY_NO_LEADER"), TEXT_COLOUR, TEXT_SIZE
		)
		_add_label(column, tr(&"BATTLE_MEN").format({
			"men": GUINode.int_to_string_commas(side[&"men"]),
			"initial": GUINode.int_to_string_commas(side[&"initial_men"]),
		}), TEXT_COLOUR, TEXT_SIZE)
		_add_label(column, tr(&"BATTLE_ORGANISATION").format({
			"organisation": "%d%%" % roundi(side[&"organisation"] * 100.0),
		}), TEXT_COLOUR, TEXT_SIZE)
		_add_label(column, tr(&"BATTLE_DICE").format({
			"dice": side[&"dice"], "bonus": "%+d" % side[&"bonus"],
		}), TEXT_COLOUR, TEXT_SIZE)
	else:
		_add_label(column, tr(&"BATTLE_INITIAL_MEN").format({
			"men": GUINode.int_to_string_commas(side[&"initial_men"]),
		}), TEXT_COLOUR, TEXT_SIZE)
	_add_label(column, tr(&"BATTLE_LOSSES").format({
		"men": GUINode.int_to_string_commas(side[&"losses"]),
	}), BAD_COLOUR, TEXT_SIZE)
