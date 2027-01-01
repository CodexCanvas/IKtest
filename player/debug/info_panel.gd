class_name DebugInfoPanel
extends DebugPanel
## The main panel: a "F2 - page - F4" header, a status line and the page body.

@onready var _header: Control = %Header
@onready var _prev_key: Label = %PrevKey
@onready var _page_name: Label = %PageName
@onready var _next_key: Label = %NextKey
@onready var _status: RichTextLabel = %Status
@onready var _body: RichTextLabel = %Body


## Writes the key names into the header, so they follow the overlay's settings.
func set_keys(previous: Key, next: Key) -> void:
	_prev_key.text = "%s  -" % OS.get_keycode_string(previous)
	_next_key.text = "-  %s" % OS.get_keycode_string(next)


func set_interactive(on: bool) -> void:
	super(on)
	# Tooltips only appear on labels that receive the mouse.
	var filter := Control.MOUSE_FILTER_STOP if on else Control.MOUSE_FILTER_IGNORE
	_status.mouse_filter = filter
	_body.mouse_filter = filter


## Shows a page, using the biggest text that fits the panel.
func show_page(title: String, status: Array, rows: Array) -> void:
	_page_name.text = title

	var padding := get_theme_stylebox("panel").get_minimum_size()
	var room := designed_size() - padding - Vector2(16, 16)
	room.y -= _header.get_combined_minimum_size().y

	var lines := DebugText.plain(status)
	lines.append_array(DebugText.plain(rows))
	var font := _body.get_theme_font("normal_font")
	var font_size := fit_font_size(font, lines, room)

	# Share the leftover height between the lines, up to one line each.
	var line_height := font.get_height(font_size)
	var spare := room.y - lines.size() * line_height
	var spacing := int(clampf(spare / maxi(lines.size() - 1, 1), 0.0, line_height))

	for label: RichTextLabel in [_status, _body]:
		label.add_theme_font_size_override("normal_font_size", font_size)
		label.add_theme_constant_override("line_separation", spacing)

	# Only rewrite changed text: rewriting it closes an open tooltip.
	_set_if_changed(_status, DebugText.bbcode(status))
	_set_if_changed(_body, DebugText.bbcode(rows))


func _set_if_changed(label: RichTextLabel, text: String) -> void:
	if label.text != text:
		label.text = text
