class_name DebugOverlay
extends CanvasLayer
## Coordinates the debug windows: visibility, page switching and pausing.
## Each window and page does its own work (see the player/debug folder).
## Expects to be a child of the Player.

## The player's camera shown in the small window.
## Example: the DebugCam node. Empty hides the window.
@export var debug_camera: Camera3D

## Shows or hides every debug window.
## Example: F3.
@export var toggle_key: Key = KEY_F3

## Goes to the previous info page.
## Example: F2.
@export var previous_page_key: Key = KEY_F2

## Goes to the next info page.
## Example: F4.
@export var next_page_key: Key = KEY_F4

## Milliseconds between text updates.
## Example: 100 updates ten times per second.
@export_range(16, 1000) var refresh_ms: int = 100

@onready var _info: DebugInfoPanel = %InfoPanel
@onready var _input_panel: DebugInputPanel = %InputPanel
@onready var _camera_panel: DebugCameraPanel = %CameraPanel
@onready var _console: DebugConsolePanel = %ConsolePanel

var _player: Player
var _pages: Array[DebugPage] = []
var _page := 0
var _next_refresh := 0
var _interactive := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS   # keep working while paused
	process_priority = 100                    # update after the game has moved
	_player = get_parent() as Player
	for child in %Pages.get_children():
		if child is DebugPage:
			_pages.append(child)
	_info.set_keys(previous_page_key, next_page_key)
	_camera_panel.follow(debug_camera)
	_camera_panel.set_rendering(visible)


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if not key or not key.pressed or key.echo:
		return
	if key.keycode == toggle_key:
		visible = not visible
		_camera_panel.set_rendering(visible)
	elif key.keycode == previous_page_key:
		_turn_page(-1)
	elif key.keycode == next_page_key:
		_turn_page(1)


func _turn_page(step: int) -> void:
	if _pages.is_empty():
		return
	_page = wrapi(_page + step, 0, _pages.size())
	_next_refresh = 0   # redraw immediately


func _process(_delta: float) -> void:
	# Windows can be dragged and hovered only while paused and shown.
	var interactive := visible and get_tree().paused
	if interactive != _interactive:
		_interactive = interactive
		for panel: DebugPanel in [_info, _input_panel, _camera_panel, _console]:
			panel.set_interactive(interactive)

	if not visible or Time.get_ticks_msec() < _next_refresh:
		return
	_next_refresh = Time.get_ticks_msec() + refresh_ms

	_console.refresh()
	_input_panel.refresh()
	if _pages.is_empty():
		return
	var page := _pages[_page]
	_info.show_page(page.title, _status_rows(), page.build_rows(_player))


# The line shown on every page.
func _status_rows() -> Array:
	var limit := str(Engine.max_fps) if Engine.max_fps > 0 else "unlimited"
	return [
		[
			DebugText.item("FPS", "%d (%s)" % [Engine.get_frames_per_second(), limit],
					"Frames per second, and the limit set on them."),
			DebugText.item("Paused", get_tree().paused, "Whether the game is paused."),
		],
		[],
	]
