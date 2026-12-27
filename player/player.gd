class_name Player
extends CharacterBody3D
## First person player: movement, mouse look, test attacks and pause.


# A tiny helper node that lives inside this script, so the scene doesn't change.
# It is the ONLY part that keeps running while the game is paused, which lets
# Esc unpause without forcing the whole player (and its children) to run too.
class PauseListener extends Node:
	signal pause_pressed

	func _input(event: InputEvent) -> void:
		if event.is_action_pressed("ui_cancel"):
			pause_pressed.emit()
			get_viewport().set_input_as_handled()


# Sent on a hard landing without a roll. Connect your health system to this later.
signal fall_damage_taken(amount: float)


# --- Tuning values (editable in the Inspector) ---
@export_group("Ground movement")
@export var move_speed: float = 10.0           # walking top speed, metres per second
@export var run_speed: float = 15.0            # top speed while running (after a dash)
@export var run_stop_grace: float = 0.15       # seconds with no direction held before running ends
@export var ground_accel: float = 80.0         # how fast we reach top speed or turn
@export var friction: float = 60.0             # how fast we stop with no keys held
@export var overspeed_friction: float = 20.0   # how fast extra speed (dash, knockback) wears off

@export_group("Direction speed")
# Each value multiplies both walking and running speed. 1.0 = forward speed.
@export var strafe_multiplier: float = 1.15          # straight left or right
@export var diagonal_multiplier: float = 1.3         # forward + left or right (fastest)
@export var back_diagonal_multiplier: float = 0.75   # backward + left or right
@export var backward_multiplier: float = 0.5         # straight backward

@export_group("Air movement")
@export var air_accel: float = 30.0            # steering strength while airborne
@export var jump_velocity: float = 9.0         # upward speed at the moment of jumping
@export var gravity_scale: float = 3.0         # multiplies the project's gravity (9.8)

@export_group("Jump feel")
@export var max_air_jumps: int = 0             # 1 = double jump, 0 = no extra jumps
@export var air_jump_velocity: float = 7.5     # upward speed of the double jump
@export var coyote_time: float = 0.1           # seconds you can still jump after leaving a ledge
@export var jump_buffer_time: float = 0.12     # seconds an early jump press is remembered

@export_group("Flip jump")
@export var flip_angle: float = 170.0          # degrees of flip needed (a bit under 180 to be fair)
@export var flip_window: float = 0.5           # the flip must happen within this many seconds
@export var flip_jump_velocity: float = 9.0    # upward speed given, same as a normal jump
@export var flip_min_rise: float = 0.0         # you must be rising faster than this (negative = leniency)

@export_group("Wall jump")
@export var wall_jump_up: float = 9.0          # upward speed of a wall jump
@export var wall_jump_push: float = 8.0        # speed away from the wall
@export var wall_reach: float = 0.2            # how close to a wall you must be, in metres
@export var wall_jump_lock: float = 0.15       # seconds of weak steering after the kick
@export var block_same_wall: bool = true       # stops climbing one wall by jumping repeatedly

@export_group("Dash")
@export var dash_speed: float = 30.0           # speed during the burst
@export var dash_duration: float = 0.15        # seconds the burst lasts (30 x 0.15 = 4.5 m)
@export var dash_cooldown: float = 0.6         # seconds between dashes, counted from the start
@export var max_air_dashes: int = 1            # dashes per airtime; 0 = ground only

@export_group("Crouch")
@export var crouch_height: float = 1.2         # capsule height while crouched, in metres
@export var crouch_speed: float = 3.0          # top speed while crouch-walking
@export var crouch_transition: float = 6.0     # how fast the view moves down and up, metres per second

@export var crouch_bump: float = 0.8           # extra upward speed, only if you're still rising
@export var air_level_time: float = 0.25       # seconds to reorient from fully upside down in mid-air

@export_group("Slide")
@export var slide_min_speed: float = 6.0       # running at least this fast turns a crouch into a slide
@export var slide_friction: float = 6.0        # speed lost each second on flat ground
@export var slide_slope_strength: float = 1.5  # how much slopes speed you up or slow you down
@export var slide_max_speed: float = 20.0      # limit, so long ramps can't go on building speed
@export var slide_steering: float = 1.0        # how sharply you can bend a slide (radians per second)

@export_group("Falling and rolling")
@export var safe_fall_speed: float = 18.0      # landing faster than this hurts (about 8 m of fall)
@export var damage_per_speed: float = 5.0      # damage for each m/s above the safe speed
@export var roll_min_speed: float = 14.0       # a timed crouch rolls above this (about 5 m of fall)
@export var roll_window: float = 0.25          # press crouch this long before landing, or sooner to it
@export var roll_retry_time: float = 0.5       # pressing again within this doesn't count (no mashing)
@export var roll_duration: float = 0.45        # seconds the roll takes
@export var roll_spins_view: bool = true       # false = roll without turning the camera over

@export_group("Camera")
@export var mouse_sens: float = 0.3            # degrees turned per pixel of mouse movement
@export var max_look_angle: float = 89.0       # degrees; up/down limit while on the ground
@export var level_out_time: float = 0.6        # seconds to roll upright from fully upside down

# --- Wall jump state ---
var _last_wall_normal: Vector3 = Vector3.ZERO  # which way the last kicked wall faced
var _lock_left: float = 0.0                    # time left of weak steering

var _blocked_wall: Vector3 = Vector3.ZERO      # input toward this kicked wall is ignored

# --- Dash and run state ---
var _dash_left: float = 0.0               # time left in the current dash (above 0 = dashing)
var _dash_dir: Vector3 = Vector3.ZERO     # direction of the current dash
var _cooldown_left: float = 0.0           # time until the next dash is allowed
var _air_dashes_left: int = 0             # mid-air dashes still available
var _running: bool = false                # true from a dash until the direction is released
var _no_input_time: float = 0.0           # how long no direction has been held

# --- Flip jump state ---
var _flip_used: bool = false                # only one flip jump per airtime
var _pitch_this_tick: float = 0.0           # mid-air up/down turning since the last physics tick
var _pitch_history: Array[float] = []       # the same, for each recent tick

# --- Levelling state (rolling upright after landing) ---
var _levelling: bool = false
var _level_from: Quaternion          # view rotation when we landed
var _level_pitch_from: float = 0.0   # head tilt when we landed
var _level_yaw: float = 0.0          # heading we will end up facing
var _level_pitch: float = 0.0        # head tilt we will end up with
var _level_progress: float = 0.0     # 0 = just landed, 1 = upright
var _level_duration: float = 0.0     # seconds this particular roll takes

# --- Crouch and slide state ---
var _crouching: bool = false       # true while the capsule is short (includes sliding)
var _sliding: bool = false
var _tucked: bool = false          # mid-air crouch: capsule shrunk around its middle
var _bump_used: bool = false       # only one crouch bump per airtime
var _air_levelling: bool = false   # crouch asked for a mid-air reorient
var _was_on_floor: bool = true     # floor state last tick, to notice landings
var _stand_height: float = 2.0     # read from the scene in _ready()
var _stand_head_y: float = 0.0     # standing height of the head
var _stand_arms_y: float = 0.0     # standing height of the arms

# --- Roll state ---
var _roll_armed_left: float = 0.0   # time left for a crouch press to turn a landing into a roll
var _since_crouch_press: float = 10.0
var _roll_left: float = 0.0         # time left in the current roll (above 0 = rolling)
var _roll_yaw: float = 0.0          # heading of the body during the roll
var _roll_dir: Vector3 = Vector3.ZERO

# --- Node references ---
# The debug overlay reads both of these, so keep the names.
@onready var head: Node3D = $Head
@onready var animation_player: AnimationPlayer = $view_model/AnimationPlayer
@onready var collision: CollisionShape3D = $CollisionShape3D
# Middle of the capsule, measured from the feet. The body flips around this point.
@onready var _middle: Vector3 = collision.position
@onready var view_model: Node3D = $view_model
@onready var _capsule_mesh: Node3D = get_node_or_null("CollisionShape3D/MeshInstance3D")


# --- Jump state (changes while playing) ---
var _air_jumps_left: int = 0      # double jumps still available
var _coyote_left: float = 0.0     # time left to do a "ground" jump after leaving the floor
var _buffer_left: float = 0.0     # time left before an early jump press is forgotten


func _ready() -> void:
	# Give this player its own copy of the capsule, so shrinking it affects nothing else.
	collision.shape = collision.shape.duplicate()
	_stand_height = (collision.shape as CapsuleShape3D).height
	_stand_head_y = head.position.y
	_stand_arms_y = view_model.position.y
	# Stick to the floor when going fast down ramps instead of skipping off them.
	floor_snap_length = 0.5

	# Create the pause helper and tell it to ignore the pause state.
	var listener := PauseListener.new()
	listener.process_mode = Node.PROCESS_MODE_ALWAYS
	listener.pause_pressed.connect(_toggle_pause)
	add_child(listener)

	# Hide the cursor and lock it to the window for mouse look.
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


# Not called while paused, so no pause check is needed here.
func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		# screen_relative is the raw mouse movement, unaffected by window stretching.
		var yaw := deg_to_rad(-event.screen_relative.x * mouse_sens)
		var pitch := deg_to_rad(-event.screen_relative.y * mouse_sens)
		var limit := deg_to_rad(max_look_angle)

		if _roll_left > 0.0:
			# Mid-roll: you can still look around; the roll keeps its direction.
			_roll_yaw += yaw
			head.rotation.x = clampf(head.rotation.x + pitch, -limit, limit)
		elif _levelling:
			# Still rolling upright: steer where the roll will finish.
			_level_yaw += yaw
			_level_pitch = clampf(_level_pitch + pitch, -limit, limit)
		elif is_on_floor():
			rotate_y(yaw)            # turn body left/right
			head.rotate_x(pitch)     # tilt head up/down
			head.rotation.x = clampf(head.rotation.x, -limit, limit)
			_keep_capsule_upright()
		else:
			# Airborne: turn the whole body around its own axes, with no limit,
			# so you can loop right over and upside down.
			_rotate_around_middle(global_basis.y.normalized(), yaw)
			_rotate_around_middle(global_basis.x.normalized(), pitch)
			_pitch_this_tick += pitch   # remembered for the flip jump


# Not called while paused either.
func _physics_process(delta: float) -> void:
	_apply_gravity(delta)
	_handle_crouch(delta)
	_handle_jump(delta)
	_handle_dash(delta)
	_handle_flip_jump()
	# A dash takes full control of the velocity, so skip normal steering during it.
	if _roll_left > 0.0:
		_apply_roll(delta)
	elif _sliding:
		_apply_slide(delta)
	elif _dash_left <= 0.0:
		_apply_horizontal_movement(delta)
	# Note how fast we're falling before the floor stops us.
	var was_airborne := not is_on_floor()
	var fall_speed := -velocity.y
	move_and_slide()   # move the body, sliding along walls and floors
	if was_airborne and is_on_floor():
		_land(fall_speed)
	_update_levelling(delta)
	_handle_attacks()


func _apply_gravity(delta: float) -> void:
	# No gravity during a dash, so air dashes travel in a straight line.
	if not is_on_floor() and _dash_left <= 0.0:
		velocity += get_gravity() * gravity_scale * delta


func _handle_jump(delta: float) -> void:
	if _roll_left > 0.0:
		return   # finish the roll first
	# Standing on the floor refills everything; in the air the grace time runs out.
	if is_on_floor():
		_coyote_left = coyote_time
		_air_jumps_left = max_air_jumps
		_last_wall_normal = Vector3.ZERO   # touching ground makes every wall usable again
	else:
		_coyote_left -= delta

	# Remember a jump press for a moment, in case we are just about to land.
	var pressed := Input.is_action_just_pressed("jump")
	if pressed:
		_buffer_left = jump_buffer_time
	else:
		_buffer_left -= delta

	# No recent press, nothing to do.
	if _buffer_left <= 0.0:
		return

	if _coyote_left > 0.0:
		# Normal jump: on the floor, or only just off a ledge.
		_end_dash()          # jumping cuts a dash short, without keeping dash speed
		_end_slide_for_jump()
		velocity.y = jump_velocity
		_coyote_left = 0.0   # used up, so it can't trigger twice
		_buffer_left = 0.0
	elif _try_wall_jump():
		# Wall jump: the function has already changed the velocity.
		_buffer_left = 0.0
	elif pressed and _air_jumps_left > 0:
		# Double jump: needs a fresh press. It replaces any falling speed.
		_end_dash()
		velocity.y = air_jump_velocity
		_air_jumps_left -= 1
		_buffer_left = 0.0


# A quick half flip, forwards or backwards, while still rising gives a second push.
func _handle_flip_jump() -> void:
	# Landing gives the flip jump back and forgets any turning.
	if is_on_floor():
		_flip_used = false
		_pitch_history.clear()
		_pitch_this_tick = 0.0
		return

	# Keep only the turning from the last "flip_window" seconds.
	_pitch_history.append(_pitch_this_tick)
	_pitch_this_tick = 0.0
	var max_ticks := int(flip_window * Engine.physics_ticks_per_second)
	while _pitch_history.size() > max_ticks:
		_pitch_history.pop_front()

	# Add it up. Up and down movements cancel, so wiggling doesn't count.
	var turned := 0.0
	for amount in _pitch_history:
		turned += amount

	if absf(turned) < deg_to_rad(flip_angle):
		return

	# The flip is complete. Start counting afresh, whether or not it pays off.
	_pitch_history.clear()

	# Nothing happens if already used, falling, or in the middle of a dash.
	if _flip_used or velocity.y <= flip_min_rise or _dash_left > 0.0:
		return

	velocity.y = flip_jump_velocity
	_flip_used = true


# Looks for a wall around the player. Returns the direction pointing away from
# it, or Vector3.ZERO if there is no usable wall. This works even if you are not
# holding a key toward the wall.
func _find_wall() -> Vector3:
	var hit := KinematicCollision3D.new()

	# Feel around in 8 directions, 45 degrees apart.
	for i in 8:
		var probe := Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 8.0) * wall_reach

		# test_move checks whether moving that way would hit something,
		# without actually moving the player.
		if not test_move(global_transform, probe, hit):
			continue

		# Don't kick off enemies or other characters.
		if hit.get_collider() is CharacterBody3D:
			continue

		# A wall is close to vertical; this skips floors, ramps and ceilings.
		var normal := hit.get_normal()
		if absf(normal.y) > 0.3:
			continue
		normal = Vector3(normal.x, 0.0, normal.z).normalized()

		# Skip the wall we just kicked (or one facing the same way).
		if block_same_wall and normal.dot(_last_wall_normal) > 0.9:
			continue

		return normal

	return Vector3.ZERO


# Kicks off a nearby wall. Returns true if it happened.
func _try_wall_jump() -> bool:
	if is_on_floor():
		return false

	var normal := _find_wall()
	if normal == Vector3.ZERO:
		return false

	_end_dash()

	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	# Never come out faster than we went in (or than our top speed): no speed farming.
	var speed_limit := maxf(horizontal.length(), _top_speed(_input_direction()))
	# Keep the motion along the wall, and replace the rest with a push away.
	horizontal = (horizontal.slide(normal) + normal * wall_jump_push).limit_length(speed_limit)

	velocity = Vector3(horizontal.x, wall_jump_up, horizontal.z)
	_last_wall_normal = normal
	_lock_left = wall_jump_lock
	_blocked_wall = normal              # ignore input toward this wall until released
	_air_dashes_left = max_air_dashes   # a wall jump gives the air dash back
	return true


# Changes only the sideways velocity (x and z), adding to what is already there
# instead of replacing it. Walking input can never push us past our current
# speed or move_speed, whichever is higher, so there is no bunny hop speed gain.
func _apply_horizontal_movement(delta: float) -> void:
	# Movement keys as a 2D vector, then rotated to match where the body faces.
	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_backward")
	var wish_dir := _heading() * Vector3(input_dir.x, 0.0, input_dir.y)
	wish_dir = _remove_blocked_input(wish_dir)

	# Current sideways velocity.
	var horizontal := Vector3(velocity.x, 0.0, velocity.z)

	# Count down the weak-steering time that follows a wall jump.
	_lock_left -= delta

	# Walking or running speed, depending on whether a dash started a run.
	var top_speed := _top_speed(wish_dir)

	# On the ground, wear down any speed above the current top speed.
	if is_on_floor() and horizontal.length() > top_speed:
		var reduced := move_toward(horizontal.length(), top_speed, overspeed_friction * delta)
		horizontal = horizontal.limit_length(reduced)

	# The fastest that input is allowed to take us this frame.
	var speed_limit := maxf(horizontal.length(), top_speed)

	if wish_dir != Vector3.ZERO:
		# Steer toward the direction being held: sharp on ground, softer in air.
		var accel := ground_accel if is_on_floor() else air_accel
		# Just after a wall jump, steer weakly so the kick isn't cancelled at once.
		if _lock_left > 0.0 and not is_on_floor():
			accel *= 0.2
		horizontal = horizontal.move_toward(wish_dir * speed_limit, accel * delta)
	elif is_on_floor():
		# No keys held on the ground: brake. In the air we just keep drifting.
		horizontal = horizontal.move_toward(Vector3.ZERO, friction * delta)

	velocity.x = horizontal.x
	velocity.z = horizontal.z


# Top speed for a given world direction, walking or running.
func _top_speed(world_dir: Vector3) -> float:
	var base := run_speed if _running else move_speed
	# Crouch-walking is slow. In the air you keep your usual speed.
	if _crouching and not _sliding and is_on_floor():
		base = crouch_speed
	return base * _direction_multiplier(world_dir)


# How much faster or slower a direction is compared with straight ahead.
# Angles in between (analog sticks) are blended smoothly.
func _direction_multiplier(world_dir: Vector3) -> float:
	if world_dir == Vector3.ZERO:
		return 1.0

	# Turn the world direction back into "relative to where the body faces".
	var local := _heading().inverse() * world_dir

	# Angle away from straight ahead: 0 = forward, 90 = sideways, 180 = backward.
	# Left and right are treated the same. (-z is forward in Godot.)
	var angle := rad_to_deg(atan2(absf(local.x), -local.z))

	# One value every 45 degrees, from forward round to backward.
	var steps: Array[float] = [1.0, diagonal_multiplier, strafe_multiplier,
			back_diagonal_multiplier, backward_multiplier]

	# Find the two neighbouring values and blend between them.
	var position_in_list := clampf(angle / 45.0, 0.0, 4.0)
	var index := mini(int(position_in_list), 3)
	return lerpf(steps[index], steps[index + 1], position_in_list - index)


# The direction the movement keys point, in world space.
func _input_direction() -> Vector3:
	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_backward")
	return _heading() * Vector3(input_dir.x, 0.0, input_dir.y)


# After a wall jump, strips out the part of the input that pushes back into that
# wall. It stays ignored until you let go (or turn away) or touch the ground.
func _remove_blocked_input(wish_dir: Vector3) -> Vector3:
	if _blocked_wall == Vector3.ZERO:
		return wish_dir

	# How much the input points along the wall's outward direction.
	# A negative number means it is pushing into the wall.
	var into_wall := wish_dir.dot(_blocked_wall)
	if is_on_floor() or into_wall > -0.1:
		_blocked_wall = Vector3.ZERO   # released: input works normally again
		return wish_dir

	# Keep only the sideways part, at the same strength as the original input.
	var rest := wish_dir - _blocked_wall * into_wall
	if rest.length() < 0.1:
		return Vector3.ZERO
	return rest.normalized() * wish_dir.length()


# Starts and times dashes, and decides when a run is over.
func _handle_dash(delta: float) -> void:
	_cooldown_left -= delta
	if is_on_floor():
		_air_dashes_left = max_air_dashes

	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_backward")

	# A run ends once no direction has been held for a short moment. The grace
	# time stops it ending while you switch from one key to another.
	if input_dir == Vector2.ZERO:
		_no_input_time += delta
		if _no_input_time > run_stop_grace and _dash_left <= 0.0 and not _sliding:
			_running = false
	else:
		_no_input_time = 0.0

	var can_dash := _cooldown_left <= 0.0 and (is_on_floor() or _air_dashes_left > 0)
	# No direction held means no dash, so nobody lunges forward by accident.
	# A refused press does not start the cooldown or use up the air dash.
	can_dash = can_dash and input_dir != Vector2.ZERO
	# No dashing while crouch-walking or sliding. Air dashes are still fine.
	can_dash = can_dash and not (_crouching and is_on_floor()) and _roll_left <= 0.0
	if Input.is_action_just_pressed("dash") and can_dash:
		# Dash where the keys point.
		var local_dir := Vector3(input_dir.x, 0.0, input_dir.y)
		_dash_dir = (_heading() * local_dir).normalized()

		_dash_left = dash_duration
		_cooldown_left = dash_cooldown
		_running = true
		_blocked_wall = Vector3.ZERO
		if not is_on_floor():
			_air_dashes_left -= 1

	# While dashing, hold a fixed flat velocity and count the time down.
	if _dash_left > 0.0:
		velocity = _dash_dir * dash_speed
		_dash_left -= delta
		if _dash_left <= 0.0:
			_end_dash()


# Stops a dash and drops back to running speed. Does nothing if not dashing.
func _end_dash() -> void:
	if _dash_dir == Vector3.ZERO:
		return
	# Leave the dash at the running speed for that direction.
	var exit_speed := run_speed * _direction_multiplier(_dash_dir)
	velocity.x = _dash_dir.x * exit_speed
	velocity.z = _dash_dir.z * exit_speed
	_dash_left = 0.0
	_dash_dir = Vector3.ZERO


# Which way the movement keys point: forward is where you are looking and right
# is the right of the screen, both flattened so you never steer up or down.
func _heading() -> Basis:
	# While rolling upright, use the final heading so movement doesn't wobble.
	if _roll_left > 0.0:
		return Basis(Vector3.UP, _roll_yaw)
	if _levelling:
		return Basis(Vector3.UP, _level_yaw)

	var view := head.global_basis.orthonormalized()
	var look := -view.z
	var forward := Vector3(look.x, 0.0, look.z)

	# Looking almost straight up or down: use the top of the screen instead.
	if forward.length() < 0.05:
		forward = view.y if look.y < 0.0 else -view.y
		forward.y = 0.0
	forward = forward.normalized()

	# Upside down, the screen's right is mirrored, so match what you see.
	var right := forward.cross(Vector3.UP)
	if right.dot(view.x) < 0.0:
		right = -right

	return Basis(right, Vector3.UP, -forward)


# Rotates the body around the middle of the capsule instead of around the feet.
func _rotate_around_middle(axis: Vector3, angle: float) -> void:
	var pivot := to_global(_middle)
	global_basis = (Basis(axis, angle) * global_basis).orthonormalized()
	global_position = pivot - global_basis * _middle
	_keep_capsule_upright()


# The body and view can tumble, but the collision capsule always stands straight,
# so floors, walls and wall jumps behave exactly as before.
func _keep_capsule_upright() -> void:
	collision.global_basis = Basis.IDENTITY


# Roll upright while still looking in the same direction. This happens after a
# tilted landing, or when you press crouch in mid-air.
func _update_levelling(delta: float) -> void:
	if _roll_left > 0.0:
		return   # the roll is in charge of the body's rotation
	if not is_on_floor() and not _air_levelling:
		_levelling = false   # airborne again: you have free control
		return

	if not _levelling:
		var tilt := global_basis.y.angle_to(Vector3.UP)
		if tilt < 0.001:
			_air_levelling = false
			return   # already upright

		# Work out the upright pose that looks the same way we do now.
		var heading := _heading()
		var look := -head.global_basis.z.normalized()
		var limit := deg_to_rad(max_look_angle)
		_level_yaw = atan2(heading.z.x, heading.z.z)
		_level_pitch = clampf(asin(clampf(look.y, -1.0, 1.0)), -limit, limit)
		_level_from = head.global_basis.get_rotation_quaternion()
		_level_pitch_from = head.rotation.x
		_level_progress = 0.0
		# Small tilts are fixed quickly; a full flip takes level_out_time.
		var full_time := air_level_time if _air_levelling else level_out_time
		_level_duration = full_time * clampf(tilt / PI, 0.25, 1.0)
		_levelling = true

	_level_progress = minf(_level_progress + delta / _level_duration, 1.0)
	var t := smoothstep(0.0, 1.0, _level_progress)   # ease in and out

	# Blend the view from where it was to where it should end up...
	var target := Basis(Vector3.UP, _level_yaw) * Basis(Vector3.RIGHT, _level_pitch)
	var view := Basis(_level_from.slerp(target.get_rotation_quaternion(), t))
	# ...then work out what the head and body must be to produce that view.
	var head_pitch := lerp_angle(_level_pitch_from, _level_pitch, t)
	var body := view * Basis(Vector3.RIGHT, head_pitch).inverse()

	var pivot := to_global(_middle)
	head.rotation.x = head_pitch
	global_basis = body.orthonormalized()
	global_position = pivot - global_basis * _middle
	_keep_capsule_upright()

	if _level_progress >= 1.0:
		_levelling = false
		_air_levelling = false


# Decides when to crouch, stand up and start or stop a slide.
func _handle_crouch(delta: float) -> void:
	var held := Input.is_action_pressed("crouch")
	var pressed := Input.is_action_just_pressed("crouch")
	var on_floor := is_on_floor()
	var landed := on_floor and not _was_on_floor

	# Time the press, so a landing knows whether you asked for a roll.
	_roll_armed_left -= delta
	_since_crouch_press += delta
	if pressed and not on_floor:
		if _since_crouch_press >= roll_retry_time:
			_roll_armed_left = roll_window
		_since_crouch_press = 0.0

	var upright := global_basis.y.angle_to(Vector3.UP) < 0.001

	# Landing gives the crouch bump back.
	if on_floor:
		_bump_used = false
	elif pressed:
		_air_crouch_press()

	# Crouching in mid-air tucks the legs up.
	if held and not on_floor and not _crouching:
		_crouching = true
		_tucked = true
		_resize_capsule(crouch_height, _stand_height / 2.0)   # same middle, shorter

	# Touching the floor turns a tuck into a normal crouch, held or not.
	if _tucked and on_floor and upright:
		_plant_feet()

	if held and on_floor and upright:
		if not _crouching:
			_set_crouching(true)

		# Crouch pressed (or held on landing) while moving fast: slide.
		if (pressed or landed) and _running and not _sliding and _roll_left <= 0.0:
			# Crouching in the middle of a dash turns it straight into a slide.
			_end_dash()
			if Vector2(velocity.x, velocity.z).length() >= slide_min_speed:
				_sliding = true

	# Remember the floor state. A tilted landing counts once you're upright,
	# so you can still slide out of a flip.
	if not on_floor or global_basis.y.angle_to(Vector3.UP) < 0.001:
		_was_on_floor = on_floor

	# A slide stops when you let go or leave the ground.
	if _sliding and (not held or not on_floor):
		_sliding = false

	# Stand up once the key is released, but only if nothing is overhead.
	# You stay ducked until a roll finishes.
	if _crouching and not held and _roll_left <= 0.0:
		if _tucked:
			# Tucked capsules grow both ways, so check above and below.
			if _has_room_to_untuck():
				_set_crouching(false)
		elif upright and _has_headroom():
			_set_crouching(false)

	# Move the view and arms smoothly to their crouched or standing height.
	var drop := 0.0
	if _crouching:
		drop = _stand_height - crouch_height
		if _tucked:
			drop /= 2.0   # in the air the view only needs to dip half as far
	head.position.y = move_toward(head.position.y, _stand_head_y - drop, crouch_transition * delta)
	view_model.position.y = move_toward(view_model.position.y, _stand_arms_y - drop, crouch_transition * delta)


# Crouches (feet stay where they are) or returns to standing.
func _set_crouching(value: bool) -> void:
	_crouching = value
	_tucked = false
	var height := crouch_height if value else _stand_height
	_resize_capsule(height, height / 2.0)


# Sets the capsule's height and how far its middle is above the feet.
func _resize_capsule(height: float, middle_height: float) -> void:
	(collision.shape as CapsuleShape3D).height = height
	_middle = Vector3(0.0, middle_height, 0.0)   # also the centre for flipping
	collision.position = _middle
	_keep_capsule_upright()
	if _capsule_mesh:
		_capsule_mesh.scale.y = height / _stand_height   # keep the debug mesh matching


# Turns a mid-air tuck into a normal crouch after landing. The origin moves up
# to the bottom of the capsule, so the capsule and camera don't visibly move.
func _plant_feet() -> void:
	var lift := (_stand_height - crouch_height) / 2.0
	global_position.y += lift
	head.position.y -= lift
	view_model.position.y -= lift
	_set_crouching(true)


# Pressing crouch in mid-air: a small hop, and turn yourself the right way up.
func _air_crouch_press() -> void:
	# A slight extra push on the way up. Falling is never slowed.
	if not _bump_used and velocity.y > 0.0 and _dash_left <= 0.0:
		velocity.y += crouch_bump
		_bump_used = true

	if global_basis.y.angle_to(Vector3.UP) >= 0.001:
		_air_levelling = true
		_pitch_history.clear()


# True if a tucked capsule can grow back without going into floor or ceiling.
func _has_room_to_untuck() -> bool:
	var reach := Vector3.UP * ((_stand_height - crouch_height) / 2.0)
	return not test_move(global_transform, reach) and not test_move(global_transform, -reach)


# True if there is room above to stand up. It sweeps the short capsule upward
# by the height difference and checks that it doesn't hit anything.
func _has_headroom() -> bool:
	return not test_move(global_transform, Vector3.UP * (_stand_height - crouch_height))


# Movement while sliding: friction, slopes and a little steering.
func _apply_slide(delta: float) -> void:
	var horizontal := Vector3(velocity.x, 0.0, velocity.z)

	# Friction slows the slide down.
	var speed := move_toward(horizontal.length(), 0.0, slide_friction * delta)
	horizontal = horizontal.limit_length(speed)

	# Slopes: this is the downhill direction, longer the steeper the floor is.
	# Downhill adds speed; going uphill, it takes speed away.
	var downhill := Vector3.DOWN.slide(get_floor_normal())
	var pull := get_gravity().length() * gravity_scale * slide_slope_strength
	horizontal += Vector3(downhill.x, 0.0, downhill.z) * pull * delta
	horizontal = horizontal.limit_length(slide_max_speed)

	# Steering only turns the slide; it never adds speed.
	var wish_dir := _input_direction()
	if wish_dir != Vector3.ZERO and horizontal != Vector3.ZERO:
		var angle := horizontal.signed_angle_to(wish_dir, Vector3.UP)
		# Holding the opposite way shouldn't swing you round, so ignore it.
		if absf(angle) < deg_to_rad(120):
			var step := slide_steering * delta
			horizontal = horizontal.rotated(Vector3.UP, clampf(angle, -step, step))

	velocity.x = horizontal.x
	velocity.z = horizontal.z

	# Too slow to keep sliding (and not on a slope that will speed you up).
	if horizontal.length() <= crouch_speed and downhill.length() < 0.1:
		_sliding = false
		_running = false


# Jumping ends a slide. You keep up to running speed, but nothing extra.
func _end_slide_for_jump() -> void:
	if not _sliding:
		return
	_sliding = false
	var horizontal := Vector3(velocity.x, 0.0, velocity.z).limit_length(run_speed)
	velocity.x = horizontal.x
	velocity.z = horizontal.z


# Called on the tick you touch down, with the speed you were falling at.
func _land(fall_speed: float) -> void:
	if _roll_armed_left > 0.0 and fall_speed >= roll_min_speed:
		_start_roll()
	elif fall_speed > safe_fall_speed:
		var damage := (fall_speed - safe_fall_speed) * damage_per_speed
		fall_damage_taken.emit(damage)
		print("Hard landing: %.0f damage (fell at %.1f m/s)" % [damage, fall_speed])
	_roll_armed_left = 0.0


func _start_roll() -> void:
	# Roll where the keys point, or straight ahead if none are held.
	var heading := _heading()
	var wanted := _input_direction()
	_roll_dir = wanted.normalized() if wanted != Vector3.ZERO else -heading.z
	_roll_yaw = atan2(heading.z.x, heading.z.z)

	# Keep looking where you were, but start the roll from an upright body.
	var look := -head.global_basis.z.normalized()
	var limit := deg_to_rad(max_look_angle)
	_levelling = false
	_air_levelling = false
	_set_body_around_middle(Basis(Vector3.UP, _roll_yaw))
	head.rotation.x = clampf(asin(clampf(look.y, -1.0, 1.0)), -limit, limit)

	# Duck into a crouch for the length of the roll.
	if _tucked:
		_plant_feet()
	elif not _crouching:
		_set_crouching(true)

	_end_dash()
	_sliding = false
	_roll_left = roll_duration
	print("Roll! No fall damage.")


# Carries you forward and somersaults the body around its middle.
func _apply_roll(delta: float) -> void:
	velocity.x = _roll_dir.x * run_speed
	velocity.z = _roll_dir.z * run_speed

	_roll_left = maxf(_roll_left - delta, 0.0)
	var progress := 1.0 - _roll_left / roll_duration

	# One full forward turn, ending exactly upright.
	var body := Basis(Vector3.UP, _roll_yaw)
	if roll_spins_view and _roll_left > 0.0:
		body = body * Basis(Vector3.RIGHT, -TAU * smoothstep(0.0, 1.0, progress))
	_set_body_around_middle(body)

	if _roll_left <= 0.0:
		# Carry on running if a direction is still held.
		_running = _input_direction() != Vector3.ZERO


# Sets the body's rotation while keeping the middle of the capsule still.
func _set_body_around_middle(body: Basis) -> void:
	var pivot := to_global(_middle)
	global_basis = body.orthonormalized()
	global_position = pivot - global_basis * _middle
	_keep_capsule_upright()


# Your test swing animations, unchanged apart from the safety check.
func _handle_attacks() -> void:
	if not animation_player:
		return

	if Input.is_action_just_pressed("left_click"):
		animation_player.play("swing_01")

	if Input.is_action_just_pressed("right_click"):
		animation_player.play("swing_02")

	# Go back to idle once nothing else is playing.
	if not animation_player.is_playing():
		animation_player.play("idle")


# Pause or unpause, and free the cursor while paused.
func _toggle_pause() -> void:
	var is_paused := not get_tree().paused
	get_tree().paused = is_paused
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if is_paused else Input.MOUSE_MODE_CAPTURED
