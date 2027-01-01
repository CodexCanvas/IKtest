class_name DebugText
extends RefCounted
## Turns debug data into text. A page describes WHAT to show as rows of items;
## this class decides how it looks. Only static functions, so it's never
## instanced.

const TITLE_COLOR := "#ffd166"  # Gold: panel titles.
const KEY_COLOR := "#8ecae6"    # Light blue: names and section headings.
const TRUE_COLOR := "#80ed99"   # Green.
const FALSE_COLOR := "#ff8a80"  # Soft red.


## A "label: value" pair. The hint is the tooltip shown while paused.
static func item(label: String, value: Variant, hint: String = "") -> Dictionary:
	return {"label": label, "value": str(value), "hint": hint}


## Text without a label, drawn entirely in the given color.
static func heading(text: String, hint: String = "", color: String = KEY_COLOR) -> Dictionary:
	return {"label": "", "value": text, "hint": hint, "color": color}


## The rows without any color tags, used to measure how wide they are.
static func plain(rows: Array) -> PackedStringArray:
	var lines: PackedStringArray = []
	for row: Array in rows:
		var parts: PackedStringArray = []
		for cell: Dictionary in row:
			var label: String = cell.label
			parts.append(cell.value if label.is_empty() else "%s: %s" % [label, cell.value])
		lines.append(" | ".join(parts))
	return lines


## The rows as centered BBCode. An empty row becomes a blank line.
static func bbcode(rows: Array) -> String:
	var lines: PackedStringArray = []
	for row: Array in rows:
		var parts: PackedStringArray = []
		for cell: Dictionary in row:
			parts.append(_cell(cell))
		lines.append(" | ".join(parts))
	return "[center]%s[/center]" % "\n".join(lines)


# One item as BBCode, wrapped in a [hint] tag when it has a description.
static func _cell(cell: Dictionary) -> String:
	var value := _escape(cell.value)
	var color: String = cell.get("color", "")
	if color.is_empty():
		if cell.value in ["true", "T"]:
			color = TRUE_COLOR
		elif cell.value in ["false", "F"]:
			color = FALSE_COLOR
	if not color.is_empty():
		value = "[color=%s]%s[/color]" % [color, value]

	var text := value
	if not String(cell.label).is_empty():
		text = "[color=%s]%s:[/color] %s" % [KEY_COLOR, _escape(cell.label), value]

	var hint := _safe_hint(cell.hint)
	return text if hint.is_empty() else "[hint=%s]%s[/hint]" % [hint, text]


# Makes a description safe to put inside a [hint=...] tag. A "]" would close the
# tag early, and a lone quote or apostrophe makes Godot read everything after it
# as one quoted string, so the tags show up as plain text. Typographic quotes
# look the same and have no special meaning.
static func _safe_hint(hint: String) -> String:
	return hint.replace("[", "(").replace("]", ")").replace("'", "’").replace("\"", "”")


# "[lb]" shows a literal "[", so names with brackets aren't read as tags.
static func _escape(text: String) -> String:
	return text.replace("[", "[lb]")
