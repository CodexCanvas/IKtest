class_name DebugPage
extends Node
## Base class of the info panel's pages. To add a page: extend this, override
## build_rows() and add a node with that script under "Pages". The order of the
## nodes is the order of the pages.

## Name shown in the panel header.
## Example: "Player".
@export var title: String = "Page"


## Returns the page's rows. A row is an Array of DebugText items; an empty
## Array is a blank line.
func build_rows(_player: Player) -> Array:
	return []
