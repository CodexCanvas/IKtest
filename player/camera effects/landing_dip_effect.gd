class_name LandingDipEffect
extends CameraEffect
## Dips the view on landing, deeper the faster you fell.

## Slower landings do nothing (m/s). Example: 3 ignores steps and curbs.
@export var min_fall_speed: float = 3.0
## Fall speed that gives the deepest dip (m/s). Example: 20 is a big drop.
@export var max_fall_speed: float = 20.0
## Dip for the softest landing that counts, in metres. Example: 0.1 makes a
## normal jump clearly visible.
@export var min_dip: float = 0.1
## Deepest dip, in metres. Example: 0.4 is a heavy knee bend.
@export var max_dip: float = 0.4
## How sharply the view drops. Example: 20 is snappy, 8 is soft.
@export var down_speed: float = 20.0
## Metres per second back up. Example: 0.6 recovers a big dip in under a second.
@export var recover_speed: float = 0.6

var _target: float = 0.0        # depth we are heading for
var _current: float = 0.0       # depth shown now
var _dropping: bool = false     # true until the view has reached the bottom


func setup(owner_player: Player) -> void:
	super(owner_player)
	player.landed.connect(_on_landed)


func _on_landed(fall_speed: float) -> void:
	# The landing roll already moves the view, so don't add a dip to it.
	var full := player.crouch.full_impact   # bad landing: ignore the speed
	if not enabled or player.roll.is_rolling() or (fall_speed < min_fall_speed and not full):
		return
	var strength := 1.0 if full \
			else clampf(inverse_lerp(min_fall_speed, max_fall_speed, fall_speed), 0.0, 1.0)
	_target = lerpf(min_dip, max_dip, strength)
	_dropping = true


func apply(delta: float, pose: Pose) -> void:
	_current = lerpf(_current, _target, ease_factor(down_speed, delta))
	# Rise only after the bottom is reached, otherwise recovery eats the dip.
	if _dropping:
		_dropping = _current < _target * 0.95
	else:
		_target = move_toward(_target, 0.0, recover_speed * delta)
	pose.offset.y -= _current
