class_name PlayerStepClimb
extends PlayerAbility
## Walks up small steps and clips onto ledges, then smooths the view so the
## snap isn't felt. Stepping DOWN is done by Player.floor_snap_length; this
## node only smooths it.

@export var step_height: float = 0.3          # tallest step climbed, metres
@export var probe_distance: float = 0.2       # how far onto a step we look for footing

@export_group("Mid-air ledge clips")
@export var catch_max_rise: float = 2.0       # no catching while rising faster than this
@export var catch_max_fall: float = 12.0      # or falling faster (keeps fall damage real)

@export_group("View smoothing")
@export var smooth_speed: float = 12.0        # higher = view catches up sooner
@export var down_threshold: float = 0.12      # drops bigger than this get smoothed

var _offset: float = 0.0          # how far the visuals lag behind the body
var _last_y: float = 0.0
var _was_on_floor: bool = false


func pre_move(delta: float) -> void:
	# Remember where we started, to spot downward snaps in post_move().
	_last_y = player.global_position.y
	_was_on_floor = player.is_on_floor() and player.velocity.y <= 0.0

	var on_floor := player.is_on_floor()
	if not on_floor and (player.velocity.y > catch_max_rise or player.velocity.y < -catch_max_fall):
		return

	# Where the player WANTS to go. Velocity alone isn't enough: touching a step
	# makes move_and_slide() remove the speed that was pushing into it.
	var flat := Vector3(player.velocity.x, 0.0, player.velocity.z)
	var wish := player.input_direction()
	if wish == Vector3.ZERO or player.dash.is_dashing() or player.slide.sliding:
		wish = flat
	if wish.is_zero_approx():
		return
	var motion := wish.normalized() * maxf(flat.length() * delta, 0.05)

	var start := player.global_transform
	var hit := KinematicCollision3D.new()
	var min_floor_y := cos(player.floor_max_angle)

	# 0. Is something actually in the way, and too steep to just walk up?
	# Ask for several contacts: on stairs we touch a tread and a riser at once.
	if not player.test_move(start, motion, hit, 0.001, false, 4):
		return
	# Pick the contact that blocks us: too steep to walk, and facing our way.
	var normal := Vector3.ZERO
	for i in hit.get_collision_count():
		var n := hit.get_normal(i)
		if n.y < min_floor_y and n.dot(motion) < 0.0 and not hit.get_collider(i) is CharacterBody3D:
			normal = n
			break
	if normal == Vector3.ZERO:
		return
	# Probe straight INTO the obstacle, whatever angle we arrived at.
	var into := -Vector3(normal.x, 0.0, normal.z).normalized()
	if into == Vector3.ZERO or wish.normalized().dot(into) < 0.2:
		return   # ceiling, or only brushing past it

	# 1. UP: as far as headroom allows, plus a hair to clear the edge.
	var up := step_height + 0.02
	if player.test_move(start, Vector3.UP * up, hit):
		up = hit.get_travel().y
	var raised := start.translated(Vector3.UP * up)

	# 2. FORWARD: still blocked means it's a wall, not a step.
	var forward := into * probe_distance
	if player.test_move(raised, forward, hit):
		return

	# 3. DOWN: there must be walkable ground on top.
	if not player.test_move(raised.translated(forward), Vector3.DOWN * up, hit, 0.001, false, 4):
		return
	# Any walkable contact will do; another may be brushing the next riser.
	var has_footing := false
	for i in hit.get_collision_count():
		if hit.get_normal(i).y >= min_floor_y:
			has_footing = true
	if not has_footing:
		return
	var rise := up + hit.get_travel().y
	if rise < 0.01 or rise > step_height + 0.01:
		return

	# Put the body on top of the step.
	player.global_position += Vector3.UP * rise + forward
	player.velocity.y = 0.0
	_offset -= rise   # the view stays behind, then glides up
	_last_y = player.global_position.y


func post_move(_delta: float) -> void:
	# Grounded before and after, but noticeably lower: we stepped down.
	var change := player.global_position.y - _last_y
	if _was_on_floor and player.is_on_floor() and change < -down_threshold:
		_offset -= change


# Every rendered frame, ease the visuals back to the body. These two Y positions
# are used by nothing else (crouch moves Head and view_model instead).
func _process(delta: float) -> void:
	if not player:
		return
	_offset = clampf(lerpf(_offset, 0.0, 1.0 - exp(-smooth_speed * delta)), -0.5, 0.5)
	player.head_yaw.position.y = _offset
	player.body.position.y = _offset


## Debug overlay data. How far the view still lags behind the body after a step.
func debug_info() -> Dictionary:
	return {
		"view offset": "%.2f" % _offset,
	}


func debug_hints() -> Dictionary:
	return {
		"view offset": "How far the view lags behind the body after a step.",
	}
