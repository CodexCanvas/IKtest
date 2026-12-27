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


# The run ends after no direction has been held for a short moment.
func physics_update(delta: float) -> void:
	if player.input_vector() != Vector2.ZERO:
		_no_input_time = 0.0
		return
	_no_input_time += delta
	if _no_input_time > run_stop_grace and not player.dash.is_dashing() \
			and not player.slide.sliding:
		running = false


# Adds to the current sideways velocity instead of replacing it. Input can
# never push past the current speed or the top speed: no bunny-hop gain.
func drive(delta: float) -> bool:
	# A dash sets the velocity itself, so leave it alone.
	if player.dash.is_dashing():
		return true

	var wish := player.wall_jump.filter_input(player.input_direction())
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
		base = player.crouch.crouch_speed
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
