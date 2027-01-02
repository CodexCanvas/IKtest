class_name BreathingEffect
extends CameraEffect
## A slow rise and fall of the view while standing still.

## Vertical movement in metres. Example: 0.012 is subtle, 0.03 is out of breath.
@export_range(0.0, 0.1, 0.001) var height: float = 0.012
## Head nod in degrees, in step with the rise. Example: 0.25 is barely visible.
@export_range(0.0, 2.0, 0.05) var nod_degrees: float = 0.25
## Breaths per minute. Example: 14 is calm, 30 is winded.
@export_range(4.0, 60.0, 1.0) var breaths_per_minute: float = 14.0
## How quickly breathing fades in and out. Example: 2 takes about a second.
@export var blend_speed: float = 2.0
## Below this speed (m/s) you count as standing still. Example: 0.3.
@export var still_speed: float = 0.3

var _phase: float = 0.0    # position in the breath, 0 to 1
var _weight: float = 0.0   # 0 = off, 1 = full breathing


func apply(delta: float, pose: Pose) -> void:
	# Real speed, so pushing against a wall still counts as standing still.
	var still := player.is_on_floor() \
			and player.get_real_velocity().length() < still_speed \
			and not player.roll.is_rolling()
	_weight = lerpf(_weight, 1.0 if still else 0.0, ease_factor(blend_speed, delta))
	_phase = fposmod(_phase + delta * breaths_per_minute / 60.0, 1.0)

	var wave := sin(_phase * TAU) * _weight
	# Added to the pose, so it mixes with the other effects.
	pose.offset.y += wave * height
	pose.tilt.x += wave * deg_to_rad(nod_degrees)
