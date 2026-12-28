class_name CameraRig
extends Node
## Runs the CameraEffect children and applies their combined result.
## Place it as a direct child of Player. It only changes the picture:
## never velocity, the body or the aim.

## Master strength for all effects (0 = off). Useful as a comfort setting.
@export_range(0.0, 2.0) var intensity: float = 1.0

var _player: Player
var _offset_node: Node3D     # HeadOffset: receives position changes
var _camera: Camera3D        # receives tilt and FOV
var _base_offset: Vector3
var _base_rotation: Vector3
var _base_fov: float
var _effects: Array[CameraEffect] = []


func _ready() -> void:
	set_process(false)       # wait until everything is set up
	_player = get_parent() as Player
	# Children are ready before their parent, so wait for the Player.
	if not _player.is_node_ready():
		await _player.ready

	_offset_node = _player.head.get_node("HeadOffset")
	_camera = _player.head_pitch.get_node("Camera3D")
	# Remember the scene's values; effects are added on top of them.
	_base_offset = _offset_node.position
	_base_rotation = _camera.rotation
	_base_fov = _camera.fov

	for child in get_children():
		if child is CameraEffect:
			_effects.append(child)
			child.setup(_player)
	set_process(true)


# Every rendered frame, so motion stays smooth on high refresh rate screens.
func _process(delta: float) -> void:
	var pose := CameraEffect.Pose.new()   # starts empty each frame
	for effect in _effects:
		if effect.enabled:
			effect.apply(delta, pose)

	# HeadOffset sits above YRotator, so turn the offset to match the view's yaw.
	var yaw := Basis(Vector3.UP, _player.head_yaw.rotation.y)
	_offset_node.position = _base_offset + yaw * pose.offset * intensity
	_camera.rotation = _base_rotation + pose.tilt * intensity
	_camera.fov = _base_fov + pose.fov * intensity
