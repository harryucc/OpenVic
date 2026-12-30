extends PanelContainer

## One factory on the production screen, with everything that can be done with it.
## Everything on it has a popup, which also explains why a button can't be used.

const FactoryIcon = preload("res://src/UI/Session/FactoryIcon.gd")

# Matches BuildingInstance::ExpansionState
enum ConstructionState { CANNOT_EXPAND, CAN_EXPAND, PREPARING, EXPANDING }

const BACKGROUND_COLOUR := Color(0.93, 0.91, 0.85)
const BORDER_COLOUR := Color(0.6, 0.54, 0.44)
const TEXT_COLOUR := Color(0.1, 0.08, 0.06)
const NOTE_COLOUR := Color(0.4, 0.36, 0.3)
const GOOD_COLOUR := Color(0.1, 0.4, 0.1)
const BAD_COLOUR := Color(0.6, 0.1, 0.1)
const DISABLED_TEXT_COLOUR := Color(0.36, 0.34, 0.3)
const PRIORITY_COUNT: int = 4
# For the popups
const BAD_TEXT_COLOUR: String = "#99191f"

var _province_number: int
var _factory: Dictionary
# What the country's laws and ruling party allow, see describe_rule
var _rules: Dictionary
var _popup: OrnatePopup
var _is_destroy_confirmed: bool = false

var _icon: FactoryIcon
var _title_label: Label
var _status_label: Label
var _workers_label: Label
var _goods_label: Label
var _money_label: Label
var _progress_bar: ProgressBar
var _expand_button: Button
var _close_button: Button
var _subsidise_button: Button
var _priority_button: Button
var _destroy_button: Button


func _init(popup: OrnatePopup) -> void:
	_popup = popup
	var box := StyleBoxFlat.new()
	box.bg_color = BACKGROUND_COLOUR
	box.border_color = BORDER_COLOUR
	box.set_border_width_all(1)
	box.set_content_margin_all(6)
	add_theme_stylebox_override(&"panel", box)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 8)
	add_child(row)
	_icon = FactoryIcon.new()
	_icon.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(_icon)

	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 1)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(column)
	var title_row := HBoxContainer.new()
	column.add_child(title_row)
	_title_label = _add_label(title_row, 15)
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_label.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_status_label = _add_label(title_row, 13)
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_workers_label = _add_label(column, 13)
	_goods_label = _add_label(column, 13)
	_goods_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_money_label = _add_label(column, 13)

	_progress_bar = ProgressBar.new()
	_progress_bar.max_value = 1.0
	_progress_bar.step = 0.001
	_progress_bar.show_percentage = false
	_progress_bar.custom_minimum_size.y = 6
	column.add_child(_progress_bar)

	var buttons := HFlowContainer.new()
	column.add_child(buttons)
	_expand_button = _add_button(buttons, _expand)
	_close_button = _add_button(buttons, _toggle_closed)
	_subsidise_button = _add_button(buttons, _toggle_subsidised)
	_priority_button = _add_button(buttons, _change_priority)
	_priority_button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_destroy_button = _add_button(buttons, _destroy)
	_destroy_button.mouse_exited.connect(_cancel_destroy)
	for control: Control in _get_controls_with_popups():
		# Unlike with STOP, the list can still be scrolled while the mouse is over it
		control.mouse_filter = Control.MOUSE_FILTER_PASS
		_popup.watch(control)


func _get_controls_with_popups() -> Array[Control]:
	return [
		_status_label, _workers_label, _goods_label, _money_label, _progress_bar, _expand_button, _close_button,
		_subsidise_button, _priority_button, _destroy_button,
	]


## Has to be called instead of queue_free, so that no popup is left behind.
func remove() -> void:
	for control: Control in _get_controls_with_popups():
		_popup.forget(control)
	queue_free()


## [param state] is what MenuSingleton.get_production_menu_state_info returns, and [param factory] one of its factories.
func set_factory(province_number: int, state: Dictionary, factory: Dictionary) -> void:
	_province_number = province_number
	_factory = factory
	_rules = state[&"rules"]
	var is_built: bool = factory[&"is_built"]
	var is_closed: bool = factory[&"is_closed"]
	var employees: int = factory[&"employees"]

	_icon.set_factory(factory[&"colour"], employees > 0, is_built)
	_title_label.text = tr(&"FACTORY_TITLE").format({ "name": factory[&"name"], "level": factory[&"level"] })
	_update_status()

	_workers_label.visible = is_built
	_goods_label.visible = is_built
	_money_label.visible = is_built
	if is_built:
		_update_production(state)

	var construction_state: ConstructionState = factory[&"construction_state"]
	_progress_bar.visible = construction_state in [ConstructionState.PREPARING, ConstructionState.EXPANDING]
	_progress_bar.value = factory[&"construction_progress"]

	_expand_button.visible = is_built
	_expand_button.text = "FACTORY_EXPAND"
	_expand_button.disabled = factory[&"cannot_expand_reason"] != ""
	_close_button.visible = is_built
	_close_button.text = "FACTORY_OPEN" if is_closed else "FACTORY_CLOSE"
	_close_button.disabled = not _is_allowed(&"open" if is_closed else &"close")
	_subsidise_button.visible = is_built
	_subsidise_button.text = "FACTORY_STOP_SUBSIDIES" if factory[&"is_subsidised"] else "FACTORY_SUBSIDISE"
	_subsidise_button.disabled = not factory[&"is_subsidised"] and not _is_allowed(&"subsidise")
	_priority_button.visible = is_built
	_priority_button.text = tr(&"FACTORY_PRIORITY").format({ "priority": factory[&"priority"] })
	_priority_button.disabled = not _is_allowed(&"set_priority")
	_destroy_button.disabled = is_built and not _is_allowed(&"destroy")
	_update_destroy_button()
	_update_button_popups()


func _update_status() -> void:
	var colour: Color = NOTE_COLOUR
	var text: String = ""
	var details: String = ""
	match _factory[&"construction_state"]:
		ConstructionState.PREPARING:
			text = tr(&"FACTORY_GATHERING").format({ "percent": roundi(_factory[&"construction_progress"] * 100.0) })
			details = _describe_gathered_goods()
		ConstructionState.EXPANDING:
			text = tr(&"FACTORY_BUILDING").format({ "date": _factory[&"construction_end_date"] })
			details = tr(&"FACTORY_BUILDING_TOOLTIP")
		_:
			if _factory[&"is_closed"]:
				text = tr(&"FACTORY_IS_CLOSED")
				details = tr(&"FACTORY_CLOSE_TOOLTIP")
				colour = BAD_COLOUR
			elif _factory[&"input_satisfaction"] < 0.5:
				text = tr(&"FACTORY_LACKS_INPUTS")
				details = tr(&"FACTORY_LACKS_INPUTS_TOOLTIP")
				colour = BAD_COLOUR
			elif _factory[&"activity"] < 0.99:
				text = tr(&"FACTORY_REDUCED").format({ "percent": roundi(_factory[&"activity"] * 100.0) })
				details = tr(&"FACTORY_REDUCED_TOOLTIP")
				colour = BAD_COLOUR
	if _factory[&"paid_by_capitalists"]:
		text += "\n" + tr(&"CONSTRUCTION_PAID_BY_CAPITALISTS")
	_status_label.text = text
	_popup.set_text(_status_label, text, details)
	_popup.set_text(_progress_bar, text, details)
	_status_label.add_theme_color_override(&"font_color", colour)


static func _make_line(description: String, value: String) -> String:
	return "%s: [b]%s[/b]" % [OrnatePanel.escape(description), OrnatePanel.escape(value)]


func _describe_gathered_goods() -> String:
	var lines: PackedStringArray = [tr(&"FACTORY_GATHERING_TOOLTIP")]
	for good: Dictionary in _factory.get(&"gathered_goods", []):
		var line: String = _make_line(good[&"name"], "%.1f / %.1f" % [good[&"gathered"], good[&"needed"]])
		if good[&"gathered"] < good[&"needed"]:
			line = "[color=%s]%s[/color]" % [BAD_TEXT_COLOUR, line]
		lines.push_back(line)
	return "\n".join(lines)


func _update_production(state: Dictionary) -> void:
	_workers_label.text = tr(&"FACTORY_WORKERS").format({
		"count": GUINode.int_to_string_commas(_factory[&"employees"]),
		"max": GUINode.int_to_string_commas(_factory[&"max_employees"]),
	})
	var jobs: PackedStringArray
	for job: Dictionary in _factory[&"jobs"]:
		jobs.push_back(_make_line(job[&"name"], GUINode.int_to_string_commas(job[&"count"])))
	jobs.push_back(_make_line(tr(&"FACTORY_JOBLESS_IN_REGION"), GUINode.int_to_string_commas(state[&"unemployed"])))
	_popup.set_text(_workers_label, _workers_label.text, "\n".join(jobs))

	var inputs: PackedStringArray
	var input_lines: PackedStringArray = [tr(&"FACTORY_INPUTS_TOOLTIP")]
	for input: Dictionary in _factory[&"inputs"]:
		var quantities: String = "%.2f / %.2f" % [input[&"stockpile"], input[&"needed"]]
		inputs.push_back("%s %s" % [input[&"name"], quantities])
		var line: String = _make_line(input[&"name"], quantities)
		if input[&"stockpile"] < input[&"needed"]:
			line = "[color=%s]%s[/color]" % [BAD_TEXT_COLOUR, line]
		input_lines.push_back(line)
	_goods_label.text = tr(&"FACTORY_GOODS").format({
		"output": "%.2f" % _factory[&"output"],
		"good": _factory[&"good"],
		"inputs": ", ".join(inputs) if inputs else "-",
	})
	_popup.set_text(_goods_label, tr(&"FACTORY_GOODS_TITLE"), "\n".join(input_lines))

	var profit: float = _factory[&"average_profit"]
	_money_label.text = tr(&"FACTORY_PROFIT").format({
		"profit": "%+.2f" % profit,
		"budget": "%.2f" % _factory[&"budget"],
	})
	_money_label.add_theme_color_override(&"font_color", BAD_COLOUR if profit < 0.0 else GOOD_COLOUR)
	_popup.set_text(_money_label, tr(&"FACTORY_MONEY_TITLE"), "\n".join(PackedStringArray([
		_make_line(tr(&"FACTORY_SALES"), "%.2f" % _factory[&"revenue"]),
		_make_line(tr(&"FACTORY_GOODS_USED"), "%.2f" % _factory[&"input_costs"]),
		_make_line(tr(&"FACTORY_WAGES"), "%.2f" % _factory[&"wages"]),
		_make_line(tr(&"FACTORY_SUBSIDIES"), "%.2f" % _factory[&"subsidies"]),
		"",
		tr(&"FACTORY_MONEY_NOTE"),
	])))


func _is_allowed(rule: StringName) -> bool:
	return _rules[rule][&"allowed"]


func _update_button_popups() -> void:
	var expand_details: String = ""
	match _factory[&"cannot_expand_reason"]:
		"":
			pass
		"FACTORY_FORBIDDEN":
			expand_details = describe_rule(_rules[&"expand"])
			if _is_allowed(&"capitalists_expand"):
				expand_details += "\n" + tr(&"FACTORY_CAPITALISTS_EXPAND")
		var reason:
			expand_details = make_warning(tr(reason))
	if expand_details:
		expand_details += "\n\n"
	_popup.set_text(
		_expand_button, tr(&"FACTORY_EXPAND_TITLE").format({ "level": int(_factory[&"level"]) + 1 }),
		expand_details + describe_costs(_factory)
	)

	var is_closed: bool = _factory[&"is_closed"]
	_set_action_popup(
		_close_button, &"FACTORY_OPEN" if is_closed else &"FACTORY_CLOSE",
		&"FACTORY_OPEN_TOOLTIP" if is_closed else &"FACTORY_CLOSE_TOOLTIP", &"open" if is_closed else &"close"
	)
	var is_subsidised: bool = _factory[&"is_subsidised"]
	_set_action_popup(
		_subsidise_button, &"FACTORY_STOP_SUBSIDIES" if is_subsidised else &"FACTORY_SUBSIDISE",
		&"FACTORY_SUBSIDISE_TOOLTIP", &"" if is_subsidised else &"subsidise"
	)
	_set_action_popup(_priority_button, &"FACTORY_PRIORITY_TITLE", &"FACTORY_PRIORITY_TOOLTIP", &"set_priority")
	if _factory[&"is_built"]:
		_set_action_popup(_destroy_button, &"FACTORY_DESTROY", &"FACTORY_DESTROY_TOOLTIP", &"destroy")
	else:
		_set_action_popup(_destroy_button, &"FACTORY_CANCEL", &"FACTORY_CANCEL_TOOLTIP", &"")


## [param rule] is what has to be allowed for the button to work, if anything.
func _set_action_popup(button: Button, title: StringName, description: StringName, rule: StringName) -> void:
	var details: String = tr(description)
	if rule and not _is_allowed(rule):
		details = describe_rule(_rules[rule]) + "\n\n" + details
	_popup.set_text(button, tr(title), details)


static func make_warning(text: String) -> String:
	return "[color=%s]%s[/color]" % [BAD_TEXT_COLOUR, OrnatePanel.escape(text)]


## Explains why a rule doesn't allow something, and which policies of a ruling party would.
static func describe_rule(rule: Dictionary) -> String:
	var policies: PackedStringArray = rule.get(&"allowing_policies", PackedStringArray())
	if policies.is_empty():
		return make_warning(TranslationServer.translate(&"FACTORY_NEVER_ALLOWED"))
	var text: String = TranslationServer.translate(&"FACTORY_FORBIDDEN")
	if rule[&"policy"]:
		text = String(TranslationServer.translate(&"FACTORY_FORBIDDEN_BY_POLICY")).format({ "policy": rule[&"policy"] })
	return make_warning(text) + "\n" + OrnatePanel.escape(
		String(TranslationServer.translate(&"FACTORY_ALLOWING_POLICIES")).format({ "policies": ", ".join(policies) })
	)


## [param costs] can be a factory or something that could be built. For popups.
static func describe_costs(costs: Dictionary) -> String:
	var lines: PackedStringArray = [TranslationServer.translate(&"FACTORY_COST_GOODS")]
	for good: Dictionary in costs[&"goods_cost"]:
		lines.push_back(_make_line(good[&"name"], "%.1f" % good[&"quantity"]))
	lines.push_back("")
	if &"money_cost" in costs:
		lines.push_back(_make_line(TranslationServer.translate(&"FACTORY_COST_MONEY"), "%.1f" % costs[&"money_cost"]))
	lines.push_back(_make_line(TranslationServer.translate(&"FACTORY_COST_TOTAL"), "%.1f" % costs[&"total_cost"]))
	lines.push_back(_make_line(TranslationServer.translate(&"FACTORY_COST_DAYS"), "%d" % costs[&"build_days"]))
	return "\n".join(lines)


func _expand() -> void:
	PlayerSingleton.expand_factory(_province_number, _factory[&"type"])


func _toggle_closed() -> void:
	PlayerSingleton.set_factory_closed(_province_number, _factory[&"type"], not _factory[&"is_closed"])


func _toggle_subsidised() -> void:
	PlayerSingleton.set_factory_subsidised(_province_number, _factory[&"type"], not _factory[&"is_subsidised"])


func _change_priority() -> void:
	PlayerSingleton.set_factory_priority(
		_province_number, _factory[&"type"], (int(_factory[&"priority"]) + 1) % PRIORITY_COUNT
	)


# Destroying can't be undone, so it takes two clicks
func _destroy() -> void:
	if _is_destroy_confirmed:
		_is_destroy_confirmed = false
		PlayerSingleton.destroy_factory(_province_number, _factory[&"type"])
	else:
		_is_destroy_confirmed = true
	_update_destroy_button()


func _cancel_destroy() -> void:
	_is_destroy_confirmed = false
	_update_destroy_button()


func _update_destroy_button() -> void:
	if _is_destroy_confirmed:
		_destroy_button.text = "FACTORY_CONFIRM"
	elif _factory.get(&"is_built", true):
		_destroy_button.text = "FACTORY_DESTROY"
	else:
		_destroy_button.text = "FACTORY_CANCEL"


func _add_label(parent: Control, font_size: int) -> Label:
	var label := Label.new()
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.add_theme_color_override(&"font_color", TEXT_COLOUR)
	label.add_theme_font_size_override(&"font_size", font_size)
	parent.add_child(label)
	return label


func _add_button(parent: Control, action: Callable) -> Button:
	var button := Button.new()
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override(&"font_size", 13)
	button.add_theme_color_override(&"font_disabled_color", DISABLED_TEXT_COLOUR)
	button.pressed.connect(action)
	parent.add_child(button)
	return button
