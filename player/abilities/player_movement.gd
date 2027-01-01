class_name PlayerMovement
extends PlayerAbility
## Ordinary walking, running and air steering (the fallback driver).

@export_group("Ground")
@export var move_speed: float = 5.0            # walking top speed
@export var run_speed: float = 10.0            # running top speed (after a dash)
@export var run_stop_grace: float = 0.15       # no input this long ends the run
@export var ground_accel: float = 80.0
@export var friction: float = 60.0             # braking with no keys held
@export var overspeed_friction: float = 20.0   # how fast extra speed wears off

@export_group("Air")
@export var air_accel: float = 30.0
@export var gravity_scale: float = 2.0         # multiplies project gravity

@export_group("Direction speed")
@export var strafe_multiplier: float = 1.15
@export var diagonal_multiplier: float = 1.3         # forward + sideways
@export var back_diagonal_multiplier: float = 0.75
@export var backward_multiplier: float = 0.5

## True from a dash until the direction keys are released.
var running: bool = false

var _no_input_time: float = 0.0
# Movement actions that are currently ignored for steering.
# An action leaves this list when its key is released, or on landing.
var _blocked_actions: Array[StringName] = []

# Releases blocked keys, then ends the run if no direction has been held.
func physics_update(delta: float) -> void:
	# Must run before the early return below, which skips while keys are held.
	_update_blocked_actions()

	# The run logic reads the RAW input: a blocked key is still being held,
	# so it shouldn't end the run.
	if player.input_vector() != Vector2.ZERO:
		_no_input_time = 0.0
		return
	_no_input_time += delta
	if _no_input_time > run_stop_grace and not player.dash.is_dashing() \
			and not player.slide.sliding:
		running = false


## Ignores every movement key held right now, for steering only.
## Each one works again as soon as it is released and pressed again.
## Any ability can call this (the flip jump does).
func block_held_keys() -> void:
	for action: StringName in [&"move_left", &"move_right",
			&"move_forward", &"move_backward"]:
		if Input.is_action_pressed(action) and not _blocked_actions.has(action):
			_blocked_actions.append(action)


# Forgets blocked keys that were released. Landing forgets all of them.
func _update_blocked_actions() -> void:
	if player.is_on_floor():
		_blocked_actions.clear()
		return
	# filter() keeps only the actions that are still held down.
	_blocked_actions = _blocked_actions.filter(
			func(action: StringName) -> bool: return Input.is_action_pressed(action))


# The movement keys as a 2D vector, leaving out the blocked ones.
func _steering_vector() -> Vector2:
	# Normal case: use the usual input, which handles analog deadzones.
	if _blocked_actions.is_empty():
		return player.input_vector()

	# Otherwise build it key by key, counting a blocked key as not pressed.
	var strength := func(action: StringName) -> float:
		return 0.0 if _blocked_actions.has(action) else Input.get_action_strength(action)

	return Vector2(
			strength.call(&"move_right") - strength.call(&"move_left"),
			strength.call(&"move_backward") - strength.call(&"move_forward")
	).limit_length(1.0)   # diagonals must not be stronger than straight


# Adds to the current sideways velocity instead of replacing it. Input can
# never push past the current speed or the top speed: no bunny-hop gain.
func drive(delta: float) -> bool:
	# A dash sets the velocity itself, so leave it alone.
	if player.dash.is_dashing():
		return true

		# Drop blocked keys first, then turn what is left into a world direction.
	var keys := _steering_vector()
	var wanted := player.heading() * Vector3(keys.x, 0.0, keys.y)
	# The wall jump may still strip input that pushes into the kicked wall.
	var wish := player.wall_jump.filter_input(wanted)
	var flat := Vector3(player.velocity.x, 0.0, player.velocity.z)
	var factor := player.wall_jump.steering_factor(delta)
	var top := top_speed(wish)
	var on_floor := player.is_on_floor()

	# On the ground, wear down any speed above the top speed.
	if on_floor and flat.length() > top:
		flat = flat.limit_length(move_toward(flat.length(), top, overspeed_friction * delta))

	var limit := maxf(flat.length(), top)
	if wish != Vector3.ZERO:
		var accel := ground_accel if on_floor else air_accel
		flat = flat.move_toward(wish * limit, accel * factor * delta)
	elif on_floor:
		flat = flat.move_toward(Vector3.ZERO, friction * delta)   # brake

	player.velocity.x = flat.x
	player.velocity.z = flat.z
	return true


## Top speed for a world direction, walking, running or crouching.
func top_speed(world_dir: Vector3) -> float:
	var base := run_speed if running else move_speed
	# Crouch-walking is slow. In the air you keep your usual speed.
	if player.crouch.crouching and not player.slide.sliding and player.is_on_floor():
				# Half-raised under a roof: blend from crouch speed up to walking speed.
		base = lerpf(player.crouch.crouch_speed, move_speed, player.crouch.raise_amount())
	return base * direction_multiplier(world_dir)


## Speed factor for a direction relative to facing, blended for analog sticks.
func direction_multiplier(world_dir: Vector3) -> float:
	if world_dir == Vector3.ZERO:
		return 1.0
	var local := player.heading().inverse() * world_dir
	# 0 = forward, 90 = sideways, 180 = backward. (-z is forward.)
	var angle := rad_to_deg(atan2(absf(local.x), -local.z))

	# One value every 45 degrees.
	var steps: Array[float] = [1.0, diagonal_multiplier, strafe_multiplier,
			back_diagonal_multiplier, backward_multiplier]
	var at := clampf(angle / 45.0, 0.0, 4.0)
	var index := mini(int(at), 3)
	return lerpf(steps[index], steps[index + 1], at - index)


## Debug overlay data. Running state and the top speed for the direction being held.
func debug_info() -> Dictionary:
	return {
		"running": running,
		"top speed": "%.1f" % top_speed(player.input_direction()),
	}


func debug_hints() -> Dictionary:
	return {
		"running": "Running speed is active.",
		"top speed": "Top speed for the direction held, in m/s.",
	}
