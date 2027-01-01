class_name DebugConsolePanel
extends DebugPanel
## Shows print(), warnings and errors by reading Godot's log file.
## The newest message is on top and the text fades out towards the bottom.

const FADE_SHADER := preload("res://player/debug/console_fade.gdshader")

## Messages kept before the oldest are dropped.
## Example: 200 covers a burst of errors without using much memory.
@export_range(20, 2000) var max_messages: int = 200

## Most bytes read from the log at once, so a flood can't freeze the game.
## Example: 16000 is roughly 200 lines.
@export_range(1000, 100000) var max_read: int = 16000

## Prints sample messages to check the console.
## Example: F6. Set to None to disable.
@export var test_key: Key = KEY_F6

## Where the fade begins, from the top (0) to the bottom (1) of the panel.
## Example: 0.25 keeps the top quarter fully visible.
@export_range(0.0, 1.0) var fade_start: float = 0.25

## Opacity of the text at the very bottom of the panel.
## Example: 0.05 is almost invisible; 1 turns the fade off.
@export_range(0.0, 1.0) var bottom_alpha: float = 0.05

@onready var _text: RichTextLabel = %ConsoleText

var _log_path: String
var _log_position := 0    # how far into the log we've already read
# Oldest first. Each is {"text": String, "color": Color}; a message can hold
# several lines, such as an error and its "at: file" details.
var _messages: Array[Dictionary] = []
var _fade := ShaderMaterial.new()


func _ready() -> void:
	_log_path = ProjectSettings.get_setting("debug/file_logging/log_path", "user://logs/godot.log")
	_text.clear()
	_text.scroll_following = false   # the newest is on top, so stay there

	# Transparent rather than removed, so the mouse wheel still scrolls.
	var bar := _text.get_v_scroll_bar()
	bar.modulate.a = 0.0
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE

	_fade.shader = FADE_SHADER
	_fade.set_shader_parameter("fade_start", fade_start)
	_fade.set_shader_parameter("bottom_alpha", bottom_alpha)
	_text.material = _fade
	_text.resized.connect(_update_fade_height)
	_update_fade_height()

	# Wait one frame, so every node of the game has finished loading.
	await get_tree().process_frame
	print("Console ready, test with %s" % OS.get_keycode_string(test_key))


func set_interactive(on: bool) -> void:
	super(on)
	# While playing, a captured mouse must not scroll the console.
	_text.mouse_filter = Control.MOUSE_FILTER_STOP if on else Control.MOUSE_FILTER_IGNORE


## Copies anything new in the log into the console.
func refresh() -> void:
	var file := FileAccess.open(_log_path, FileAccess.READ)
	if not file:
		return
	var length := file.get_length()
	if length < _log_position:   # a new log was started
		_log_position = 0
	_log_position = maxi(_log_position, length - max_read)
	file.seek(_log_position)
	var bytes := file.get_buffer(length - _log_position)

	# Only take complete lines; a half-written one is picked up next time.
	var last_newline := bytes.rfind(10)   # 10 is "\n"
	if last_newline == -1:
		return
	_log_position += last_newline + 1
	for line in bytes.slice(0, last_newline).get_string_from_utf8().split("\n"):
		_store(line.strip_edges(false, true))
	_redraw()


# Adds a line to the list. Indented lines are details of the message before
# them, so they stay with it when the order is inverted.
func _store(line: String) -> void:
	if line.begins_with("   ") and not _messages.is_empty():
		_messages.back().text += "\n" + line
		return
	var color := Color.WHITE
	if line.begins_with("ERROR") or line.begins_with("SCRIPT ERROR") or line.begins_with("USER ERROR") or line.begins_with("USER SCRIPT ERROR"):
		color = Color.TOMATO
	elif line.begins_with("WARNING") or line.begins_with("USER WARNING"):
		color = Color.YELLOW
	_messages.append({"text": line, "color": color})
	if _messages.size() > max_messages:
		_messages.pop_front()


# Rewrites the console, newest message first, keeping the scroll position.
func _redraw() -> void:
	var bar := _text.get_v_scroll_bar()
	var scroll := bar.value
	_text.clear()
	for i in range(_messages.size() - 1, -1, -1):
		_text.push_color(_messages[i].color)
		_text.add_text(_messages[i].text + "\n")   # keeps [brackets] literal
		_text.pop()
	bar.set_deferred("value", scroll)


func _update_fade_height() -> void:
	_fade.set_shader_parameter("height", maxf(_text.size.y, 1.0))


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key and key.pressed and not key.echo and key.keycode == test_key:
		_print_test_messages()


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
