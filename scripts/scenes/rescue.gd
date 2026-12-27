extends "res://scripts/scenes/scene.gd"
## Gestrandet im Orbit: der Notruf mit gehaltener Taste, das Bild wartender Kapseln und die Hilfe, wenn jemand neben einer ankommt.
## Neben der Kapsel hilft dieselbe Taste: gehalten hilft sie, kurz gedrückt wechselt sie den Weg. Die Regeln stehen in challenges/rescue.gd.

const Rescue = preload("res://scripts/challenges/rescue.gd")
const Crew = preload("res://scripts/crew.gd")
const Craft = preload("res://scripts/craft.gd")

const HOLD := 1.0                   # so lange hält man die Taste, wie beim Beenden des Fluges

const TAP := 0.35                   # kürzer gedrückt heißt: den anderen Weg wählen
const DEED := {Rescue.FUEL: "Treibstoff abgeben", Rescue.BOARD: "%s an Bord nehmen"}

var held := 0.0
var picked := 0                     # der gewählte Weg, falls beide gehen
var spent := false                  # die Taste hat gerade gewirkt und muss erst los


func begin() -> void:
	held = 0.0
	picked = 0
	spent = false


func _rule(ship: Ship) -> Rescue:
	return ship.challenges.get("rescue")


func _able(ship: Ship) -> bool:
	return _rule(ship) != null and _rule(ship).can_call(ship)


## Wem das Schiff gerade helfen kann, "" wenn niemandem.
func _mate(ship: Ship) -> String:
	var who: String = _rule(ship).near(ship) if _rule(ship) != null else ""
	return who if who != "" and not _rule(ship).ways(ship, who).is_empty() else ""


func _way(ship: Ship, who: String) -> String:
	var ways: Array = _rule(ship).ways(ship, who)
	return ways[picked % ways.size()]


func _deed(way: String, who: String) -> String:
	return DEED[way] % Crew.first_name(who) if way == Rescue.BOARD else DEED[way]


func step(ship: Ship, delta: float) -> void:
	var who := _mate(ship)
	var down: bool = view.held("payload")
	var ready := who != "" or _able(ship) and not ship.has_payload("satellit")
	if not down or not ready or spent:
		# kurz gedrückt: der andere Weg
		if who != "" and not spent and held > 0.0 and held < TAP and _rule(ship).ways(ship, who).size() > 1:
			picked += 1
			view.sound("click")
		held = 0.0
		spent = spent and down
		return
	held += delta
	if held <= HOLD:
		return
	held = 0.0
	spent = true
	if who == "":
		_rule(ship).call_help(ship)
		view.sound("buy")
		return
	var way := _way(ship, who)
	if not _rule(ship).help(ship, who, way):
		return
	view.toast(("%s ist an Bord! Jetzt sicher zur Erde." if way == Rescue.BOARD else "%s fliegt selbst heim. Lande sicher, dann gibt es den Lohn.") % Crew.first_name(who), 7.0)
	view.sound("buy")


## Dieselbe Taste setzt Satelliten aus. Neben einer Kapsel gehört sie der Hilfe, ohne Satellit an Bord dem Notruf.
func input(ship: Ship) -> bool:
	return view.pressed("payload") and (_mate(ship) != "" or _able(ship) and not ship.has_payload("satellit"))


## Angekommen. Was jetzt geht oder woran es liegt, steht unten im Bild.
func event(_ship: Ship, what: String) -> bool:
	if what == "kapsel_da":
		view.sound("click")
	return what == "kapsel_da"


## Warum das Schiff der Kapsel daneben nicht helfen kann, "" wenn keine da ist oder etwas geht.
func _reason(ship: Ship) -> String:
	var rule := _rule(ship)
	var who: String = rule.near(ship) if rule != null else ""
	return rule.problem(ship, who, Rescue.FUEL if rule.need(who) > 0.0 else Rescue.BOARD) if who != "" and _mate(ship) == "" else ""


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
	var who := _mate(ship)
	if who != "":
		return [l["payload"], "halten: %s" % _deed(_way(ship, who), who)]
	if not _able(ship):
		return []
	return [l["payload"], "Satellit aussetzen, dann um Hilfe rufen" if ship.has_payload("satellit") else "halten: um Hilfe rufen"]


func bottom(ship: Ship) -> void:
	var who := _mate(ship)
	if who != "":
		_offer(ship, who)
		return
	var reason := _reason(ship)
	if reason != "":
		hud._prompt("", reason, Style.SMALL, 28.0)
	if not _able(ship):
		return
	hud._prompt("", "%s wartet dann hier. Nach %d Wochen kommt ein Abholschiff für %d €." % [Crew.first_name(_rule(ship).pilot), Rescue.WAIT, Rescue.PICKUP], Style.SMALL, 28.0)
	if held > 0.0:
		hud._gauge("Um Hilfe rufen", held / HOLD, Style.TARGET)


## Neben der Kapsel: was der gewählte Weg kostet, und dass es noch einen anderen gibt.
func _offer(ship: Ship, who: String) -> void:
	var rule := _rule(ship)
	var way := _way(ship, who)
	if way == Rescue.FUEL:
		hud._prompt("", "%s t für den Heimweg der Kapsel. Dir bleiben %d m/s." % [Rescue.tons(rule.need(who)), int(rule.left_after(ship, who))], Style.SMALL, 28.0)
	else:
		hud._prompt("", "Zählt erst, wenn du sicher auf der Erde landest", Style.SMALL, 28.0)
	if rule.ways(ship, who).size() > 1:
		hud._prompt(view.labels()["payload"], "kurz drücken wechselt zu: %s" % _deed(Rescue.BOARD if way == Rescue.FUEL else Rescue.FUEL, who), Style.SMALL, 28.0)
	if held > TAP:
		hud._gauge("Helfen", held / HOLD, Style.TARGET)


static func sign(ci: CanvasItem, kind: String, c: Vector2, r: float, col: Color, _w: float) -> bool:
	if kind != Rescue.TYPE:
		return false
	load("res://scripts/symbols.gd").draw(ci, "rescue", c, r, col)
	return true


func title(ship: Ship) -> Array:
	return ["%s wartet auf Hilfe" % Crew.first_name(_rule(ship).pilot), Style.TARGET, "stopp"] if ship.outcome == Rescue.CALLED else []
