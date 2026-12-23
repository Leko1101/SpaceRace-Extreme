extends RefCounted
## Siegbild: Rakete des Siegers vor dem Mond, ruhiges Feuerwerk und die Zahlen der Partie. Zeichnet auf main.overlay.

const Campaign = preload("res://scripts/campaign.gd")
const Parts = preload("res://scripts/parts.gd")
const Style = preload("res://scripts/style.gd")
const Tex = preload("res://scripts/textures.gd")
const Art = preload("res://scripts/art.gd")
const W = preload("res://scripts/widgets.gd")
const Report = preload("res://scripts/report.gd")

const LANDING := 2.4                # so lange bleibt nach einer Landung in diesem Moment die Landung zu sehen
const FADE := 0.8
const READY := 2.5                  # frühestens ab hier geht es mit der Taste weiter
const EVERY := 1.3                  # Abstand der Raketen am Himmel
const GLOW := 2.6                   # so lange leuchtet eine
const SPARKS := 34
const TITLE := "SPIELER %d GEWINNT!"

var main                            # main.gd (ohne Typ wegen gegenseitigem Laden)
var time := 0.0
var lead := 0.0
var rocket: Array = []              # Stufen der Rakete, gemerkt beim Sieg
var rows: Array = []


func open() -> void:
	time = 0.0
	var camp: Campaign = main.camp
	var view = main.views[camp.winner]
	var landing: bool = view.mode == "flug" and view.ship != null and view.ship.outcome == "moon"
	lead = LANDING if landing else 0.0
	rocket = view.ship.segs if landing else Parts.build_segments(camp.progs[camp.winner].stack, {})
	rows = _numbers(camp)


## Nur Zahlen, die der Spielstand schon kennt: [Name, Spieler 1, Spieler 2]
func _numbers(camp: Campaign) -> Array:
	var goals := camp.contracts.filter(func(c: Dictionary) -> bool: return c["expires"] == 0 and c["id"] != "moon")
	var out := [["Flüge"], ["Größte Höhe"], ["Verdient"], ["Meilensteine"], ["Satelliten"], ["Stationsmodule"], ["Forschung"]]
	for i in 2:
		var p = camp.progs[i]
		var levels := 0
		for r in Parts.RESEARCH:
			levels += p.level(r["id"])
		var values := ["%d" % p.flights, main.views[i].dist(p.best_alt), "%d €" % p.earned, "%d von %d" % [goals.filter(func(c: Dictionary) -> bool: return int(c["done"][i]) > 0).size(), goals.size()], "%d" % p.sats, "%d von %d" % [mini(p.supplies, Parts.MODULES.size()), Parts.MODULES.size()], "%d Stufe%s" % [levels, "" if levels == 1 else "n"]]
		for k in out.size():
			out[k].append(values[k])
	return out


func step(delta: float) -> void:
	time += delta


func covers() -> bool:
	return time >= lead


## Ein Druck während der Landung holt nur das Siegbild her.
func press() -> bool:
	if not covers():
		if time > 0.6:
			time = lead
		return false
	return time > lead + READY


func draw() -> void:
	if not covers():
		return
	var ci: Control = main.overlay
	var s := ci.size
	var who: int = main.camp.winner
	var col := Style.PLAYERS[who]
	var a := smoothstep(0.0, FADE, time - lead)
	ci.draw_rect(Rect2(Vector2.ZERO, s), Color(Style.SPACE, a))
	if a < 1.0:
		return
	var t := time - lead - FADE
	var shown := smoothstep(0.0, 0.6, t)
	for m in main.views[0].flight.world.stars:
		ci.draw_mesh(m, Tex.sheet(), Transform2D(0.0, s * 0.5), Color(1, 1, 1, 0.8 * shown))
	# Mond und Rakete
	var c := Vector2(s.x * 0.5, 378.0)
	var r := 196.0
	var pts := PackedVector2Array()
	var uvs := PackedVector2Array()
	for k in 96:
		var d := Vector2.from_angle(TAU * k / 96.0)
		pts.append(c + d * r)
		uvs.append(d * 0.5 + Vector2(0.5, 0.5))
	ci.draw_texture_rect_region(Tex.sheet(), Rect2(c - Vector2.ONE * r * 1.5, Vector2.ONE * r * 3.0), Tex.DOT, Color(Style.MOON, 0.3 * shown))
	ci.draw_colored_polygon(pts, Color(0.86, 0.86, 0.9, shown), uvs, Tex.moon())
	_draw_fireworks(ci, t, who)
	var tall := Parts.total_height(rocket)
	var scale := minf(225.0 / tall, 110.0 / Art.half_width(rocket))
	var at := c + Vector2(0, 4.0 * sin(t * 0.9) + 60.0 * pow(1.0 - minf(t / 1.2, 1.0), 2.0))
	Art.outline(ci, at, 0.12, scale, rocket, 0.0, Color(Style.BACK, shown), 3.0)
	if shown > 0.5:
		Art.rocket(ci, at, 0.12, scale, rocket, 0.3, 0.0, col)
	# Name, Zeichen und Grund
	var title := TITLE % (who + 1)
	var w := W.text_width(title, 56)
	W.player_sign(ci, Vector2((s.x - w) * 0.5 - 18.0, 62.0), 22.0, who)
	W.text(ci, Vector2((s.x - w) * 0.5 + 24.0, 82.0), title, 56, Color(col, shown))
	W.text(ci, Vector2(0, 122), "Erste Mondlandung in Woche %d nach %d Minute%s Spielzeit" % [main.camp.week, int(main.play_time / 60.0), "" if int(main.play_time / 60.0) == 1 else "n"], 22, Color(Style.TEXT, shown), HORIZONTAL_ALIGNMENT_CENTER, s.x)
	_draw_numbers(ci, s)
	if time > lead + READY:
		Report.keys(ci, s.y - 44.0, "Neues Spiel")


func _table(s: Vector2, i: int) -> Rect2:
	return Rect2(48.0 if i == 0 else s.x - 48.0 - 320.0, 250.0, 320.0, 58.0 + rows.size() * 41.0)


## Diese Flächen bleiben frei von Funken: Überschrift, die Zeile darunter und beide Zahlentafeln.
func quiet(s: Vector2) -> Array[Rect2]:
	var wide := W.text_width(TITLE % 1, 56) + 90.0
	return [Rect2((s.x - wide) * 0.5, 26.0, wide, 104.0), _table(s, 0), _table(s, 1)]


## Je Spieler eine Spalte links und rechts vom Mond, dieselbe Zeile steht auf gleicher Höhe.
func _draw_numbers(ci: Control, s: Vector2) -> void:
	for i in 2:
		var r := _table(s, i)
		ci.draw_rect(r, Style.FIELD)
		ci.draw_rect(r, Color(Style.PLAYERS[i], 0.9 if i == main.camp.winner else 0.4), false, 2.0)
		W.player_sign(ci, r.position + Vector2(24, 27), 10.0, i)
		W.text(ci, r.position + Vector2(44, 35), "Spieler %d" % (i + 1), 22, Style.PLAYERS[i])
		for k in rows.size():
			var y := r.position.y + 74.0 + k * 41.0
			ci.draw_rect(Rect2(r.position.x + 16.0, y - 27.0, r.size.x - 32.0, 1), Style.DIVIDER)
			W.text(ci, Vector2(r.position.x + 16.0, y), rows[k][0], 17, Style.DIM)
			W.text(ci, Vector2(r.position.x + 16.0, y), rows[k][i + 1], 20, Style.TEXT, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 32.0)


## Jede Rakete ist aus ihrer Nummer berechnet. Sie blüht weich auf und sinkt, nichts blitzt.
func _draw_fireworks(ci: Control, t: float, who: int) -> void:
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	var sheet := Tex.sheet()
	var a := Tex.DOT.position / sheet.get_size()
	var b := Tex.DOT.end / sheet.get_size()
	var free := quiet(ci.size)
	for n in range(maxi(0, floori((t - GLOW) / EVERY)), floori(t / EVERY) + 1):
		var age := t - n * EVERY
		if age < 0.0 or age > GLOW:
			continue
		var h := absi(hash(Vector2i(n, 91)))
		var from := Vector2(ci.size.x * ((0.05 if n % 4 in [0, 3] else 0.81) + 0.14 * (h % 100) / 100.0), 105.0 + (h >> 8) % 50)
		var tone: Color = Style.GOLD if n % 2 == 1 else Style.PLAYERS[who]
		var k := age / GLOW
		var reach := (120.0 + (h >> 16) % 60) * (1.0 - pow(1.0 - k, 3.0))
		var light := smoothstep(0.0, 0.12, k) * pow(1.0 - k, 1.1)
		for i in SPARKS:
			var q := absi(hash(Vector2i(n, i)))
			var dir := Vector2.from_angle(TAU * (i + 0.6 * (q % 100) / 100.0) / SPARKS)
			var far := reach * (0.55 + 0.45 * ((q >> 8) % 100) / 100.0)
			for tail in 3:
				var at := from + dir * far * (1.0 - 0.07 * tail) + Vector2(0, 60.0 * k * k)
				var r := 8.0 - 1.8 * tail
				var clear := 1.0
				for box in free:
					clear = minf(clear, smoothstep(r, r + 22.0, at.distance_to(at.clamp(box.position, box.end))))
				if clear <= 0.0:
					continue
				var m := pts.size()
				var c := Color(tone.lightened(0.25 if tail == 0 else 0.0), light * clear * (1.0 - 0.3 * tail))
				pts.append_array([at + Vector2(-r, -r), at + Vector2(r, -r), at + Vector2(r, r), at + Vector2(-r, r)])
				uvs.append_array([a, Vector2(b.x, a.y), b, Vector2(a.x, b.y)])
				cols.append_array([c, c, c, c])
				idx.append_array([m, m + 1, m + 2, m, m + 2, m + 3])
	if not idx.is_empty():
		RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), idx, pts, cols, uvs, PackedInt32Array(), PackedFloat32Array(), sheet.get_rid())
