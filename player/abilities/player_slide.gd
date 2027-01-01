class_name PlayerSlide
extends PlayerAbility
## Sliding: starts from a crouch while running. Friction, slopes and steering.

@export var slide_min_speed: float = 6.0        # need this speed to start
@export var slide_friction: float = 6.0         # speed lost per second on flat ground
@export var slide_slope_strength: float = 1.5   # how much slopes change speed
@export var slide_max_speed: float = 20.0       # limit on long ramps
@export var slide_steering: float = 1.0         # turn rate, radians per second

var sliding: bool = false


func _init() -> void:
	drive_priority = 20


# Must sit AFTER the Crouch node, because it uses crouch.just_landed.
func physics_update(_delta: float) -> void:
	var held := Input.is_action_pressed("crouch")
	var fresh := Input.is_action_just_pressed("crouch") or player.crouch.just_landed
	var on_floor := player.is_on_floor()

	if held and fresh and on_floor and player.is_upright() and player.movement.running \
			and not sliding and not player.roll.is_rolling():
		player.dash.end()   # crouching mid-dash turns straight into a slide
		if Vector2(player.velocity.x, player.velocity.z).length() >= slide_min_speed:
			sliding = true

	# Letting go or leaving the ground stops it.
	if sliding and (not held or not on_floor):
		sliding = false


func stop() -> void:
	sliding = false


## Jumping ends a slide. You keep up to running speed, nothing extra.
func end_for_jump() -> void:
	if not sliding:
		return
	sliding = false
	var flat := Vector3(player.velocity.x, 0.0, player.velocity.z) \
			.limit_length(player.movement.run_speed)
	player.velocity.x = flat.x
	player.velocity.z = flat.z


func drive(delta: float) -> bool:
	if not sliding:
		return false
	var flat := Vector3(player.velocity.x, 0.0, player.velocity.z)

	# Friction slows the slide.
	flat = flat.limit_length(move_toward(flat.length(), 0.0, slide_friction * delta))

	# Slopes: downhill adds speed, uphill takes it away.
	var downhill := Vector3.DOWN.slide(player.get_floor_normal())
	var pull := player.get_gravity().length() * player.movement.gravity_scale * slide_slope_strength
	flat += Vector3(downhill.x, 0.0, downhill.z) * pull * delta
	flat = flat.limit_length(slide_max_speed)

	# Steering only turns; it never adds speed.
	var wish := player.input_direction()
	if wish != Vector3.ZERO and flat != Vector3.ZERO:
		var angle := flat.signed_angle_to(wish, Vector3.UP)
		if absf(angle) < deg_to_rad(120):   # holding backwards is ignored
			var step := slide_steering * delta
			flat = flat.rotated(Vector3.UP, clampf(angle, -step, step))

	player.velocity.x = flat.x
	player.velocity.z = flat.z

	# Too slow, and no slope to speed us up: the slide and the run are over.
	if flat.length() <= player.crouch.crouch_speed and downhill.length() < 0.1:
		sliding = false
		player.movement.running = false
	return true


## Debug overlay data. Whether the slide is currently steering the player.
func debug_info() -> Dictionary:
	return {
		"sliding": sliding,
	}


func debug_hints() -> Dictionary:
	return {
		"sliding": "The slide is steering the player.",
	}
