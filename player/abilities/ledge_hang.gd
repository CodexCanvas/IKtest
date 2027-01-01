class_name PlayerLedgeHang
extends PlayerAbility
## Hanging from a ledge as its own state. While hanging, this ability owns the
## velocity, the look limits, the body's facing and the arms.
## Keep it LAST under $Abilities so nothing overrides it.

@export_group("Detection")
@export_flags_3d_physics var ledge_mask: int = 1   # "Static" layer only
@export var reach: float = 0.9             # how far forward we search for a wall
@export var grab_low: float = 1.4          # lowest ledge we catch, above the feet
@export var grab_high: float = 1.9         # highest ledge we catch, above the feet
@export var wall_samples: int = 6          # heights tried when looking for a wall
## How far past the front face we look for the top. Deeper values find the
## crest of round shapes such as pipes.
@export var top_depths: PackedFloat32Array = [0.03, 0.1, 0.2, 0.3]

@export_group("Hanging")
@export var hang_depth: float = 1.7        # feet this far below the ledge top
@export var hang_distance: float = 0.6     # body center to wall (avoids clipping)
@export var snap_speed: float = 15.0       # how fast we settle into place
@export var shimmy_speed: float = 2.5
@export_range(0, 180) var max_look_yaw: float = 180.0   # each side of the wall
@export_range(0, 150) var max_look_up: float = 150.0   # past 90 = behind you
@export_range(0, 90) var max_look_down: float = 60.0

## Horizontal gap to the hanging spot above which shimmying pauses.
@export var max_hand_lag: float = 0.35
## Blocked for this long = hands go back to the last spot the body reached.
@export var stuck_time: float = 0.3

@export_group("Aim")
## How far the ledge edge may be from the screen's center ray, in metres.
@export var aim_tolerance: float = 0.25

@export_group("Clearance")
@export var hand_radius: float = 0.08      # free space needed above the edge
@export var leg_clearance: float = 0.5     # lowest part of the body not checked
@export_range(0.1, 1.0) var body_radius_scale: float = 0.8

@export_group("Leaving")
@export_range(0, 180) var look_away_angle: float = 60.0  # beyond this, jump = leap
@export var leap_speed: float = 14.0
@export var climb_push: float = 2.0        # forward push to land on the ledge
@export var regrab_delay: float = 0.35     # stops instantly catching it again

@export_group("Filters")
## How directly you must face a wall to grab it (degrees off straight on).
@export_range(0, 90) var grab_facing_angle: float = 35.0
## Shrunk capsule + faster than this = sliding. Slow crouch walks still grab.
@export var slide_speed_limit: float = 6.0
@export var slide_block_time: float = 0.5   # keeps blocking just after a slide
@export var corner_turn_speed: float = 10.0 # how fast the view follows a corner







var _hanging := false
var _point: Vector3           # spot on the ledge's top edge we hold
var _normal: Vector3          # flat direction pointing out of the wall
var _cooldown := 0.0
var _floor_memory := 0.0      # > 0 shortly after leaving the floor



var _wall_ray: RayCast3D
var _top_ray: RayCast3D
var _stick: Node3D            # IK targets for both hands are its children
var _stick_rest: Transform3D  # restored when we let go
var _slide_memory := 0.0
var _body_yaw := 0.0
var _safe_point: Vector3        # last ledge spot the body actually reached
var _safe_normal: Vector3
var _stuck := 0.0               # seconds the body has been unable to follow
# Invisible shapes used only to ask "is this space empty?".
var _hand_shape := SphereShape3D.new()
var _body_shape := CapsuleShape3D.new()

## True while holding a ledge.
func is_hanging() -> bool:
	return _hanging


func _init() -> void:
	drive_priority = 1000     # must beat every other driver


func setup(owner_player: Player) -> void:
	super(owner_player)
	_wall_ray = player.get_node("LedgeWallRay")
	_top_ray = player.get_node("LedgeTopRay")
	for ray in [_wall_ray, _top_ray]:
		ray.enabled = false   # we update them by hand, only when needed
		ray.collision_mask = ledge_mask
		ray.add_exception(player)
	_stick = player.view_model.get_node("stick")


## While true, Player stops the lower-priority abilities from steering.
func drive(_delta: float) -> bool:
	return _hanging


func suspends_gravity() -> bool:
	return _hanging


## Runs last before moving, so the velocity set here is the one used.
func pre_move(delta: float) -> void:
	_cooldown = maxf(_cooldown - delta, 0.0)
	if _hanging:
		_update_hang(delta)
	elif _cooldown == 0.0:
		_try_grab()


## Runs after the other abilities, so our limits override theirs.
func post_move(delta: float) -> void:
	if player.is_on_floor():
		_floor_memory = 0.25
	else:
		_floor_memory = maxf(_floor_memory - delta, 0.0)
	if not _hanging:
		return

	# Turn the body (and the view with it) smoothly toward the current wall.
	_body_yaw = lerp_angle(_body_yaw, _wall_yaw(), minf(corner_turn_speed * delta, 1.0))
	player.set_body_around_middle(Basis(Vector3.UP, _body_yaw))
	_place_hands()


# --- Detection ---

## Feet position that stays correct even if the root is tilted.
func _feet() -> Vector3:
	return player.to_global(player.middle) - Vector3.UP * player.middle.y


## Horizontal direction the camera faces.
func _view_forward() -> Vector3:
	return -player.heading().z


func _view_yaw() -> float:
	var forward := _view_forward()
	return atan2(-forward.x, -forward.z)


## Yaw that looks straight into the wall.
func _wall_yaw() -> float:
	return atan2(_normal.x, _normal.z)


## Looks for a wall along "direction" at height "low", then for its top edge
## between "low" and "high". Returns {point, normal}, or {} if there's no ledge.
## Tries several heights from top to bottom and returns the first real ledge
## found between "low" and "high" as {point, normal}, or {} if there is none.
func _find_ledge(from: Vector3, direction: Vector3, low: float, high: float) -> Dictionary:
	for i in wall_samples:
		var t := float(i) / maxf(wall_samples - 1, 1)
		var height := lerpf(high - 0.03, low, t)

		_wall_ray.global_transform = Transform3D(Basis.IDENTITY, Vector3(from.x, height, from.z))
		_wall_ray.target_position = direction * reach
		_wall_ray.force_raycast_update()
		if not _wall_ray.is_colliding():
			continue

		# Round surfaces have tilted normals, so allow some tilt, but not
		# enough to mistake a walkable ramp for a wall.
		var normal := _wall_ray.get_collision_normal()
		if absf(normal.y) > 0.65:
			continue
		normal = Vector3(normal.x, 0.0, normal.z).normalized()
		var face := _wall_ray.get_collision_point()

		var top := _find_top(face, normal, low - 0.05, high)
		if top == -INF:
			continue
		var point := Vector3(face.x, top, face.z)
		# Reject edges buried in other geometry, or with no room to hang.
		if _is_clear(point, normal):
			return {"point": point, "normal": normal}
	return {}


## True if both the hands (just above the edge) and the hanging body fit.
func _is_clear(point: Vector3, normal: Vector3) -> bool:
	_hand_shape.radius = hand_radius
	if not _is_empty(_hand_shape, point + Vector3.UP * (hand_radius + 0.03)):
		return false

	# The legs are skipped, so low ledges near the floor still work.
	var capsule := player.collision.shape as CapsuleShape3D
	_body_shape.radius = capsule.radius * body_radius_scale
	_body_shape.height = maxf(player.stand_height - leg_clearance, _body_shape.radius * 2.0)
	var center := point + normal * hang_distance
	center.y = point.y - hang_depth + leg_clearance + _body_shape.height / 2.0
	return _is_empty(_body_shape, center)


## True if the shape, placed at "center", touches nothing on the ledge mask.
func _is_empty(shape: Shape3D, center: Vector3) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis.IDENTITY, center)
	query.collision_mask = ledge_mask
	query.exclude = [player.get_rid()]
	return player.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


## True if the center of the screen is on (or very near) this spot.
func _is_aimed_at(point: Vector3) -> bool:
	var camera := player.get_viewport().get_camera_3d()
	var to_point := point - camera.global_position
	var view := -camera.global_basis.z.normalized()
	var along := to_point.dot(view)
	# Behind the camera never counts. Otherwise measure the miss distance.
	return along > 0.0 and (to_point - view * along).length() <= aim_tolerance


## Casts down at several depths behind the face. Returns the height of the
## highest walkable spot, or -INF if there is none.
func _find_top(face: Vector3, normal: Vector3, low: float, high: float) -> float:
	var best := -INF
	for depth in top_depths:
		var spot := face - normal * depth
		_top_ray.global_transform = Transform3D(Basis.IDENTITY, Vector3(spot.x, high, spot.z))
		_top_ray.target_position = Vector3.DOWN * (high - low)
		_top_ray.force_raycast_update()
		# No hit: empty space, or the wall continues above our reach.
		if not _top_ray.is_colliding():
			continue
		if _top_ray.get_collision_normal().angle_to(Vector3.UP) <= player.floor_max_angle:
			best = maxf(best, _top_ray.get_collision_point().y)
	return best


func _try_grab() -> void:
	# Crouching (tuck jumps, sliding) never grabs.
	if player.crouch.crouching:
		return

	# There's no direct link to the slide ability yet, so detect it by its
	# effects: a shrunk capsule moving fast.
	var capsule := player.collision.shape as CapsuleShape3D
	var flat_speed := Vector2(player.velocity.x, player.velocity.z).length()
	if capsule.height < player.stand_height - 0.05 and flat_speed > slide_speed_limit:
		_slide_memory = slide_block_time
	else:
		_slide_memory = maxf(_slide_memory - get_physics_process_delta_time(), 0.0)

	if player.is_on_floor() or player.velocity.y > 0.0:
		_cancel_memory_if_jumping()
		return
	if _slide_memory > 0.0:
		return

	var feet := _feet()
	var forward := _view_forward()
	# 1. Falling toward a ledge in front of us.
	var ledge := _find_ledge(feet, forward, feet.y + grab_low, feet.y + grab_high)

	# 2. Just walked off BACKWARDS: the ledge is now at foot level, in front.
	if not _is_facing(ledge) and _floor_memory > 0.0 and player.velocity.dot(forward) < -0.5:
		ledge = _find_ledge(feet, forward, feet.y - 0.15, feet.y + 0.3)

	if _is_facing(ledge):
		_grab(ledge)


## True if there is a ledge and we are looking fairly straight at its wall.
func _is_facing(ledge: Dictionary) -> bool:
	if ledge.is_empty():
		return false
	if _view_forward().angle_to(-ledge.normal) > deg_to_rad(grab_facing_angle):
		return false
	return _is_aimed_at(ledge.point)


## A jump is not "walking off", so forget the floor when moving upward.
func _cancel_memory_if_jumping() -> void:
	if player.velocity.y > 0.0:
		_floor_memory = 0.0


# --- The hanging state ---

func _grab(ledge: Dictionary) -> void:
	_hanging = true
	_point = ledge.point
	_normal = ledge.normal
	_safe_point = _point
	_safe_normal = _normal
	_stuck = 0.0
	player.velocity = Vector3.ZERO

	# Read the view BEFORE standing the body upright.
	_body_yaw = _wall_yaw()
	var relative := angle_difference(_body_yaw, _view_yaw())
	var pitch := player.look.view_pitch()

	player.set_body_around_middle(Basis(Vector3.UP, _body_yaw))
	player.body.rotation = Vector3.ZERO
	player.look.anchor(relative, pitch, deg_to_rad(max_look_yaw),
			deg_to_rad(max_look_up), deg_to_rad(max_look_down))

	_stick_rest = _stick.transform
	_stick.get_node("stick").visible = false


func _release() -> void:
	_hanging = false
	_cooldown = regrab_delay
	_floor_memory = 0.0
	player.look.release_anchor()
	player.body.rotation = Vector3.ZERO
	_stick.transform = _stick_rest
	_stick.get_node("stick").visible = true
	player.animation_player.play("idle")


func _update_hang(delta: float) -> void:
	if Input.is_action_just_pressed("jump"):
		_jump_off()
		return
	if Input.is_action_just_pressed("move_backward"):   # S: push off and drop
		player.velocity = _normal * 2.0
		_release()
		return

	# Only move the hands on while the body is keeping up with them.
	# Height is ignored: the floor may stop the legs on low ledges.
	var gap := _point + _normal * hang_distance - _feet()
	gap.y = 0.0
	if gap.length() <= max_hand_lag:
		_stuck = 0.0
		_safe_point = _point
		_safe_normal = _normal
		_shimmy(delta)
	else:
		_stuck += delta
		if _stuck >= stuck_time:   # something is in the way: take the move back
			_point = _safe_point
			_normal = _safe_normal
			_stuck = 0.0

	# Ease toward the hanging spot. Crouch still shrinks the capsule by itself.
	var target := _point + _normal * hang_distance
	target.y = _point.y - hang_depth
	player.velocity = (target - _feet()) * snap_speed


## A/D slide along the ledge, relative to where you look, like walking.
## A/D slide along the ledge and wrap around corners.
func _shimmy(delta: float) -> void:
	var side := player.input_vector().x
	if is_zero_approx(side):
		return
	if absf(player.look.anchor_yaw) > PI / 2.0:   # looking backward mirrors left and right
		side = -side

	var step := Vector3.UP.cross(_normal) * signf(side)   # way we're moving
	var from := _point + _normal * hang_distance
	var low := _point.y - 0.3
	var high := _point.y + 0.3

	# INNER corner: a second wall is in the way, so move onto it.
	var ahead := _find_ledge(from, step, low, high)
	if not ahead.is_empty() and ahead.normal.dot(step) < -0.5 \
			and (ahead.point - from).dot(step) <= hang_distance + 0.05:
		_turn_to(ahead)
		return

	# Ledge continues: keep sliding along it.
	if not _find_ledge(from + step * 0.35, -_normal, low, high).is_empty():
		var next := _find_ledge(from + step * shimmy_speed * absf(side) * delta,
				-_normal, low, high)
		if not next.is_empty():
			var old_yaw := _wall_yaw()
			_point = next.point
			_normal = next.normal
			player.look.anchor_yaw -= angle_difference(old_yaw, _wall_yaw())   # curved walls
		return

	# OUTER corner: reach past the end and look back for the side face.
	var around := _find_ledge(_point + step * 0.45 - _normal * 0.2, -step, low, high)
	if not around.is_empty() and around.normal.dot(step) > 0.5:
		_turn_to(around)


## Switches to another wall and turns the view along with it.
func _turn_to(ledge: Dictionary) -> void:
	_point = ledge.point
	_normal = ledge.normal   # post_move() turns the body toward it


func _jump_off() -> void:
	# Judge by where the view really points: looking up past 90 means behind.
	var view := -player.head_pitch.global_basis.z
	var flat := Vector3(view.x, 0.0, view.z).normalized()
	if flat.angle_to(-_normal) <= deg_to_rad(look_away_angle):
		# Facing the wall: jump just high enough to clear the ledge.
		var gravity := -player.get_gravity().y * player.movement.gravity_scale
		player.velocity = Vector3.UP * sqrt(2.0 * gravity * (hang_depth + 0.35))
		player.velocity -= _normal * climb_push
	else:
		# Looking elsewhere: launch where the camera aims.
		var aim := -player.head_pitch.global_basis.z
		player.velocity = aim * leap_speed
		player.velocity.y = maxf(player.velocity.y, 3.0)
	_release()


## Moves the stick onto the ledge; the IK arms follow their targets.
func _place_hands() -> void:
	player.animation_player.pause()   # otherwise idle/swing would move the stick
	var right := Vector3.UP.cross(_normal)
	# The two targets are spread along the stick's Y, so lay Y along the ledge.
	var hands := Basis(right.cross(_normal), right, _normal)
	_stick.global_basis = hands.scaled(player.view_model.global_basis.get_scale())
	_stick.global_position = _point + right * 0.06   # centers the two hands


## Debug overlay data. "slide block" = grabbing is still disabled by a recent slide.
func debug_info() -> Dictionary:
	return {
		"hanging": is_hanging(),
		"cooldown": _cooldown > 0.0,
		"slide block": _slide_memory > 0.0,
	}


func debug_hints() -> Dictionary:
	return {
		"hanging": "Holding a ledge.",
		"cooldown": "Just let go, so it cannot grab yet.",
		"slide block": "A recent slide still blocks grabbing.",
	}
