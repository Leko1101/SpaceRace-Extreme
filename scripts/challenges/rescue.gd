extends "res://scripts/challenges/challenge.gd"
## Rettung: Wer mit leerem Tank im Orbit festsitzt, ruft um Hilfe, statt den Flug zu beenden. Die Kapsel bleibt dort und ist für beide ein Ziel.
## Wer an Bord war, fehlt so lange in der Besatzung. Nach zwei vollen Wochen holt ein Schiff die Person für Geld ab.
## Gespeichert wird in crew.stranded. Die Rettung durch den anderen Spieler ist ein eigenes Issue (119).

const Bodies = preload("res://scripts/bodies.gd")
const Crew = preload("res://scripts/crew.gd")

const READY := false                # an, sobald es den Rettungsflug gibt (Issue 119): Bis dahin hätte ein Notruf nur Nachteile
## Vorlage für jede wartende Kapsel. Name, Bahn und Himmelskörper (around) trägt _show() ein, je Person ein Ziel "kapsel_NAME".
const GOALS := {"kapsel": {"name": "Kapsel", "r": 160000.0, "start": 0.0, "around": Bodies.ERDE}}
const CALLED := "gestrandet"        # so endet der Flug nach dem Notruf
const WAIT := 2                     # so viele volle Wochen bleibt Zeit für eine Rettung
const PICKUP := 400                 # Preis des Abholschiffs, mehr als auf dem Konto ist kostet es nie
const LOW := 3000.0                 # tiefer kommt am Mond kein Retter hin, dort schweigt der Dockrechner

var crew: Crew = null
var pilot := ""                     # wer rufen kann, "" ohne Besatzung und im Simulator


func begin(s, view) -> void:
	crew = view.camp.team.crew
	pilot = "" if view.simulation else view.pilot
	_show(s)


## Auch wer schon fliegt, sieht eine Kapsel, sobald sie ruft.
func forecast(s, b: int, _px: float, _py: float) -> void:
	if b < 0 and crew != null:
		_show(s)


## Macht wartende Kapseln anwählbar. Karte und Nahansicht zeichnen Ziele bisher nur um die Erde (Issue 140), am Mond fehlen sie deshalb noch.
func _show(s) -> void:
	for who in crew.stranded:
		var o: Dictionary = crew.stranded[who]
		var id: String = "kapsel_" + who
		if o["body"] != Bodies.ERDE or id in s.targets:
			continue
		s.TARGETS[id] = GOALS["kapsel"].merged({"name": "Kapsel " + Crew.first_name(who), "r": o["r"], "start": o["start"], "around": o["body"]}, true)
		s.targets.append(id)


## Sitzt das Schiff ohne Treibstoff in einer Bahn fest, die nie von selbst nach Hause führt?
func stranded(s) -> bool:
	if s.outcome != "" or s.grounded or s.busy != null or s.thrust_now > 0.0 or not s.crewed() or not s.body in [Bodies.ERDE, Bodies.MOND]:
		return false
	# Ein Tank, der sich selbst füllt, bringt das Schiff irgendwann doch heim
	if s.delta_v() >= 1.0 or s.segs.any(func(seg: Dictionary) -> bool: return seg["booster_fuel"] > 0.0 or seg["regen"] > 0.0):
		return false
	var o: Array = s.orbit()
	return o[1] > maxf(Bodies.atmo(s.body), LOW) and o[0] < s.orbit_roof(s.body)


func can_call(s) -> bool:
	return pilot != "" and stranded(s)


## Der Notruf beendet den Flug. Gebucht wird er in der Abrechnung.
func call_help(s) -> void:
	if can_call(s):
		s.outcome = CALLED


## Wie ein Satellit bleibt die Kapsel auf einer Kreisbahn in mittlerer Höhe, genau über dem Ort, an dem sie gerufen hat.
func result(s, view) -> Array:
	if s.outcome != CALLED:
		return []
	var o: Array = s.orbit()
	var r: float = Bodies.radius(s.body) + (o[0] + o[1]) * 0.5
	var start := wrapf(atan2(s.y, s.x) + sqrt(Bodies.mu(s.body) / (r * r * r)) * s.now(), -PI, PI)
	crew.stranded[pilot] = {"body": s.body, "r": r, "start": start, "player": view.player, "week": view.camp.week}
	var who := Crew.first_name(pilot)
	view.camp.news.append([1 - view.player, "%s sitzt im %s fest und ruft um Hilfe" % [who, Crew.orbit_name(s.body)]])
	view.camp.log_events.append(["stranded", view.player, {"id": pilot, "body": s.body, "r": int(r), "week": view.camp.week}])
	return [[who, "wartet im %s auf Hilfe" % Crew.orbit_name(s.body)]]


## Zum Wochenende: Wer lange genug gewartet hat, wird abgeholt. Nach der letzten Woche bleibt niemand im All.
## c ist die Kampagne, lines sind die Zeilen des Wochenberichts.
static func week_end(c, lines: Array) -> void:
	for who in c.team.crew.stranded.keys():
		if c.week < c.team.crew.stranded[who]["week"] + WAIT and c.week < c.WEEKS:
			continue
		var cost := mini(PICKUP, maxi(0, c.spare_money(lines)))
		c.team.crew.stranded.erase(who)
		lines.append(["Abholschiff bringt %s heim" % Crew.first_name(who), -cost])
		c.news.append([-1, "%s ist zurück aus dem All" % Crew.first_name(who)])
		c.log_events.append(["picked_up", -1, {"id": who, "money": cost, "week": c.week}])
