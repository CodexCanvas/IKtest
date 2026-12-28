class_name SlideEffect
extends CameraEffect
## Leans and widens the view while sliding.

@export var tilt_angle: float = 3.0      # degrees; make negative to lean the other way
@export var extra_fov: float = 6.0       # degrees
@export var smoothing: float = 10.0

var _amount: float = 0.0                 # 0 = not sliding, 1 = fully in the slide pose


func apply(delta: float, pose: Pose) -> void:
	var target := 1.0 if player.slide.sliding else 0.0
	_amount = lerpf(_amount, target, ease_factor(smoothing, delta))
	pose.tilt.z += deg_to_rad(tilt_angle) * _amount
	pose.fov += extra_fov * _amount
