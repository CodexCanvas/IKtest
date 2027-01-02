class_name PlayerBodyTurn
extends PlayerAbility
## Turns the visible body ($Body) independently of the head.
## Moving: faces the walking direction (or the view, when backing up).
## Standing: waits until the head turns too far, then catches up.

@export var turn_threshold: float = 90.0   # degrees the head may turn while standing
@export var turn_speed: float = 10.0       # how quickly the body swings round

## True when backing up. Animations should then play in reverse.
var walking_backwards: bool = false

var _catching_up: bool = false   # standing turn in progress
var _follow_speed: float = 0.0   # above 0 = another ability asked us to follow


## Makes the body chase the view this tick, ignoring turn_threshold.
## Must be called every tick for as long as it should last.
func follow(speed: float) -> void:
	_follow_speed = speed


func post_move(delta: float) -> void:
	# Not the raw input: after a roll, held keys mean "forward".
	var keys := player.movement.move_keys()
	walking_backwards = keys.y > 0.1   # straight or diagonally backwards

	# All angles are relative to the Player root.
	var body := player.body
	var head := player.head_yaw.rotation.y
	var target := body.rotation.y
	# Read the follow request and clear it, so it only lasts this tick.
	var speed := turn_speed
	var forced := _follow_speed > 0.0
	if forced:
		speed = _follow_speed
		_follow_speed = 0.0

	if player.roll.is_rolling() or not player.is_upright():
		# In the air the whole player rotates, so the body keeps its offset.
		if not player.is_on_floor() and not player.roll.is_rolling():
			return
		target = 0.0   # rolling or levelling: line up with the root
	elif not player.is_on_floor():
		return
	elif keys != Vector2.ZERO:
		_catching_up = false
		target = head
		if not walking_backwards:
			target += atan2(-keys.x, -keys.y)   # add the walking angle
	elif forced:
		_catching_up = true   # if interrupted, the normal catch-up finishes it
		target = head
	else:
		var gap := absf(angle_difference(body.rotation.y, head))
		if gap > deg_to_rad(turn_threshold):
			_catching_up = true
		if _catching_up:
			target = head
			_catching_up = gap > deg_to_rad(1.0)   # stop once lined up

	body.rotation.y = lerp_angle(body.rotation.y, target, 1.0 - exp(-speed * delta))


## Debug overlay data. How the body is currently following the head.
func debug_info() -> Dictionary:
	return {
		"backwards": walking_backwards,
		"catching up": _catching_up,
	}


func debug_hints() -> Dictionary:
	return {
		"backwards": "Walking backwards.",
		"catching up": "The body is swinging round to the head.",
	}
