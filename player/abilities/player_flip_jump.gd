class_name PlayerFlipJump
extends PlayerAbility
## A quick half flip while still rising gives a second push.

@export var flip_angle: float = 150.0          # degrees of flip needed
@export var flip_window: float = 0.5           # must happen within this many seconds
@export var flip_jump_velocity: float = 9.0
@export var flip_min_rise: float = -3.0        # negative = leniency while falling

var _used: bool = false                # one per airtime
var _pitch_this_tick: float = 0.0
var _history: Array[float] = []        # pitch turned on each recent tick


## Mouse look reports mid-air up/down turning here.
func add_pitch(amount: float) -> void:
	_pitch_this_tick += amount


func reset_history() -> void:
	_history.clear()


func physics_update(_delta: float) -> void:
	if player.is_on_floor():
		_used = false
		_history.clear()
		_pitch_this_tick = 0.0
		return

	# Keep only the last "flip_window" seconds of turning.
	_history.append(_pitch_this_tick)
	_pitch_this_tick = 0.0
	while _history.size() > int(flip_window * Engine.physics_ticks_per_second):
		_history.pop_front()

	# Up and down cancel out, so wiggling doesn't count.
	var turned := 0.0
	for amount in _history:
		turned += amount
	if absf(turned) < deg_to_rad(flip_angle):
		return

	_history.clear()   # flip complete: start counting afresh
	if _used or player.velocity.y <= flip_min_rise or player.dash.is_dashing():
		return
	player.velocity.y = flip_jump_velocity
	player.jump.lock_height()   # releasing jump must not trim the flip boost
	player.movement.block_held_keys()   # no accidental backwards steering
	_used = true


## Debug overlay data. "used" resets when the next airtime starts.
func debug_info() -> Dictionary:
	return {
		"used": _used,
	}


func debug_hints() -> Dictionary:
	return {
		"used": "The flip jump of this airtime is spent.",
	}
