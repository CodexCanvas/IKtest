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

## True whenever the capsule is shorter than standing
## (crouched, half-raised, sliding or tucked).
var crouching: bool = false
## True only on the tick we touched down (the slide uses this).
var just_landed: bool = false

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
		"height": "%.2f" % _height,
	}


func debug_hints() -> Dictionary:
	return {
		"crouching": "Crouched or half raised.",
		"tucked": "Crouched in mid-air.",
		"height": "Current capsule height, in metres.",
	}
