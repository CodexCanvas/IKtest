class_name DebugCameraPanel
extends DebugPanel
## Shows the debug camera's view. A SubViewport can only draw from a camera
## inside it, so MirrorCamera copies the player's debug camera every frame.

@onready var _view: SubViewport = %View
@onready var _mirror: Camera3D = %MirrorCamera

var _source: Camera3D


## Chooses the camera to copy. Without one the panel hides itself.
func follow(source: Camera3D) -> void:
	_source = source
	visible = source != null


## Renders the view only while it can be seen, to save performance.
func set_rendering(on: bool) -> void:
	_view.render_target_update_mode = (
			SubViewport.UPDATE_ALWAYS if on and _source else SubViewport.UPDATE_DISABLED)


func _process(_delta: float) -> void:
	if not is_instance_valid(_source):
		return
	_mirror.global_transform = _source.global_transform
	_mirror.projection = _source.projection
	_mirror.fov = _source.fov
	_mirror.size = _source.size       # used by orthogonal projection
	_mirror.near = _source.near
	_mirror.far = _source.far
	_mirror.cull_mask = _source.cull_mask
