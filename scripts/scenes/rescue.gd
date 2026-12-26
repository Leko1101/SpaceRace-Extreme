extends "res://scripts/scenes/scene.gd"
## Gestrandet im Orbit: der Notruf mit gehaltener Taste, und das Bild wartender Kapseln. Die Regeln stehen in challenges/rescue.gd.

const Rescue = preload("res://scripts/challenges/rescue.gd")
const Crew = preload("res://scripts/crew.gd")
const Craft = preload("res://scripts/craft.gd")

const HOLD := 1.0                   # so lange hält man die Taste, wie beim Beenden des Fluges

var held := 0.0


func begin() -> void:
	held = 0.0


func _rule(ship: Ship) -> Rescue:
	return ship.challenges.get("rescue")


func _able(ship: Ship) -> bool:
	return _rule(ship) != null and _rule(ship).can_call(ship)


func step(ship: Ship, delta: float) -> void:
	held = held + delta if _able(ship) and not ship.has_payload("satellit") and view.held("payload") else 0.0
	if held > HOLD:
		held = 0.0
		_rule(ship).call_help(ship)
		view.sound("buy")


## Dieselbe Taste setzt Satelliten aus. Ist keiner an Bord, gehört sie dem Notruf.
func input(ship: Ship) -> bool:
	return _able(ship) and not ship.has_payload("satellit") and view.pressed("payload")


func size(target: String) -> float:
	return 4.0 if target.begins_with("kapsel_") else 0.0


func draw_target(target: String, pos: Vector2, k: float) -> bool:
	if not target.begins_with("kapsel_"):
		return false
	Craft.draw(flight, "notruf", pos, k, view.color)
	return true


func hint(ship: Ship, l: Dictionary) -> Array:
	if ship.outcome == Rescue.CALLED:
		return ["", "Notruf gesendet"]
	if not _able(ship):
		return []
	return [l["payload"], "Satellit aussetzen, dann um Hilfe rufen" if ship.has_payload("satellit") else "halten: um Hilfe rufen"]


func bottom(ship: Ship) -> void:
	if not _able(ship):
		return
	hud._prompt("", "%s wartet dann hier. Nach %d Wochen kommt ein Abholschiff für %d €." % [Crew.first_name(_rule(ship).pilot), Rescue.WAIT, Rescue.PICKUP], Style.SMALL, 28.0)
	if held > 0.0:
		hud._gauge("Um Hilfe rufen", held / HOLD, Style.TARGET)


func title(ship: Ship) -> Array:
	return ["%s wartet auf Hilfe" % Crew.first_name(_rule(ship).pilot), Style.TARGET, "stopp"] if ship.outcome == Rescue.CALLED else []
