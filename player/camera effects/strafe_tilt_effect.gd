class_name StrafeTiltEffect
extends CameraEffect
## Leans the view into sideways movement.

@export var max_angle: float = 1.8      # degrees at full running speed
@export var smoothing: float = 10.0     # higher = snappier

var _amount: float = 0.0                # -1 = moving left, 1 = moving right


func apply(delta: float, pose: Pose) -> void:
	# How much of the real velocity points to the camera's right.
	var side := player.get_real_velocity().dot(view_right())
	var target := clampf(side / player.movement.run_speed, -1.0, 1.0)
	_amount = lerpf(_amount, target, ease_factor(smoothing, delta))
	# Negative z leans right in Godot.
	pose.tilt.z -= deg_to_rad(max_angle) * _amount
