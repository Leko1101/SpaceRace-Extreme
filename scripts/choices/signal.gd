extends "res://scripts/choices/choice.gd"
## Das seltsame Signal von der Rückseite des Mondes: kein Menü, sondern ein Ereignis. Oben läuft der Empfänger mit, unten entscheidet ihr.
## Die Texte stehen als SIGNAL in projects/moonbase.gd. Wer da funkt, bleibt offen.

const Art = preload("res://scripts/art.gd")
const Parts = preload("res://scripts/parts.gd")
const Views = preload("res://scripts/views/index.gd")

const TOP := 128.0                  # hier beginnt der Empfänger
const TALL := 186.0
const BEAT := 0.16                  # Länge eines Schlags in Sekunden
## Das Muster, das sich immer wiederholt: 1 = Ton, 0 = Stille
const PATTERN: Array[int] = [1, 0, 1, 0, 1, 0, 0, 0, 1, 1, 1, 0, 0, 0, 1, 0, 1, 0, 0, 0, 0, 0, 0, 0]

var heard := -1                     # letzter Schlag, der schon geklungen hat


func title() -> String:
	return "Etwas funkt von der Rückseite des Mondes"


## Stärke des Signals zur Zeit t in Sekunden.
static func strength(t: float) -> float:
	return float(PATTERN[posmod(int(floorf(t / BEAT)), PATTERN.size())])


## Einmal ist das Muster zu hören, danach nur noch zu sehen.
func step() -> void:
	super.step()
	var beat := int(draft.age / BEAT)
	if beat != heard and beat < PATTERN.size() and PATTERN[beat] == 1:
		draft.main.sfx.play("click")
	heard = beat


func draw() -> void:
	var size: Vector2 = draft.size
	var wide := minf(1240.0, size.x - 40.0)
	var x0 := (size.x - wide) * 0.5
	W.text(draft, Vector2(x0, 38), "Woche %d: Besprechung" % camp.week, 28)
	draft.draw_weeks(draft, Rect2(x0 + wide - 420.0, 14, 420, 28), camp)
	draw_head(Vector2(x0, 84), wide)
	_draw_receiver(Rect2(x0, TOP, wide - GAP, TALL))
	draw_cards(Rect2(x0, TOP + TALL + 12.0, wide, size.y - TOP - TALL - 12.0 - 84.0))
	for p in 2:
		var l: Dictionary = Controls.labels(p)
		draft._draw_keys(p, x0 + p * wide * 0.5, wide * 0.5, size.y - 58.0, [[l["move"], "wählen"], [l["ok"], verb()]])


## Links der Mond von hinten, vom dunklen Rand laufen Wellen nach rechts in die Kurve des Empfängers.
func _draw_receiver(r: Rect2) -> void:
	draft.draw_rect(r, Style.SPACE)
	for i in 90:
		var h := absi(hash(i * 31 + 7))
		draft.draw_rect(Rect2(r.position + Vector2(h % int(r.size.x - 2.0), (h >> 12) % int(r.size.y - 2.0)), Vector2(1.5, 1.5)), Color(1, 1, 1, 0.12 + 0.05 * (h % 5)))
	var c := r.position + Vector2(118, TALL * 0.5)
	var source := c + Vector2(52, 8)
	for k in 5:
		var far := fmod(draft.age * 40.0 + k * 27.0, 135.0)
		draft.draw_arc(source, 14.0 + far, -0.62, 0.62, 24, Color(Style.WISSEN, 0.8 * (1.0 - far / 135.0)), 2.5)
	draft.draw_circle(c, 70.0, Style.MOON.darkened(0.72))
	for k in [[-30, -26, 14], [14, 30, 18], [-8, 6, 8], [-40, 20, 9], [30, -30, 10]]:
		draft.draw_circle(c + Vector2(k[0], k[1]), k[2], Style.MOON.darkened(0.8))
	draft.draw_arc(c, 69.0, PI * 0.62, PI * 1.38, 40, Style.MOON, 3.0)
	var on := strength(draft.age)
	draft.draw_circle(source, 4.0 + 3.0 * on, Color(Style.WISSEN, 0.5 + 0.5 * on))
	# Die Kurve: rechts ist jetzt, nach links wird es älter
	var left := r.position.x + 380.0
	var right := r.end.x - 24.0
	var middle := r.position.y + 104.0
	for k in 3:
		draft.draw_line(Vector2(left, middle - 38.0 + 38.0 * k), Vector2(right, middle - 38.0 + 38.0 * k), Color(Style.WISSEN, 0.14), 1.0)
	var pts := PackedVector2Array()
	var n := int((right - left) / 3.0)
	for i in n + 1:
		var t: float = draft.age - (n - i) * 0.012
		var noise := 3.0 * sin(t * 91.0) * sin(t * 37.0)
		pts.append(Vector2(left + i * 3.0, middle + noise - 36.0 * strength(t) * sin(t * 90.0)))
	draft.draw_polyline(pts, Style.WISSEN, 1.5)
	W.text(draft, Vector2(left, r.position.y + 28.0), "Immer dasselbe Muster", Style.MEDIUM)
	W.text(draft, Vector2(left, r.end.y - 14.0), "Quelle: Rückseite des Mondes", Style.SMALL, Style.DIM)
	W.text(draft, Vector2(left, r.end.y - 14.0), "Absender: unbekannt", Style.SMALL, Style.DIM, HORIZONTAL_ALIGNMENT_RIGHT, right - left)
	draft.draw_rect(r.grow(-0.5), Color(Style.WISSEN, 0.4), false, 1.0)


func picture(r: Rect2, id: String) -> bool:
	draft.draw_rect(r, Style.SPACE)
	if id == "flug":
		# Tief über die Rückseite: Bahn dicht über dem Boden, die Rakete unterwegs zur Quelle
		var c := Vector2(r.get_center().x, r.end.y + 330.0)
		_cap(r, c, 360.0, Style.MOON_GROUND.darkened(0.55))
		var way := PackedVector2Array()
		for i in 41:
			way.append(c + Vector2.from_angle(-PI * 0.5 + 0.5 * (i / 20.0 - 1.0)) * 386.0)
		for i in range(0, 40, 2):
			draft.draw_line(way[i], way[i + 1], Style.DIM, 1.5)
		var q := c + Vector2.from_angle(-PI * 0.5 + 0.4) * 358.0
		for k in 3:
			draft.draw_arc(q, 8.0 + 8.0 * k, -PI * 0.9, -PI * 0.1, 14, Color(Style.WISSEN, 0.9 - 0.25 * k), 2.0)
		draft.draw_circle(q, 3.5, Style.WISSEN)
		Art.rocket(draft, c + Vector2.from_angle(-PI * 0.5 - 0.22) * 386.0, PI * 0.5 - 0.22, 5.0, Parts.build_segments(["kapsel", "tank_m", "merkur"], {}), 1.0, 0.0, draft.main.COLORS[camp.lead()])
		return true
	# Drei Module nebeneinander, das mittlere steht schon, zwei sind geschenkt
	draft.draw_rect(Rect2(r.position.x, r.end.y - 16.0, r.size.x, 16), Style.MOON_GROUND.darkened(0.3))
	var k: float = 46.0 / project.CELL
	for i in 3:
		var at := Vector2(r.get_center().x + (i - 1) * 62.0, r.end.y - 16.0 - 2.7 * k)
		draft.draw_set_transform(at, 0.0, Vector2.ONE * k)
		Views.of(project.key).module(draft, ["wohnen", "kern", "solar"][i], Craft.PAINT[0])
		draft.draw_set_transform(Vector2.ZERO)
		if i != 1:
			Symbols.draw(draft, "bonus", at + Vector2(20, -20), 9.0)
	return true


## Der Boden als Kreisabschnitt, unten vom Bildrand begrenzt.
func _cap(r: Rect2, c: Vector2, radius: float, col: Color) -> void:
	var pts := PackedVector2Array()
	var half := acos(clampf((c.y - r.end.y) / radius, -1.0, 1.0))
	half = minf(half, asin(minf(1.0, r.size.x * 0.5 / radius)))
	for i in 31:
		pts.append(c + Vector2.from_angle(-PI * 0.5 + half * (i / 15.0 - 1.0)) * radius)
	draft.draw_colored_polygon(pts, col)
