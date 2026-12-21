class_name Player
extends CharacterBody3D

@onready var head = $Head
#@onready var animation_player: AnimationPlayer = $Head/Camera3D/view_model/AnimationPlayer

const SPEED = 5.0
const JUMP_VELOCITY = 4.5

var mouse_sens = 0.3

func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS
	#if animation_player:
		#animation_player.process_mode = Node.PROCESS_MODE_PAUSABLE
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

func _input(event):
	# Escape toggles pause
	if event.is_action_pressed("ui_cancel"):
		_toggle_pause()
		get_viewport().set_input_as_handled()
		return

	if get_tree().paused:
		return

	# Mouse look only while captured
	if event is InputEventMouseMotion and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		rotate_y(deg_to_rad(-event.relative.x * mouse_sens))
		head.rotate_x(deg_to_rad(-event.relative.y * mouse_sens))
		head.rotation.x = clamp(head.rotation.x, deg_to_rad(-89), deg_to_rad(89))

func _toggle_pause() -> void:
	var is_paused := not get_tree().paused
	get_tree().paused = is_paused
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE if is_paused else Input.MOUSE_MODE_CAPTURED)

func _physics_process(delta: float) -> void:
	# Because the player runs while paused, skip movement manually.
	if get_tree().paused:
		return

	# Add the gravity.
	if not is_on_floor():
		velocity += get_gravity() * delta

	# Handle jump.
	if Input.is_action_just_pressed("ui_accept") and is_on_floor():
		velocity.y = JUMP_VELOCITY

	#if Input.is_action_just_pressed("left_click"):
		#animation_player.play("swing_01")

	#if Input.is_action_just_pressed("right_click"):
		#animation_player.play("swing_02")

	#if !animation_player.is_playing():
		#animation_player.play("idle")

	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_backward")
	var direction := (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()
	if direction:
		velocity.x = direction.x * SPEED
		velocity.z = direction.z * SPEED
	else:
		velocity.x = move_toward(velocity.x, 0, SPEED)
		velocity.z = move_toward(velocity.z, 0, SPEED)

	move_and_slide()
