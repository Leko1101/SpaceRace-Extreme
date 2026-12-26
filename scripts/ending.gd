extends RefCounted
## Das Ende der Runde: Das Sternenschiff fliegt los, und ihr seht, wie weit es kommt. Zeichnet auf main.overlay.
##
## Drei Enden gibt es: Rand des Sonnensystems, der nächste Stern, quer durch die Galaxis. Jedes ist ein Erfolg.
## Der Flug kommt an jeder Etappe vorbei, die das Schiff schafft, und hält an der letzten. Dort steht, wer an Bord ist,
## wer zu Hause winkt und was für die nächste Etappe noch gefehlt hat. Hier wird nichts gerechnet und nichts gespeichert,
## alles kommt aus departed und aboard in projects/starship.gd.
##
## So kommt es in main.gd, zwischen den letzten Wochenbericht und die Bilanz:
##   const Ending = preload("res://scripts/ending.gd")
##   var ending := Ending.new()                       und in _ready() neben summary.main: ending.main = self
##   _start(), als Erstes unter „if camp.over:“:
##       if not state in ["ende", "bilanz"] and Ending.due(camp):
##           _pause("ende")
##           ending.open()
##           return
##   _process():       "ende":
##                         ending.step(delta)
##                         if ending.press():
##                             _start()               jetzt ist state „ende“, also folgt die Bilanz
##   _draw_overlay():  "ende": ending.draw()
## press() liest die Tasten selbst, weil es weiß, wer seine seit dem Wochenbericht noch festhält. Ohne gestartetes Schiff, etwa in
## einem alten Stand, ist due() falsch und es geht wie bisher zur Bilanz. Die Töne spielt das Ende selbst, main braucht keinen.

const Campaign = preload("res://scripts/campaign.gd")
const Controls = preload("res://scripts/controls.gd")
const Crew = preload("res://scripts/crew.gd")
const Goods = preload("res://scripts/goods.gd")
const Report = preload("res://scripts/report.gd")
const Roster = preload("res://scripts/roster.gd")
const Starship = preload("res://scripts/projects/starship.gd")
const Style = preload("res://scripts/style.gd")
const Tex = preload("res://scripts/textures.gd")
const W = preload("res://scripts/widgets.gd")
const Lang = preload("res://scripts/lang.gd")

const SKIP := 1.0                   # frühestens ab hier überspringt die Taste den Flug
const READY := 1.5                  # und so lange nach der Ankunft geht es weiter
const LEAVE := 4.5                  # dann verlässt das Schiff die Erde
const LEG := 4.6                    # Zeit von einer Etappe zur nächsten
const MOVE := 1.6                   # davon ist es so lange schnell unterwegs
const ARRIVED := 2.6                # so lange steht das letzte Bild allein, dann kommt der Text
const PANEL := 170.0

const STOPS: Array[String] = ["Erde", "Rand des Sonnensystems", "Der nächste Stern", "Quer durch die Galaxis"]
const CAPTIONS: Array[String] = ["", "Vorbei an den letzten Planeten, hinaus aus dem Sonnensystem", "Viele Jahre später leuchtet eine fremde Sonne", "Und weiter, von Stern zu Stern"]
## Etappe -> Richtung -> Satz unter der Überschrift
const WORDS := {
	1: {"": "Dahinter beginnt der Raum zwischen den Sternen. So weit draußen war noch niemand."},
	2: {
		"": "Eine fremde Sonne, eine fremde Welt, und euer Schiff ist da.",
		"forschung": "Eine fremde Welt dreht sich im roten Licht, und eure Sonde funkt die ersten Bilder nach Hause.",
		"industrie": "Im roten Licht einer fremden Sonne baut euer Werftschiff schon das nächste Schiff.",
		"menschen": "Die Enkel sehen zum ersten Mal, wie eine fremde Sonne aufgeht.",
	},
	3: {
		"": "Kein Stern ist mehr zu weit. Überall erzählt man von eurem Schiff.",
		"forschung": "Eure Sonde zeichnet Karten von Welten, die noch keinen Namen haben.",
		"industrie": "An jedem Stern baut euer Werftschiff ein neues Schiff. Bald sind es Hunderte.",
		"menschen": "Überall bleiben ein paar und gründen ein neues Zuhause.",
	},
}

const MESSAGES := {
	"archiv": "Mit an Bord: das Archiv der Erde, mit Liedern, Bildern und Grüßen aus allen Ländern.",
	"platz": "Mit an Bord: eine Postkarte, unterschrieben von der ganzen Erde.",
}

var main                            # main.gd (ohne Typ wegen gegenseitigem Laden)
var time := 0.0
var stage := 1
var free: Array[bool] = [false, false]      # hat diese Person ihre Taste seit dem Öffnen losgelassen?
var boxes: Array = []               # für den Test: alle Flächen des letzten Bildes, die sich nicht überdecken dürfen

var _ship                           # projects/starship.gd dieser Runde
var _way := 0.0                     # zurückgelegter Weg, bewegt die Sterne
var _stars: Array = []              # [Ort von 0 bis 1, Tiefe]
var _balls := {}                    # Name -> Kugel mit Licht und Schatten
var _galaxy: ArrayMesh
var _jobs: Array[Callable] = []     # Bilder und Töne, je Bild wird eins berechnet, damit nichts ruckelt
var _cues: Array = []               # [Zeit, Ton], der nächste zuerst


## Gibt es in dieser Runde ein Ende zu zeigen?
static func due(camp: Campaign) -> bool:
	var ship = camp.team.projects.get("starship")
	return ship != null and not ship.departed.is_empty()


func open() -> void:
	time = 0.0
	_way = 0.0
	free = [false, false]
	_ship = main.camp.team.projects["starship"]
	stage = clampi(int(_ship.departed.get("stage", 1)), 1, Starship.LAST)
	if _stars.is_empty():
		_prepare()
	_cues = [[0.3, "ende_start"]]
	for k in range(1, stage + 1):
		_cues.append([_arrival(k) - MOVE, "ende_start"])
		if k < stage:
			_cues.append([_arrival(k), "ende_%d" % k])
	for k in stage + 2:
		_cues.append([finale() + k * 0.24, "ende_%d" % k])


## Dann steht der Text zum letzten Bild da.
func finale() -> float:
	return _arrival(stage) + ARRIVED


func _arrival(k: int) -> float:
	return LEAVE + (k - 1) * LEG + MOVE


func step(delta: float) -> void:
	time += delta
	for p in 2:
		free[p] = free[p] or not Controls.held(p, "ok")
	var speed := 0.02
	for k in range(1, stage + 1):
		var part := (time - _arrival(k) + MOVE) / MOVE
		if part > 0.0 and part < 1.0:
			speed += 1.6 * pow(sin(part * PI), 2.0)
	_way += speed * delta
	if not _jobs.is_empty():
		(_jobs.pop_front() as Callable).call()
	while not _cues.is_empty() and _cues[0][0] <= time:
		var sound: String = _cues.pop_front()[1]
		if main.sfx.sounds.has(sound):
			main.sfx.play(sound)


## Wahr, wenn es zur Bilanz weitergeht. Während des Flugs springt die Taste erst zur Ankunft.
func press() -> bool:
	if not range(2).any(func(p: int) -> bool: return free[p] and Controls.pressed(p, "ok")):
		return false
	if time < finale():
		if time > SKIP:
			time = finale()
			_cues = _cues.filter(func(c: Array) -> bool: return c[0] >= time)
		return false
	return time > finale() + READY


# --- Texte ------------------------------------------------------------------------------------

func title() -> String:
	return Starship.STAGES[stage]["name"].to_upper()


func sentence() -> String:
	return WORDS[stage].get(_ship.departed.get("kind", ""), WORDS[stage][""])


func _our() -> String:
	return Starship.PROJECTS.get(_ship.departed.get("kind", ""), {}).get("our", "Euer Sternenschiff")


## Wer mitfliegt, wie es das Schiff beim Start wusste.
func aboard() -> Array:
	return _ship.aboard.filter(func(id: String) -> bool: return Crew.PEOPLE.has(id))


func at_home() -> Array:
	return main.camp.team.crew.members.filter(func(id: String) -> bool: return Crew.PEOPLE.has(id) and not id in _ship.aboard)


## Was für die nächste Etappe gefehlt hat: [Name, erreicht, nötig]. Leer auf der letzten.
func lacking() -> Array:
	var out: Array = []
	var now: Dictionary = _ship.departed.get("status", {})
	if stage == Starship.LAST or now.is_empty():
		return out
	for k in Starship.PARTS:            # in fester Reihenfolge, ein geladener Stand hat die Teile nach dem Alphabet
		var p: Dictionary = now["parts"][k]
		if p["value"] < p["need"]:
			out.append([p["name"], p["value"], p["need"]])
	for g in Goods.KEYS:
		if now["supplies"].get(g, 0) < now["supply_need"]:
			out.append([Goods.LIST[g]["name"], now["supplies"].get(g, 0), now["supply_need"]])
	return out


# --- Zeichnen ---------------------------------------------------------------------------------

func draw() -> void:
	var ci: Control = main.overlay
	var s := ci.size
	boxes.clear()
	ci.draw_rect(Rect2(Vector2.ZERO, s), Style.SPACE)
	_draw_stars(ci, s)
	for k in stage + 1:
		var shift := _shift(k)
		if absf(shift) < 1.5:
			var at := Vector2(shift * s.x, 0)
			match k:
				0: _draw_earth(ci, s, at)
				1: _draw_edge(ci, s, at)
				2: _draw_star(ci, s, at)
				3: _draw_galaxy(ci, s)
	_draw_ship(ci, s)
	_draw_route(ci, s)
	var seen := clampf((time - finale()) / 0.6, 0.0, 1.0)
	if seen <= 0.0:
		_draw_caption(ci, s)
		if time > SKIP:
			Report.keys(ci, s.y - 44.0, "überspringen")
		return
	_draw_finale(ci, s, seen)
	if time > finale() + READY:
		Report.keys(ci, s.y - 44.0, "eure Bilanz")


## Wo eine Etappe gerade ist, in Bildbreiten: von rechts herein, 0 solange das Schiff dort ist, nach links hinaus.
func _shift(k: int) -> float:
	var out := 0.0
	if k > 0:
		out += 1.5 * pow(1.0 - clampf((time - _arrival(k) + MOVE * 0.6) / (MOVE * 0.6), 0.0, 1.0), 3.0)
	if k < stage:
		out -= 1.5 * pow(clampf((time - _arrival(k + 1) + MOVE) / (MOVE * 0.7), 0.0, 1.0), 2.0)
	return out


func _dot(ci: CanvasItem, at: Vector2, r: float, col: Color) -> void:
	ci.draw_texture_rect_region(Tex.sheet(), Rect2(at - Vector2(r, r), Vector2(r, r) * 2.0), Tex.DOT, col)


func _ball(ci: CanvasItem, what: String, at: Vector2, r: float, turn := 0.0) -> void:
	if _balls.has(what):
		ci.draw_mesh(_balls[what], null, Transform2D(turn, Vector2(r, r), 0.0, at))


func _draw_stars(ci: CanvasItem, s: Vector2) -> void:
	var fast := 0.0
	for k in range(1, stage + 1):
		fast = maxf(fast, sin(clampf((time - _arrival(k) + MOVE) / MOVE, 0.0, 1.0) * PI))
	for star in _stars:
		var depth: float = star[1]
		var at := Vector2(fposmod(star[0].x - _way * depth, 1.1) * s.x - 0.05 * s.x, star[0].y * s.y)
		var col := Color(1, 1, 1, 0.35 + 0.6 * depth).lerp(Color(Style.AIR_GLOW, 0.4 + 0.5 * depth), star[2])
		if fast > 0.05:
			ci.draw_line(at, at + Vector2(fast * depth * 170.0, 0), Color(col, col.a * 0.6), 0.8 + depth)
		_dot(ci, at, 1.5 + 2.4 * depth, col)


func _draw_earth(ci: CanvasItem, s: Vector2, at: Vector2) -> void:
	var gone := smoothstep(0.0, LEAVE, time)
	var r := lerpf(0.62, 0.34, gone) * s.y
	var c := at + Vector2(lerpf(0.10, 0.14, gone) * s.x, lerpf(0.98, 0.74, gone) * s.y)
	_dot(ci, c + Vector2(r, -r) * 0.06, r * 1.5, Color(Style.AIR_GLOW, 0.5))
	_ball(ci, "erde", c, r, time * 0.01)
	var moon := at + Vector2(lerpf(0.93, 0.80, gone) * s.x, lerpf(0.10, 0.27, gone) * s.y)
	_ball(ci, "mond", moon, lerpf(0.05, 0.07, gone) * s.y)


func _draw_edge(ci: CanvasItem, s: Vector2, at: Vector2) -> void:
	var u := time - _arrival(1)
	var sun := at + Vector2(0.09, 0.36) * s
	# Bis hierher reicht der Wind der Sonne
	for k in 48:
		for band in 2:
			var quad := PackedVector2Array()
			var cols := PackedColorArray()
			for i in 4:
				var a := lerpf(-0.75, 0.95, (k + int(i in [1, 2])) / 48.0)
				var mid: bool = (i >= 2) == (band == 0)
				var glow := 0.30 + 0.10 * sin(a * 9.0 + u * 0.8)
				quad.append(sun + Vector2.from_angle(a) * s.x * (0.73 + 0.008 * sin(a * 6.0 - u * 0.5) + (0.0 if mid else (-0.05 if band == 0 else 0.02))))
				cols.append(Color(Style.AIR_GLOW, glow if mid else 0.0))
			ci.draw_primitive(quad, cols, PackedVector2Array())
	for k in 4:
		var line := PackedVector2Array()
		for i in 97:
			line.append(sun + _orbit(TAU * i / 96.0) * s.x * [0.13, 0.22, 0.32, 0.42][k])
		ci.draw_polyline(line, Color(Style.DIM, 0.4), 1.2, true)
	_dot(ci, sun, 0.2 * s.y, Color(Style.SUN_GLOW, 0.55))
	_dot(ci, sun, 0.09 * s.y, Style.SUN)
	_dot(ci, sun, 0.045 * s.y, Color.WHITE)
	var places := [["gas", 0.13, 0.9, 0.020], ["ring", 0.22, 1.3, 0.026], ["blau", 0.32, -0.4, 0.018], ["blau", 0.42, 1.25, 0.022]]
	for p in places:
		var c: Vector2 = sun + _orbit(p[2] + u * 0.004) * s.x * p[1]
		var r: float = p[3] * s.y
		_ball(ci, p[0], c, r)
		if p[0] == "ring":
			ci.draw_set_transform(c, -0.35, Vector2(1.0, 0.3))
			ci.draw_arc(Vector2.ZERO, r * 1.9, -0.35, PI + 0.35, 40, Color(Style.DESERT, 0.9), r * 0.45)
			ci.draw_set_transform(Vector2.ZERO)
	# Die letzte Welt vor dem Dunkel und Brocken aus Eis
	_ball(ci, "eis", at + Vector2(0.86, 0.52) * s + Vector2(-u * 1.5, 0), 0.16 * s.y, 0.3)
	for k in 9:
		var spot := Vector2([0.62, 0.70, 0.75, 0.97, 0.94, 0.66, 0.57, 0.73, 0.98][k], [0.30, 0.63, 0.27, 0.27, 0.80, 0.55, 0.60, 0.42, 0.62][k]) * s
		_ball(ci, "brocken", at + spot + Vector2(-u * (2.0 + k % 3), 0), [5.0, 9.0, 4.0, 7.0, 11.0, 3.5, 6.0, 3.0, 4.5][k], k + u * 0.1)


## Punkt auf einer Planetenbahn, von schräg oben gesehen.
static func _orbit(a: float) -> Vector2:
	return Vector2(cos(a), sin(a) * 0.24).rotated(-0.12)


func _draw_star(ci: CanvasItem, s: Vector2, at: Vector2) -> void:
	var u := time - _arrival(2)
	var c := at + Vector2(0.93, 0.30) * s
	var r := 0.33 * s.y
	_dot(ci, c, r * 3.0, Color(Style.HEAT_COOL, 0.45))
	_dot(ci, c, r * 1.9, Color(Style.FLAME, 0.55 + 0.03 * sin(u * 1.3)))
	_ball(ci, "stern", c, r, u * 0.01)
	# Die fremde Welt liegt vor dem Stern, ihr heller Rand zeigt zu ihm
	var world := at + Vector2(0.665 * s.x - u * 1.2, 0.50 * s.y)
	_dot(ci, world + Vector2(9, -6), 0.155 * s.y, Color(Style.MARS_GLOW, 0.4))
	_ball(ci, "welt", world, 0.115 * s.y, 0.0)
	_ball(ci, "brocken", world + Vector2(-0.082 * s.x, -0.14 * s.y), 0.016 * s.y)


func _draw_galaxy(ci: CanvasItem, s: Vector2) -> void:
	var seen := smoothstep(_arrival(3) - MOVE * 0.5, _arrival(3) + 0.4, time)
	if _galaxy == null or seen <= 0.0:
		return
	var u := time - _arrival(3)
	var size := s.x * 0.42 * lerpf(1.7, 1.0, seen)
	var center := Vector2(0.60, 0.455) * s
	var place := Transform2D(-0.16, center) * Transform2D(Vector2(size, 0), Vector2(0, size * 0.42), Vector2.ZERO) * Transform2D(u * 0.004, Vector2.ZERO)
	_dot(ci, center, size * 0.42, Color(Style.SUN, 0.35 * seen))
	ci.draw_mesh(_galaxy, Tex.sheet(), place, Color(1, 1, 1, seen))
	# Der Weg eures Schiffs wächst quer über die Scheibe
	var done := smoothstep(0.3, ARRIVED + 1.5, u)
	if done <= 0.0:
		return
	var pts := PackedVector2Array()
	for k in 61:
		var part := k / 60.0 * done
		pts.append(place * Vector2(lerpf(-0.50, 0.74, part), 0.36 - 0.70 * part + 0.26 * sin(part * PI)))
	ci.draw_polyline(pts, Color(Style.GOLD, 0.25), 7.0, true)
	ci.draw_polyline(pts, Style.GOLD, 2.5, true)
	ci.draw_circle(pts[0], 5.0, Style.GOLD, true, -1.0, true)
	ci.draw_arc(pts[0], 10.0, 0, TAU, 32, Color(Style.GOLD, 0.7), 1.5, true)
	W.plate(ci, pts[0] + Vector2(-38, -40), "Zuhause")
	_dot(ci, pts[-1], 20.0 + 3.0 * sin(u * 4.0), Style.GOLD)
	_dot(ci, pts[-1], 8.0, Color.WHITE)


# --- Das Schiff -------------------------------------------------------------------------------

func _draw_ship(ci: CanvasItem, s: Vector2) -> void:
	var up := smoothstep(0.0, LEAVE, time)
	var at := Vector2(lerpf(0.20, 0.34, up), lerpf(0.60, 0.44, up)) * s
	var turn := lerpf(-0.5, -0.05, up)
	var size := lerpf(0.35, 1.0, up)
	if stage == 3:
		# vor der Galaxis rückt es an den Rand und macht dem Weg Platz
		var aside := smoothstep(_arrival(3) - MOVE * 0.6, _arrival(3) + 0.3, time)
		at = at.lerp(Vector2(0.17, 0.33) * s, aside)
		size = lerpf(size, 0.8, aside)
	at.y += 4.0 * sin(time * 0.8)
	var fast := 0.0
	for k in range(1, stage + 1):
		fast = maxf(fast, sin(clampf((time - _arrival(k) + MOVE) / MOVE, 0.0, 1.0) * PI))
	at.x += 40.0 * fast
	ship(ci, at, size, turn, maxf(fast, 0.35 + 0.4 * (1.0 - smoothstep(LEAVE, LEAVE + 1.0, time))))


## So gut ist ein Teil, das bestimmt, wie das Schiff aussieht.
func _value(part: String) -> int:
	return int(_ship.departed.get("status", {}).get("parts", {}).get(part, {}).get("value", 1))


## Euer Schiff, die Nase zeigt nach rechts. Ein besserer Rumpf ist länger, besserer Antrieb hat mehr Triebwerke, mehr Energie mehr
## Kühlflächen, mehr Passagiere mehr Ringe und Fenster. Dazu kommt das Besondere der Richtung.
func ship(ci: CanvasItem, at: Vector2, size: float, turn: float, power: float) -> void:
	var kind: String = _ship.departed.get("kind", "")
	var segs := clampi(2 + _value("rumpf") / 2, 2, 6)
	var engines := clampi(1 + _value("antrieb") / 3, 1, 3)
	var coolers := clampi(1 + _value("energie") / 3, 1, 3)
	var rings := clampi(_value("passagiere") / 3, 0, 2)
	var long := segs * 34.0
	var back := -long * 0.5
	var front := long * 0.5
	ci.draw_set_transform(at, turn, Vector2(size, size))
	# Flammen
	for k in engines:
		var y := (k - (engines - 1) * 0.5) * 13.0
		var far := (34.0 + 80.0 * power) * (1.0 + 0.08 * sin(time * 31.0 + k * 2.0))
		_dot(ci, Vector2(back - 22, y), 22.0 + 16.0 * power, Color(Style.AIR_GLOW, 0.5))
		_shape(ci, PackedVector2Array([Vector2(back - 18, y - 5), Vector2(back - 18 - far, y), Vector2(back - 18, y + 5)]), Color(Style.AIR_GLOW, 0.75))
		_shape(ci, PackedVector2Array([Vector2(back - 18, y - 3), Vector2(back - 18 - far * 0.5, y), Vector2(back - 18, y + 3)]), Color.WHITE)
	# Kühlflächen hinter dem Rumpf
	for k in coolers:
		var x := back + 14.0 + k * 21.0
		for side in [-1.0, 1.0]:
			var fin := PackedVector2Array([Vector2(x, 0), Vector2(x + 15, 0), Vector2(x + 7, side * 50.0), Vector2(x - 8, side * 50.0)])
			_shape(ci, fin, Style.SEA_DEEP if side < 0.0 else Style.SEA_DEEP.darkened(0.3))
			for n in 3:
				var y: float = side * (22.0 + n * 9.0)
				ci.draw_line(Vector2(x - absf(y) * 0.16 + 1.0, y), Vector2(x - absf(y) * 0.16 + 14.0, y), Color(Style.AIR_GLOW, 0.5), 1.0, true)
			ci.draw_line(fin[2], fin[3], Style.WISSEN, 2.0, true)
	if kind == "industrie":
		_yard(ci, back, front)
	if kind == "menschen":
		_domes(ci, front)
	for k in rings:
		_ring(ci, front - 26.0 - k * 34.0, false)
	# Triebwerke und Rumpf
	for k in engines:
		var y := (k - (engines - 1) * 0.5) * 13.0
		_shape(ci, PackedVector2Array([Vector2(back + 2, y - 3), Vector2(back - 18, y - 6.5), Vector2(back - 18, y + 6.5), Vector2(back + 2, y + 3)]), Style.SCRAP_DARK)
		ci.draw_line(Vector2(back - 18, y - 6.5), Vector2(back - 18, y + 6.5), Style.METAL, 1.5, true)
	_box(ci, back, -17, long, 34, Style.METAL)
	_box(ci, back, -17, long, 7, Style.METAL.lightened(0.35))
	_box(ci, back, 5, long, 12, Style.METAL.darkened(0.35))
	# Bug mit der Brücke
	var nose := PackedVector2Array([Vector2(front, -17), Vector2(front + 18, -13), Vector2(front + 34, -5), Vector2(front + 38, 1), Vector2(front + 32, 8), Vector2(front + 16, 15), Vector2(front, 17)])
	_shape(ci, nose, Style.METAL.lightened(0.12))
	_shape(ci, PackedVector2Array([Vector2(front, 5), Vector2(front + 35, 5), Vector2(front + 32, 8), Vector2(front + 16, 15), Vector2(front, 17)]), Style.METAL.darkened(0.3))
	_shape(ci, PackedVector2Array([Vector2(front + 10, -10), Vector2(front + 24, -6), Vector2(front + 28, -1), Vector2(front + 10, -1)]), Style.AIR_GLOW)
	for k in range(1, segs):
		ci.draw_line(Vector2(back + k * 34.0, -17), Vector2(back + k * 34.0, 17), Color(Style.SCRAP_DARK, 0.7), 1.5, true)
	# Beide Farben, denn es ist euer gemeinsames Schiff
	_box(ci, back + 6, -17, 7, 34, Style.PLAYERS[0])
	_box(ci, back + 16, -17, 7, 34, Style.PLAYERS[1])
	var lights := mini(_value("passagiere") * 2, int((long - 34.0) / 9.0))
	for k in lights:
		ci.draw_rect(Rect2(front - 8.0 - k * 9.0, -4, 5, 4), Style.HEAT_HOT)
	for k in rings:
		_ring(ci, front - 26.0 - k * 34.0, true)
	if kind == "forschung":
		_probe(ci, front)
	ci.draw_set_transform(Vector2.ZERO)


## Wohnring um den Rumpf, erst die Hälfte dahinter, später die davor.
func _ring(ci: CanvasItem, x: float, near: bool) -> void:
	var pts := PackedVector2Array()
	for k in 25:
		var a := PI * k / 24.0 + (PI / 2.0 if near else -PI / 2.0)
		pts.append(Vector2(x + cos(a) * 11.0, sin(a) * 42.0))
	ci.draw_polyline(pts, Style.METAL if near else Style.SCRAP_DARK, 8.0, true)
	if near:
		for k in 9:
			var a := PI / 2.0 + PI * (k + 0.5 + fposmod(time * 0.4, 1.0) - 0.5) / 9.0
			ci.draw_circle(Vector2(x + cos(a) * 11.0, sin(a) * 42.0), 1.7, Style.HEAT_HOT)


## Sonde: Schüssel und Antenne
func _probe(ci: CanvasItem, front: float) -> void:
	ci.draw_line(Vector2(front - 4, -17), Vector2(front - 4, -30), Style.SCRAP_DARK, 3.0, true)
	var dish := PackedVector2Array()
	for k in 13:
		var a := PI * k / 12.0
		dish.append(Vector2(front - 4, -34) + Vector2(cos(a) * 20.0, sin(a) * 9.0).rotated(-0.5))
	_shape(ci, dish, Style.METAL.lightened(0.3))
	ci.draw_line(Vector2(front - 4, -34), Vector2(front - 13, -51), Style.METAL, 2.0, true)
	ci.draw_circle(Vector2(front - 13, -51), 3.0, Style.WISSEN)
	ci.draw_line(Vector2(front + 38, 1), Vector2(front + 62, 1), Style.METAL, 2.0, true)
	ci.draw_circle(Vector2(front + 62, 1), 2.5, Style.WISSEN if fmod(time, 1.2) < 0.6 else Style.SCRAP_DARK)


## Werftschiff: Unter dem Rumpf entsteht im Gerüst schon das nächste Schiff.
func _yard(ci: CanvasItem, back: float, front: float) -> void:
	for x in [back + 34.0, front - 8.0]:
		ci.draw_line(Vector2(x, 14), Vector2(x, 62), Style.PAD, 4.0, true)
	ci.draw_line(Vector2(back + 32, 62), Vector2(front - 6, 62), Style.PAD, 4.0, true)
	var mid := (back + front) * 0.5 + 13.0
	ci.draw_line(Vector2(mid - 2, 14), Vector2(mid - 2, 34), Style.PAD, 3.0, true)
	_box(ci, mid - 14, 33, 26, 14, Style.METAL)
	_box(ci, mid - 14, 41, 26, 6, Style.METAL.darkened(0.35))
	_shape(ci, PackedVector2Array([Vector2(mid + 12, 33), Vector2(mid + 24, 40), Vector2(mid + 12, 47)]), Style.METAL.lightened(0.12))
	if fmod(time, 0.9) < 0.5:
		_dot(ci, Vector2(mid - 14, 40), 12.0 + 3.0 * sin(time * 40.0), Style.HEAT_HOT)


## Generationenschiff: Kuppeln mit Wald auf dem Rücken
func _domes(ci: CanvasItem, front: float) -> void:
	for d in [[front - 18.0, 21.0], [front - 56.0, 15.0]]:
		var c := Vector2(d[0], -16)
		var r: float = d[1]
		_dot(ci, c, r * 1.7, Color(Style.HEAT_HOT, 0.35))
		ci.draw_circle(c, r, Style.SEA_DEEP)
		for k in 5:
			var x: float = (k - 2) * r * 0.34
			ci.draw_circle(c + Vector2(x, -r * (0.18 + 0.12 * (k % 2))), r * 0.27, Style.GRASS if k % 2 == 0 else Style.FOREST)
		ci.draw_arc(c, r, PI, TAU, 32, Style.AIR_GLOW, 1.5, true)
		ci.draw_arc(c, r * 0.78, PI * 1.12, PI * 1.4, 12, Color(1, 1, 1, 0.6), 2.0, true)


## Fläche mit geglättetem Rand, denn das Schiff steht immer etwas schräg.
static func _shape(ci: CanvasItem, pts: PackedVector2Array, col: Color) -> void:
	ci.draw_colored_polygon(pts, col)
	pts.append(pts[0])
	ci.draw_polyline(pts, col, 0.8, true)


static func _box(ci: CanvasItem, x: float, y: float, w: float, h: float, col: Color) -> void:
	_shape(ci, PackedVector2Array([Vector2(x, y), Vector2(x + w, y), Vector2(x + w, y + h), Vector2(x, y + h)]), col)


# --- Schrift ----------------------------------------------------------------------------------

## Der Weg mit allen vier Halten. Erreichte sind gold, die anderen bleiben zu sehen: Dort geht es beim nächsten Mal hin.
func _draw_route(ci: CanvasItem, s: Vector2) -> void:
	var wide := 780.0
	var x0 := (s.x - wide) * 0.5
	var y := 28.0
	var gap := wide / Starship.LAST
	var part := 0.0
	for k in range(1, stage + 1):
		part += smoothstep(0.0, 1.0, (time - _arrival(k) + MOVE) / MOVE)
	ci.draw_rect(Rect2(x0 - 100.0, 12, wide + 200.0, 52), Style.FIELD)
	ci.draw_line(Vector2(x0, y), Vector2(x0 + wide, y), Style.DIVIDER, 3.0)
	ci.draw_line(Vector2(x0, y), Vector2(x0 + part * gap, y), Style.GOLD, 3.0)
	for k in STOPS.size():
		var c := Vector2(x0 + k * gap, y)
		var there := part >= k - 0.02
		ci.draw_circle(c, 7.0, Style.GOLD if there else Style.SPACE, true, -1.0, true)
		if not there:
			ci.draw_arc(c, 7.0, 0, TAU, 24, Style.DIM, 1.5, true)
		W.text(ci, c + Vector2(-gap * 0.5, 27), STOPS[k], Style.SMALL, Style.TEXT if there else Style.DIM, HORIZONTAL_ALIGNMENT_CENTER, gap)


## Was von der Botschaft der Erde an Bord ist, je nach Antwort auf die Zwickmühle. "" wenn nie gefragt wurde.
func message() -> String:
	return MESSAGES.get(_ship.dilemma_state, "")


func _draw_caption(ci: CanvasItem, s: Vector2) -> void:
	var k := 0
	while k < stage and time > _arrival(k + 1) - MOVE * 0.5:
		k += 1
	var from := 0.4 if k == 0 else _arrival(k) - MOVE * 0.2
	var to := finale() if k == stage else _arrival(k + 1) - MOVE
	var seen := clampf(minf(time - from, to - time) / 0.4, 0.0, 1.0)
	if seen <= 0.0:
		return
	var what := CAPTIONS[k] if k > 0 else "Woche %d: %s bricht auf" % [int(_ship.departed.get("week", Campaign.WEEKS)), _our()]
	var w := W.text_width(what, Style.LARGE) + 48.0
	var r := Rect2((s.x - w) * 0.5, s.y - 122.0, w, 52)
	ci.draw_rect(r, Color(Style.FIELD, Style.FIELD.a * seen))
	W.text(ci, r.position + Vector2(0, 35), what, Style.LARGE, Color(Style.TEXT, seen), HORIZONTAL_ALIGNMENT_CENTER, w)
	boxes.append(r)


func _draw_finale(ci: Control, s: Vector2, seen: float) -> void:
	var center := HORIZONTAL_ALIGNMENT_CENTER
	W.text(ci, Vector2(0, 110), title(), 44, Color(Style.GOLD, seen), center, s.x)
	var said := sentence()
	var w := W.text_width(said, 20) + 32.0
	ci.draw_rect(Rect2((s.x - w) * 0.5, 124, w, 32), Color(Style.FIELD, Style.FIELD.a * seen))
	W.text(ci, Vector2(0, 147), said, 20, Color(Style.TEXT, seen), center, s.x)
	var also := message()
	if also != "":
		var w2 := W.text_width(also, Style.MEDIUM) + 32.0
		ci.draw_rect(Rect2((s.x - w2) * 0.5, 160, w2, 28), Color(Style.FIELD, Style.FIELD.a * seen))
		W.text(ci, Vector2(0, 180), also, Style.MEDIUM, Color(Style.GOLD, seen), center, s.x)
		boxes.append(Rect2((s.x - w2) * 0.5, 160, w2, 28))
	var wide := minf(1180.0, s.x - 40.0)
	# Das Feld schiebt sich von unten herein
	var r := Rect2((s.x - wide) * 0.5, s.y - 60.0 - PANEL + 260.0 * pow(1.0 - seen, 3.0), wide, PANEL)
	ci.draw_rect(r, Style.FIELD)
	ci.draw_rect(r, Style.DIVIDER, false, 1.0)
	var people := 330.0
	_draw_people(ci, Rect2(r.position, Vector2(people, PANEL)), "An Bord", aboard(), false)
	_draw_people(ci, Rect2(r.position + Vector2(people, 0), Vector2(people, PANEL)), "Zu Hause winken", at_home(), true)
	_draw_next(ci, Rect2(r.position + Vector2(people * 2.0, 0), Vector2(wide - people * 2.0, PANEL)))
	for k in [1, 2]:
		ci.draw_rect(Rect2(r.position + Vector2(k * people, 14), Vector2(1, PANEL - 28.0)), Style.DIVIDER)


## Gesichter mit Namen, drei in einer Reihe. Zu Hause steht ihr beide vorn und teilt euch einen Platz, so passen alle acht dazu.
func _draw_people(ci: Control, r: Rect2, head: String, who: Array, you: bool) -> void:
	W.text(ci, r.position + Vector2(18, 28), head, Style.MEDIUM, Style.GOLD)
	if who.is_empty() and not you:
		_para(ci, Rect2(r.position + Vector2(18, 44), r.size - Vector2(36, 50)), "Niemand aus eurer Besatzung. Der Bordcomputer steuert und meldet sich jeden Tag.")
		return
	var cells: Array = who.duplicate()
	if you:
		cells.push_front("")
	for k in cells.size():
		var at := r.position + Vector2(32.0 + (k % 3) * 102.0, 60.0 + (k / 3) * 38.0)
		if cells[k] == "":
			for p in 2:
				W.player_sign(ci, at + Vector2(-10.0 + p * 16.0, 0), 6.5, p)
			W.text(ci, at + Vector2(17, 5), "ihr beide", Style.SMALL)
		else:
			Roster.portrait(ci, at, 15.0, cells[k])
			W.text(ci, at + Vector2(21, 5), Crew.first_name(cells[k]), Style.SMALL)
		boxes.append(Rect2(at - Vector2(15, 15), Vector2(100, 30)))


## Was zur nächsten Etappe gefehlt hat, als Lust auf die nächste Runde und nicht als Tadel.
func _draw_next(ci: Control, r: Rect2) -> void:
	var at := r.position + Vector2(18, 28)
	var inner := r.size.x - 36.0
	if stage == Starship.LAST:
		W.text(ci, at, "Weiter geht es nicht", Style.MEDIUM, Style.GOLD)
		_para(ci, Rect2(at + Vector2(0, 16), Vector2(inner, 100)), "Das ist das größte Ziel, und ihr habt es zusammen erreicht. Ob es mit einem anderen Weg auch gelingt?")
		return
	W.text(ci, at, "Für %s hat noch gefehlt" % Starship.STAGES[stage + 1]["to"], Style.MEDIUM, Style.GOLD)
	var list := lacking()
	if list.is_empty():
		_para(ci, Rect2(at + Vector2(0, 16), Vector2(inner, 100)), "Euer nächstes Schiff kommt vielleicht noch weiter.")
		return
	var w := inner * 0.5
	var label := maxf(80.0, list.map(func(l: Array) -> float: return W.text_width(l[0], Style.SMALL)).max() + 8.0)     # „Combustible“ ist breiter als „Treibstoff“
	for k in list.size():
		var spot := at + Vector2((k % 2) * w, 30.0 + (k / 2) * 24.0)
		W.text(ci, spot, list[k][0], Style.SMALL)
		W.pips(ci, spot + Vector2(label, -10), list[k][1], list[k][2], Style.GOLD)
		W.text(ci, spot, "%d von %d" % [list[k][1], list[k][2]], Style.SMALL, Style.DIM, HORIZONTAL_ALIGNMENT_RIGHT, w - 22.0)
		boxes.append(Rect2(spot - Vector2(0, 15), Vector2(w - 22.0, 20)))
	W.text(ci, r.position + Vector2(18, r.size.y - 14.0), "Ein anderer Weg bringt andere Teile mit.", Style.SMALL, Style.DIM)


func _para(ci: Control, r: Rect2, what: String) -> void:
	what = Lang.t(what)
	var font := ThemeDB.fallback_font
	ci.draw_multiline_string(font, r.position + Vector2(0, font.get_ascent(Style.MEDIUM)), what, HORIZONTAL_ALIGNMENT_LEFT, r.size.x, Style.MEDIUM, -1, Style.TEXT)
	boxes.append(Rect2(r.position, font.get_multiline_string_size(what, HORIZONTAL_ALIGNMENT_LEFT, r.size.x, Style.MEDIUM)))


# --- Bilder und Töne berechnen ------------------------------------------------------------------

func _prepare() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 57
	for k in 240:
		_stars.append([Vector2(rng.randf() * 1.1, rng.randf()), pow(rng.randf(), 2.5), rng.randf() * 0.7])
	var light := Vector3(0.75, -0.45, 0.45)
	var from_sun := Vector3(-0.8, -0.2, 0.45)
	_jobs = [
		_make_ball.bind("erde", light, _earth, 2.0), _make_ball.bind("mond", light, _moon),
		_make_sound.bind("ende_start", 0.0),
		_make_ball.bind("gas", from_sun, func(p: Vector3, _n: float) -> Color: return Style.DESERT.lerp(Style.SNOW, 0.5 + 0.5 * sin(p.y * 11.0))),
		_make_ball.bind("ring", from_sun, func(p: Vector3, _n: float) -> Color: return Style.SUN.lerp(Style.STEPPE, 0.3 + 0.2 * sin(p.y * 9.0))),
		_make_ball.bind("blau", from_sun, func(p: Vector3, _n: float) -> Color: return Style.SEA.lerp(Style.AIR_GLOW, 0.4 + 0.2 * sin(p.y * 6.0))),
		_make_ball.bind("eis", from_sun, func(_p: Vector3, n: float) -> Color: return Style.SNOW.lerp(Style.MARS_FAR, smoothstep(-0.05, 0.25, n))),
		_make_ball.bind("brocken", from_sun, func(_p: Vector3, n: float) -> Color: return Style.SNOW.lerp(Style.ROCK, 0.5 + n)),
		_make_ball.bind("stern", Vector3.ZERO, _red_star, 1.6),
		_make_ball.bind("welt", Vector3(0.78, -0.5, 0.05), _far_world),
		_make_galaxy,
	]
	for k in 5:
		_jobs.append(_make_sound.bind("ende_%d" % k, [261.6, 329.6, 392.0, 523.3, 659.3][k]))


static func _earth(p: Vector3, n: float) -> Color:
	var land := Style.FOREST.lerp(Style.DESERT, smoothstep(0.1, 0.35, n))
	var c := Style.SEA_DEEP.lerp(Style.SEA, smoothstep(-0.3, 0.0, n)).lerp(land, smoothstep(0.0, 0.05, n))
	c = c.lerp(Style.SNOW, smoothstep(0.78, 0.86, absf(p.y) + n * 0.2))
	return c.lerp(Color.WHITE, 0.75 * smoothstep(0.1, 0.4, sin(p.y * 9.0 + n * 7.0) * 0.4 + n * 0.8))


static func _moon(_p: Vector3, n: float) -> Color:
	return Style.MOON.lerp(Style.MARE, smoothstep(0.0, 0.25, n))


static func _red_star(p: Vector3, n: float) -> Color:
	return Style.HEAT_COOL.lerp(Style.SUN_GLOW, clampf(p.z * 1.1 - 0.15 + n * 0.5, 0.0, 1.0)).lerp(Style.HEAT_HOT, 0.6 * smoothstep(0.55, 1.0, p.z + n * 0.4))


static func _far_world(_p: Vector3, n: float) -> Color:
	return Style.SEA.lerp(Style.STEPPE, smoothstep(0.0, 0.06, n)).lerp(Style.SNOW, 0.7 * smoothstep(-0.12, -0.35, n))


## Kugel vom Radius 1 aus Ringen. paint(Ort auf der Kugel, Rauschen) gibt die Farbe, light die Richtung zum Licht, null heißt: leuchtet selbst.
func _make_ball(what: String, light: Vector3, paint: Callable, fine := 1.0) -> void:
	var rings := int(36 * fine)
	var sides := int(90 * fine)
	var noise := FastNoiseLite.new()
	noise.seed = hash(what) % 1000
	noise.frequency = 1.6 if fine > 1.0 else 1.1
	noise.fractal_octaves = 4
	light = light.normalized()
	var pts := PackedVector2Array([Vector2.ZERO])
	var cols := PackedColorArray()
	var order := PackedInt32Array()
	for ring in range(1, rings + 2):
		# außen enger, dort krümmt sich die Kugel am stärksten. Der letzte Ring ist durchsichtig und glättet den Rand
		var r := sin(minf(ring, rings) / rings * PI / 2.0) if ring <= rings else 1.012
		for side in sides:
			pts.append(Vector2.from_angle(TAU * side / sides) * r)
	for i in pts.size():
		var flat := pts[i].limit_length()
		var p := Vector3(flat.x, flat.y, sqrt(maxf(0.0, 1.0 - flat.length_squared())))
		var c: Color = paint.call(p, noise.get_noise_3dv(p))
		if light != Vector3.ZERO:
			var bright := lerpf(0.05, 1.08, smoothstep(-0.12, 0.85, p.dot(light)))
			c = Color(c.r * bright, c.g * bright, c.b * bright)
		cols.append(Color(c, 0.0 if i > rings * sides else 1.0))
	for side in sides:
		var next := (side + 1) % sides
		order.append_array([0, 1 + side, 1 + next])
		for ring in rings:
			var a := 1 + ring * sides
			order.append_array([a + side, a + sides + side, a + sides + next, a + side, a + sides + next, a + next])
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = pts
	data[Mesh.ARRAY_COLOR] = cols
	data[Mesh.ARRAY_INDEX] = order
	_balls[what] = ArrayMesh.new()
	_balls[what].add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)


## Scheibe vom Radius 1 mit zwei Spiralarmen aus Lichtpunkten.
func _make_galaxy() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var pts := PackedVector2Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	for k in 5200:
		var haze := k < 700
		var core := not haze and k % 5 == 0
		var out := absf(rng.randfn(0.0, 0.13)) if core else lerpf(0.08, 1.0, pow(rng.randf(), 0.8))
		var a := rng.randf() * TAU
		if not core:
			a = (k % 2) * PI + log(out * 9.0) * 3.2 + rng.randfn(0.0, 0.42 if haze else 0.45)
		var at := Vector2.from_angle(a) * out
		var r := rng.randf_range(0.05, 0.13) if haze else rng.randf_range(0.004, 0.011)
		var col := Style.SUN.lerp(Style.AIR_GLOW, smoothstep(0.1, 0.45, out)).lerp(Color.WHITE, rng.randf() * 0.5)
		if not haze and not core and rng.randf() < 0.07:
			col = Style.TIERS[4]
			r *= 1.6
		var strong := rng.randf_range(0.05, 0.12) if haze else rng.randf_range(0.35, 1.0)
		col.a = strong * smoothstep(1.05, 0.7, out)
		for i in [0, 1, 2, 0, 2, 3]:
			var corner := Vector2([0, 1, 1, 0][i], [0, 0, 1, 1][i])
			pts.append(at + (corner * 2.0 - Vector2.ONE) * r)
			uvs.append((Tex.DOT.position + corner * Tex.DOT.size) / Vector2(512, 160))
			cols.append(col)
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = pts
	data[Mesh.ARRAY_TEX_UV] = uvs
	data[Mesh.ARRAY_COLOR] = cols
	_galaxy = ArrayMesh.new()
	_galaxy.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)


## Ohne Tonhöhe das Rauschen des Antriebs, sonst ein Glockenton.
func _make_sound(what: String, pitch: float) -> void:
	if main.sfx.sounds.has(what):
		return
	if pitch == 0.0:
		main.sfx.sounds[what] = main.sfx._make(2.0, func(_i: int, t: float) -> float: return randf_range(-1.0, 1.0) * sin(t / 2.0 * PI), 0.08)
	else:
		main.sfx.sounds[what] = main.sfx._make(1.6, func(_i: int, t: float) -> float: return (sin(t * TAU * pitch) + 0.3 * sin(t * TAU * pitch * 2.0)) * minf(t * 60.0, 1.0) * exp(-t * 2.6) * 0.32, 1.0)
