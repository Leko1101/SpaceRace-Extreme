extends "res://scripts/scenes/scene.gd"
## Der Start des Sternenschiffs: euer eigenes Schiff im Dock, auf dem Weg zum Kurs und beim Abwerfen der Tanks. Die Regeln stehen in challenges/launch.gd.
##
## Das Schiff folgt dem, was gebaut ist: Länge und Zahl der Tanks kommen aus der Herausforderung, Düsen, Kühlflächen und Wohnringe aus den Werten,
## wie im Abschied (ending.gd), und auf dem Rumpf sitzen die eingebauten Module in ihren Farben.
##
## Gezeichnet wird in Metern um die Mitte des Schiffs, x nach rechts und y nach vorn wie in launch.gd, on() macht daraus Punkte auf dem Schirm.

const Launch = preload("res://scripts/challenges/launch.gd")
const Look = preload("res://scripts/views/starship.gd")
const Craft = preload("res://scripts/craft.gd")
const Controls = preload("res://scripts/controls.gd")
const Messages = preload("res://scripts/messages.gd")
const W = preload("res://scripts/widgets.gd")

const WALL := 5.0                   # so dick ist die Wand des Docks
const FIELD := 8.0                  # Abstand der Streben und Lampen, fest am Dock
const DIAL := 20.0                  # so viele Grad zeigt die Kursanzeige nach jeder Seite
const GRADES := ["misslungen", "geschafft", "sehr gut"]

const HELP := {
	"dock": [["ok", "Klammern lösen"], ["thr", "vor, zurück"], ["turn", "drehen"], ["hold", "halten und drehen: seitlich schieben"], ["zoom", "Zoom"]],
	"dock_zu_zweit": [["turn", "drehen"], ["hold", "halten und drehen: seitlich schieben"], ["zoom", "Zoom"]],
	"kurs": [["turn", "drehen"], ["ok", "Zünden"], ["thr", "Schub mehr, weniger"], ["zoom", "Zoom"]],
	"kurs_zu_zweit": [["turn", "drehen"], ["zoom", "Zoom"]],
	"tanks": [["ok", "leeren Tank abwerfen"], ["turn", "drehen"], ["thr", "Schub mehr, weniger"], ["zoom", "Zoom"]],
	"tanks_zu_zweit": [["turn", "drehen"], ["zoom", "Zoom"]],
}

var painter := Look.new()
var plan: Array = []                # zeigt diese Module statt der gebauten, für Vorschau und Tests
var time := 0.0                     # für flackernde Flammen, steht in der Pause
var clamps := 0.0                   # 0 = Klammern zu, 1 = eingezogen
var wings := 0.0                    # Kühlflächen: 0 = eingeklappt im Dock, 1 = ausgefahren
var dock := Vector2.ZERO            # Mitte des Docks, vom Schiff aus gesehen
var way := 0.0                      # Weg beim letzten Bild
var falling: Array = []             # abgeworfene Tanks: at, speed, turn, spin, size


func begin() -> void:
	time = 0.0
	clamps = 0.0
	wings = 0.0
	dock = Vector2.ZERO
	way = 0.0
	falling.clear()


## Die Herausforderung, solange sie den Flug übernimmt, sonst null.
static func launch(ship: Ship) -> Launch:
	return ship.busy as Launch if ship != null and ship.busy is Launch else null


func owns(ship: Ship) -> bool:
	return launch(ship) != null


func step(ship: Ship, delta: float) -> void:
	var l := launch(ship)
	if l == null or not view.active or ship.outcome not in ["", "away"]:
		return
	time += delta
	clamps = move_toward(clamps, 0.0 if l.phase == "ablegen" and l.waiting else 1.0, delta * 1.2)
	wings = move_toward(wings, 0.0 if l.phase == "ablegen" else 1.0, delta * 0.5)
	if l.phase == "ablegen":
		dock = Vector2(-l.x, -l.y)
	else:
		dock -= Vector2(sin(l.head), cos(l.head)) * (l.climb - way)
	way = l.climb
	for f in falling:
		f["at"] += f["speed"] * delta
		f["turn"] += f["spin"] * delta
	falling = falling.filter(func(f: Dictionary) -> bool: return f["at"].length() < 600.0)


## Karte, Vorspulen und Nutzlast ruhen. Die Stufentaste löst, zündet und wirft ab.
func input(ship: Ship) -> bool:
	if not owns(ship):
		return false
	flight.show_map = false
	if view.pressed("ok"):
		ship.next_stage()
	return true


func event(ship: Ship, what: String) -> bool:
	var l := launch(ship)
	if l == null or not what.begins_with("launch_"):
		return false
	match what:
		"launch_free":
			view.sound("stage")
			Controls.rumble(view.player, 0.3, 0.5, 0.2)
		"launch_ignite":
			view.sound("boom")
			Controls.rumble(view.player, 0.8, 1.0, 0.6)
		"launch_bump":
			view.toast("Angestoßen! Der Rumpf hat eine Beule.", 3.0, Messages.ANTWORT)
			view.sound("click")
			Controls.rumble(view.player, 0.5, 0.7, 0.2)
		"launch_towed":
			dock.y = -l.length - Launch.MOUTH
			view.toast("Zu lange im Dock: Ein Schlepper zieht euch heraus.", 6.0, Messages.ANTWORT)
		"launch_empty": view.sound("click")
		"launch_drop":
			_let_go(l)
			view.sound("stage")
			Controls.rumble(view.player, 0.4, 0.6, 0.25)
		"launch_good", "launch_fair", "launch_bad":
			var done: String = l.scores.keys()[-1]
			view.toast("%s: %s" % [Launch.INFO[done]["name"], GRADES[l.grade(done) + 1]], 5.0)
			view.sound("buy" if l.grade(done) >= 0 else "click")
		"launch_away":
			view.sound("win")
			Controls.rumble(view.player, 0.6, 0.9, 0.5)
	return true


## Der Tank, der eben noch am Schiff hing, bleibt zurück und dreht sich zur Seite weg.
func _let_go(l: Launch) -> void:
	var spot := _tank_spot(l, l.dropped - 1)
	var out := signf(spot.x) if spot.x != 0.0 else -l.side
	falling.append({"at": spot.rotated(-l.head), "speed": Vector2(out * 5.0, -11.0).rotated(-l.head), "turn": l.head, "spin": out * 0.7, "size": _tank_size(l)})


# --- Kamera -------------------------------------------------------------------

func center(ship: Ship) -> Array:
	return [ship.x, ship.y]


## Das ganze Schiff bleibt im Bild, im Dock mit Platz bis zur Ausfahrt, danach mit Platz für den Strahl.
func aim(ship: Ship) -> Array:
	var l := launch(ship)
	if l == null:
		return []
	flight.framed = true
	var low := maxf(hud.bottom_y - 8.0, flight.FREE_TOP + 160.0)
	var room: float = low - flight.FREE_TOP
	var above := l.length * 0.5 + 10.0
	var below := l.length * 0.5 + (5.0 if l.phase == "ablegen" else 14.0)
	var s := minf(room / (above + below), flight.size.x * 0.5 / (l.width * 0.5 + Launch.GAP + WALL + 10.0)) as float
	return [s * flight.landing_zoom, flight.FREE_TOP + above * s]


# --- Bild ---------------------------------------------------------------------

func draw_ship(ship: Ship, cam: Array) -> void:
	var l := launch(ship)
	var c: Vector2 = cam[5]
	var k: float = cam[4]
	var on := func(p: Vector2) -> Vector2: return c + Vector2(p.x, -p.y).rotated(-l.look) * k
	if dock.length() * k < 4000.0:
		_draw_dock(l, on, k)
	if l.phase != "ablegen" and ship.outcome == "":
		_draw_course(l, on, k)
	for f in falling:
		var size: Vector2 = f["size"]
		flight.draw_set_transform(on.call(f["at"]), f["turn"] - l.look, Vector2.ONE * k)
		_tank(flight, Vector2.ZERO, size, 0.0, false)
		flight.draw_set_transform(Vector2.ZERO)
	var force := 0.0 if l.waiting or l.phase == "ablegen" else l.throttle
	_draw_hull(flight, l, c, l.head - l.look, k, force)
	if l.phase == "ablegen" and ship.outcome == "":
		_draw_jets(ship, l, c, l.head - l.look, k)
	W.player_sign(flight, c + Vector2(-l.width * 0.5 - Launch.GAP * 0.5, l.length * 0.5 - 4.0).rotated(l.head - l.look) * k, 7.0, view.player)


## Das Dock: zwei Wände aus Streben mit Lampen, hinten zu, vorn offen. Nah am Schiff leuchten die Lampen rot.
func _draw_dock(l: Launch, on: Callable, k: float) -> void:
	var inner := l.width * 0.5 + Launch.GAP
	var from := -l.length * 0.5 - 5.0
	var to := l.length * 0.5 + Launch.MOUTH
	var free := l.room()
	var put := func(x: float, y: float) -> Vector2: return on.call(dock + Vector2(x, y))
	var quad := func(x0: float, y0: float, x1: float, y1: float, col: Color) -> void:
		flight.draw_colored_polygon(PackedVector2Array([put.call(x0, y0), put.call(x1, y0), put.call(x1, y1), put.call(x0, y1)]), col)
	quad.call(-inner - WALL, from - WALL, inner + WALL, from, Craft.DARK)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var a := side * inner
		var b := side * (inner + WALL)
		quad.call(a, from, b, to, Craft.DARK.darkened(0.45))
		flight.draw_line(put.call(b, from), put.call(b, to), Craft.SHADE, maxf(1.5, 0.5 * k))
		flight.draw_line(put.call(a, from), put.call(a, to), Craft.HULL, maxf(2.0, 0.6 * k))
		var y := from
		var n := 0
		var close: bool = l.phase == "ablegen" and free[i] < 1.5
		while y < to - 1.0:
			var up := minf(y + FIELD, to)
			flight.draw_line(put.call(a if n % 2 == 0 else b, y), put.call(b if n % 2 == 0 else a, up), Craft.SHADE.darkened(0.25), maxf(1.0, 0.35 * k))
			flight.draw_circle(put.call(a, y + FIELD * 0.5), maxf(2.0, 0.5 * k), Style.BAD if close else Craft.LAMP)
			y = up
			n += 1
		# Leuchtfeuer an der Ausfahrt
		flight.draw_circle(put.call(a, to), maxf(3.0, 0.9 * k), Style.GOOD)
		# Klammern halten das Schiff, bis sie gelöst sind
		for spot in [-0.28, 0.2]:
			var reach := lerpf(l.width * 0.5 - 0.3, inner - 0.5, smoothstep(0.0, 1.0, clamps))
			quad.call(side * reach, spot * l.length - 1.0, a, spot * l.length + 1.0, Style.GOLD)
	# Die Mitte der Ausfahrt
	if l.phase == "ablegen":
		flight.draw_dashed_line(put.call(0.0, l.length * 0.5 - 4.0), put.call(0.0, to + 30.0), Color(Style.GOOD, 0.5), 1.5, 8.0)


## Der Kurs als grüner Keil vor dem Schiff, dazu die Linie, in die die Nase zeigt.
func _draw_course(l: Launch, on: Callable, k: float) -> void:
	var tone := _tone(l)
	var far := l.length * 0.5 + 200.0 / k
	var edge := deg_to_rad(Launch.TRUE)
	var ray := func(a: float, r: float) -> Vector2: return on.call(Vector2(sin(a), cos(a)) * r)
	flight.draw_colored_polygon(PackedVector2Array([on.call(Vector2.ZERO), ray.call(l.course - edge, far), ray.call(l.course + edge, far)]), Color(Style.GOOD, 0.16))
	for side in [-edge, edge]:
		flight.draw_line(on.call(Vector2.ZERO), ray.call(l.course + side, far), Color(Style.GOOD, 0.55), 1.5)
	flight.draw_dashed_line(ray.call(l.head, l.length * 0.5), ray.call(l.head, far), tone, 2.5, 7.0)


## Grün auf Kurs, gelb solange der Schub noch teilweise zählt, sonst rot.
static func _tone(l: Launch) -> Color:
	return Style.GOOD if absf(rad_to_deg(l.off())) <= Launch.TRUE else (Style.GOLD if l.on_course() > 0.4 else Style.BAD)


# --- Das Schiff ----------------------------------------------------------------

func _value(l: Launch, part: String) -> int:
	return int(l.status["parts"][part]["value"])


## Alles in Metern um die Mitte, die Nase nach oben. Auch die Hälfte der helfenden Person zeichnet damit.
func _draw_hull(ci: CanvasItem, l: Launch, pos: Vector2, rot: float, k: float, force: float) -> void:
	var half := l.length * 0.5
	var wide := l.width * 0.35                          # halbe Breite des Rumpfs, daneben hängen die Tanks
	var nose := l.width * 1.0
	var top := -half + nose
	var low := half - l.width * 0.4
	var engines := clampi(1 + _value(l, "antrieb") / 3, 1, 3)
	var coolers := clampi(1 + _value(l, "energie") / 3, 1, 3)
	var rings := clampi(_value(l, "passagiere") / 3, 0, 2)
	ci.draw_set_transform(pos, rot, Vector2.ONE * k)
	var bell := wide * 1.9 / engines
	for n in engines:
		var x := (n - (engines - 1) * 0.5) * bell
		if force > 0.0:
			var far := l.width * (0.7 + 1.6 * force) * (1.0 + 0.07 * sin(time * 31.0 + n * 2.0))
			ci.draw_colored_polygon(PackedVector2Array([Vector2(x - bell * 0.42, half), Vector2(x, half + far), Vector2(x + bell * 0.42, half)]), Color(Style.AIR_GLOW, 0.75))
			ci.draw_colored_polygon(PackedVector2Array([Vector2(x - bell * 0.24, half), Vector2(x, half + far * 0.5), Vector2(x + bell * 0.24, half)]), Color.WHITE)
		ci.draw_colored_polygon(PackedVector2Array([Vector2(x - bell * 0.2, low), Vector2(x + bell * 0.2, low), Vector2(x + bell * 0.45, half), Vector2(x - bell * 0.45, half)]), Style.SCRAP_DARK)
		ci.draw_line(Vector2(x - bell * 0.45, half), Vector2(x + bell * 0.45, half), Style.METAL, 0.5)
	# Kühlflächen, im Dock noch angeklappt
	var reach := lerpf(0.0, l.width * 0.75, smoothstep(0.0, 1.0, wings))
	for n in coolers if reach > 0.2 else 0:
		var y := top + 5.0 + n * 5.5
		for side in [-1.0, 1.0]:
			ci.draw_colored_polygon(PackedVector2Array([Vector2(side * wide, y), Vector2(side * (wide + reach), y + 2.0), Vector2(side * (wide + reach), y + 5.5), Vector2(side * wide, y + 4.0)]), Style.SEA_DEEP)
			ci.draw_line(Vector2(side * (wide + reach), y + 2.0), Vector2(side * (wide + reach), y + 5.5), Style.WISSEN, 0.5)
	# Tanks: Der nächste ist der, der gerade brennt
	for n in range(l.dropped, l.tanks):
		if _tank_spot(l, n).x != 0.0:
			_hang(ci, l, n)
	# Rumpf mit Licht von links
	ci.draw_rect(Rect2(-wide, top, wide * 2.0, low - top), Style.METAL)
	ci.draw_rect(Rect2(-wide, top, wide * 0.35, low - top), Style.METAL.lightened(0.35))
	ci.draw_rect(Rect2(wide * 0.55, top, wide * 0.45, low - top), Style.METAL.darkened(0.35))
	ci.draw_colored_polygon(PackedVector2Array([Vector2(-wide, top), Vector2(-wide * 0.8, top - nose * 0.45), Vector2(-wide * 0.3, top - nose * 0.9), Vector2(0, -half),
		Vector2(wide * 0.3, top - nose * 0.9), Vector2(wide * 0.8, top - nose * 0.45), Vector2(wide, top)]), Style.METAL.lightened(0.12))
	ci.draw_colored_polygon(PackedVector2Array([Vector2(-wide * 0.5, top - nose * 0.3), Vector2(-wide * 0.25, top - nose * 0.65), Vector2(wide * 0.25, top - nose * 0.65), Vector2(wide * 0.5, top - nose * 0.3)]), Style.AIR_GLOW)
	# Beide Farben, denn es ist euer gemeinsames Schiff
	for p in 2:
		ci.draw_rect(Rect2(-wide, low - 2.0 - p * 2.4, wide * 2.0, 1.6), Style.PLAYERS[p])
	for n in rings:
		var y := top - 0.4 + n * 2.6
		ci.draw_rect(Rect2(-l.width * 0.46, y - 0.9, l.width * 0.92, 1.8), Style.METAL.darkened(0.15))
		for x in range(-3, 4):
			ci.draw_rect(Rect2(x * l.width * 0.12 - 0.35, y - 0.35, 0.7, 0.7), Style.HEAT_HOT)
	ci.draw_set_transform(Vector2.ZERO)
	var end := low - 5.2
	if l.tanks % 2 == 1:                               # auch nach dem Abwerfen, sonst verrutschen die Module
		end = -_tank_spot(l, l.tanks - 1).y - _tank_size(l).y * 0.5 - 0.5
	_draw_modules(ci, l, pos, rot, k, wide, top + 0.8 + rings * 2.6, end)
	for n in range(l.dropped, l.tanks):
		if _tank_spot(l, n).x == 0.0:
			ci.draw_set_transform(pos, rot, Vector2.ONE * k)
			_hang(ci, l, n)
	ci.draw_set_transform(Vector2.ZERO)


## Die eingebauten Module auf dem Rumpf, vorn am Bug das vorderste. Sie werden so groß, wie Platz ist.
func _draw_modules(ci: CanvasItem, l: Launch, pos: Vector2, rot: float, k: float, wide: float, top: float, low: float) -> void:
	var list := _modules()
	if list.is_empty():
		ci.draw_set_transform(pos, rot, Vector2.ONE * k)
		for n in int((low - top) / 5.0):                # kein Bauplan bekannt: Bullaugen
			ci.draw_circle(Vector2(0, top + 2.5 + n * 5.0), 0.9, Craft.LAMP if n < _value(l, "passagiere") * 2 else Craft.DARK)
		ci.draw_set_transform(Vector2.ZERO)
		return
	var cols := 1
	var size := 0.0
	for n in range(1, 5):
		var fits := minf(wide * 1.9 / n, (low - top) / ceili(float(list.size()) / n))
		if fits > size:
			size = fits
			cols = n
	for i in list.size():
		var row := i / cols
		var many := mini(cols, list.size() - row * cols)
		var at := Vector2((i % cols - (many - 1) * 0.5) * size, top + (row + 0.5) * size)
		ci.draw_set_transform(pos + at.rotated(rot) * k, rot - PI / 2.0, Vector2.ONE * k * size / 6.0)
		painter.module(ci, list[i]["type"], Craft.PAINT[list[i]["color"]])
	ci.draw_set_transform(Vector2.ZERO)


## Was am Sternenschiff gebaut ist, von vorn nach hinten.
func _modules() -> Array:
	var home = view.camp.team.projects.get("starship")
	var out: Array = plan.duplicate()
	if out.is_empty() and home != null:
		out = home.built()
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["y"] < b["y"] if a["x"] == b["x"] else a["x"] > b["x"])
	return out


## Mitte eines Tanks: abwechselnd links und rechts. Ist die Zahl ungerade, hängt der letzte vorn auf dem Rumpf dazwischen.
static func _tank_spot(l: Launch, n: int) -> Vector2:
	var size := _tank_size(l)
	var y := -l.length * 0.5 + l.width * 0.4 + 5.5 + size.y * 0.5
	if n == l.tanks - 1 and l.tanks % 2 == 1:
		return Vector2(0, y)
	return Vector2((-1.0 if n % 2 == 0 else 1.0) * (l.width - size.x) * 0.5, y + floori(n / 2.0) * (size.y + 1.0))


static func _tank_size(l: Launch) -> Vector2:
	return Vector2(l.width * 0.15, l.length * 0.24)


func _hang(ci: CanvasItem, l: Launch, n: int) -> void:
	var spot := _tank_spot(l, n)
	var burning := l.phase == "trennen" and n == l.dropped
	_tank(ci, Vector2(spot.x, -spot.y), _tank_size(l), l.level if burning else 1.0, burning)


## Ein Tank mit Füllstand. level 0 ist leer, active hebt den hervor, der gerade brennt.
static func _tank(ci: CanvasItem, at: Vector2, size: Vector2, level: float, active: bool) -> void:
	var r := Rect2(at - size * 0.5, size)
	var cap := size.x * 0.5
	var shell := Craft.HULL
	if active:
		shell = Style.BAD if level <= 0.0 else Style.GOLD
	ci.draw_circle(r.position + Vector2(cap, cap), cap, shell)
	ci.draw_circle(r.end - Vector2(cap, cap), cap, shell)
	ci.draw_rect(Rect2(r.position + Vector2(0, cap), Vector2(size.x, size.y - 2.0 * cap)), shell)
	var room := Rect2(r.position + Vector2(size.x * 0.22, cap), Vector2(size.x * 0.56, size.y - 2.0 * cap))
	ci.draw_rect(room, Craft.DARK.darkened(0.4))
	ci.draw_rect(Rect2(room.position + Vector2(0, room.size.y * (1.0 - level)), Vector2(room.size.x, room.size.y * level)), Style.WISSEN)


## Kleine Gasstöße der Steuerdüsen, immer gegen die Richtung, in die sie schieben.
func _draw_jets(ship: Ship, l: Launch, pos: Vector2, rot: float, k: float) -> void:
	if l.waiting:
		return
	var jets: Array = []
	var gas := l._thrust(ship)
	var q := ship.turn_input
	var wide := l.width * 0.5
	if absf(gas) > 0.1:
		for side in [-1.0, 1.0]:
			jets.append([Vector2(side * wide * 0.6, signf(gas) * l.length * (0.5 if gas > 0.0 else 0.36)), Vector2(0, signf(gas))])
	if absf(q) > 0.1:
		var way_out := -signf(q)
		jets.append([Vector2(way_out * wide, -l.length * 0.3), Vector2(way_out, 0)])
		var back := way_out if ship.strafe else -way_out
		jets.append([Vector2(back * wide, l.length * 0.32), Vector2(back, 0)])
	for j in jets:
		var from: Vector2 = pos + j[0].rotated(rot) * k
		var to: Vector2 = pos + (j[0] + j[1] * 4.5).rotated(rot) * k
		var broad := (to - from).orthogonal() * 0.28
		flight.draw_colored_polygon(PackedVector2Array([from, to + broad, to - broad]), Color(1, 1, 1, 0.6))


# --- Anzeige -------------------------------------------------------------------

func phase(ship: Ship) -> String:
	var l := launch(ship)
	if l == null:
		return ""
	return {"ablegen": "dock", "brennen": "kurs"}.get(l.phase, "tanks") + ("_zu_zweit" if l.helped() else "")


func help() -> Dictionary:
	return HELP


## Die Taste, sobald ein Druck etwas bringt. Ohne Transferrechner steht hier auch, was sonst zu tun ist.
func hint(ship: Ship, keys: Dictionary) -> Array:
	var l := launch(ship)
	if l == null:
		return []
	if ship.outcome != "":
		return ["", ""]
	if not l.helped():
		if l.waiting and l.phase == "ablegen":
			return [keys["ok"], "Klammern lösen"]
		if l.waiting and absf(rad_to_deg(l.off())) <= Launch.TRUE:
			return [keys["ok"], "Zünden"]
		if l.phase == "trennen" and l.level <= 0.0:
			return [keys["ok"], "Leeren Tank abwerfen"]
	return ["", l.plan(ship)[0] if ship.computer_level() < 2 else ""]


## Oben je Phase drei eigene Werte.
func strip(ship: Ship, x0: float, col: float) -> bool:
	var l := launch(ship)
	if l == null:
		return false
	var r := l.reading()
	var x1 := x0 + col
	var x2 := x0 + 2.0 * col
	if l.phase == "ablegen":
		var fast: bool = r["speed"] > Launch.FAST
		hud._value(x0, "Ausfahrt", "%d %%" % int(r["way"] * 100.0))
		W.bar(hud.ci, Rect2(x0, 58, col - 16.0, 10), r["way"], Style.TEXT)
		hud._value(x1, "Tempo", "%s m/s" % Launch._number(r["speed"]), Style.BAD if fast else Style.GOOD)
		W.text(hud.ci, Vector2(x1, 67), "höchstens %d" % int(Launch.FAST), Style.SMALL, Style.BAD if fast else Style.DIM)
		var whole := clampf(1.0 - r["wear"], 0.0, 1.0)
		var tone := Style.GOOD if whole >= Launch.GOOD else (Style.GOLD if whole >= Launch.FAIR else Style.BAD)
		hud._value(x2, "Rumpf", "%d %%" % ceili(whole * 100.0), tone)
		W.bar(hud.ci, Rect2(x2, 58, col, 10), whole, tone)
		return true
	var off: float = r["off"]
	hud._value(x0, "Kurs", "%d°" % roundi(absf(off)), _tone(l))
	W.text(hud.ci, Vector2(x0, 67), "auf Kurs" if absf(off) <= Launch.TRUE else ("zu weit rechts" if off > 0.0 else "zu weit links"), Style.SMALL, Style.DIM)
	hud._value(x1, "Schub", "%d %%" % roundi(r["throttle"] * 100.0) if not l.waiting else "aus")
	W.bar(hud.ci, Rect2(x1, 58, col - 16.0, 10), 0.0 if l.waiting else r["throttle"], Style.TEXT)
	if l.phase == "brennen":
		hud._value(x2, "Haupttank", "%d %%" % ceili(r["fuel"] * 100.0))
		W.bar(hud.ci, Rect2(x2, 58, col, 10), r["fuel"], Style.WISSEN)
	else:
		hud._value(x2, "Tempo", "%d m/s" % int(r["speed"]))
		W.text(hud.ci, Vector2(x2, 67), "noch %d Tanks" % r["tanks_left"] if r["tanks_left"] != 1 else "noch 1 Tank", Style.SMALL, Style.DIM)
	return true


func bottom(ship: Ship) -> void:
	var l := launch(ship)
	if l == null or ship.outcome != "":
		return
	match l.phase:
		"ablegen": _room(l)
		"brennen": _dial(l)
		"trennen":
			_tanks(l)
			_dial(l)


## Wie viel Platz auf jeder Seite ist, dazwischen das Schiff von oben gesehen.
func _room(l: Launch) -> void:
	var r := l.reading()
	var tight := minf(r["left"], r["right"])
	var box: Rect2 = hud._row(44.0, minf(480.0, flight.size.x - 2.0 * Style.GAP), Style.BAD if tight < 1.5 else Color(1, 1, 1, 0.08), 2.0 if tight < 1.5 else 1.0)
	var mid := box.get_center()
	for i in 2:
		var free: float = r[["left", "right"][i]]
		var s := "frei" if free == INF else "%s m" % Launch._number(free)
		var tone := Style.BAD if free < 1.5 else (Style.GOLD if free < 3.0 else Style.GOOD)
		var x := box.position.x + 12.0 if i == 0 else box.end.x - 112.0
		var side := HORIZONTAL_ALIGNMENT_LEFT if i == 0 else HORIZONTAL_ALIGNMENT_RIGHT
		W.text(hud.ci, Vector2(x, box.position.y + 17.0), ["Platz links", "Platz rechts"][i], Style.SMALL, Style.DIM, side, 100.0)
		W.text(hud.ci, Vector2(x, box.position.y + 37.0), s, Style.MEDIUM, tone, side, 100.0)
	var span := box.size.x * 0.5 - 130.0
	for side in [-1.0, 1.0]:
		hud.ci.draw_rect(Rect2(mid.x + side * span - 2.0, box.position.y + 7.0, 4.0, 30.0), Craft.SHADE)
	var lean := 0.0 if tight == INF else (clampf(r["left"], 0.0, 2.0 * Launch.GAP) - clampf(r["right"], 0.0, 2.0 * Launch.GAP)) * 0.5 / Launch.GAP
	var at := Vector2(mid.x + lean * (span - 16.0), mid.y)
	hud.ci.draw_dashed_line(Vector2(mid.x, box.position.y + 6.0), Vector2(mid.x, box.end.y - 6.0), Color(Style.GOOD, 0.6), 1.5, 4.0)
	hud.ci.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -13), at + Vector2(9, -2), at + Vector2(9, 12), at + Vector2(-9, 12), at + Vector2(-9, -2)]), Style.METAL)


## Kursanzeige: grün ist der Bereich, in dem der Schub ganz zählt. Der Zeiger ist die Nase, der Kurs steht in der Mitte.
func _dial(l: Launch) -> void:
	var tone := _tone(l)
	var box: Rect2 = hud._row(38.0, minf(480.0, flight.size.x - 2.0 * Style.GAP), tone, 1.5)
	var mid := box.get_center()
	var per := (box.size.x * 0.5 - 18.0) / DIAL
	hud.ci.draw_rect(Rect2(mid.x - DIAL * per, mid.y - 4.0, 2.0 * DIAL * per, 8.0), Color(1, 1, 1, 0.16))
	hud.ci.draw_rect(Rect2(mid.x - Launch.TRUE * per, mid.y - 4.0, 2.0 * Launch.TRUE * per, 8.0), Style.GOOD)
	for d in range(-20, 21, 5):
		hud.ci.draw_line(Vector2(mid.x + d * per, mid.y + 7.0), Vector2(mid.x + d * per, mid.y + 12.0), Style.DIM, 1.5)
	var off := rad_to_deg(l.off())
	var x := mid.x + clampf(off, -DIAL, DIAL) * per
	hud.ci.draw_colored_polygon(PackedVector2Array([Vector2(x, mid.y + 5.0), Vector2(x - 8.0, mid.y - 13.0), Vector2(x + 8.0, mid.y - 13.0)]), Style.TEXT if absf(off) <= Launch.TRUE else tone)


## Alle Tanks nebeneinander: abgeworfene durchgestrichen, der brennende mit Füllstand, danach die vollen.
func _tanks(l: Launch) -> void:
	var r := l.reading()
	var empty := l.level <= 0.0
	var box: Rect2 = hud._row(34.0, minf(480.0, flight.size.x - 2.0 * Style.GAP), Style.BAD if empty else Color(1, 1, 1, 0.08), 2.0 if empty else 1.0)
	W.text(hud.ci, box.position + Vector2(12, 22), "Leer! Reißt ab in %d s" % ceili(r["tear"]) if empty else "Tank %d von %d" % [l.dropped + 1, l.tanks], Style.SMALL, Style.BAD if empty else Style.TEXT)
	_cells(hud.ci, l, Rect2(box.position + Vector2(190, 10), Vector2(box.size.x - 202.0, 14)))


static func _cells(ci: CanvasItem, l: Launch, area: Rect2) -> void:
	var one := (area.size.x - 6.0 * (l.tanks - 1)) / l.tanks
	for n in l.tanks:
		var c := Rect2(area.position + Vector2(n * (one + 6.0), 0), Vector2(one, area.size.y))
		if n < l.dropped:
			ci.draw_rect(c, Style.DIVIDER, false, 1.5)
			ci.draw_line(c.position, c.end, Style.DIVIDER, 1.5)
			continue
		var burning := n == l.dropped and l.phase == "trennen"
		W.bar(ci, c, l.level if burning else 1.0, Style.GOLD if burning else Style.WISSEN)
		if burning:
			ci.draw_rect(c.grow(1.5), Style.BAD if l.level <= 0.0 else Style.GOLD, false, 1.5)


## Auch wer den Flug vorher beendet, hält das Schiff nicht auf.
func title(ship: Ship) -> Array:
	return ["Das Sternenschiff ist unterwegs!", Style.GOLD, "haken"] if owns(ship) and ship.outcome in ["away", "abort"] else []


func portrait(ship: Ship, ci: CanvasItem, area: Rect2) -> void:
	var l := launch(ship)
	if l == null:
		return
	wings = 1.0
	var k := minf((area.size.y - 20.0) / (l.length + l.width * 1.6), area.size.x / (l.width * 2.4))
	_draw_hull(ci, l, area.get_center() - Vector2(0, l.width * 0.7 * k), 0.0, k, 0.7)


# --- Zu zweit ------------------------------------------------------------------

## Die helfende Person sieht das Schiff von außen und daneben ihr Pult: Schub, Tanks und den Hebel für die Energie.
func draw_role(id: String, ship: Ship, ci: CanvasItem, area: Rect2) -> bool:
	var l := launch(ship)
	if id != "antrieb" or l == null:
		return false
	var r := l.reading()
	var left := Rect2(area.position, Vector2(area.size.x * 0.4, area.size.y))
	var k := minf((left.size.y - 60.0) / (l.length + l.width * 1.6), left.size.x * 0.8 / (l.width * 2.2))
	time = Time.get_ticks_msec() * 0.001 if view.active else time
	wings = 0.0 if l.phase == "ablegen" else 1.0
	var c := left.get_center() - Vector2(0, l.width * 0.7 * k)
	var tilt := 0.0 if l.phase == "ablegen" else l.off()
	if l.phase != "ablegen":
		var edge := deg_to_rad(Launch.TRUE)
		var far := l.length * 0.5 * k + 26.0
		ci.draw_colored_polygon(PackedVector2Array([c, c + Vector2(-sin(edge), -cos(edge)) * far, c + Vector2(sin(edge), -cos(edge)) * far]), Color(Style.GOOD, 0.25))
	_draw_hull(ci, l, c, tilt, k, 0.0 if l.waiting or l.phase == "ablegen" else l.throttle)
	var x := left.end.x + 8.0
	var wide := area.end.x - x - 24.0
	var y := area.position.y + 34.0
	W.text(ci, Vector2(x, y), Launch.INFO.get(l.phase, {"name": "Unterwegs"})["name"], Style.LARGE, Style.GOLD)
	y += 40.0
	if l.phase == "ablegen":
		var fast: bool = r["speed"] > Launch.FAST
		y = _line(ci, x, y, wide, "Tempo", "%s m/s" % Launch._number(r["speed"]), r["speed"] / (Launch.FAST * 1.5), Style.BAD if fast else Style.GOOD)
		var tight := minf(r["left"], r["right"])
		y = _line(ci, x, y, wide, "Platz", "frei" if tight == INF else "%s m" % Launch._number(tight), clampf(tight / Launch.GAP, 0.0, 1.0), Style.BAD if tight < 1.5 else Style.GOOD)
		y = _line(ci, x, y, wide, "Ausfahrt", "%d %%" % int(r["way"] * 100.0), r["way"], Style.TEXT)
	else:
		y = _line(ci, x, y, wide, "Kurs", "%d°" % roundi(absf(r["off"])), 1.0 - minf(1.0, absf(r["off"]) / Launch.LOST), _tone(l))
		y = _line(ci, x, y, wide, "Schub", "aus" if l.waiting else "%d %%" % roundi(r["throttle"] * 100.0), 0.0 if l.waiting else r["throttle"], Style.TEXT)
		y = _line(ci, x, y, wide, "Haupttank", "%d %%" % ceili(r["fuel"] * 100.0), r["fuel"], Style.WISSEN)
	var empty := l.phase == "trennen" and l.level <= 0.0
	W.text(ci, Vector2(x, y + 14.0), "Leer! Reißt ab in %d s" % ceili(r["tear"]) if empty else "Tanks", Style.SMALL, Style.BAD if empty else Style.DIM)
	_cells(ci, l, Rect2(x, y + 24.0, wide, 18.0))
	y += 72.0
	# Der Hebel für die Energie
	W.text(ci, Vector2(x, y), "Antrieb", Style.SMALL, Style.TEXT)
	W.text(ci, Vector2(x, y), "Steuerung", Style.SMALL, Style.TEXT, HORIZONTAL_ALIGNMENT_RIGHT, wide)
	W.text(ci, Vector2(x, y), "Energie", Style.SMALL, Style.DIM, HORIZONTAL_ALIGNMENT_CENTER, wide)
	ci.draw_rect(Rect2(x, y + 14.0, wide, 10.0), Color(1, 1, 1, 0.16))
	ci.draw_rect(Rect2(x + wide * 0.5 - 1.0, y + 9.0, 2.0, 20.0), Style.DIM)
	var at: float = x + wide * (0.5 + 0.5 * r["energy"])
	ci.draw_rect(Rect2(minf(at, x + wide * 0.5), y + 14.0, absf(at - x - wide * 0.5), 10.0), Style.GOLD)
	ci.draw_circle(Vector2(at, y + 19.0), 9.0, view.color)
	return true


## Name, Wert und Balken untereinander. Gibt zurück, wo es weitergeht.
static func _line(ci: CanvasItem, x: float, y: float, wide: float, label: String, value: String, part: float, col: Color) -> float:
	W.text(ci, Vector2(x, y), label, Style.SMALL, Style.DIM)
	W.text(ci, Vector2(x, y), value, Style.MEDIUM, col, HORIZONTAL_ALIGNMENT_RIGHT, wide)
	W.bar(ci, Rect2(x, y + 8.0, wide, 10.0), part, col)
	return y + 46.0
