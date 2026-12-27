extends "res://scripts/scenes/scene.gd"
## Der Greifarm der Station: auf der Hälfte der helfenden Person das Bild ihrer Aufgabe, auf der fliegenden der Arm vor der Station,
## der Platz zum Stillhalten und was gerade zählt. Die Regeln stehen in challenges/arm.gd, das Andocken selbst zeichnet station.gd.

const Arm = preload("res://scripts/challenges/arm.gd")
const Station = preload("res://scripts/projects/station.gd")
const Controls = preload("res://scripts/controls.gd")
const Messages = preload("res://scripts/messages.gd")
const Craft = preload("res://scripts/craft.gd")
const Decor = preload("res://scripts/decor.gd")
const Art = preload("res://scripts/art.gd")
const W = preload("res://scripts/widgets.gd")

const HOLD := 13.0                   # so weit vor dem Platz soll die Modulkante warten, in Metern
const BELOW := 5.0                   # so viel Station ist im Bild der Rolle zu sehen, in Metern
const ABOVE := 29.0                  # und so viel Raum davor
const FOOT := 60.0                   # Platz für die Anzeige unter dem Bild


## Der Anflug mit einem großen Modul, sonst null.
static func approach(ship: Ship) -> Arm.Load:
	return ship.docking as Arm.Load if ship != null and ship.docking is Arm.Load else null


static func arm_of(ship: Ship) -> Arm:
	return ship.challenges["arm"]


func event(ship: Ship, what: String) -> bool:
	var other := "Spieler %d" % (2 - view.player)
	match what:
		"arm_ruf": view.toast("Ein großes Modul! %s ist an den Greifarm gerufen." % other, 7.0, Messages.ANTWORT)
		"arm_fest":
			view.toast("%s hält das Modul. Jetzt keinen Schub mehr!" % other, 5.0, Messages.ANTWORT)
			view.sound("buy")
			_rumble(0.4, 0.7)
		"arm_ab":
			view.toast("Das Modul ist wieder frei", 4.0, Messages.ANTWORT)
			view.sound("stage")
			_rumble(0.3, 0.3)
		"arm_leer": view.sound("click")
		"arm_stoss":
			view.toast("Der Arm hat das Modul weggestoßen: abbremsen!", 4.0, Messages.ANTWORT)
			view.sound("stage")
			_rumble(0.7, 0.9)
		_: return false
	return true


func _rumble(weak: float, strong: float) -> void:
	for p in 2:
		Controls.rumble(p, weak, strong, 0.2)


# --- Hälfte der fliegenden Person ------------------------------------------------

func draw_front(ship: Ship, cam: Array) -> void:
	var d := approach(ship)
	if d == null:
		return
	var here := Ship.target_state("station", ship.now())
	var on := func(p: Vector2) -> Vector2:
		var q := d.from_arm(p)
		return at(cam, here[0] + q.x, here[1] + q.y)
	var arm := arm_of(ship)
	var helped: bool = view.joint.helping(view.player)
	if helped and not arm.grip and ship.outcome == "":
		_frame(flight, on, HOLD, Style.TEXT)
		var label := "hier halten"
		W.plate(flight, on.call(Vector2(3.6, HOLD + 4.0)), label)
	if ship.outcome == "":
		_handle(flight, on, cam[4], d, arm)
	_arm(flight, on, cam[4], arm, Style.PLAYERS[1 - view.player], 1.0 if helped else 0.45)


func hint(ship: Ship, _l: Dictionary) -> Array:
	if approach(ship) == null or not view.joint.helping(view.player):
		return []
	return ["", "Kein Schub, nur gerade halten" if arm_of(ship).grip else "Haltet das Schiff im Rahmen still"]


## Was für das große Modul gilt. Am Arm sind es die üblichen Grenzen, dann genügt das Feld aus station.gd, sonst tritt dieses an seine Stelle.
func bottom(ship: Ship) -> void:
	var d := approach(ship)
	if d == null or arm_of(ship).grip:
		return
	var r := d.reading()
	var list := [["Versatz %.1f m" % absf(r["off"]), "allein höchstens %.1f" % d.OFF, absf(r["off"]) <= d.OFF],
		["Tempo %.1f m/s" % r["speed"], "allein höchstens %.1f" % d.SLOW, r["speed"] <= d.SLOW],
		["Schief %d°" % roundi(absf(r["tilt"])), "allein höchstens %d" % int(d.TILT), absf(r["tilt"]) <= d.TILT]]
	if view.joint.helping(view.player):
		var a := arm_of(ship).reading(d)
		list = [["Für den Arm", "in Reichweite" if a["reach"] else "zu weit weg", a["reach"]],
			["Unruhe %.1f m/s" % a["drift"], "höchstens %.1f" % (Arm.GENTLE * 0.5), a["drift"] <= Arm.GENTLE * 0.5],
			["Greifer %.1f m" % a["far"], "vom Griff entfernt", a["far"] <= Arm.CATCH]]
	hud.bottom_y += 58.0             # genau über das Feld von station.gd
	var width := minf(480.0, flight.size.x - 2.0 * Style.GAP)
	hud.ci.draw_rect(Rect2((flight.size.x - width) * 0.5, hud.bottom_y - 52.0, width, 52.0), Style.BACK)
	_checks(hud.ci, hud._row(52.0, width), list)


# --- Hälfte der helfenden Person ----------------------------------------------------

func draw_role(id: String, ship: Ship, ci: CanvasItem, area: Rect2) -> bool:
	if id != Arm.ROLE["id"]:
		return false
	var d := approach(ship)
	var arm := arm_of(ship)
	if d == null:
		return true
	var k := minf((area.size.y - FOOT) / (BELOW + ABOVE), area.size.x / 40.0)
	var zero := Vector2(area.get_center().x, area.end.y - FOOT - BELOW * k)
	var on := func(p: Vector2) -> Vector2: return zero + Vector2(p.x, -p.y) * k
	_stars(ci, area)
	_station(ci, on, k, d)
	ci.draw_arc(on.call(Arm.BASE), Arm.span() * k, -PI, 0.0, 64, Color(Style.DIM, 0.35), 1.5)
	_frame(ci, on, 0.0, Style.GOOD if arm.grip else Style.TARGET)
	if ship.outcome == "":
		_ship(ci, on, k, ship, d)
		_handle(ci, on, k, d, arm)
	_arm(ci, on, k, arm, view.color, 1.0)
	var now := arm.reading(d)
	if ship.outcome == "":
		_link(ci, on, d, arm, now)
	var tell := _tell(ship, d, arm, now)
	var width := W.text_width(tell[0], Style.MEDIUM) + 28.0
	var top := Rect2(area.get_center().x - width * 0.5, area.position.y + 8.0, width, 32.0)
	ci.draw_rect(top, Style.BACK)     # dahinter sind Schiff und Station, darauf wäre Text schlecht zu lesen
	W.field(ci, top, tell[1], 2.0)
	W.text(ci, top.position + Vector2(0, 22), tell[0], Style.MEDIUM, Style.TEXT, HORIZONTAL_ALIGNMENT_CENTER, width)
	var foot := Rect2(area.get_center().x - minf(480.0, area.size.x - 16.0) * 0.5, area.end.y - FOOT + 2.0, minf(480.0, area.size.x - 16.0), 52.0)
	ci.draw_rect(foot, Style.BACK)
	W.field(ci, foot)
	_checks(ci, foot, _limits(d, arm, now))
	return true


## Was die helfende Person gerade tun soll: [Text, Rahmenfarbe].
func _tell(ship: Ship, d: Arm.Load, arm: Arm, now: Dictionary) -> Array:
	var quiet := Color(1, 1, 1, 0.2)
	if ship.outcome != "":
		return ["Das Modul ist verloren", Style.BAD]
	if arm.grip:
		return ["Langsamer, sonst rutscht es ab", Style.BAD] if now["far"] > Arm.SLIP * 0.6 else ["Zieh es langsam in den Rahmen", Style.GOOD]
	if arm.shut > 0.0:
		return ["Daneben! Der Greifer geht wieder auf", quiet]
	if now["ready"]:
		return ["Jetzt zugreifen!", Style.GOOD]
	if not now["reach"]:
		return ["Das Modul ist noch %d m entfernt" % int(d.reading()["far"]), quiet]
	if now["drift"] > Arm.GENTLE:
		return ["Das Schiff ist noch zu schnell", quiet]
	return ["Langsamer an den Griff" if now["far"] < 3.0 and now["rush"] > Arm.GENTLE else "Bring den Greifer an den Griff", quiet]


func _limits(d: Arm.Load, arm: Arm, now: Dictionary) -> Array:
	if arm.grip:
		var r := d.reading()
		return [["Platz %.1f m" % r["far"], "höchstens %.1f" % d.REACH, r["far"] <= d.REACH], ["Tempo %.1f m/s" % r["speed"], "höchstens %.1f" % d.SPEED, r["speed"] <= d.SPEED],
			["Schief %d°" % roundi(absf(r["tilt"])), "Spieler %d hält" % (2 - view.player), absf(r["tilt"]) <= d.ANGLE]]
	return [["Griff %.1f m" % now["far"], "höchstens %.1f" % Arm.CATCH, now["far"] <= Arm.CATCH], ["Tempo %.1f m/s" % now["rush"], "höchstens %.1f" % Arm.GENTLE, now["rush"] <= Arm.GENTLE],
		["Greifer", "ist offen" if arm.shut <= 0.0 else "geht auf: %.1f s" % arm.shut, arm.shut <= 0.0]]


# --- Bausteine für beide Hälften. on rechnet aus dem Bild des Arms auf den Schirm, k = Pixel je Meter --------------

## Drei Bedingungen, jede mit Haken, sobald sie stimmt.
func _checks(ci: CanvasItem, box: Rect2, list: Array) -> void:
	for i in 3:
		var x := box.position.x + 10.0 + i * (box.size.x - 10.0) / 3.0
		W.mark(ci, Vector2(x + 6.0, box.position.y + 18.0), "fertig" if list[i][2] else "offen")
		W.text(ci, Vector2(x + 18.0, box.position.y + 23.0), list[i][0], Style.SMALL, Style.GOOD if list[i][2] else Style.TEXT)
		W.text(ci, Vector2(x + 18.0, box.position.y + 42.0), list[i][1], Style.SMALL, Style.DIM)


## Umriss des Modulfelds, low Meter vor der Station.
func _frame(ci: CanvasItem, on: Callable, low: float, col: Color) -> void:
	var half := Station.CELL * 0.5
	var c := [Vector2(-half, low), Vector2(half, low), Vector2(half, low + Station.CELL), Vector2(-half, low + Station.CELL)]
	for i in 4:
		ci.draw_dashed_line(on.call(c[i]), on.call(c[(i + 1) % 4]), Color(col, 0.9), 2.0, 6.0)


## Der Griff mitten auf dem Modul. Grün heißt: jetzt zugreifen, oder er hält.
func _handle(ci: CanvasItem, on: Callable, k: float, d: Arm.Load, arm: Arm) -> void:
	var c: Vector2 = on.call(d.handle())
	var good: bool = arm.grip or arm.reading(d)["ready"]
	var r := maxf(0.55 * k, 5.0)
	ci.draw_circle(c, r + 3.0, Style.BACK)
	ci.draw_arc(c, r, 0, TAU, 24, Style.GOOD if good else Style.TARGET, 3.0)
	ci.draw_circle(c, 2.0, Style.TEXT)


## Konsole, zwei Glieder und der Greifer mit zwei Backen.
func _arm(ci: CanvasItem, on: Callable, k: float, arm: Arm, tone: Color, alpha: float) -> void:
	var base: Vector2 = on.call(Arm.BASE)
	var knee: Vector2 = on.call(arm.knee())
	var tip: Vector2 = on.call(arm.tip())
	var wide := maxf(0.55 * k, 3.0)
	var dark := Color(Style.BACK, alpha)
	var metal := Color(Style.METAL, alpha)
	ci.draw_line(base, on.call(Vector2(-2.6, -1.4)), Color(Style.SCRAP_DARK, alpha), wide * 1.4)
	for part in [[base, knee, wide * 1.25], [knee, tip, wide]]:
		ci.draw_line(part[0], part[1], dark, part[2] + 4.0)
		ci.draw_line(part[0], part[1], metal, part[2])
	for p in [base, knee]:
		ci.draw_circle(p, wide * 1.15 + 2.0, dark)
		ci.draw_circle(p, wide * 1.15, Color(tone, alpha))
	var way := (tip - knee).normalized()
	var spread := 0.35 if arm.grip or arm.shut > Arm.OPEN * 0.5 else 0.95
	for side in [-1.0, 1.0]:
		var bend: Vector2 = tip + way.rotated(side * spread) * 0.9 * k
		var jaw := PackedVector2Array([tip - way * 0.5 * k, bend - way * 0.5 * k, bend + way * 0.25 * k - way.orthogonal() * side * 0.15 * k])
		ci.draw_polyline(jaw, dark, 6.0)
		ci.draw_polyline(jaw, Color(Style.GOOD if arm.grip else Style.TEXT, alpha), 3.0)


## Linie zwischen Greifer und Griff: der Abstand, oder wie stark das Modul am Arm zerrt.
func _link(ci: CanvasItem, on: Callable, d: Arm.Load, arm: Arm, now: Dictionary) -> void:
	var from: Vector2 = on.call(arm.tip())
	var to: Vector2 = on.call(d.handle())
	if arm.grip:
		ci.draw_line(from, to, Style.GOOD.lerp(Style.BAD, clampf(now["far"] / Arm.SLIP, 0.0, 1.0)), 4.0)
	elif now["far"] < 9.0:
		ci.draw_dashed_line(from, to, Color(Style.TEXT, 0.7), 1.5, 5.0)


func _station(ci: CanvasItem, on: Callable, k: float, d: Arm.Load) -> void:
	var st: Station = view.camp.team.station
	var dark: Array = st.measure(st.built())["dark"]
	var turn := angle_difference(Vector2(d.normal.x, -d.normal.y).angle(), -PI / 2.0)
	var core: Vector2 = on.call(d.to_arm(Vector2.ZERO))
	Craft.station(ci, st.built(), core, k, turn, dark)
	Decor.station(ci, st.built(), core, k, turn, dark)


## Das Schiff der anderen Person mit dem Modul auf der Nase, wie in station.gd.
func _ship(ci: CanvasItem, on: Callable, k: float, ship: Ship, d: Arm.Load) -> void:
	var mid := Vector2(d.x, d.y)
	var nose := Vector2.from_angle(d.ang)
	var pilot: int = 1 - view.player
	var body: Vector2 = on.call(d.to_arm(mid - nose * Station.CELL * 0.5))
	var ahead: Vector2 = on.call(d.to_arm(mid + nose))
	var rot := angle_difference(-PI / 2.0, (ahead - on.call(d.to_arm(mid))).angle())
	var segs := Art.without_module(ship.segs)
	Art.outline(ci, body, rot, k, segs, 0.0, Style.DIM)
	Art.rocket(ci, body, rot, k, segs, 0.0, 0.0, Style.PLAYERS[pilot])
	var m: Dictionary = view.camp.team.station.find(d.uid)
	if not m.is_empty():
		var tilt := rot + angle_difference(Vector2(d.normal.x, -d.normal.y).angle(), PI / 2.0)
		var spot: Vector2 = on.call(d.handle())
		ci.draw_set_transform(spot, tilt, Vector2.ONE * k)
		Craft.module(ci, m["type"], Craft.PAINT[m["color"]])
		ci.draw_set_transform(Vector2.ZERO)
		Decor.draw(ci, Decor.field(spot, k), m, tilt)
	W.player_sign(ci, on.call(d.to_arm(mid - nose * (d.length * 0.5 + 1.5))), 8.0, pilot)


## Feste Sterne, damit das Bild nicht leer ist, solange das Schiff noch weit weg ist.
func _stars(ci: CanvasItem, area: Rect2) -> void:
	for i in 40:
		var h := absi(hash(i * 71 + 3))
		ci.draw_circle(area.position + Vector2(float(h % 1000) / 1000.0 * area.size.x, float((h >> 10) % 1000) / 1000.0 * area.size.y), 0.8 + (h >> 20) % 2 * 0.5, Color(1, 1, 1, 0.35))
