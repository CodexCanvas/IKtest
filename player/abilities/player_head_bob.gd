class_name PlayerHeadBob
extends PlayerAbility
## Bobs the view while walking and running. Purely visual: it never touches
## velocity, the body or the head, so it can't disturb aiming or other moves.

## Sent each time a foot lands. Handy for footstep sounds later.
signal footstep

@export_group("Height of the bob (metres)")
@export var walk_height: float = 0.06
@export var run_height: float = 0.11
@export var sway_ratio: float = 0.6          # sideways sway, as a share of the height
@export var crouch_scale: float = 0.5        # weaker while crouch-walking

@export_group("Rhythm")
@export var walk_step_length: float = 2.2    # metres covered per step
@export var run_step_length: float = 3.2     # longer strides when running
@export var blend_speed: float = 8.0         # how quickly the bob fades in and out

var _camera: Camera3D
var _steps: float = 0.0       # steps taken, wraps every 2 (left + right)
var _height: float = 0.0      # current bob height, eased toward the target


func setup(owner_player: Player) -> void:
	super(owner_player)
	_camera = player.head_pitch.get_node("Camera3D")


# Runs every rendered frame (not every physics tick) so the motion is smooth
# on high refresh rate screens. Safe here because it only affects the picture.
func _process(delta: float) -> void:
	if not _camera:
		return

	# Real speed, so running into a wall doesn't bob.
	var real := player.get_real_velocity()
	var speed := Vector2(real.x, real.z).length()

	# 0 = walking, 1 = full running speed.
	var movement := player.movement
	var run_amount := clampf(inverse_lerp(movement.move_speed, movement.run_speed, speed), 0.0, 1.0)

	var target := 0.0
	if _is_stepping(speed):
		target = lerpf(walk_height, run_height, run_amount)
		if player.crouch.crouching:
			target *= crouch_scale

		# Advance the rhythm by distance travelled, not by time.
		var before := floori(_steps)
		_steps += speed * delta / lerpf(walk_step_length, run_step_length, run_amount)
		if floori(_steps) != before:
			footstep.emit()
		_steps = fposmod(_steps, 2.0)

	_height = lerpf(_height, target, 1.0 - exp(-blend_speed * delta))

	# Offsets shift the picture without moving the camera node itself.
	# Lowest point on each footfall; sway goes one way per step.
	_camera.v_offset = -cos(_steps * TAU) * _height
	_camera.h_offset = sin(_steps * PI) * _height * sway_ratio


# Only bob when the feet are actually walking.
func _is_stepping(speed: float) -> bool:
	return player.is_on_floor() and speed > 0.5 \
			and not player.slide.sliding \
			and not player.roll.is_rolling() \
			and not player.dash.is_dashing()
