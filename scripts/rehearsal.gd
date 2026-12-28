extends RefCounted
## Probeflug im Kopf des Bordcomputers: Ein zweites Schiff fliegt den ganzen Plan mit der echten Flugphysik voraus, Schub, Stufen und Luft
## inbegriffen. Danach weiß der Computer, ob der Treibstoff bis zum Ziel und auch wieder heim reicht. Das echte Schiff merkt davon nichts.
## Gerechnet wird in kleinen Stücken, ein Bild nach dem anderen.

const COPY := ["body", "x", "y", "vx", "vy", "t", "epoch", "ang", "om", "throttle", "ignited", "grounded", "chute_open", "chute_armed", "target", "soft",
	"passengers", "max_alt", "stalled", "after_used", "heat", "max_heat", "heat_proof", "start_mass", "life_used"]
const STEPS := 40                   # so viele Rechenschritte je Bild
const DT := 0.05
const LONGEST := 400000.0           # nach so viel Flugzeit gibt er auf
const CHUTE_LIMIT := 13.0           # m/s, so hart darf es am Schirm aufsetzen, siehe _land() in ship.gd
const NO_ORBIT := "Probeflug: Für die Umlaufbahn fehlt Treibstoff"
const HOME := "Probeflug: hin geht es, aber nicht heil wieder heim"

var ship = null
var goal := ""
var start := 0.0
var on_pad := false                 # auf der Rampe begonnen: Nach dem Start hilft das Ergebnis nicht mehr
var there := -1.0                   # m/s, die am Ziel noch übrig sind, -1 = nie angekommen
var home := false                   # und kommt es von dort auch heim?
var way_back := false               # der Rückweg wird gerade geflogen
var short := false                  # für den Rückweg fehlt Treibstoff, sonst scheitert er an Hitze oder Aufprall
var over := false
var told := -1.0                    # Flugzeit, seit der das Ergebnis zu sehen ist
var why := ""
var quick := 0                      # Schritte, damit er nie hängen bleibt


func _init(s, to: String) -> void:
	goal = to
	start = s.t
	on_pad = s.grounded and s.at_home()
	ship = s.get_script().new(["kapsel"], s.levels)
	# Nur Andocken und Mondbasis gehören zu Flügen, die er kennt. Die übrigen bräuchten eine Runde, und die darf ein Probeflug nicht anfassen.
	ship.challenges = {"docking": ship.challenges["docking"], "moonbase": ship.challenges["moonbase"]}
	for k in COPY:
		ship.set(k, s.get(k))
	ship.segs = s.segs.duplicate(true)
	ship.flags = s.flags.duplicate()
	ship.targets = s.targets.duplicate()
	ship.site = s.site
	ship.moon = s.moon
	ship.pilot = s.pilot.get_script().new("autopilot")
	ship.pilot.goal = to
	ship.pilot.engaged = true
	ship.pilot.last_body = s.body
	ship.pilot.landing = s.pilot.landing
	ship.pilot.spot = s.pilot.spot


func run() -> void:
	if over:
		return
	for i in STEPS:
		_step()
		if over:
			ship = null
			return


func _step() -> void:
	quick += 1
	var s = ship
	if s.grounded and not s.ignited:
		s.next_stage()
	s.events.clear()
	s.dropped.clear()
	if s.skip_left > 0.0 and s.can_warp():
		var r: float = s.radius()
		var dt := minf(s.skip_left, clampf(0.004 * sqrt(r * r * r / s.MU[s.body]), 0.25, 8.0))
		s.throttle = 0.0
		s.coasting = true
		s._step(dt)
		s.coasting = false
		s.skip_left = maxf(0.0, s.skip_left - dt)
	else:
		s.skip_left = 0.0
		s._step(DT)
	if s.finishing or s.outcome == "" and s.chute_armed:
		_arrived(true)                  # am Schirm: Den Rest entscheiden Hitze und Aufprall
	elif s.outcome == "crash":
		_fail("Verglüht beim Eintritt" if s.burned else "Der Flug endet mit einem Absturz")
	elif s.outcome != "" or s.pilot.done:
		_arrived(s.outcome != "moon")
	elif s.pilot.goal != goal and not way_back:
		_fail(NO_ORBIT)                 # er bricht ab und kommt am Schirm herunter
	elif not s.pilot.engaged:
		if s.pilot.stuck != "":
			_fail(s.pilot.stuck)
		else:
			_arrived(true)              # angekommen, die letzten Meter gehen von Hand
	elif s.busy != null:
		_arrived(true)
	elif s.t - start > LONGEST or quick > 60000:
		_fail("Kein Weg gefunden")


func _arrived(further: bool) -> void:
	if way_back or goal == "heim":
		var fall: Array = ship._fall(ship.body, ship.x, ship.y, ship.vx, ship.vy, ship.heat) if ship.outcome == "" else []
		home = ship.outcome == "recovered" or not fall.is_empty() and fall[1] < 0.97 and fall[2] < CHUTE_LIMIT + ship.soft
		if goal == "heim":
			there = ship.delta_v()
			if not home:
				_fail("Verglüht beim Eintritt" if not fall.is_empty() and fall[1] >= 0.97 else "Der Flug endet mit einem Absturz")
		over = true
		return
	there = ship.delta_v()
	if not further or ship.busy != null:        # an der Mondbasis geht es weiter, getankt hat er beim Aufsetzen
		over = true
		return
	way_back = true
	ship.pilot.done = false
	ship.pilot.goal = "heim"
	ship.pilot.forget()
	ship.pilot.engaged = true


func _fail(reason: String) -> void:
	over = true
	if way_back:
		short = ship.pilot.stuck != ""
		return
	there = -1.0
	why = reason


## [Text, geht es auf], [] solange er rechnet.
func verdict() -> Array:
	if not over:
		return []
	if there < 0.0:
		return [NO_ORBIT if why == NO_ORBIT else "Probeflug: geht nicht auf. %s" % why, false]
	if goal == "heim":
		return ["Probeflug: sicher gelandet", true]
	if way_back and not home:
		return [HOME, false] if not short else ["Probeflug: %d m/s bleiben, zu wenig für den Heimweg" % int(there), false]
	return ["Probeflug: geht auf, %d m/s bleiben übrig" % int(there), true]
