extends Control
## Besprechung am Montag: Beide sehen dieselbe Tafel, nehmen gemeinsam Aufträge an und stimmen dem Plan zu.

const Campaign = preload("res://scripts/campaign.gd")
const Controls = preload("res://scripts/controls.gd")
const Market = preload("res://scripts/market.gd")
const Parts = preload("res://scripts/parts.gd")
const Art = preload("res://scripts/art.gd")
const Symbols = preload("res://scripts/symbols.gd")
const Style = preload("res://scripts/style.gd")
const Widgets = preload("res://scripts/widgets.gd")

const Kickoff = preload("res://scripts/kickoff.gd")

const TEXT := Style.TEXT
const DIM := Style.DIM
const GOLD := Style.GOLD
const GOOD := Style.GOOD
const BAD := Style.BAD
const PANEL := Style.PANEL
const TOP := 168.0
const SIDE := 268.0                 # Spalte mit dem Stand des Teams

var main                            # main.gd (ohne Typ wegen gegenseitigem Laden)
var cursors: Array[int] = [0, 0]
var age := 0.0
var missing := {}                   # Auftrag -> was dem Team dafür fehlt
var hits: Array = []
var kickoff := Kickoff.new()        # Leute und Projekt, kommen vor den Aufträgen


func _ready() -> void:
	kickoff.draft = self
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP


func open() -> void:
	visible = true
	age = 0.0
	cursors = [0, 0]
	missing = {}
	for c in main.camp.weekly():
		missing[c["id"]] = Campaign.Advisor.missing(main.camp.team, c)
	queue_redraw()


func step(delta: float) -> void:
	age += delta
	queue_redraw()
	if age < 0.25:
		return
	if main.camp.plan["stage"] in ["leute", "projekt"]:
		kickoff.step()
		return
	var n: int = main.camp.weekly().size() + 1
	for p in 2:
		var dy := int(Controls.pressed(p, "down")) - int(Controls.pressed(p, "up"))
		if dy != 0:
			cursors[p] = posmod(cursors[p] + dy, n)
			main.sfx.play("click")
		if Controls.pressed(p, "ok"):
			choose(p, cursors[p])
			if not visible:
				return


## Zeile i: ein Auftrag wird angenommen oder zurückgelegt. Die letzte Zeile heißt: einverstanden.
func choose(p: int, i: int) -> void:
	var camp: Campaign = main.camp
	var list := camp.weekly()
	if i < list.size():
		main.sfx.play("buy" if camp.toggle(p, list[i]["id"]) and list[i]["taken"] else "click")
		main.save_game()
	elif camp.agree(p):
		main.sfx.play("buy")
		close()
	else:
		main.sfx.play("click")


func close() -> void:
	main.camp.plan["stage"] = "fertig"
	visible = false
	main.save_game()
	main.leave_draft()


func _gui_input(event: InputEvent) -> void:
	if not visible or age < 0.25 or not (event is InputEventMouseButton) or not event.pressed or event.button_index != MOUSE_BUTTON_LEFT:
		return
	for h in hits:
		if h[0].has_point(event.position):
			h[1].call()
			accept_event()
			return


# --- Zeichnen ----------------------------------------------------------------------------

func _text(pos: Vector2, s: String, px := 15, col := TEXT, align := HORIZONTAL_ALIGNMENT_LEFT, w := -1.0) -> void:
	Widgets.text(self, pos, s, px, col, align, w)


func _draw() -> void:
	hits.clear()
	var camp: Campaign = main.camp
	draw_rect(Rect2(Vector2.ZERO, size), Style.BACK_MENU)
	if camp.plan["stage"] in ["leute", "projekt"]:
		kickoff.draw()
		return
	var wide := minf(1240.0, size.x - 40.0)
	var x0 := (size.x - wide) * 0.5
	_text(Vector2(x0, 38), "Woche %d: Besprechung" % camp.week, 28)
	draw_weeks(self, Rect2(x0 + wide - 420.0, 14, 420, 28), camp)
	_draw_week(camp, x0, wide)
	_text(Vector2(x0, 126), "Welche Aufträge nehmt ihr an?", 22, GOLD)
	_text(Vector2(x0, 150), "Höchstens %d. Jeder von euch kann jeden davon fliegen, das Geld geht auf euer gemeinsames Konto." % Campaign.TAKE, Style.SMALL, DIM)
	_draw_list(camp, Rect2(x0, TOP, wide - SIDE - 12.0, size.y - TOP - 128.0))
	_draw_team(camp, Rect2(x0 + wide - SIDE, 108.0, SIDE, size.y - 108.0 - 128.0))
	for p in 2:
		_draw_agree(camp, p, Rect2(x0 + p * (wide * 0.5 + 6.0), size.y - 118.0, wide * 0.5 - 6.0, 50))
		var l: Dictionary = Controls.labels(p)
		_draw_keys(p, x0 + p * wide * 0.5, wide * 0.5, size.y - 58.0, [[l["move"], "wählen"], [l["ok"], "annehmen, zurücklegen"]])
	_text(Vector2(0, size.y - 13), "Ein Auftrag, der liegen bleibt, kostet nichts. Meilensteine wie der erste Orbit stehen immer offen.", Style.SMALL, DIM, HORIZONTAL_ALIGNMENT_CENTER, size.x)


## Die zwölf Wochen als Kästchen: vorbei, jetzt, noch übrig. Rechtsbündig in r.
static func draw_weeks(ci: CanvasItem, r: Rect2, camp: Campaign) -> void:
	var left := camp.weeks_left()
	var s := "noch %d Wochen" % left if left > 1 else ("noch eine Woche" if left == 1 else "letzte Woche!")
	var cell := 18.0
	var x := r.end.x - Campaign.WEEKS * cell
	Widgets.text(ci, Vector2(x - 12.0 - Widgets.text_width(s, Style.MEDIUM), r.position.y + 21.0), s, Style.MEDIUM, TEXT if left > 1 else GOLD)
	for w in Campaign.WEEKS:
		var box := Rect2(x + w * cell, r.position.y + 5.0, cell - 4.0, 18)
		if w + 1 < camp.week or camp.over:
			ci.draw_rect(box, Style.DIVIDER)
		elif w + 1 == camp.week:
			ci.draw_rect(box, GOLD)
		else:
			ci.draw_rect(box.grow(-0.5), DIM, false, 1.0)


## Die Woche mit ihren Ereignissen. Jeder Start rückt den Kalender einen Tag weiter.
func _draw_week(camp: Campaign, x0: float, wide: float) -> void:
	var w := wide / 7.0
	for d in 7:
		var r := Rect2(x0 + d * w, 52, w - 4, 44)
		var ev: String = camp.events.get((camp.week - 1) * 7 + d, "")
		draw_rect(r, PANEL if ev == "" else Style.EVENTS[ev])
		draw_rect(r.grow(-0.5), Style.DIVIDER, false, 1.0)
		_text(r.position + Vector2(8, 17), Campaign.DAY_NAMES[d], Style.SMALL, DIM if ev == "" else TEXT)
		if ev != "":
			_text(r.position + Vector2(8, 36), "%s: %s" % [Campaign.EVENTS[ev]["name"], Campaign.EVENTS[ev]["short"]], Style.SMALL, GOLD)


## Teil für diesen Auftrag als [Wort davor, Teil], leer wenn jede Rakete reicht. Sanft landen geht auch ohne Fallschirm.
static func part_for(c: Dictionary) -> Array:
	if c["type"] in ["measure", "space"]:
		return ["braucht", "messgeraet"]
	var id: String = Campaign.Advisor.need(c)[3]
	if id == "":
		return []
	return ["hilft:" if id == "schirm" else "braucht", id]


func _draw_list(camp: Campaign, area: Rect2) -> void:
	var list := camp.weekly()
	var h := minf(84.0, area.size.y / list.size())
	var full := camp.taken().size() >= Campaign.TAKE
	for i in list.size():
		var c: Dictionary = list[i]
		var r := Rect2(area.position.x, area.position.y + i * h, area.size.x, h - 6.0)
		var on: bool = c["taken"]
		var tone := TEXT if on or not full else DIM
		draw_rect(r, Color(GOOD, 0.16) if on else PANEL)
		draw_rect(r.grow(-0.5), GOOD if on else Style.DIVIDER, false, 1.5 if on else 1.0)
		_draw_cursors(r, i)
		# Kästchen links: angenommen oder nicht
		var box := Rect2(r.position.x + 40.0, r.get_center().y - 11.0, 22, 22)
		draw_rect(box, Style.BACK)
		draw_rect(box, tone, false, 1.5)
		if on:
			Symbols.draw(self, "haken", box.get_center(), 8.0, GOOD)
		Symbols.draw(self, c["type"], Vector2(r.position.x + 90.0, r.get_center().y), 13.0, tone)
		var x := r.position.x + 116.0
		var y := r.position.y + 23.0
		var left := Widgets.cost(self, r.end.x - 14.0, y, [c["money"], c["wissen"]], Style.MEDIUM, tone, tone == TEXT)
		_text(Vector2(x, y), c["name"], Style.MEDIUM, tone)
		if c.has("item"):
			var tier := int(c["item"]["tier"])
			var at := x + Widgets.text_width(c["name"], Style.MEDIUM) + 22.0
			var m := Vector2(at, y - 5.0)
			draw_colored_polygon(PackedVector2Array([m + Vector2(0, -7), m + Vector2(6, 0), m + Vector2(0, 7), m + Vector2(-6, 0)]), Market.TIER_COLORS[tier])
			_text(Vector2(at + 12.0, y), Widgets.fit("%s (%s)" % [c["item"]["name"], Market.TIERS[tier]], Style.SMALL, left - at - 22.0), Style.SMALL, Market.TIER_COLORS[tier])
		_text(Vector2(x, y + 19.0), Widgets.fit(Campaign.describe(c), Style.SMALL, r.end.x - x - 12.0), Style.SMALL, TEXT if on else DIM)
		var gap: String = missing.get(c["id"], "")
		var low := y + 38.0
		Symbols.draw(self, "haken" if gap == "" else "kreuz", Vector2(x + 6.0, low - 5.0), 6.0, GOOD if gap == "" else BAD)
		_text(Vector2(x + 18.0, low), "für euch machbar" if gap == "" else gap, Style.SMALL, GOOD if gap == "" else BAD)
		var need := part_for(c)
		if not need.is_empty() and Parts.PARTS[need[1]]["name"] not in gap:
			var s := "%s %s" % [need[0], Parts.PARTS[need[1]]["name"]]
			var px := r.end.x - 14.0 - Widgets.text_width(s, Style.SMALL)
			_text(Vector2(px, low), s, Style.SMALL)
			Art.icon(self, Rect2(px - 28.0, low - 17.0, 24, 24), need[1], DIM)
		hits.append([r, func() -> void:
			cursors[0] = i
			choose(0, i)])


## Rahmen und Zeichen jedes Spielers, der auf dieser Zeile steht. Stehen beide dort, liegen die Rahmen ineinander.
func _draw_cursors(r: Rect2, i: int) -> void:
	for p in 2:
		if cursors[p] == i:
			draw_rect(r.grow(1.0 - 4.0 * p if cursors[1 - p] == i else 1.0), main.COLORS[p], false, 3.0)
			Widgets.player_sign(self, Vector2(r.position.x + 19.0, r.get_center().y + (p * 2 - 1) * 12.0), 7.0, p)


func _draw_team(camp: Campaign, r: Rect2) -> void:
	Widgets.card(self, r)
	var x := r.position.x + 16.0
	var y := r.position.y + 28.0
	_text(Vector2(x, y), "Euer Team", 20)
	y += 32.0
	Widgets.value(self, x, y, "geld", "%d €" % camp.team.money, Style.MEDIUM)
	y += 26.0
	Widgets.value(self, x, y, "wissen", "%d Wissen" % camp.team.wissen, Style.MEDIUM)
	y += 36.0
	var n := camp.taken().size()
	_text(Vector2(x, y), "Angenommen: %d von %d" % [n, Campaign.TAKE], Style.MEDIUM, GOOD if n == Campaign.TAKE else TEXT)
	y += 26.0
	_text(Vector2(x, y), "Starts diese Woche", Style.SMALL, DIM)
	y += 22.0
	for p in 2:
		Widgets.player_sign(self, Vector2(x + 7.0, y - 5.0), 6.0, p)
		_text(Vector2(x + 20.0, y), "%d" % Campaign.STARTS, Style.MEDIUM, main.COLORS[p])
		x += 60.0
	x = r.position.x + 16.0
	y += 32.0
	var goals := camp.contracts.filter(func(c: Dictionary) -> bool: return c["expires"] == 0)
	var next := goals.filter(camp.is_open)
	_text(Vector2(x, y), "Meilensteine: %d von %d" % [goals.filter(func(c: Dictionary) -> bool: return c["done"] > 0).size(), goals.size()], Style.SMALL, DIM)
	y += 6.0
	for c in next:
		if y > r.end.y - 28.0:
			_text(Vector2(x, y + 16.0), "und %d weitere" % (next.size() - next.find(c)), Style.SMALL, DIM)
			break
		Symbols.draw(self, c["type"], Vector2(x + 7.0, y + 12.0), 7.0, TEXT)
		_text(Vector2(x + 22.0, y + 17.0), c["name"], Style.SMALL)
		y += 22.0


func _draw_agree(camp: Campaign, p: int, r: Rect2) -> void:
	var col: Color = main.COLORS[p]
	var ready: bool = camp.plan["ready"][p]
	var at: bool = cursors[p] == camp.weekly().size()
	draw_rect(r, Color(col, 0.35) if ready else (Style.SELECTED if at else PANEL))
	draw_rect(r.grow(1.0) if at else r.grow(-0.5), col if at else Style.DIVIDER, false, 3.0 if at else 1.0)
	var s := "Spieler %d ist einverstanden" % (p + 1) if ready else "Spieler %d: So fliegen wir!" % (p + 1)
	var w := Widgets.text_width(s, 20)
	var x := r.get_center().x - w * 0.5
	Widgets.player_sign(self, Vector2(x - 18.0, r.get_center().y), 9.0, p)
	if ready:
		Symbols.draw(self, "haken", Vector2(x + w + 20.0, r.get_center().y), 9.0, GOOD)
	_text(Vector2(x, r.position.y + 32.0), s, 20)
	if p == 0:
		hits.append([r, func() -> void:
			cursors[0] = camp.weekly().size()
			choose(0, cursors[0])])


## Tasten mit Text, mittig zwischen x und x + width.
func _draw_keys(p: int, x: float, width: float, y: float, entries: Array) -> void:
	var layout := Widgets.keys_layout(entries, 9999.0)
	var last: Array = entries[-1]
	var all: float = layout[entries.size() - 1].x + Widgets.key_width(last[0]) + 6.0 + Widgets.text_width(last[1], Style.SMALL)
	Widgets.keys(self, Vector2(x + (width - all) * 0.5, y), entries, layout, 1.0, Controls.on_pad(p))
