class_name LandingShakeEffect
extends CameraEffect
## Shakes the view after a damaging fall.

@export var max_angle: float = 2.5          # degrees at full strength
@export var full_damage: float = 40.0       # this much damage gives the full shake
@export var min_strength: float = 0.3       # even small damage can be felt
@export var fade_speed: float = 2.5         # strength lost per second

var _strength: float = 0.0   # 1 = strongest, 0 = still
var _time: float = 0.0


func setup(owner_player: Player) -> void:
	super(owner_player)
	player.fall_damage_taken.connect(_on_damage)
	player.landed.connect(_on_landed)


# A bad landing shakes at full strength, damage or not. This signal arrives
# after the damage one, so full strength wins.
func _on_landed(_fall_speed: float) -> void:
	if enabled and player.crouch.full_impact:
		_strength = 1.0


func _on_damage(amount: float) -> void:
	if enabled:
		_strength = clampf(amount / full_damage, min_strength, 1.0)


func apply(delta: float, pose: Pose) -> void:
	if _strength <= 0.0:
		return
	_time += delta
	# Squared, so the shake dies away smoothly.
	var size := deg_to_rad(max_angle) * _strength * _strength
	# Different frequencies on each axis so it doesn't look like a loop.
	pose.tilt += Vector3(sin(_time * 37.0), sin(_time * 29.0), sin(_time * 43.0)) * size
	_strength = maxf(_strength - fade_speed * delta, 0.0)
