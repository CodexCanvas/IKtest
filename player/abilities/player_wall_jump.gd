class_name PlayerWallJump
extends PlayerAbility
## Wall detection, the kick, and the brief steering limits that follow it.

## Sent on each kick. "normal" points away from the wall.
signal wall_jumped(normal: Vector3)

@export var wall_jump_up: float = 9.0        # upward speed
@export var wall_jump_push: float = 8.0      # speed away from the wall
@export var wall_reach: float = 0.2          # how close a wall must be, metres
@export var wall_jump_lock: float = 0.15     # seconds of weak steering afterwards
@export var block_same_wall: bool = true     # can't climb one wall repeatedly

var _last_normal: Vector3 = Vector3.ZERO     # which way the last kicked wall faced
var _lock_left: float = 0.0
var _blocked_wall: Vector3 = Vector3.ZERO    # input toward this wall is ignored


func physics_update(_delta: float) -> void:
	if player.is_on_floor():
		_last_normal = Vector3.ZERO   # the ground makes every wall usable again


## Kicks off a nearby wall. Returns true if it happened.
func try_jump() -> bool:
	if player.is_on_floor():
		return false
	var normal := _find_wall()
	if normal == Vector3.ZERO:
		return false

	player.dash.end()
	var flat := Vector3(player.velocity.x, 0.0, player.velocity.z)
	# Never come out faster than we went in (or than top speed): no speed farming.
	var limit := maxf(flat.length(), player.movement.top_speed(player.input_direction()))
	# Keep motion along the wall, replace the rest with a push away.
	flat = (flat.slide(normal) + normal * wall_jump_push).limit_length(limit)

	player.velocity = Vector3(flat.x, wall_jump_up, flat.z)
	_last_normal = normal
	_blocked_wall = normal
	_lock_left = wall_jump_lock
	player.dash.refill()   # a wall jump gives the air dash back
	wall_jumped.emit(normal)   # tell the camera effects
	return true


## Acceleration multiplier for this tick; also counts the lock down.
func steering_factor(delta: float) -> float:
	_lock_left -= delta
	return 0.2 if _lock_left > 0.0 and not player.is_on_floor() else 1.0


## Forget the blocked wall (dashing does this).
func release_block() -> void:
	_blocked_wall = Vector3.ZERO


## Strips the part of the input that pushes back into the kicked wall, until
## you let go, turn away, or touch the ground.
func filter_input(wish: Vector3) -> Vector3:
	if _blocked_wall == Vector3.ZERO:
		return wish
	var into_wall := wish.dot(_blocked_wall)   # negative = pushing into it
	if player.is_on_floor() or into_wall > -0.1:
		release_block()
		return wish
	# Keep only the sideways part, at the original strength.
	var rest := wish - _blocked_wall * into_wall
	if rest.length() < 0.1:
		return Vector3.ZERO
	return rest.normalized() * wish.length()


# Returns the direction pointing away from a nearby wall, or ZERO.
# Works without holding a key toward the wall.
func _find_wall() -> Vector3:
	var hit := KinematicCollision3D.new()
	for i in 8:   # feel around, 45 degrees apart
		var probe := Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 8.0) * wall_reach
		# test_move checks for a hit without actually moving.
		if not player.test_move(player.global_transform, probe, hit):
			continue
		if hit.get_collider() is CharacterBody3D:   # no kicking off enemies
			continue
		var normal := hit.get_normal()
		if absf(normal.y) > 0.3:   # skip floors, ramps and ceilings
			continue
		normal = Vector3(normal.x, 0.0, normal.z).normalized()
		if block_same_wall and normal.dot(_last_normal) > 0.9:
			continue
		return normal
	return Vector3.ZERO


## Debug overlay data. Steering restrictions left over from the last wall jump.
func debug_info() -> Dictionary:
	return {
		"locked": _lock_left > 0.0,
		"wall blocked": _blocked_wall != Vector3.ZERO,
	}


func debug_hints() -> Dictionary:
	return {
		"locked": "Steering is weakened right after a wall jump.",
		"wall blocked": "Input toward the last kicked wall is ignored.",
	}
