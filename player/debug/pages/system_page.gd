extends DebugPage
## Hardware first, then the engine, then settings that can change during play.

var _hardware: Array = []   # read once: it doesn't change while playing


func _ready() -> void:
	var ram: int = OS.get_memory_info().get("physical", -1)
	# This list follows the RenderingDevice.DeviceType order.
	var types: Array[String] = ["other", "integrated", "dedicated", "virtual", "CPU"]
	_hardware = [
		[DebugText.heading(OS.get_processor_name(), "Processor.")],
		_row("OS", "%s %s" % [OS.get_distribution_name(), OS.get_version()], "Operating system."),
		_row("Device", OS.get_model_name(), "Computer model, when the system reports it."),
		_row("Threads", OS.get_processor_count(), "Tasks the CPU can run at once."),
		_row("RAM", String.humanize_size(ram) if ram > 0 else "unknown", "Installed memory."),
		[],
		[DebugText.heading(RenderingServer.get_video_adapter_name(), "Graphics card.")],
		_row("Type", types[RenderingServer.get_video_adapter_type()], "Integrated or dedicated graphics."),
		_row("Graphics API", "%s %s" % [
				RenderingServer.get_current_rendering_driver_name(),
				RenderingServer.get_video_adapter_api_version()], "Driver interface in use."),
		_row("Renderer", RenderingServer.get_current_rendering_method(), "Godot's rendering method."),
		[],
		[DebugText.heading("Godot %s" % Engine.get_version_info()["string"], "Engine version.")],
		_row("Build", "debug" if OS.is_debug_build() else "release", "Debug builds are slower."),
		_row("Locale", OS.get_locale(), "System language and region."),
		_row("Audio", "%d Hz" % AudioServer.get_mix_rate(), "Audio mix rate."),
	]


func build_rows(_player: Player) -> Array:
	var window := DisplayServer.window_get_size()
	var screen := DisplayServer.screen_get_size()
	var refresh := DisplayServer.screen_get_refresh_rate()   # -1 if unknown
	var scene := get_tree().current_scene

	var rows := _hardware.duplicate()
	rows.append_array([
		[],
		_row("Window", "%d x %d" % [window.x, window.y], "Size of the game window."),
		_row("Screen", "%d x %d" % [screen.x, screen.y], "Size of the monitor."),
		_row("Refresh rate", "%.0f Hz" % refresh if refresh > 0 else "unknown", "Monitor refresh rate."),
		_row("V-Sync", ["off", "on", "adaptive", "mailbox"][DisplayServer.window_get_vsync_mode()], "Syncs frames to the monitor."),
		_row("MSAA 3D", ["off", "2x", "4x", "8x"][get_viewport().msaa_3d], "Edge smoothing."),
		[],
		_row("Physics ticks", "%d per second" % Engine.physics_ticks_per_second, "How often physics runs."),
		_row("Time scale", "%.2f" % Engine.time_scale, "Game speed. 1 is normal."),
		_row("Scene", scene.name if scene else &"none", "Scene currently running."),
		_row("Running for", "%.0f s" % (Time.get_ticks_msec() / 1000.0), "Time since the game started."),
	])

	var pads := Input.get_connected_joypads()
	rows.append(_row("Gamepads", pads.size(), "Devices Godot sees as controllers."))
	for id in pads:
		# Unknown devices are named by their USB "vendor/product" numbers.
		rows.append([DebugText.heading(Input.get_joy_name(id), "Controller name or USB vendor/product ID.", "#ffffff")])
	return rows


func _row(label: String, value: Variant, hint: String) -> Array:
	return [DebugText.item(label, value, hint)]
