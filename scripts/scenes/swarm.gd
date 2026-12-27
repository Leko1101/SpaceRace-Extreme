extends "res://scripts/scenes/scene.gd"
## An der Sonne: Je näher, desto mehr füllt sie das Bild. Davor ziehen die Spiegel eures Schwarms vorbei, und hinter dem Schiff liegt der
## Schatten, in dem es kühl bleibt. Die Regeln für die Hitze stehen in challenges/sun.gd, hier wird nur gezeigt.
##
## Nichts blinkt: Was sich bewegt, hängt an festen Feldern um die Sonne. Zieht es beim Vorspulen zu schnell vorbei, blendet es aus.
## Das Aufleuchten eines Spiegels hängt nur an seinem Ort im Bild und dauert Sekunden.

const Bodies = preload("res://scripts/bodies.gd")
const Rules = preload("res://scripts/challenges/sun.gd")
const Swarm = preload("res://scripts/projects/swarm.gd")
const Art = preload("res://scripts/art.gd")
const Parts = preload("res://scripts/parts.gd")
const W = preload("res://scripts/widgets.gd")

const STEPS := 48                   # Ecken über den sichtbaren Rand der Sonne
## Vom Rand nach innen: Anteil am Radius, Farbe
const DISC := [[1.0, Style.SUN_GLOW], [0.988, Style.SUN], [0.95, Style.HEAT_HOT], [0.55, Style.HEAT_HOT]]
## Vom Rand nach außen: Abstand in Radien, Deckkraft
const CORONA := [[0.0, 0.85], [0.015, 0.6], [0.06, 0.4], [0.18, 0.22], [0.42, 0.09], [0.9, 0.0]]
const GRAIN := [[0.985, 420, 0.05], [0.955, 300, 0.09], [0.905, 210, 0.13], [0.83, 150, 0.17]]      # Reihen aus Körnern: Tiefe, Zahl rundherum, Deckkraft
const ARCS := 26                    # so viele Bögen aus Glut stehen rund um den Rand
## Spiegel je Ebene, von fern nach nah: Pixel je Meter, Abstand der Felder in Pixeln, Größe eines Spiegels
const MIRRORS := [[0.012, 90.0, 5.0], [0.03, 150.0, 9.0], [0.07, 260.0, 16.0]]
const GLINT := 130.0                # so breit ist in Pixeln der Streifen, in dem ein Spiegel aufleuchtet
const OUTER := 3.2e7                # weiter draußen fliegen keine Spiegel mehr
const HELP := {"sonne": [["sas", "Lagehilfe"], ["turn", "Drehen"], ["thr", "Schub"], ["payload", "Aussetzen"], ["zoom", "Zoom"]]}
const LONG := 900.0                 # so weit reicht der Schatten nach oben, in Pixeln

var _line := 0.0                    # Bildhöhe des Sonnenrands in der Mitte
var _round := 1000.0                # Radius der Sonne im Bild


func _rules(ship: Ship) -> Rules:
	return ship.challenges["sun"]


func _here(ship: Ship) -> bool:
	return _rules(ship).near(ship)


# --- Aussetzen --------------------------------------------------------------------

## Die Frachttaste öffnet hier die Klammern, solange etwas für den Schwarm an Bord ist.
func input(ship: Ship) -> bool:
	if not _here(ship) or Rules.cargo(ship) == "" or not view.pressed("payload"):
		return false
	var problem := _rules(ship).toggle(ship)
	if problem != "":
		view.toast(problem, 5.0)
	view.sound("click")
	return true


func event(ship: Ship, what: String) -> bool:
	match what:
		"swarm_out":
			var uid: String = ship.flags["swarm_out"]
			if view.simulation:
				view.toast("Ausgesetzt, %d km über der Sonne. (Übung, zählt nicht)" % int((ship.flags["swarm_dist"] - Bodies.radius(Bodies.SONNE)) / 1000.0), 7.0)
			else:
				view.toast(view.camp.team.projects["swarm"].release(view.camp, view.player, uid, ship.flags["swarm_dist"], ship.flags["swarm_whole"]), 8.0)
			view.sound("win")
		"swarm_burned":
			view.toast("Alle Spiegel an Bord sind verbrannt", 7.0)
			view.sound("boom")
		_: return false
	return true


func phase(ship: Ship) -> String:
	return "sonne" if _here(ship) and ship.radius() < Swarm.RELEASE_FAR and ship.outcome == "" and not flight.show_map else ""


func help() -> Dictionary:
	return HELP


# --- Anzeige ----------------------------------------------------------------------

## Wohin die Hitze läuft, wenn die Lage so bleibt.
func rows(ship: Ship) -> Array:
	if not _here(ship) or ship.radius() > Rules.hot_zone() or ship.outcome != "":
		return []
	var end := Rules.goal(ship.radius(), Rules.lit(ship))
	return [["Hitze bis", "%d %%" % roundi(end * 100.0), Style.GOOD if end < Rules.SCORCH else Style.BAD]]


## Wie gut Schild oder Triebwerk das Schiff gerade abdecken, 1 = ganz.
static func cover(ship: Ship) -> float:
	return inverse_lerp(1.0, Rules.shade(ship), Rules.lit(ship))


func bottom(ship: Ship) -> void:
	_draw_release(ship)
	if not _here(ship) or ship.radius() > Rules.hot_zone() or ship.outcome != "":
		return
	var part := cover(ship)
	var col: Color = Style.BAD if ship.radius() < Rules.nearest(ship) else Style.GOOD if part > 0.9 else (Style.GOLD if part > 0.4 else Style.BAD)
	var r: Rect2 = hud._row(46.0, minf(flight.size.x - 24.0, 400.0))
	W.text(hud.ci, r.position + Vector2(12, 18), "%s %d %%" % ["Schatten vom Schild" if ship.has_shield() else "Schatten vom Triebwerk", roundi(part * 100.0)], Style.SMALL, col)
	W.text(hud.ci, r.position + Vector2(12, 18), "Sonne %d km" % int(ship.altitude() / 1000.0), Style.SMALL, Style.TEXT, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 24.0)
	W.bar(hud.ci, Rect2(r.position + Vector2(12, 27), Vector2(r.size.x - 24.0, 10)), part, col)


## Was zum Aussetzen gerade fehlt. Das Zurückdrehen in den Schatten bleibt Sache der Spieler.
func _draw_release(ship: Ship) -> void:
	var rules := _rules(ship)
	if ship.outcome != "" or ship.skip_left > 0.0 or rules.release_problem(ship) != "":
		return
	var key: String = view.labels()["payload"]
	if not rules.clamps:
		hud._prompt(key, "Aussetzen: %s" % Parts.part(Rules.cargo(ship))["name"], Style.SMALL, 30.0)
	elif rules.held > 0.0:
		hud._gauge("Nase stillhalten", rules.held / Rules.HOLD, Style.GOLD, true)
	else:
		hud._prompt(key, "Klammern offen: Nase in Flugrichtung, Schub aus", Style.SMALL, 30.0)


# --- Bild -------------------------------------------------------------------------

func draw_back(ship: Ship, cam: Array) -> void:
	if ship.body != Bodies.SONNE:
		return
	var size: Vector2 = flight.size
	var far := maxf(ship.altitude(), 0.0) / Bodies.radius(Bodies.SONNE)      # Höhe in Sonnenradien
	_line = size.y * maxf(0.45, 0.7 + 0.33 * log(maxf(far, 0.01)) / log(10.0))
	_round = size.y * 1.5 * pow(maxf(far, 0.05), -0.35)
	var strong := clampf(1.0 - 0.6 * log(maxf(far, 1.0)) / log(10.0), 0.15, 1.0)
	_draw_glow(strong)
	_draw_arcs(strong)
	_draw_disc()
	_draw_mirrors(ship)
	if ship.outcome == "" and _here(ship):
		_draw_shadow(ship, cam, strong)


func _middle() -> Vector2:
	return Vector2(flight.size.x * 0.5, _line + _round)


## Halber Winkel der Sonne, der bei diesem Radius noch im Bild liegt.
func _reach(r: float) -> float:
	return asin(minf(1.0, (flight.size.x * 0.5 + 8.0) / r))


## Ringstücke um die Mitte der Sonne, rows: [Radius, Farbe].
func _rings(rows_in: Array) -> void:
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var c := _middle()
	for k in rows_in.size():
		var r: float = rows_in[k][0]
		var wide := _reach(r)
		for i in STEPS + 1:
			var a := lerpf(-wide, wide, float(i) / STEPS)
			pts.append(c + Vector2(sin(a), -cos(a)) * r)
			cols.append(rows_in[k][1])
			if k > 0 and i > 0:
				var n := k * (STEPS + 1) + i
				idx.append_array([n - STEPS - 2, n - STEPS - 1, n, n - STEPS - 2, n, n - 1])
	RenderingServer.canvas_item_add_triangle_array(flight.get_canvas_item(), idx, pts, cols)


func _draw_glow(strong: float) -> void:
	_rings(CORONA.map(func(k: Array) -> Array: return [_round * (1.0 + k[0]), Color(Style.SUN_GLOW.lerp(Style.HEAT_COOL, k[0] * 0.8), k[1] * strong)]))


## Die Sonne selbst mit Körnern, die unter dem Schiff durchziehen. Zum Rand hin liegen sie dichter und flacher.
func _draw_disc() -> void:
	if _line > flight.size.y:
		return
	_rings(DISC.map(func(k: Array) -> Array: return [_round * k[0], k[1]]))
	var a: float = flight.world._calm(_round / Bodies.radius(Bodies.SONNE))
	if a <= 0.01:
		return
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var c := _middle()
	for row in GRAIN.size():
		var r: float = _round * GRAIN[row][0]
		var count: int = GRAIN[row][1]
		var pitch := TAU / count
		var wide := _reach(r) + pitch
		var here: float = flight.world.turn / pitch
		for i in range(floori(here - wide / pitch), ceili(here + wide / pitch) + 1):
			var h := absi(hash(Vector2i(posmod(i, count), 40 + row)))
			var angle := (i + 0.6 * ((h % 100) / 100.0 - 0.5) - here) * pitch
			var at := c + Vector2(sin(angle), -cos(angle)) * r * (1.0 + 0.012 * (((h >> 7) % 100) / 100.0 - 0.5))
			var big := Vector2(pitch * r * (0.3 + 0.16 * ((h >> 14) % 100) / 100.0), 2.0 + 3.6 * row)
			var col := Color(Style.SUN_GLOW, GRAIN[row][2] * 3.0 * a)
			var first := pts.size()
			pts.append(at)
			cols.append(col)
			for k in 8:
				pts.append(at + (Vector2.from_angle(TAU * k / 8.0) * big).rotated(angle))
				cols.append(Color(col, 0.0))
				idx.append_array([first, first + 1 + k, first + 1 + (k + 1) % 8])
	RenderingServer.canvas_item_add_triangle_array(flight.get_canvas_item(), idx, pts, cols)


## Bögen aus Glut am Rand. Sie stehen fest und atmen ganz langsam.
func _draw_arcs(strong: float) -> void:
	var a: float = strong * flight.world._calm(_round / Bodies.radius(Bodies.SONNE))
	if a <= 0.01 or _line > flight.size.y + 60.0:
		return
	var c := _middle()
	var pitch := TAU / ARCS
	var here: float = flight.world.turn / pitch
	var wide := _reach(_round) / pitch + 1.0
	for i in range(floori(here - wide), ceili(here + wide) + 1):
		var h := absi(hash(Vector2i(posmod(i, ARCS), 77)))
		var angle := (i + 0.7 * ((h % 100) / 100.0 - 0.5) - here) * pitch
		var breath := 1.0 + 0.06 * sin(flight.world.glow_time * TAU / 20.0 + h % 7)
		var big: float = _round * (0.022 + 0.03 * ((h >> 8) % 100) / 100.0)
		var tall: float = big * (0.7 + 0.9 * ((h >> 16) % 100) / 100.0) * breath
		var out := Vector2(sin(angle), -cos(angle))
		var foot := c + out * (_round - 2.0)
		var pts := PackedVector2Array()
		for k in 17:
			var t := PI * k / 16.0
			pts.append(foot + out.orthogonal() * cos(t) * big + out * sin(t) * tall)
		for layer: Array in [[9.0, 0.12], [4.5, 0.25], [1.8, 0.6]]:
			flight.draw_polyline(pts, Color(Style.FLAME, layer[1] * a), layer[0], true)


## Eure Spiegel zwischen Schiff und Sonne. Je mehr es sind, desto mehr Felder sind besetzt, im großen Schwarm sind fast alle voll.
func _draw_mirrors(ship: Ship) -> void:
	var count: int = view.camp.team.projects["swarm"].mirrors()
	var dist := ship.radius()
	if count <= 0 or dist > OUTER:
		return
	var full := clampf(0.12 + 0.11 * log(count / 10.0 + 1.0) / log(4.0), 0.0, 0.85)
	var fade := 1.0 - smoothstep(OUTER * 0.75, OUTER, dist)
	var size: Vector2 = flight.size
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	for tier in MIRRORS.size():
		var scale: float = MIRRORS[tier][0]
		var a: float = fade * flight.world._calm(scale)
		if a <= 0.01:
			continue
		var around := TAU * Bodies.radius(Bodies.SONNE) * scale
		var cells := roundi(around / MIRRORS[tier][1])
		var pitch := around / cells
		var here: float = flight.world.arc * scale / pitch
		var up: float = ship.altitude() * scale / pitch
		var wide := size.x * 0.5 / pitch + 1.0
		for j in range(floori(up - (size.y - flight.cam_y) / pitch) - 1, ceili(up + flight.cam_y / pitch) + 2):
			for i in range(floori(here - wide), ceili(here + wide) + 1):
				var h := absi(hash(Vector3i(posmod(i, cells), j, 90 + tier)))
				if (h % 1000) / 1000.0 > full:
					continue
				var at := Vector2(size.x * 0.5 + (i + 0.7 * (((h >> 4) % 100) / 100.0 - 0.5) - here) * pitch, flight.cam_y - (j + 0.7 * (((h >> 11) % 100) / 100.0 - 0.5) - up) * pitch)
				if at.y > _line - 6.0:       # vor der Sonne selbst sieht man sie nicht
					continue
				var bright := exp(-pow((at.x - size.x * (0.15 + 0.7 * ((h >> 18) % 100) / 100.0)) / GLINT, 2.0) * 2.0)
				_mirror(pts, cols, idx, at, MIRRORS[tier][2], 0.5 * (((h >> 21) % 100) / 100.0 - 0.5), bright, a)
	if not idx.is_empty():
		RenderingServer.canvas_item_add_triangle_array(flight.get_canvas_item(), idx, pts, cols)


## Ein Spiegel als schräge Fläche, an der Unterkante hell von der Sonne. bright = 1: Er wirft euch das Licht zu.
static func _mirror(pts: PackedVector2Array, cols: PackedColorArray, idx: PackedInt32Array, at: Vector2, big: float, tilt: float, bright: float, a: float) -> void:
	var first := pts.size()
	var col := Style.SCRAP_DARK.lerp(Style.HEAT_HOT, 0.15 + 0.85 * bright)
	for k: Array in [[Vector2(-0.75, -0.42), 0.75], [Vector2(1.05, -0.42), 0.75], [Vector2(0.75, 0.42), 1.0], [Vector2(-1.05, 0.42), 1.0]]:
		pts.append(at + (k[0] * big).rotated(tilt))
		cols.append(Color(col.darkened(1.0 - k[1]), a * (0.55 + 0.45 * bright)))
	idx.append_array([first, first + 1, first + 2, first, first + 2, first + 3])


## Die Ecken des Schiffs im Bild, reihum: Heck links und rechts, Nase rechts und links.
func _corners(ship: Ship, cam: Array) -> Array:
	var tall: float = Parts.total_height(ship.segs) * 0.5 * cam[4]
	var wide: float = Art.half_width(ship.segs) * cam[4]
	var rot := -angle_difference(ship.up_angle(), ship.ang)
	return [Vector2(-wide, tall), Vector2(wide, tall), Vector2(wide, -tall), Vector2(-wide, -tall)].map(func(p: Vector2) -> Vector2: return cam[5] + p.rotated(rot))


## Der Schatten hinter dem Schiff: so breit, wie es der Sonne die Seite zeigt. Weil die Sonne breit ist, wird er nach oben schmaler.
func _draw_shadow(ship: Ship, cam: Array, strong: float) -> void:
	var corners := _corners(ship, cam)
	corners.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var left: Vector2 = corners[0]
	var right: Vector2 = corners[3]
	var narrow := Vector2(clampf(LONG * Bodies.radius(Bodies.SONNE) / ship.radius() * 0.25, 0.0, (right.x - left.x) * 0.4), 0.0)
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	for k: Array in [[left, 0.0], [right, 0.0], [right - narrow, 1.0], [left + narrow, 1.0]]:
		pts.append(k[0] - Vector2(0, k[1] * LONG))
		cols.append(Color(Style.SPACE, 0.75 * strong * (1.0 - k[1])))
	flight.draw_polygon(pts, cols)


## Wo die Sonne das Schiff trifft, glüht seine Kante: im Schatten nur das Heck, sonst die ganze Seite.
func draw_front(ship: Ship, cam: Array) -> void:
	if not _here(ship) or ship.outcome != "":
		return
	var hot := clampf(Rules.goal(ship.radius(), 1.0), 0.0, 1.0)
	var corners := _corners(ship, cam)
	for i in 4:
		var a: Vector2 = corners[i]
		var b: Vector2 = corners[(i + 1) % 4]
		var facing := (a - b).normalized().orthogonal().y      # 1 = genau zur Sonne
		if facing <= 0.05:
			continue
		for layer: Array in [[12.0, 0.12], [6.0, 0.25], [2.0, 0.8]]:
			flight.draw_line(a, b, Color(Style.HEAT_HOT, layer[1] * facing * hot), layer[0], true)
