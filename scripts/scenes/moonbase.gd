extends "res://scripts/scenes/scene.gd"
## Die Mondbasis im Flug: Gelände um den Landeplatz, die eigene Basis daneben, Instrumente für die letzten Meter,
## und was am Boden geht: Module abladen, Waren laden, tanken, wieder starten oder dableiben.
##
## Die Höhe des Bodens kommt aus Base.height(), genau wie in challenges/moonbase.gd. So steht das Schiff auf dem, was man sieht.
## d ist überall der Weg in Metern rechts vom Landeplatz.

const Base = preload("res://scripts/projects/moonbase.gd")
const Bodies = preload("res://scripts/bodies.gd")
const Messages = preload("res://scripts/messages.gd")
const Views = preload("res://scripts/views/index.gd")
const Craft = preload("res://scripts/craft.gd")
const Decor = preload("res://scripts/decor.gd")
const W = preload("res://scripts/widgets.gd")

const FLAT := 22.0                  # halbe Breite des ebenen Landeplatzes
const FAR := 2500.0                 # dahinter ist der Boden glatt, wie in den Regeln
const CAVE := 88.0                  # so weit nach links reicht die Höhle neben dem Schacht
const JOB_LAMP := Vector2(0, 2.95)  # Lampe, wo jemand arbeitet: unten in der Mitte, zwischen den Lampen aus decor.gd und unter den Fenstern
const NEAR := 30000.0               # unter dieser Höhe zählen die Instrumente für den Landeplatz
const HELP := {"basis": [["payload", "Waren laden, tanken"], ["thr", "wieder starten"], ["abort", "halten: hierbleiben"], ["zoom", "Zoom"]]}

var look := Views.of("moonbase")


func _base() -> Base:
	return view.camp.team.base


## Weg vom Landeplatz, INF wenn es hier keinen gibt.
func _gap(ship: Ship) -> float:
	return ship.site_gap()


func _dark() -> bool:
	return _base().site == "suedpol"


# --- Tasten und Meldungen -----------------------------------------------------

func input(ship: Ship) -> bool:
	if not ship.grounded or not ship.flags.has("at_base") or ship.outcome != "":
		return false
	if not view.pressed("payload"):
		return false
	_load(ship)
	return true


## Wer neben der Basis steht, bleibt da und bricht nichts ab.
func leave(ship: Ship) -> String:
	return "moon" if ship.grounded and ship.flags.has("at_base") else ""


func _load(ship: Ship) -> void:
	if not ship.at_base():
		view.toast("Zum Laden müsst ihr näher als %d m am Landeplatz stehen" % int(Base.NEAR) if _base().open() else "Hier steht noch keine Basis", 6.0, Messages.ANTWORT)
		return
	if view.simulation:
		view.toast("Im Simulator bleiben die Waren auf dem Mond", 5.0, Messages.ANTWORT)
		return
	var seg: Dictionary = ship.bottom()
	var room: int = Base.CARRY - ship.cargo_count()
	var got: Dictionary = view.camp.load_goods(view.player, room, not seg["engines"].is_empty() and seg["fuel"] < seg["fuel_max"] * 0.99)
	ship.add_cargo(got["goods"])
	if got["fuel"]:
		ship.refuel_at_base(true)
	var what := _base().list_text(got["goods"])
	if what != "":
		view.toast("Geladen: %s. Bringt es zur Station oder heil zur Erde." % what, 7.0, Messages.ANTWORT)
		view.sound("buy")
	elif not got["fuel"]:
		view.toast("Das Schiff ist voll" if room <= 0 else "Auf dem Mond liegen gerade keine Waren", 5.0, Messages.ANTWORT)
		view.sound("click")


func event(ship: Ship, what: String) -> bool:
	match what:
		"module_down":
			if view.simulation:
				view.toast("Modul abgesetzt, %d m neben dem Landeplatz. (Übung, zählt nicht)" % int(absf(ship.flags["module_off"])), 7.0)
			else:
				view.toast(view.camp.land_module(view.player, ship.flags["module_down"], ship.flags["module_off"]), 8.0)
				# Das Basislager füllt schon beim Aufbau den Tank für den Rückweg
				ship.refuel_at_base(false)
			view.sound("win")
		"moon_base":
			if not ship.at_base() and not ship.flags.has("module_down"):
				view.toast("Gelandet, aber %s neben dem Landeplatz: zu weit zum Laden" % view.dist(absf(_gap(ship))), 7.0)
			view.sound("stage")
		"moon_fuel":
			view.toast("Mondbasis: aufgetankt, jetzt %d m/s Δv" % int(ship.delta_v()), 6.0)
			view.sound("buy")
		"goods_home":
			view.toast(view.camp.bring_home(view.player, ship.drop_cargo()), 7.0)
			view.sound("buy")
		_: return false
	return true


# --- Anzeige -------------------------------------------------------------------

func phase(ship: Ship) -> String:
	return "basis" if ship.grounded and ship.flags.has("at_base") and ship.outcome == "" and not flight.show_map else ""


func help() -> Dictionary:
	return HELP


func hint(ship: Ship, l: Dictionary) -> Array:
	if phase(ship) == "" or not ship.at_base() or view.simulation:
		return []
	var have: int = _base().goods.values().reduce(func(a: int, b: int) -> int: return a + b, 0)
	if have > 0 and ship.cargo_count() < Base.CARRY:
		return [l["payload"], "Waren laden, es liegen %d da" % have]
	return ["", "Mit Schub geht es wieder los"]


static func side(d: float) -> String:
	return "links" if d < 0.0 else "rechts"


func rows(ship: Ship) -> Array:
	var d := _gap(ship)
	if d == INF or ship.clearance() > NEAR or ship.outcome != "":
		return []
	var out: Array = [["Platz", "%s %s" % [view.dist(absf(d)), side(-d)], Style.GOOD if absf(d) <= Base.CLOSE else Style.TARGET]]
	if ship.miss != INF:
		out.append(["Trifft", "%s %s" % [view.dist(absf(ship.miss)), side(ship.miss)], Style.GOOD if Base.rating(_base().site, ship.miss) >= 2 else Style.TEXT])
	if ship.clearance() < 1500.0:
		var drift := ship.vx * sin(ship.up_angle()) - ship.vy * cos(ship.up_angle())
		out.append(["Drift", "%.1f m/s %s" % [absf(drift), side(drift)], Style.TEXT if absf(drift) < 3.0 else Style.BAD])
		var slope := rad_to_deg(ship.ground_slope())
		out.append(["Hang", "%d°" % roundi(absf(slope)), Style.TEXT if absf(slope) < 12.0 else Style.BAD])
	return out


func title(ship: Ship) -> Array:
	return ["An der Mondbasis gelandet!", Style.GOOD, "haken"] if ship.outcome == "moon" and ship.at_base() else []


# --- Boden ---------------------------------------------------------------------

func rough(ship: Ship) -> bool:
	return absf(_gap(ship)) < FAR * 1.5


func height(ship: Ship, off: float) -> float:
	var d := _gap(ship) + off
	return Base.height(_base().site, d) if absf(d) < FAR else 0.0


## Am Südpol ist es dunkel: Nur die Scheinwerfer an Platz und Basis und die Lampe des Schiffs zeigen den Hang.
func light(ship: Ship, off: float) -> float:
	if not _dark():
		return 1.0
	var d := _gap(ship) + off
	var out := 0.2 + 0.8 * (1.0 - smoothstep(FLAT, FLAT + 45.0, absf(d)))
	if _base().open():
		out = maxf(out, 0.2 + 0.65 * (1.0 - smoothstep(20.0, 60.0, absf(d + Base.PAD))))
	var lamp := clampf(ship.clearance() * 0.6, 14.0, 90.0)
	return maxf(out, 0.2 + 0.7 * (1.0 - smoothstep(lamp * 0.4, lamp, absf(off))) * (1.0 - smoothstep(150.0, 500.0, ship.clearance())))


## Ein Punkt über dem Landeplatz: d nach rechts, up über der glatten Mondkugel.
func _spot(cam: Array, d: float, up: float) -> Vector2:
	var a: float = Base.SITES[_base().site]["angle"] - d / Base.MOON
	var r := Base.MOON + up
	return at(cam, cos(a) * r, sin(a) * r)


func draw_back(ship: Ship, cam: Array) -> void:
	var d := _gap(ship)
	var s: float = cam[4]
	if absf(d) > FAR or (absf(d) - 150.0) * s > flight.size.x * 0.5:
		return
	var site := _base().site
	if site == "hoehle":
		_draw_shaft(cam)
	_draw_pad(cam, site)
	_draw_base(cam)
	if ship.miss != INF and ship.outcome == "" and not ship.grounded and absf(ship.miss) < FAR:
		var p := _spot(cam, ship.miss, Base.height(site, ship.miss))
		var tone := Style.GOOD if absf(ship.miss) <= Base.CLOSE else Style.TARGET
		for q in [Vector2(6, 6), Vector2(6, -6)]:
			flight.draw_line(p - q, p + q, Style.BACK, 5.0)
			flight.draw_line(p - q, p + q, tone, 2.5)


## Schacht und Höhle: dunkler Fels hinter dem Schiff, helle Kanten, Leuchten alle zehn Meter an beiden Wänden.
func _draw_shaft(cam: Array) -> void:
	var s: float = cam[4]
	var half := Base.PIT_HALF
	var back := Style.MARE.darkened(0.78)
	flight.draw_colored_polygon(PackedVector2Array([_spot(cam, -half - 4.0, 0.0), _spot(cam, half + 4.0, 0.0), _spot(cam, half, -Base.PIT), _spot(cam, -half, -Base.PIT)]), back)
	# Die Höhle links daneben, dort steht die Basis
	var tall := Base.CELL * 4.0
	flight.draw_colored_polygon(PackedVector2Array([_spot(cam, -CAVE + 6.0, -Base.PIT + tall), _spot(cam, -half + 0.2, -Base.PIT + tall), _spot(cam, -half + 0.2, -Base.PIT), _spot(cam, -CAVE, -Base.PIT)]), back.lightened(0.05))
	# Felsbänder an der Rückwand hängen an der Tiefe, nicht am Bild
	for i in range(1, 8):
		var y := -5.0 * i
		flight.draw_line(_spot(cam, -half - 3.4 + i * 0.5, y), _spot(cam, half + 3.4 - i * 0.5, y + 1.5 * sin(i * 2.4)), back.lightened(0.09), maxf(1.0, 0.25 * s))
	var edge := Style.MOON_GROUND.lightened(0.25)
	for k in [-1.0, 1.0]:
		var low := -Base.PIT + (tall if k < 0.0 else 0.0)
		flight.draw_line(_spot(cam, k * (half + 4.0), 0.0), _spot(cam, k * (half + 4.0 * (1.0 + low / Base.PIT)), low), edge, maxf(2.0, 0.4 * s))
		for i in 4:
			var y := -5.0 - 10.0 * i
			if y < low:
				continue
			_lamp(_spot(cam, k * (half + 4.0 * (1.0 + y / Base.PIT)), y), s, Style.BAD if k < 0.0 else Style.GOOD)
	flight.draw_line(_spot(cam, -CAVE + 6.0, -Base.PIT + tall), _spot(cam, -half, -Base.PIT + tall), edge.darkened(0.35), maxf(1.5, 0.3 * s))


func _lamp(p: Vector2, s: float, col: Color) -> void:
	flight.draw_circle(p, maxf(4.0, 1.1 * s), Color(col, 0.25))
	flight.draw_circle(p, maxf(1.8, 0.4 * s), col)


## Der Landeplatz: helle Platte auf dem ebenen Stück, Lampen an den Rändern, ein Pfosten je Seite, wo die Punktlandung aufhört.
func _draw_pad(cam: Array, site: String) -> void:
	var s: float = cam[4]
	var low := Base.height(site, 0.0)
	flight.draw_colored_polygon(PackedVector2Array([_spot(cam, -FLAT, low), _spot(cam, FLAT, low), _spot(cam, FLAT - 0.6, low - 0.7), _spot(cam, -FLAT + 0.6, low - 0.7)]), Style.PAD)
	for i in range(-2, 3):
		flight.draw_line(_spot(cam, i * 8.0 - 2.0, low - 0.1), _spot(cam, i * 8.0 + 2.0, low - 0.1), Style.GOLD, maxf(1.5, 0.25 * s))
	for k in [-1.0, 1.0]:
		_lamp(_spot(cam, k * FLAT, low + 0.4), s, Style.GOLD)
		var foot := Base.height(site, k * Base.CLOSE)
		flight.draw_line(_spot(cam, k * Base.CLOSE, foot), _spot(cam, k * Base.CLOSE, foot + 5.0), Style.METAL, maxf(1.0, 0.18 * s))
		_lamp(_spot(cam, k * Base.CLOSE, foot + 5.0), s, Style.GOOD)


## Dieselbe Basis wie im Editor. Wo jemand arbeitet, brennt eine Lampe davor.
func _draw_base(cam: Array) -> void:
	var base := _base()
	var list := base.built()
	if list.is_empty():
		return
	var s: float = cam[4]
	var floor_y := Base.height(base.site, 0.0) if base.site == "hoehle" else 0.0
	var dark: Array = base.measure(list)["dark"]
	var busy: Dictionary = base.here(view.camp.team.crew.staff(view.camp.week))
	var spot := func(m: Dictionary) -> Vector2: return _spot(cam, (m["x"] - 3) * Base.CELL - Base.PAD, floor_y + (base.core().y - m["y"] + 0.5) * Base.CELL)
	if base.site == "hoehle":
		# In der Höhle ist der Boden unter den Modulen nicht eben
		for x in Base.COLS:
			var up: int = base.core().y + 1 - Base.SITES["hoehle"]["ground"][x]
			if up > 0 and x < 3:
				var a := _spot(cam, (x - 3.5) * Base.CELL - Base.PAD, floor_y + up * Base.CELL)
				flight.draw_rect(Rect2(a, Vector2(Base.CELL, up * Base.CELL) * s), Style.MOON_GROUND.darkened(0.45))
	for m in list:
		for step in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(-1, 1)]:
			var o := Base.find_at(list, Base.cell(m) + step)
			if not o.is_empty():
				flight.draw_line(spot.call(m), spot.call(o), Craft.DARK, maxf(2.0, 1.6 * s))
	for m in list:
		var lit: bool = not m["uid"] in dark
		flight.draw_set_transform(spot.call(m), 0.0, Vector2.ONE * s)
		look.module(flight, m["type"], Craft.PAINT[m["color"]], lit)
		flight.draw_set_transform(Vector2.ZERO)
		Decor.draw(flight, Decor.field(spot.call(m), s), m, 0.0, lit)
	for m in list:
		if busy.has(m["uid"]) and not m["uid"] in dark:
			_lamp(spot.call(m) + JOB_LAMP * s, s, Craft.LAMP)


## Pfeil zum Landeplatz, solange er nicht im Bild ist.
func draw_front(ship: Ship, cam: Array) -> void:
	var d := _gap(ship)
	if d == INF or ship.outcome != "" or ship.grounded or ship.clearance() > NEAR or absf(d) * cam[4] < flight.size.x * 0.5 - 30.0:
		return
	flight._arrow(cam[5], PI if d > 0.0 else 0.0, 185.0, Style.TARGET, view.dist(absf(d)))
