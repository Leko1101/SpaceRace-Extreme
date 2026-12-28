extends RefCounted
## Instrumente der Flugansicht. Alles liegt auf Feldern am Rand, die Mitte bleibt für die Rakete frei.
## Oben: große Werte, darunter Aufträge (links) und Bahn (rechts). Unten: Ansagen, Warnungen und Tastenhilfe.

const Parts = preload("res://scripts/parts.gd")
const Ship = preload("res://scripts/ship.gd")
const Bodies = preload("res://scripts/bodies.gd")
const Campaign = preload("res://scripts/campaign.gd")
const Controls = preload("res://scripts/controls.gd")
const Style = preload("res://scripts/style.gd")
const W = preload("res://scripts/widgets.gd")
const Messages = preload("res://scripts/messages.gd")

const STRIP := 80.0                 # Höhe der Leiste mit den großen Werten
const HELP_TIME := 7.0              # so lange bleibt die Tastenhilfe nach einem Phasenwechsel stehen
const TOAST_WIDTH := 200.0
const G := Style.GAP

## Tastenhilfe je Flugphase: [Kurzname in Controls.SHORT, Text]
const HELP := {
	"rampe": [["ok", "Zünden"], ["thr", "Schub"], ["turn", "Drehen"], ["target", "Ziel"], ["zoom", "Zoom"]],
	"aufstieg": [["turn", "Drehen"], ["thr", "Schub"], ["ok", "Stufe, Schirm"], ["map", "Karte"]],
	"all": [["map", "Karte"], ["skip", "Vorspulen"], ["hold", "halten: Zeitraffer"], ["target", "Ziel"], ["sas", "Lagehilfe"]],
	"docken": [["sas", "Lagehilfe"], ["thr", "Schub"], ["turn", "Drehen"], ["target", "Ziel"], ["zoom", "Zoom"]],
	"abstieg": [["ok", "Stufe, Schirm"], ["turn", "Drehen"], ["thr", "Schub"]],
	"mond": [["thr", "Bremsen"], ["turn", "Drehen"], ["sas", "Lagehilfe"], ["zoom", "Zoom"]],
	"karte": [["map", "zurück"], ["target", "Ziel"], ["zoom", "Zoom"], ["pan", "Verschieben"]],
	"alle": [["ok", "Stufe, Schirm"], ["thr", "Schub"], ["turn", "Drehen"], ["sas", "Lagehilfe"], ["target", "Ziel"], ["map", "Karte"], ["zoom", "Zoom"], ["skip", "Vorspulen"], ["hold", "halten: Zeitraffer"], ["payload", "Satellit"], ["abort", "halten: Flug beenden"]],
}

var flight                          # flight.gd (ohne Typ wegen gegenseitigem Laden)
var view
var ci: CanvasItem                  # eigene Lage über der Welt, sie wackelt und verblasst unabhängig
var phase := "rampe"
var seen := {}                      # Phasen, deren Tasten in diesem Flug schon gezeigt wurden
var help_left := 0.0
var help_all := false
var toast_y := 0.0                  # Unterkante der Meldungen, die Karte beginnt darunter
var left_y := 0.0                   # hier geht es unter den Feldern links und rechts weiter
var right_y := 0.0
var bottom_y := 0.0                 # oberste belegte Zeile unten
var row_end := 0.0                  # rechte Grenze der untersten Zeile, dort steht der Hinweis auf die Hilfe


func begin() -> void:
	phase = "rampe"
	seen = {}
	help_left = 0.0
	help_all = false
	bottom_y = flight.size.y - flight.FREE_BOTTOM    # bis zum ersten Zeichnen, die Kamera rechnet schon vorher damit


func step(delta: float) -> void:
	help_left = maxf(0.0, help_left - delta)
	var now := _phase(view.ship)
	if now != phase:
		phase = now
		if not seen.has(now):
			seen[now] = true
			help_left = HELP_TIME
			help_all = false


## Holt die ganze Tastenhilfe zurück oder blendet sie wieder aus.
func toggle_help() -> void:
	help_all = help_left <= 0.0 or not help_all
	help_left = HELP_TIME * 2.0 if help_all else 0.0


func _phase(ship: Ship) -> String:
	if not ship.ignited:
		return "rampe"
	for sc in flight.scenes:
		if sc.owns(ship) and sc.phase(ship) != "":
			return sc.phase(ship)
	if flight.show_map:
		return "karte"
	for sc in flight.scenes:
		if sc.phase(ship) != "":
			return sc.phase(ship)
	if docking(ship):
		return "docken"
	if not Bodies.is_home(ship.body):
		return "mond"
	if not ship.in_atmosphere():
		return "all"
	return "aufstieg" if ship.vertical_speed() >= 0.0 or ship.thrust_now > 0.0 else "abstieg"


## Tasten einer Phase, auch der eigenen eines Ortes.
func help_of(name: String) -> Array:
	for sc in flight.scenes:
		if sc.help().has(name):
			return sc.help()[name]
	return HELP[name]


## Nah genug an Station, Wrack, Notruf oder einem Ziel am Mond, dass die Mitte ganz frei bleiben soll.
func docking(ship: Ship) -> bool:
	if flight.stage() != null:
		return true
	if not ship.at_target_body() or ship.target == "mond" or ship.in_atmosphere() or flight.landing:
		return false
	return ship.target_relative(ship.target)[4] < 20000.0


# --- Zeichnen --------------------------------------------------------------------------------

func draw() -> void:
	var ship: Ship = view.ship
	var small: bool = flight.show_map or docking(ship)
	_draw_strip(ship)
	left_y = STRIP + 2.0 + G
	right_y = left_y
	if view.school != null:
		left_y = view.school.draw_field(ci, Vector2(G, left_y), flight.size.x * 0.5 - G * 1.5) + G
	elif not view.simulation and not view.last:
		_draw_contracts(ship, small)
	if flight.show_map:
		_draw_course(ship)
	if flight.stage() == null:
		_draw_orbit(ship)
	if Bodies.is_home(ship.body) and ship.altitude() < 60000.0 and not flight.show_map and ship.outcome == "":
		_draw_spots(ship)
	_draw_toasts(small)
	_draw_bottom(ship)


func _value(x: float, label: String, value: String, col := Style.TEXT) -> void:
	W.text(ci, Vector2(x, 20), label, Style.SMALL, Style.DIM)
	W.text(ci, Vector2(x, 47), value, Style.LARGE, col)


## Die drei wichtigsten Werte groß, dazu Spieler, Uhr, Schub und Stufen.
func _draw_strip(ship: Ship) -> void:
	var width: float = flight.size.x
	ci.draw_rect(Rect2(0, 0, width, STRIP), Style.FIELD)
	ci.draw_rect(Rect2(0, STRIP, width, 2), view.color)
	W.player_sign(ci, Vector2(20, 16), 8.0, view.player)
	W.text(ci, Vector2(36, 22), "Spieler %d" % (view.player + 1), Style.MEDIUM, view.color)
	W.text(ci, Vector2(12, 45), ("Flugschule" if view.school != null else "Simulator") if view.simulation else Campaign.date_text(view.mission.clock(ship)), Style.SMALL)
	W.text(ci, Vector2(12, 67), "Sternenschiff" if view.last else "%d Stufe%s" % [ship.segs.size(), "" if ship.segs.size() == 1 else "n"], Style.SMALL, Style.DIM)
	var x0 := 136.0
	var col := (width - x0 - 12.0) / 3.0
	if flight.scenes.any(func(sc) -> bool: return sc.strip(ship, x0, col)):
		return
	var vs := ship.vertical_speed()
	var falling := vs < -6.0 and ship.clearance() < 3000.0 and ship.chute_open < 0.5
	_value(x0, "Höhe", view.dist(maxf(0.0, ship.clearance())))
	W.text(ci, Vector2(x0, 67), "%s %.1f m/s" % ["sinkt" if vs < -0.05 else "steigt", absf(vs)], Style.SMALL, Style.BAD if falling else Style.DIM)
	_value(x0 + col, "Tempo", "%d m/s" % int(ship.speed()))
	W.text(ci, Vector2(x0 + col, 67), "Schub", Style.SMALL, Style.DIM)
	var thrust_w := maxf(48.0, W.text_width("Schub", Style.SMALL) + 8.0)
	W.bar(ci, Rect2(x0 + col + thrust_w, 58, col - 16.0 - thrust_w, 10), ship.throttle, Style.TEXT)
	var seg := ship.bottom()
	var fuel: float = Parts.seg_fuel(seg) / maxf(seg["fuel_max"] + (seg["side_max"] if seg["sides"] > 0 else 0.0), 0.001)
	_value(x0 + 2.0 * col, "Treibstoff", "%d %%" % ceili(fuel * 100.0), Style.TEXT if fuel > 0.25 else Style.BAD)
	W.bar(ci, Rect2(x0 + 2.0 * col, 58, col, 10), fuel, Style.GOOD if fuel > 0.25 else Style.BAD)


## Zustand eines Auftrags für die Anzeige. Der Haken aus mission.gd heißt nur, dass die Flugbedingung erfüllt ist:
## Bei Rückkehraufträgen fehlt dann noch die Landung, und ohne Kapsel sind sie gar nicht zu schaffen.
func _state(c: Dictionary, p: Array) -> String:
	if "braucht" in p[0]:
		return "fehlt"
	if not p[1]:
		return "offen"
	return "landen" if c.get("ret", false) else "fertig"


## Der Auftrag, der gerade zählt, ausführlich. Der Rest nur mit Zeichen und Namen.
func _draw_contracts(ship: Ship, small: bool) -> void:
	var list: Array = []
	for c in flight.tracked():
		var p: Array = view.mission.progress_text(c, ship)
		var what: String = p[0].trim_prefix(c["name"]).lstrip(" :")
		list.append([c["name"], what if what != "" else Campaign.describe(c), _state(c, p)])
	var first := 0
	for want in ["fehlt", "fertig", "landen", "offen"]:
		for i in range(list.size() - 1, -1, -1):
			if list[i][2] == want:
				first = i
	var width: float = flight.size.x * 0.5 - G * 1.5
	var r := Rect2(G, left_y, width, 28)
	if list.is_empty():
		return
	if not small:
		r.size.y = 48.0 if list.size() == 1 else 70.0
	W.field(ci, r)
	left_y = r.end.y + G
	var y := r.position.y
	if not list.is_empty():
		var main: Array = list[first]
		var tone: Color = {"fehlt": Style.BAD, "offen": Style.TEXT}.get(main[2], Style.GOOD)
		W.mark(ci, Vector2(r.position.x + 14, y + 14), main[2])
		if small:
			var w := W.text_width(main[0], Style.SMALL)
			W.text(ci, Vector2(r.position.x + 28, y + 19), main[0], Style.SMALL, tone)
			W.text(ci, Vector2(r.position.x + 36 + w, y + 19), W.fit(main[1], Style.SMALL, width - w - 44), Style.SMALL, Style.DIM)
			return
		W.text(ci, Vector2(r.position.x + 28, y + 20), W.fit(main[0], Style.MEDIUM, width - 36), Style.MEDIUM, tone)
		W.text(ci, Vector2(r.position.x + 28, y + 39), W.fit(main[1], Style.SMALL, width - 36), Style.SMALL)
		y += 48.0
		if list.size() > 1:
			list.remove_at(first)
			_draw_rest(list, Vector2(r.position.x + 14, y + 8), r.end.x - G)

## Weitere Aufträge in einer Zeile. Was nicht hineinpasst, wird nur gezählt.
func _draw_rest(list: Array, at: Vector2, end: float) -> void:
	for i in list.size():
		var w := W.text_width(list[i][0], Style.SMALL)
		var room := end - at.x - (0.0 if i == list.size() - 1 else 32.0)
		if w + 12.0 > room:
			W.text(ci, at + Vector2(-6, 5), "+%d" % (list.size() - i), Style.SMALL, Style.DIM)
			return
		W.mark(ci, at, list[i][2])
		W.text(ci, at + Vector2(12, 5), list[i][0], Style.SMALL, Style.DIM)
		at.x += w + 32.0


## In der Karte: was der Kurs am Ziel ergibt.
func _draw_course(ship: Ship) -> void:
	var info := ""
	if not ship.encounter.is_empty():
		info = _meeting(ship, flight._met_body())
	elif ship.target != "mond" and ship.closest_dist < maxf(60000.0, ship.near_range()):
		info = "Annäherung auf %s mit %d m/s" % [view.dist(ship.closest_dist), int(ship.closest_speed)]
	if info == "":
		return
	var r := Rect2(G, left_y, flight.size.x * 0.5 - G * 1.5, 28)
	W.field(ci, r)
	W.text(ci, r.position + Vector2(8, 19), W.fit(info, Style.SMALL, r.size.x - 16), Style.SMALL, Style.GOOD)
	left_y = r.end.y + G


## Was am nächsten Himmelskörper passiert, den die Bahn erreicht.
func _meeting(ship: Ship, met: int) -> String:
	if met == Bodies.MOND:
		return "Mondbegegnung: " + ("Kurs trifft den Mond" if ship.path_impact else "Vorbeiflug in %s" % view.dist(ship.path_moon_pe))
	var low := ship.path_moon_pe
	if low == INF:
		for p in ship.path_next:        # an der Erde misst die Vorhersage den tiefsten Punkt nicht mit
			low = minf(low, p.length() - Bodies.radius(met))
	var name: String = Bodies.LIST[met]["name"] + ": "
	if ship.path_impact or low <= 0.0:
		return name + "Kurs führt zum Boden"
	if low < Bodies.atmo(met):
		return name + "Kurs führt in die Luft"
	return name + ("Vorbeiflug in %s" % view.dist(low) if low < INF else "Kurs führt hin")


## Bahnwerte, jeder erst dann, wenn er etwas nützt.
func _draw_orbit(ship: Ship) -> void:
	if ship.grounded:
		return
	var space := not ship.in_atmosphere() or not Bodies.has_air(ship.body)
	var o := ship.orbit()
	var rows: Array = [["Δv übrig", "%d m/s" % int(ship.delta_v()), Style.TEXT]]
	if o[0] > 1000.0 or flight.show_map:
		rows.append(["Apoapsis", view.dist(o[0]), Style.TEXT])
	if space or o[0] > Bodies.atmo(Bodies.ERDE) or flight.show_map:
		rows.append(["Periapsis", view.dist(o[1]), Style.GOOD if o[1] > Bodies.atmo(ship.body) else Style.TEXT])
	var planned: bool = ship.pilot != null and ship.pilot.knows(ship)
	if planned and ship.pilot.engaged:
		rows.append(["Lage", "Autopilot", Style.GOLD])
	elif ship.may_hold():
		rows.append(["Lage", Ship.SAS_NAMES[ship.sas], Style.TEXT])
	if planned:
		rows.append(["Ziel", ship.pilot.goal_name(ship), Style.TARGET])
	elif flight.show_map or (space and ship.at_target_body() and ship.target != "mond"):
		rows.append(["Ziel", Ship.TARGETS[ship.target]["name"], Style.TARGET])
	var gas := 0.0
	var gas_max := 0.0
	for g in ship.segs:
		gas += g["gas"]
		gas_max += g["gas_max"]
	if gas_max > 0.0 and space:
		rows.append(["Düsen", "%d %%" % ceili(gas / gas_max * 100.0), Style.TEXT])
	for sc in flight.scenes:
		rows.append_array(sc.rows(ship))
	var width: float = flight.size.x * 0.5 - G * 1.5
	var r := Rect2(flight.size.x * 0.5 + G * 0.5, right_y, width, 8.0 + 20.0 * ceili(rows.size() / 2.0))
	W.field(ci, r)
	right_y = r.end.y + G
	var cell := (width - 32.0) * 0.5
	for i in rows.size():
		var at := r.position + Vector2(8.0 + (i % 2) * (cell + 16.0), 19.0 + 20.0 * int(i / 2.0))
		W.text(ci, at, rows[i][0], Style.SMALL, Style.DIM)
		W.text(ci, at, rows[i][1], Style.SMALL, rows[i][2], HORIZONTAL_ALIGNMENT_RIGHT, cell)


## Richtung und Abstand zu den Landezielen, je nach Seite am linken oder rechten Rand.
func _draw_spots(ship: Ship) -> void:
	for t in flight.spot_targets():
		var gap: float = t[0] - ship.ground_pos()
		var right := gap > 0.0
		var line := "" if ship.grounded else "Landung %s daneben" % view.dist(absf(flight.forecast - t[0]))
		var width := maxf(W.text_width(line, Style.SMALL), 90.0) + 40.0
		var h := 28.0 if line == "" else 46.0
		var r := Rect2(flight.size.x - G - width if right else G, right_y if right else left_y, width, h)
		W.field(ci, r)
		var tip := Vector2(r.end.x - 8.0 if right else r.position.x + 8.0, r.get_center().y)
		var back := -12.0 if right else 12.0
		ci.draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(back, -8), tip + Vector2(back, 8)]), t[1])
		var x := r.position.x + (8.0 if right else 28.0)
		W.text(ci, Vector2(x, r.position.y + 19), "Ziel %s" % view.dist(absf(gap)), Style.SMALL, t[1])
		W.text(ci, Vector2(x, r.position.y + 37), line, Style.SMALL)
		if right:
			right_y = r.end.y + G
		else:
			left_y = r.end.y + G


## Meldungen links unter den Aufträgen, die wichtigsten oben. Was nicht passt, wartet, siehe messages.gd.
## In Karte und beim Andocken breiter und flacher, damit sie über Planet und Ziel bleiben.
func _draw_toasts(small: bool) -> void:
	var y := left_y
	var width: float = flight.size.x * 0.5 - G * 1.5 if small else TOAST_WIDTH
	var end: float = left_y + (40.0 if flight.show_map else 60.0) if small else flight.size.y * 0.55
	for m in view.messages.ordered():
		m["visible"] = y <= end
		if m["visible"]:
			y += W.toast(ci, Vector2(G, y), width, Messages.label(m), view.color, clampf(m["left"], 0.0, 1.0)) + 4.0
	toast_y = y


# --- Unterer Rand: von unten nach oben gestapelt ------------------------------------------------

func _row(h: float, width: float, edge := Color(1, 1, 1, 0.08), line := 1.0) -> Rect2:
	var r := Rect2(maxf(minf((flight.size.x - width) * 0.5, row_end - width), G), bottom_y - h, width, h)
	row_end = flight.size.x - G
	W.field(ci, r, edge, line)
	bottom_y = r.position.y - 6.0
	return r


## Beschrifteter Balken. label steht neben der Füllung, damit es immer lesbar ist.
func _gauge(label: String, part: float, col: Color, loud := false) -> void:
	var r := _row(30.0, minf(flight.size.x - 2.0 * G, 400.0), col if loud else Color(1, 1, 1, 0.08), 2.0 if loud else 1.0)
	W.text(ci, r.position + Vector2(10, 21), label, Style.MEDIUM if loud else Style.SMALL, col if loud else Style.TEXT)
	W.bar(ci, Rect2(r.position + Vector2(172, 9), Vector2(r.size.x - 184, 12)), part, col)


## Aufforderung mit Tastensymbol davor.
func _prompt(k: String, s: String, px: int, h: float) -> void:
	var kw := W.key_width(k) + 10.0 if k != "" else 0.0
	var tw := W.text_width(s, px)
	var r := _row(h, kw + tw + 32.0)
	if k != "":
		W.key(ci, r.position + Vector2(16, (h - 22.0) * 0.5), k, 1.0, Controls.on_pad(view.player))
	W.text(ci, r.position + Vector2(16 + kw, h * 0.5 + px * 0.36), s, px)


func _draw_bottom(ship: Ship) -> void:
	bottom_y = flight.size.y - G
	row_end = flight.size.x - G
	if ship.outcome == "crash":
		_draw_cause()
		return
	var l: Dictionary = view.labels()
	_draw_help(ship, l)
	var hint := _hint(ship, l)
	if hint[1] != "":
		_prompt(hint[0], hint[1], Style.MEDIUM, 32.0)

	for sc in flight.scenes:
		sc.bottom(ship)
	var planned: bool = ship.pilot != null and ship.pilot.knows(ship)
	var plan: Array = ship.pilot.tell if planned else ship.dock_plan()
	if not planned and plan.is_empty():
		plan = ship.nav_plan()
	if planned:
		_draw_pilot(ship, l)
	if not plan.is_empty() and ship.skip_left <= 0.0 and not ship.finishing:
		var need := maxf(W.text_width(plan[0], Style.MEDIUM), W.text_width(plan[1], Style.SMALL)) + 32.0
		var r := _row(50.0, minf(need, flight.size.x - 2.0 * G), Style.TEXT if plan[2] else Color(Style.TARGET, 0.8), 2.0 if plan[2] else 1.0)
		W.text(ci, r.position + Vector2(0, 21), plan[0], Style.MEDIUM, Style.TEXT, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
		W.text(ci, r.position + Vector2(0, 41), plan[1], Style.SMALL, Style.DIM, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	if ship.has_afterburner() and ship.thrust_now > 0.0:
		_prompt(l["thr"].get_slice("/", 0), "nochmal bei Vollgas: Nachbrenner", Style.SMALL, 30.0)
	elif ship.after_left > 0.0:
		_gauge("Nachbrenner", ship.after_left / 10.0, Style.TEXT)
	_draw_brake(ship)
	_draw_heat(ship)
	if flight.abort_hold > 0.0:
		_gauge("Flug beenden", flight.abort_hold, Style.BAD)
	if not ship.ignited:
		_prompt(l["ok"], "ZÜNDEN", Style.LARGE, 48.0)


## Über der Ansage: ob der Treibstoff reicht, solange man noch etwas ändern kann, und wie man den Autopiloten einschaltet.
func _draw_pilot(ship: Ship, l: Dictionary) -> void:
	var pilot = ship.pilot
	if ship.skip_left > 0.0 or ship.finishing or ship.outcome != "":
		return
	if pilot.mode == pilot.AUTO and not pilot.engaged and not pilot.done and pilot.stuck == "":
		_prompt(l["sas"], "Autopilot an: %s" % pilot.goal_name(ship), Style.SMALL, 30.0)
	var said: Array = pilot.verdict(ship)
	if not said.is_empty():
		var r := _row(28.0, W.text_width(said[0], Style.SMALL) + 24.0)
		W.text(ci, r.position + Vector2(12, 19), said[0], Style.SMALL, Style.GOOD if said[1] else Style.BAD)


## Warum die Rakete weg ist.
func _draw_cause() -> void:
	var cause: Array = view.crash_cause()
	var r := _row(62.0, maxf(W.text_width(cause[0], Style.LARGE), W.text_width(cause[1], Style.SMALL)) + 40.0, Style.BAD, 2.0)
	W.text(ci, r.position + Vector2(0, 29), cause[0], Style.LARGE, Style.BAD, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	W.text(ci, r.position + Vector2(0, 50), cause[1], Style.SMALL, Style.TEXT, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)


## Tastenhilfe der Phase, sonst nur der Hinweis, wie man sie zurückholt.
func _draw_help(ship: Ship, l: Dictionary) -> void:
	if ship.ignited and help_left <= 0.0:
		var w := W.key_width(l["help"]) + W.text_width("Hilfe", Style.SMALL) + 22.0
		var r := Rect2(flight.size.x - G - w, flight.size.y - G - 30.0, w, 30)
		row_end = r.position.x - 6.0
		W.field(ci, r)
		W.keys(ci, r.position + Vector2(8, 4), [[l["help"], "Hilfe"]], [Vector2.ZERO], 1.0, Controls.on_pad(view.player))
		return
	var entries: Array = help_of("alle" if help_all else phase).filter(func(e: Array) -> bool:
		return help_all or (e[0] != "sas" or ship.may_hold()) and (e[0] != "target" or phase != "rampe" or ship.pilot != null))
	entries = entries.map(func(e: Array) -> Array: return [l[e[0]], e[1]])
	var width: float = flight.size.x - 2.0 * G
	var layout := W.keys_layout(entries, width - 16.0)
	var alpha := 1.0 if not ship.ignited else clampf(help_left / 0.5, 0.0, 1.0)
	var h: float = layout[-1] * 28.0 + 8.0
	var r := Rect2(G, flight.size.y - G - h, width, h)
	ci.draw_rect(r, Color(Style.FIELD, Style.FIELD.a * alpha))
	W.keys(ci, r.position + Vector2(8, 7), entries, layout, alpha, Controls.on_pad(view.player))
	bottom_y = r.position.y - 6.0


## Kommt das Schiff ohne Treibstoff nicht mehr heim? Um die Sonne gibt es immer ein nächstes Ereignis, nur führt keines mehr zur Erde.
func _lost(ship: Ship) -> bool:
	if ship.delta_v() >= 1.0:
		return false
	if ship.body == Bodies.SONNE:
		return not ship.event_list.any(func(e: Array) -> bool: return e[0] == Bodies.LIST[Bodies.ERDE]["name"] + "bereich")
	return ship.escaping() and ship.next_event().is_empty()


## Was gerade zu tun ist: [Taste oder "", Text]
func _hint(ship: Ship, l: Dictionary) -> Array:
	for sc in flight.scenes:
		var own: Array = sc.hint(ship, l)
		if not own.is_empty():
			return own
	if ship.finishing:
		return ["", "Flug wird abgeschlossen ..."]
	if ship.skip_left > 0.0:
		return ["", "Vorspulen ..."]
	if ship.hands_off():
		return [l["skip"], "Flug abschließen" + (" (Vorsicht, Hitze!)" if ship.heat_forecast >= 0.95 and not ship.heat_proof else "")]
	if _lost(ship):
		return [l["abort"], "halten: beenden, die Erde ist außer Reichweite"]
	if ship.can_warp():
		var e := ship.next_event()
		if not e.is_empty():
			if e[1] > 86400.0:
				return [l["skip"], "vorspulen zu %s (%d Stunden)" % [e[0], int(e[1] / 3600.0)]]
			return [l["skip"], "vorspulen zu %s (%d:%02d)" % [e[0], int(e[1]) / 60, int(e[1]) % 60]]
	var weather: Dictionary = view.camp.find("s_weather")
	if ship.pilot == null and not view.simulation and view.camp.is_open(weather) and ship.max_alt < 2000.0 and ship.outcome == "" and not _warned(ship):
		return ["", "Vollgas, nicht lenken: ab 2 km gibt es Wetterdaten"]
	return ["", ""]


## Läuft gerade eine Brems- oder Hitzeanzeige? Dann wäre "Vollgas" ein falscher Rat.
func _warned(ship: Ship) -> bool:
	return _brake_need(ship) >= 0.0 or ship.heat > 0.7 or _heat_ahead(ship)


func _heat_ahead(ship: Ship) -> bool:
	return ship.heat_forecast >= 0.5 and not ship.challenges["sun"].near(ship) and not ship.heat_proof and ship.outcome == "" and not (ship.thrust_now > 0.0 and ship.vertical_speed() > 0.0)


## Hitzebalken und Warnung vor dem nächsten Eintritt.
func _draw_heat(ship: Ship) -> void:
	if ship.heat > 0.05 and ship.outcome == "":
		_gauge("Hitze %d %%" % int(ship.heat * 100.0), ship.heat, Style.BAD if ship.heat > 0.7 else Style.TEXT, ship.heat > 0.7)
	if not _heat_ahead(ship):
		return
	var f := ship.heat_forecast
	var warning := "Wiedereintritt: etwa %d %% Hitze" % (roundi(f * 10.0) * 10)
	if f >= 0.95:
		warning += ". Vorher bremsen" + (" oder Ballast abwerfen!" if ship.segs.size() > 1 else "!")
	var r := _row(28.0, W.text_width(warning, Style.SMALL) + 24.0)
	W.text(ci, r.position + Vector2(12, 19), warning, Style.SMALL, Style.BAD if f >= 0.95 else Style.TEXT)


## Wie viel der Resthöhe der Bremsweg bei Vollgas braucht. -1, wenn es nichts zu bremsen gibt.
func _brake_need(ship: Ship) -> float:
	if ship.vertical_speed() > -3.0 or ship.clearance() > (3000.0 if Bodies.has_air(ship.body) else 30000.0) or ship.chute_open > 0.0 or ship.delta_v() < 1.0 or ship.outcome != "":
		return -1.0
	var out := Parts.engine_output(ship.bottom(), ship.levels, ship.air())
	var a: float = out[0] / Parts.total_mass(ship.segs) - ship.local_gravity()
	if a <= 0.1:
		return -1.0
	return ship.speed() * ship.speed() / (2.0 * a) / maxf(ship.clearance(), 1.0)


func _draw_brake(ship: Ship) -> void:
	var need := _brake_need(ship)
	if need < 0.0:
		return
	if need > 0.75:
		_gauge("JETZT BREMSEN", need, Style.BAD, true)
	else:
		_gauge("Bremsweg %d %%" % int(need * 100.0), need, Style.TEXT if need > 0.5 else Style.GOOD)
