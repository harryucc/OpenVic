class_name RecruitmentPanel
extends VBoxContainer

## Raises regiments or builds ships: a tab for each type, below it the continents and regions where it can be raised.
## The regions open to show their provinces.

const QUEUE_WIDTH: float = 228.0

var _is_navy: bool
var _is_disarmed: bool = false
# The type which is picked
var _type: String = ""

# What is listed right now, to only make controls again if they changed. Clicks get lost otherwise
var _type_ids: Array[String]
var _listed_places: Array
var _recruitment_ids: Array[int]
# Region and continent names which are open: true
var _open_regions: Dictionary

var _popup: OrnatePopup
var _type_tabs: HFlowContainer
var _cost_label: Label
var _stats_label: Label
var _note_label: Label
var _region_list: VBoxContainer
# Region or province key - { label: Label, one: Button, all: Button }
var _place_rows: Dictionary
# Key - { type of place: provinces: Array[Dictionary] }
var _provinces_by_key: Dictionary
var _queue_title: Label
var _queue_list: VBoxContainer


func _init(is_navy: bool, details_popup: OrnatePopup) -> void:
	_is_navy = is_navy
	_popup = details_popup
	add_theme_constant_override(&"separation", 5)
	size_flags_vertical = Control.SIZE_EXPAND_FILL

	_type_tabs = HFlowContainer.new()
	_type_tabs.add_theme_constant_override(&"h_separation", 3)
	_type_tabs.add_theme_constant_override(&"v_separation", 3)
	add_child(_type_tabs)
	_cost_label = MilitaryParts.create_label()
	add_child(_cost_label)
	_stats_label = MilitaryParts.create_label("", OrnatePanel.FAINT_INK)
	add_child(_stats_label)
	add_child(MilitaryParts.create_line())

	var columns := HBoxContainer.new()
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override(&"separation", 10)
	add_child(columns)
	var places := VBoxContainer.new()
	places.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(places)
	_note_label = MilitaryParts.create_label("", InfoWindow.BAD_COLOUR)
	places.add_child(_note_label)
	_region_list = MilitaryParts.add_scrolling_list(places)

	var queue := VBoxContainer.new()
	queue.custom_minimum_size.x = QUEUE_WIDTH
	columns.add_child(queue)
	_queue_title = MilitaryParts.create_bold_label("", MilitaryParts.HEADING_SIZE)
	queue.add_child(_queue_title)
	_queue_list = MilitaryParts.add_scrolling_list(queue, 5)


func update(is_disarmed: bool) -> void:
	_is_disarmed = is_disarmed
	_update()


func _update() -> void:
	_update_types()
	_update_places()
	_update_queue()


func _update_types() -> void:
	var types: Array[Dictionary] = RecruitmentSingleton.get_unit_types(_is_navy)
	var ids: Array[String]
	for type: Dictionary in types:
		ids.push_back(type[&"type"])
	if _type not in ids:
		_type = ids[0] if ids else ""

	if ids != _type_ids:
		_type_ids = ids
		MilitaryParts.clear(_type_tabs)
		for type: Dictionary in types:
			var tab: Button = MilitaryParts.create_tab(_pick_type.bind(type[&"type"]))
			tab.custom_minimum_size.y = 32
			tab.size_flags_horizontal = Control.SIZE_FILL
			tab.clip_text = false
			tab.add_theme_constant_override(&"icon_max_width", 22)
			tab.add_theme_constant_override(&"h_separation", 5)
			tab.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			# Ink on burgundy would hardly be seen
			tab.add_theme_stylebox_override(&"normal", _make_tab_box(OrnatePanel.PARCHMENT_COLOUR.darkened(0.12), 1))
			tab.add_theme_stylebox_override(&"hover", _make_tab_box(OrnatePanel.PARCHMENT_COLOUR.lightened(0.2), 1))
			tab.add_theme_stylebox_override(&"disabled", _make_tab_box(OrnatePanel.PARCHMENT_COLOUR.lightened(0.45), 2))
			for colour_name: StringName in [
				&"font_color", &"font_hover_color", &"font_pressed_color", &"font_disabled_color",
			]:
				tab.add_theme_color_override(colour_name, OrnatePanel.INK)
			tab.add_theme_color_override(&"icon_disabled_color", Color.WHITE)
			tab.icon = MilitaryParts.get_unit_icon(type[&"type"], type[&"category"])
			_type_tabs.add_child(tab)
			_popup.watch(tab)

	_cost_label.text = ""
	_stats_label.text = ""
	_note_label.text = ""
	if _is_disarmed:
		_note_label.text = tr(&"MILSCREEN_DISARMED")
	elif types.is_empty():
		_note_label.text = tr(&"RECRUIT_NO_TYPES")
	for index: int in types.size():
		var type: Dictionary = types[index]
		var tab: Button = _type_tabs.get_child(index)
		tab.text = "%s (%d)" % [type[&"name"], type[&"amount"]]
		tab.disabled = type[&"type"] == _type
		var stats: PackedStringArray
		for stat: Dictionary in type[&"stats"]:
			stats.push_back("%s %s" % [tr("MILSCREEN_STAT_" + stat[&"key"]), _format_stat(stat)])
		var amount_text: String = tr(&"RECRUIT_SHIP_TYPE" if _is_navy else &"RECRUIT_REGIMENT_TYPE").format({
			"name": type[&"name"], "amount": type[&"amount"], "days": type[&"days"],
		})
		var cost_text: String = tr(&"RECRUIT_COST").format({
			"goods": type[&"goods"], "price": "%.1f" % type[&"price"],
		})
		_popup.set_text(tab, type[&"name"], OrnatePanel.escape(
			"\n".join(stats) + "\n\n" + tr(&"MILSCREEN_DAYS").format({ "days": type[&"days"] }) + "\n" + cost_text
		))
		if type[&"type"] == _type:
			_cost_label.text = tr(&"MILSCREEN_DAYS").format({ "days": type[&"days"] }) + " " + cost_text
			_cost_label.tooltip_text = amount_text
			_stats_label.text = ", ".join(stats)
			if type[&"amount"] == 0 and not _note_label.text:
				_note_label.text = tr(&"RECRUIT_NO_PORTS" if _is_navy else &"RECRUIT_NO_SOLDIERS")
	_note_label.visible = not _note_label.text.is_empty()


static func _make_tab_box(colour: Color, border: int) -> StyleBoxFlat:
	var box: StyleBoxFlat = OrnatePanel.make_box(
		colour, OrnatePanel.GOLD_DARK if border == 1 else OrnatePanel.BUTTON_COLOUR, 3, border
	)
	box.content_margin_left = 6
	return box


static func _format_stat(stat: Dictionary) -> String:
	var value: float = stat[&"value"]
	if stat[&"key"] in ["DISCIPLINE", "EVASION", "SUPPLIES"]:
		return "%d%%" % roundi(value * 100)
	# Whole numbers without ".00"
	return str(roundi(value)) if is_equal_approx(value, roundf(value)) else String.num(value, 2)


func _update_places() -> void:
	var provinces: Array[Dictionary]
	if _type and not _is_disarmed:
		provinces = RecruitmentSingleton.get_provinces(_is_navy, _type)
	for province: Dictionary in provinces:
		if not province[&"state"]:
			province[&"state"] = province[&"name"]
	provinces.sort_custom(func(left: Dictionary, right: Dictionary) -> bool:
		for key: StringName in [&"continent", &"state", &"name"]:
			if left[key] != right[key]:
				return left[key] < right[key]
		return left[&"province"] < right[&"province"]
	)

	# Everything that decides which rows there are, the amounts are only filled in
	var places: Array
	_provinces_by_key.clear()
	for province: Dictionary in provinces:
		var continent: String = province[&"continent"]
		var region: String = _get_region_key(province)
		var number: int = province[&"province"]
		places.push_back([continent, region, number])
		for key: Variant in [continent, region, number]:
			if not _provinces_by_key.has(key):
				_provinces_by_key[key] = []
			_provinces_by_key[key].push_back(province)
	if places != _listed_places:
		_listed_places = places
		_create_place_rows(provinces)
	for key: Variant in _place_rows:
		_update_place_row(key)


# Different from the name of the continent, for those with only one region
static func _get_region_key(province: Dictionary) -> String:
	return "%s/%s" % [province[&"continent"], province[&"state"]]


func _create_place_rows(provinces: Array[Dictionary]) -> void:
	_popup.close()
	MilitaryParts.clear(_region_list)
	_place_rows.clear()
	var province_box: VBoxContainer
	var last_continent: Variant = null
	var last_region: String = ""
	for province: Dictionary in provinces:
		if province[&"continent"] != last_continent:
			last_continent = province[&"continent"]
			last_region = ""
			var title: Label = MilitaryParts.create_bold_label(province[&"continent"], MilitaryParts.HEADING_SIZE)
			if _region_list.get_child_count() > 0:
				_region_list.add_child(MilitaryParts.create_line())
			_region_list.add_child(title)
		var region: String = _get_region_key(province)
		if region != last_region:
			last_region = region
			province_box = VBoxContainer.new()
			province_box.add_theme_constant_override(&"separation", 2)
			province_box.visible = _open_regions.has(region)
			_region_list.add_child(_create_place_row(region, province[&"state"], province_box))
			_region_list.add_child(province_box)
		province_box.add_child(_create_place_row(province[&"province"], province[&"name"]))


# Rows of regions have a box with their provinces, which they open and close
func _create_place_row(key: Variant, place_name: String, province_box: VBoxContainer = null) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 4)
	var name_control: Control
	if province_box:
		var button := Button.new()
		button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		button.focus_mode = Control.FOCUS_NONE
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.clip_text = true
		button.add_theme_font_size_override(&"font_size", 15)
		for box_name: StringName in [&"normal", &"pressed"]:
			button.add_theme_stylebox_override(box_name, OrnatePanel.make_box(Color.TRANSPARENT, Color.TRANSPARENT, 2, 0))
		button.add_theme_stylebox_override(
			&"hover", OrnatePanel.make_box(Color(OrnatePanel.GOLD_DARK, 0.18), Color.TRANSPARENT, 2, 0)
		)
		for colour_name: StringName in [&"font_color", &"font_hover_color", &"font_pressed_color"]:
			button.add_theme_color_override(colour_name, OrnatePanel.INK)
		button.text = _get_region_title(place_name, province_box.visible)
		button.pressed.connect(func() -> void:
			province_box.visible = not province_box.visible
			if province_box.visible:
				_open_regions[key] = true
			else:
				_open_regions.erase(key)
			button.text = _get_region_title(place_name, province_box.visible)
		)
		name_control = button
	else:
		var space := Control.new()
		space.custom_minimum_size.x = 22
		row.add_child(space)
		name_control = MilitaryParts.create_label(place_name)
		name_control.mouse_filter = Control.MOUSE_FILTER_STOP
	name_control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name_control)
	_popup.watch(name_control)

	var one_button: Button = MilitaryParts.create_button(
		tr(&"RECRUIT_BUILD" if _is_navy else &"RECRUIT_ONE"), _recruit.bind(key, false), MilitaryParts.SMALL_TEXT_SIZE
	)
	row.add_child(one_button)
	var all_button: Button = MilitaryParts.create_button("", _recruit.bind(key, true), MilitaryParts.SMALL_TEXT_SIZE)
	all_button.custom_minimum_size.x = 62
	row.add_child(all_button)
	_place_rows[key] = { &"name": name_control, &"place": place_name, &"all": all_button }
	return row


static func _get_region_title(place_name: String, is_open: bool) -> String:
	return ("▼ " if is_open else "▶ ") + place_name


func _update_place_row(key: Variant) -> void:
	var row: Dictionary = _place_rows[key]
	var amount: int = 0
	var details: PackedStringArray
	for province: Dictionary in _provinces_by_key[key]:
		amount += province[&"amount"]
		if key is int:
			for soldiers: Dictionary in province.get(&"soldiers", []):
				details.push_back(tr(&"MILSCREEN_SOLDIERS").format({
					"culture": soldiers[&"culture"], "size": GUINode.int_to_string_commas(soldiers[&"size"]),
					"brigades": soldiers[&"brigades"], "max": soldiers[&"max_brigades"],
				}))
		else:
			details.push_back("%s: %d" % [province[&"name"], province[&"amount"]])
	var all_button: Button = row[&"all"]
	all_button.text = tr(&"MILSCREEN_ALL").format({ "amount": amount })
	# Keeps its place, so that the other buttons stay in line
	all_button.modulate.a = 1.0 if amount > 1 else 0.0
	all_button.disabled = amount <= 1
	_popup.set_text(row[&"name"], row[&"place"], OrnatePanel.escape("\n".join(details)))


func _update_queue() -> void:
	var recruitments: Array[Dictionary] = RecruitmentSingleton.get_recruitments(_is_navy)
	var ids: Array[int]
	for recruitment: Dictionary in recruitments:
		ids.push_back(recruitment[&"id"])

	_queue_title.text = tr(&"RECRUIT_IN_PROGRESS").format({ "amount": ids.size() })
	if ids != _recruitment_ids:
		_recruitment_ids = ids
		MilitaryParts.clear(_queue_list)
		for id: int in ids:
			var row := HBoxContainer.new()
			_queue_list.add_child(row)
			var texts := VBoxContainer.new()
			texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			texts.add_theme_constant_override(&"separation", -1)
			row.add_child(texts)
			texts.add_child(MilitaryParts.create_label())
			texts.add_child(MilitaryParts.create_label("", OrnatePanel.FAINT_INK, MilitaryParts.SMALL_TEXT_SIZE))
			texts.add_child(MilitaryParts.create_bar(Color("4d8a3a"), Vector2(0, 7)))
			row.add_child(MilitaryParts.create_button(
				tr(&"RECRUIT_CANCEL"), RecruitmentSingleton.cancel.bind(id), MilitaryParts.SMALL_TEXT_SIZE
			))

	for index: int in recruitments.size():
		var recruitment: Dictionary = recruitments[index]
		var texts: Control = _queue_list.get_child(index).get_child(0)
		(texts.get_child(0) as Label).text = "%s, %s" % [recruitment[&"name"], recruitment[&"location"]]
		(texts.get_child(1) as Label).text = tr(
			&"MILSCREEN_READY_ON" if recruitment[&"end_date"] else &"MILSCREEN_BUYING_GOODS"
		).format({ "date": recruitment[&"end_date"] })
		(texts.get_child(2) as ProgressBar).value = recruitment[&"progress"]


func _pick_type(type: String) -> void:
	_type = type
	_update()


func _recruit(key: Variant, all: bool) -> void:
	var provinces: Array = _provinces_by_key.get(key, [])
	if all:
		for province: Dictionary in provinces:
			RecruitmentSingleton.recruit(_is_navy, _type, province[&"province"], province[&"amount"])
	elif not provinces.is_empty():
		# Where most soldiers are left
		var best: Dictionary = provinces[0]
		for province: Dictionary in provinces:
			if province[&"amount"] > best[&"amount"]:
				best = province
		RecruitmentSingleton.recruit(_is_navy, _type, best[&"province"], 1)
