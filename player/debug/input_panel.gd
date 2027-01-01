class_name DebugInputPanel
extends DebugPanel
## Lists every action of the InputMap in two columns: the action's name on the
## left and its keys on the right. A key turns green while its action is held.

## Number of name/key columns.
## Example: 2 shows eight actions in four rows.
@export_range(1, 4) var columns: int = 2

## Space between the cells, in pixels.
## Example: 12 keeps a key clearly apart from the next column's name.
@export_range(0, 60) var column_gap: int = 12

## Color of a key that isn't pressed.
## Example: white, so the green pressed keys stand out.
@export var idle_key_color: Color = Color.WHITE

## How much bigger the keys are than the action names.
## Example: 1.3 draws a key at 26 px next to a 20 px name.
@export_range(1.0, 2.0) var key_scale: float = 1.3

## Actions shown together on a single line, in this order.
## Example: forward, left, backward, right reads as [W][A][S][D].
@export var grouped_actions: Array[StringName] = [
	&"move_forward", &"move_left", &"move_backward", &"move_right"]

## Name written next to the grouped keys.
## Example: "move_".
@export var group_label: String = "move_"

# Shorter names for the keys and buttons that would take too much room.
const SHORT_KEYS := {"Escape": "Esc", "Control": "Ctrl", "CapsLock": "Caps"}
const SHORT_MOUSE := {
	MOUSE_BUTTON_LEFT: "LMB",
	MOUSE_BUTTON_RIGHT: "RMB",
	MOUSE_BUTTON_MIDDLE: "MMB",
	MOUSE_BUTTON_WHEEL_UP: "MW Up",
	MOUSE_BUTTON_WHEEL_DOWN: "MW Down",
}

@onready var _list: RichTextLabel = %InputList


func _ready() -> void:
	# Fill the panel, so the title starts at the top instead of being centered.
	_list.size_flags_vertical = Control.SIZE_FILL


func set_interactive(on: bool) -> void:
	super(on)
	_list.mouse_filter = Control.MOUSE_FILTER_STOP if on else Control.MOUSE_FILTER_IGNORE


## Rebuilds the list. The overlay calls this a few times per second.
func refresh() -> void:
	var entries := _collect_entries()
	var row_count := ceili(entries.size() / float(columns))
	var font_size := _fit_font(entries, row_count)

	# The table is filled left to right, but the actions should read top to
	# bottom, so pick them column by column.
	var cells := ""
	for row in row_count:
		for column in columns:
			var index := column * row_count + row
			if index < entries.size():
				cells += _cells(entries[index], roundi(font_size * key_scale))
			else:
				cells += "[cell][/cell][cell][/cell]"   # keep the grid even

	var text := "[center][color=%s]Input map[/color][/center]\n[table=%d]%s[/table]" % [
			DebugText.TITLE_COLOR, columns * 2, cells]
	if _list.text != text:
		_list.text = text


# What to show: {"name": String, "keys": Array of [text, pressed]}. The grouped
# actions come first as one entry, then every other action on its own.
func _collect_entries() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	var group: Array = []
	for action in grouped_actions:
		if InputMap.has_action(action):
			group.append_array(_keys_of(action))
	if not group.is_empty():
		entries.append({"name": group_label, "keys": group})

	for action in InputMap.get_actions():
		# Skip Godot's own menu actions and the ones already grouped.
		if action.begins_with("ui_") or grouped_actions.has(action):
			continue
		entries.append({"name": String(action), "keys": _keys_of(action)})
	return entries


# The two table cells of one entry: name on the left, keys on the right.
# Each key is colored on its own, so a grouped line shows which one is held.
func _cells(entry: Dictionary, key_size: int) -> String:
	var keys := ""
	for key: Array in entry.keys:
		var color := DebugText.TRUE_COLOR if key[1] else "#" + idle_key_color.to_html()
		keys += "[color=%s]%s[/color]" % [color, String(key[0]).replace("[", "[lb]")]
	return "[cell expand=1][color=%s]%s[/color][/cell][cell][right][font_size=%d][b]%s[/b][/font_size][/right][/cell]" % [
			DebugText.KEY_COLOR, entry.name, key_size, keys]


# All the key names of an entry in one string, used to measure its width.
func _joined_keys(entry: Dictionary) -> String:
	var text := ""
	for key: Array in entry.keys:
		text += key[0]
	return text


# Finds the biggest name size at which the table fits, applies it, spreads the
# rows over the leftover height and returns the size.
func _fit_font(entries: Array[Dictionary], row_count: int) -> int:
	var font := _list.get_theme_font("normal_font")
	var bold := _list.get_theme_font("bold_font")
	var padding := get_theme_stylebox("panel").get_minimum_size()
	var room := designed_size() - padding - Vector2(16, 16)

	var font_size := max_font_size
	while font_size > min_font_size:
		if _table_width(entries, row_count, font, bold, font_size) <= room.x \
				and _table_height(row_count, font, bold, font_size) <= room.y:
			break
		font_size -= 1

	# Leftover height goes between the rows, up to one line each.
	var spare := room.y - _table_height(row_count, font, bold, font_size)
	var spacing := clampf(spare / maxi(row_count, 1), 0.0, font.get_height(font_size))

	_list.add_theme_font_size_override("normal_font_size", font_size)
	_list.add_theme_font_size_override("bold_font_size", roundi(font_size * key_scale))
	_list.add_theme_constant_override("table_h_separation", column_gap)
	_list.add_theme_constant_override("table_v_separation", int(spacing))
	return font_size


# Each column is as wide as its own longest name plus its own longest key.
func _table_width(entries: Array[Dictionary], row_count: int, font: Font, bold: Font, font_size: int) -> float:
	var width := float(column_gap * (columns * 2 - 1))
	var key_size := roundi(font_size * key_scale)
	for column in columns:
		var names := 0.0
		var keys := 0.0
		for index in range(column * row_count, mini((column + 1) * row_count, entries.size())):
			names = maxf(names, font.get_string_size(entries[index].name, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x)
			keys = maxf(keys, bold.get_string_size(_joined_keys(entries[index]), HORIZONTAL_ALIGNMENT_LEFT, -1, key_size).x)
		width += names + keys
	return width


# The title line plus one line per row, each as tall as a (bigger) key.
func _table_height(row_count: int, font: Font, bold: Font, font_size: int) -> float:
	return font.get_height(font_size) + row_count * bold.get_height(roundi(font_size * key_scale))


# The keys of an action as [text in square brackets, is the action held].
func _keys_of(action: StringName) -> Array:
	var keys: Array = []
	var pressed := Input.is_action_pressed(action)
	for event in InputMap.action_get_events(action):
		keys.append(["[%s]" % _event_name(event), pressed])
	return keys


# A short name for one binding, such as "W" or "LMB".
func _event_name(event: InputEvent) -> String:
	var mouse := event as InputEventMouseButton
	if mouse:
		return SHORT_MOUSE.get(mouse.button_index, "MB%d" % mouse.button_index)
	var pad := event as InputEventJoypadButton
	if pad:
		return "Pad %d" % pad.button_index
	var key := event as InputEventKey
	if key:
		var code := key.keycode
		if key.physical_keycode != KEY_NONE:
			# Physical keys are positions; show the letter on the user's layout.
			code = DisplayServer.keyboard_get_keycode_from_physical(key.physical_keycode)
		var text := OS.get_keycode_string(code)
		return SHORT_KEYS.get(text, text)
	return event.as_text()
