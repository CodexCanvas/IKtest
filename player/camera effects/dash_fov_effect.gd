class_name DashFovEffect
extends CameraEffect
## Widens the view during a dash.

@export var extra_fov: float = 8.0       # degrees
@export var kick_speed: float = 30.0     # how fast it widens
@export var settle_speed: float = 8.0    # how fast it returns

var _fov: float = 0.0


func apply(delta: float, pose: Pose) -> void:
	var dashing := player.dash.is_dashing()
	var target := extra_fov if dashing else 0.0
	var speed := kick_speed if dashing else settle_speed
	_fov = lerpf(_fov, target, ease_factor(speed, delta))
	pose.fov += _fov
