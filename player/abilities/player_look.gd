class_name PlayerLook
extends PlayerAbility
## Mouse look, mid-air flipping, and rolling back upright.

@export var settings: MouseSettings         # empty = built-in defaults
@export var max_look_angle: float = 89.0    # up/down limit while on the ground
@export var level_out_time: float = 0.6     # seconds to right yourself after landing upside down
@export var air_level_time: float = 0.25    # the same, when asked for in mid-air
## How far the horizon may tilt while hanging, in degrees each way. 0 = level.
@export_range(0.0, 180.0) var max_anchored_roll: float = 45.0

var _levelling: bool = false           # currently rolling upright
var _air_levelling: bool = false       # crouch asked for a mid-air reorient
var _level_from: Quaternion            # view rotation when levelling started
var _level_pitch_from: float = 0.0     # head tilt when levelling started
var _level_yaw: float = 0.0            # heading we will end up facing
var _level_pitch: float = 0.0          # head tilt we will end up with
var _level_progress: float = 0.0       # 0 = started, 1 = upright
var _level_duration: float = 0.0       # seconds this particular levelling takes

## While anchored, only the head moves, within these limits (radians).
var anchored := false
var anchor_yaw := 0.0        # view angle relative to the body's forward
var _yaw_limit := PI
var _max_up := 0.0
var _max_down := 0.0
var _anchor_pitch := 0.0      # may go past 90 degrees (looking over backwards)
var _anchor_roll := 0.0

var _raw := Vector2.ZERO       # mouse pixels received since the last frame
var _pending := Vector2.ZERO   # pixels not yet applied (smoothing)

func setup(owner_player: Player) -> void:
	super(owner_player)
	if settings == null:
		settings = MouseSettings.new()


# Only collect here. Everything is applied once per frame in _process().
func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		# screen_relative is raw mouse movement, unaffected by window stretching.
		_raw += event.screen_relative


# Runs every rendered frame (not the physics tick), so aiming stays responsive.
func _process(delta: float) -> void:
	if player == null or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		_raw = Vector2.ZERO   # don't let old movement jump the view later
		_pending = Vector2.ZERO
		return

	# Ground or air decides which pair of axis settings applies this frame.
	var airborne := not player.is_on_floor()
	var x := settings.x_axis(airborne)
	var y := settings.y_axis(airborne)

	_pending += _raw
	_raw = Vector2.ZERO
	# Release all or part of the waiting movement; each axis smooths on its own.
	var step := _pending * Vector2(x.smoothing_weight(delta), y.smoothing_weight(delta))
	_pending -= step
	if step == Vector2.ZERO:
		return

	_apply_look(x.to_angle(step.x, delta), y.to_angle(step.y, delta))


# Hands the rotation to whatever currently owns the view. Angles in radians.
func _apply_look(yaw: float, pitch: float) -> void:
	var head := player.head_pitch   # up/down always goes here
	if anchored:
		_look_anchored(yaw, pitch)
	elif player.roll.is_rolling():
		# Look around freely; the roll keeps its direction.
		player.roll.yaw += yaw
		head.rotation.x = _clamp_pitch(head.rotation.x + pitch)
	elif _levelling:
		# Still righting ourselves: steer where it will finish.
		_level_yaw += yaw
		_level_pitch = _clamp_pitch(_level_pitch + pitch)
	elif player.is_on_floor():
		# Only the head turns; PlayerBodyTurn decides when the body follows.
		player.head_yaw.rotation.y = wrapf(player.head_yaw.rotation.y + yaw, -PI, PI)
		head.rotation.x = _clamp_pitch(head.rotation.x + pitch)
	else:
		# Airborne: turn the whole body with no limit, so you can loop over.
		player.rotate_around_middle(player.global_basis.y.normalized(), yaw)
		# Pitch around the HEAD's right axis, which may differ from the body's.
		player.rotate_around_middle(player.head_yaw.global_basis.x.normalized(), pitch)
		player.flip_jump.add_pitch(pitch)

## Locks the body so only the head looks around. Angles are in radians.
func anchor(yaw: float, pitch: float, yaw_limit: float, up: float, down: float) -> void:
	stop_levelling()
	anchored = true
	_yaw_limit = yaw_limit
	_max_up = up
	_max_down = down
	anchor_yaw = clampf(yaw, -yaw_limit, yaw_limit)
	player.head_yaw.rotation = Vector3(0.0, anchor_yaw, 0.0)
	_anchor_pitch = clampf(pitch, -down, up)
	_anchor_roll = 0.0
	player.head_pitch.rotation = Vector3(_anchor_pitch, 0.0, 0.0)

## Frees the body again, turning it to face where the head was looking.
## Any roll built up while hanging moves to the body, so the view doesn't jump.
func release_anchor() -> void:
	anchored = false
	var head := player.head_pitch
	var yaw := player.head_yaw.rotation.y
	player.head_yaw.rotation.y = 0.0
	player.rotate_around_middle(Vector3.UP, yaw)

	# The head keeps a normal pitch; anything beyond it, and any roll, moves to
	# the body so that the view stays exactly the same.
	var pitch := _anchor_pitch
	var kept := _clamp_pitch(pitch)
	if is_zero_approx(_anchor_roll) and is_equal_approx(kept, pitch):
		return
	var tilt := Basis(Vector3.RIGHT, pitch) * Basis(Vector3.BACK, _anchor_roll) \
			* Basis(Vector3.RIGHT, -kept)
	head.rotation = Vector3(kept, 0.0, 0.0)
	player.set_body_around_middle(player.global_basis * tilt)


# Mid-air style look for a locked body: the mouse follows the rolled screen and
# the horizon tilts as you circle. Angles are tracked directly (never read back
# from a basis), so looking past straight up can't flip or jump.
func _look_anchored(yaw: float, pitch: float) -> void:
	var cos_roll := cos(_anchor_roll)
	var sin_roll := sin(_anchor_roll)
	# Past vertical you're upside down, so left and right swap.
	var side := 1.0 if cos(_anchor_pitch) >= 0.0 else -1.0
	var turn := (pitch * sin_roll + yaw * cos_roll) * side

	var old_yaw := anchor_yaw
	var old_pitch := _anchor_pitch
	anchor_yaw = clampf(anchor_yaw + turn, -_yaw_limit, _yaw_limit)
	_anchor_pitch = clampf(_anchor_pitch + pitch * cos_roll - yaw * sin_roll,
			-_max_down, _max_up)
	# Turning while looking up or down is what tilts the horizon.
	var max_roll := deg_to_rad(max_anchored_roll)
	_anchor_roll = clampf(_anchor_roll + (anchor_yaw - old_yaw) * sin(old_pitch),
			-max_roll, max_roll)

	player.head_yaw.rotation.y = anchor_yaw
	player.head_pitch.rotation = Vector3(_anchor_pitch, 0.0, _anchor_roll)


## Turns the view left/right by an angle in radians, from code (not the mouse).
## Picks whatever currently owns the yaw, just like mouse look does.
func turn_yaw(yaw: float) -> void:
	if _levelling:
		_level_yaw += yaw   # still righting ourselves: move the destination
	elif player.is_on_floor():
		# Only the head turns; PlayerBodyTurn brings the body along.
		player.head_yaw.rotation.y = wrapf(player.head_yaw.rotation.y + yaw, -PI, PI)
	else:
		# Airborne: the whole player turns, camera and body together.
		player.rotate_around_middle(player.global_basis.y.normalized(), yaw)


## Flat basis: forward is where you look, right is the right of the screen.
func heading() -> Basis:
	# While rolling or levelling, use the final heading so movement is steady.
	if player.roll.is_rolling():
		return Basis(Vector3.UP, player.roll.yaw)
	if _levelling:
		return Basis(Vector3.UP, _level_yaw)

	var view := player.head_pitch.global_basis.orthonormalized()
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


## Current up/down viewing angle, limited to the ground range.
func view_pitch() -> float:
	var look := -player.head_pitch.global_basis.z.normalized()
	return _clamp_pitch(asin(clampf(look.y, -1.0, 1.0)))


## Start righting the body while still airborne.
func request_air_level() -> void:
	_air_levelling = true


## Cancel any levelling (the landing roll takes over rotation).
func stop_levelling() -> void:
	_levelling = false
	_air_levelling = false


# Roll upright while still looking the same way. Runs after a tilted landing,
# or after crouch is pressed in mid-air.
func post_move(delta: float) -> void:
	if anchored:
		return
	if player.roll.is_rolling():
		return   # the roll is in charge of rotation
	if not player.is_on_floor() and not _air_levelling:
		_levelling = false   # airborne again: free control
		return

	if not _levelling and not _begin_levelling():
		return

	_level_progress = minf(_level_progress + delta / _level_duration, 1.0)
	var t := smoothstep(0.0, 1.0, _level_progress)   # ease in and out

	# Blend the view from where it was to where it should end up...
	var target := Basis(Vector3.UP, _level_yaw) * Basis(Vector3.RIGHT, _level_pitch)
	var view := Basis(_level_from.slerp(target.get_rotation_quaternion(), t))
	# ...then work out what head and body must be to produce that view.
	var head_pitch := lerp_angle(_level_pitch_from, _level_pitch, t)
	player.head_pitch.rotation.x = head_pitch
	player.set_body_around_middle(view * Basis(Vector3.RIGHT, head_pitch).inverse())

	if _level_progress >= 1.0:
		stop_levelling()


# Records the start and end poses. Returns false if already upright.
func _begin_levelling() -> bool:
	var tilt := player.global_basis.y.angle_to(Vector3.UP)
	if tilt < 0.001:
		_air_levelling = false
		return false

	var current := heading()
	_level_yaw = atan2(current.z.x, current.z.z)
	_level_pitch = view_pitch()
	_level_from = player.head_pitch.global_basis.get_rotation_quaternion()
	_level_pitch_from = player.head_pitch.rotation.x
	# The root takes over the head's yaw while levelling.
	player.center_head_yaw()
	_level_progress = 0.0
	# Small tilts are fixed quickly; a full flip takes the full time.
	var full_time := air_level_time if _air_levelling else level_out_time
	_level_duration = full_time * clampf(tilt / PI, 0.25, 1.0)
	_levelling = true
	return true


func _clamp_pitch(value: float) -> float:
	var limit := deg_to_rad(max_look_angle)
	return clampf(value, -limit, limit)


## Debug overlay data. Which look mode is active: hanging anchor or landing roll-upright.
func debug_info() -> Dictionary:
	return {
		"anchored": anchored,
		"levelling": _levelling,
		"anchor yaw": "%.0f" % rad_to_deg(anchor_yaw),
	}


func debug_hints() -> Dictionary:
	return {
		"anchored": "The view is limited around the body, as when hanging.",
		"levelling": "The view is rolling back upright.",
		"anchor yaw": "View angle from the body while anchored, in degrees.",
	}
