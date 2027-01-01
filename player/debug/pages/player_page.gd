extends DebugPage
## Movement, collisions, view direction and animation.

## How far the "Looking at" ray reaches, in metres.
## Example: 100 covers a large arena.
@export_range(1.0, 1000.0) var look_distance: float = 100.0


func build_rows(player: Player) -> Array:
	if not is_instance_valid(player):
		return [[DebugText.item("Player", "not found")]]

	var pos := player.global_position
	var vel := player.velocity
	var move := player.input_vector()

	var rows: Array = [
		[DebugText.item("Position", "%.2f, %.2f, %.2f" % [pos.x, pos.y, pos.z], "Where the player's feet are in the world, in metres.")],
		[DebugText.item("Velocity", "%.2f, %.2f, %.2f" % [vel.x, vel.y, vel.z], "Speed on each axis, in m/s. Y is up.")],
		[DebugText.item("Ground speed", "%.2f m/s" % Vector2(vel.x, vel.z).length(), "Horizontal speed only, so jumping doesn't inflate it.")],
		[DebugText.item("Real speed", "%.2f m/s" % player.get_real_velocity().length(), "What the body actually moved at. Differs when blocked.")],
		[DebugText.item("Distance from origin", "%.2f m" % pos.length(), "Straight line distance from the world's center.")],
		[DebugText.item("Move input", "%.2f, %.2f" % [move.x, move.y], "Movement keys as a direction. Diagonals are normalized to 0.71.")],
		[],
		[
			DebugText.item("Floor", player.is_on_floor(), "Touched a floor on the last move."),
			DebugText.item("Wall", player.is_on_wall(), "Touched a wall on the last move."),
			DebugText.item("Ceiling", player.is_on_ceiling(), "Touched a ceiling on the last move."),
		],
	]
	if player.is_on_floor():
		rows.append([DebugText.item("Floor angle", "%.1f deg" % rad_to_deg(player.get_floor_angle()), "Slope of the floor. 0 is flat.")])
	rows.append([DebugText.item("Slide collisions", player.get_slide_collision_count(), "Surfaces hit on the last move.")])
	rows.append([DebugText.item("Gravity", "%.2f m/s2" % player.get_gravity().length(), "Project gravity, before the player's gravity scale.")])
	rows.append([])
	rows.append([
		DebugText.item("Head yaw", "%.1f" % player.head_yaw.rotation_degrees.y, "YRotator: left/right, relative to the root."),
		DebugText.item("Head pitch", "%.1f" % player.head_pitch.rotation_degrees.x, "XRotator: up/down."),
	])
	rows.append([DebugText.item("Body offset", "%.1f" % _body_offset(player), "Angle of the visible body from where you look. 0 = aligned.")])
	rows.append([DebugText.item("Looking at", _look_target(player), "First collider in the middle of the screen.")])
	if player.animation_player:
		var animation := String(player.animation_player.current_animation)
		var text := "none" if animation.is_empty() else "%s (%.2f s)" % [
				animation, player.animation_player.current_animation_position]
		rows.append([DebugText.item("Animation", text, "Animation playing and its time.")])
	return rows


# Degrees between the view and the visible body, measured flat on the ground.
func _body_offset(player: Player) -> float:
	var view := -player.head_yaw.global_basis.z
	var body := -player.body.global_basis.z
	view.y = 0.0
	body.y = 0.0
	if view.is_zero_approx() or body.is_zero_approx():
		return 0.0   # pointing straight up or down
	return rad_to_deg(view.signed_angle_to(body, Vector3.UP))


func _look_target(player: Player) -> String:
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return "no camera"
	var from := camera.global_position
	var query := PhysicsRayQueryParameters3D.create(
			from, from - camera.global_basis.z * look_distance)
	query.exclude = [player.get_rid()]
	var hit := camera.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return "nothing"
	return "%s (%.2f m)" % [hit.collider.name, from.distance_to(hit.position)]
