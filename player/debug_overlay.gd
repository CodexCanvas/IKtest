## Debug overlay: shows live performance and player info, plus the debug camera's view.
## Press F3 while the game is running to show or hide it.
## Press F4 to switch between the Player, Abilities, Input, Performance and System pages.
## Press F6 to print a batch of test messages for checking the console.
## Needs Godot 4.4 or newer.
## In the editor it shows sample text and a placeholder for the camera window.
## While the game is paused, drag the panels around with the left mouse button.
## Drag an edge or corner of the info panel or camera view to resize it.
##
## This script only fills in data. Position, size and style are all set in the
## editor, on the nodes of debug_overlay.tscn.
##
## Expected nodes (the ones marked % need "Access as Unique Name" turned on):
##   DebugOverlay (CanvasLayer)      <- this script
##   |- %InfoPanel (PanelContainer)
##   |  |- %InfoLabel (RichTextLabel)
##   |- %ConsolePanel (PanelContainer)  <- optional, for print() messages
##   |  |- %ConsoleText (RichTextLabel)
##   |- %CameraView (SubViewportContainer)
##      |- %View (SubViewport)      <- no camera node; the script handles that
# "@tool" makes this script also run inside the editor, to draw the preview.
# Every function Godot calls on its own must check Engine.is_editor_hint(),
# or game logic would run while you're editing.
@tool
extends CanvasLayer

## The camera on the player whose view appears in the small window.
@export var debug_camera: Camera3D

## Key that shows or hides the overlay.
@export var toggle_key: Key = KEY_F3

## Key that switches to the next page of information.
@export var page_key: Key = KEY_F4

## The text never gets bigger than this.
@export var max_font_size: int = 32

## The text never gets smaller than this, so it stays readable.
@export var min_font_size: int = 8

# Text colors for the info panel, written as BBCode color codes.
const TITLE_COLOR: String = "#ffd166"  # Gold: the page title.
const KEY_COLOR: String = "#8ecae6"    # Light blue: the name before the colon.
const TRUE_COLOR: String = "#80ed99"   # Green.
const FALSE_COLOR: String = "#ff8a80"  # Soft red.

# How close to an edge, in pixels, the mouse must be to resize instead of move.
const RESIZE_MARGIN: float = 12.0

# How much of the console must stay on screen, so it can always be grabbed back.
const GRAB_VISIBLE: float = 40.0

# Panels can't be resized smaller than this.
const MIN_PANEL_SIZE: Vector2 = Vector2(180, 100)

# How many lines the console keeps before dropping the oldest ones.
const CONSOLE_MAX_LINES: int = 200

# The most bytes read from the log at once, so a flood can't freeze the game.
const CONSOLE_MAX_READ: int = 16000

# Key that prints the test messages. Safe to delete along with _print_test_messages().
const TEST_KEY: Key = KEY_F6

# Names shown at the top of the panel, in page order.
const PAGE_NAMES: Array[String] = ["Player", "Abilities", "Input", "Performance", "System"]

# Milliseconds between text updates. Ten per second is readable and cheap.
const REFRESH_MS: int = 100

# How far, in meters, the "Looking at" ray reaches.
const LOOK_DISTANCE: float = 100.0

# "%Name" finds a node by its unique name wherever it sits inside this scene,
# so you can rearrange the layout without breaking these references.
# "@onready" waits until the child nodes exist before looking them up.
@onready var _label: RichTextLabel = %InfoLabel
@onready var _view_container: SubViewportContainer = %CameraView
@onready var _view: SubViewport = %View

@onready var _info_panel: Control = %InfoPanel

# get_node_or_null() gives null instead of an error if these don't exist,
# so the overlay still works without a console.
@onready var _console_panel: Control = get_node_or_null("%ConsolePanel")
@onready var _console_text: RichTextLabel = get_node_or_null("%ConsoleText")

# Where Godot writes its log, and how far into that file we've already read.
var _log_path: String = ""
var _log_position: int = 0

# The character to inspect: always this overlay's parent, set in _ready().
# Typed as Player (the class_name in the controller script), which gives
# access to its own variables such as head and animation_player.
var _player: Player

# The panel currently being dragged, or null when nothing is.
var _dragged: Control

# Distance from the mouse to the panel's top-left corner when it was grabbed,
# so the panel doesn't jump to put its corner under the cursor.
var _drag_offset: Vector2

# Which edges are being resized: x is -1 (left) or 1 (right), y is -1 (top)
# or 1 (bottom). Zero on both means the panel is being moved instead.
var _resize_edges: Vector2i = Vector2i.ZERO

# Where the mouse was, and how the panel was laid out, when resizing started.
var _resize_mouse: Vector2
var _resize_rect: Rect2
var _resize_offsets: Vector4  # Left, top, right, bottom.

# True if this script freed a captured mouse and must capture it again later.
var _released_mouse: bool = false

# Which page is showing: an index into PAGE_NAMES.
var _page: int = 0

# Time (ms since startup) when the text should next be rebuilt.
var _next_refresh: int = 0

# The slowest frame since the last one-second reset, and the value being shown.
var _worst_frame: float = 0.0
var _shown_worst_frame: float = 0.0
var _next_worst_reset: int = 0

# Hardware and OS lines. They don't change during play, so they're read once.
var _hardware_lines: PackedStringArray = []

# Created while the game runs. It mirrors the player's debug camera.
var _view_camera: Camera3D


func _ready() -> void:
	# In the editor, only build the preview and stop here.
	if Engine.is_editor_hint():
		_show_editor_preview()
		return

	# Keep updating even while the game is paused.
	process_mode = Node.PROCESS_MODE_ALWAYS

	# Run after most other scripts, so the small camera copies where things
	# ended up this frame instead of lagging one frame behind.
	process_priority = 100

	# Inside the player scene the parent is the player. "as" gives null if the
	# parent isn't a Player, and the overlay then says "not found".
	_player = get_parent() as Player

	# Hide the small window if there's no camera to show in it.
	_view_container.visible = debug_camera != null

	# A SubViewport can only draw from a camera placed inside it. Moving the
	# player's camera in there would stop it following the player, so we add
	# a mirror camera that copies it every frame.
	_view_camera = Camera3D.new()
	_view.add_child(_view_camera)

	# Use the mirror for the small viewport only; the main view is unaffected.
	_view_camera.current = true


	_hardware_lines = _read_hardware_info()


	# The log location comes from the project settings.
	_log_path = ProjectSettings.get_setting("debug/file_logging/log_path", "user://logs/godot.log")

	if _console_text:
		_console_text.clear()  # Remove any text typed in the editor.
		_console_text.scroll_following = true  # Stick to the newest line.

		# The scrollbar is never shown; the mouse wheel still scrolls when paused.
		# It's made transparent rather than removed, so scrolling keeps working.
		var bar := _console_text.get_v_scroll_bar()
		bar.modulate.a = 0.0
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Apply the starting visibility to the small viewport's rendering.
	_update_view_rendering()


func _unhandled_key_input(event: InputEvent) -> void:
	if Engine.is_editor_hint():
		return

	var key_event := event as InputEventKey

	# React only to the initial press, not the repeats sent while held.
	if key_event and key_event.pressed and not key_event.echo and key_event.keycode == toggle_key:
		visible = not visible
		_update_view_rendering()
	elif key_event and key_event.pressed and not key_event.echo and key_event.keycode == page_key:
		# "%" wraps around to the first page after the last one.
		_page = (_page + 1) % PAGE_NAMES.size()
		_next_refresh = 0  # Redraw immediately.
	elif key_event and key_event.pressed and not key_event.echo and key_event.keycode == TEST_KEY:
		_print_test_messages()


# The size you gave the panel in the editor, worked out from its anchors and
# offsets. Unlike "size", it doesn't change if long text stretches the panel.
func _designed_info_size() -> Vector2:
	# The editor has no game window, so use the size from the project settings.
	var screen := get_viewport().get_visible_rect().size
	if Engine.is_editor_hint():
		screen = Vector2(
			ProjectSettings.get_setting("display/window/size/viewport_width"),
			ProjectSettings.get_setting("display/window/size/viewport_height"),
		)

	var panel := _info_panel
	return Vector2(
		screen.x * (panel.anchor_right - panel.anchor_left) + panel.offset_right - panel.offset_left,
		screen.y * (panel.anchor_bottom - panel.anchor_top) + panel.offset_bottom - panel.offset_top,
	)


# Shows the text centered, colored, and as large as fits in the panel.
func _set_info_text(text: String) -> void:
	_label.bbcode_enabled = true  # Read [color] and [center] tags.
	_label.autowrap_mode = TextServer.AUTOWRAP_OFF  # One entry per line.
	_label.scroll_active = false  # No scrollbar.
	# Be exactly as tall as the text, and sit in the middle of the panel.
	_label.fit_content = true
	_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	# Room left for text once the panel's own padding is taken away.
	var target := _designed_info_size()
	var padding := _info_panel.get_theme_stylebox("panel").get_minimum_size()
	var room := target - padding - Vector2(16, 16)  # Breathing room.

	# Measuring is done on the plain text, so color tags don't count as width.
	var font := _label.get_theme_font("normal_font")
	var lines := text.split("\n")

	# Try sizes from largest to smallest and stop at the first that fits.
	var font_size := max_font_size
	while font_size > min_font_size:
		var width := 0.0
		for line in lines:
			var line_size := font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
			width = maxf(width, line_size.x)

		if width <= room.x and lines.size() * font.get_height(font_size) <= room.y:
			break
		font_size -= 1

	# Share the leftover height between lines, up to one line's height each.
	var line_height := font.get_height(font_size)
	var spare := room.y - lines.size() * line_height
	var spacing := int(clampf(spare / maxi(lines.size() - 1, 1), 0.0, line_height))

	_label.add_theme_font_size_override("normal_font_size", font_size)
	_label.add_theme_constant_override("line_separation", spacing)

	# Color each line, then center the whole block.
	var colored: PackedStringArray = []
	for i in lines.size():
		colored.append(_colorize(lines[i], i == 0))
	_label.text = "[center]%s[/center]" % "\n".join(colored)


# Turns one plain line into BBCode. "Name: value" pairs are split on " | ".
func _colorize(line: String, is_title: bool) -> String:
	# "[lb]" shows a literal "[", so names containing brackets aren't read as tags.
	var safe := line.replace("[", "[lb]")
	if is_title:
		return "[color=%s]%s[/color]" % [TITLE_COLOR, safe]

	var parts: PackedStringArray = []
	for part in safe.split(" | "):
		var colon := part.find(": ")
		if colon == -1:
			parts.append(part)  # Blank lines and lines without a name.
			continue

		var name_text := part.substr(0, colon + 1)
		var value := part.substr(colon + 2)

		# True and false get their own colors; other values keep the normal color.
		if value.strip_edges() == "true":
			value = "[color=%s]%s[/color]" % [TRUE_COLOR, value]
		elif value.strip_edges() == "false":
			value = "[color=%s]%s[/color]" % [FALSE_COLOR, value]

		parts.append("[color=%s]%s[/color] %s" % [KEY_COLOR, name_text, value])

	return " | ".join(parts)


# Fills the panel with sample values and marks where the camera will appear.
func _show_editor_preview() -> void:
	# Deferred, so the refit happens after the resize has finished.
	if not _info_panel.resized.is_connected(_show_editor_preview):
		_info_panel.resized.connect(_show_editor_preview, CONNECT_DEFERRED)

	# Sample text about as big as the Player page, the one shown on startup.
	# The game replaces it with real values as soon as it runs.
	_set_info_text("\n".join(PackedStringArray([
		"Player (1/5)  -  F4: next page",
		"FPS: 60  |  Paused: false",
		"",
		"Position: 0.00, 0.00, 0.00",
		"Velocity: 0.00, 0.00, 0.00",
		"Ground speed: 0.00 m/s",
		"Real speed: 0.00 m/s",
		"Distance from origin: 0.00 m",
		"Move input: 0.00, 0.00",
		"",
		"Floor: true | Wall: false | Ceiling: false",
		"Floor angle: 0.0 deg",
		"Slide collisions: 1",
		"Gravity: 9.80 m/s2",
		"",
		"Head yaw: 0.0  |  Head pitch: 0.0",
		"Body yaw: 0.0",
		"Looking at: CSGCombiner3D (3.00 m)",
		"Animation: idle (0.00 s)",
	])))

	# Sample console messages, one of each color.
	if _console_text:
		_console_text.clear()
		_add_console_line("Hello from print()")
		_add_console_line("WARNING: sample warning")
		_add_console_line("ERROR: sample error")

	# Paint on top of the empty camera window. Drawing adds no nodes, so there
	# is nothing extra to save in the scene or to hide in the game.
	if not _view_container.draw.is_connected(_draw_camera_placeholder):
		_view_container.draw.connect(_draw_camera_placeholder)
	_view_container.queue_redraw()


# Editor only. Godot calls this again whenever the window is resized.
func _draw_camera_placeholder() -> void:
	var area := Rect2(Vector2.ZERO, _view_container.size)

	# Dark background with a yellow border (false = outline only, 2 px wide).
	_view_container.draw_rect(area, Color(0.12, 0.12, 0.15, 0.85))
	_view_container.draw_rect(area, Color.YELLOW, false, 2.0)

	# A centered caption that also shows the current size in pixels.
	var caption := "Debug camera  %d x %d" % [area.size.x, area.size.y]
	_view_container.draw_string(
		ThemeDB.fallback_font,
		Vector2(0, area.size.y / 2.0),  # Starting point of the text baseline.
		caption,
		HORIZONTAL_ALIGNMENT_CENTER,
		area.size.x,  # Width to center within.
		14,  # Font size.
	)


# _input() runs before the UI and the rest of the game see the event, so a
# pause menu drawn underneath can't swallow the clicks meant for dragging.
func _input(event: InputEvent) -> void:
	# Never react to clicks made in the editor.
	if Engine.is_editor_hint():
		return

	# Dragging is only allowed while paused and with the overlay on screen.
	if not visible or not get_tree().paused:
		_dragged = null
		return

	var click := event as InputEventMouseButton
	var motion := event as InputEventMouseMotion

	if click and click.button_index == MOUSE_BUTTON_LEFT:
		if click.pressed:
			_start_drag(click.position)
		elif _dragged:
			# Button released: leave the panel as it is now.
			_dragged = null
			get_viewport().set_input_as_handled()
	elif motion:
		if not _dragged:
			_update_cursor(motion.position)
			return

		if _resize_edges != Vector2i.ZERO:
			_resize_panel(motion.position)
		else:
			# Moving: work out how far the panel is allowed to go.
			var screen := get_viewport().get_visible_rect().size
			var min_position := Vector2.ZERO
			var max_position := (screen - _dragged.size).max(Vector2.ZERO)

			# The console may hang off any edge, as long as a strip stays visible.
			if _dragged == _console_panel:
				var strip := Vector2(GRAB_VISIBLE, GRAB_VISIBLE)
				min_position = strip - _dragged.size
				max_position = screen - strip

			var wanted := motion.position + _drag_offset
			_dragged.global_position = wanted.clamp(min_position, max_position)
		get_viewport().set_input_as_handled()


# The panel under the mouse, or null. The first match wins, so this order
# decides which one is picked when panels overlap.
func _panel_at(mouse_position: Vector2) -> Control:
	for panel: Control in [_view_container, _info_panel, _console_panel]:
		if panel and panel.visible and panel.get_global_rect().has_point(mouse_position):
			return panel
	return null


# Which edges of a panel the mouse is close enough to for resizing.
func _edges_at(panel: Control, mouse_position: Vector2) -> Vector2i:
	var edges := Vector2i.ZERO
	# The console can be moved but not resized.
	if panel == null or panel == _console_panel:
		return edges

	var rect := panel.get_global_rect()
	if mouse_position.x - rect.position.x <= RESIZE_MARGIN:
		edges.x = -1
	elif rect.end.x - mouse_position.x <= RESIZE_MARGIN:
		edges.x = 1
	if mouse_position.y - rect.position.y <= RESIZE_MARGIN:
		edges.y = -1
	elif rect.end.y - mouse_position.y <= RESIZE_MARGIN:
		edges.y = 1
	return edges


# Shows a resize arrow while hovering over an edge.
func _update_cursor(mouse_position: Vector2) -> void:
	var edges := _edges_at(_panel_at(mouse_position), mouse_position)
	if edges == Vector2i.ZERO:
		return

	var shape := DisplayServer.CURSOR_VSIZE  # Top or bottom edge.
	if edges.x != 0 and edges.y == 0:
		shape = DisplayServer.CURSOR_HSIZE  # Left or right edge.
	elif edges.x != 0:
		# Corners: the diagonal depends on which corner it is.
		shape = DisplayServer.CURSOR_FDIAGSIZE if edges.x == edges.y else DisplayServer.CURSOR_BDIAGSIZE
	DisplayServer.cursor_set_shape(shape)

	# Stops the UI underneath from switching the cursor straight back.
	get_viewport().set_input_as_handled()


# Grabs whichever panel is under the mouse, to move or resize it.
func _start_drag(mouse_position: Vector2) -> void:
	var panel := _panel_at(mouse_position)
	if panel == null:
		return

	_dragged = panel
	_drag_offset = panel.global_position - mouse_position

	# Remember the starting layout, in case this is a resize.
	_resize_edges = _edges_at(panel, mouse_position)
	_resize_mouse = mouse_position
	_resize_rect = panel.get_global_rect()
	_resize_offsets = Vector4(panel.offset_left, panel.offset_top, panel.offset_right, panel.offset_bottom)

	# Stops the click from also reaching the game or a menu.
	get_viewport().set_input_as_handled()


# Moves only the grabbed edges. Changing offsets (not "size") works with any
# anchors, and it's what the text fitting reads.
func _resize_panel(mouse_position: Vector2) -> void:
	var screen := get_viewport().get_visible_rect().size
	var moved := mouse_position - _resize_mouse
	var start := _resize_rect

	# clampf() keeps each edge on screen and the panel above its minimum size.
	if _resize_edges.x == -1:
		moved.x = clampf(moved.x, -start.position.x, maxf(start.size.x - MIN_PANEL_SIZE.x, 0.0))
		_dragged.offset_left = _resize_offsets.x + moved.x
	elif _resize_edges.x == 1:
		moved.x = clampf(moved.x, minf(MIN_PANEL_SIZE.x - start.size.x, 0.0), maxf(screen.x - start.end.x, 0.0))
		_dragged.offset_right = _resize_offsets.z + moved.x

	if _resize_edges.y == -1:
		moved.y = clampf(moved.y, -start.position.y, maxf(start.size.y - MIN_PANEL_SIZE.y, 0.0))
		_dragged.offset_top = _resize_offsets.y + moved.y
	elif _resize_edges.y == 1:
		moved.y = clampf(moved.y, minf(MIN_PANEL_SIZE.y - start.size.y, 0.0), maxf(screen.y - start.end.y, 0.0))
		_dragged.offset_bottom = _resize_offsets.w + moved.y

	_next_refresh = 0  # Refit the info text right away.


# A captured mouse is locked to the center of the screen and can't drag
# anything, so free it while paused and give it back afterwards.
func _update_mouse_mode() -> void:
	var dragging_allowed := visible and get_tree().paused

	if dragging_allowed and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_released_mouse = true
	elif not dragging_allowed and _released_mouse:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		_released_mouse = false


# Renders the second view only while it can be seen, to save performance.
func _update_view_rendering() -> void:
	var needed := visible and debug_camera != null
	_view.render_target_update_mode = (
		SubViewport.UPDATE_ALWAYS if needed else SubViewport.UPDATE_DISABLED
	)


# A camera inside a SubViewport doesn't follow the player on its own,
# so the stand-in copies the real debug camera every frame.
func _sync_camera_view() -> void:
	# Nothing to copy if no camera was assigned, or it was deleted.
	if not is_instance_valid(debug_camera):
		return

	# Position and rotation in the world.
	_view_camera.global_transform = debug_camera.global_transform

	# Lens settings, so the framing matches the debug camera.
	_view_camera.projection = debug_camera.projection
	_view_camera.fov = debug_camera.fov
	_view_camera.size = debug_camera.size  # Used by orthogonal projection.
	_view_camera.near = debug_camera.near
	_view_camera.far = debug_camera.far

	# Which visual layers the camera can see.
	_view_camera.cull_mask = debug_camera.cull_mask


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return

	# Runs even when hidden, so hiding the overlay recaptures the mouse.
	_update_mouse_mode()

	# Don't spend time building text nobody can see.
	if not visible:
		return

	if _console_text:
		# While playing, the console ignores the mouse entirely, so the wheel
		# can't scroll it. A captured mouse sits at the center of the screen,
		# which may be inside the console box even where no text is visible.
		_console_text.mouse_filter = Control.MOUSE_FILTER_STOP if get_tree().paused else Control.MOUSE_FILTER_IGNORE

	# The camera follows every frame; only the text is updated less often.
	_sync_camera_view()

	# Real time in milliseconds, unaffected by pausing or Engine.time_scale.
	var now := Time.get_ticks_msec()

	# Remember the slowest frame, and publish it once per second.
	_worst_frame = maxf(_worst_frame, delta)
	if now >= _next_worst_reset:
		_shown_worst_frame = _worst_frame
		_worst_frame = 0.0
		_next_worst_reset = now + 1000

	if now < _next_refresh:
		return
	_next_refresh = now + REFRESH_MS

	_read_new_log_lines()

	# Header shared by every page.
	var lines: PackedStringArray = [
		"%s (%d/%d)  -  F4: next page" % [PAGE_NAMES[_page], _page + 1, PAGE_NAMES.size()],
		"FPS: %d  |  Paused: %s" % [Engine.get_frames_per_second(), get_tree().paused],
		"",
	]

	# "match" is GDScript's version of a switch statement.
	match _page:
		0:
			_add_player_page(lines)
		1:
			_add_abilities_page(lines)
		2:
			_add_input_page(lines)
		3:
			_add_performance_page(lines)
		4:
			_add_system_page(lines)

	_set_info_text("\n".join(lines))


# Copies anything written to the log since the last check into the console.
func _read_new_log_lines() -> void:
	if not _console_text:
		return

	# Returns null if there is no log, for example with file logging turned off.
	var file := FileAccess.open(_log_path, FileAccess.READ)
	if not file:
		return

	var length := file.get_length()

	# A shorter file than before means a new log was started.
	if length < _log_position:
		_log_position = 0

	# If too much piled up, jump ahead to the most recent part.
	_log_position = maxi(_log_position, length - CONSOLE_MAX_READ)

	file.seek(_log_position)
	var bytes := file.get_buffer(length - _log_position)

	# Only take complete lines; a half-written one is picked up next time.
	var last_newline := bytes.rfind(10)  # 10 is the code for "\n".
	if last_newline == -1:
		return
	_log_position += last_newline + 1

	var text := bytes.slice(0, last_newline).get_string_from_utf8()
	for line in text.split("\n"):
		_add_console_line(line.strip_edges(false, true))


# Adds one line to the console, colored by the kind of message.
func _add_console_line(line: String) -> void:
	var color := Color.WHITE
	if line.begins_with("ERROR") or line.begins_with("SCRIPT ERROR") or line.begins_with("USER ERROR") or line.begins_with("USER SCRIPT ERROR"):
		color = Color.TOMATO
	elif line.begins_with("WARNING") or line.begins_with("USER WARNING"):
		color = Color.YELLOW
	elif line.begins_with("   "):
		color = Color.GRAY  # Indented details, such as "at: file and line".

	_console_text.push_color(color)
	# add_text() shows the line literally, so [brackets] in prints stay intact.
	_console_text.add_text(line + "\n")
	_console_text.pop()

	# Drop the oldest lines so memory use stays small.
	while _console_text.get_paragraph_count() > CONSOLE_MAX_LINES:
		_console_text.remove_paragraph(0)


# For testing only: prints one of each kind of message, then enough numbered
# lines to overflow the console and make its scrollbar appear.
func _print_test_messages() -> void:
	print("--- Console test ---")
	print("A normal print() message.")
	print("Several values: ", 42, " ", 3.14, " ", Vector3(1, 2, 3))
	print("Text with [brackets] and a tab:\tdone.")
	print("A long line to check wrapping: " + "lorem ipsum ".repeat(12))
	printerr("A printerr() message.")
	push_warning("A test warning. Nothing is wrong.")
	push_error("A test error. Nothing is wrong.")

	for i in range(1, 31):
		print("Filler line %d of 30" % i)

	print("--- End of test ---")


# Page 1: movement, collisions, view direction and animation.
func _add_player_page(lines: PackedStringArray) -> void:
	# This check also covers the player being deleted while the game runs.
	if not is_instance_valid(_player):
		lines.append("Player: not found")
		return

	var pos := _player.global_position
	var vel := _player.velocity
	lines.append("Position: %.2f, %.2f, %.2f" % [pos.x, pos.y, pos.z])
	lines.append("Velocity: %.2f, %.2f, %.2f" % [vel.x, vel.y, vel.z])

	# Horizontal speed ignores Y, so falling or jumping doesn't inflate it.
	lines.append("Ground speed: %.2f m/s" % Vector2(vel.x, vel.z).length())

	# What the body actually moved at; differs from velocity when blocked.
	lines.append("Real speed: %.2f m/s" % _player.get_real_velocity().length())
	lines.append("Distance from origin: %.2f m" % pos.length())

	# The movement keys as a 2D direction, using the same actions as the player.
	var move := Input.get_vector("move_left", "move_right", "move_forward", "move_backward")
	lines.append("Move input: %.2f, %.2f" % [move.x, move.y])

	# These reflect the player's last move_and_slide() call.
	lines.append("")
	lines.append("Floor: %s | Wall: %s | Ceiling: %s" % [
		_player.is_on_floor(),
		_player.is_on_wall(),
		_player.is_on_ceiling(),
	])

	# The floor angle only means something while standing on a floor.
	if _player.is_on_floor():
		lines.append("Floor angle: %.1f deg" % rad_to_deg(_player.get_floor_angle()))
	lines.append("Slide collisions: %d" % _player.get_slide_collision_count())
	lines.append("Gravity: %.2f m/s2" % _player.get_gravity().length())

	# The view is turned by two nodes: YRotator (left/right) and XRotator
	# (up/down). These are their angles relative to the body.
	lines.append("")
	lines.append("Head yaw: %.1f  |  Head pitch: %.1f" % [
		_player.head_yaw.rotation_degrees.y,
		_player.head_pitch.rotation_degrees.x,
	])
	# In mid-air the whole body turns instead, so it's worth seeing too.
	lines.append("Body yaw: %.1f" % _player.global_rotation_degrees.y)
	lines.append("Looking at: %s" % _describe_look_target())

	# The player script allows for a missing AnimationPlayer, so check first.
	if _player.animation_player:
		# current_animation is an empty string when nothing is playing.
		var animation := String(_player.animation_player.current_animation)
		if animation:
			lines.append("Animation: %s (%.2f s)" % [
				animation, _player.animation_player.current_animation_position
			])
		else:
			lines.append("Animation: none")


# Casts an invisible ray from the middle of the main camera and reports the hit.
# Only objects with collision can be detected (for CSG: "Use Collision" on).
func _describe_look_target() -> String:
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return "no camera"

	var from := camera.global_position
	# A camera looks along its negative Z axis.
	var to := from - camera.global_basis.z * LOOK_DISTANCE

	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = [_player.get_rid()]  # Don't hit the player's own body.

	# The result is an empty dictionary when nothing was hit.
	var hit := camera.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return "nothing"

	return "%s (%.2f m)" % [hit.collider.name, from.distance_to(hit.position)]


# Page 2: one line per ability, built from what each one reports about itself.
func _add_abilities_page(lines: PackedStringArray) -> void:
	if not is_instance_valid(_player):
		lines.append("Player: not found")
		return

	for ability in _player.get_abilities():
		var info := ability.debug_info()
		if info.is_empty():
			continue  # Nothing to report, so don't waste a line.

		var parts: PackedStringArray = []
		for label: String in info:
			parts.append("%s: %s" % [label, info[label]])
		# " | " is what _colorize() splits on to color each pair.
		lines.append("%s  -  %s" % [ability.name, " | ".join(parts)])


# Page 3: every action of the InputMap, its bindings and whether it's held.
func _add_input_page(lines: PackedStringArray) -> void:
	for action in InputMap.get_actions():
		# Godot adds its own "ui_" actions for menus; skip those.
		if action.begins_with("ui_"):
			continue

		var keys: PackedStringArray = []
		for event in InputMap.action_get_events(action):
			keys.append(_event_name(event))
		lines.append("%s (%s): %s" % [action, ", ".join(keys), Input.is_action_pressed(action)])


# A short readable name for one binding, such as "W" or "Left Mouse Button".
func _event_name(event: InputEvent) -> String:
	var key := event as InputEventKey
	if key and key.physical_keycode != KEY_NONE:
		# Physical keys are positions; show the letter on the user's layout.
		var code := DisplayServer.keyboard_get_keycode_from_physical(key.physical_keycode)
		return OS.get_keycode_string(code)
	return event.as_text()


# Page 4: timings, rendering load, memory and object counts.
# Some memory and orphan counters read 0 in exported release builds.
func _add_performance_page(lines: PackedStringArray) -> void:
	lines.append("Worst frame (last second): %.2f ms" % (_shown_worst_frame * 1000.0))
	lines.append("Process: %.2f ms" % (_monitor(Performance.TIME_PROCESS) * 1000.0))
	lines.append("Physics: %.2f ms" % (_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0))

	lines.append("")
	lines.append("Draw calls: %d" % _monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	lines.append("Objects drawn: %d" % _monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
	lines.append("Primitives: %d" % _monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))

	lines.append("")
	lines.append("Memory: %s" % _size(Performance.MEMORY_STATIC))
	lines.append("Video memory: %s" % _size(Performance.RENDER_VIDEO_MEM_USED))
	lines.append("Texture memory: %s" % _size(Performance.RENDER_TEXTURE_MEM_USED))

	lines.append("")
	lines.append("Objects: %d" % _monitor(Performance.OBJECT_COUNT))
	lines.append("Nodes: %d" % _monitor(Performance.OBJECT_NODE_COUNT))
	lines.append("Resources: %d" % _monitor(Performance.OBJECT_RESOURCE_COUNT))
	# Orphans are nodes outside the scene tree; a rising number suggests a leak.
	lines.append("Orphan nodes: %d" % _monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	lines.append("Active 3D bodies: %d" % _monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS))
	lines.append("Collision pairs: %d" % _monitor(Performance.PHYSICS_3D_COLLISION_PAIRS))


# Page 5: the fixed hardware lines, then settings that can change during play.
func _add_system_page(lines: PackedStringArray) -> void:
	lines.append_array(_hardware_lines)

	var window := DisplayServer.window_get_size()
	var screen := DisplayServer.screen_get_size()
	lines.append("")
	lines.append("Window: %d x %d" % [window.x, window.y])
	lines.append("Screen: %d x %d" % [screen.x, screen.y])

	# The refresh rate is -1 on systems that can't report it.
	var refresh := DisplayServer.screen_get_refresh_rate()
	lines.append("Refresh rate: %s" % ("%.0f Hz" % refresh if refresh > 0 else "unknown"))
	lines.append("V-Sync: %s" % ["off", "on", "adaptive", "mailbox"][DisplayServer.window_get_vsync_mode()])
	lines.append("MSAA 3D: %s" % ["off", "2x", "4x", "8x"][get_viewport().msaa_3d])

	lines.append("")
	lines.append("Max FPS: %s" % (str(Engine.max_fps) if Engine.max_fps > 0 else "unlimited"))
	lines.append("Physics ticks: %d per second" % Engine.physics_ticks_per_second)
	lines.append("Time scale: %.2f" % Engine.time_scale)

	# current_scene can be empty for a moment while scenes are being switched.
	var scene := get_tree().current_scene
	lines.append("Scene: %s" % (scene.name if scene else &"none"))
	lines.append("Running for: %.0f s" % (Time.get_ticks_msec() / 1000.0))

	var pads := Input.get_connected_joypads()
	lines.append("Gamepads: %d" % pads.size())
	for id in pads:
		lines.append("  %s" % Input.get_joy_name(id))


# Reads information about the machine. Called once, from _ready().
func _read_hardware_info() -> PackedStringArray:
	var info: PackedStringArray = []

	info.append("OS: %s %s" % [OS.get_distribution_name(), OS.get_version()])
	info.append("Device: %s" % OS.get_model_name())
	info.append("CPU: %s" % OS.get_processor_name())
	info.append("CPU threads: %d" % OS.get_processor_count())

	# "physical" is the installed RAM in bytes, or -1 if unknown.
	var ram: int = OS.get_memory_info().get("physical", -1)
	info.append("RAM: %s" % (String.humanize_size(ram) if ram > 0 else "unknown"))

	info.append("")
	info.append("GPU: %s" % RenderingServer.get_video_adapter_name())
	info.append("GPU vendor: %s" % RenderingServer.get_video_adapter_vendor())
	# The type is a number; this list follows RenderingDevice.DeviceType order.
	var types: Array[String] = ["other", "integrated", "dedicated", "virtual", "CPU"]
	info.append("GPU type: %s" % types[RenderingServer.get_video_adapter_type()])
	info.append("Graphics API: %s %s" % [
		RenderingServer.get_current_rendering_driver_name(),
		RenderingServer.get_video_adapter_api_version(),
	])
	info.append("Renderer: %s" % RenderingServer.get_current_rendering_method())

	info.append("")
	info.append("Godot: %s" % Engine.get_version_info()["string"])
	info.append("Build: %s" % ("debug" if OS.is_debug_build() else "release"))
	info.append("Locale: %s" % OS.get_locale())
	info.append("Audio: %d Hz" % AudioServer.get_mix_rate())

	return info


# Small helpers that keep the page functions short.
func _monitor(id: Performance.Monitor) -> float:
	return Performance.get_monitor(id)


# Formats a byte counter as KiB, MiB or GiB.
func _size(id: Performance.Monitor) -> String:
	return String.humanize_size(int(Performance.get_monitor(id)))
