extends "res://scripts/scenes/station.gd"
## Die Raumwerft und die Asteroiden im Flug. Angedockt wird wie an der Station, mit den Modulen und Worten der Werft.
## Welche Asteroiden es gibt, wie sie aussehen und was beim Greifen gilt, steht in challenges/asteroid.gd.

const Views = preload("res://scripts/views/index.gd")
const Parts = preload("res://scripts/parts.gd")
const Asteroid = preload("res://scripts/challenges/asteroid.gd")
const Shipyard = preload("res://scripts/projects/shipyard.gd")

const SUN := Vector2(-0.6, -0.8)     # aus dieser Richtung fällt das Licht auf dem Schirm, es dreht sich nicht mit
const SMALL := 3.0                  # kleiner als so viele Pixel Radius wird kein Asteroid gezeichnet
const DETAIL := Vector2(2.0, 5.0)   # Pixel je Meter: darunter keine Krater, darüber alle
const CORNERS := 40
const CRATERS := 5
const SPECKS := 9                   # so viele Erzadern hat der seltene
const SIGHT := Vector2(280.0, 200.0)  # von hier an rückt die Werft mit ins Bild, und bis hier ist sie ganz drin, in Metern
const ROPE := 3.0                   # so weit hängt der gefangene Asteroid neben der Ecke der Werft
const RIM := 5.0                    # halbe Diagonale eines Moduls
const AIMED := 15.0                 # so genau soll die Nase beim Schieben zeigen, in Grad
const ROOM := 4.0                   # so viel Rand bleibt um Schiff und Asteroid, in Metern

const KEYS := {
	"asteroid": HELP["andocken"],
	"gegriffen": [["thr", "vor: schieben, zurück: loslassen"], ["zoom", "Zoom"]],
	"schieben": [["turn", "gegenlenken"], ["thr", "Schub"], ["skip", "Vorspulen"], ["payload", "loslassen"], ["map", "Karte"], ["zoom", "Zoom"]],
}
## Warum es nicht gehalten hat, siehe Flight.problem()
const MISSED := {
	"schnell": "Zu schnell aufgesetzt, das Schiff prallt ab",
	"rutscht": "Abgerutscht: Zieh mit der Drehung mit",
	"schief": "Zu schief aufgesetzt, dreh die Nase gerade zum Rand",
}

var look := Views.of("shipyard")
var drawn := {}                     # Umrisse, je Asteroid einmal gerechnet
var moored: Asteroid.Rock = null


func place() -> String:
	return "shipyard"


func words() -> Dictionary:
	return {"voll": "Für dieses Modul ist gerade kein Weg zur Werft frei", "dreht": "Werft dreht %.1f°/s", "still": "Werft steht still"}


func module(type: String, paint: Color) -> void:
	look.module(flight, type, paint)


# --- Asteroiden --------------------------------------------------------------------

func _rule(ship: Ship) -> Asteroid:
	return ship.challenges.get("asteroid")


func _rocks() -> Dictionary:
	return _rule(view.ship).rocks if _rule(view.ship) != null else {}


## Der laufende Anflug an einen Asteroiden, auch wenn die Klammern schon halten. Sonst null.
func grab(ship: Ship) -> Asteroid.Flight:
	return _rule(ship).flight if _rule(ship) != null else null


## Der Asteroid, den das Schiff gerade schiebt, sonst null.
func tow(ship: Ship) -> Asteroid.Load:
	return _rule(ship).load if _rule(ship) != null else null


## Der Asteroid, dessen Erz noch an der Werft hängt, null ohne.
func _moored() -> Asteroid.Rock:
	var y = home()
	if y.ore <= 0 or y.caught.is_empty():
		return null
	var id: String = y.caught[-1]
	if moored == null or moored.id != id:
		moored = Asteroid.Rock.caught(view.camp, id)
	return moored


static func _facts(rock: Asteroid.Rock) -> Dictionary:
	return Shipyard.ASTEROIDS[Asteroid.Rock.size_of(rock.id)]


## Ein fester Wert zwischen 0 und 1 je Asteroid und Zweck, nur für Krater und Adern.
static func _pick(rock: Asteroid.Rock, what: String, i: int) -> float:
	return absi(hash([rock.id, rock.phase, what, i])) % 10000 / 10000.0


## Wo er hängt, in Metern um die Leitstelle, y nach unten: schräg neben der Ecke, dort führt kein Anflug vorbei.
func _mooring(a: Asteroid.Rock) -> Vector2:
	var low: float = (home().rows - 0.5 - home().core().y) * Project.CELL
	return Vector2(-0.5 * Project.CELL - ROPE - a.radius, low + ROPE + a.radius)


## Ein Asteroid um seine Mitte. rot im Uhrzeigersinn auf dem Schirm. Licht und Schatten bleiben stehen, während er sich dreht.
func _draw_rock(a: Asteroid.Rock, pos: Vector2, k: float, rot: float, ci: CanvasItem = null) -> void:
	ci = flight if ci == null else ci
	k = maxf(k, SMALL / a.radius)
	if not drawn.has(a.id):
		drawn[a.id] = a.outline(CORNERS)
	var edge := PackedVector2Array()
	for p: Vector2 in drawn[a.id]:
		edge.append(pos + (p * Vector2(1, -1)).rotated(rot) * k)
	ci.draw_colored_polygon(edge, Style.ROCK)
	var far: float = a.radius * k
	# Jede Fläche am Rand ist so hell, wie sie zur Sonne steht
	for i in edge.size():
		var p := edge[i]
		var q := edge[(i + 1) % edge.size()]
		var out := ((p + q) * 0.5 - pos).normalized()
		var glow := out.dot(SUN)
		var tone := Style.ROCK.lerp(Style.MOON, glow * 0.55) if glow > 0.0 else Style.ROCK.lerp(Style.SPACE, -glow * 0.7)
		for deep in [0.68, 0.84]:
			ci.draw_colored_polygon(PackedVector2Array([p, q, pos.lerp(q, deep), pos.lerp(p, deep)]), Color(tone, 0.55))
	var show := smoothstep(DETAIL.x, DETAIL.y, k)
	if show > 0.0:
		for i in CRATERS:
			var at := pos + Vector2.from_angle(TAU * (i + _pick(a, "krater", i) * 0.6) / CRATERS + rot) * far * (0.2 + 0.4 * _pick(a, "weit", i))
			var r := far * (0.07 + 0.1 * _pick(a, "breit", i))
			ci.draw_circle(at - SUN * r * 0.18, r, Color(Style.MOON, 0.3 * show))
			ci.draw_circle(at, r, Color(Style.ROCK_FAR, show))
			ci.draw_circle(at - SUN * r * 0.3, r * 0.62, Color(Style.ROCK, 0.6 * show))
	if a.id.begins_with("selten"):
		for i in SPECKS:
			var at := pos + Vector2.from_angle(TAU * _pick(a, "ader", i) + rot) * far * (0.15 + 0.6 * _pick(a, "tief", i))
			var long := Vector2.from_angle(TAU * _pick(a, "schräg", i) + rot) * maxf(far * 0.09, 1.0)
			ci.draw_line(at - long, at + long, Style.GOLD, maxf(far * 0.035, 1.0))


## Wo er schwerer ist: ein Punkt im Ring. Wer genau gegenüber aufsetzt, wird beim Schieben kaum gedreht.
func _draw_heavy(a: Asteroid.Rock, pos: Vector2, k: float, rot: float, ci: CanvasItem = null) -> void:
	ci = flight if ci == null else ci
	var p := pos + (a.heavy * Vector2(1, -1)).rotated(rot) * k
	var r := maxf(a.radius * k * 0.16, 3.0)
	ci.draw_circle(p, r, Color(Style.SPACE, 0.75))
	ci.draw_arc(p, r, 0.0, TAU, 24, Style.TARGET, 1.5)
	ci.draw_circle(p, r * 0.35, Style.TARGET)


## Winkel im Raum -> Drehung auf dem Schirm.
func _on_screen(a: float) -> float:
	return view.ship.up_angle() - PI / 2.0 - a


# --- Was zu sehen ist ----------------------------------------------------------------

func size(target: String) -> float:
	if _rocks().has(target):
		return _rocks()[target].radius * 1.15
	return _reach() if target == "shipyard" else 0.0


## So weit ragt die Werft von der Leitstelle aus, mit dem Asteroiden daneben.
func _reach() -> float:
	var far: float = home().built().reduce(func(most: float, m: Dictionary) -> float: return maxf(most, _spot(m).length()), 0.0) + RIM
	var a := _moored()
	return far if a == null else maxf(far, _mooring(a).length() + a.radius)


## Mitte eines Moduls in Metern um die Leitstelle, y nach unten.
func _spot(m: Dictionary) -> Vector2:
	return Vector2(Project.cell(m) - home().core()) * Project.CELL


## Die Leitstelle liegt am Ziel, alles andere im Raster daneben. Jedes Modul zeichnet die Ansicht des Bauplatzes.
func draw_target(target: String, pos: Vector2, k: float) -> bool:
	if _rocks().has(target):
		var f := grab(view.ship)
		var near := f != null and _rule(view.ship).at == target
		var rot := _on_screen(f.turn if near else _rocks()[target].turn(view.ship.now()))
		_draw_rock(_rocks()[target], pos, k, rot)
		if near:
			_draw_heavy(f.rock, pos, k, rot)
		return true
	if target != "shipyard":
		return false
	var list: Array = home().built()
	var dark: Array = home().measure(list)["dark"]
	var rot := _on_screen(turn())
	var frame := Transform2D(rot, Vector2(k, k), 0.0, pos)
	var a := _moored()
	if a != null:
		var at: Vector2 = frame * _mooring(a)
		for side in [-1.2, 1.2]:
			flight.draw_line(frame * Vector2(side - 1.0, side + 1.0), at, Style.SCRAP_DARK, maxf(0.35 * k, 1.0))
		_draw_rock(a, at, k, rot)
	flight.draw_set_transform_matrix(frame)
	for m in list:
		for e in home().shared_edges(list, m):
			flight.draw_rect(Rect2(_spot(m) + Vector2(e[0]) * Project.CELL * 0.5 - Vector2(1.1, 1.1), Vector2(2.2, 2.2)), Craft.DARK)
	for m in list:
		flight.draw_set_transform_matrix(frame * Transform2D(0.0, _spot(m)))
		look.module(flight, m["type"], Craft.PAINT[m["color"]], not m["uid"] in dark)
	flight.draw_set_transform(Vector2.ZERO)
	return true


# --- Kamera ----------------------------------------------------------------------------

func center(ship: Ship) -> Array:
	var haul := tow(ship)
	if haul != null:
		var mid := Vector2((haul.spot.x + haul.rock.radius - haul.long(ship)) * 0.5 + haul.long(ship), haul.spot.y * 0.5).rotated(ship.ang)
		return [ship.x + mid.x, ship.y + mid.y]
	var f := grab(ship)
	if f == null:
		return super.center(ship)
	var st := Ship.target_state(_rule(ship).at, ship.now())
	return [st[0] + f.x * 0.5, st[1] + f.y * 0.5]


func aim(ship: Ship) -> Array:
	var haul := tow(ship)
	if haul != null:
		return _aim_whole(Vector2.ONE * ((haul.long(ship) + haul.spot.x + haul.rock.radius) * 0.5 + ROOM))
	var f := grab(ship)
	if f != null:
		return _aim_grab(ship, f)
	var own := super.aim(ship)
	if not own.is_empty() or flight.landing or ship.chute_open > 0.0 or ship.outcome != "" or ship.target != "shipyard" or not ship.targets.has("shipyard"):
		return own
	return _aim_near(ship)


## Schiff und Asteroid bleiben beide ganz im Bild und unter den Meldungen, je näher, desto größer.
func _aim_grab(ship: Ship, f: Asteroid.Flight) -> Array:
	var gap := Vector2(f.x, f.y).rotated(PI / 2.0 - ship.up_angle()).abs() * 0.5 + Vector2.ONE * (maxf(f.rock.radius * 1.15, f.length * 0.5) + ROOM)
	return _aim_whole(gap)


## Ein Feld mit diesen halben Seiten in Metern, so groß wie möglich im freien Teil des Bildes.
func _aim_whole(gap: Vector2) -> Array:
	var low := maxf(hud.bottom_y - 8.0, flight.FREE_TOP + 160.0)
	var high := clampf(hud.toast_y + 8.0, flight.FREE_TOP, low - 160.0)
	flight.framed = true
	return [minf(22.0, minf((flight.size.x * 0.5 - 14.0) / gap.x, (low - high) * 0.5 / gap.y)) * flight.landing_zoom, (high + low) * 0.5]


## Die Werft ist größer als andere Ziele und muss früher ins Bild, sonst ragt sie am Rand herein.
func _aim_near(ship: Ship) -> Array:
	var gap: Vector2 = flight._dock_gap(ship)
	return [] if gap.length() >= SIGHT.x else _fit(ship, gap, _reach(), smoothstep(SIGHT.x, SIGHT.y, gap.length()))


## Maßstab und Bildhöhe, bei denen ein Kreis mit Radius reach um gap neben dem Schiff ins freie Feld passt.
func _fit(ship: Ship, gap: Vector2, reach: float, much: float) -> Array:
	if not flight.framed:
		flight.framed = true
		flight.landing_zoom = 1.0
	var long := Parts.total_height(ship.segs)
	var free: float = flight.close_scale(long)
	var y: float = flight.size.y * 0.5 + 30.0
	var above := y - clampf(hud.toast_y + 8.0, flight.FREE_TOP, y - 120.0)
	var tall := minf((hud.bottom_y - y - 8.0) / maxf(gap.y + reach, long * 0.5), above / maxf(reach - gap.y, long * 0.5))
	var whole := minf(free, minf((flight.size.x * 0.5 - 16.0) / (absf(gap.x) + reach), tall))
	return [exp(lerpf(log(free), log(whole), much)) * flight.landing_zoom, y]


# --- Asteroiden greifen: Bild -----------------------------------------------------------------

func owns(ship: Ship) -> bool:
	return grab(ship) != null or tow(ship) != null or super.owns(ship)


## Das Schiff, die Stelle am Rand vor der Nase und wohin beides treibt.
func draw_ship(ship: Ship, cam: Array) -> void:
	if tow(ship) != null:
		_draw_tow(ship, tow(ship), cam)
		return
	var f := grab(ship)
	if f == null:
		super.draw_ship(ship, cam)
		return
	if ship.outcome == "crash":
		return
	var here := Ship.target_state(_rule(ship).at, ship.now())
	var on := func(p: Vector2) -> Vector2: return at(cam, here[0] + p.x, here[1] + p.y)
	var mid := Vector2(f.x, f.y)
	var rot: float = -angle_difference(ship.up_angle(), f.ang)
	var tone := Style.GOOD if f.docked or f.problem() == "" else Style.TARGET
	if not f.docked:
		_draw_way(ship, f, on, tone)
	Art.outline(flight, on.call(mid), rot, cam[4], ship.segs, 0.0, Style.DIM)
	Art.rocket(flight, on.call(mid), rot, cam[4], ship.segs, 0.0, 0.0, view.color)
	_draw_clamps(f.tip(), f.ang, f.docked, on, cam[4])
	_draw_rope(f, on, cam[4], flight)
	if not f.docked:
		_draw_jets(ship, f, 0.0, on, cam[4])
		var r := f.reading()
		if r["speed"] > 0.05:
			# Dieselbe Bewegung wie in den Zahlen: gegenüber dem Rand vor der Nase
			var out := -Vector2.from_angle(f.ang - deg_to_rad(r["tilt"]))
			var way: Vector2 = -out * r["closing"] + out.orthogonal() * r["slide"]
			flight._arrow(on.call(mid), (on.call(mid + way) - on.call(mid)).angle(), 46.0 + minf(way.length() * 14.0, 60.0), Style.GOOD if r["closing"] <= f.TOUCH and absf(r["slide"]) <= f.slip() else Style.BAD, "%.1f m/s" % r["speed"])
	W.player_sign(flight, on.call(mid - Vector2.from_angle(f.ang) * (f.length * 0.5 + 2.0)), 7.0, view.player)


## Die Stelle am Rand vor der Nase mit dem Kegel, in den die Nase zeigen muss. Der Flugcomputer zeigt auch, wohin das Schiff treibt.
func _draw_way(ship: Ship, f: Asteroid.Flight, on: Callable, tone: Color) -> void:
	var a := f.tip().angle() - f.turn
	var out := f.rock.normal(a).rotated(f.turn)
	var rim := Vector2.from_angle(a + f.turn) * f.rock.edge(a)
	for side in [-1.0, 1.0]:
		flight.draw_dashed_line(on.call(rim), on.call(rim + out.rotated(side * deg_to_rad(f.LEAN)) * 12.0), Color(tone, 0.6), 1.5, 8.0)
	flight.draw_circle(on.call(rim), 5.0, Style.BACK)
	flight.draw_circle(on.call(rim), 3.5, tone)
	if (ship.computer_level() >= 3 or view.pilot == "bo") and ship.outcome == "":
		for k in range(1, 9):
			flight.draw_circle(on.call(Vector2(f.x, f.y) + Vector2(f.vx, f.vy) * k * 1.5), 2.2, Color(Style.TEXT, 0.8 - 0.07 * k))


## Zwei Klammern an der Nase, offen im Anflug, geschlossen am Asteroiden.
func _draw_clamps(tip: Vector2, ang: float, shut: bool, on: Callable, k: float, ci: CanvasItem = null) -> void:
	ci = flight if ci == null else ci
	var nose := Vector2.from_angle(ang)
	var side := nose.orthogonal()
	var root := tip - nose * 1.4
	for s: float in [-1.0, 1.0]:
		var knee := root + side * s * (1.5 if shut else 2.2) + nose * (0.6 if shut else 0.2)
		var claw := knee + nose * 1.5 - side * s * (0.7 if shut else -0.3)
		ci.draw_polyline(PackedVector2Array([on.call(root), on.call(knee), on.call(claw)]), Style.METAL, maxf(0.3 * k, 1.5))


## Das Seil vom Schiff zum Anker am Rand, durchhängend gestrichelt.
func _draw_rope(f: Asteroid.Flight, on: Callable, k: float, ci: CanvasItem) -> void:
	if not f.anchored:
		return
	var from: Vector2 = on.call(f.tip())
	var to: Vector2 = on.call(f.hook())
	if f.tip().distance_to(f.hook()) >= f.rope - 0.1:
		ci.draw_line(from, to, Style.TEXT, 2.0)
	else:
		ci.draw_dashed_line(from, to, Style.DIM, 2.0, 6.0)
	var into := f.rock.normal(f.mark).rotated(f.turn)
	for s: float in [-1.0, 1.0]:
		ci.draw_line(to, on.call(f.hook() + (into * 0.8 + into.orthogonal() * s) * 1.1), Style.METAL, maxf(0.3 * k, 2.0))
	ci.draw_circle(to, maxf(0.35 * k, 3.0), Style.METAL)


# --- Die Hälfte der zweiten Person am Anker -----------------------------------------------------

func draw_role(id: String, ship: Ship, ci: CanvasItem, area: Rect2) -> bool:
	var f := grab(ship)
	if id != Asteroid.ROLE["id"] or f == null:
		return false
	var up := _rule(ship).view_up
	var room := Rect2(area.position, area.size - Vector2(0, 66)).grow(-10.0)
	# Schiff und Asteroid passen beide hinein
	var gap := Vector2(f.x, f.y).rotated(PI / 2.0 - up)
	var big := f.rock.radius * 1.15
	var long := f.length * 0.5 + 3.0
	var least := Vector2(minf(-big, gap.x - long), minf(-big, -gap.y - long))
	var most := Vector2(maxf(big, gap.x + long), maxf(big, -gap.y + long))
	var k := minf(22.0, minf(room.size.x / (most - least).x, room.size.y / (most - least).y))
	var c := room.get_center() - (least + most) * 0.5 * k
	var on := func(p: Vector2) -> Vector2: return c + (p.rotated(PI / 2.0 - up) * Vector2(1, -1)) * k
	_draw_rock(f.rock, c, k, up - PI / 2.0 - f.turn, ci)
	_draw_heavy(f.rock, c, k, up - PI / 2.0 - f.turn, ci)
	var mid := Vector2(f.x, f.y)
	var rot := -angle_difference(up, f.ang)
	var pilot := 1 - int(view.player)
	if ship.outcome != "crash":
		Art.outline(ci, on.call(mid), rot, k, ship.segs, 0.0, Style.TEXT)
		Art.rocket(ci, on.call(mid), rot, k, ship.segs, 0.0, 0.0, Style.PLAYERS[pilot])
		_draw_clamps(f.tip(), f.ang, f.docked, on, k, ci)
		_draw_rope(f, on, k, ci)
		if not f.anchored and not f.docked:
			_draw_throw(f, on, ci)
		W.player_sign(ci, on.call(mid - Vector2.from_angle(f.ang) * (f.length * 0.5 + 2.0)), 7.0, pilot)
	_draw_rope_state(ci, Rect2(area.position.x + 16.0, area.end.y - 58.0, area.size.x - 32.0, 52.0), f)
	return true


## Wohin der Anker fliegt und wie weit das Seil reicht. Grün heißt: Er trifft.
func _draw_throw(f: Asteroid.Flight, on: Callable, ci: CanvasItem) -> void:
	var there := f.target()
	var way := Vector2.from_angle(f.ang + f.aim)
	var goal := f.tip() + way * f.LINE
	if there != INF:
		goal = Vector2.from_angle(there + f.turn) * f.rock.edge(there)
	var tone := Style.GOOD if there != INF else Style.TARGET
	ci.draw_dashed_line(on.call(f.tip()), on.call(goal), tone, 2.0, 8.0)
	ci.draw_arc(on.call(goal), 7.0, 0.0, TAU, 20, tone, 2.0)


## Was die zweite Person gerade tun kann, dazu Abstand und Seil.
func _draw_rope_state(ci: CanvasItem, box: Rect2, f: Asteroid.Flight) -> void:
	W.field(ci, box, Style.GOOD if f.anchored else Color(1, 1, 1, 0.08), 2.0 if f.anchored else 1.0)
	var gap := maxf(f.reading()["gap"], 0.0)
	var words := "Der Anker sitzt. Hol das Seil ein"
	if not f.anchored:
		words = "Daneben. Das Seil kommt zurück" if f.reload > 0.0 else "Jetzt werfen!" if f.target() != INF else "Noch zu weit weg" if gap > f.LINE else "Ziel auf den Asteroiden"
	W.text(ci, box.position + Vector2(12, 22), words, Style.MEDIUM, Style.GOOD if f.anchored or words == "Jetzt werfen!" else Style.TEXT)
	W.text(ci, box.position + Vector2(12, 42), ("Seil %.1f m, bis zum Rand %.1f m" % [f.rope, gap]) if f.anchored else "Seil reicht %d m, bis zum Rand %.1f m" % [int(f.LINE), gap], Style.SMALL, Style.DIM)


## Schiff und Asteroid als ein Körper. Der Pfeil zeigt, wohin die Nase soll, grün, sobald sie dorthin zeigt.
func _draw_tow(ship: Ship, haul: Asteroid.Load, cam: Array) -> void:
	var nose := Vector2.from_angle(ship.ang)
	var on := func(p: Vector2) -> Vector2: return at(cam, ship.x + p.x, ship.y + p.y)
	var tip := nose * haul.long(ship)
	var rock: Vector2 = on.call(tip + haul.spot.rotated(ship.ang))
	var spin := _on_screen(ship.ang + haul.lie)
	_draw_rock(haul.rock, rock, cam[4], spin)
	_draw_heavy(haul.rock, rock, cam[4], spin)
	var rot: float = -angle_difference(ship.up_angle(), ship.ang)
	var mid: Vector2 = on.call(tip * 0.5)
	Art.outline(flight, mid, rot, cam[4], ship.segs, 0.0, Style.DIM)
	Art.rocket(flight, mid, rot, cam[4], ship.segs, maxf(0.3, ship.throttle) if ship.thrust_now > 0.0 else 0.0, 0.0, view.color)
	_draw_clamps(tip, ship.ang, true, on, cam[4])
	W.player_sign(flight, on.call(tip * 0.4 + nose.orthogonal() * 3.0), 7.0, view.player)
	var next: Dictionary = _rule(ship).next_push(ship)
	if next["way"] == 0.0 or ship.skip_left > 0.0:
		return
	var way: Vector2 = Vector2(ship.vx, ship.vy).normalized() * next["way"]
	var start: Vector2 = on.call(nose * (haul.long(ship) + haul.spot.x) * 0.5)
	flight._arrow(start, (on.call(way) - on.call(Vector2.ZERO)).angle(), (haul.long(ship) + haul.spot.x + haul.rock.radius) * 0.5 * cam[4] + 4.0, Style.GOOD if absf(_rule(ship).aside(ship)) <= AIMED else Style.TARGET, "")


# --- Asteroiden greifen: Tasten und Meldungen -------------------------------------------------------

func phase(ship: Ship) -> String:
	if tow(ship) != null:
		return "schieben"
	var f := grab(ship)
	return super.phase(ship) if f == null else "gegriffen" if f.docked else "asteroid"


func help() -> Dictionary:
	return super.help().merged(KEYS)


func hint(ship: Ship, l: Dictionary) -> Array:
	if tow(ship) != null:
		return _hint_tow(ship, l)
	var f := grab(ship)
	if f == null:
		return super.hint(ship, l)
	if ship.outcome != "":
		return []
	if f.anchored and not f.docked:
		return ["", "Das Seil zieht dich mit der Drehung mit. Setz sanft auf"]
	return ["", "Die Klammern halten. Vorwärts schiebt, rückwärts lässt los"] if f.docked else ["", "Zieh mit der Drehung mit und setz sanft auf"]


## Ist gerade die falsche Stelle zum Schieben, hilft Vorspulen. Ohne Flugcomputer steht hier nur das Ziel.
func _hint_tow(ship: Ship, l: Dictionary) -> Array:
	if ship.outcome != "":
		return []
	if ship.skip_left > 0.0:
		return ["", "Vorspulen ..."]
	var stop := _rule(ship).next_stop(ship)
	if not _rule(ship).next_push(ship)["now"] and ship.can_warp() and not stop.is_empty():
		return [l["skip"], "vorspulen zu %s (%d:%02d)" % [stop[0], int(stop[1]) / 60, int(stop[1]) % 60]]
	return ["", "Bringt den Asteroiden auf die Höhe der Werft" if ship.computer_level() < 2 else ""]


## Beim Schieben ruht die Lagehilfe, und die Taste für die Fracht öffnet die Klammern.
func _input_tow(ship: Ship) -> bool:
	if view.pressed("payload"):
		_rule(ship).let_go(ship)
	elif view.pressed("skip"):
		if _rule(ship).skip(ship):
			flight.skips += 1
		elif ship.thrust_now > 0.0:
			view.toast("Zum Vorspulen erst den Schub auf 0 stellen", 5.0, Messages.ANTWORT)
	elif view.pressed("sas"):
		view.toast("Die Lagehilfe schafft den Asteroiden nicht. Lenk selbst", 5.0, Messages.ANTWORT)
	else:
		return false
	return true


## Lenken, Schieben und Schub gehen über die üblichen Eingaben, siehe flight.gd. Hier schaltet die Lagehilfe das Mitdrehen.
func input(ship: Ship) -> bool:
	if tow(ship) != null:
		return _input_tow(ship)
	var f := grab(ship)
	if f == null:
		return super.input(ship)
	if view.pressed("sas") and not f.docked:
		if ship.computer_level() >= 2:
			f.follow = not f.follow
			view.toast("Mitdrehen an: Die Nase dreht mit dem Asteroiden" if f.follow else "Mitdrehen aus", 3.0, Messages.ANTWORT)
			view.sound("click")
		else:
			view.toast("Mitdrehen kann erst der Flugcomputer Stufe 2", 5.0, Messages.ANTWORT)
	return true


func event(ship: Ship, what: String) -> bool:
	match what:
		"asteroid_near":
			flight.show_map = false
			view.toast("Der Asteroid taumelt. Setz die Nase sanft auf seinen Rand!", 7.0, Messages.ANTWORT)
			view.sound("stage")
		"asteroid_taken": view.toast("Hier ist schon jemand. Such dir einen anderen Asteroiden", 7.0)
		"asteroid_bump":
			var f := grab(ship)
			if f != null and MISSED.has(f.why):
				view.toast(MISSED[f.why], 4.0, Messages.ANTWORT)
				f.why = ""
			view.sound("click")
			Controls.rumble(view.player, 0.5, 0.7, 0.2)
		"asteroid_anchor":
			view.toast("Der Anker sitzt. Das Seil führt dich mit", 4.0, Messages.PARTNER)
			view.sound("buy")
		"asteroid_miss": view.toast("Der Anker ging daneben", 3.0, Messages.PARTNER)
		"asteroid_free": view.toast("Der Anker ist gelöst", 3.0, Messages.PARTNER)
		"asteroid_again": view.toast("Zu weit abgetrieben. Neuer Anflug.", 5.0, Messages.ANTWORT)
		"asteroid_grabbed":
			view.toast("Gegriffen! Die Klammern halten.", 6.0)
			view.sound("win")
			Controls.rumble(view.player, 0.6, 0.9, 0.4)
		"asteroid_off":
			view.toast("Losgelassen. Für einen neuen Versuch erst wegfliegen", 6.0)
			view.sound("click")
		"asteroid_tow":
			view.toast("Er hängt fest. Lenk gegen, die markierte Seite ist schwerer!", 7.0, Messages.ANTWORT)
			view.sound("stage")
		"asteroid_home":
			view.toast("Geschafft! Die Schlepper bringen ihn zur Werft.", 7.0)
			view.sound("win")
			Controls.rumble(view.player, 0.6, 0.9, 0.4)
		"asteroid_moved":
			view.toast("Losgelassen. Er kreist jetzt in %s Höhe weiter" % view.dist(Ship.TARGETS[_rule(ship).at]["r"] - Ship.RADIUS[Ship.ERDE]), 7.0)
			view.sound("click")
		"asteroid_burned":
			view.toast("Der Asteroid ist verloren: Er verglüht in der Luft", 7.0)
			view.sound("boom")
		"asteroid_gone":
			view.toast("Der Asteroid ist verloren: Er fliegt davon", 7.0)
			view.sound("click")
		_: return super.event(ship, what)
	return true


# --- Instrumente -------------------------------------------------------------------------

## Was der angepeilte Asteroid für einer ist und wie schnell das Schiff ihm gegenüber fliegt.
func rows(ship: Ship) -> Array:
	if not _rocks().has(ship.target):
		return []
	var rock: Asteroid.Rock = _rocks()[ship.target]
	var out := [["Größe", _wide(rock), Style.TEXT], ["Masse", "%s t" % _number(_facts(rock)["mass"]), Style.TEXT], ["Dreht", _turning(rock), Style.TEXT]]
	if ship.at_target_body():
		var v: float = ship.target_relative(ship.target)[5]
		out.append(["Relativ", "%s m/s" % (_number(v) if v < 99.95 else str(roundi(v))), Style.GOOD if v <= Ship.DOCK_SPEED else Style.TEXT])
	return out


func strip(ship: Ship, x0: float, col: float) -> bool:
	if tow(ship) != null:
		_strip_tow(ship, x0, col)
		return true
	var f := grab(ship)
	if f == null:
		return super.strip(ship, x0, col)
	_values(f, maxf(f.reading()["gap"], 0.0), "%s, dreht %s" % [_wide(f.rock), _turning(f.rock)], x0, col, f.TOUCH)
	return true


## Die drei Bedingungen fürs Aufsetzen. Halten die Klammern, sind sie erledigt.
func bottom(ship: Ship) -> void:
	if tow(ship) != null:
		_bottom_tow(ship, tow(ship))
		return
	var f := grab(ship)
	if f == null:
		super.bottom(ship)
		return
	if f.docked or ship.outcome != "":
		return
	var r := f.reading()
	_checks([
		["Tempo %.1f m/s" % maxf(r["closing"], 0.0), "höchstens %.1f" % f.TOUCH, r["closing"] <= f.TOUCH],
		["Rutscht %.1f m/s" % absf(r["slide"]), "höchstens %.1f" % f.slip(), absf(r["slide"]) <= f.slip()],
		["Schief %d°" % roundi(absf(r["tilt"])), "höchstens %d" % int(f.LEAN), absf(r["tilt"]) <= f.LEAN]])


## Beim Schieben zählen nur die beiden Punkte der Bahn. Grün heißt: auf der Höhe der Werft.
func _strip_tow(ship: Ship, x0: float, col: float) -> void:
	var o := ship.orbit()
	var room := Asteroid.band(ship)
	for i in 2:
		var h: float = o[1 - i]
		hud._value(x0 + i * col, ["Periapsis", "Apoapsis"][i], view.dist(h), Style.GOOD if h >= room[0] and h <= room[1] else Style.TEXT)
		W.text(hud.ci, Vector2(x0 + i * col, 67), "Ziel %d bis %d km" % [roundi(room[0] / 1000.0), roundi(room[1] / 1000.0)], Style.SMALL, Style.DIM)
	var left := ship.delta_v()
	hud._value(x0 + 2.0 * col, "Δv übrig", "%d m/s" % int(left), Style.TEXT if left > 20.0 else Style.BAD)
	W.text(hud.ci, Vector2(x0 + 2.0 * col, 67), "%s, %s t" % [_wide(tow(ship).rock), _number(tow(ship).rock.mass)], Style.SMALL, Style.DIM)


## Was beim Schieben stimmen muss. Mehr Schub als angegeben lässt sich nicht gegenlenken.
func _bottom_tow(ship: Ship, haul: Asteroid.Load) -> void:
	if ship.outcome != "" or ship.skip_left > 0.0:
		return
	var off := absf(_rule(ship).aside(ship))
	var spin := absf(rad_to_deg(haul.rate))
	var most := haul.most(ship)
	_checks([
		["Nase %d° daneben" % roundi(off), "höchstens %d" % int(AIMED), off <= AIMED],
		["Dreht %s°/s" % _number(spin), "höchstens %d" % int(Asteroid.CALM), spin <= Asteroid.CALM],
		["Schub %d %%" % roundi(ship.throttle * 100.0), "höchstens %d %%" % roundi(most * 100.0), ship.throttle <= most]])


static func _wide(rock: Asteroid.Rock) -> String:
	return "%d m" % roundi(rock.radius * 2.0)


static func _turning(rock: Asteroid.Rock) -> String:
	return "%s°/s" % _number(absf(rad_to_deg(rock.spin)))


static func _number(v: float) -> String:
	return ("%.1f" % v).replace(".", ",")
