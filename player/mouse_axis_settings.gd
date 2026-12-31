class_name MouseAxisSettings
extends Resource
## Mouse feel for ONE axis in ONE state (for example: airborne, up/down).
## MouseSettings holds four of these. All the per-axis maths lives here.

@export_group("Sensitivity")
## Degrees turned per pixel of mouse movement.
@export var sensitivity: float = 0.3

@export_group("Filtering")
## Frames that moved less than this many pixels are ignored. 0 = off.
@export var deadzone_pixels: float = 0.0
## Seconds of smoothing. Higher = softer but laggier. 0 = off (raw).
@export_range(0.0, 0.2, 0.001) var smoothing_time: float = 0.0

@export_group("Acceleration")
## Extra gain per 1000 pixels/second above the threshold. 0 = off.
@export var acceleration: float = 0.0
## Mouse speed (pixels/second) where acceleration starts.
@export var acceleration_threshold: float = 1000.0
## Acceleration can never multiply movement by more than this.
@export var max_acceleration_gain: float = 2.0

@export_group("Limits")
## Fastest the view can turn, in degrees per second. 0 = no limit.
@export var max_turn_speed: float = 0.0


## Fraction of the waiting movement to apply this frame (1 = all of it).
func smoothing_weight(delta: float) -> float:
	if smoothing_time <= 0.0:
		return 1.0
	return 1.0 - exp(-delta / smoothing_time)


## Turns this axis' pixels into radians: deadzone, acceleration,
## sensitivity, then the speed limit.
func to_angle(pixels: float, delta: float) -> float:
	if absf(pixels) <= deadzone_pixels or delta <= 0.0:
		return 0.0
	# Speed is measured per second, so frame rate doesn't change the feel.
	var excess := maxf(absf(pixels) / delta - acceleration_threshold, 0.0)
	var gain := minf(1.0 + acceleration * excess / 1000.0, max_acceleration_gain)
	# Negative: moving the mouse right/down turns the view right/down.
	var degrees := -pixels * gain * sensitivity
	if max_turn_speed > 0.0:
		# Movement over the limit is discarded, not saved for later.
		var limit := max_turn_speed * delta
		degrees = clampf(degrees, -limit, limit)
	return deg_to_rad(degrees)
