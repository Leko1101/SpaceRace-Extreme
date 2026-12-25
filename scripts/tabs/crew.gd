extends "res://scripts/tabs/tab.gd"
## Reiter „Besatzung“, der Inhalt steht in roster.gd.

const Roster = preload("res://scripts/roster.gd")

var roster := Roster.new()


func attach(h: Control) -> void:
	super(h)
	roster.hangar = h


func reset() -> void:
	roster.reset()


func leave() -> void:
	roster.mode = "liste"


func step() -> void:
	roster.step()


func draw(top: float, bottom: float) -> void:
	roster.draw(top, bottom)


func help(l: Dictionary) -> Array:
	return roster.help(l)


func hint() -> String:
	return roster.hint()
