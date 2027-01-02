class_name LandingTiltEffect
extends CameraEffect
## A lost-balance lean on hard landings (like Half-Life): tilts very quickly,
## then slowly straightens. Scales with the impact speed.

## Softest landing that tilts the view (m/s). Example: 10 skips normal jumps.
@export var min_fall_speed: float = 10.0
## Fall speed that gives the full tilt (m/s). Example: 25 is a huge drop.
@export var max_fall_speed: float = 25.0
## Lean at the softest hard landing, in degrees. Example: 3 is a small wobble.
@export_range(0.0, 45.0, 0.5) var min_angle: float = 3.0
## Lean at full impact, in degrees. Example: 14 feels like nearly falling.
@export_range(0.0, 45.0, 0.5) var max_angle: float = 14.0
## How fast it tips over. Example: 30 takes about a tenth of a second.
@export var tilt_speed: float = 30.0
## How fast it straightens. Example: 3 takes about a second, 1 feels dazed.
@export var recover_speed: float = 3.0

var _target: float = 0.0     # lean we are heading for, radians (+/- is the side)
var _current: float = 0.0    # lean shown now
var _tipping: bool = false   # true during the quick first part


func setup(owner_player: Player) -> void:
	super(owner_player)
	player.landed.connect(_on_landed)


func _on_landed(fall_speed: float) -> void:
	# A good roll means you kept your balance.
	var full := player.crouch.full_impact   # bad landing: ignore the speed
	if not enabled or player.roll.is_rolling() or (fall_speed < min_fall_speed and not full):
		return
	var strength := 1.0 if full \
			else clampf(inverse_lerp(min_fall_speed, max_fall_speed, fall_speed), 0.0, 1.0)
	# Lean toward the side you were drifting to; pick one if falling straight.
	var drift := player.get_real_velocity().dot(view_right())
	var side := signf(drift) if absf(drift) > 0.5 else (1.0 if randf() < 0.5 else -1.0)
	# A negative z tilt leans the view to the right.
	_target = -side * deg_to_rad(lerpf(min_angle, max_angle, strength))
	_tipping = true


func apply(delta: float, pose: Pose) -> void:
	if _tipping:
		_current = lerpf(_current, _target, ease_factor(tilt_speed, delta))
		_tipping = absf(_target - _current) > absf(_target) * 0.05
	else:
		_current = lerpf(_current, 0.0, ease_factor(recover_speed, delta))
	pose.tilt.z += _current
