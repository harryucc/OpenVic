class_name StatePicker
extends OrnatePanel

## Lets the player pick the target of a demand on the map. The states which can be demanded are highlighted, and clicks on
## the map go here until the player confirms or cancels.

## The diplomacy screen finds it through this group
const GROUP: StringName = &"state_picker"

const WIDTH: float = 460.0

## True while clicks on the map should call pick_province instead of selecting something
static var is_picking: bool = false

@export var _map_view: MapView

var _hint_label: Label
var _picked_label: Label
var _confirm_button: Button

# See WarSingleton.get_war_options, or DiplomacySingleton.get_tradable_states for deals
var _demands: Array[Dictionary]
var _picked: Dictionary
var _describe: Callable
var _on_done: Callable


func _init() -> void:
	super(Style.PARCHMENT, 12)
	add_to_group(GROUP)
	hide()
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size.x = WIDTH
	apply_theme(self)

	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 6)
	add_child(column)
	_hint_label = _add_label(column, FAINT_INK, 15)
	_picked_label = _add_label(column, INK, 17)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override(&"separation", 12)
	column.add_child(row)
	_confirm_button = _add_button(row, "WAR_PICK_CONFIRM", func() -> void: _finish(_picked))
	_add_button(row, "WAR_PICK_CANCEL", func() -> void: _finish({}))


func _exit_tree() -> void:
	is_picking = false


## describe turns a demand into text. on_done gets the picked demand, or an empty dictionary if the player cancels.
func start(demands: Array[Dictionary], hint: String, describe: Callable, on_done: Callable) -> void:
	_demands = demands
	_describe = describe
	_on_done = on_done
	_picked = {}
	is_picking = true
	_hint_label.text = hint

	PlayerSingleton.unset_selected_province()
	# These cover the map
	Events.NationManagementScreens.open_nation_management_screen(NationManagement.Screen.NONE)
	_use_coloured_map()
	if demands.size() > 0 and &"position" in demands[0]:
		_map_view.look_at_map_position(demands[0][&"position"])
	show()
	_update_picked()


## Ends picking without calling on_done.
func stop() -> void:
	if not is_picking:
		return
	is_picking = false
	hide()
	GameSingleton.set_highlighted_provinces(PackedInt32Array(), PackedInt32Array())


func pick_province(province_number: int) -> void:
	for demand: Dictionary in _demands:
		if demand[&"provinces"].has(province_number):
			_picked = demand
			_update_picked()
			return


func _finish(picked: Dictionary) -> void:
	stop()
	_on_done.call(picked)


func _update_picked() -> void:
	_confirm_button.disabled = _picked.is_empty()
	_picked_label.text = tr(&"WAR_PICK_NOTHING") if _picked.is_empty() else str(_describe.call(_picked))

	var candidates: PackedInt32Array
	for demand: Dictionary in _demands:
		candidates.append_array(demand[&"provinces"])
	var no_provinces := PackedInt32Array()
	GameSingleton.set_highlighted_provinces(candidates, _picked.get(&"provinces", no_provinces))


# The terrain hides the colours of provinces
func _use_coloured_map() -> void:
	if GameSingleton.is_parchment_mapmode_allowed():
		return
	for index: int in GameSingleton.get_mapmode_count():
		if GameSingleton.get_mapmode_identifier(index) == "mapmode_political":
			GameSingleton.set_mapmode(index)
			return


func _add_label(parent: Control, colour: Color, font_size: int) -> Label:
	var label := Label.new()
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_color_override(&"font_color", colour)
	label.add_theme_font_size_override(&"font_size", font_size)
	parent.add_child(label)
	return label


func _add_button(parent: Control, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override(&"font_size", 15)
	style_button(button)
	button.pressed.connect(action)
	parent.add_child(button)
	return button
