class_name CameraEffect
extends Node
## Base class for every purely visual camera effect.
## An effect never moves the camera itself. It ADDS its wishes to a Pose, and
## CameraRig applies the total once per frame, so effects can't fight each other.


## Everything the effects want for the current frame.
class Pose:
	var offset := Vector3.ZERO   # metres, relative to where you look (x = right, y = up)
	var tilt := Vector3.ZERO     # radians added to the camera (z = lean)
	var fov: float = 0.0         # degrees added to the normal field of view


@export var enabled: bool = true

var player: Player


## Called once by the rig. Override to connect signals, and call super() first.
func setup(owner_player: Player) -> void:
	player = owner_player


## Called every rendered frame. Add to "pose", never overwrite it.
func apply(_delta: float, _pose: Pose) -> void:
	pass


## Frame-rate independent blend factor for lerpf().
static func ease_factor(speed: float, delta: float) -> float:
	return 1.0 - exp(-speed * delta)


## The camera's "right" direction in the world, ignoring the effects' own tilt.
func view_right() -> Vector3:
	return player.head_pitch.global_basis.x.normalized()
