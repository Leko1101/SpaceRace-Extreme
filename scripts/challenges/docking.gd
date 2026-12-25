extends "res://scripts/challenges/challenge.gd"
## An der Station: Fracht abliefern, tanken und Module andocken. Die letzten Meter mit einem Modul fliegen die Spieler von Hand,
## gerechnet werden sie in scripts/docking.gd.

const Docking = preload("res://scripts/docking.gd")
const Parts = preload("res://scripts/parts.gd")

const READY := true
const ASK := 0.25                    # so oft fragt der Anflug nach, ob sich die Station geändert hat, in Sekunden

var flight: Docking = null           # läuft, solange ein Modul angedockt wird
var view_up := 0.0                   # dabei bleibt das Bild stehen, sonst wandert die Lenkung unter der Hand
var berth := Callable()              # fragt die Station nach dem Andockplatz: berth(uid) -> Dictionary aus projects/project.gd
var depot := 0.0                     # so voll macht die eigene Station die laufende Stufe, 0 bis 1
var wait := 0.0


func begin(_s, view) -> void:
	var station = view.camp.team.station
	berth = station.berth
	depot = station.measure(station.built())["tank"] / 100.0


func wants(s, id: String) -> bool:
	return id == "station" and (_has_freight(s) or _has_module(s) or _can_refuel(s))


func arrive(s, id: String) -> bool:
	if id != "station":
		return false
	if _has_module(s):
		_approach(s)
		if flight != null:
			return true
	if _has_freight(s):
		s.flags["dock_station"] = true
		s.flags["dock_netz"] = true        # in der Fracht steckt auch das Fangnetz, ein Modul bringt keins mit
		s.remove_payload("fracht")
		s.events.append("dock_station")
	if _can_refuel(s):
		s.flags["refuel"] = true
		var seg: Dictionary = s.bottom()
		seg["fuel"] = seg["fuel_max"] * depot
		seg["gas"] = seg["gas_max"]
		s.events.append("refuel")
	return false


func quiet(s, id: String) -> bool:
	return id == "station" and s.flags.has("dock_module") and s.target_relative(id)[4] < s.DOCK_DIST


func _has_freight(s) -> bool:
	return s.has_payload("fracht") and not s.flags.has("dock_station")


func _has_module(s) -> bool:
	return s.has_payload("modul") and Parts.part(s.find_payload("modul")).get("place", "m") == "m"


func _can_refuel(s) -> bool:
	var seg: Dictionary = s.bottom()
	return depot > 0.0 and not s.flags.has("refuel") and not seg["engines"].is_empty() and seg["fuel"] < seg["fuel_max"] * minf(depot, 0.95)


## Beginnt oder beendet den Anflug von Hand.
func take_over(s, to: Docking) -> void:
	flight = to
	if to != null:
		s.busy = self
	elif s.busy == self:
		s.busy = null


## Das Modul kommt auf die Nase, und die letzten Meter gehen von Hand. Bis dahin holt die Station das Schiff heran.
func _approach(s) -> void:
	var at := _berth(s, s.find_payload("modul"))
	if at.is_empty():
		return
	var rel: Array = s.target_relative("station")
	s.t += rel[4] / 20.0
	s.throttle = 0.0
	view_up = s.up_angle()
	# Höhe ohne das Modul, das jetzt auf der Nase sitzt
	var bare: float = Parts.total_height(s.segs) - Parts.PARTS["modul"]["h"]
	take_over(s, Docking.new(at, bare, atan2(-rel[1], -rel[0]), rel[5], wrapf(deg_to_rad(at["phase"] + at["spin"] * s.now()), -PI, PI)))
	s.events.append("docking")
	_follow(s)


## Der Andockplatz, {} wenn es keinen gibt. Gemeldet wird das einmal.
func _berth(s, uid: String) -> Dictionary:
	var at: Dictionary = berth.call(uid) if berth.is_valid() else {}
	if at.is_empty():
		if flight != null or not s.flags.has("no_berth"):
			s.events.append("no_berth")
		s.flags["no_berth"] = true
	return at


## Setzt das Schiff dorthin, wo es beim Andocken relativ zur Station gerade ist.
func _follow(s) -> void:
	var at: Array = s.target_state("station", s.now())
	var half := flight.length * 0.5
	s.ang = flight.ang
	s.x = at[0] + flight.x - cos(s.ang) * half
	s.y = at[1] + flight.y - sin(s.ang) * half
	s.vx = at[2] + flight.vx
	s.vy = at[3] + flight.vy
	s.om = 0.0


func up(_s) -> float:
	return view_up


func step(s, dt: float) -> void:
	wait -= dt
	if wait <= 0.0:
		wait = ASK
		var at := _berth(s, flight.uid)
		if at.is_empty():
			take_over(s, null)
			return
		flight.refresh(at)
	flight.step(dt, s.throttle_input, s.turn_input if s.strafe else 0.0, 0.0 if s.strafe else s.turn_input)
	_follow(s)
	s.events.append_array(flight.events.map(func(e: String) -> String: return "dock_" + e))
	flight.events.clear()
	if flight.crashed:
		s.impact_speed = flight.hit
		s.outcome = "crash"
	elif flight.docked:
		_release(s)


## Das Modul bleibt, das Schiff löst sich davon und treibt langsam nach außen.
func _release(s) -> void:
	s.flags["dock_station"] = true
	s.flags["dock_module"] = flight.uid
	s.flags["dock_turn"] = flight.turn
	s.remove_payload("modul")
	var out := flight.normal.rotated(flight.turn)
	var foot := flight.port_now() + out * (Docking.Station.CELL + 0.3 + Parts.total_height(s.segs))
	var at: Array = s.target_state("station", s.now())
	s.ang = (-out).angle()
	s.x = at[0] + foot.x
	s.y = at[1] + foot.y
	s.vx = at[2] + out.x * 0.4
	s.vy = at[3] + out.y * 0.4
	take_over(s, null)
	s.events.append("dock_module")


func loss(s) -> Array:
	if s.busy != self:
		return []
	return ["Station gerammt", "mit %.1f m/s, abprallen geht bis %d m/s" % [s.impact_speed, int(Docking.CRASH)], " an der Station"]


func result(s, view) -> Array:
	if not s.flags.has("dock_module"):
		return []
	return [["Angedockt", view.camp.team.station.find(s.flags["dock_module"]).get("name", "Modul")]]
