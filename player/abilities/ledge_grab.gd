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
	_set_active(false)


## Runs after the velocity is decided and before the body moves, so a jump
## from a ledge releases the disc on the very same tick.
func pre_move(_delta: float) -> void:
	# Re-align first, in case something tilted the root this tick.
	player.keep_capsule_upright()

	# No is_upright() check anymore: the disc stays level on its own.
	var capsule := player.collision.shape as CapsuleShape3D
	var standing := is_equal_approx(capsule.height, player.stand_height)
	var can_grab := standing and player.velocity.y <= 0.0
	var airborne_or_hanging := not player.is_on_floor() or is_hanging()
	var wanted := can_grab and airborne_or_hanging

	# Turning ON needs empty space. A disc that appears inside a wall gets
	# pushed out by the physics engine, which makes grabbing unreliable.
	# Once it's on, we don't re-check: resting on a ledge is a valid contact.
	if wanted and _grabber.disabled:
		wanted = _has_room()

	_set_active(wanted)


## True when nothing solid overlaps the spot the disc would occupy.
func _has_room() -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _grabber.shape
	query.transform = _grabber.global_transform
	query.collision_mask = player.collision_mask
	query.exclude = [player.get_rid()]   # don't detect ourselves
	var space := player.get_world_3d().direct_space_state
	return space.intersect_shape(query, 1).is_empty()


## Single place that switches the grabber, so collision and mesh never disagree.
func _set_active(active: bool) -> void:
	_grabber.disabled = not active
	_grabber.visible = active   # hiding the parent hides the child mesh too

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
