extends RefCounted
## Wochenbericht: was hereinkam, was gelang, was liegen blieb, wie viele Wochen noch bleiben und was dem Sternenschiff fehlt.
## Zeichnet auf main.overlay.

const Campaign = preload("res://scripts/campaign.gd")
const Controls = preload("res://scripts/controls.gd")
const Countdown = preload("res://scripts/countdown.gd")
const Draft = preload("res://scripts/draft.gd")
const Style = preload("res://scripts/style.gd")
const Symbols = preload("res://scripts/symbols.gd")
const W = preload("res://scripts/widgets.gd")

const ROW := 28.0                   # so weit stehen Zeilen auseinander, wenn Platz ist
const TIGHT := 20.0                 # und so eng höchstens
const FOOT := 94.0                  # Platz für den Strich und das Konto unter den Einnahmen
const HEAD := 34.0                  # Platz für die Überschrift der Projekte

var main                            # main.gd (ohne Typ wegen gegenseitigem Laden)
var time := 0.0
var ends := [0.0, 0.0]              # für den Test: Unterkante der Einnahmen und der Liste rechts, dahinter wäre die Karte zu Ende


func open() -> void:
	time = 0.0


func step(delta: float) -> void:
	time += delta


func draw() -> void:
	var ci: Control = main.overlay
	var s := ci.size
	var report: Dictionary = main.report
	var camp: Campaign = main.camp
	ci.draw_rect(Rect2(Vector2.ZERO, s), Style.BACK_MENU)
	W.text(ci, Vector2(0, 62), "Woche %d ist vorbei" % int(report["week"]), 38, Style.TEXT, HORIZONTAL_ALIGNMENT_CENTER, s.x)
	var wide := minf(1160.0, s.x - 60.0)
	var x0 := (s.x - wide) * 0.5
	var w := wide * 0.5 - 10.0
	var left := Rect2(x0, 96, w, s.y - 96.0 - 172.0)
	var right := Rect2(x0 + w + 20.0, 96, w, left.size.y)
	W.card(ci, left)
	W.card(ci, right)
	# Einnahmen
	var x := left.position.x + 24.0
	var y := left.position.y + 36.0
	W.text(ci, Vector2(x, y), "Einnahmen zum Wochenende", 22)
	y += 14.0
	var money := rows(report, int((left.end.y - y - FOOT) / TIGHT))
	var pitch := minf(ROW, (left.end.y - y - FOOT) / money.size())
	for l in money:
		y += pitch
		_draw_row(ci, Vector2(x, y), w - 48.0, l)
	y += 18.0
	ci.draw_rect(Rect2(x, y, w - 48.0, 2), Style.DIVIDER)
	y += 34.0
	W.text(ci, Vector2(x, y), "Euer Konto", Style.MEDIUM)
	var value := "%d €" % camp.team.money
	W.value(ci, x + w - 48.0 - W.value_width(value, Style.MEDIUM), y, "geld", value, Style.MEDIUM)
	y += 28.0
	value = "%d Wissen" % camp.team.wissen
	W.value(ci, x + w - 48.0 - W.value_width(value, Style.MEDIUM), y, "wissen", value, Style.MEDIUM)
	ends[0] = y - left.end.y
	# Gelungen
	x = right.position.x + 24.0
	y = right.position.y + 36.0
	W.text(ci, Vector2(x, y), "Das habt ihr geschafft", 22)
	y += 14.0
	# Was gelang, darunter was die Projekte hergestellt und erlebt haben
	var done: Array = report["done"]
	var low := right.end.y - (46.0 if not report["missed"].is_empty() else 16.0)
	var goods := events(report, int((low - y - HEAD) / TIGHT) - clampi(done.size(), 1, 8))
	var room := low - y - (HEAD if not goods.is_empty() else 0.0)
	pitch = clampf(room / (maxi(done.size(), 1) + goods.size()), TIGHT, ROW)
	if done.is_empty():
		y += pitch
		W.text(ci, Vector2(x, y), "Diese Woche kein Auftrag", 17, Style.DIM)
	var fits := int(room / pitch) - goods.size()
	for i in mini(done.size(), fits):
		y += pitch
		if i == fits - 1 and done.size() > fits:
			W.text(ci, Vector2(x + 26.0, y), "und %d weitere" % (done.size() - i), 17, Style.DIM)
			break
		W.player_sign(ci, Vector2(x + 8.0, y - 6.0), 7.0, done[i][0])
		W.text(ci, Vector2(x + 26.0, y), W.fit(done[i][1], 17, w - 74.0), 17)
	if not goods.is_empty():
		y += HEAD - 4.0
		W.text(ci, Vector2(x, y), "Aus euren Projekten", Style.MEDIUM, Style.GOLD)
		y += 4.0
		for g in goods:
			y += pitch
			W.text(ci, Vector2(x, y), g[0], 17, Style.DIM)
			W.text(ci, Vector2(x, y), W.fit(g[1], 17, w - 62.0 - W.text_width(g[0], 17)), 17, Style.TEXT, HORIZONTAL_ALIGNMENT_RIGHT, w - 48.0)
	ends[1] = y - low
	if not report["missed"].is_empty():
		W.text(ci, Vector2(x, right.end.y - 16.0), W.fit("Liegen geblieben: " + ", ".join(report["missed"]), Style.SMALL, w - 48.0), Style.SMALL, Style.DIM)
	# Ausblick
	y = left.end.y + 34.0
	if camp.over:
		W.text(ci, Vector2(0, y + 8.0), "Das war eure letzte Woche.", 24, Style.GOLD, HORIZONTAL_ALIGNMENT_CENTER, s.x)
	else:
		var lines := outlook(camp, s.x - 24.0)
		var near := Countdown.near(camp)
		if not near:                        # danach sagt der Satz die Wochen selbst
			Draft.draw_weeks(ci, Rect2(s.x * 0.5 - 210.0, y - 20.0, 390, 28), camp)
			y += 30.0
		for i in lines.size():
			W.text(ci, Vector2(0, y), lines[i][0], lines[i][1], Style.GOLD if near and i == 0 else Style.TEXT, HORIZONTAL_ALIGNMENT_CENTER, s.x)
			y += 28.0 if near else 25.0
		var ev: Array = []
		for d in 7:
			var e: String = camp.events.get((camp.week - 1) * 7 + d, "")
			if e != "":
				ev.append("%s: %s" % [Campaign.DAY_NAMES[d], Campaign.EVENTS[e]["name"]])
		W.text(ci, Vector2(0, y + (6.0 if lines.is_empty() else 0.0)), "Nächste Woche: " + ("nichts Besonderes" if ev.is_empty() else ", ".join(ev)), 17, Style.DIM, HORIZONTAL_ALIGNMENT_CENTER, s.x)
	keys(ci, s.y - 48.0, "eure Bilanz" if camp.over else "weiter")


## Der Countdown zum Sternenschiff als [Text, Schriftgröße], in denselben Worten wie in der Werkstatt: bis Woche 8 eine Zeile, danach größer
## und darunter, was für das nächste Ende fehlt. Jede Zeile passt in wide. Leer ohne Schiff und nach der letzten Woche.
static func outlook(camp: Campaign, wide: float) -> Array:
	var now := Countdown.state(camp)
	var out: Array = []
	var px := 22 if Countdown.near(camp) else 17
	for l in Countdown.lines(camp, now):
		if W.text_width(l, px) <= wide:
			out.append([l, px])
			break
	var open := Countdown.missing(camp, now)
	if open != "":
		out.append([open, 17 if W.text_width(open, 17) <= wide else Style.SMALL])
	return out


## Die Zeilen der Einnahmen: [Text, Geld, Wissen]. Zusammen ergeben sie genau, was auf das Konto kam. Jedes Projekt bringt seine
## eigenen mit, siehe week() in projects/project.gd. Sind es mehr als most, bekommt zuerst das Projekt mit den meisten nur noch eine.
static func rows(report: Dictionary, most := 99) -> Array:
	var groups: Array = [["Sonstiges", report["own"].map(func(l: Array) -> Array: return [l[0], l[1], 0])]]
	for s in report["shares"]:
		var list: Array = s["lines"].map(func(l: Array) -> Array: return [l[0], l[1], 0])
		if s["wissen"] != 0:
			list.append([s["name"], 0, s["wissen"]])
		if s["bonus"] != [0, 0]:
			list.append(["%s: Projekt fertig" % s["name"], s["bonus"][0], s["bonus"][1]])
		if not list.is_empty():
			groups.append([s["name"], list])
	while groups.reduce(func(n: int, g: Array) -> int: return n + g[1].size(), 0) > most:
		# Die Einnahmen des Teams selbst werden zuletzt zusammengefasst.
		var big: Array = groups[0]
		for g in groups.slice(1):
			if g[1].size() > big[1].size() or big == groups[0] and g[1].size() > 1:
				big = g
		if big[1].size() < 2:
			break
		big[1] = [[big[0], big[1].reduce(func(n: int, l: Array) -> int: return n + l[1], 0), big[1].reduce(func(n: int, l: Array) -> int: return n + l[2], 0)]]
	return groups.reduce(func(all: Array, g: Array) -> Array: return all + g[1], [])


## Waren und Ereignisse der Projekte: [Text, Text]. Sind es mehr als most, steht je Projekt alles in einer Zeile.
static func events(report: Dictionary, most := 99) -> Array:
	var with: Array = report["shares"].filter(func(s: Dictionary) -> bool: return not s["made"].is_empty())
	var all: Array = with.reduce(func(out: Array, s: Dictionary) -> Array: return out + s["made"], [])
	if all.size() <= most:
		return all
	# Ereignisse wie ein Meteorit kommen in made zuletzt und stehen hier vorn, falls die Zeile gekürzt wird.
	return with.map(func(s: Dictionary) -> Array:
		var words: Array = s["made"].map(func(m: Array) -> String: return "%s: %s" % m)
		words.reverse()
		return [s["name"], ", ".join(words)])


func _draw_row(ci: Control, at: Vector2, wide: float, l: Array) -> void:
	var right := at.x + wide
	if l[2] != 0:
		var s := "%+d Wissen" % l[2]
		right -= W.text_width(s, 17)
		W.text(ci, Vector2(right, at.y), s, 17, Style.WISSEN)
		right -= 14.0
	if l[1] != 0 or l[2] == 0:
		var s := "%+d €" % l[1]
		right -= W.text_width(s, 17)
		W.text(ci, Vector2(right, at.y), s, 17, Style.GOOD if l[1] >= 0 else Style.BAD)
	W.text(ci, at, W.fit(l[0], 17, right - at.x - 10.0), 17, Style.DIM)


## Tasten beider Spieler mit derselben Aktion, mittig. y ist die Oberkante.
static func keys(ci: Control, y: float, what: String) -> void:
	var labels: Array = [Controls.labels(0)["ok"], Controls.labels(1)["ok"]]
	var w := W.key_width(labels[0]) + W.key_width(labels[1]) + 42.0 + W.text_width(what, Style.MEDIUM)
	var x := (ci.size.x - w) * 0.5
	x += W.key(ci, Vector2(x, y), labels[0]) + 6.0
	W.text(ci, Vector2(x, y + 16), "oder", Style.SMALL, Style.DIM)
	x += W.text_width("oder", Style.SMALL) + 6.0
	x += W.key(ci, Vector2(x, y), labels[1], 1.0, Controls.on_pad(1)) + 10.0
	W.text(ci, Vector2(x, y + 17), what, Style.MEDIUM, Style.GOLD)
