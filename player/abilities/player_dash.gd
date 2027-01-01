class_name PlayerDash
extends PlayerAbility
## A short flat burst that also starts a run.
## Each of the 8 key directions has its own cooldown.

@export var dash_speed: float = 30.0
@export var dash_duration: float = 0.15    # 30 x 0.15 = 4.5 m
@export var dash_cooldown: float = 0.6     # per direction, counted from the start
@export var max_air_dashes: int = 0        # 0 = ground only

var _left: float = 0.0                     # above 0 = dashing
var _direction: Vector3 = Vector3.ZERO     # world direction of the current dash
var _air_left: int = 0                     # air dashes still available
# True from a fresh dash press until it is spent on a dash or released.
# This is what allows "Shift, then direction" without repeat dashing.
var _armed: bool = false

# Time left before each direction can be used again.
# Key = direction number 0..7 (see _sector), value = seconds.
var _cooldowns: Dictionary[int, float] = {}


func _init() -> void:
	drive_priority = 10   # a dash overrides ordinary steering


func is_dashing() -> bool:
	return _left > 0.0


func suspends_gravity() -> bool:
	return is_dashing()   # dashes travel straight


func refill() -> void:
	_air_left = max_air_dashes


func physics_update(delta: float) -> void:
	# Count down every direction's cooldown.
	for sector in _cooldowns:
		_cooldowns[sector] -= delta

	var on_floor := player.is_on_floor()
	if on_floor:
		refill()

		# A fresh press loads one dash; letting go of the button discards it.
	if Input.is_action_just_pressed("dash"):
		_armed = true
	elif not Input.is_action_pressed("dash"):
		_armed = false

	# Try on the press itself, or when a direction is tapped while still loaded.
	if _armed and (Input.is_action_just_pressed("dash") or _direction_just_pressed()):
		# A successful dash uses up the press. A refused one keeps it loaded.
		if _try_start(on_floor):
			_armed = false

	# While dashing, hold a fixed flat velocity and count down.
	if _left > 0.0:
		player.velocity = _direction * dash_speed
		_left -= delta
		if _left <= 0.0:
			end()


## Stops a dash and drops to running speed. Does nothing if not dashing.
func end() -> void:
	if _direction == Vector3.ZERO:
		return
	var exit_speed := player.movement.run_speed * player.movement.direction_multiplier(_direction)
	player.velocity.x = _direction.x * exit_speed
	player.velocity.z = _direction.z * exit_speed
	_left = 0.0
	_direction = Vector3.ZERO


# Starts a dash if allowed, and returns true if it did.
# A refused attempt costs nothing.
func _try_start(on_floor: bool) -> bool:
	var keys := player.input_vector()
	if keys == Vector2.ZERO:   # no accidental lunges
		return false
	# The current dash must finish first, and no dashing during a roll.
	if is_dashing() or player.roll.is_rolling():
		return false
	if on_floor and player.crouch.crouching:   # not while crouched or sliding
		return false
	if not on_floor and _air_left <= 0:
		return false

	# Is this particular direction still cooling down?
	var sector := _sector(keys)
	if _cooldowns.get(sector, 0.0) > 0.0:
		return false

	# All checks passed: start the dash.
	_direction = (player.heading() * Vector3(keys.x, 0.0, keys.y)).normalized()
	_left = dash_duration
	_cooldowns[sector] = dash_cooldown
	player.movement.running = true
	player.wall_jump.release_block()
	if not on_floor:
		_air_left -= 1
	return true


# True on the tick any movement key is first pressed.
func _direction_just_pressed() -> bool:
	for action: StringName in [&"move_left", &"move_right",
			&"move_forward", &"move_backward"]:
		if Input.is_action_just_pressed(action):
			return true
	return false

# Turns the pressed keys into one of 8 directions, relative to the player.
# 0 = right, 2 = back, 4 = left, 6 = forward; odd numbers are the diagonals.
# Analog sticks snap to the nearest one.
func _sector(keys: Vector2) -> int:
	return posmod(roundi(keys.angle() / (PI / 4.0)), 8)


## Debug overlay data. "cooling" counts the directions still on cooldown.
func debug_info() -> Dictionary:
	return {
		"dashing": is_dashing(),
		"armed": _armed,
		"cooling": _cooldowns.values().filter(func(t): return t > 0.0).size(),
	}


func debug_hints() -> Dictionary:
	return {
		"dashing": "A dash is in progress.",
		"armed": "Shift is held and has not been used yet.",
		"cooling": "Directions still on cooldown.",
	}
