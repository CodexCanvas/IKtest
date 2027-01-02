class_name PlayerJump
extends PlayerAbility
## Jump button: ground jump (with coyote time), wall jump, or air jump.

@export var jump_velocity: float = 9.0       # upward speed of a jump
@export var max_air_jumps: int = 0           # 1 = double jump
@export var air_jump_velocity: float = 7.5
@export var coyote_time: float = 0.1         # grace period after leaving a ledge
@export var jump_buffer_time: float = 0.12   # how long an early press is remembered
## Share of the upward speed kept when the button is released early.
## 1.0 = no short hops; lower = smaller tap jump.
@export_range(0.0, 1.0) var jump_cut: float = 0.5

var _air_jumps_left: int = 0
var _coyote_left: float = 0.0
var _buffer_left: float = 0.0
var _can_cut: bool = false      # rising from a jump that can still be shortened


## Keeps the current rise at full strength (used by other upward boosts).
func lock_height() -> void:
	_can_cut = false


func physics_update(delta: float) -> void:
	_apply_jump_cut()
	if player.roll.is_rolling():
		return   # finish the roll first

	# The floor refills everything; in the air the grace time runs out.
	if player.is_on_floor():
		_coyote_left = coyote_time
		_air_jumps_left = max_air_jumps
	else:
		_coyote_left -= delta

	# Remember a press for a moment, in case we are just about to land.
	var pressed := Input.is_action_just_pressed("jump")
	if pressed:
		_buffer_left = jump_buffer_time
	else:
		_buffer_left -= delta

	# While locked in a crouch, a press only stands you up. The buffer is
	# emptied so that neither this nor an earlier press turns into a jump.
	if player.crouch.forced:
		if pressed:
			player.crouch.unlock("jump")
		_buffer_left = 0.0
		return
	if _buffer_left <= 0.0:
		return

	# The options are tried in order of preference.
	if _coyote_left > 0.0:
		player.dash.end()           # cuts a dash short without keeping dash speed
		player.slide.end_for_jump()
		player.velocity.y = jump_velocity
		_coyote_left = 0.0          # can't trigger twice
		_can_cut = true
		_buffer_left = 0.0
	elif player.wall_jump.try_jump():
		lock_height()               # wall jumps are always full height
		_buffer_left = 0.0
	elif pressed and _air_jumps_left > 0:
		player.dash.end()
		player.velocity.y = air_jump_velocity   # replaces any falling speed
		_air_jumps_left -= 1
		_can_cut = true
		_buffer_left = 0.0


# Releasing early trims the rise once. A tap that was buffered before landing
# is already released, so it also gives a short hop.
func _apply_jump_cut() -> void:
	if not _can_cut:
		return
	if player.velocity.y <= 0.0:
		_can_cut = false                  # past the top: nothing left to trim
	elif not Input.is_action_pressed("jump"):
		player.velocity.y *= jump_cut
		_can_cut = false


## Debug overlay data. The forgiveness timers, plus any air jumps still available.
func debug_info() -> Dictionary:
	return {
		"coyote": _coyote_left > 0.0,
		"buffered": _buffer_left > 0.0,
		"air jumps": _air_jumps_left,
	}


func debug_hints() -> Dictionary:
	return {
		"coyote": "Can still jump just after leaving a ledge.",
		"buffered": "An early jump press is remembered.",
		"air jumps": "Air jumps still available.",
	}
