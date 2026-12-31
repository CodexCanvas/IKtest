class_name MouseSettings
extends Resource
## All mouse tuning: one MouseAxisSettings per state (ground/air) and axis.
## X = left/right, Y = up/down. Save it as a .tres to keep your values.

@export_group("Ground")
@export var ground_x: MouseAxisSettings = MouseAxisSettings.new()
@export var ground_y: MouseAxisSettings = MouseAxisSettings.new()

@export_group("Air")
## Used whenever the feet are off the floor, ledge hanging included.
@export var air_x: MouseAxisSettings = MouseAxisSettings.new()
@export var air_y: MouseAxisSettings = MouseAxisSettings.new()


## The left/right settings for the current state.
func x_axis(airborne: bool) -> MouseAxisSettings:
	return air_x if airborne else ground_x


## The up/down settings for the current state.
func y_axis(airborne: bool) -> MouseAxisSettings:
	return air_y if airborne else ground_y
