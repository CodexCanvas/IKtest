class_name Player
extends CharacterBody3D
## The player's "core". It owns the body (capsule, head, rotation helpers) and
## runs the ability nodes found under $Abilities. It contains NO move logic:
## to add a move, make a new PlayerAbility and add it under $Abilities.

## Sent on a hard landing without a roll. Connect your health system to this.
signal fall_damage_taken(amount: float)
## Sent on every touchdown. Purely visual systems listen to this.
signal landed(fall_speed: float)

# The debug overlay reads "head" and "animation_player", so keep those names.
@onready var head: Node3D = $Head                       # position only (crouch height)
@onready var head_yaw: Node3D = $Head/HeadOffset/YRotator              # look left/right, apart from the body
@onready var head_pitch: Node3D = $Head/HeadOffset/YRotator/XRotator   # look up/down; holds the camera
@onready var body: Node3D = $Body                       # visuals that turn on their own
@onready var animation_player: AnimationPlayer = $Body/view_model/AnimationPlayer
@onready var view_model: Node3D = $Body/view_model
@onready var collision: CollisionShape3D = $CollisionShape3D
@onready var _capsule_mesh: Node3D = get_node_or_null("CollisionShape3D/MeshInstance3D")
@onready var ledge_grabber: CollisionShape3D = $LedgeGrabber

# Direct references for abilities that need to talk to each other.
# They are filled in _ready() from the children of $Abilities.
var look: PlayerLook
var roll: PlayerRoll
var crouch: PlayerCrouch
var slide: PlayerSlide
var wall_jump: PlayerWallJump
var jump: PlayerJump
var movement: PlayerMovement
var dash: PlayerDash
var flip_jump: PlayerFlipJump
var ledge_grab: PlayerLedgeGrab
var _grabber_offset: float

## Middle of the capsule, measured from the feet. The body flips around it.
var middle: Vector3
## Capsule height when standing, read from the scene.
var stand_height: float

var _abilities: Array[PlayerAbility] = []   # scene order = update order
var _drivers: Array[PlayerAbility] = []     # same nodes, highest priority first


func _ready() -> void:
	# Own copy of the capsule, so shrinking it affects nothing else.
	collision.shape = collision.shape.duplicate()
	stand_height = (collision.shape as CapsuleShape3D).height
	middle = collision.position
	_grabber_offset = ledge_grabber.position.y - middle.y
	
	# Stick to the floor on fast down ramps instead of skipping off them.
	floor_snap_length = 0.5

	# First pass: collect every ability and remember the known ones.
	for child in $Abilities.get_children():
		if not child is PlayerAbility:
			continue
		_abilities.append(child)
		if child is PlayerLook: look = child
		elif child is PlayerRoll: roll = child
		elif child is PlayerCrouch: crouch = child
		elif child is PlayerSlide: slide = child
		elif child is PlayerWallJump: wall_jump = child
		elif child is PlayerJump: jump = child
		elif child is PlayerMovement: movement = child
		elif child is PlayerDash: dash = child
		elif child is PlayerFlipJump: flip_jump = child
		elif child is PlayerLedgeGrab: ledge_grab = child

	_drivers = _abilities.duplicate()
	_drivers.sort_custom(func(a, b): return a.drive_priority > b.drive_priority)

	# Second pass: every reference exists now, so abilities can safely set up.
	for ability in _abilities:
		ability.setup(self)


# One physics tick. The order of these steps matters.
func _physics_process(delta: float) -> void:
	_apply_gravity(delta)

	# 1. Every ability reads input and updates its own state.
	for ability in _abilities:
		ability.physics_update(delta)

	# 2. Only ONE ability steers the velocity: the first that accepts.
	for ability in _drivers:
		if ability.drive(delta):
			break

	# Last chance to adjust position or velocity before the body moves.
	for ability in _abilities:
		ability.pre_move(delta)

	# 3. Move, noting the fall speed before the floor stops us.
	var was_airborne := not is_on_floor()
	var fall_speed := -velocity.y
	move_and_slide()
	if was_airborne and is_on_floor():
		# Catching a ledge is a gentle touchdown: abilities still reset,
		# but there's no fall damage and no hard-landing effects.
		if ledge_grab and ledge_grab.is_hanging():
			fall_speed = 0.0
		for ability in _abilities:
			ability.landed(fall_speed)
		# Emitted after the abilities, so a landing roll has already started.
		landed.emit(fall_speed)
	
		
	# 4. Anything that needs the final position.
	for ability in _abilities:
		ability.post_move(delta)


func _apply_gravity(delta: float) -> void:
	if is_on_floor():
		return
	# Any ability may switch gravity off (the dash does).
	for ability in _abilities:
		if ability.suspends_gravity():
			return
	velocity += get_gravity() * movement.gravity_scale * delta


# --- Input helpers ---

## Raw movement keys as a 2D vector.
func input_vector() -> Vector2:
	return Input.get_vector("move_left", "move_right", "move_forward", "move_backward")


## Flat basis pointing where the player is heading.
func heading() -> Basis:
	return look.heading()


## The direction the movement keys point, in world space.
func input_direction() -> Vector3:
	var keys := input_vector()
	return heading() * Vector3(keys.x, 0.0, keys.y)


# --- Body helpers ---

## True when the body is not tilted.
func is_upright() -> bool:
	return global_basis.y.angle_to(Vector3.UP) < 0.001


## The body and view may tumble, but the collision capsule always stands
## straight, so floors and walls behave the same.
func keep_capsule_upright() -> void:
	collision.global_basis = Basis.IDENTITY
	# The grabber sits straight above the capsule's middle in WORLD space,
	# however far the root is tilted.
	ledge_grabber.global_transform = Transform3D(
			Basis.IDENTITY, to_global(middle) + Vector3.UP * _grabber_offset)


## Zeroes the head's yaw, offsetting the visuals so they don't visibly snap
## when the root then turns to face where the head was looking.
func center_head_yaw() -> void:
	body.rotation.y -= head_yaw.rotation.y
	head_yaw.rotation.y = 0.0


## Sets the body's rotation while keeping the middle of the capsule still.
func set_body_around_middle(body: Basis) -> void:
	var pivot := to_global(middle)
	global_basis = body.orthonormalized()
	global_position = pivot - global_basis * middle
	keep_capsule_upright()


## Turns the body around a world axis, pivoting on the capsule's middle.
func rotate_around_middle(axis: Vector3, angle: float) -> void:
	set_body_around_middle(Basis(axis, angle) * global_basis)


## Sets the capsule's height and how far its middle is above the feet.
func resize_capsule(height: float, middle_height: float) -> void:
	(collision.shape as CapsuleShape3D).height = height
	middle = Vector3(0.0, middle_height, 0.0)
	collision.position = middle
	keep_capsule_upright()
	if _capsule_mesh:
		_capsule_mesh.scale.y = height / stand_height   # keep debug mesh matching
