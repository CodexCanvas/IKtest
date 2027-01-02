class_name PlayerRoll
extends PlayerAbility
## What happens on landing: a timed crouch rolls, otherwise hard falls hurt.

@export var safe_fall_speed: float = 18.0     # landing faster than this hurts
@export var damage_per_speed: float = 5.0     # damage per m/s above the safe speed
## A timed crouch rolls when landing at least this fast, in m/s.
## Example: 0 rolls from any height, 14 only after big drops.
@export var roll_min_speed: float = 0.0
@export var roll_window: float = 0.25         # press crouch this long before landing
@export var roll_retry_time: float = 0.5      # presses closer than this don't count
@export var roll_duration: float = 0.45       # seconds the somersault takes
## Seconds spent turning to face your movement before the somersault.
## Example: 0.1 is a quick snap, 0 turns instantly.
@export_range(0.0, 0.5, 0.01) var turn_time: float = 0.1
@export var roll_spins_view: bool = true      # false = roll without turning the camera

## Heading of the body during the roll (mouse look can change it).
var yaw: float = 0.0

var _armed_left: float = 0.0           # time left for a press to count as a roll
var _since_crouch_press: float = 10.0
var _roll_left: float = 0.0            # above 0 = rolling
var _direction: Vector3 = Vector3.ZERO
var _turn_angle: float = 0.0     # total turn toward the roll direction, radians
var _turn_elapsed: float = 0.0   # time already spent turning


func _init() -> void:
	drive_priority = 30   # a roll overrides every other kind of steering


func is_rolling() -> bool:
	return _roll_left > 0.0


# Time crouch presses, so a landing knows whether a roll was asked for.
func physics_update(delta: float) -> void:
	_armed_left -= delta
	_since_crouch_press += delta
	if Input.is_action_just_pressed("crouch") and not player.is_on_floor():
		if _since_crouch_press >= roll_retry_time:   # no mashing
			_armed_left = roll_window
		_since_crouch_press = 0.0


func landed(fall_speed: float) -> void:
	if _armed_left > 0.0 and fall_speed >= roll_min_speed:
		_start()
	elif fall_speed > safe_fall_speed:
		var damage := (fall_speed - safe_fall_speed) * damage_per_speed
		player.fall_damage_taken.emit(damage)
		print("Hard landing: %.0f damage (fell at %.1f m/s)" % [damage, fall_speed])
	_armed_left = 0.0


func _start() -> void:
	# Roll where you are actually MOVING, whatever keys are held. With hardly
	# any sideways movement, roll where you are looking.
	var heading := player.heading()
	var moving := Vector3(player.velocity.x, 0.0, player.velocity.z)
	_direction = moving.normalized() if moving.length() > 0.5 else -heading.z
	yaw = atan2(heading.z.x, heading.z.z)
	# How far to turn so that "forward" points along the roll. A body's +z is
	# its back, hence the minus signs.
	_turn_angle = angle_difference(yaw, atan2(-_direction.x, -_direction.z))
	_turn_elapsed = 0.0

	# Keep looking where you were, but start from an upright body.
	var pitch := player.look.view_pitch()
	player.look.stop_levelling()
	player.center_head_yaw()   # the root carries the heading during the roll
	player.set_body_around_middle(Basis(Vector3.UP, yaw))
	player.head_pitch.rotation.x = pitch

	player.crouch.force_crouch()
	player.dash.end()
	player.slide.stop()
	_roll_left = turn_time + roll_duration
	print("Roll! No fall damage.")


# Carries you forward and somersaults the body around its middle.
func drive(delta: float) -> bool:
	if not is_rolling():
		return false

	player.velocity.x = _direction.x * player.movement.run_speed
	player.velocity.z = _direction.z * player.movement.run_speed

	_roll_left = maxf(_roll_left - delta, 0.0)

	# Phase 1: turn. Only this tick's share is ADDED to yaw, so mouse movement
	# made during the turn isn't overwritten.
	if _turn_elapsed < turn_time or _turn_angle != 0.0:
		var before := _turn_share(_turn_elapsed)
		_turn_elapsed += delta
		var after := _turn_share(_turn_elapsed)
		yaw += _turn_angle * (after - before)
		if after >= 1.0:
			_turn_angle = 0.0

	# Phase 2: somersault. Stays at 0 while still turning.
	var progress := clampf(1.0 - _roll_left / roll_duration, 0.0, 1.0)

	# One full forward turn, ending exactly upright.
	var body := Basis(Vector3.UP, yaw)
	if roll_spins_view and _roll_left > 0.0:
		body = body * Basis(Vector3.RIGHT, -TAU * smoothstep(0.0, 1.0, progress))
	player.set_body_around_middle(body)

	if _roll_left <= 0.0:
		# Carry on running if a direction is still held.
		player.movement.running = player.input_direction() != Vector3.ZERO
	return true


# How much of the turn is done (0 to 1) after "elapsed" seconds, eased.
func _turn_share(elapsed: float) -> float:
	if turn_time <= 0.0:
		return 1.0 if elapsed > 0.0 else 0.0
	return smoothstep(0.0, 1.0, elapsed / turn_time)


## Debug overlay data. "armed" = a crouch press is still waiting for the touchdown.
func debug_info() -> Dictionary:
	return {
		"rolling": is_rolling(),
		"armed": _armed_left > 0.0,
	}


func debug_hints() -> Dictionary:
	return {
		"rolling": "A landing roll is playing.",
		"armed": "A crouch press is waiting for the touchdown.",
	}
