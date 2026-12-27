class_name PlayerCrouch
extends PlayerAbility
## Crouching, the mid-air tuck and crouch bump, and the view/arms height.

@export var crouch_height: float = 1.2       # capsule height while crouched
@export var crouch_speed: float = 3.0        # top speed while crouch-walking
@export var crouch_transition: float = 6.0   # view up/down speed, metres per second
@export var crouch_bump: float = 0.8         # extra upward speed, only while rising

## True while the capsule is short (includes sliding and tucking).
var crouching: bool = false
## True only on the tick we touched down (the slide uses this).
var just_landed: bool = false

var _tucked: bool = false       # mid-air crouch: capsule shrunk around its middle
var _bump_used: bool = false    # one bump per airtime
var _was_on_floor: bool = true
var _stand_head_y: float = 0.0
var _stand_arms_y: float = 0.0


func setup(owner_player: Player) -> void:
	super(owner_player)
	# Remember the standing heights from the scene.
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
		player.resize_capsule(crouch_height, player.stand_height / 2.0)

	# Touching the floor turns a tuck into a normal crouch, held or not.
	if _tucked and on_floor and upright:
		_plant_feet()

	if held and on_floor and upright and not crouching:
		_set_crouching(true)

	# A tilted landing only counts once upright, so you can slide out of a flip.
	if not on_floor or upright:
		_was_on_floor = on_floor

	# Stand up on release if there is room. You stay ducked during a roll.
	if crouching and not held and not player.roll.is_rolling():
		if _tucked:
			if _has_room_to_untuck():
				_set_crouching(false)
		elif upright and _has_headroom():
			_set_crouching(false)

	_move_view(delta)


## Used by the roll: get into a normal crouch right now.
func force_crouch() -> void:
	if _tucked:
		_plant_feet()
	elif not crouching:
		_set_crouching(true)


# Smoothly move the view and arms to crouched or standing height.
func _move_view(delta: float) -> void:
	var drop := 0.0
	if crouching:
		drop = player.stand_height - crouch_height
		if _tucked:
			drop /= 2.0   # in the air the view only dips half as far
	var step := crouch_transition * delta
	player.head.position.y = move_toward(player.head.position.y, _stand_head_y - drop, step)
	player.view_model.position.y = move_toward(player.view_model.position.y, _stand_arms_y - drop, step)


# Crouch (feet stay put) or return to standing.
func _set_crouching(value: bool) -> void:
	crouching = value
	_tucked = false
	var height := crouch_height if value else player.stand_height
	player.resize_capsule(height, height / 2.0)


# Turns a tuck into a crouch. The origin moves up to the capsule's bottom,
# so the capsule and camera don't visibly move.
func _plant_feet() -> void:
	var lift := (player.stand_height - crouch_height) / 2.0
	player.global_position.y += lift
	player.head.position.y -= lift
	player.view_model.position.y -= lift
	_set_crouching(true)


# Pressing crouch in mid-air: a small hop, and turn the right way up.
func _air_crouch_press() -> void:
	if not _bump_used and player.velocity.y > 0.0 and not player.dash.is_dashing():
		player.velocity.y += crouch_bump
		_bump_used = true
	if not player.is_upright():
		player.look.request_air_level()
		player.flip_jump.reset_history()


# Room for a tucked capsule to grow (it grows both up and down).
func _has_room_to_untuck() -> bool:
	var reach := Vector3.UP * ((player.stand_height - crouch_height) / 2.0)
	return not player.test_move(player.global_transform, reach) \
			and not player.test_move(player.global_transform, -reach)


# Room above to stand up.
func _has_headroom() -> bool:
	var rise := Vector3.UP * (player.stand_height - crouch_height)
	return not player.test_move(player.global_transform, rise)
