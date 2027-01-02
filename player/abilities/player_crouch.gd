class_name PlayerCrouch
extends PlayerAbility
## Crouching, the mid-air tuck and crouch bump, and the view/arms height.
## Under a low roof you rise as far as the space allows.

@export var crouch_height: float = 1.2       # capsule height while crouched
@export var crouch_speed: float = 3.0        # top speed while fully crouched
@export var crouch_transition: float = 6.0   # view up/down speed, metres per second
@export var crouch_bump: float = 0.8         # extra upward speed, only while rising
# The boost always leaves you rising at least this fast (metres per second),
# so it still helps at the very top of a jump. 3.0 gives about 23 cm.
@export var crouch_boost_min: float = 3.0
## Landing at least this fast is "hard", in m/s. Example: 10 is just above a
## normal jump, so only real drops count.
@export var hard_fall_speed: float = 10.0
## Landing tilted more than this many degrees forces a crouch.
## Example: 45 punishes bad flips, 180 turns the feature off.
@export_range(0.0, 180.0, 1.0) var awkward_angle: float = 45.0

## True whenever the capsule is shorter than standing
## (crouched, half-raised, sliding or tucked).
var crouching: bool = false
## True only on the tick we touched down (the slide uses this).
var just_landed: bool = false
## True after a bad landing, until crouch is pressed and released, or jump.
var forced: bool = false
var _forced_pressed: bool = false   # the "press" half has happened
## True if the latest touchdown was bad enough for the camera effects to play
## at full strength. Set again on every landing.
var full_impact: bool = false

var _height: float = 0.0        # current capsule height
var _tucked: bool = false       # mid-air crouch: capsule shrunk around its middle
var _bump_used: bool = false    # one bump per airtime
var _was_on_floor: bool = true
var _stand_head_y: float = 0.0
var _stand_arms_y: float = 0.0

# Ignore gains or differences smaller than this, to avoid jitter.
const _HEIGHT_EPSILON: float = 0.02


func setup(owner_player: Player) -> void:
	super(owner_player)
	# Remember the standing heights from the scene.
	_height = player.stand_height
	_stand_head_y = player.head.position.y
	_stand_arms_y = player.view_model.position.y


func physics_update(delta: float) -> void:
	var held := Input.is_action_pressed("crouch")
	var pressed := Input.is_action_just_pressed("crouch")
	var on_floor := player.is_on_floor()
	var upright := player.is_upright()
	just_landed = on_floor and not _was_on_floor

	# A forced crouch ends on the release of a NEW press. Keys already held
	# when landing don't count. Until then it behaves as if crouch were held.
	if forced:
		if pressed:
			_forced_pressed = true
		if _forced_pressed and Input.is_action_just_released("crouch"):
			unlock("crouch released")
		else:
			held = true

	if on_floor:
		_bump_used = false        # landing gives the bump back
	elif pressed:
		_air_crouch_press()

	# Crouching in mid-air tucks the legs up.
	if held and not on_floor and not crouching:
		crouching = true
		_tucked = true
		_height = crouch_height
		player.resize_capsule(_height, player.stand_height / 2.0)

	# Touching the floor turns a tuck into a normal crouch, held or not.
	if _tucked and on_floor and upright:
		_plant_feet()

	# Go fully down: from standing on the floor, or from a half-raised pose.
	if held and upright and not _tucked:
		if (on_floor and not crouching) or _is_half_raised():
			_set_crouching(true)

	# A tilted landing only counts once upright, so you can slide out of a flip.
	if not on_floor or upright:
		_was_on_floor = on_floor

	# On release, stand up as far as possible. You stay ducked during a roll.
	if crouching and not held and not player.roll.is_rolling():
		if _tucked:
			if _has_room_to_untuck():
				_set_crouching(false)
		elif upright:
			_rise()

	_move_view(delta)


## Ends the forced crouch. You stand up if there is room and crouch isn't held.
func unlock(reason: String) -> void:
	if not forced:
		return
	forced = false
	print("Crouch lock released (%s)." % reason)


## Locks the crouch after an awkward landing, a hard one while crouched, or any
## damaging fall.
## Runs after the Roll node, so a timed roll wins.
func landed(fall_speed: float) -> void:
	full_impact = false
	# Catching a ledge counts as a touchdown, but isn't a fall.
	if player.roll.is_rolling() or player.ledge_hang.is_hanging():
		return
	var tilt := rad_to_deg(player.global_basis.y.angle_to(Vector3.UP))
	var awkward := tilt > awkward_angle
	# "crouching" also covers a mid-air tuck and a slide.
	var crouched_hard := crouching and fall_speed >= hard_fall_speed
	# Same limit as fall damage (on the Roll node), so the two always agree.
	var damaging := fall_speed > player.roll.safe_fall_speed
	if not awkward and not crouched_hard and not damaging:
		return
	var reason := "damaging fall"
	if awkward:
		reason = "awkward angle"
	elif crouched_hard:
		reason = "crouched fall"
	print("Crouch lock: %s (%.1f m/s, tilted %.0f degrees)."
			% [reason, fall_speed, tilt])
	# A damaging fall taken upright locks you too, but its camera effects stay
	# scaled with the fall speed.
	full_impact = awkward or crouched_hard
	forced = true
	_forced_pressed = false
	player.movement.running = false   # a stumble ends the run (and any slide)
	player.dash.end()
	# A tucked capsule is planted later by physics_update, once upright.
	if not _tucked:
		force_crouch()


## How far up you are: 0 = fully crouched, 1 = standing.
## Movement uses this to scale the walking speed.
func raise_amount() -> float:
	return clampf(inverse_lerp(crouch_height, player.stand_height, _height), 0.0, 1.0)


## Used by the roll: get into a normal crouch right now.
func force_crouch() -> void:
	if _tucked:
		_plant_feet()
	elif not crouching or _is_half_raised():
		_set_crouching(true)


# True when partly risen: shorter than standing, taller than a crouch.
func _is_half_raised() -> bool:
	return crouching and _height > crouch_height + _HEIGHT_EPSILON


# Stand up if there is room, otherwise grow into whatever space is free.
# It never shrinks: a lower roof ahead blocks you until you press crouch.
func _rise() -> void:
	var missing := player.stand_height - _height
	var room := _room_above(missing)

	if room >= missing:
		_set_crouching(false)          # enough space: fully standing
	elif room > _HEIGHT_EPSILON:
		# Stop just short of the roof so the capsule never touches it.
		_height += room - _HEIGHT_EPSILON / 2.0
		player.resize_capsule(_height, _height / 2.0)   # feet stay put


# Sweeps the current capsule upward (without moving it) and returns how
# far it can go, at most "wanted".
func _room_above(wanted: float) -> float:
	var hit := KinematicCollision3D.new()
	if not player.test_move(player.global_transform, Vector3.UP * wanted, hit):
		return wanted
	return clampf(hit.get_travel().y, 0.0, wanted)


# Smoothly move the view and arms to match the current height.
func _move_view(delta: float) -> void:
	var drop := player.stand_height - _height
	if _tucked:
		drop /= 2.0   # in the air the view only dips half as far
	var step := crouch_transition * delta
	player.head.position.y = move_toward(player.head.position.y, _stand_head_y - drop, step)
	player.view_model.position.y = move_toward(player.view_model.position.y, _stand_arms_y - drop, step)


# Crouch (feet stay put) or return to standing.
func _set_crouching(value: bool) -> void:
	crouching = value
	_tucked = false
	_height = crouch_height if value else player.stand_height
	player.resize_capsule(_height, _height / 2.0)


# Turns a tuck into a crouch. The origin moves up to the capsule's bottom,
# so the capsule and camera don't visibly move.
func _plant_feet() -> void:
	var lift := (player.stand_height - crouch_height) / 2.0
	player.global_position.y += lift
	player.head.position.y -= lift
	player.view_model.position.y -= lift
	_set_crouching(true)


# Pressing crouch in mid-air: a small boost, and turn the right way up.
func _air_crouch_press() -> void:
	# Once per airtime, while not falling and not dashing.
	if not _bump_used and player.velocity.y >= 0.0 and not player.dash.is_dashing():
		# Add the bump, but never end up slower than the minimum.
		player.velocity.y = maxf(player.velocity.y + crouch_bump, crouch_boost_min)
		# Releasing jump after this must not trim the boost away.
		player.jump.lock_height()
		_bump_used = true

	if not player.is_upright():
		player.look.request_air_level()
		player.flip_jump.reset_history()


# Room for a tucked capsule to grow (it grows both up and down).
func _has_room_to_untuck() -> bool:
	var reach := Vector3.UP * ((player.stand_height - crouch_height) / 2.0)
	return not player.test_move(player.global_transform, reach) \
			and not player.test_move(player.global_transform, -reach)


## Debug overlay data. "tucked" = shrunk mid-air; height is the current capsule height.
func debug_info() -> Dictionary:
	return {
		"crouching": crouching,
		"tucked": _tucked,
		"forced": forced,
		"height": "%.2f" % _height,
	}


func debug_hints() -> Dictionary:
	return {
		"crouching": "Crouched or half raised.",
		"tucked": "Crouched in mid-air.",
		"forced": "Stumbled: press and release crouch to get up.",
		"height": "Current capsule height, in metres.",
	}
