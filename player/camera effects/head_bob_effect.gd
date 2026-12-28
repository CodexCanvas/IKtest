class_name HeadBobEffect
extends CameraEffect
## Bobs the view while walking and running.

## Sent each time a foot lands. Handy for footstep sounds later.
signal footstep

@export_group("Height of the bob (metres)")
@export var walk_height: float = 0.05
@export var run_height: float = 0.09
@export var sway_ratio: float = 0.6          # sideways sway, as a share of the height
@export var crouch_scale: float = 0.5        # weaker while crouched

@export_group("Rhythm")
@export var walk_step_length: float = 2.2    # metres covered per step
@export var run_step_length: float = 3.2     # longer strides when running
@export var blend_speed: float = 8.0         # how quickly the bob fades in and out

var _steps: float = 0.0       # steps taken, wraps every 2 (left + right)
var _height: float = 0.0      # current bob height, eased toward the target


func apply(delta: float, pose: Pose) -> void:
	# Real speed, so running into a wall doesn't bob.
	var real := player.get_real_velocity()
	var speed := Vector2(real.x, real.z).length()
	var movement := player.movement
	# 0 = walking, 1 = full running speed.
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

	_height = lerpf(_height, target, ease_factor(blend_speed, delta))
	# Lowest point on each footfall; sway goes one way per step.
	pose.offset.y += -cos(_steps * TAU) * _height
	pose.offset.x += sin(_steps * PI) * _height * sway_ratio


# Only bob when the feet are actually walking.
func _is_stepping(speed: float) -> bool:
	return player.is_on_floor() and speed > 0.5 \
			and not player.slide.sliding \
			and not player.roll.is_rolling() \
			and not player.dash.is_dashing()
