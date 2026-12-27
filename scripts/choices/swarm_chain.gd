extends "res://scripts/choices/choice.gd"
## Welche Kette läuft mit dem Strom des Sonnenschwarms ohne Leute? Drei Karten, eine je Ware, mit dem, was eure Mondbasis heute kann.
## Dieselbe Frage kommt wieder, wenn ihr an der Sammelstation eine neue Wahl anmeldet.

const Goods = preload("res://scripts/goods.gd")
const Moon = preload("res://scripts/production/moon.gd")
const Production = preload("res://scripts/production/index.gd")
const Views = preload("res://scripts/views/index.gd")

const TALL := 150.0                 # Höhe des Bildes
const FIGURES := 52.0               # Höhe der Zahlen unten auf der Karte
const NOTE := "Neu wählen könnt ihr jede Woche: an der Sammelstation im Sonnenschwarm."


func title() -> String:
	return "Welche Kette läuft ohne Leute?"


# --- Was eine Kette ohne Leute bringt ------------------------------------------------------------

## Rechnet mit eurer Mondbasis von heute: now (Waren je Woche, wie es gerade läuft), then (ohne Leute an dieser Kette), worth (was
## then beim Verkauf bringt, ohne die Nachfrage der Woche), hands (wer dort gerade arbeitet) und missing (was fehlt, "" = nichts).
static func preview(c, good: String) -> Dictionary:
	var base = c.team.base
	var list: Array = base.built()
	var raw: String = Moon.CHAINS[good][0]
	var plant: String = Moon.CHAINS[good][1]
	var staff: Dictionary = base.here(c.team.crew.staff(c.week))
	var mines: Array = list.filter(func(m: Dictionary) -> bool: return m["type"] in Moon.MINES and not base.ore(m["x"]).is_empty() and base.ore(m["x"])[0] == raw)
	var plants: Array = list.filter(func(m: Dictionary) -> bool: return m["type"] == plant)
	var rest := staff.duplicate()
	var hands: Array = []
	for m in mines + plants:
		if staff.has(m["uid"]):
			hands.append(staff[m["uid"]])
			rest.erase(m["uid"])
	var had: Dictionary = base.chains
	base.chains = Production.chains(c)
	var now: float = base.measure(list, staff, c.team.crew)["goods"].get(good, 0.0)
	base.chains[good]["alone"] = true
	var whole := list.map(func(m: Dictionary) -> Dictionary: return m.merged({"hit": 0}, true))      # Meteoritentreffer sind zum Wochenende repariert
	var then: float = base.measure(whole, rest, c.team.crew)["goods"].get(good, 0.0)
	var better: float = base.chains[good]["price"] * (Goods.INES if "ines" in c.team.crew.members else 1.0)
	var missing := ""
	if plants.is_empty():
		missing = base.types[plant]["name"]
	elif mines.is_empty() and base.chains[good]["extra"] <= 0.0:
		missing = "Mine über %s" % Moon.RAW[raw]
	elif then <= 0.0:
		missing = "Strom auf dem Mond"
	base.chains = had
	return {"now": now, "then": then, "worth": roundi(then * Goods.LIST[good]["price"] * better), "hands": hands, "missing": missing}


## Die Zahlen für die Karte: [Beschriftung, Wert].
func figures(id: String) -> Array:
	var p := preview(camp, id)
	return [["je Woche", "%s → %s" % [W.number(snappedf(p["now"], 0.1)), W.number(snappedf(p["then"], 0.1))]], ["Verkaufswert", "%d €" % p["worth"]], ["werden frei", "%d" % p["hands"].size()]]


func card(id: String) -> Dictionary:
	var p := preview(camp, id)
	var chain: Array = Moon.CHAINS[id]
	var out := {"title": Production.chains(camp)[id]["name"], "desc": "Mine über %s, dazu: %s" % [Moon.RAW[chain[0]], camp.team.base.types[chain[1]]["name"]], "gain": "", "cost": ""}
	if p["missing"] != "":
		out["cost"] = "Noch entsteht nichts. Es fehlt: %s" % p["missing"]
		return out
	if not p["hands"].is_empty():
		out["gain"] = "Frei für andere Arbeit: %s" % ", ".join(p["hands"].map(func(who: String) -> String: return camp.team.crew.PEOPLE[who]["name"]))
	elif p["now"] <= 0.0:
		out["gain"] = "Steht heute still und läuft dann von allein"
	else:
		out["gain"] = "Läuft weiter von allein"
	if p["then"] < p["now"] - 0.01:
		out["cost"] = "Arbeiten sie woanders, entsteht weniger"
	return out


# --- Zeichnen ----------------------------------------------------------------------------

func draw() -> void:
	super.draw()
	W.text(draft, Vector2(0, draft.size.y - 72.0), NOTE, Style.SMALL, Style.DIM, HORIZONTAL_ALIGNMENT_CENTER, draft.size.x)


## Wie jede Karte, nur mit größerem Bild und den Zahlen unten.
func draw_card(r: Rect2, id: String) -> void:
	var c := card(id)
	var x := r.position.x + 20.0
	var wide := r.size.x - 40.0
	W.text(draft, Vector2(x, r.position.y + 34.0), W.fit(c["title"], 24, wide), 24)
	picture(Rect2(x, r.position.y + 48.0, wide, TALL), id)
	var y := r.position.y + 48.0 + TALL + 10.0
	y += W.para(draft, Vector2(x, y), wide, c["desc"], Style.DIM, HORIZONTAL_ALIGNMENT_LEFT, 2) + 8.0
	for k in [["gain", "haken", Style.GOOD], ["cost", "kreuz", Style.BAD]]:
		if c[k[0]] != "":
			Symbols.draw(draft, k[1], Vector2(x + 6.0, y + 10.0), 6.0, k[2])
			y += W.para(draft, Vector2(x + 22.0, y), wide - 22.0, c[k[0]], Style.TEXT, HORIZONTAL_ALIGNMENT_LEFT, 2) + 6.0
	_draw_figures(Rect2(x, r.end.y - 40.0 - FIGURES, wide, FIGURES), figures(id))


## Das Erste steht in Gold, darum geht es bei der Antwort.
func _draw_figures(r: Rect2, list: Array) -> void:
	var w := r.size.x / list.size()
	draft.draw_rect(r, Style.BACK)
	for i in list.size():
		W.text(draft, r.position + Vector2(i * w, 19), list[i][0], Style.SMALL, Style.DIM, HORIZONTAL_ALIGNMENT_CENTER, w)
		W.text(draft, r.position + Vector2(i * w, 42), list[i][1], Style.MEDIUM, Style.GOLD if i == 0 else Style.TEXT, HORIZONTAL_ALIGNMENT_CENTER, w)
		if i > 0:
			draft.draw_line(r.position + Vector2(i * w, 8), r.position + Vector2(i * w, 44), Style.DIVIDER, 1.0)


## Der Mond bei Nacht: Ein Strahl vom Schwarm versorgt Mine und Fabrik, die Ware läuft auf dem Band heraus, und niemand ist zu sehen.
## Fehlt euch noch etwas, bleibt alles dunkel. Läuft diese Kette schon ohne Leute, steht es oben im Bild.
func picture(r: Rect2, id: String) -> bool:
	var p := preview(camp, id)
	var on: bool = p["missing"] == ""
	var plant: String = Moon.CHAINS[id][1]
	draft.draw_rect(r, Style.SPACE)
	for i in 40:
		var h := absi(hash(i * 53 + 7))
		draft.draw_circle(r.position + Vector2(h % int(r.size.x), (h >> 11) % int(r.size.y * 0.7)), 0.6 + (h >> 20) % 2 * 0.5, Color(1, 1, 1, 0.3))
	var ground := r.position.y + r.size.y * 0.74
	var mine := Vector2(r.position.x + r.size.x * 0.2, ground - 19.0)
	var factory := Vector2(r.position.x + r.size.x * 0.52, ground - 19.0)
	var mirror := Vector2(r.position.x + r.size.x * 0.36, r.position.y + 24.0)
	if on:
		for to: Vector2 in [mine, factory]:
			draft.draw_colored_polygon(PackedVector2Array([mirror + Vector2(-3, 0), mirror + Vector2(3, 0), to + Vector2(22, 0), to + Vector2(-22, 0)]), Color(Style.SUN, 0.16 + 0.03 * sin(draft.age * 2.0)))
	for k in 3:
		var at := mirror + Vector2((k - 1) * 17.0, absf(k - 1.0) * 4.0)
		draft.draw_colored_polygon(PackedVector2Array([at + Vector2(-6, -4), at + Vector2(6, -4), at + Vector2(4, 4), at + Vector2(-8, 4)]), Style.SUN if on else Style.SCRAP_DARK)
	draft.draw_rect(Rect2(r.position.x, ground, r.size.x, r.end.y - ground), Style.MOON_GROUND.darkened(0.55))
	draft.draw_line(Vector2(r.position.x, ground), Vector2(r.end.x, ground), Style.MOON_GROUND.darkened(0.2), 2.0)
	_draw_ore(Rect2(mine.x - 34.0, ground + 8.0, 68.0, r.end.y - ground - 14.0), id)
	var look = Views.of(camp.team.base.key)
	for part: Array in [[mine, "mine"], [factory, plant]]:
		draft.draw_set_transform(part[0], 0.0, Vector2.ONE * 7.5)
		look.module(draft, part[1], Craft.PAINT[0], on)
	draft.draw_set_transform(Vector2.ZERO)
	_draw_belt(Vector2(factory.x + 24.0, ground - 6.0), r.end.x - 8.0, id, on)
	if project.chain_alone() == id:
		W.text(draft, r.position + Vector2(0, 20), "läuft jetzt ohne Leute", Style.SMALL, Style.GOLD, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 10.0)
	draft.draw_rect(r.grow(-0.5), Style.DIVIDER, false, 1.0)
	return true


## Der Rohstoff im Boden unter der Mine.
func _draw_ore(r: Rect2, id: String) -> void:
	var col: Color = {"treibstoff": Style.SNOW, "bauteile": Style.SCRAP, "schmuck": Style.TARGET}[id]
	for i in 7:
		var h := absi(hash(i * 29 + 3))
		var c := r.position + Vector2((i + 0.5) / 7.0 * r.size.x, 4.0 + h % maxi(1, int(r.size.y - 8.0)))
		draft.draw_colored_polygon(PackedVector2Array([c + Vector2(-4, 1), c + Vector2(0, -4), c + Vector2(4, 0), c + Vector2(1, 4)]), col)


## Das Band nach rechts. Läuft die Kette, wandern die Waren darauf.
func _draw_belt(from: Vector2, right: float, id: String, on: bool) -> void:
	draft.draw_line(from, Vector2(right, from.y), Style.SCRAP_DARK, 4.0)
	for i in 3:
		var t := fposmod((draft.age * 0.12 if on else 0.0) + (i + 0.5) / 3.0, 1.0)
		var at := Vector2(lerpf(from.x + 12.0, right - 12.0, t), from.y - 12.0)
		Symbols.draw(draft, id, at, 9.0, Color(Style.GOLD if on else Style.SCRAP_DARK, minf(1.0, minf(t, 1.0 - t) * 8.0)))
