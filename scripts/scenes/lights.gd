extends "res://scripts/scenes/scene.gd"
## Die Landelichter der Mondbasis: im Flug die Lichter, der Rover und der weitere Ring, auf der anderen Hälfte die Fahrt mit dem Rover.
##
## Die Regeln stehen in challenges/lights.gd. d ist überall der Weg in Metern rechts vom Landeplatz.
## Ohne zweite Person zeichnet und meldet dieser Ort nichts, dann sieht die Landung aus wie immer.

const Lights = preload("res://scripts/challenges/lights.gd")
const Base = preload("res://scripts/projects/moonbase.gd")
const Bodies = preload("res://scripts/bodies.gd")
const Parts = preload("res://scripts/parts.gd")
const Campaign = preload("res://scripts/campaign.gd")
const Messages = preload("res://scripts/messages.gd")
const Controls = preload("res://scripts/controls.gd")
const Views = preload("res://scripts/views/index.gd")
const Craft = preload("res://scripts/craft.gd")
const Art = preload("res://scripts/art.gd")
const W = preload("res://scripts/widgets.gd")

const REACH := 42.0                 # so weit leuchtet ein Licht
const SEEN := 3000.0                # unter dieser Höhe zeigt die Anzeige Lichter und Rover
const WARN := 600.0                 # unter dieser Höhe wird es am Platz gefährlich
const K := 8.0                      # Pixel je Meter im Bild des Rovers
const STEP := 6.0                   # alle so viele Pixel eine Stelle des Bodens
const MAP := 62.0                   # Höhe der Übersicht darüber

var look := Views.of("moonbase")
var shown := 0                      # so viele Lichter sind schon gemeldet


## Die Herausforderung dieses Schiffs, null solange noch niemand am Rover saß.
func _lights(ship: Ship) -> Lights:
	var l = ship.challenges.get("lights")
	return l if l != null and l.used else null


# --- Hälfte der fliegenden Person ----------------------------------------------------------

func begin() -> void:
	shown = 0


func step(ship: Ship, _delta: float) -> void:
	var l := _lights(ship)
	if l == null or l.good() == shown:
		return
	if l.good() > shown:
		view.toast("Alle Lichter stehen: Punktlandung bis %d m" % int(Base.CLOSE + Lights.WIDER) if l.row() else "Licht %d von %d steht" % [l.good(), Lights.COUNT], 4.0, Messages.PARTNER)
		view.sound("buy" if l.row() else "stage")
	shown = l.good()


func hint(ship: Ship, _l: Dictionary) -> Array:
	var l := _lights(ship)
	if l == null or l.over or ship.grounded or ship.outcome != "" or ship.clearance() > WARN or not l.in_way(_goal(ship)):
		return []
	return ["", "Warte, der Rover steht noch am Platz"]


func rows(ship: Ship) -> Array:
	if ship.outcome != "" or ship.grounded or ship.site_gap() == INF or ship.clearance() > SEEN:
		return []
	var l := _lights(ship)
	if l == null:
		return [["Rover", "defekt bis %s" % Campaign.DAYS[posmod(int(Lights.back_day(view.camp.team.base)), 7)], Style.BAD]] if Lights.broken(view.camp) else []
	if l.over:
		return []
	var near := l.in_way(_goal(ship))
	return [["Lichter", "%d von %d" % [l.good(), Lights.COUNT], Style.GOOD if l.row() else Style.TEXT], ["Rover", "im Weg" if near else "sicher", Style.BAD if near else Style.GOOD]]


## Wo das Schiff wohl aufkommt: tief über dem Boden dort, wo es ist, sonst am Platz.
static func _goal(ship: Ship) -> float:
	var gap := ship.site_gap()
	return gap if absf(gap) < 100.0 and ship.clearance() < 200.0 else 0.0


func rough(ship: Ship) -> bool:
	return _lights(ship) != null and absf(ship.site_gap()) < 2500.0


## Hellt auf, was der Ort selbst dunkel lässt. Die Welt malt die Werte aller Orte übereinander, deshalb steht hier ein Vielfaches.
func light(ship: Ship, off: float) -> float:
	var glow := _glow(_lights(ship), ship.site_gap() + off)
	if glow <= 0.0:
		return 1.0
	var have := 1.0
	for sc in flight.scenes:
		if sc != self and sc.rough(ship):
			have *= sc.light(ship, off)
	return maxf(1.0, glow / maxf(have, 0.05))


static func _glow(l: Lights, d: float) -> float:
	var out := 0.0
	for x in l.lamps:
		out = maxf(out, 1.0 - 0.8 * smoothstep(REACH * 0.4, REACH, absf(d - x)))
	return out if out > 0.2 else 0.0


func _spot(cam: Array, site: String, d: float, high: float) -> Vector2:
	var a: float = Base.SITES[site]["angle"] - d / Base.MOON
	var r := Base.MOON + high
	return at(cam, cos(a) * r, sin(a) * r)


func draw_back(ship: Ship, cam: Array) -> void:
	var l := _lights(ship)
	if l == null or absf(ship.site_gap()) > 2500.0:
		return
	var site := l.site()
	var k: float = cam[4]
	for x in l.lamps:
		_lamp(flight, _spot(cam, site, x, Lights.floor_at(site, x)), k)
	if l.row():
		for side in [-1.0, 1.0]:
			var edge: float = side * (Base.CLOSE + Lights.WIDER)
			var foot := _spot(cam, site, edge, Lights.floor_at(site, edge))
			flight.draw_line(foot, foot + Vector2(0, -7.0 * k), Style.GOOD, maxf(1.5, 0.25 * k))
			flight.draw_circle(foot + Vector2(0, -7.0 * k), maxf(3.0, 0.6 * k), Style.GOOD)
	_rover(flight, _spot(cam, site, l.d, Lights.floor_at(site, l.d) + l.lift), k, l, 1 - view.player)
	# Aus der Höhe ist der Rover nur ein Punkt
	if k < 3.0:
		W.player_sign(flight, _spot(cam, site, l.d, Lights.floor_at(site, l.d) + l.lift) - Vector2(0, 14), 6.0, 1 - view.player)


# --- Hälfte der helfenden Person -----------------------------------------------------------

func draw_role(id: String, ship: Ship, ci: CanvasItem, area: Rect2) -> bool:
	if id != "lights":
		return false
	var l: Lights = ship.challenges["lights"]
	if l.site() == "":
		return false
	var pane := Rect2(area.position + Vector2(0, MAP), area.size - Vector2(0, MAP))
	var span: Dictionary = Lights.SITES[l.site()]
	var half := area.size.x * 0.5 / K
	# Das Bild folgt dem Rover und zeigt etwas mehr von dem, was vor ihm liegt
	var cx := clampf(l.d, span["from"] + half - 12.0, maxf(span["from"] + half - 12.0, span["to"] - half + 12.0))
	var cy := _even(l.site(), l.d) + l.lift * 0.6
	var mid := Vector2(area.get_center().x, pane.position.y + pane.size.y * 0.66)
	var to := func(d: float, high: float) -> Vector2: return mid + Vector2(d - cx, cy - high) * K
	_sky(ci, pane, cx)
	if l.site() == "hoehle":
		_cave(ci, pane, to)
	_buildings(ci, pane, l, to)
	_ground(ci, pane, l, mid, cx, cy)
	_zone(ci, ship, l, to)
	for x in l.spots():
		_flag(ci, to.call(x, Lights.floor_at(l.site(), x)), l.is_lit(x))
	for x in [span["from"], span["to"]]:
		_fence(ci, to.call(x, Lights.floor_at(l.site(), x)))
	for x in l.lamps:
		_lamp(ci, to.call(x, Lights.floor_at(l.site(), x)), K)
	_ship(ci, pane, ship, to)
	var at_rover: Vector2 = to.call(l.d, Lights.floor_at(l.site(), l.d) + l.lift)
	_rover(ci, at_rover, K, l, view.player)
	_order(ci, pane, l, at_rover)
	_overview(ci, Rect2(area.position, Vector2(area.size.x, MAP)), ship, l)
	_alarm(ci, pane, ship, l)
	return true


## Geglättete Bodenhöhe, damit das Bild an Kanten nicht springt.
static func _even(site: String, d: float) -> float:
	var sum := 0.0
	for i in range(-6, 7):
		sum += Lights.floor_at(site, d + i * 2.0)
	return sum / 13.0


func _sky(ci: CanvasItem, pane: Rect2, cx: float) -> void:
	ci.draw_rect(pane, Style.SPACE)
	for i in 60:
		var r := absi(hash(i * 71 + 5))
		var p := Vector2(fposmod(r % 997 / 997.0 * pane.size.x - cx * 0.4, pane.size.x), (r >> 10) % 991 / 991.0 * pane.size.y * 0.8)
		ci.draw_circle(pane.position + p, 0.8 + (r >> 20) % 3 * 0.35, Color(Style.TEXT, 0.25 + (r >> 5) % 40 / 100.0))


## Wie hell der Boden dort ist: am Südpol nur Platz, Basis, Lichter und der Scheinwerfer des Rovers.
func _bright(l: Lights, d: float) -> float:
	if l.site() != "suedpol":
		return 1.0
	var out := 0.24 + 0.56 * (1.0 - smoothstep(22.0, 67.0, absf(d)))
	out = maxf(out, 0.24 + 0.5 * (1.0 - smoothstep(4.0, 26.0, absf(d + 46.0))))
	var ahead := (d - l.d) * l.face
	# Hinter dem Rover läuft der Schein weich aus, sonst steht dort eine harte Kante im Boden
	out = maxf(out, 0.24 + 0.66 * smoothstep(-9.0, 1.0, ahead) * (1.0 - smoothstep(10.0, 38.0, ahead)))
	return maxf(out, _glow(l, d))


func _ground(ci: CanvasItem, pane: Rect2, l: Lights, mid: Vector2, cx: float, cy: float) -> void:
	var tones := [Style.MOON_GROUND.lightened(0.28), Style.MOON_GROUND.lightened(0.04), Style.MOON_GROUND.darkened(0.14), Style.MOON_GROUND.darkened(0.5)]
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	for i in ceili(pane.size.x / STEP) + 1:
		var x := pane.position.x + i * STEP
		var d := cx + (x - mid.x) / K
		var y := minf(mid.y + (cy - _shown_floor(l.site(), d)) * K, pane.end.y)
		var dim := 1.0 - _bright(l, d)
		for n in 4:
			pts.append(Vector2(x, minf([y, y + 3.0, y + 60.0, pane.end.y + 1.0][n], pane.end.y + 1.0)))
			cols.append((tones[n] as Color).darkened(dim))
			if i > 0 and n > 0:
				var q := i * 4 + n
				idx.append_array([q - 5, q - 4, q, q - 5, q, q - 1])
	RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), idx, pts, cols)
	# Steine an festen Stellen, an ihnen sieht man das Tempo
	var half := pane.size.x * 0.5 / K
	for i in range(floori((cx - half) / 5.0), ceili((cx + half) / 5.0) + 1):
		var r := absi(hash(i * 37 + 11))
		var d := i * 5.0 + r % 40 / 10.0
		var p := mid + Vector2(d - cx, cy - _shown_floor(l.site(), d)) * K + Vector2(0, 5.0 + (r >> 8) % 34)
		if p.y < pane.end.y - 4.0:
			ci.draw_line(p, p + Vector2(4.0 + (r >> 4) % 9, 0), Style.CRATER.darkened(0.35 + 0.6 * (1.0 - _bright(l, d))), 2.0)


## Links von der Fahrt stehen die Module auf Stufen, in der Höhle endet der Schacht rechts an der Wand.
static func _shown_floor(site: String, d: float) -> float:
	if site != "hoehle":
		return Base.height(site, d)
	return -Base.PIT if d < Base.PIT_HALF else -Base.PIT * (1.0 - clampf((d - Base.PIT_HALF) / 4.0, 0.0, 1.0))


## Die Höhle links und der Schacht: dunkler Fels hinter dem Rover, Decke über der Basis.
func _cave(ci: CanvasItem, pane: Rect2, to: Callable) -> void:
	var back := Style.MARE.darkened(0.78)
	var tall := Base.CELL * 4.0
	var low: Vector2 = to.call(-Base.PIT_HALF, -Base.PIT)
	var right: Vector2 = to.call(Base.PIT_HALF, 0.0)
	ci.draw_rect(Rect2(low.x, pane.position.y, right.x - low.x, low.y - pane.position.y).intersection(pane), back.darkened(0.25))
	# Ist der Rover weit rechts, liegt die Höhle ganz außerhalb des Bildes
	if low.x <= pane.position.x:
		return
	ci.draw_rect(Rect2(pane.position.x, low.y - tall * K, low.x - pane.position.x, tall * K).intersection(pane), back)
	var roof := Rect2(pane.position, Vector2(low.x - pane.position.x, maxf(low.y - tall * K - pane.position.y, 0.0))).intersection(pane)
	if roof.size.y > 0.0:
		ci.draw_rect(roof, Style.MOON_GROUND.darkened(0.55))
		ci.draw_line(Vector2(roof.position.x, roof.end.y), roof.end, Style.MOON_GROUND.darkened(0.2), 3.0)
		ci.draw_line(roof.end, Vector2(roof.end.x, roof.position.y), Style.MOON_GROUND.darkened(0.2), 3.0)


## Die eigenen Module, dieselben wie im Editor und im Flug.
func _buildings(ci: CanvasItem, pane: Rect2, l: Lights, to: Callable) -> void:
	var base: Base = l.camp.team.base
	var low := Base.height(base.site, 0.0) if base.site == "hoehle" else 0.0
	var dark: Array = base.measure(base.built())["dark"]
	for m in base.built():
		var p: Vector2 = to.call((m["x"] - 3) * Base.CELL - Base.PAD, low + (base.core().y - m["y"] + 0.5) * Base.CELL)
		if pane.grow(Base.CELL * K).has_point(p):
			ci.draw_set_transform(p, 0.0, Vector2.ONE * K)
			look.module(ci, m["type"], Craft.PAINT[m["color"]], not m["uid"] in dark)
			ci.draw_set_transform(Vector2.ZERO)


## Landeplatz und der Streifen, in dem der Rover beim Aufsetzen nicht stehen darf.
func _zone(ci: CanvasItem, ship: Ship, l: Lights, to: Callable) -> void:
	var site := l.site()
	for i in range(-2, 3):
		ci.draw_line(to.call(i * 8.0 - 2.0, Lights.floor_at(site, 0.0)) + Vector2(0, 2), to.call(i * 8.0 + 2.0, Lights.floor_at(site, 0.0)) + Vector2(0, 2), Style.GOLD, 3.0)
	var here := _goal(ship)
	var tone := Color(Style.BAD, 0.95 if ship.clearance() < WARN else 0.4)
	var span: Dictionary = Lights.SITES[site]
	var last := Vector2.INF
	for i in 36:
		var d := here - Lights.SAFE + 2.0 * Lights.SAFE * i / 35.0
		var p: Vector2 = to.call(d, Lights.floor_at(site, d)) + Vector2(0, 7)
		if last != Vector2.INF and i % 2 == 1 and d <= span["to"]:
			ci.draw_line(last, p, tone, 4.0)
		last = p


func _flag(ci: CanvasItem, p: Vector2, done: bool) -> void:
	var tone := Style.GOOD if done else Style.GOLD
	ci.draw_line(p, p - Vector2(0, 44), Style.METAL, 2.0)
	ci.draw_colored_polygon(PackedVector2Array([p - Vector2(0, 44), p - Vector2(-18, 37), p - Vector2(0, 30)]), tone)
	if done:
		W.mark(ci, p - Vector2(0, 56), "fertig")


## Hier endet die Fahrt.
func _fence(ci: CanvasItem, p: Vector2) -> void:
	for i in 3:
		ci.draw_rect(Rect2(p - Vector2(2, 8 + i * 8), Vector2(4, 8)), Style.BAD if i % 2 == 0 else Style.TEXT)


## Flaches Licht mit Schein nach oben.
func _lamp(ci: CanvasItem, p: Vector2, k: float) -> void:
	var tall := maxf(12.0, 9.0 * k)
	var wide := tall * 0.55
	ci.draw_polygon(PackedVector2Array([p - Vector2(2, 0), p + Vector2(-wide, -tall), p + Vector2(wide, -tall), p + Vector2(2, 0)]), PackedColorArray([Color(Craft.LAMP, 0.5), Color(Craft.LAMP, 0.0), Color(Craft.LAMP, 0.0), Color(Craft.LAMP, 0.5)]))
	ci.draw_circle(p, maxf(4.0, 1.0 * k), Color(Craft.LAMP, 0.35))
	ci.draw_circle(p, maxf(2.0, 0.45 * k), Craft.LAMP)


## Der Rover, p ist die Mitte zwischen den Rädern am Boden. who = wer ihn fährt.
func _rover(ci: CanvasItem, p: Vector2, k: float, l: Lights, who: int) -> void:
	var s := maxf(k, 1.6)
	var tilt := -Lights.slope_at(l.site(), l.d) if l.lift < 1.0 else -atan2(l.rise, absf(l.v) + 2.0) * signf(l.v) * 0.5
	if l.lie > 0.0:
		tilt += PI * clampf(l.lie / Lights.LIE * 1.5, 0.0, 1.0)
	ci.draw_set_transform(p + Vector2(0, -0.9 * s).rotated(tilt), tilt, Vector2(l.face, 1.0) * s)
	if l.site() == "suedpol" and l.lie <= 0.0:
		ci.draw_polygon(PackedVector2Array([Vector2(1.9, -0.5), Vector2(16, -3.0), Vector2(16, 2.0)]), PackedColorArray([Color(Craft.LAMP, 0.4), Color(Craft.LAMP, 0.0), Color(Craft.LAMP, 0.0)]))
	ci.draw_rect(Rect2(-2.0, -0.7, 4.0, 0.8), Style.PLAYERS[who])
	ci.draw_rect(Rect2(-2.0, -0.05, 4.0, 0.2), Craft.DARK)
	ci.draw_rect(Rect2(0.3, -1.9, 1.3, 1.25), Craft.GLASS)
	ci.draw_rect(Rect2(0.2, -2.05, 1.5, 0.25), Craft.HULL)
	ci.draw_line(Vector2(-1.7, -0.7), Vector2(-1.7, -2.6), Craft.SHADE, 0.12)
	ci.draw_circle(Vector2(-1.7, -2.6), 0.22, Craft.LAMP)
	for i in Lights.COUNT - l.lamps.size():
		ci.draw_rect(Rect2(-1.35 + i * 0.5, -1.1, 0.4, 0.4), Craft.LAMP)
	for x in [-1.4, 0.0, 1.4]:
		ci.draw_circle(Vector2(x, 0.35), 0.55, Craft.DARK)
		ci.draw_circle(Vector2(x, 0.35), 0.25, Craft.SHADE)
	ci.draw_set_transform(Vector2.ZERO)


## Das Schiff der anderen Person, sobald es im Bild ist.
func _ship(ci: CanvasItem, pane: Rect2, ship: Ship, to: Callable) -> void:
	var tall := Parts.total_height(ship.segs)
	var foot: Vector2 = to.call(ship.site_gap(), ship.altitude())
	if ship.outcome == "crash" or not pane.has_point(foot - Vector2(0, tall * K * 0.5)):
		return
	var rot := -angle_difference(ship.up_angle(), ship.ang)
	var flame := maxf(0.3, ship.throttle) if ship.thrust_now > 0.0 else 0.0
	Art.rocket(ci, foot + Vector2(0, -tall * 0.5 * K).rotated(rot), rot, K, ship.segs, flame, 0.0, Style.PLAYERS[1 - view.player])


## Was am Rover gerade zu tun ist, auf einem Feld über ihm: Taste und Text.
func _order(ci: CanvasItem, pane: Rect2, l: Lights, p: Vector2) -> void:
	var k := ""
	var s := ""
	var open: Array = l.spots().filter(func(x: float) -> bool: return absf(x - l.d) <= Lights.NEAR_SPOT and not l.is_lit(x))
	if l.lie > 0.0:
		s = "Umgekippt, gleich steht er wieder"
	elif l.work > 0.0:
		s = "Moment ..."
	elif not open.is_empty() and l.lamps.size() < Lights.COUNT:
		k = view.labels()["payload"] if l.steady() else ""
		s = "Licht aufstellen" if l.steady() else "Erst anhalten"
	elif l.beside() >= 0 and l.steady():
		k = view.labels()["payload"]
		s = "Licht wieder aufheben"
	if s == "":
		return
	var kw := W.key_width(k) + 8.0 if k != "" else 0.0
	var width := kw + W.text_width(s, Style.MEDIUM) + 20.0
	var r := Rect2(clampf(p.x - width * 0.5, 8.0, pane.size.x - width - 8.0), p.y - 104.0, width, 32)
	W.field(ci, r)
	if k != "":
		W.key(ci, r.position + Vector2(10, 5), k, 1.0, Controls.on_pad(view.player))
	W.text(ci, r.position + Vector2(10 + kw, 22), s, Style.MEDIUM)


## Die ganze Strecke auf einen Blick: Boden, Fähnchen, Lichter, Rover und das Schiff darüber.
func _overview(ci: CanvasItem, r: Rect2, ship: Ship, l: Lights) -> void:
	ci.draw_rect(r, Style.PANEL)
	ci.draw_rect(Rect2(r.position.x, r.end.y - 1.0, r.size.x, 1), Style.DIVIDER)
	var span: Dictionary = Lights.SITES[l.site()]
	var left := r.position.x + 196.0
	var k: float = (r.end.x - 16.0 - left) / (span["to"] - span["from"])
	var zero := Lights.floor_at(l.site(), 0.0)
	var to := func(d: float) -> Vector2: return Vector2(left + (d - span["from"]) * k, r.end.y - 12.0 - (Lights.floor_at(l.site(), d) - zero) * 0.6)
	var line := PackedVector2Array()
	for i in 61:
		line.append(to.call(lerpf(span["from"], span["to"], i / 60.0)))
	ci.draw_polyline(line, Style.MOON_GROUND, 2.0)
	ci.draw_line(to.call(maxf(-Lights.SAFE, span["from"])) + Vector2(0, 5), to.call(minf(Lights.SAFE, span["to"])) + Vector2(0, 5), Color(Style.BAD, 0.8), 3.0)
	for x in l.spots():
		var p: Vector2 = to.call(x)
		ci.draw_line(p, p - Vector2(0, 14), Style.METAL, 1.5)
		ci.draw_colored_polygon(PackedVector2Array([p - Vector2(0, 14), p - Vector2(-8, 10.5), p - Vector2(0, 7)]), Style.GOOD if l.is_lit(x) else Style.GOLD)
	for x in l.lamps:
		ci.draw_circle(to.call(x), 3.0, Craft.LAMP)
	W.player_sign(ci, to.call(l.d) - Vector2(0, 7), 6.0, view.player)
	var gap := ship.site_gap()
	if absf(gap) < 1.0e6:
		var x := clampf(left + (gap - span["from"]) * k, left, r.end.x - 16.0)
		W.player_sign(ci, Vector2(x, r.position.y + 10.0), 6.0, 1 - view.player)
	W.text(ci, r.position + Vector2(12, 22), "Lichter %d von %d" % [l.good(), Lights.COUNT], Style.MEDIUM, Style.GOOD if l.row() else Style.TEXT)
	var falls := -ship.vertical_speed()
	W.text(ci, r.position + Vector2(12, 40), "Schiff: %s hoch" % view.dist(maxf(ship.clearance(), 0.0)), Style.SMALL)
	W.text(ci, r.position + Vector2(12, 56), "sinkt %d m/s" % roundi(falls) if falls > 0.5 else "schwebt", Style.SMALL, Style.DIM)


## Steht der Rover im Weg, sagt es ein roter Balken, sobald das Schiff tief ist. Sonst steht dort, ob er sicher ist.
func _alarm(ci: CanvasItem, pane: Rect2, ship: Ship, l: Lights) -> void:
	var near := l.in_way(_goal(ship))
	if not l.row() and (ship.clearance() > WARN or not near):
		return
	var s := "Der Rover steht sicher"
	if near:
		s = "Weg vom Platz, das Schiff kommt!" if ship.clearance() < WARN else "Alle Lichter stehen, fahr jetzt weg vom Platz"
	var tone := Style.BAD if near and ship.clearance() < WARN else (Style.TEXT if near else Style.GOOD)
	var width := W.text_width(s, Style.MEDIUM) + 28.0
	var r := Rect2(pane.get_center().x - width * 0.5, pane.position.y + 10.0, width, 32)
	W.field(ci, r, tone, 2.0)
	W.text(ci, r.position + Vector2(14, 22), s, Style.MEDIUM, tone)
