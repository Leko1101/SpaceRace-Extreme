extends "res://scripts/scenes/scene.gd"
## Der Mars im Flug: der Korridor beim Anflug, die Instrumente für die letzten Kilometer, Landeplatz und Stadt am Boden.
## Die Regeln und die Vorhersage stehen in challenges/mars.gd, hier wird nur gezeigt. Himmel, Tag und Nacht
## zeichnet world.gd nach der Tabelle in bodies.gd, hier kommen der Staub über dem Boden und die Lichter der Stadt dazu.
##
## Die Höhe des Bodens kommt aus Mars.height(), genau wie in den Regeln. d ist überall der Weg in Metern rechts vom Landeplatz.

const Mars = preload("res://scripts/projects/mars.gd")
const Rules = preload("res://scripts/challenges/mars.gd")
const Bodies = preload("res://scripts/bodies.gd")
const Views = preload("res://scripts/views/index.gd")
const Craft = preload("res://scripts/craft.gd")
const Decor = preload("res://scripts/decor.gd")
const W = preload("res://scripts/widgets.gd")
const Tex = preload("res://scripts/textures.gd")

const FLAT := 22.0                  # halbe Breite der Platte am Landeplatz
const NEAR := 30000.0               # unter dieser Höhe zählen die Instrumente für den Landeplatz
const CLOSE_BY := 10000.0           # näher steht die Richtung dabei, und erst dann zählt, wo das Schiff aufkommt
const SCALE := [-4000.0, 12000.0]   # diese Höhen zeigt der Balken für den Korridor
const DUST := [[0.06, 260.0, 60.0], [0.35, 420.0, 90.0], [1.6, 520.0, 110.0]]   # Schleier je Ebene: Pixel je Meter, Abstand und Höhe in Pixeln
const DUST_TOP := 3000.0            # so hoch liegt der Staub
const WIND := 9.0                   # so schnell zieht er nach rechts, in m/s
const HELP := {"marsstadt": [["thr", "wieder starten"], ["abort", "halten: hierbleiben"], ["zoom", "Zoom"]]}

var look := Views.of("mars")


func _city() -> Mars:
	return view.camp.team.projects["mars"]


func _rules(ship: Ship) -> Rules:
	return ship.challenges["mars"]


func _gap(ship: Ship) -> float:
	return _rules(ship).gap(ship)


# --- Meldungen ------------------------------------------------------------------

## Wer neben der Stadt steht, bleibt da und bricht nichts ab.
func leave(ship: Ship) -> String:
	return "moon" if ship.grounded and ship.flags.has("at_mars") else ""


func event(ship: Ship, what: String) -> bool:
	match what:
		"mars_down":
			var off: float = ship.flags["mars_off"]
			if view.simulation:
				view.toast("Modul abgesetzt, %d m neben dem Landeplatz. (Übung, zählt nicht)" % int(absf(off)), 7.0)
			else:
				view.toast(_city().land(view.camp, view.player, ship.flags["mars_down"], off), 8.0)
				# Die Landestation füllt schon beim Aufbau den Tank für den Rückweg
				_rules(ship).city = _city().info
				_rules(ship).refuel(ship)
			view.sound("win")
		"mars_city":
			if not ship.flags.has("mars_down"):
				view.toast("Auf dem Mars gelandet, %s neben dem Landeplatz" % view.dist(absf(_gap(ship))), 7.0)
			view.sound("stage")
		"mars_fuel":
			view.toast("Marsstadt: aufgetankt, jetzt %d m/s Δv" % int(ship.delta_v()), 6.0)
			view.sound("buy")
		_: return false
	return true


# --- Anzeige ----------------------------------------------------------------------

func phase(ship: Ship) -> String:
	return "marsstadt" if ship.grounded and ship.flags.has("at_mars") and ship.outcome == "" and not flight.show_map else ""


func help() -> Dictionary:
	return HELP


func hint(ship: Ship, _l: Dictionary) -> Array:
	return ["", "Mit Schub geht es wieder los"] if phase(ship) != "" and not view.simulation else []


static func side(d: float) -> String:
	return "links" if d < 0.0 else "rechts"


## Eine Strecke mit Richtung. Weit weg genügt die Zahl, dort zeigt der Pfeil die Richtung, und die Zeile ist schmal.
func _way(d: float, to: float) -> String:
	return "%s %s" % [view.dist(absf(d)), side(to)] if absf(d) < CLOSE_BY else view.dist(absf(d))


## Hier kommt das Schiff auf, wenn niemand mehr etwas tut. INF ohne Vorhersage.
func _miss(ship: Ship) -> float:
	var way := _rules(ship).way
	return way["off"] if way.get("end", "") == "boden" else INF


func rows(ship: Ship) -> Array:
	var d := _gap(ship)
	if d == INF or ship.clearance() > NEAR or ship.outcome != "":
		return []
	var out: Array = [["Platz", _way(d, -d), Style.GOOD if absf(d) <= Mars.CLOSE else Style.TARGET]]
	var miss := _miss(ship)
	if absf(miss) < CLOSE_BY and not ship.grounded and not (ship.flags.has("at_mars") and ship.vertical_speed() > 0.0):     # beim Start will niemand wieder aufkommen
		out.append(["Trifft", _way(miss, miss), Style.GOOD if Mars.rating(miss) >= 2 else Style.TEXT])
	if ship.in_atmosphere() and ship.clearance() >= 1500.0:
		# Wie dicht die Luft hier schon ist, verglichen mit der am Boden
		out.append(["Luft", "%d %%" % roundi(100.0 * ship.air() / Bodies.LIST[Bodies.MARS]["density"]), Style.TEXT])
	if ship.clearance() < 1500.0:
		var drift := ship.vx * sin(ship.up_angle()) - ship.vy * cos(ship.up_angle())
		out.append(["Drift", "%.1f m/s %s" % [absf(drift), side(drift)], Style.TEXT if absf(drift) < 3.0 else Style.BAD])
		var slope := rad_to_deg(ship.ground_slope())
		out.append(["Hang", "%d°" % roundi(absf(slope)), Style.TEXT if absf(slope) < 12.0 else Style.BAD])
	return out


## Beim Anflug von weit draußen: der Korridor als grünes Stück und der tiefste Punkt der eigenen Bahn als Strich.
func bottom(ship: Ship) -> void:
	if ship.body != Bodies.MARS or ship.target != "mars" or ship.grounded or ship.altitude() < Bodies.atmo(Bodies.MARS):
		return
	var band := _rules(ship).corridor
	var o := ship.orbit()
	if band.is_empty() or band[1] <= 0.0 or o[0] < Rules.ROOF or ship.vertical_speed() > 0.0:
		return
	var low: float = o[1]
	var good: bool = low >= band[0] and low <= band[1]
	var r: Rect2 = hud._row(46.0, minf(flight.size.x - 24.0, 400.0))
	var bar := Rect2(r.position + Vector2(12, 26), Vector2(r.size.x - 24.0, 10))
	var spot := func(h: float) -> float: return bar.position.x + bar.size.x * clampf(inverse_lerp(SCALE[0], SCALE[1], h), 0.0, 1.0)
	W.text(hud.ci, r.position + Vector2(12, 18), "Tiefster Punkt %s" % (view.dist(low) if low > 0.0 else "im Boden"), Style.SMALL, Style.GOOD if good else Style.BAD)
	W.text(hud.ci, r.position + Vector2(12, 18), "steil / flach", Style.SMALL, Style.DIM, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 24.0)
	hud.ci.draw_rect(bar, Color(Style.BAD, 0.35))
	hud.ci.draw_rect(Rect2(spot.call(band[0]), bar.position.y, spot.call(band[1]) - spot.call(band[0]), bar.size.y), Style.GOOD)
	var x: float = spot.call(low)
	hud.ci.draw_rect(Rect2(x - 3.5, bar.position.y - 4.0, 7.0, bar.size.y + 8.0), Style.BACK)
	hud.ci.draw_rect(Rect2(x - 1.5, bar.position.y - 3.0, 3.0, bar.size.y + 6.0), Style.TEXT)


func title(ship: Ship) -> Array:
	if ship.outcome != "moon" or ship.body != Bodies.MARS:
		return []
	return ["In der Marsstadt gelandet!" if ship.flags.has("at_mars") else "Auf dem Mars gelandet!", Style.GOOD, "haken"]


# --- Boden --------------------------------------------------------------------------

func rough(ship: Ship) -> bool:
	return absf(_gap(ship)) < Rules.TERRAIN * 1.5


func height(ship: Ship, off: float) -> float:
	var d := _gap(ship) + off
	return Mars.height(d) if absf(d) < Rules.TERRAIN else 0.0


## Nachts leuchten die Lampen am Platz und die Fenster der Stadt den Boden an, dazu die Lampe des Schiffs.
func light(ship: Ship, off: float) -> float:
	var night: float = flight.world.night
	if night <= 0.0:
		return 1.0
	var d := _gap(ship) + off
	var lit := 0.9 * (1.0 - smoothstep(FLAT, FLAT + 45.0, absf(d)))
	if _city().open():
		lit = maxf(lit, 1.0 - smoothstep(20.0, 70.0, absf(d + Mars.PAD)))
	var lamp := clampf(ship.clearance() * 0.6, 14.0, 90.0)
	lit = maxf(lit, 0.8 * (1.0 - smoothstep(lamp * 0.4, lamp, absf(off))) * (1.0 - smoothstep(150.0, 500.0, ship.clearance())))
	return 1.0 - 0.4 * night * (1.0 - lit)


## Ein Punkt über dem Landeplatz: d nach rechts, up über der glatten Kugel.
func _spot(cam: Array, d: float, up: float) -> Vector2:
	var planet := Bodies.radius(Bodies.MARS)
	var a := Mars.ANGLE - d / planet
	return at(cam, cos(a) * (planet + up), sin(a) * (planet + up))


## Staub zieht mit dem Wind über den Boden. Jeder Schleier hängt an einem festen Feld, das mit der Zeit wandert, die Ebenen folgen
## derselben Perspektive wie die Berge. Im Staubsturm sind sie dichter und alles liegt im Dunst, aber der Boden bleibt zu sehen.
func _draw_dust(ship: Ship) -> void:
	var world = flight.world
	var high: float = world.alt
	var fade: float = 1.0 - smoothstep(DUST_TOP * 0.3, DUST_TOP, high)
	if fade <= 0.0:
		return
	var tint: Color = Style.MARS_GLOW.darkened(0.6 * world.night)
	if _city().storm():
		flight.draw_rect(Rect2(Vector2.ZERO, flight.size), Color(tint, 0.32 * fade))
	for tier in DUST.size():
		var scale: float = DUST[tier][0]
		var a: float = fade * world._calm(scale) * (0.55 if _city().storm() else 0.2)
		var base: float = world.line + high * scale
		if a <= 0.01 or base > flight.size.y + 120.0:
			continue
		var pitch: float = DUST[tier][1]
		var count := roundi(TAU * world.radius * scale / pitch)
		var at: float = (world.arc - fposmod(ship.now() * WIND, TAU * world.radius)) * scale / pitch
		var reach: float = flight.size.x * 0.5 / pitch + 1.0
		for i in range(floori(at - reach), ceili(at + reach) + 1):
			var r := absi(hash(Vector2i(posmod(i, count), 500 + tier)))
			var wide: float = pitch * (0.9 + 0.7 * (r % 100) / 100.0)
			var tall: float = DUST[tier][2] * (0.5 + 0.5 * ((r >> 8) % 100) / 100.0)
			var x: float = flight.size.x * 0.5 + (i + 0.5 * ((r >> 16) % 100) / 100.0 - at) * pitch
			flight.draw_texture_rect_region(Tex.sheet(), Rect2(x - wide * 0.5, base + world._sag(clampf(x - flight.size.x * 0.5, -world.bend, world.bend)) - tall * 0.8, wide, tall), Tex.CLOUDS[(r >> 5) % 4], Color(tint, a))


## Nachts sieht man die Stadt schon aus der Umlaufbahn als Schein am Boden.
func _draw_glow(cam: Array, d: float) -> void:
	var a: float = flight.world.night
	var s: float = cam[4]
	if a <= 0.01 or _city().built().is_empty() or absf(d) > Bodies.radius(Bodies.MARS):
		return
	var p := _spot(cam, -Mars.PAD, 3.0)
	var r := maxf(9.0, 42.0 * s)
	if Rect2(Vector2.ZERO, flight.size).grow(r).has_point(p):
		flight.draw_texture_rect_region(Tex.sheet(), Rect2(p - Vector2(r, r * 0.6), Vector2(r * 2.0, r * 1.2)), Tex.DOT, Color(Style.FLAME, 0.26 * a))


func draw_back(ship: Ship, cam: Array) -> void:
	if ship.body != Bodies.MARS:
		return
	_draw_dust(ship)
	var d := _gap(ship)
	var s: float = cam[4]
	_draw_glow(cam, d)
	if absf(d) > Rules.TERRAIN or (absf(d) - 150.0) * s > flight.size.x * 0.5:
		return
	flight.draw_colored_polygon(PackedVector2Array([_spot(cam, -FLAT, 0.0), _spot(cam, FLAT, 0.0), _spot(cam, FLAT - 0.6, -0.7), _spot(cam, -FLAT + 0.6, -0.7)]), Style.PAD)
	for k: float in [-1.0, 1.0]:
		_lamp(_spot(cam, k * FLAT, 0.4), s, Style.GOLD)
		flight.draw_line(_spot(cam, k * Mars.CLOSE, 0.0), _spot(cam, k * Mars.CLOSE, 5.0), Style.METAL, maxf(1.0, 0.18 * s))
		_lamp(_spot(cam, k * Mars.CLOSE, 5.0), s, Style.GOOD)
	_draw_city(cam)
	var miss := _miss(ship)
	if absf(miss) < Rules.TERRAIN and ship.outcome == "" and not ship.grounded:
		var p := _spot(cam, miss, Mars.height(miss))
		for q: Vector2 in [Vector2(6, 6), Vector2(6, -6)]:
			flight.draw_line(p - q, p + q, Style.BACK, 5.0)
			flight.draw_line(p - q, p + q, Style.GOOD if absf(miss) <= Mars.CLOSE else Style.TARGET, 2.5)


func _lamp(p: Vector2, s: float, col: Color) -> void:
	flight.draw_circle(p, maxf(4.0, 1.1 * s), Color(col, 0.25))
	flight.draw_circle(p, maxf(1.8, 0.4 * s), col)


## Die Stadt von der Seite: je Spalte des Bauplatzes das vorderste Modul. Genau diese Kästen treffen auch die Regeln.
func _draw_city(cam: Array) -> void:
	var city := _city()
	var list := city.built()
	if list.is_empty():
		return
	var s: float = cam[4]
	var dark: Array = city.measure(list)["dark"]
	var front := {}
	for m in list:
		if not front.has(m["x"]) or m["y"] > front[m["x"]]["y"]:
			front[m["x"]] = m
	for m in front.values():
		var p := _spot(cam, (m["x"] - Mars.CORE.x) * Mars.CELL - Mars.PAD, Mars.CELL * 0.5)
		flight.draw_set_transform(p, 0.0, Vector2.ONE * s)
		look.module(flight, m["type"], Craft.PAINT[m["color"]], not m["uid"] in dark)
		flight.draw_set_transform(Vector2.ZERO)
		Decor.draw(flight, Decor.field(p, s), m, 0.0, not m["uid"] in dark)


## Pfeil zum Landeplatz, solange er nicht im Bild ist.
func draw_front(ship: Ship, cam: Array) -> void:
	var d := _gap(ship)
	if d == INF or ship.outcome != "" or ship.grounded or ship.clearance() > NEAR or absf(d) * cam[4] < flight.size.x * 0.5 - 30.0:
		return
	flight._arrow(cam[5], PI if d > 0.0 else 0.0, 185.0, Style.TARGET, view.dist(absf(d)))
