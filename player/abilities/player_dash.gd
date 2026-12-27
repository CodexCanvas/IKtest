class_name PlayerDash
extends PlayerAbility
## A short flat burst that also starts a run.

@export var dash_speed: float = 30.0
@export var dash_duration: float = 0.15    # 30 x 0.15 = 4.5 m
@export var dash_cooldown: float = 0.6     # counted from the start of a dash
@export var max_air_dashes: int = 1        # 0 = ground only

var _left: float = 0.0                     # above 0 = dashing
var _direction: Vector3 = Vector3.ZERO
var _cooldown_left: float = 0.0
var _air_left: int = 0                     # air dashes still available


func _init() -> void:
	drive_priority = 10


func is_dashing() -> bool:
	return _left > 0.0


func suspends_gravity() -> bool:
	return is_dashing()   # air dashes travel straight


func refill() -> void:
	_air_left = max_air_dashes


func physics_update(delta: float) -> void:
	_cooldown_left -= delta
	var on_floor := player.is_on_floor()
	if on_floor:
		refill()

	if _dash_requested() and _can_dash(on_floor):
		var keys := player.input_vector()
		_direction = (player.heading() * Vector3(keys.x, 0.0, keys.y)).normalized()
		_left = dash_duration
		_cooldown_left = dash_cooldown
		player.movement.running = true
		player.wall_jump.release_block()
		if not on_floor:
			_air_left -= 1

	# While dashing, hold a fixed flat velocity and count down.
	if _left > 0.0:
		player.velocity = _direction * dash_speed
		_left -= delta
		if _left <= 0.0:
			end()


# Either order works: press dash while moving, or hold dash and tap a direction.
func _dash_requested() -> bool:
	if Input.is_action_just_pressed("dash"):
		return true
	if not Input.is_action_pressed("dash"):
		return false
	# Dash is held: any freshly pressed direction triggers it.
	for action in ["move_left", "move_right", "move_forward", "move_backward"]:
		if Input.is_action_just_pressed(action):
			return true
	return false


# A refused press costs nothing: no cooldown and no air dash used.
func _can_dash(on_floor: bool) -> bool:
	if _cooldown_left > 0.0 or player.roll.is_rolling():
		return false
	if player.input_vector() == Vector2.ZERO:   # no accidental lunges
		return false
	if on_floor:
		return not player.crouch.crouching      # not while crouched or sliding
	return _air_left > 0


## Stops a dash and drops to running speed. Does nothing if not dashing.
func end() -> void:
	if _direction == Vector3.ZERO:
		return
	var exit_speed := player.movement.run_speed * player.movement.direction_multiplier(_direction)
	player.velocity.x = _direction.x * exit_speed
	player.velocity.z = _direction.z * exit_speed
	_left = 0.0
	_direction = Vector3.ZERO
