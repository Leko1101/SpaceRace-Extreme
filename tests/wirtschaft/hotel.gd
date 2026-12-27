extends RefCounted
## So nutzt das Team das Luxushotel: Grundriss nach Zielen und Sternen, Module fliegen oder aus Bauteilen setzen, Gäste sanft bringen, Wein im Garten.
const Advisor = preload("res://scripts/advisor.gd")
const Campaign = preload("res://scripts/campaign.gd")
const Skill = preload("res://tests/wirtschaft.gd")

const NEED := 2050.0       # Δv bis zum Ring mit einem Modul an Bord
const PER_WEEK := 2        # so viele Module fliegt jeder höchstens in einer Woche
const GENTLE := 0.7        # so oft kommen Gäste an, ohne dass jemandem schlecht wird
const WIDTH := 16          # so viele Ansätze verfolgt die Suche nach dem Grundriss gleichzeitig

var flown := {}            # Person -> [Woche, Modulflüge]
var wish := {}             # Schwebebad -> Feld, in das es nach dem Andocken umzieht
static var memo := {}

## Wie nah ein Grundriss an den Zielen ist. Billig und ausgeglichen zählt ein wenig mit.
static func fitness(h, list: Array, goal: Dictionary) -> float:
	var m: Dictionary = h.measure(list); var sum: float = -0.01 * m["taumeln"]
	for k in goal: sum += minf(1.0, float(m[k]) / goal[k])
	for x in list: sum -= 0.0002 * h.types[x["type"]]["cost"]
	return sum

## Ganzer Bauplan bis zum Ziel in der Reihenfolge, in der die Module von außen herankommen: [[Art, Feld], ...].
## Nur ein Schwebebad darf dahin, wo kein Weg hinführt: Es dockt woanders an und zieht dann an die Nabe um, siehe turn().
## Genommen wird der billigste unter denen mit den wenigsten Modulen. Steht schon etwas, geht es von dort aus weiter.
## Wer das Spiel kennt, plant den halben Stern gleich ein, den der berühmte Gast später kosten kann.
## Findet die Suche keinen Weg bis zum Ziel, gilt der Plan, der am nächsten herankommt.
static func plan(h) -> Array:
	var there: Array = h.modules.map(func(m): return "%s%d%d" % [m["type"], m["x"], m["y"]]); there.sort()
	var id := JSON.stringify([h.project["kind"], h.goal(h.project["kind"]), h.dilemma_state == "stamm", h.comfort, there])
	if memo.has(id): return memo[id]
	var goal: Dictionary = h.goal(h.project["kind"]); var own: Array = h.modules; var treats: Dictionary = h.treats.duplicate(); for k in h.treats: h.treats[k] = 0
	var guest: String = h.dilemma_state; if guest != "stamm": h.dilemma_state = "ganz"
	var kinds: Array = h.allowed().filter(func(t): return t != "dock" or goal.has("docks"))
	var beam: Array = [[0.0, []]]; var out: Array = []; var top := -INF
	var close: Array = [-INF, []]
	for depth in 8:
		var next := {}
		for old in beam:
			h.modules = own.duplicate(); for n in old[1]: h.modules.append(draft(h, n))
			for x in h.cols:
				for y in h.rows:
					if h.place_problem("", Vector2i(x, y)) != "": continue
					var way: bool = h.open_out(h.modules, Vector2i(x, y))
					for t in kinds:
						if not way and t != "kurbad": continue
						var list: Array = h.modules + [draft(h, [t, Vector2i(x, y)])]
						var names: Array = list.map(func(m): return "%s%d%d" % [m["type"], m["x"], m["y"]]); names.sort(); var same := "".join(names)
						if next.has(same): continue
						next[same] = [fitness(h, list, goal), old[1] + [[t, Vector2i(x, y)]]]
						if next[same][0] > top and h.checklist(list).all(func(r): return r[3]): top = next[same][0]; out = next[same][1]
		if not out.is_empty(): break
		if next.is_empty(): break
		beam = next.values(); beam.sort_custom(func(l, r): return l[0] > r[0]); beam = beam.slice(0, WIDTH)
		if beam[0][0] > close[0] + 0.001: close = beam[0]
	if out.is_empty(): out = close[1]
	h.modules = own; h.treats = treats; h.dilemma_state = guest; memo[id] = out
	return out

static func draft(h, n: Array) -> Dictionary:
	return {"uid": "p%s%s" % [n[1].x, n[1].y], "type": n[0], "x": n[1].x, "y": n[1].y, "name": h.types[n[0]]["name"], "state": "plan"}

func turn(c, i: int) -> void:
	var h = c.team.projects["hotel"]
	if h.modules.is_empty(): return
	if not h.project.is_empty() and h.modules.size() == h.built().size() and not h.complete():
		for n in plan(h): c.add_module(i, n[0], n[1], h)
	for m in h.modules.duplicate():
		var here := Vector2i(m["x"], m["y"])
		if m["state"] == "gebaut" and wish.get(m["uid"], here) != here: c.move_module(i, m["uid"], wish[m["uid"]])
		elif m["type"] == "kurbad" and m["state"] == "plan" and h.approach(m["uid"]) < 0: detour(c, i, h, m)
	for m in h.modules.duplicate():
		if m["state"] == "plan" and c.parts_problem(m["uid"]) == "": c.build_from_parts(i, m["uid"])
		elif m["state"] == "plan" and h.approach(m["uid"]) >= 0 and c.team.money > c.module_price(m["uid"]) + 200: c.build_module(i, m["uid"])
	if h.lines < 1 and not h.project.is_empty() and c.line_problem(h) == "" and c.team.money > 1500: c.set_lines(i, 1, h)
	# In den Garten geht notfalls jemand von der Station, die übrigen Stellen bekommt, wer frei ist
	for m in h.built():
		if not h.types[m["type"]].has("job") or c.team.crew.worker(m["uid"]) != "": continue
		var free: Array = c.team.crew.members.filter(func(id): return c.team.crew.jobs[id] == "")
		if free.is_empty() and m["type"] == "garten": free = c.team.crew.members.filter(func(id): return not c.team.station.find(c.team.crew.jobs[id]).is_empty())
		if not free.is_empty(): c.team.crew.assign(free[0], m["uid"], h)
	if h.luxury() == "": h.decorate(c)

## Sucht einem Schwebebad ohne Weg ein Feld zum Andocken, von dem es umziehen kann.
func detour(c, i: int, h, m: Dictionary) -> void:
	var home := Vector2i(m["x"], m["y"])
	for y in h.rows:
		for x in h.cols:
			if c.move_module(i, m["uid"], Vector2i(x, y)) == "" and h.approach(m["uid"]) >= 0: wish[m["uid"]] = home; return
	c.move_module(i, m["uid"], home)

func fly(c, i: int, skill: String, score: float, out: Dictionary) -> bool:
	var h = c.team.projects["hotel"]
	if h.modules.is_empty(): return false
	var chance: float = Skill.SKILL[skill][2]; var ready: Array = h.ready_modules().filter(func(uid): return h.approach(uid) >= 0); var full: bool = flown.get(i, [0, 0]) == [c.week, PER_WEEK]
	if not ready.is_empty() and not full and Advisor.best_dv(c.team, "fracht") >= NEED and score < 2500.0 * chance:
		flown[i] = [c.week, flown[i][1] + 1 if flown.has(i) and flown[i][0] == c.week else 1]; c.launch(i, [ready[0]]); out["flights"] += 1
		if randf() < chance: c.dock_module(i, ready[0])
		else: c.lose_module(ready[0])
		return land(c, i, 0.5)
	# Gäste kommen nur dann hierher und nicht in die allgemeine Rechnung, damit ihre Anreise zählt
	for k in c.open_contracts():
		if k.get("target", "") != "hotel" or Advisor.missing(c.team, k) != "" or k["money"] * chance < score * 0.98: continue
		var day: int = c.day(); c.launch(i, []); out["flights"] += 1
		if randf() < chance: c.complete(i, k["id"], day); h.welcome(1.0 if randf() < GENTLE else h.GENTLE)
		return land(c, i, 0.4)
	return false

func land(c, i: int, days: float) -> bool:
	c.progs[i].settle_flight(60000.0, {"orbit": true}); c.land(i, days * Campaign.DAY)
	return true
