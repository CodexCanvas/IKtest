class_name LandingDipEffect
extends CameraEffect
## Dips the view on landing, deeper the faster you fell.

@export var min_fall_speed: float = 6.0    # slower landings do nothing
@export var max_fall_speed: float = 20.0   # at this speed the dip is deepest
@export var max_dip: float = 0.22          # metres
@export var down_speed: float = 25.0       # how sharply the view drops
@export var recover_speed: float = 1.0     # metres per second back up

var _target: float = 0.0    # depth we are heading for
var _current: float = 0.0   # depth shown now


func setup(owner_player: Player) -> void:
	super(owner_player)
	player.landed.connect(_on_landed)


func _on_landed(fall_speed: float) -> void:
	# The landing roll already moves the view, so don't add a dip to it.
	if not enabled or player.roll.is_rolling():
		return
	var strength := clampf(inverse_lerp(min_fall_speed, max_fall_speed, fall_speed), 0.0, 1.0)
	_target = max_dip * strength


func apply(delta: float, pose: Pose) -> void:
	_current = lerpf(_current, _target, ease_factor(down_speed, delta))
	_target = move_toward(_target, 0.0, recover_speed * delta)
	pose.offset.y -= _current
