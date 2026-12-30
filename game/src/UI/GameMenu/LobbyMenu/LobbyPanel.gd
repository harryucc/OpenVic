class_name LobbyPanel
extends OrnatePanel

## The panels at the sides of the lobby, made of the same burgundy cloth as our windows in the game.


func _init() -> void:
	super(Style.WINDOW, 18)
	apply_theme(self)


# Scrolling reaches the map behind a panel unless something on the panel used it
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		accept_event()
