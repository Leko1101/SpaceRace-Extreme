extends "res://scripts/challenges/challenge.gd"
## Landelichter: Während die eine Person an der Mondbasis landet, stellt die andere mit dem Rover drei Lichter auf.
##
## Der Rover fährt über den echten Boden des Ortes. Die Räder greifen auf dem Mond schlecht: Steile Hänge brauchen Schwung,
## Bremsen dauert, und über Kuppen hebt er ab. Jedes Licht zeigt ein Stück Boden. Stehen alle drei an ihren Stellen, zählt eine
## Landung WIDER Meter weiter außen noch als Punktlandung. Landen muss die fliegende Person trotzdem ganz allein.
## Setzt das Schiff näher als SAFE Meter am Rover auf, ist er WEEK Tage lang kaputt. Das steht am Basislager und wird mit gespeichert.
##
## d ist überall der Weg in Metern rechts vom Landeplatz, wie in projects/moonbase.gd.

const Base = preload("res://scripts/projects/moonbase.gd")
const Bodies = preload("res://scripts/bodies.gd")

const READY := true
const ROLE := {"id": "lights", "name": "Landelichter", "text": "Stell drei Lichter an die Fähnchen und fahr weg vom Platz, bevor das Schiff aufsetzt.",
	"keys": [["turn", "fahren und bremsen"], ["payload", "Licht aufstellen, aufheben"]]}

## Je Ort: Startplatz, Grenzen der Fahrt, die drei Stellen für die Lichter und die Flughöhe, ab der der Ruf kommt.
## Am Südpol kommt er früher, weil der Hang Anlauf braucht.
const SITES := {
	"suedpol": {"home": -40.0, "from": -43.0, "to": 125.0, "spots": [-32.0, 32.0, 88.0], "call": 6000.0},
	"ebene": {"home": -40.0, "from": -43.0, "to": 100.0, "spots": [-32.0, 32.0, 75.0], "call": 3500.0},
	"hoehle": {"home": -52.0, "from": -78.0, "to": 40.0, "spots": [-34.0, 0.0, 34.0], "call": 3500.0},
}
const COUNT := 3
const WIDER := 5.0                  # so viel weiter außen gilt mit einer guten Reihe noch die Punktlandung
const SAFE := 35.0                  # näher darf der Rover beim Aufsetzen nicht stehen
const WEEK := 7                     # so viele Tage bleibt er danach kaputt
const NEAR_SPOT := 3.0              # so genau muss ein Licht stehen, und so nah hebt man es wieder auf
const CALL_WAY := 9000.0            # weiter weg vom Landeplatz ruft niemand
const LATE := 250.0                 # darunter lohnt es sich nicht mehr
const AWAY := 9000.0                # wer wieder so hoch steigt, landet gerade nicht

const G := 1.62
const GRIP := 0.75                  # Haftung: Hänge über 37 Grad schafft der Rover nur mit Schwung
const ROLL := 0.35                  # bremst beim Rollen, in m/s²
const FAST := 9.0                   # schneller drehen die Räder nicht
const SLOW := 1.0                   # so langsam muss er sein, um ein Licht aufzustellen
const HARD := 3.5                   # härter aufgekommen, kippt er um
const LIE := 3.0                    # so viele Sekunden dauert das Aufrichten
const WORK := 1.0                   # und so viele das Aufstellen
const TICK := 1.0 / 60.0

var joint = null
var pilot := 0
var camp = null

var used := false                   # in diesem Flug saß schon jemand am Rover
var over := false                   # die Landung ist entschieden
var hurt := false                   # das Schiff hat den Rover erwischt
var last := INF                     # wo das Schiff zuletzt war, Meter rechts vom Platz

var d := 0.0
var v := 0.0                        # Tempo am Boden entlang, in der Luft zur Seite
var lift := 0.0                       # Höhe der Räder über dem Boden
var rise := 0.0                     # Steigtempo in der Luft
var lie := 0.0                      # liegt noch so lange auf der Seite
var work := 0.0                     # stellt noch so lange ein Licht auf
var face := 1.0                     # Blickrichtung
var lamps: Array = []               # Stellen der aufgestellten Lichter


func begin(_s, view) -> void:
	joint = view.joint
	pilot = view.player
	camp = view.camp
	if site() != "":
		d = SITES[site()]["home"]


func site() -> String:
	return camp.team.base.site if camp != null else ""


# --- Zustand des Rovers in der Basis -----------------------------------------------------

## Ab diesem Kalendertag fährt der Rover wieder, 0 = er ist heil. Steht als Zahl am Basislager, das jeder Spielstand ganz enthält.
static func back_day(base) -> int:
	return int(base.find("l0").get("rover_back", 0)) if base.site != "" else 0


static func broken(c) -> bool:
	return c.day() < back_day(c.team.base)


static func damage(c) -> void:
	c.team.base.find("l0")["rover_back"] = c.day() + WEEK


# --- Im Flug ---------------------------------------------------------------------------

## Ruft die andere Person, sobald das Schiff zur Basis hinunterkommt.
func check(s, _dt: float) -> void:
	if joint == null or over or s.body != Bodies.MOND or site() == "":
		return
	if used and s.flags.has("at_base"):
		touch(last)                 # allein aufgesetzt und schon wieder gestartet
		return
	last = s.site_gap()
	var high: float = s.clearance()
	if joint.owner == self and joint.state == "ruf" and high < LATE:
		joint.end("Zu spät für die Lichter, das Schiff ist schon fast unten.")
	elif high < SITES[site()]["call"] and high > LATE and absf(last) < CALL_WAY and s.vertical_speed() < 0.0 and ready():
		joint.offer(pilot, self, s, ROLE)


func ready() -> bool:
	return camp.team.base.open() and not broken(camp)


func assist(s, hand: Dictionary, dt: float) -> void:
	used = true
	if s.outcome != "" or s.grounded:
		touch(s.site_gap())
		_reward(s)
		joint.end(verdict())
		return
	if s.body != Bodies.MOND or s.clearance() > AWAY and s.vertical_speed() > 0.0:
		joint.end("Die Landung ist abgebrochen.", true)
		return
	if hand["payload"]:
		handle()
	var n := maxi(1, ceili(dt / TICK - 0.001))
	for i in n:
		drive(hand["turn"], dt / n)


## Das Schiff ist an der Stelle at aufgekommen, heil oder nicht.
func touch(at: float) -> void:
	over = true
	hurt = in_way(at)


func in_way(at: float) -> bool:
	return absf(at - d) < SAFE


## Mit einer guten Reihe zählt die Punktlandung etwas weiter außen. Die Basis fragt danach nur noch diese Zahl.
func _reward(s) -> void:
	var off: float = s.flags.get("module_off", 0.0)
	if row() and absf(off) > Base.CLOSE and absf(off) <= Base.CLOSE + WIDER:
		s.flags["module_off"] = signf(off) * Base.CLOSE


func verdict() -> String:
	if hurt:
		return "Das Schiff ist zu nah am Rover aufgekommen. Er ist eine Woche lang kaputt."
	return "Der Rover ist heil. Lichter an ihrer Stelle: %d von %d." % [good(), COUNT]


## Wer ohne Hilfe zu Ende flog, erfährt hier, was aus dem Rover wurde. Übungsflüge kommen hier nie an.
func result(s, view) -> Array:
	if not used:
		return []
	if not over and s.body == Bodies.MOND and s.outcome in ["moon", "crash"]:
		touch(last)
	var out: Array = [["Landelichter", "%d von %d an ihrer Stelle" % [good(), COUNT]]]
	if hurt:
		damage(view.camp)
		out.append(["Rover beschädigt", "eine Woche lang keine Lichter"])
	return out


# --- Lichter ----------------------------------------------------------------------------

func spots() -> Array:
	return SITES[site()]["spots"]


func is_lit(spot: float) -> bool:
	return lamps.any(func(l: float) -> bool: return absf(l - spot) <= NEAR_SPOT)


## So viele Lichter stehen da, wo sie sollen.
func good() -> int:
	return spots().filter(is_lit).size() if site() != "" else 0


func row() -> bool:
	return good() == COUNT


## Index des Lichts neben dem Rover, -1 wenn keins da ist.
func beside() -> int:
	for i in lamps.size():
		if absf(lamps[i] - d) <= NEAR_SPOT:
			return i
	return -1


## Kann der Rover gerade ein Licht aufstellen oder aufheben?
func steady() -> bool:
	return absf(v) <= SLOW and lift <= 0.0 and lie <= 0.0 and work <= 0.0


func handle() -> void:
	var i := beside()
	if not steady() or i < 0 and lamps.size() >= COUNT:
		return
	if i >= 0:
		lamps.remove_at(i)
	else:
		lamps.append(d)
	v = 0.0
	work = WORK


# --- Fahren -------------------------------------------------------------------------------

## Boden unter dem Rover. In der Höhle fährt er unter dem Fels bis zur Basis.
static func floor_at(where: String, at: float) -> float:
	return -Base.PIT if where == "hoehle" else Base.height(where, at)


static func slope_at(where: String, at: float) -> float:
	return 0.0 if where == "hoehle" else Base.slope(where, at)


func drive(turn: float, dt: float) -> void:
	if lift > 0.0:
		_fly(dt)
	elif lie > 0.0:
		lie -= dt
	elif work > 0.0:
		work -= dt
	else:
		_roll(turn, dt)
	var s: Dictionary = SITES[site()]
	if d < s["from"] or d > s["to"]:
		d = clampf(d, s["from"], s["to"])
		v = 0.0


## Am Boden: Motor, Hangabtrieb und Haftung. Ohne Lenken rollt er aus und bleibt stehen, solange die Räder halten.
func _roll(turn: float, dt: float) -> void:
	var tilt := slope_at(site(), d)
	var pull := -G * sin(tilt)
	var grip := GRIP * G * cos(tilt)
	if turn != 0.0:
		face = signf(turn)
		if turn * v < FAST * absf(turn):
			pull += turn * grip
	elif absf(v) < 0.1 and absf(pull) <= grip:
		v = 0.0
		return
	else:
		pull -= signf(v) * ROLL
	v += pull * dt
	var side := v * cos(tilt)
	var climb := v * sin(tilt)
	var before := floor_at(site(), d)
	d += side * dt
	# Fällt der Boden schneller weg als der Rover, hebt er ab
	var over_ground := before + climb * dt - 0.5 * G * dt * dt - floor_at(site(), d)
	if over_ground > 0.0005 and absf(v) > 2.0:
		lift = over_ground
		v = side
		rise = climb - G * dt


func _fly(dt: float) -> void:
	var high := floor_at(site(), d) + lift + rise * dt
	d += v * dt
	rise -= G * dt
	lift = high - floor_at(site(), d)
	if lift > 0.0:
		return
	lift = 0.0
	var tilt := slope_at(site(), d)
	var hit := v * sin(tilt) - rise * cos(tilt)
	v = v * cos(tilt) + rise * sin(tilt)
	rise = 0.0
	if hit > HARD:
		lie = LIE
		v = 0.0
