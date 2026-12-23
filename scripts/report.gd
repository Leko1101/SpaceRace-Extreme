extends RefCounted
## Wochenbericht: Einnahmen, Aufdecken der verdeckten Gebote, Duell und die neue Woche. Zeichnet auf main.overlay.
##
## Bis zum Umdrehen sind alle Karten gleich. Ob und wie viel jemand geboten hat, darf vorher weder zu sehen noch zu
## hören sein, deshalb hängt vor TURN nichts an den Geboten und der Hintergrund deckt ganz.

const Campaign = preload("res://scripts/campaign.gd")
const Market = preload("res://scripts/market.gd")
const Controls = preload("res://scripts/controls.gd")
const Style = preload("res://scripts/style.gd")
const Symbols = preload("res://scripts/symbols.gd")
const W = preload("res://scripts/widgets.gd")

const FIRST := 0.7                  # Beginn des ersten Teils
const STEP := 2.3                   # Abstand der Teile
const TURN := 0.8                   # ab hier drehen sich beide Karten
const FLIP := 0.4                   # so lange drehen sie
const AWARD := 1.5                  # der Zuschlag
const CARD := Vector2(170, 50)
const ROW := 64.0

var main                            # main.gd (ohne Typ wegen gegenseitigem Laden)
var time := 0.0
var finished := 0.0                 # so lange ist schon alles zu sehen


func open() -> void:
	time = 0.0
	finished = 0.0


func step(delta: float) -> void:
	var before := time
	time += delta
	if done():
		finished += delta
	for i in main.report["auctions"].size():
		var at: float = FIRST + STEP * i
		if before < at + TURN and time >= at + TURN:
			main.sfx.play("click")
		if before < at + AWARD and time >= at + AWARD and main.report["auctions"][i]["winner"] >= 0:
			main.sfx.play("buy")


func length() -> float:
	var n: int = main.report["auctions"].size()
	return FIRST + STEP * (n - 1) + AWARD + 0.3 if n > 0 else 0.0


func done() -> bool:
	return time >= length()


## Alles sofort aufdecken. Weiter geht es erst mit dem nächsten Druck, so verpasst niemand das Ergebnis.
func skip() -> void:
	time = length()


func _center(y: float, s: String, px: int, col := Style.TEXT) -> void:
	W.text(main.overlay, Vector2(0, y), s, px, col, HORIZONTAL_ALIGNMENT_CENTER, main.overlay.size.x)


func draw() -> void:
	var ci: Control = main.overlay
	var s := ci.size
	var report: Dictionary = main.report
	var camp: Campaign = main.camp
	ci.draw_rect(Rect2(Vector2.ZERO, s), Style.BACK_MENU)
	_center(54, "Woche %d ist vorbei" % (camp.week - 1), 38)
	for i in 2:
		var x := s.x * 0.5 * i + 60.0
		var w := s.x * 0.5 - 120.0
		W.player_sign(ci, Vector2(x + 9.0, 89), 8.0, i)
		W.text(ci, Vector2(x + 26.0, 96), "Spieler %d" % (i + 1), 22, Style.PLAYERS[i])
		var y := 124.0
		for l in report["players"][i]["lines"]:
			W.text(ci, Vector2(x, y), l[0], 17, Style.DIM)
			W.text(ci, Vector2(x, y), "+%d €" % l[1], 17, Style.GOOD, HORIZONTAL_ALIGNMENT_RIGHT, w)
			y += 24.0
		if report["players"][i]["wissen"] > 0:
			W.text(ci, Vector2(x, y), "Station und Wissensaustausch", 17, Style.DIM)
			W.text(ci, Vector2(x, y), "+%d Wissen" % report["players"][i]["wissen"], 17, Style.WISSEN, HORIZONTAL_ALIGNMENT_RIGHT, w)
	if not report["auctions"].is_empty():
		_center(268, "Schwarzmarkt: die Gebote werden aufgedeckt", 22, Style.GOLD)
	for i in report["auctions"].size():
		_draw_auction(report["auctions"][i], time - FIRST - STEP * i, Vector2(s.x * 0.5, 288.0 + ROW * i + CARD.y * 0.5))
	var du: Dictionary = report["duel"]
	var who: int = du["winner"]
	_center(s.y - 206, "Duell %s:  %s  gegen  %s" % [Campaign.DUELS[du["kind"]]["name"], Campaign.duel_score(du, du["scores"][0]), Campaign.duel_score(du, du["scores"][1])], 18, Style.DUEL)
	_center(s.y - 182, "Spieler %d gewinnt %d € und %d Wissen" % [who + 1, du["money"], du["wissen"]] if who >= 0 else "Kein Gewinner", 17, Style.PLAYERS[who] if who >= 0 else Style.DIM)
	var ev: Array = []
	for d in 7:
		var e: String = camp.events.get((camp.week - 1) * 7 + d, "")
		if e != "":
			ev.append("%s %s: %s" % [Campaign.DAYS[d], Campaign.EVENTS[e]["name"], Campaign.EVENTS[e]["desc"]])
	_center(s.y - 140, "Woche %d" % camp.week, 22)
	for i in ev.size():
		_center(s.y - 112 + i * 24, ev[i], 17, Style.DIM)
	keys(ci, s.y - 40.0, "weiter" if done() else "alles aufdecken")


## Tasten beider Spieler mit derselben Aktion, mittig. y ist die Oberkante.
static func keys(ci: Control, y: float, what: String) -> void:
	var labels: Array = [Controls.labels(0)["ok"], Controls.labels(1)["ok"]]
	var w := W.key_width(labels[0]) + W.key_width(labels[1]) + 42.0 + W.text_width(what, Style.MEDIUM)
	var x := (ci.size.x - w) * 0.5
	x += W.key(ci, Vector2(x, y), labels[0]) + 6.0
	W.text(ci, Vector2(x, y + 16), "oder", Style.SMALL, Style.DIM)
	x += W.text_width("oder", Style.SMALL) + 6.0
	x += W.key(ci, Vector2(x, y), labels[1]) + 10.0
	W.text(ci, Vector2(x, y + 17), what, Style.MEDIUM, Style.GOLD)


## Ein Teil: links und rechts die Karten, dazwischen der Name. t = Sekunden, seit dieses Teil an der Reihe ist.
func _draw_auction(a: Dictionary, t: float, mid: Vector2) -> void:
	var ci: Control = main.overlay
	var tier := Market.TIER_COLORS[int(a["tier"])]
	var now := smoothstep(0.0, 0.25, t)
	var ends := smoothstep(AWARD + 0.4, STEP + 0.2, t)
	ci.draw_rect(Rect2(mid.x - 520.0, mid.y - ROW * 0.5 + 1.0, 1040.0, ROW - 2.0), Color(Style.SELECTED, 0.55 * now * (1.0 - ends) + 0.15))
	W.text(ci, Vector2(mid.x - 190.0, mid.y - 4.0), a["name"], 20 if W.text_width(a["name"], 20) < 380.0 else 15, tier, HORIZONTAL_ALIGNMENT_CENTER, 380.0)
	var awarded := t >= AWARD
	var who := int(a["winner"])
	var note: String = Market.TIERS[int(a["tier"])]
	var tone := Style.DIM
	if awarded and who < 0:
		note = "%s, niemand hat geboten" % note
	elif awarded and int(a["bids"][0]) == int(a["bids"][1]):
		note = "Gleichstand: Zuschlag für Spieler %d, weniger verdient" % (who + 1)
		tone = Style.TEXT
	W.text(ci, Vector2(mid.x - 190.0, mid.y + 17.0), note, Style.SMALL, tone, HORIZONTAL_ALIGNMENT_CENTER, 380.0)
	# beide Karten drehen sich im selben Moment
	var turn := clampf((t - TURN) / FLIP, 0.0, 1.0)
	var lift := 3.0 * now * (1.0 - smoothstep(TURN + FLIP, AWARD, t))
	for k in 2:
		var c := mid + Vector2((k * 2 - 1) * 300.0, -lift)
		var half := maxf(absf(cos(turn * PI)), 0.02) * CARD.x * 0.5
		var r := Rect2(c.x - half, c.y - CARD.y * 0.5, half * 2.0, CARD.y)
		var won := awarded and who == k
		if turn < 0.5:
			W.card(ci, r, false, Style.SELECTED, Style.PLAYERS[k])
			if half > 30.0:
				W.player_sign(ci, c, 11.0, k)
			continue
		var bid := int(a["bids"][k])
		W.card(ci, r, false, Color(Style.PLAYERS[k], 0.3) if won else Style.PANEL, Style.PLAYERS[k])
		if won:
			ci.draw_rect(r.grow(1.0), Style.GOLD, false, 3.0)
		if half > CARD.x * 0.32:
			var shown := "%d €" % bid if bid > 0 else "kein Gebot"
			W.text(ci, Vector2(r.position.x, c.y + 7.0), shown, 20 if bid > 0 else 17, Style.TEXT if bid > 0 and (won or not awarded) else Style.DIM, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
		if won:
			var x := c.x + (k * 2 - 1) * (CARD.x * 0.5 + 18.0)
			Symbols.draw(ci, "bonus", Vector2(x + (k * 2 - 1) * 4.0, c.y), 9.0)
			W.text(ci, Vector2(x + (18.0 if k == 1 else -118.0), c.y + 6.0), "GEWINNT", Style.MEDIUM, Style.GOLD, HORIZONTAL_ALIGNMENT_LEFT if k == 1 else HORIZONTAL_ALIGNMENT_RIGHT, 100.0)
