extends "res://scripts/challenges/challenge.gd"
## Rettung: Wer mit leerem Tank im Orbit festsitzt, ruft um Hilfe, statt den Flug zu beenden. Die Kapsel bleibt dort und ist für beide ein Ziel.
## Wer an Bord war, fehlt so lange in der Besatzung. Nach zwei vollen Wochen holt ein Schiff die Person für Geld ab.
## Bis dahin steht ein Auftrag aus: hinfliegen und entweder Treibstoff abgeben, dann fliegt die Kapsel selbst heim, oder die Person
## an Bord nehmen. Lohn gibt es für beides erst, wenn der Retter sicher auf der Erde steht. Gespeichert wird in crew.stranded und bei den Aufträgen.

const Bodies = preload("res://scripts/bodies.gd")
const Crew = preload("res://scripts/crew.gd")
const Parts = preload("res://scripts/parts.gd")

const READY := true
## Vorlage für jede wartende Kapsel. Name, Bahn und Himmelskörper (around) trägt _show() ein, je Person ein Ziel "kapsel_NAME".
const GOALS := {"kapsel": {"name": "Kapsel", "r": 160000.0, "start": 0.0, "around": Bodies.ERDE}}
const CALLED := "gestrandet"        # so endet der Flug nach dem Notruf
const WAIT := 2                     # so viele volle Wochen bleibt Zeit für eine Rettung
const PICKUP := 400                 # Preis des Abholschiffs, mehr als auf dem Konto ist kostet es nie
const LOW := 3000.0                 # tiefer kommt am Mond kein Retter hin, dort schweigt der Dockrechner
const TYPE := "kapsel"              # Auftragsart, erfüllt wird sie in fulfils()
const PAY := {Bodies.ERDE: [600, 15], Bodies.MOND: [1200, 30]}      # Geld und Wissen, nur nach sicherer Landung: Sonst strandet der Retter selbst und ist gleich der nächste Auftrag
const NEED := {Bodies.ERDE: [1980.0, 2, 0.4, ""], Bodies.MOND: [2450.0, 3, 1.8, ""]}      # für den Berater, siehe advisor.gd
const SPARE := 1.3                  # so viel mehr als nötig bekommt die Kapsel für den Heimweg
const LEAST := 0.2                  # weniger Treibstoff in Tonnen gibt niemand ab
const DIVE := 10000.0               # so tief in die Luft der Erde muss der Heimweg reichen
const BOARD := "bord"               # die beiden Wege zu helfen
const FUEL := "tank"

var crew: Crew = null
var camp = null
var player := 0
var real := false                   # im Simulator lässt sich alles üben, gebucht wird nichts
var pilot := ""                     # wer rufen kann, "" ohne Besatzung und im Simulator
var aboard: Array = []              # wen dieses Schiff mitnimmt
var fueled: Array = []              # wem es Treibstoff gegeben hat


func begin(s, view) -> void:
	camp = view.camp
	crew = camp.team.crew
	player = view.player
	real = not view.simulation
	pilot = "" if view.simulation else view.pilot
	_show(s)


## Auch wer schon fliegt, sieht eine Kapsel, sobald sie ruft.
func forecast(s, b: int, _px: float, _py: float) -> void:
	if b < 0 and crew != null:
		_show(s)


static func goal(who: String) -> String:
	return "kapsel_" + who


## Macht wartende Kapseln anwählbar und nimmt die weg, in denen niemand mehr wartet.
func _show(s) -> void:
	for who in crew.stranded:
		var o: Dictionary = crew.stranded[who]
		var id := goal(who)
		s.TARGETS[id] = GOALS["kapsel"].merged({"name": "Kapsel " + Crew.first_name(who), "r": o["r"], "start": o["start"], "around": o["body"]}, true)
		if not id in s.targets and not who in fueled:
			s.targets.append(id)
	for id in s.targets.filter(func(t: String) -> bool: return t.begins_with("kapsel_") and (not crew.stranded.has(t.trim_prefix("kapsel_")) or t.trim_prefix("kapsel_") in fueled)):
		s.targets.erase(id)
		if s.target == id:
			s.target = s.targets[0]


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


# --- Der Rettungsflug --------------------------------------------------------------

## Der Auftrag dazu steht gleich auf der Tafel und bleibt, bis das Abholschiff kommt. Fliegen darf ihn jeder von beiden.
static func _ask(c, who: String, stamp: int) -> void:
	var o: Dictionary = c.team.crew.stranded[who]
	var pay: Array = PAY[o["body"]]
	var high: String = c.km(snappedf(o["r"] - Bodies.radius(o["body"]), 1000.0))
	c.add_extra({"id": "%s_%d" % [goal(who), stamp], "type": TYPE, "who": who, "name": "Rettung: %s" % Crew.first_name(who), "money": pay[0], "wissen": pay[1],
		"expires": mini(o["week"] + WAIT, c.WEEKS), "space": true, "need": NEED[o["body"]].duplicate(), "text": _text(o, high)})


static func _text(o: Dictionary, high: String) -> String:
	if o["fuel"] <= 0.0:
		return "Festgesessen im %s, %s hoch. Der Kapsel hilft kein Treibstoff mehr: Mit Großer Kapsel abholen und heil zur Erde bringen" % [Crew.orbit_name(o["body"]), high]
	return "Festgesessen im %s, %s hoch. Gib %s t Treibstoff ab oder nimm die Person in der Großen Kapsel mit. Lohn gibt es, wenn du danach heil auf der Erde landest" % [Crew.orbit_name(o["body"]), high, tons(o["fuel"])]


static func tons(t: float) -> String:
	return String.num(t, 1).replace(".", ",")


## Treibstoff in Tonnen, mit dem diese Kapsel vom Kreis mit Radius r selbst heimkommt. 0, wenn ihr damit nicht geholfen ist:
## ohne Triebwerk, ohne Fallschirm, vom Mond ohne Hitzeschild oder mit zu kleinem Tank.
static func _way_home(s, r: float) -> float:
	var seg: Dictionary = s.bottom()
	var out: Array = Parts.engine_output(seg, s.levels, 0.0)
	if out[1] <= 0.0 or not s.segs[0]["chute"] or (s.body == Bodies.MOND and not s.has_shield()):
		return 0.0
	var mass := Parts.total_mass(s.segs)
	var fuel := snappedf(maxf(LEAST, SPARE * mass * (exp(home_dv(s.body, r) * out[1] / (out[0] * 1000.0)) - 1.0)) + 0.049, 0.1)
	return fuel if fuel <= seg["fuel_max"] else 0.0


## Geschwindigkeit, die der Heimweg kostet: an der Erde tief in die Luft, vom Mond so langsam weg, dass die Bahn an der Erde dort endet.
static func home_dv(body: int, r: float) -> float:
	var low := Bodies.radius(Bodies.ERDE) + DIVE
	var mu := Bodies.mu(Bodies.ERDE)
	if body == Bodies.ERDE:
		return sqrt(mu / r) * (1.0 - sqrt(2.0 * low / (r + low)))
	var far := Bodies.dist(body)
	var away := sqrt(mu / far) - sqrt(2.0 * mu * low / (far * (far + low)))
	return sqrt(away * away + 2.0 * Bodies.mu(body) / r) - sqrt(Bodies.mu(body) / r)


## Die Kapsel, neben der das Schiff treibt, "" wenn keine nah und langsam genug ist.
func near(s) -> String:
	if s.outcome != "" or s.grounded or crew == null:
		return ""
	for who in crew.stranded:
		if who in aboard or who in fueled or crew.stranded[who]["body"] != s.body or not goal(who) in s.targets:
			continue
		var rel: Array = s.target_relative(goal(who))
		if rel[4] < s.DOCK_DIST and rel[5] < s.DOCK_SPEED:
			return who
	return ""


func need(who: String) -> float:
	return crew.stranded[who].get("fuel", 0.0)


## Was diesem Weg im Weg steht, "" wenn er geht.
func problem(s, who: String, way: String) -> String:
	if real and camp.claimed_by(goal(who)) == 1 - player:
		return "Spieler %d hilft %s schon" % [2 - player, Crew.first_name(who)]
	if way == BOARD:
		return "" if s.free_seats() > 0 else "Kein freier Platz: dafür brauchst du die Große Kapsel"
	if need(who) <= 0.0:
		return "Mit Treibstoff kommt diese Kapsel nicht heim"
	return "" if s.bottom()["fuel"] >= need(who) else "Du hast keine %s t Treibstoff mehr" % tons(need(who))


## Die Wege, die gerade gehen, der mit Treibstoff zuerst.
func ways(s, who: String) -> Array:
	return [FUEL, BOARD].filter(func(w: String) -> bool: return problem(s, who, w) == "")


## So viel Δv bleibt dem eigenen Schiff, wenn es Treibstoff abgibt.
func left_after(s, who: String) -> float:
	var seg: Dictionary = s.bottom()
	var had: float = seg["fuel"]
	seg["fuel"] = had - need(who)
	var out: float = s.delta_v()
	seg["fuel"] = had
	return out


## Hilft der Person. false, wenn es gerade nicht geht oder der andere schneller war.
func help(s, who: String, way: String) -> bool:
	if who != near(s) or problem(s, who, way) != "" or s.claim.is_valid() and not s.claim.call(goal(who)):
		return false
	if way == BOARD:
		aboard.append(who)
		s.passengers += 1
		s.segs[0]["dry"] += s.RESCUE_MASS
		return true
	s.bottom()["fuel"] -= need(who)
	fueled.append(who)
	return true


## Bezahlt wird erst, wenn der Retter sicher auf der Erde steht.
func fulfils(s, c: Dictionary) -> bool:
	return c["type"] == TYPE and s.outcome == "recovered" and (c["who"] in fueled or c["who"] in aboard)


func wants(s, id: String) -> bool:
	return id.begins_with("kapsel_") and crew != null and crew.stranded.has(id.trim_prefix("kapsel_")) and not s.flags.has("dock_" + id)


func arrive(s, id: String) -> bool:
	if not wants(s, id):
		return false
	s.flags["dock_" + id] = true
	s.events.append("kapsel_da")
	return true


func quiet(_s, id: String) -> bool:
	return id.trim_prefix("kapsel_") in aboard + fueled


## Der Notruf beendet den Flug. Gebucht wird er in der Abrechnung.
func call_help(s) -> void:
	if can_call(s):
		s.outcome = CALLED


## Wie ein Satellit bleibt die Kapsel auf einer Kreisbahn in mittlerer Höhe, genau über dem Ort, an dem sie gerufen hat.
func result(s, view) -> Array:
	var lines: Array = []
	# Mit Treibstoff kommt die Person immer heim. Landet der Retter nicht, verfällt nur der Lohn.
	for w in fueled:
		crew.stranded.erase(w)
		view.camp.log_events.append(["rescued", player, {"id": w, "way": FUEL, "paid": s.outcome == "recovered", "week": view.camp.week}])
		lines.append([Crew.first_name(w), "ist wieder zu Hause" if s.outcome == "recovered" else "ist zu Hause, aber ohne Landung kein Lohn"])
		view.camp.contracts = view.camp.contracts.filter(func(c: Dictionary) -> bool: return c["type"] != TYPE or c["who"] != w or c["done"] > 0)
	for w in aboard:
		if s.outcome == "recovered":
			crew.stranded.erase(w)
			view.camp.log_events.append(["rescued", player, {"id": w, "way": BOARD, "week": view.camp.week}])
			lines.append([Crew.first_name(w), "ist wieder zu Hause"])
		else:
			lines.append([Crew.first_name(w), "wartet weiter im %s" % Crew.orbit_name(crew.stranded[w]["body"])])
	if s.outcome != CALLED:
		return lines
	var o: Array = s.orbit()
	var r: float = Bodies.radius(s.body) + (o[0] + o[1]) * 0.5
	var start := wrapf(atan2(s.y, s.x) + sqrt(Bodies.mu(s.body) / (r * r * r)) * s.now(), -PI, PI)
	crew.stranded[pilot] = {"body": s.body, "r": r, "start": start, "player": view.player, "week": view.camp.week, "fuel": _way_home(s, r)}
	_ask(view.camp, pilot, int(s.now()))
	var who := Crew.first_name(pilot)
	view.camp.news.append([1 - view.player, "%s sitzt im %s fest und ruft um Hilfe" % [who, Crew.orbit_name(s.body)]])
	view.camp.log_events.append(["stranded", view.player, {"id": pilot, "body": s.body, "r": int(r), "week": view.camp.week}])
	return lines + [[who, "wartet im %s auf Hilfe" % Crew.orbit_name(s.body)]]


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
