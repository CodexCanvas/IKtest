class_name PlayerAbility
extends Node
## Base class for every player move. Override only the functions you need.
## Player calls them; abilities should not use their own _physics_process,
## so that the update order stays predictable.

## When several abilities want to steer, the highest number wins.
@export var drive_priority: int = 0

var player: Player


## Called once, after all abilities have been found.
func setup(owner_player: Player) -> void:
	player = owner_player


## Every tick, before moving: read input, update timers and state.
func physics_update(_delta: float) -> void:
	pass


## Steer the velocity. Return true to stop lower priorities from steering.
func drive(_delta: float) -> bool:
	return false


## Every tick, after steering and right before move_and_slide().
func pre_move(_delta: float) -> void:
	pass


## Return true to turn gravity off for this tick.
func suspends_gravity() -> bool:
	return false


## Called on the tick the player touches down.
func landed(_fall_speed: float) -> void:
	pass


## Every tick, after move_and_slide().
func post_move(_delta: float) -> void:
	pass


## Values the debug overlay shows for this ability, as {"label": value}.
## Each ability reports its own state, so the overlay never reads private
## variables and new abilities show up there without editing it.
func debug_info() -> Dictionary:
	return {}


## Tooltip for each debug_info() label, as {"label": "description"}.
func debug_hints() -> Dictionary:
	return {}
