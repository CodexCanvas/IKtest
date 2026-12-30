class_name PlayerLedgeGrab
extends PlayerAbility
## Controls the LedgeGrabber disc: a thin cylinder, a bit wider than the capsule,
## that catches on ledges so the physics engine treats them as floor.
## It never touches velocity. It only decides when the disc is solid.

## Name of the CollisionShape3D under the Player used as the grabber.
@export var grabber_name: NodePath = ^"LedgeGrabber"
## How far below the player we look to find what is holding them up.
@export var probe_distance: float = 0.05

var _grabber: CollisionShape3D


func setup(owner_player: Player) -> void:
	super(owner_player)
	_grabber = player.get_node(grabber_name)
	# Start off: it is only switched on once the player is airborne and falling.
	_grabber.disabled = true


## Runs after the velocity is decided and before the body moves, so a jump
## from a ledge releases the disc on the very same tick.
func pre_move(_delta: float) -> void:
	# The disc is fixed at standing height and can't tumble with the body,
	# so it stays off while crouched, sliding or flipping.
	var capsule := player.collision.shape as CapsuleShape3D
	var standing := is_equal_approx(capsule.height, player.stand_height)
	var can_grab := standing and player.is_upright() and player.velocity.y <= 0.0

	# "On floor" is fine only if that floor is the ledge we are hanging from.
	# On real ground the disc is off, so it won't snag things at chest height.
	var airborne_or_hanging := not player.is_on_floor() or is_hanging()

	_grabber.disabled = not (can_grab and airborne_or_hanging)


## True when the disc (not the capsule) is what's holding the player up.
func is_hanging() -> bool:
	if _grabber.disabled:
		return false

	# Test a tiny downward move without actually moving. This also works while
	# resting still, when move_and_slide() may report no collisions at all.
	var hit := KinematicCollision3D.new()
	if not player.test_move(player.global_transform, Vector3.DOWN * probe_distance,
			hit, 0.001, true, 4):
		return false

	for i in hit.get_collision_count():
		# Only count the disc resting on something walkable, not brushing a wall.
		if hit.get_local_shape(i) == _grabber \
				and hit.get_normal(i).angle_to(Vector3.UP) <= player.floor_max_angle:
			return true
	return false
