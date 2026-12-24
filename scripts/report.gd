extends RefCounted
## Wochenbericht: was hereinkam, was gelang, was liegen blieb und wie viele Wochen noch bleiben. Zeichnet auf main.overlay.

const Campaign = preload("res://scripts/campaign.gd")
const Controls = preload("res://scripts/controls.gd")
const Draft = preload("res://scripts/draft.gd")
const Style = preload("res://scripts/style.gd")
const Symbols = preload("res://scripts/symbols.gd")
const W = preload("res://scripts/widgets.gd")

var main                            # main.gd (ohne Typ wegen gegenseitigem Laden)
var time := 0.0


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
	for l in report["lines"]:
		y += 28.0
		W.text(ci, Vector2(x, y), l[0], 17, Style.DIM)
		W.text(ci, Vector2(x, y), "%+d €" % l[1], 17, Style.GOOD if l[1] >= 0 else Style.BAD, HORIZONTAL_ALIGNMENT_RIGHT, w - 48.0)
	if report["wissen"] > 0:
		y += 28.0
		W.text(ci, Vector2(x, y), "Station", 17, Style.DIM)
		W.text(ci, Vector2(x, y), "+%d Wissen" % report["wissen"], 17, Style.WISSEN, HORIZONTAL_ALIGNMENT_RIGHT, w - 48.0)
	y += 18.0
	ci.draw_rect(Rect2(x, y, w - 48.0, 2), Style.DIVIDER)
	y += 34.0
	W.text(ci, Vector2(x, y), "Euer Konto", Style.MEDIUM)
	var value := "%d €" % camp.team.money
	W.value(ci, x + w - 48.0 - W.value_width(value, Style.MEDIUM), y, "geld", value, Style.MEDIUM)
	y += 28.0
	value = "%d Wissen" % camp.team.wissen
	W.value(ci, x + w - 48.0 - W.value_width(value, Style.MEDIUM), y, "wissen", value, Style.MEDIUM)
	# Gelungen
	x = right.position.x + 24.0
	y = right.position.y + 36.0
	W.text(ci, Vector2(x, y), "Das habt ihr geschafft", 22)
	y += 14.0
	var done: Array = report["done"]
	if done.is_empty():
		y += 28.0
		W.text(ci, Vector2(x, y), "Diese Woche kein Auftrag", 17, Style.DIM)
	var gap := minf(28.0, (right.end.y - y - 24.0 - 30.0 * int(not report["missed"].is_empty())) / maxf(done.size(), 1.0))
	for d in done:
		y += gap
		W.player_sign(ci, Vector2(x + 8.0, y - 6.0), 7.0, d[0])
		W.text(ci, Vector2(x + 26.0, y), d[1], 17)
	if not report["missed"].is_empty():
		W.text(ci, Vector2(x, right.end.y - 16.0), W.fit("Liegen geblieben: " + ", ".join(report["missed"]), Style.SMALL, w - 48.0), Style.SMALL, Style.DIM)
	# Ausblick
	y = left.end.y + 34.0
	if camp.over:
		W.text(ci, Vector2(0, y + 8.0), "Das war eure letzte Woche.", 24, Style.GOLD, HORIZONTAL_ALIGNMENT_CENTER, s.x)
	else:
		Draft.draw_weeks(ci, Rect2(s.x * 0.5 - 210.0, y - 20.0, 390, 28), camp)
		var ev: Array = []
		for d in 7:
			var e: String = camp.events.get((camp.week - 1) * 7 + d, "")
			if e != "":
				ev.append("%s: %s" % [Campaign.DAY_NAMES[d], Campaign.EVENTS[e]["name"]])
		W.text(ci, Vector2(0, y + 36.0), "Nächste Woche: " + ("nichts Besonderes" if ev.is_empty() else ", ".join(ev)), 17, Style.DIM, HORIZONTAL_ALIGNMENT_CENTER, s.x)
	keys(ci, s.y - 48.0, "eure Bilanz" if camp.over else "weiter")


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
