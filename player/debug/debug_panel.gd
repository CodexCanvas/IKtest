class_name DebugPanel
extends PanelContainer
## Base class of every debug window. While the game is paused it can be moved
## by dragging it, and resized from its edges. It also fits text to its size.

## Allows resizing by dragging an edge or corner.
## Example: on for the info panel, off for the console.
@export var resizable: bool = true

## Smallest size the panel can be resized to, in pixels.
## Example: (180, 100) keeps a few short lines readable.
@export var min_panel_size: Vector2 = Vector2(180, 100)

## How close to an edge the mouse must be to resize instead of move, in pixels.
## Example: 12 makes edges easy to catch; 4 needs a precise aim.
@export_range(2.0, 40.0) var resize_margin: float = 12.0

## Lets the panel be dragged partly off screen.
## Example: on for a large, see-through console.
@export var allow_offscreen: bool = false

## Pixels that stay on screen when "Allow Offscreen" is on, so it can be
## grabbed back. Example: 40 leaves a thumb-sized strip.
@export_range(8.0, 200.0) var grab_visible: float = 40.0

## Biggest font size used when fitting text to the panel.
## Example: 32 for large text on a big panel.
@export_range(8, 64) var max_font_size: int = 32

## Smallest font size, so text stays readable.
## Example: 8 is tiny but legible at 1080p.
@export_range(4, 32) var min_font_size: int = 8

var _interactive := false            # true only while paused and shown
var _dragging := false
var _drag_offset: Vector2            # mouse to top-left corner when grabbed
var _edges := Vector2i.ZERO          # edges being resized; zero = moving
var _start_mouse: Vector2
var _start_rect: Rect2
var _start_offsets: Vector4          # left, top, right, bottom


## The overlay turns this on while paused. Subclasses extend it to let their
## labels receive the mouse (tooltips, scrolling).
func set_interactive(on: bool) -> void:
	_interactive = on
	if not on:
		_dragging = false


## The size set in the editor, from anchors and offsets. Unlike "size", long
## text can't stretch it.
func designed_size() -> Vector2:
	var screen := get_viewport().get_visible_rect().size
	return Vector2(
		screen.x * (anchor_right - anchor_left) + offset_right - offset_left,
		screen.y * (anchor_bottom - anchor_top) + offset_bottom - offset_top)


## The largest font size at which all the lines fit inside "room".
func fit_font_size(font: Font, lines: PackedStringArray, room: Vector2) -> int:
	var font_size := max_font_size
	while font_size > min_font_size:
		var width := 0.0
		for line in lines:
			width = maxf(width, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x)
		if width <= room.x and lines.size() * font.get_height(font_size) <= room.y:
			break
		font_size -= 1
	return font_size


# _input() runs before the UI, so nothing underneath can swallow a drag.
# The node lowest in the Scene dock gets the event first.
func _input(event: InputEvent) -> void:
	if not _interactive or not visible:
		return

	var click := event as InputEventMouseButton
	var motion := event as InputEventMouseMotion

	if click and click.button_index == MOUSE_BUTTON_LEFT:
		if click.pressed and get_global_rect().has_point(click.position):
			_start_drag(click.position)
			get_viewport().set_input_as_handled()
		elif not click.pressed and _dragging:
			_dragging = false
			get_viewport().set_input_as_handled()
	elif motion:
		if _dragging:
			if _edges == Vector2i.ZERO:
				_move(motion.position)
			else:
				_resize(motion.position)
			get_viewport().set_input_as_handled()
		else:
			_show_resize_cursor(motion.position)


func _start_drag(mouse: Vector2) -> void:
	_dragging = true
	_drag_offset = global_position - mouse
	_edges = _edges_at(mouse)
	_start_mouse = mouse
	_start_rect = get_global_rect()
	_start_offsets = Vector4(offset_left, offset_top, offset_right, offset_bottom)


# Which edges the mouse is near: x is -1 left / 1 right, y is -1 top / 1 bottom.
func _edges_at(mouse: Vector2) -> Vector2i:
	var edges := Vector2i.ZERO
	var rect := get_global_rect()
	if not resizable or not rect.has_point(mouse):
		return edges
	if mouse.x - rect.position.x <= resize_margin:
		edges.x = -1
	elif rect.end.x - mouse.x <= resize_margin:
		edges.x = 1
	if mouse.y - rect.position.y <= resize_margin:
		edges.y = -1
	elif rect.end.y - mouse.y <= resize_margin:
		edges.y = 1
	return edges


func _move(mouse: Vector2) -> void:
	var screen := get_viewport().get_visible_rect().size
	var low := Vector2.ZERO
	var high := (screen - size).max(Vector2.ZERO)
	if allow_offscreen:
		var strip := Vector2(grab_visible, grab_visible)
		low = strip - size
		high = screen - strip
	global_position = (mouse + _drag_offset).clamp(low, high)


# Changes offsets rather than "size", so it works with any anchors.
func _resize(mouse: Vector2) -> void:
	var screen := get_viewport().get_visible_rect().size
	var moved := mouse - _start_mouse
	var start := _start_rect
	if _edges.x == -1:
		moved.x = clampf(moved.x, -start.position.x, maxf(start.size.x - min_panel_size.x, 0.0))
		offset_left = _start_offsets.x + moved.x
	elif _edges.x == 1:
		moved.x = clampf(moved.x, minf(min_panel_size.x - start.size.x, 0.0), maxf(screen.x - start.end.x, 0.0))
		offset_right = _start_offsets.z + moved.x
	if _edges.y == -1:
		moved.y = clampf(moved.y, -start.position.y, maxf(start.size.y - min_panel_size.y, 0.0))
		offset_top = _start_offsets.y + moved.y
	elif _edges.y == 1:
		moved.y = clampf(moved.y, minf(min_panel_size.y - start.size.y, 0.0), maxf(screen.y - start.end.y, 0.0))
		offset_bottom = _start_offsets.w + moved.y


# Shows a resize arrow while hovering over an edge.
func _show_resize_cursor(mouse: Vector2) -> void:
	var edges := _edges_at(mouse)
	if edges == Vector2i.ZERO:
		return
	var shape := DisplayServer.CURSOR_VSIZE
	if edges.x != 0 and edges.y == 0:
		shape = DisplayServer.CURSOR_HSIZE
	elif edges.x != 0:
		shape = DisplayServer.CURSOR_FDIAGSIZE if edges.x == edges.y else DisplayServer.CURSOR_BDIAGSIZE
	DisplayServer.cursor_set_shape(shape)
	# Stops the UI underneath from switching the cursor straight back.
	get_viewport().set_input_as_handled()
