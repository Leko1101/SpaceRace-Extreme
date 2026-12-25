extends RefCounted
## Welche Datei welchen Bauplatz zeichnet, nach dem Schlüssel des Projekts. Ohne eigene Datei gilt view.gd.

const View = preload("res://scripts/views/view.gd")

const FILES := {
	"station": preload("res://scripts/views/station.gd"),
	"moonbase": preload("res://scripts/views/moonbase.gd"),
	"hotel": preload("res://scripts/views/hotel.gd"),
	"shipyard": preload("res://scripts/views/shipyard.gd"),
	"mars": preload("res://scripts/views/mars.gd"),
	"swarm": preload("res://scripts/views/swarm.gd"),
	"starship": preload("res://scripts/views/starship.gd"),
}


static func of(key: String) -> View:
	return FILES.get(key, View).new()
