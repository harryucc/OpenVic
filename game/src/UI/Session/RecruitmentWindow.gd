class_name RecruitmentWindow
extends InfoWindow

## Raises regiments or builds ships: pick a type, then where. Opened by the buttons of the military screen.

const GROUP: StringName = &"recruitment_window"

const WINDOW_SIZE := Vector2(600, 540)

var _is_navy: bool = false
# The type which is picked
var _type: String = ""

# What is listed right now, to only make buttons again if they changed. Clicks get lost otherwise
var _type_ids: Array[String]
var _provinces: Array[Dictionary]
var _recruitment_ids: Array[int]

var _type_list: VBoxContainer
var _type_note: Label
var _province_list: VBoxContainer
var _recruitment_title: Label
var _recruitment_list: VBoxContainer
var _tab_buttons: Array[Button]


func _init() -> void:
	super(WINDOW_SIZE)
	add_to_group(GROUP)

	var tabs := HBoxContainer.new()
	_column.add_child(tabs)
	for is_navy: bool in [false, true]:
		var key: StringName = &"RECRUIT_NAVY_TAB" if is_navy else &"RECRUIT_ARMY_TAB"
		_tab_buttons.push_back(_add_button(tabs, String(key), open.bind(is_navy)))
		style_open_tab(_tab_buttons.back())
		_tab_buttons.back().auto_translate_mode = Node.AUTO_TRANSLATE_MODE_INHERIT

	_type_list = _add_list()
	_type_note = _add_label(_column, "", NOTE_COLOUR, TEXT_SIZE)
	_province_list = _add_list()
	_recruitment_title = _add_label(_column, "", TEXT_COLOUR, HEADING_SIZE)
	_recruitment_list = _add_list()


## is_navy: whether to show ships instead of regiments
func open(is_navy: bool) -> void:
	_is_navy = is_navy
	_type = ""
	_type_ids.clear()
	_clear(_type_list)
	_tab_buttons[0].disabled = not is_navy
	_tab_buttons[1].disabled = is_navy
	_title_label.text = tr(&"RECRUIT_NAVY_TITLE" if is_navy else &"RECRUIT_ARMY_TITLE")
	show()
	_update()


func _update() -> void:
	if not visible:
		return
	_update_types()
	_update_provinces()
	_update_recruitments()


func _update_types() -> void:
	var types: Array[Dictionary] = RecruitmentSingleton.get_unit_types(_is_navy)
	var ids: Array[String]
	for type: Dictionary in types:
		ids.push_back(type[&"type"])
	if _type not in ids:
		_type = ids[0] if ids else ""

	if ids != _type_ids or _type_list.get_child_count() != ids.size():
		_type_ids = ids
		_clear(_type_list)
		var group := ButtonGroup.new()
		for id: String in ids:
			var row := CheckBox.new()
			row.button_group = group
			_style_button(row)
			row.clip_text = true
			row.set_pressed_no_signal(id == _type)
			row.pressed.connect(_pick_type.bind(id))
			_type_list.add_child(row)

	_type_note.text = tr(&"RECRUIT_NO_TYPES") if types.is_empty() else ""
	for index: int in types.size():
		var type: Dictionary = types[index]
		var row: Button = _type_list.get_child(index)
		row.text = tr(&"RECRUIT_SHIP_TYPE" if _is_navy else &"RECRUIT_REGIMENT_TYPE").format({
			"name": type[&"name"], "amount": type[&"amount"], "days": type[&"days"],
		})
		if type[&"type"] == _type:
			_type_note.text = tr(&"RECRUIT_COST").format({
				"goods": type[&"goods"], "price": "%.1f" % type[&"price"],
			})
			if type[&"amount"] == 0:
				_type_note.text += "\n" + tr(&"RECRUIT_NO_PORTS" if _is_navy else &"RECRUIT_NO_SOLDIERS")


func _update_provinces() -> void:
	var provinces: Array[Dictionary]
	if _type:
		provinces = RecruitmentSingleton.get_provinces(_is_navy, _type)
	provinces.sort_custom(func(left: Dictionary, right: Dictionary) -> bool:
		if left[&"state"] != right[&"state"]:
			return left[&"state"] < right[&"state"]
		return left[&"name"] < right[&"name"]
	)
	if provinces == _provinces:
		return
	_provinces = provinces

	_clear(_province_list)
	for province: Dictionary in provinces:
		var row := HBoxContainer.new()
		_province_list.add_child(row)
		var place: String = province[&"name"]
		if province[&"state"] and province[&"state"] != place:
			place += ", " + province[&"state"]
		_add_label(row, place, TEXT_COLOUR, TEXT_SIZE).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_add_button(row, tr(&"RECRUIT_BUILD" if _is_navy else &"RECRUIT_ONE"), _recruit.bind(province, 1))
		if province[&"amount"] > 1:
			_add_button(
				row, tr(&"RECRUIT_ALL").format({ "amount": province[&"amount"] }),
				_recruit.bind(province, province[&"amount"])
			)


func _update_recruitments() -> void:
	var recruitments: Array[Dictionary] = RecruitmentSingleton.get_recruitments(_is_navy)
	var ids: Array[int]
	for recruitment: Dictionary in recruitments:
		ids.push_back(recruitment[&"id"])

	_recruitment_title.text = tr(&"RECRUIT_IN_PROGRESS").format({ "amount": ids.size() })
	_recruitment_title.visible = not ids.is_empty()
	if ids != _recruitment_ids:
		_recruitment_ids = ids
		_clear(_recruitment_list)
		for id: int in ids:
			var row := HBoxContainer.new()
			_recruitment_list.add_child(row)
			_add_label(row, "", TEXT_COLOUR, TEXT_SIZE).size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_add_button(row, tr(&"RECRUIT_CANCEL"), RecruitmentSingleton.cancel.bind(id))

	for index: int in recruitments.size():
		var recruitment: Dictionary = recruitments[index]
		var label: Label = _recruitment_list.get_child(index).get_child(0)
		label.text = tr(&"RECRUIT_TRAINING" if recruitment[&"end_date"] else &"RECRUIT_GATHERING").format({
			"name": recruitment[&"name"], "location": recruitment[&"location"],
			"progress": "%d%%" % int(recruitment[&"progress"] * 100), "date": recruitment[&"end_date"],
		})


func _pick_type(type: String) -> void:
	_type = type
	_update()


func _recruit(province: Dictionary, amount: int) -> void:
	RecruitmentSingleton.recruit(_is_navy, _type, province[&"province"], amount)


func _add_list() -> VBoxContainer:
	var list := VBoxContainer.new()
	list.add_theme_constant_override(&"separation", 2)
	_column.add_child(list)
	return list
