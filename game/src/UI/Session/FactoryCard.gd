extends PanelContainer

## One factory on the production screen, with everything that can be done with it.

const FactoryIcon = preload("res://src/UI/Session/FactoryIcon.gd")

# Matches BuildingInstance::ExpansionState
enum ConstructionState { CANNOT_EXPAND, CAN_EXPAND, PREPARING, EXPANDING }

const BACKGROUND_COLOUR := Color(0.93, 0.91, 0.85)
const BORDER_COLOUR := Color(0.6, 0.54, 0.44)
const TEXT_COLOUR := Color(0.1, 0.08, 0.06)
const NOTE_COLOUR := Color(0.4, 0.36, 0.3)
const GOOD_COLOUR := Color(0.1, 0.4, 0.1)
const BAD_COLOUR := Color(0.6, 0.1, 0.1)
const PRIORITY_COUNT: int = 4

var _province_number: int
var _factory: Dictionary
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


func _init() -> void:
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
	_status_label = _add_label(title_row, 13)
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_workers_label = _add_label(column, 13)
	_goods_label = _add_label(column, 13)
	_goods_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_money_label = _add_label(column, 13)
	_money_label.mouse_filter = Control.MOUSE_FILTER_STOP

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
	_close_button.tooltip_text = "FACTORY_CLOSE_TOOLTIP"
	_subsidise_button = _add_button(buttons, _toggle_subsidised)
	_subsidise_button.tooltip_text = "FACTORY_SUBSIDISE_TOOLTIP"
	_priority_button = _add_button(buttons, _change_priority)
	_priority_button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_destroy_button = _add_button(buttons, _destroy)
	_destroy_button.mouse_exited.connect(_cancel_destroy)


## [param factory] is one of the factories from MenuSingleton.get_production_menu_state_info
func set_factory(province_number: int, factory: Dictionary) -> void:
	_province_number = province_number
	_factory = factory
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
		_update_production()

	var state: ConstructionState = factory[&"construction_state"]
	_progress_bar.visible = state == ConstructionState.PREPARING or state == ConstructionState.EXPANDING
	_progress_bar.value = factory[&"construction_progress"]

	_expand_button.visible = is_built
	_expand_button.text = "FACTORY_EXPAND"
	_expand_button.disabled = not factory[&"can_expand"]
	_expand_button.tooltip_text = describe_costs(factory)
	_close_button.visible = is_built
	_close_button.text = "FACTORY_OPEN" if is_closed else "FACTORY_CLOSE"
	_close_button.disabled = not factory[&"can_open_or_close"]
	_subsidise_button.visible = is_built
	_subsidise_button.text = "FACTORY_STOP_SUBSIDIES" if factory[&"is_subsidised"] else "FACTORY_SUBSIDISE"
	_subsidise_button.disabled = not factory[&"can_subsidise"]
	_priority_button.visible = is_built
	_priority_button.text = tr(&"FACTORY_PRIORITY").format({ "priority": factory[&"priority"] })
	_priority_button.tooltip_text = tr(&"FACTORY_PRIORITY_TOOLTIP")
	_priority_button.disabled = not factory[&"can_set_priority"]
	_destroy_button.disabled = not factory[&"can_destroy"]
	_update_destroy_button()


func _update_status() -> void:
	var colour: Color = NOTE_COLOUR
	var text: String = ""
	match _factory[&"construction_state"]:
		ConstructionState.PREPARING:
			text = tr(&"FACTORY_GATHERING").format({ "percent": roundi(_factory[&"construction_progress"] * 100.0) })
		ConstructionState.EXPANDING:
			text = tr(&"FACTORY_BUILDING").format({ "date": _factory[&"construction_end_date"] })
		_:
			if _factory[&"is_closed"]:
				text = tr(&"FACTORY_IS_CLOSED")
				colour = BAD_COLOUR
			elif _factory[&"input_satisfaction"] < 0.5:
				text = tr(&"FACTORY_LACKS_INPUTS")
				colour = BAD_COLOUR
			elif _factory[&"activity"] < 0.99:
				text = tr(&"FACTORY_REDUCED").format({ "percent": roundi(_factory[&"activity"] * 100.0) })
				colour = BAD_COLOUR
	if _factory[&"paid_by_capitalists"]:
		text += "\n" + tr(&"CONSTRUCTION_PAID_BY_CAPITALISTS")
	_status_label.text = text
	_status_label.add_theme_color_override(&"font_color", colour)


func _update_production() -> void:
	_workers_label.text = tr(&"FACTORY_WORKERS").format({
		"count": GUINode.int_to_string_commas(_factory[&"employees"]),
		"max": GUINode.int_to_string_commas(_factory[&"max_employees"]),
	})

	var inputs: PackedStringArray
	for input: Dictionary in _factory[&"inputs"]:
		inputs.push_back("%s %.2f / %.2f" % [input[&"name"], input[&"stockpile"], input[&"needed"]])
	_goods_label.text = tr(&"FACTORY_GOODS").format({
		"output": "%.2f" % _factory[&"output"],
		"good": _factory[&"good"],
		"inputs": ", ".join(inputs) if inputs else "-",
	})

	var profit: float = _factory[&"average_profit"]
	_money_label.text = tr(&"FACTORY_PROFIT").format({
		"profit": "%+.2f" % profit,
		"budget": "%.2f" % _factory[&"budget"],
	})
	_money_label.add_theme_color_override(&"font_color", BAD_COLOUR if profit < 0.0 else GOOD_COLOUR)
	_money_label.tooltip_text = tr(&"FACTORY_MONEY_TOOLTIP").format({
		"revenue": "%.2f" % _factory[&"revenue"],
		"inputs": "%.2f" % _factory[&"input_costs"],
		"wages": "%.2f" % _factory[&"wages"],
		"subsidies": "%.2f" % _factory[&"subsidies"],
	})


## [param costs] can be a factory or something that could be built
static func describe_costs(costs: Dictionary) -> String:
	var goods: PackedStringArray
	for good: Dictionary in costs[&"goods_cost"]:
		goods.push_back("%s: %.1f" % [good[&"name"], good[&"quantity"]])
	var lines: PackedStringArray = [
		TranslationServer.translate(&"FACTORY_COST_GOODS"), "\n".join(goods),
	]
	if &"money_cost" in costs:
		lines.push_back("%s %.1f" % [TranslationServer.translate(&"FACTORY_COST_MONEY"), costs[&"money_cost"]])
	lines.push_back("%s %.1f" % [TranslationServer.translate(&"CONSTRUCTION_ESTIMATED_COST"), costs[&"total_cost"]])
	lines.push_back("%s %d" % [TranslationServer.translate(&"CONSTRUCTION_BUILD_TIME"), costs[&"build_days"]])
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
	button.pressed.connect(action)
	parent.add_child(button)
	return button
