class_name PlayerTestAttack
extends PlayerAbility
## Temporary swing animations. Delete this node once real weapons exist.


func post_move(_delta: float) -> void:
	var animations := player.animation_player
	if not animations:
		return
	if Input.is_action_just_pressed("left_click"):
		animations.play("swing_01")
	if Input.is_action_just_pressed("right_click"):
		animations.play("swing_02")
	# Back to idle once nothing else is playing.
	if not animations.is_playing():
		animations.play("idle")
