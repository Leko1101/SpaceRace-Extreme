extends "res://scripts/scenes/scene.gd"
## Die Station: ihr Bild aus der Ferne und das Andocken von Hand mit Rahmen, Hilfslinien und eigenen Instrumenten.
## scenes/shipyard.gd erbt davon: Dort wird genauso angedockt, nur Ort, Worte und Module sind andere.

const Station = preload("res://scripts/projects/station.gd")
const Project = preload("res://scripts/projects/project.gd")
const Controls = preload("res://scripts/controls.gd")
const Messages = preload("res://scripts/messages.gd")
const Craft = preload("res://scripts/craft.gd")
const Decor = preload("res://scripts/decor.gd")
const Art = preload("res://scripts/art.gd")
const W = preload("res://scripts/widgets.gd")

const HELP := {"andocken": [["thr", "vor, zurück"], ["turn", "drehen"], ["hold", "halten und drehen: seitlich schieben"], ["sas", "mitdrehen"], ["zoom", "Zoom"]]}
const WAY := 12.3                   # so viel Abstand hält die Hilfslinie zum äußersten Modul, in Metern


## Schlüssel des Ziels und des Projekts dazu.
func place() -> String:
	return "station"


func home() -> Project:
	return view.camp.team.projects[place()]


func words() -> Dictionary:
	return {"voll": "Für dieses Modul ist gerade kein Weg zur Station frei", "dreht": "Station dreht %.1f°/s", "still": "Station steht still"}


## Ein Modul dieses Ortes in Metern um die Mitte, wo gerade gezeichnet wird.
func module(type: String, paint: Color) -> void:
	Craft.module(flight, type, paint)


## Geht es beim Andocken um diesen Ort?
func mine(ship: Ship) -> bool:
	return ship.challenges["docking"].goal == place()


func docks(ship: Ship) -> bool:
	return ship.docking != null and mine(ship)


func size(target: String) -> float:
	return 18.0 if target == "station" else 0.0


func draw_target(target: String, pos: Vector2, k: float) -> bool:
	if target != "station":
		return false
	var st: Station = view.camp.team.station
	var up: float = view.ship.up_angle()
	var dark: Array = st.measure(st.built())["dark"]
	Craft.station(flight, st.built(), pos, k, -turn() + up - PI / 2.0, dark)
	Decor.station(flight, st.built(), pos, k, -turn() + up - PI / 2.0, dark)
	return true


## Lage der Station im Raum zur Weltzeit dieses Fluges, gegen den Uhrzeigersinn.
func turn() -> float:
	return view.ship.docking.turn if docks(view.ship) else home().angle_at(view.ship.now())


func owns(ship: Ship) -> bool:
	return docks(ship)


func phase(ship: Ship) -> String:
	return "andocken" if docks(ship) else ""


func help() -> Dictionary:
	return HELP


## Hilft jemand, sagt der Ort dieser Rolle, was zu tun ist.
func hint(ship: Ship, _l: Dictionary) -> Array:
	return ["", "Bringt das Modul langsam in den Rahmen"] if docks(ship) and not view.joint.helping(view.player) else []


## Beim Andocken schaltet die Lagehilfe das Mitdrehen, alle anderen Tasten ruhen.
func input(ship: Ship) -> bool:
	if not docks(ship):
		return false
	if view.pressed("sas") and not flight.autopilot_takes(ship):
		if ship.computer_level() >= 2:
			ship.docking.follow = not ship.docking.follow
			view.sound("click")
		else:
			view.toast("Mitdrehen kann erst der Flugcomputer Stufe 2", 5.0, Messages.ANTWORT)
	return true


func event(ship: Ship, what: String) -> bool:
	if what in ["docking", "dock_bump", "dock_again", "no_berth", "dock_module"] and not mine(ship):
		return false
	match what:
		"dock_station":
			view.toast("Fracht übergeben!" if view.simulation else view.camp.deliver(view.player), 7.0)
			view.sound("buy")
		"docking":
			flight.show_map = false
			view.toast("Das Modul sitzt jetzt auf der Nase. Bringt es an seinen Platz!", 7.0, Messages.ANTWORT)
			view.sound("stage")
		"dock_bump":
			view.sound("click")
			Controls.rumble(view.player, 0.5, 0.7, 0.2)
		"dock_again": view.toast("Zu weit abgetrieben. Neuer Anflug.", 5.0, Messages.ANTWORT)
		"no_berth": view.toast(words()["voll"], 7.0)
		"dock_module":
			view.toast("Angedockt! (Übung, zählt nicht)" if view.simulation else view.camp.dock_module(view.player, ship.flags["dock_module"], ship.now(), ship.flags["dock_turn"]), 7.0)
			view.sound("win")
			Controls.rumble(view.player, 0.6, 0.9, 0.4)
		"refuel":
			view.toast("Station: aufgetankt, jetzt %d m/s Δv" % int(ship.delta_v()), 6.0)
			view.sound("buy")
		_: return false
	return true


# --- Andocken: Bild ----------------------------------------------------------

## Mitte des Bildes: zwischen Schiff und Andockplatz.
func center(ship: Ship) -> Array:
	var st := Ship.target_state(place(), ship.now())
	var mid := (Vector2(ship.docking.x, ship.docking.y) + ship.docking.port_now()) * 0.5
	return [st[0] + mid.x, st[1] + mid.y]


## Schiff und Andockplatz bleiben zusammen im Bild, je näher, desto größer.
func aim(ship: Ship) -> Array:
	if not docks(ship):
		return []
	var d: Ship.Docking = ship.docking
	var gap := (Vector2(d.x, d.y) - d.port_now()).rotated(PI / 2.0 - ship.dock_up).abs() * 0.5 + Vector2.ONE * (d.length * 0.5 + 4.0)
	var low := maxf(hud.bottom_y - 8.0, flight.FREE_TOP + 160.0)
	flight.framed = true
	return [minf(22.0, minf((flight.size.x * 0.5 - 14.0) / gap.x, (low - flight.FREE_TOP) * 0.5 / gap.y)) * flight.landing_zoom, (flight.FREE_TOP + low) * 0.5]


## Andockplatz, Hilfslinien und das Schiff mit dem Modul auf der Nase.
func draw_ship(ship: Ship, cam: Array) -> void:
	var d: Ship.Docking = ship.docking
	var here := Ship.target_state(place(), ship.now())
	var on := func(p: Vector2) -> Vector2: return at(cam, here[0] + p.x, here[1] + p.y)
	var s: float = cam[4]
	var r := d.reading()
	var out := d.normal.rotated(d.turn)
	var side := out.orthogonal()
	var port := d.port_now()
	var fits: bool = absf(r["off"]) < 0.8 and absf(r["tilt"]) < Ship.Docking.ANGLE
	var tone := Style.GOOD if fits else Style.TARGET
	# Platz des Moduls als Rahmen, davor die Einflugschneise
	var half := Station.CELL * 0.5
	var frame := [port + side * half, port + side * half + out * Station.CELL, port - side * half + out * Station.CELL, port - side * half]
	for k in 4:
		flight.draw_dashed_line(on.call(frame[k]), on.call(frame[(k + 1) % 4]), Color(tone, 0.9), 2.0, 6.0)
	for k in [-1.0, 1.0]:
		flight.draw_dashed_line(on.call(port + out * Station.CELL + side * k * 1.2), on.call(port + out * 34.0 + side * k * 1.2), Color(tone, 0.45), 1.5, 8.0)
	var guide: bool = ship.computer_level() >= 3 or view.pilot == "bo"
	if guide and ship.outcome == "":
		var points := best_line(d)
		for k in points.size() - 1:
			flight.draw_dashed_line(on.call(points[k]), on.call(points[k + 1]), Style.GOLD, 2.0, 5.0)
		# Wohin das Schiff in den nächsten Sekunden treibt
		for k in range(1, 9):
			flight.draw_circle(on.call(Vector2(d.x, d.y) + Vector2(d.vx, d.vy) * k * 1.5), 2.2, Color(Style.TEXT, 0.8 - 0.07 * k))
	if ship.outcome == "crash":
		return
	var mid := Vector2(d.x, d.y)
	var nose := Vector2.from_angle(d.ang)
	var rot: float = -angle_difference(ship.dock_up, d.ang)
	var segs := Art.without_module(ship.segs)
	var body := on.call(mid - nose * Station.CELL * 0.5) as Vector2
	Art.outline(flight, body, rot, s, segs, 0.0, Style.DIM)
	Art.rocket(flight, body, rot, s, segs, 0.0, 0.0, view.color)
	_draw_jets(ship, d, Station.CELL, on, s)
	# Das Modul liegt so, wie es nachher an der Station sitzt
	var m := home().find(d.uid)
	if not m.is_empty():
		var tilt := rot + angle_difference(Vector2(d.normal.x, -d.normal.y).angle(), PI / 2.0)
		flight.draw_set_transform(on.call(mid + nose * (d.length - Station.CELL) * 0.5), tilt, Vector2.ONE * s)
		module(m["type"], Craft.PAINT[m["color"]])
		flight.draw_set_transform(Vector2.ZERO)
		Decor.draw(flight, Decor.field(on.call(mid + nose * (d.length - Station.CELL) * 0.5), s), m, tilt)
	var tip: Vector2 = on.call(d.tip())
	flight.draw_circle(tip, 4.0, Style.BACK)
	flight.draw_circle(tip, 2.8, tone)
	W.player_sign(flight, on.call(mid - nose * (d.length * 0.5 + 2.0)), 7.0, view.player)
	if r["speed"] > 0.05:
		var way := Vector2(d.vx, d.vy) - Vector2(-d.spin * d.y, d.spin * d.x)
		flight._arrow(on.call(mid), (on.call(mid + way) - on.call(mid)).angle(), 46.0 + minf(way.length() * 14.0, 60.0), Style.GOOD if r["speed"] <= Ship.Docking.SPEED else Style.BAD, "%.1f m/s" % r["speed"])


## Weg für die Mitte des Schiffs: außen um die Station herum, dann gerade in die Schneise.
static func best_line(d: Ship.Docking) -> Array:
	var out := d.normal.rotated(d.turn)
	var last := d.port_now() + out * d.length * 0.5
	var door := d.port_now() + out * (d.length * 0.5 + 12.0)
	var here := Vector2(d.x, d.y)
	var round_it: float = d.boxes.reduce(func(far: float, b: Vector2) -> float: return maxf(far, b.length() + WAY), 34.0)
	var points: Array = [here]
	if absf((here - d.port_now()).dot(out.orthogonal())) > 1.0:
		var way := angle_difference(here.angle(), door.angle())
		var n := int(absf(way) / 0.5)
		for k in range(1, n + 1):
			points.append(Vector2.from_angle(here.angle() + way * k / (n + 1)) * maxf(lerpf(here.length(), door.length(), float(k) / (n + 1)), round_it))
		points.append(door)
	points.append(last)
	return points


## Kleine Gasstöße auf der Gegenseite der Schubrichtung. cargo ist die Länge der Last auf der Nase, dort sitzen keine Düsen.
func _draw_jets(ship: Ship, d: Ship.Docking, cargo: float, on: Callable, _s: float) -> void:
	if ship.outcome != "":
		return
	var nose := Vector2.from_angle(d.ang)
	var right := nose.orthogonal()
	var mid := Vector2(d.x, d.y)
	var jets: Array = []
	var f := ship.throttle_input
	var q := ship.turn_input
	if absf(f) > 0.1:
		var back := mid - nose * d.length * 0.5 if f > 0.0 else mid + nose * (d.length * 0.5 - cargo)
		for k in [-1.0, 1.0]:
			jets.append([back + right * k * 1.1, -nose * signf(f)])
	if absf(q) > 0.1:
		var a := mid + nose * (d.length * 0.5 - cargo)
		var b := mid - nose * d.length * 0.5
		jets.append([a - right * signf(q) * 1.1, -right * signf(q)])
		jets.append([b - right * signf(q) * 1.1, -right * signf(q)] if ship.strafe else [b + right * signf(q) * 1.1, right * signf(q)])
	for j in jets:
		var from: Vector2 = on.call(j[0])
		var to: Vector2 = on.call(j[0] + j[1] * 2.6)
		var wide := (to - from).orthogonal() * 0.28
		flight.draw_colored_polygon(PackedVector2Array([from, to + wide, to - wide]), Color(1, 1, 1, 0.55))


# --- Andocken: Anzeige --------------------------------------------------------

## Beim Andocken zählen nur Abstand, Tempo und Schubgas.
func strip(ship: Ship, x0: float, col: float) -> bool:
	if not docks(ship):
		return false
	var d := ship.docking
	_values(d, d.reading()["far"], words()["dreht"] % absf(rad_to_deg(d.spin)) if d.spin != 0.0 else words()["still"], x0, col)
	return true


## Die drei Werte für einen Anflug, turning steht klein unter dem Tempo. Bis limit ist es grün.
func _values(d: Ship.Docking, far: float, turning: String, x0: float, col: float, limit := Ship.Docking.SPEED) -> void:
	var r := d.reading()
	hud._value(x0, "Abstand", "%.1f m" % far)
	W.text(hud.ci, Vector2(x0, 67), "%s %.1f m/s" % ["näher mit" if r["closing"] >= 0.0 else "weg mit", absf(r["closing"])], Style.SMALL, Style.DIM)
	hud._value(x0 + col, "Tempo", "%.1f m/s" % r["speed"], Style.GOOD if r["speed"] <= limit else (Style.BAD if r["speed"] > Ship.Docking.CRASH else Style.TEXT))
	W.text(hud.ci, Vector2(x0 + col, 67), turning, Style.SMALL, Style.DIM)
	var gas := d.gas / Ship.Docking.GAS
	hud._value(x0 + 2.0 * col, "Schubgas", "%d %%" % ceili(gas * 100.0) if gas > 0.0 else "Reserve", Style.TEXT if gas > 0.2 else Style.BAD)
	W.bar(hud.ci, Rect2(x0 + 2.0 * col, 58, col, 10), gas, Style.GOOD if gas > 0.2 else Style.BAD)


## Die drei Bedingungen fürs Andocken, jede mit Haken, sobald sie stimmt.
func bottom(ship: Ship) -> void:
	if not docks(ship):
		return
	var d := ship.docking
	var r := d.reading()
	_checks([
		["Versatz %.1f m" % absf(r["off"]), "höchstens %.1f" % 1.0, absf(r["off"]) <= 1.0],
		["Tempo %.1f m/s" % r["speed"], "höchstens %.1f" % Ship.Docking.SPEED, r["speed"] <= Ship.Docking.SPEED],
		["Schief %d°" % roundi(absf(r["tilt"])), "höchstens %d" % int(Ship.Docking.ANGLE), absf(r["tilt"]) <= Ship.Docking.ANGLE]])


## Drei Bedingungen nebeneinander: [Wert, Grenze, erfüllt]
func _checks(list: Array) -> void:
	var all: bool = list.all(func(k: Array) -> bool: return k[2])
	var box: Rect2 = hud._row(52.0, minf(480.0, flight.size.x - 2.0 * Style.GAP), Style.GOOD if all else Color(1, 1, 1, 0.08), 2.0 if all else 1.0)
	for i in 3:
		var x := box.position.x + 10.0 + i * (box.size.x - 10.0) / 3.0
		var col: Color = Style.GOOD if list[i][2] else Style.TEXT
		W.mark(hud.ci, Vector2(x + 6.0, box.position.y + 18.0), "fertig" if list[i][2] else "offen")
		W.text(hud.ci, Vector2(x + 18.0, box.position.y + 23.0), list[i][0], Style.SMALL, col)
		W.text(hud.ci, Vector2(x + 18.0, box.position.y + 42.0), list[i][1], Style.SMALL, Style.DIM)
