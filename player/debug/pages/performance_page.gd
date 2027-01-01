extends DebugPage
## Timings, rendering load, memory and object counts.
## Some memory counters read 0 in exported release builds.

var _worst := 0.0         # slowest frame in the current second
var _shown_worst := 0.0   # slowest frame of the last full second
var _next_reset := 0      # ms


func _process(delta: float) -> void:
	_worst = maxf(_worst, delta)
	var now := Time.get_ticks_msec()
	if now >= _next_reset:
		_shown_worst = _worst
		_worst = 0.0
		_next_reset = now + 1000


func build_rows(_player: Player) -> Array:
	return [
		_row("Worst frame", "%.2f ms" % (_shown_worst * 1000.0), "Slowest frame of the last second. Spikes feel like stutter."),
		_row("Process", "%.2f ms" % (_monitor(Performance.TIME_PROCESS) * 1000.0), "Time spent in _process each frame."),
		_row("Physics", "%.2f ms" % (_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0), "Time spent in each physics tick."),
		[],
		_count("Draw calls", Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME, "Commands sent to the GPU. Fewer is faster."),
		_count("Objects drawn", Performance.RENDER_TOTAL_OBJECTS_IN_FRAME, "Objects rendered this frame."),
		_count("Primitives", Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME, "Triangles and other shapes rendered."),
		[],
		_row("Memory", _size(Performance.MEMORY_STATIC), "Memory used by the engine."),
		_row("Video memory", _size(Performance.RENDER_VIDEO_MEM_USED), "GPU memory in use."),
		_row("Texture memory", _size(Performance.RENDER_TEXTURE_MEM_USED), "Part of video memory used by textures."),
		[],
		_count("Objects", Performance.OBJECT_COUNT, "Every object alive, nodes included."),
		_count("Nodes", Performance.OBJECT_NODE_COUNT, "Nodes in the game."),
		_count("Resources", Performance.OBJECT_RESOURCE_COUNT, "Loaded resources."),
		_count("Orphan nodes", Performance.OBJECT_ORPHAN_NODE_COUNT, "Nodes outside the tree. A rising number suggests a leak."),
		_count("Active 3D bodies", Performance.PHYSICS_3D_ACTIVE_OBJECTS, "Bodies being simulated."),
		_count("Collision pairs", Performance.PHYSICS_3D_COLLISION_PAIRS, "Possible collisions being checked."),
	]


func _row(label: String, value: String, hint: String) -> Array:
	return [DebugText.item(label, value, hint)]


func _count(label: String, id: Performance.Monitor, hint: String) -> Array:
	return _row(label, str(int(_monitor(id))), hint)


func _monitor(id: Performance.Monitor) -> float:
	return Performance.get_monitor(id)


func _size(id: Performance.Monitor) -> String:
	return String.humanize_size(int(_monitor(id)))
