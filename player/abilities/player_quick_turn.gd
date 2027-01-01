class_name PlayerQuickTurn
extends PlayerAbility
## Quick 180: press forward AND backward at (almost) the same instant.
## This node only detects the input and times the rotation. HOW the view turns
## belongs to PlayerLook, and how the body follows belongs to PlayerBodyTurn.

## Longest gap between the two presses that still counts as "together".
@export var press_window: float = 0.05
## Seconds the full turn takes.
@export var turn_duration: float = 0.25
## How quickly the visible body chases the view during the turn (on the floor).
@export var body_follow_speed: float = 20.0

# Tolerance so float rounding can't reject a press exactly on the window edge.
const _TIME_EPSILON: float = 0.001

# Seconds since each key was last pressed. Start high = "not pressed recently".
var _forward_age: float = 10.0
var _backward_age: float = 10.0
# Turn progress from 0 to 1. A value of 1 means no turn is running.
var _progress: float = 1.0


func is_turning() -> bool:
	return _progress < 1.0


func physics_update(delta: float) -> void:
	# Ages must update every tick, even when turning is blocked, so that
	# old presses can't trigger a turn later.
	_forward_age += delta
	_backward_age += delta
	var forward_pressed := Input.is_action_just_pressed("move_forward")
	var backward_pressed := Input.is_action_just_pressed("move_backward")
	if forward_pressed:
		_forward_age = 0.0
	if backward_pressed:
		_backward_age = 0.0

	# Only a fresh press can trigger, and only if BOTH keys are still down
	# and were pressed within the window of each other.
	if (forward_pressed or backward_pressed) \
			and Input.is_action_pressed("move_forward") \
			and Input.is_action_pressed("move_backward") \
			and absf(_forward_age - _backward_age) <= press_window + _TIME_EPSILON \
			and _can_start():
		_progress = 0.0

	if is_turning():
		_advance(delta)


# Every state that forbids starting a turn. Ground and normal air are allowed.
func _can_start() -> bool:
	return not is_turning() \
			and not player.crouch.crouching \
			and not player.slide.sliding \
			and not player.dash.is_dashing() \
			and not player.roll.is_rolling() \
			and not (player.ledge_hang and player.ledge_hang.is_hanging())


# Applies this tick's slice of the 180.
func _advance(delta: float) -> void:
	# The roll and the ledge hang take over rotation, so drop the turn.
	# Crouching or dashing mid-turn lets it finish, to avoid odd angles.
	if player.roll.is_rolling() \
			or (player.ledge_hang and player.ledge_hang.is_hanging()):
		_progress = 1.0
		return

	var before := smoothstep(0.0, 1.0, _progress)
	_progress = minf(_progress + delta / turn_duration, 1.0)
	# Rotate by the DIFFERENCE, so mouse look still works during the turn
	# and the steps always add up to exactly 180 degrees.
	var step := PI * (smoothstep(0.0, 1.0, _progress) - before)

	player.look.turn_yaw(step)
	player.body_turn.follow(body_follow_speed)


## Debug overlay data. True while the 180 turn is playing.
func debug_info() -> Dictionary:
	return {
		"turning": is_turning(),
	}


func debug_hints() -> Dictionary:
	return {
		"turning": "The 180 turn is playing.",
	}
