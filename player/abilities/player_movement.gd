class_name PlayerMovement
extends PlayerAbility
## Ordinary walking, running and air steering (the fallback driver).

@export_group("Ground")
## Walking top speed in m/s. Example: 5 is a brisk jog, 7 feels arcade fast.
@export var move_speed: float = 5.0
## Running top speed in m/s, reached after a dash. Example: 10 is twice walking.
@export var run_speed: float = 10.0
## Seconds without direction keys before the run ends. Example: 0.15 lets you
## swap from W to S without dropping back to walking.
@export var run_stop_grace: float = 0.15
## How fast you reach top speed, in m/s per second. Example: 80 reaches a
## 10 m/s run in 0.125 s; 20 would take half a second and feel heavy.
@export var ground_accel: float = 80.0
## Braking when walking with no keys held, in m/s per second. Example: 60 stops
## a 5 m/s walk almost instantly.
@export var friction: float = 60.0
## How fast speed above the top speed wears off. Example: 20 takes a 15 m/s
## burst down to a 10 m/s run in a quarter of a second.
@export var overspeed_friction: float = 20.0

@export_group("Inertia")
## Metres you slide after letting go at full run speed. Walking never slides.
## Example: 1.5 is a short skid, 0 turns it off, 3 feels icy.
@export_range(0.0, 5.0, 0.05, "or_greater") var run_stop_distance: float = 1.5
## Braking while crouched with no keys held, in m/s per second. Example: 200
## kills a 10 m/s skid in 0.05 s; 60 would feel like a normal stop.
@export var crouch_brake: float = 200.0

## How fast momentum wears off after a hard landing, in m/s per second.
## Example: 12 carries a 10 m/s landing about 4 m, 60 stops almost at once.
@export var landing_brake: float = 12.0

@export_group("Air")
## Steering strength in mid-air, in m/s per second. Example: 30 allows gentle
## corrections; 80 steers like on the ground.
@export var air_accel: float = 30.0
## Multiplies the project gravity. Example: 2 falls twice as fast, less floaty.
@export var gravity_scale: float = 2.0

@export_group("Direction speed")
## Speed factor sideways. Example: 1.15 makes strafing 15% faster than forward.
@export var strafe_multiplier: float = 1.15
## Speed factor forward + sideways. Example: 1.3 rewards diagonal movement.
@export var diagonal_multiplier: float = 1.3
## Speed factor backward + sideways. Example: 0.75 is three quarters speed.
@export var back_diagonal_multiplier: float = 0.75
## Speed factor straight back. Example: 0.5 is half speed.
@export var backward_multiplier: float = 0.5

## True from a dash until the direction keys are released.
var running: bool = false

var _no_input_time: float = 0.0
# True while skidding to a stop after a run. It has to be remembered, because
# "running" switches off (after the grace time) before the skid is over.
var _coasting: bool = false
# Movement actions that are currently ignored for steering.
# An action leaves this list when its key is released, or on a new landing.
var _blocked_actions: Array[StringName] = []
# True after a hard landing, while leftover momentum wears off by itself.
var _stumbling: bool = false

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
## The flip jump and hard landings use this.
func block_held_keys() -> void:
	for action: StringName in [&"move_left", &"move_right",
			&"move_forward", &"move_backward"]:
		if Input.is_action_pressed(action) and not _blocked_actions.has(action):
			_blocked_actions.append(action)


## On every touchdown: old blocks are forgotten, and a hard landing drops the
## current input. Runs after the Roll and Crouch nodes, so their results count.
func landed(fall_speed: float) -> void:
	_blocked_actions.clear()
	# Rolling keeps control, and catching a ledge isn't a fall.
	if player.roll.is_rolling() or player.ledge_hang.is_hanging():
		return
	if fall_speed < player.crouch.hard_fall_speed and not player.crouch.full_impact:
		return
	# Held keys do nothing until released and pressed again. Velocity is left
	# alone, so the momentum carries on.
	block_held_keys()
	_stumbling = true
	print("Hard landing at %.1f m/s: held direction input dropped." % fall_speed)


## The movement keys as steering sees them, with blocked keys removed.
## Use this for anything that shows the direction.
func move_keys() -> Vector2:
	return _steering_vector()


# Forgets blocked keys that were released. Landing forgets all of them.
func _update_blocked_actions() -> void:
	# Landing clears the list in landed(), not here, because a hard landing
	# blocks keys while already on the floor.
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

	# The stumble is over once you steer again, stop or leave the floor.
	if not on_floor or wish != Vector3.ZERO or flat.is_zero_approx():
		_stumbling = false

	# A skid starts when the keys are released during a run, and lasts until
	# you steer again, stop, leave the floor or crouch.
	if not on_floor or wish != Vector3.ZERO or player.crouch.crouching \
			or flat.is_zero_approx():
		_coasting = false
	elif running and run_stop_distance > 0.0:
		_coasting = true

	# On the ground, wear down any speed above the top speed. Not during a skid,
	# which does its own braking (top is already walking speed by then).
	if on_floor and flat.length() > top and not _coasting and not _stumbling:
		flat = flat.limit_length(move_toward(flat.length(), top, overspeed_friction * delta))

	var limit := maxf(flat.length(), top)
	if wish != Vector3.ZERO:
		var accel := ground_accel if on_floor else air_accel
		flat = flat.move_toward(wish * limit, accel * factor * delta)
	elif on_floor:
		var brake := friction
		if _stumbling:
			brake = landing_brake   # gentle, even when crouched
		elif player.crouch.crouching:
			brake = crouch_brake
		elif _coasting:
			# From v² = 2·a·d: this braking covers run_stop_distance from run speed.
			brake = run_speed * run_speed / (2.0 * run_stop_distance)
		flat = flat.move_toward(Vector3.ZERO, brake * delta)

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
