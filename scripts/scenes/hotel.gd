extends "res://scripts/scenes/scene.gd"
## Das Luxushotel im Flug: der drehende Ring aus den Modulen der Spieler, der Anflug auf ein Dock und das Bild für die Person, die den Ring steuert.
## Die Regeln stehen in challenges/ring.gd. Während des Anflugs zeigt das Bild genau deren Lage und Wände, sonst träfe man etwas Unsichtbares.
##
## Alles dreht sich nur mit der Weltzeit des Fluges, auch die Gäste. So läuft es bei jeder Bildrate gleichmäßig.

const Ring = preload("res://scripts/challenges/ring.gd")
const Hotel = preload("res://scripts/projects/hotel.gd")
const Views = preload("res://scripts/views/index.gd")
const Station = preload("res://scripts/scenes/station.gd")
const Controls = preload("res://scripts/controls.gd")
const Messages = preload("res://scripts/messages.gd")
const Craft = preload("res://scripts/craft.gd")
const Decor = preload("res://scripts/decor.gd")
const Art = preload("res://scripts/art.gd")
const Parts = preload("res://scripts/parts.gd")
const W = preload("res://scripts/widgets.gd")

const CELL: float = Hotel.CELL
const HELP := {
	"ring": [["thr", "vor, zurück"], ["turn", "drehen"], ["hold", "halten und drehen: seitlich schieben"], ["sas", "mitdrehen"], ["zoom", "Zoom"]],
	"angelegt": [["thr", "zurück: ablegen"], ["zoom", "Zoom"]],
}
const REACH := 37.0                 # halbe Größe des vollen Rings samt Rand, in Metern
const SIGHT := Vector2(260.0, 160.0)  # von hier an rückt das Hotel ohne Anflug mit ins Bild, und bis hier ist es ganz drin, in Metern
const FAR := 88.0                   # so weit draußen sieht die helfende Person das Schiff noch, in Metern
const LANE := 30.0                  # so lang ist die Einflugschneise, in Metern
const AHEAD := 10                   # so viele Sekunden zeigt der Bogen vor dem Dock voraus
const MAST := 22.0                  # so weit schwenkt die Mastspitze beim Taumeln, in Metern mal Schieflage
const DETAIL := Vector2(2.5, 4.5)   # Pixel je Meter: darunter keine Gäste und Lichter, darüber alle
const CLOTHES := [Style.GOLD, Style.BAD, Style.WISSEN, Style.DUEL, Style.GOOD, Style.FLAME]

var look: Views.View = Views.of("hotel")
var facts := {}                     # aus measure(), jede halbe Sekunde neu
var facts_age := 0


static func ring_of(ship) -> Ring:
	return ship.challenges.get("ring") as Ring


## Der laufende Anflug oder null.
static func dock_of(ship) -> Ring.Flight:
	var r := ring_of(ship)
	return r.flight if r != null else null


static func number(v: float) -> String:
	return ("%.1f" % v).replace(".", ",")


func size(target: String) -> float:
	return REACH if target == "hotel" else 0.0


func owns(ship: Ship) -> bool:
	return dock_of(ship) != null


# --- Der Ring ------------------------------------------------------------------

func draw_target(target: String, pos: Vector2, k: float) -> bool:
	if target != "hotel":
		return false
	draw_ring(flight, view.ship, pos, k, view.ship.up_angle())
	return true


## Ort im Ring, in Metern um die Mitte mit y nach oben, auf dem Schirm. up ist die Richtung, die dort oben liegt.
static func put(p: Vector2, pos: Vector2, k: float, up: float) -> Vector2:
	return pos + Vector2(p.x, -p.y).rotated(up - PI / 2.0) * k


## Diese Richtung als Winkel auf dem Schirm.
static func shown(a: float, up: float) -> float:
	return up - a - PI / 2.0


func _facts(home: Hotel) -> Dictionary:
	var now := Engine.get_process_frames()
	if facts.is_empty() or now - facts_age > 30:
		facts_age = now
		facts = home.measure(home.built())
	return facts


func draw_ring(ci: CanvasItem, ship, pos: Vector2, k: float, up: float) -> void:
	var r := ring_of(ship)
	if r == null or r.hotel == null:
		return
	var home: Hotel = r.hotel
	var lie := r.turn(ship)
	var list: Array = home.built()
	# Im Übungsflug steht das Modul nur für diesen Flug am Ring
	var own: Dictionary = home.find(ship.flags.get("ring_module", ""))
	if not own.is_empty() and own["state"] != "gebaut":
		list.append(own)
	var now: float = ship.now()
	var show := smoothstep(DETAIL.x, DETAIL.y, k)
	var guests: int = _facts(home)["gaeste"]
	var float_free: float = 1.0 if r.known and r.rate < Ring.FREE else 0.0
	_hub(ci, r, home, pos, k, shown(lie, up), now, show, guests)
	# Gänge zwischen Nachbarn, dann alles, was nach außen verbunden ist
	var halls: Array = []
	for m in list:
		var a: float = home.column_angle(m["x"]) + lie
		for e in home.shared_edges(list, m):
			if e[0] == Vector2i.RIGHT:
				halls.append([home.row_radius(m["y"]), a])
			else:
				var mid := Vector2.from_angle(a) * (home.row_radius(m["y"]) + CELL * 0.5)
				ci.draw_set_transform(put(mid, pos, k, up), shown(a, up), Vector2.ONE * k)
				ci.draw_rect(Rect2(-0.7, -1.1, 1.4, 2.2), Craft.DARK)
	ci.draw_set_transform(Vector2.ZERO)
	for h in halls:
		_hall(ci, pos, k, h[0], shown(h[1], up), show)
	if show > 0.0 and not halls.is_empty():
		for i in mini(guests, halls.size() * 3):
			_walker(ci, pos, k, halls[i % halls.size()], up, i, now, float_free, show)
	for m in list:
		var a: float = home.column_angle(m["x"]) + lie
		var at := put(Vector2.from_angle(a) * home.row_radius(m["y"]), pos, k, up)
		var rot := shown(a, up) - PI / 2.0
		ci.draw_set_transform(at, rot, Vector2.ONE * k)
		look.module(ci, m["type"], Craft.PAINT[m["color"]], true)
		ci.draw_set_transform(Vector2.ZERO)
		Decor.draw(ci, Decor.field(at, k), m, rot)


## Die Nabe: ein Rad mit Glasdach, darin schweben Gäste. Die Mastspitze zeigt nach vorn aus dem Bild: Taumelt der Ring, wandert sie hin und her.
func _hub(ci: CanvasItem, r: Ring, home: Hotel, pos: Vector2, k: float, turn: float, now: float, show: float, guests: int) -> void:
	# Die Strebe zum Empfang
	var inner: float = home.row_radius(Hotel.LOBBY.y) - CELL * 0.5
	var down := turn - home.column_angle(Hotel.LOBBY.x)
	ci.draw_set_transform(pos, down, Vector2.ONE * k)
	ci.draw_rect(Rect2(Hotel.HUB - 0.5, -Ring.Flight.TUBE, inner - Hotel.HUB + 1.0, 2.0 * Ring.Flight.TUBE), Craft.SHADE)
	ci.draw_rect(Rect2(Hotel.HUB - 0.5, -0.35, inner - Hotel.HUB + 1.0, 0.7), Craft.LAMP)
	ci.draw_set_transform(pos, turn, Vector2.ONE * k)
	ci.draw_circle(Vector2.ZERO, Hotel.HUB, Craft.SHADE.darkened(0.25))
	ci.draw_circle(Vector2.ZERO, Hotel.HUB - 0.5, Craft.HULL)
	ci.draw_circle(Vector2.ZERO, Hotel.HUB - 2.6, Craft.DARK)
	ci.draw_circle(Vector2.ZERO, Hotel.HUB - 3.0, Style.SEA_DEEP)
	for i in 12:
		var d := Vector2.from_angle((i + 0.5) * TAU / 12.0) * (Hotel.HUB - 1.55)
		ci.draw_circle(d, 0.55, Craft.DARK)
		ci.draw_circle(d, 0.42, Craft.LAMP)
	if show > 0.0:
		for i in mini(ceili(guests / 3.0), 4):
			var a := i * 2.4 + now * 0.05 * (1.0 if i % 2 == 0 else -1.0)
			_person(ci, Vector2.from_angle(a) * (4.2 + sin(now * 0.3 + i)), now * 0.2 + i * 2.0, i + 3, show, true)
	for i in 6:
		var d := Vector2.from_angle(i * TAU / 6.0)
		ci.draw_line(d * 1.5, d * (Hotel.HUB - 2.8), Color(Craft.HULL, 0.75), 0.4)
	# Der Mast
	var degrees: float = _shake(r) if r.known else _facts(home)["taumeln"]
	var tilt := deg_to_rad(degrees) * sin(TAU * fmod(now, Hotel.TILT_TIME) / Hotel.TILT_TIME)
	var tip := Vector2.RIGHT * MAST * sin(tilt)
	var warn := degrees > Hotel.STEADY
	ci.draw_circle(Vector2.ZERO, 1.7, Craft.DARK)
	ci.draw_line(Vector2.ZERO, tip, Craft.SHADE, 0.9)
	ci.draw_circle(tip, 1.25, Style.BAD if warn else Style.GOOD)
	ci.draw_circle(tip, 0.7, Craft.HULL)
	ci.draw_set_transform(Vector2.ZERO)


## Taumeln in Grad während eines Anflugs. Wie in den Regeln: Je langsamer der Ring dreht, desto weniger.
static func _shake(r: Ring) -> float:
	return r.wobble * r.rate / Hotel.RING_SPIN


## Ein gläserner Gang von einer Spalte zur nächsten. a ist der Winkel der ersten auf dem Schirm, die nächste liegt gegen den Uhrzeigersinn.
func _hall(ci: CanvasItem, pos: Vector2, k: float, radius: float, a: float, show: float) -> void:
	var to := a - TAU / Hotel.AROUND
	var wide: float = 2.0 * Ring.Flight.TUBE
	ci.draw_arc(pos, radius * k, a, to, 24, Craft.SHADE, maxf(wide * k, 2.0))
	ci.draw_arc(pos, radius * k, a, to, 24, Style.SEA_DEEP, maxf((wide - 0.5) * k, 1.0))
	ci.draw_arc(pos, (radius - 0.55) * k, a, to, 24, Color(Craft.LAMP, 0.85), maxf(0.28 * k, 1.0))
	if show <= 0.0:
		return
	for i in range(1, 8):
		var d := Vector2.from_angle(lerpf(a, to, i / 8.0))
		ci.draw_line(pos + d * (radius - 0.95) * k, pos + d * (radius + 0.95) * k, Color(Craft.SHADE, show), 0.2 * k)


## Ein Gast im Gang, mit den Füßen nach außen. Dreht der Ring zu langsam, hebt es alle vom Boden.
func _walker(ci: CanvasItem, pos: Vector2, k: float, hall: Array, up: float, i: int, now: float, loose: float, show: float) -> void:
	var span: float = TAU / Hotel.AROUND - CELL / hall[0]
	var way: float = pingpong(now * (0.4 + 0.07 * (i % 4)) / hall[0] + i * 0.37, span) + CELL * 0.5 / hall[0]
	var a: float = shown(hall[1] + way, up)
	var hover := loose * (0.35 + 0.15 * sin(now + i))
	ci.draw_set_transform(pos + Vector2.from_angle(a) * (hall[0] + 0.1 - hover) * k, a - PI / 2.0, Vector2.ONE * k)
	_person(ci, Vector2.ZERO, loose * (now * 0.5 + i), i, show, loose > 0.0)
	ci.draw_set_transform(Vector2.ZERO)


## Eine Person, 1,5 m groß, um den Bauch gedreht. Schwebend streckt sie Arme und Beine aus.
static func _person(ci: CanvasItem, at: Vector2, rot: float, i: int, show: float, loose: bool) -> void:
	var y := Vector2.DOWN.rotated(rot)
	var x := Vector2.RIGHT.rotated(rot)
	var cloth := Color(CLOTHES[i % CLOTHES.size()], show)
	ci.draw_line(at - y * 0.2, at + y * 0.25, cloth, 0.5)
	for side in [-1.0, 1.0]:
		ci.draw_line(at + y * 0.2 + x * side * 0.12, at + y * 0.72 + x * side * (0.4 if loose else 0.16), cloth, 0.18)
		if loose:
			ci.draw_line(at - y * 0.1, at - y * 0.4 + x * side * 0.6, cloth, 0.16)
	ci.draw_circle(at - y * 0.48, 0.26, Color(Style.MARS_GLOW, show))


# --- Anflug: Bild ----------------------------------------------------------------

func center(ship: Ship) -> Array:
	var d := dock_of(ship)
	var st := Ship.target_state("hotel", ship.now())
	var mid := (Vector2(d.x, d.y) + d.port_now()) * 0.5
	return [st[0] + mid.x, st[1] + mid.y]


## Schiff und Dock bleiben zusammen im Bild und unter den Meldungen, je näher, desto größer. Angelegt gehört ein Stück vom Ring dazu.
func aim(ship: Ship) -> Array:
	var d := dock_of(ship)
	if d == null:
		return _aim_near(ship)
	var gap := (Vector2(d.x, d.y) - d.port_now()).rotated(PI / 2.0 - ship.up_angle()).abs() * 0.5 + Vector2.ONE * (d.length * 0.5 + 4.0)
	var low := maxf(hud.bottom_y - 8.0, flight.FREE_TOP + 160.0)
	var high := clampf(hud.toast_y + 8.0, flight.FREE_TOP, low - 160.0)
	flight.framed = true
	return [minf(11.0 if d.berthed else 20.0, minf((flight.size.x * 0.5 - 14.0) / gap.x, (low - high) * 0.5 / gap.y)) * flight.landing_zoom, (high + low) * 0.5]


## Nach dem Ablegen und beim Vorbeiflug: Der Ring ist so groß, dass er früher ins Bild muss als andere Ziele, sonst ragt er am Rand heraus.
func _aim_near(ship: Ship) -> Array:
	if ship.target != "hotel" or not ship.targets.has("hotel"):
		return []
	var gap: Vector2 = flight._dock_gap(ship)
	if gap.length() >= SIGHT.x:
		return []
	if not flight.framed:
		flight.framed = true
		flight.landing_zoom = 1.0
	var long := Parts.total_height(ship.segs)
	var free: float = flight.close_scale(long)
	var y: float = flight.size.y * 0.5 + 30.0
	var above := y - clampf(hud.toast_y + 8.0, flight.FREE_TOP, y - 120.0)
	var tall := minf((hud.bottom_y - y - 8.0) / maxf(gap.y + REACH, long * 0.5), above / maxf(REACH - gap.y, long * 0.5))
	var whole := minf(free, minf((flight.size.x * 0.5 - 16.0) / (absf(gap.x) + REACH), tall))
	return [exp(lerpf(log(free), log(whole), smoothstep(SIGHT.x, SIGHT.y, gap.length()))) * flight.landing_zoom, y]


func draw_ship(ship: Ship, cam: Array) -> void:
	var d := dock_of(ship)
	var here := Ship.target_state("hotel", ship.now())
	var on := func(p: Vector2) -> Vector2: return at(cam, here[0] + p.x, here[1] + p.y)
	var k: float = cam[4]
	var r := d.reading()
	var tone := _tone(r)
	if ship.outcome == "crash":
		return
	if not d.berthed:
		_draw_path(d, on, tone)
		_draw_lane(d, on, k, tone, ship.now())
		if (ship.computer_level() >= 3 or view.pilot == "bo") and ship.outcome == "":
			_draw_guide(d, on)
	_draw_body(ship, on, k)
	if d.berthed:
		return
	flight.draw_circle(on.call(d.tip()), 4.0, Style.BACK)
	flight.draw_circle(on.call(d.tip()), 2.8, tone)
	if r["speed"] > 0.05:
		var mid := Vector2(d.x, d.y)
		var way := d._speed_at(mid)
		flight._arrow(on.call(mid), (on.call(mid + way) - on.call(mid)).angle(), 46.0 + minf(way.length() * 14.0, 60.0), Style.GOOD if r["speed"] <= Ring.Flight.SPEED else Style.BAD, number(way.length()) + " m/s")


## Grün, sobald das Schiff richtig vor dem Dock steht. Beide Hälften zeigen dasselbe.
static func _tone(r: Dictionary) -> Color:
	return Style.GOOD if absf(r["off"]) < 0.8 and absf(r["tilt"]) < Ring.Flight.ANGLE else Style.TARGET


## Der Weg, den das Dock in den nächsten Sekunden nimmt. Ein Strich je zwei Sekunden, am Ende ein Pfeil.
func _draw_path(d: Ring.Flight, on: Callable, tone: Color) -> void:
	if absf(d.spin) < 0.001:
		return
	var from: Vector2 = on.call(d.port_now())
	var ticks: bool = from.distance_to(on.call(d.port_in(2.0))) > 10.0     # von fern stünden die Striche dicht an dicht
	for i in range(1, AHEAD * 2 + 1):
		var p := d.port_in(i * 0.5)
		var to: Vector2 = on.call(p)
		if i % 2 == 1:
			flight.draw_line(from, to, Color(tone, 0.9), 2.5)
		if ticks and i % 4 == 0 and i < AHEAD * 2:
			var side: Vector2 = (on.call(p * 1.02) - to).normalized() * 5.0
			flight.draw_line(to - side, to + side, tone, 2.0)
		if i == AHEAD * 2:
			var dir := (to - from).normalized()
			flight.draw_colored_polygon(PackedVector2Array([to + dir * 11.0, to + dir.orthogonal() * 6.0, to - dir.orthogonal() * 6.0]), tone)
		from = to


## Das Dock leuchtet, davor die Einflugschneise mit Lichtern, die zum Dock laufen. Für ein Modul steht sein Platz als Rahmen da.
func _draw_lane(d: Ring.Flight, on: Callable, k: float, tone: Color, now: float) -> void:
	var out := d.normal.rotated(d.turn)
	var side := out.orthogonal()
	var port := d.port_now()
	var start := CELL if d.cargo else 0.0
	var half := CELL * 0.5
	if d.cargo:
		var frame := [port + side * half, port + side * half + out * CELL, port - side * half + out * CELL, port - side * half]
		for i in 4:
			flight.draw_dashed_line(on.call(frame[i]), on.call(frame[(i + 1) % 4]), tone, 2.0, 6.0)
	else:
		flight.draw_line(on.call(port - side * 2.4), on.call(port + side * 2.4), Style.BACK, 7.0)
		flight.draw_line(on.call(port - side * 2.4), on.call(port + side * 2.4), tone, 4.0)
	for s in [-1.0, 1.0]:
		flight.draw_dashed_line(on.call(port + out * start + side * s * 1.6), on.call(port + out * (start + LANE) + side * s * 1.6), Color(tone, 0.45), 1.5, 8.0)
		for i in 6:
			var bright := maxf(0.25, 1.0 - fposmod(now * 1.2 + i / 6.0, 1.0))
			flight.draw_circle(on.call(port + out * (start + 1.0 + i * (LANE - 1.0) / 5.0) + side * s * 1.6), clampf(0.3 * k, 1.8, 3.6), Color(tone, bright))


## Goldene Linie in die Schneise. Die Punkte zeigen, wohin das Schiff vom Dock aus gesehen treibt: Führen sie hinein, passt es.
func _draw_guide(d: Ring.Flight, on: Callable) -> void:
	var points: Array = Station.best_line(d)
	for i in points.size() - 1:
		flight.draw_dashed_line(on.call(points[i]), on.call(points[i + 1]), Style.GOLD, 2.0, 5.0)
	for i in range(1, 9):
		var secs := i * 1.5
		flight.draw_circle(on.call((Vector2(d.x, d.y) + Vector2(d.vx, d.vy) * secs).rotated(-d.spin * secs)), 2.2, Color(Style.TEXT, 0.8 - 0.07 * i))


func _draw_body(ship: Ship, on: Callable, k: float) -> void:
	var d := dock_of(ship)
	var mid := Vector2(d.x, d.y)
	var nose := Vector2.from_angle(d.ang)
	var rot := -angle_difference(ship.up_angle(), d.ang)
	var segs := Art.without_module(ship.segs) if d.cargo else ship.segs
	var body: Vector2 = on.call(mid - nose * CELL * 0.5 if d.cargo else mid)
	Art.outline(flight, body, rot, k, segs, 0.0, Style.DIM)
	Art.rocket(flight, body, rot, k, segs, 0.0, 0.0, view.color)
	_draw_jets(ship, d, on)
	var m: Dictionary = ring_of(ship).hotel.find(d.uid) if d.cargo else {}
	if not m.is_empty():
		# Außen am Ring ist unten im Bild des Moduls, und auf der Nase zeigt es zum Schiff
		var c: Vector2 = on.call(mid + nose * (d.length - CELL) * 0.5)
		flight.draw_set_transform(c, rot, Vector2.ONE * k)
		look.module(flight, m["type"], Craft.PAINT[m["color"]], true)
		flight.draw_set_transform(Vector2.ZERO)
		Decor.draw(flight, Decor.field(c, k), m, rot)
	W.player_sign(flight, on.call(mid - nose * (d.length * 0.5 + 2.0)), 7.0, view.player)


## Kleine Gasstöße auf der Gegenseite der Schubrichtung.
func _draw_jets(ship: Ship, d: Ring.Flight, on: Callable) -> void:
	if ship.outcome != "" or d.berthed:
		return
	var nose := Vector2.from_angle(d.ang)
	var right := nose.orthogonal()
	var mid := Vector2(d.x, d.y)
	var front := mid + nose * (d.length * 0.5 - (CELL if d.cargo else 1.5))
	var back := mid - nose * d.length * 0.5
	var jets: Array = []
	var push := ship.throttle_input
	var q := signf(ship.turn_input)
	if absf(push) > 0.1:
		for s in [-1.0, 1.0]:
			jets.append([(back if push > 0.0 else front) + right * s * 1.1, -nose * signf(push)])
	if absf(ship.turn_input) > 0.1:
		jets.append([front - right * q * 1.1, -right * q])
		jets.append([back - right * q * 1.1, -right * q] if ship.strafe else [back + right * q * 1.1, right * q])
	for j in jets:
		var from: Vector2 = on.call(j[0])
		var to: Vector2 = on.call(j[0] + j[1] * 2.6)
		var wide := (to - from).orthogonal() * 0.28
		flight.draw_colored_polygon(PackedVector2Array([from, to + wide, to - wide]), Color(1, 1, 1, 0.55))


# --- Das Bild für die Person, die den Ring steuert --------------------------------------------

func draw_role(id: String, ship: Ship, ci: CanvasItem, area: Rect2) -> bool:
	if id != "ring" or ring_of(ship) == null:
		return false
	var r := ring_of(ship)
	var d := r.flight
	var room := Rect2(area.position, area.size - Vector2(0, 62))
	var up := r.view_up
	# Ring und Schiff füllen das Bild gemeinsam
	var frame := Rect2(-REACH, -REACH, 2.0 * REACH, 2.0 * REACH)
	if d != null:
		var ship_at := put(Vector2(d.x, d.y).limit_length(FAR), Vector2.ZERO, 1.0, up)
		frame = frame.merge(Rect2(ship_at, Vector2.ZERO).grow(d.length * 0.5 + 8.0))     # samt Zeichen der Person
	var k := minf(room.size.x / frame.size.x, room.size.y / frame.size.y)
	var c := room.get_center() - frame.get_center() * k
	draw_ring(ci, ship, c, k, up)
	if d != null:
		var on := func(p: Vector2) -> Vector2: return put(p, c, k, up)
		var out := d.normal.rotated(d.turn)
		var port := d.port_now()
		var side := out.orthogonal() * 2.4
		var tone := _tone(d.reading())
		ci.draw_line(on.call(port - side), on.call(port + side), tone, 4.0)
		ci.draw_dashed_line(on.call(port), on.call(port + out * LANE), Color(tone, 0.6), 1.5, 6.0)
		if ship.outcome != "crash":
			var segs := Art.without_module(ship.segs) if d.cargo else ship.segs
			var nose := Vector2.from_angle(d.ang)
			var mid := Vector2(d.x, d.y)
			var rot := -angle_difference(up, d.ang)
			var body: Vector2 = on.call(mid - nose * CELL * 0.5 if d.cargo else mid)
			var pilot := 1 - int(view.player)
			Art.outline(ci, body, rot, k, segs, 0.0, Style.TEXT)
			Art.rocket(ci, body, rot, k, segs, 0.0, 0.0, Style.PLAYERS[pilot])
			var m: Dictionary = r.hotel.find(d.uid) if d.cargo else {}
			if not m.is_empty():
				ci.draw_set_transform(on.call(mid + nose * (d.length - CELL) * 0.5), rot, Vector2.ONE * k)
				look.module(ci, m["type"], Craft.PAINT[m["color"]], true)
				ci.draw_set_transform(Vector2.ZERO)
			W.player_sign(ci, on.call(mid - nose * (d.length * 0.5 + 3.0)), 7.0, pilot)
	_draw_speed(ci, Rect2(area.position.x + 16.0, area.end.y - 58.0, area.size.x - 32.0, 52.0), r, ship)
	return true


## Drehzahl als Zahl und Balken: links vom Strich schweben die Gäste.
func _draw_speed(ci: CanvasItem, box: Rect2, r: Ring, ship: Ship) -> void:
	var low := r.rate < Ring.FREE
	var weak := r.full < Ring.FREE       # diese Woche ist schon alles verdorben, weiter bremsen kostet nichts mehr
	var tone := Style.GOOD if not low else (Style.TARGET if weak else Style.BAD)
	W.field(ci, box, tone if low else Color(1, 1, 1, 0.08), 2.0 if low else 1.0)
	W.text(ci, box.position + Vector2(12, 34), number(r.rate) + "°/s", Style.LARGE, tone)
	var text := "Die Gäste sitzen fest auf ihren Stühlen"
	if low:
		text = "Der Ring ist schon gebremst, mehr kostet nichts" if weak else ("Die Gäste schweben, das kostet Sterne!" if ship.flags.has("ring_slow") else "Schneller, gleich schweben die Gäste!")
	W.slim(ci, box.position + Vector2(116, 20), text, Style.SMALL, tone if low else Style.TEXT, box.size.x - 128.0)
	var bar := Rect2(box.position + Vector2(116, 28), Vector2(box.size.x - 128.0, 14))
	var mark: float = bar.size.x * Ring.FREE / Hotel.RING_SPIN
	ci.draw_rect(bar, Color(Style.GOOD, 0.22))
	ci.draw_rect(Rect2(bar.position, Vector2(mark, bar.size.y)), Color(Style.TARGET if weak else Style.BAD, 0.3))
	ci.draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(r.rate / Hotel.RING_SPIN, 0.0, 1.0), bar.size.y)), tone)
	ci.draw_line(bar.position + Vector2(mark, -3), bar.position + Vector2(mark, bar.size.y + 3), Style.TEXT, 2.0)


# --- Tasten und Meldungen --------------------------------------------------------------

func phase(ship: Ship) -> String:
	var d := dock_of(ship)
	return "" if d == null else ("angelegt" if d.berthed else "ring")


func help() -> Dictionary:
	return HELP


func hint(ship: Ship, l: Dictionary) -> Array:
	var d := dock_of(ship)
	if d == null or ship.outcome != "":
		return []
	if d.berthed:
		return [l["thr"].get_slice("/", l["thr"].get_slice_count("/") - 1), "zurück: ablegen"] if ring_of(ship).can_leave() else ["", "Eure Gäste steigen aus"]
	return ["", "Setzt das Modul in den Rahmen, er läuft im Kreis" if d.cargo else "Fliegt mit dem Dock mit, es läuft im Kreis"]


func input(ship: Ship) -> bool:
	var d := dock_of(ship)
	if d == null:
		return false
	if view.pressed("sas") and not d.berthed:
		if ship.computer_level() >= 2:
			d.follow = not d.follow
			view.toast("Mitdrehen an: Die Nase folgt dem Ring" if d.follow else "Mitdrehen aus", 3.0, Messages.ANTWORT)
			view.sound("click")
		else:
			view.toast("Mitdrehen kann erst der Flugcomputer Stufe 2", 5.0, Messages.ANTWORT)
	return true


func event(ship: Ship, what: String) -> bool:
	match what:
		"ring_docking":
			flight.show_map = false
			view.toast("Das Modul sitzt jetzt auf der Nase. Bringt es an seinen Platz!" if dock_of(ship).cargo else "Der Ring dreht sich. Legt mit der Nase am leuchtenden Dock an!", 7.0, Messages.ANTWORT)
			view.sound("stage")
		"ring_bump":
			view.sound("click")
			Controls.rumble(view.player, 0.5, 0.7, 0.2)
		"ring_again": view.toast("Zu weit abgetrieben. Neuer Anflug.", 5.0, Messages.ANTWORT)
		"ring_slow":
			view.toast("Der Ring ist zu langsam: Die Gäste schweben, das kostet Sterne", 6.0)
			view.sound("click")
		"ring_no_way": view.toast("Für dieses Modul ist gerade kein Weg zum Ring frei", 7.0)
		"ring_full": view.toast("Am Hotel ist kein Dock frei: Weiter außen steht etwas davor", 7.0)
		"ring_module":
			view.toast("Angedockt! (Übung, zählt nicht)" if view.simulation else view.camp.dock_module(view.player, ship.flags["ring_module"], ship.now(), ship.flags["ring_turn"]), 7.0)
			facts = {}
			view.sound("win")
			Controls.rumble(view.player, 0.6, 0.9, 0.4)
		"ring_docked":
			var soft: bool = ship.flags.get("ring_hard", 0.0) == 0.0
			view.toast(("Sanft angelegt! Eure Gäste steigen aus" if soft else "Angelegt, aber mit einem Ruck. Eure Gäste steigen aus") + (" (Übung)" if view.simulation else ""), 7.0)
			view.sound("win")
			Controls.rumble(view.player, 0.4, 0.6, 0.3)
		"ring_off":
			view.toast("Abgelegt. Gute Reise!", 4.0, Messages.ANTWORT)
			view.sound("stage")
		_: return false
	return true


# --- Anzeige -------------------------------------------------------------------------------

## Oben zählen am Ring nur Abstand, Tempo und Schubgas.
func strip(ship: Ship, x0: float, col: float) -> bool:
	var d := dock_of(ship)
	if d == null:
		return false
	var r := d.reading()
	hud._value(x0, "Abstand", number(r["far"]) + " m")
	var near := _nearing(d)
	W.text(hud.ci, Vector2(x0, 67), "%s %s m/s" % ["näher mit" if near > -0.05 else "weg mit", number(absf(near))], Style.SMALL, Style.DIM)
	hud._value(x0 + col, "Tempo zum Dock", number(r["speed"]) + " m/s", Style.GOOD if r["speed"] <= Ring.Flight.SPEED else (Style.BAD if r["speed"] > Ring.Flight.CRASH else Style.TEXT))
	var ring := ring_of(ship)
	var shaky := _shake(ring) > Hotel.STEADY
	W.text(hud.ci, Vector2(x0 + col, 67), ("Ring %s°/s, taumelt" if shaky else "Ring dreht %s°/s") % number(ring.rate), Style.SMALL, Style.BAD if shaky else Style.DIM)
	var gas := d.gas / Ring.Flight.GAS
	hud._value(x0 + 2.0 * col, "Schubgas", "%d %%" % ceili(gas * 100.0) if gas > 0.0 else "Reserve", Style.TEXT if gas > 0.2 else Style.BAD)
	W.bar(hud.ci, Rect2(x0 + 2.0 * col, 58, col, 10), gas, Style.GOOD if gas > 0.2 else Style.BAD)
	return true


## So schnell schrumpft der Abstand zum Dock, in m/s. reading()["closing"] misst entlang der Schneise und passt weit draußen nicht zur Zahl darüber.
static func _nearing(d: Ring.Flight) -> float:
	return -d._speed_at(d.tip()).dot((d.tip() - d.port_now()).normalized())


## So viel g spüren die Gäste, solange sie an Bord sind.
func rows(ship: Ship) -> Array:
	var most := _limit(ship)
	if most == INF:
		return []
	return [["Gäste jetzt", number(ship.felt_g) + " g", Style.TEXT if ship.felt_g <= most else Style.BAD],
		["Gäste max.", "%s / %d g" % [number(ship.max_g), int(most)], Style.GOOD if ship.max_g <= most else Style.BAD]]


static func _limit(ship: Ship) -> float:
	var r := ring_of(ship)
	return r.limit(ship) if r != null and r.hotel != null else INF


func bottom(ship: Ship) -> void:
	var d := dock_of(ship)
	if d == null or d.berthed or ship.outcome != "":
		return
	var r := d.reading()
	var list := [
		["Versatz %s m" % number(absf(r["off"])), "höchstens 1,0", absf(r["off"]) <= 1.0],
		["Tempo %s m/s" % number(r["speed"]), "bis %s, sanft %s" % [number(Ring.Flight.SPEED), number(Ring.Flight.SOFT)], r["speed"] <= Ring.Flight.SPEED],
		["Schief %d°" % roundi(absf(r["tilt"])), "höchstens %d°" % int(Ring.Flight.ANGLE), absf(r["tilt"]) <= Ring.Flight.ANGLE]]
	var all: bool = list.all(func(k: Array) -> bool: return k[2])
	var box: Rect2 = hud._row(52.0, minf(480.0, flight.size.x - 2.0 * Style.GAP), Style.GOOD if all else Color(1, 1, 1, 0.08), 2.0 if all else 1.0)
	for i in 3:
		var x := box.position.x + 10.0 + i * (box.size.x - 10.0) / 3.0
		W.mark(hud.ci, Vector2(x + 6.0, box.position.y + 18.0), "fertig" if list[i][2] else "offen")
		W.text(hud.ci, Vector2(x + 18.0, box.position.y + 23.0), list[i][0], Style.SMALL, Style.GOOD if list[i][2] else Style.TEXT)
		W.text(hud.ci, Vector2(x + 18.0, box.position.y + 42.0), list[i][1], Style.SMALL, Style.DIM)
	_draw_comfort(ship, box.size.x)


## Was die Gäste spüren: der Balken steht für das meiste bisher, der Strich für jetzt.
func _draw_comfort(ship: Ship, width: float) -> void:
	var most := _limit(ship)
	if most == INF:
		return
	var tone := Style.GOOD if ship.max_g <= most else Style.BAD
	var box: Rect2 = hud._row(30.0, width)
	var x := box.position.x + 10.0
	for t in [["Gäste jetzt %s g" % number(ship.felt_g), Style.TEXT if ship.felt_g <= most else Style.BAD], ["bisher %s von %d g" % [number(ship.max_g), int(most)], tone]]:
		W.text(hud.ci, Vector2(x, box.position.y + 21.0), t[0], Style.SMALL, t[1])
		x += W.text_width(t[0], Style.SMALL) + 16.0
	var bar := Rect2(x, box.position.y + 9.0, box.end.x - 12.0 - x, 12.0)
	W.bar(hud.ci, bar, clampf(ship.max_g / most, 0.0, 1.0), tone)
	var mark := bar.position.x + bar.size.x * clampf(ship.felt_g / most, 0.0, 1.0)
	hud.ci.draw_line(Vector2(mark, bar.position.y - 3.0), Vector2(mark, bar.end.y + 3.0), Style.TEXT, 2.0)
