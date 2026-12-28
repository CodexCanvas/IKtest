class_name WallJumpTiltEffect
extends CameraEffect
## A quick lean away from the wall when you kick off it.

@export var angle: float = 4.0           # degrees
@export var attack_speed: float = 20.0   # how fast the lean comes in
@export var decay_speed: float = 4.0     # how fast it fades out

var _target: float = 0.0    # -1..1, the sign is the side
var _current: float = 0.0


func setup(owner_player: Player) -> void:
	super(owner_player)
	player.wall_jump.wall_jumped.connect(_on_wall_jumped)


func _on_wall_jumped(normal: Vector3) -> void:
	# The normal points away from the wall. Positive = the wall is on your left.
	# A wall straight ahead gives nearly zero, so there is no lean.
	_target = normal.dot(view_right())


func apply(delta: float, pose: Pose) -> void:
	_current = lerpf(_current, _target, ease_factor(attack_speed, delta))
	_target = lerpf(_target, 0.0, ease_factor(decay_speed, delta))
	pose.tilt.z -= deg_to_rad(angle) * _current
