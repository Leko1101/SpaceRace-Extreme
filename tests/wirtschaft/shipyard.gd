extends RefCounted
## So nutzt das Team die Raumwerft: Grundriss mit freiem Baudock, Module fliegen oder aus Bauteilen setzen, Asteroiden für die Schmelze holen.
const Advisor = preload("res://scripts/advisor.gd")
const Campaign = preload("res://scripts/campaign.gd")
const Skill = preload("res://tests/wirtschaft.gd")

const NEED := 2050.0       # Δv bis zur Werft mit einem Modul an Bord, sie kreist fast so hoch wie die Station
const HUNT := 2700.0       # Δv für einen Asteroiden: hin, greifen und mit ihm bis zur Werft bremsen
const PER_WEEK := 2        # so viele Module fliegt jeder höchstens in einer Woche
const GRAB := 0.8          # so viel schwerer als Andocken ist es, einen Asteroiden zu greifen und heimzubringen
const ORE := 120.0         # € je Ladung Erz: Zwei ergeben ein Rumpfstück, und das ist zwei Bauteile wert
const WIDTH := 16          # so viele Ansätze verfolgt die Suche nach dem Grundriss gleichzeitig

var flown := {}            # Person -> [Woche, Modulflüge]
static var memo := {}

## Wie nah ein Grundriss an den Zielen ist. Billig zählt ein wenig mit.
static func fitness(y, list: Array, goal: Dictionary) -> float:
	var m: Dictionary = y.measure(list); var sum: float = -0.12 * m["dark"].size() - (0.0 if m["passt"] else 1.0)
	for k in goal: sum += minf(1.0, float(m[k]) / goal[k])
	for x in list: sum -= 0.0002 * y.types[x["type"]]["cost"]
	return sum

## Ganzer Bauplan bis zum Ziel: [[Art, Feld], ...], jedes Modul hat beim Andocken einen freien Weg. Genommen wird der billigste unter denen
## mit den wenigsten Modulen. Findet die Suche keinen Weg bis zum Ziel, gilt der Plan, der am nächsten herankommt.
static func plan(y) -> Array:
	var there: Array = y.modules.map(func(m): return "%s%d%d" % [m["type"], m["x"], m["y"]]); there.sort()
	var id := JSON.stringify([y.project["kind"], y.goal(y.project["kind"]), there])
	if memo.has(id): return memo[id]
	var goal: Dictionary = y.goal(y.project["kind"]); var own: Array = y.modules
	var beam: Array = [[0.0, []]]; var out: Array = []; var top := -INF; var close: Array = [-INF, []]
	for depth in 9:
		var next := {}
		for old in beam:
			y.modules = own.duplicate(); for n in old[1]: y.modules.append(draft(y, n))
			for row in y.rows:
				for x in y.cols:
					var c := Vector2i(x, row)
					if y.in_hull_dock(c) or y.place_problem("", c) != "" or not open_way(y, c): continue
					for t in y.allowed():
						var list: Array = y.modules + [draft(y, [t, c])]
						var names: Array = list.map(func(m): return "%s%d%d" % [m["type"], m["x"], m["y"]]); names.sort(); var same := "".join(names)
						if next.has(same): continue
						next[same] = [fitness(y, list, goal), old[1] + [[t, c]]]
						if next[same][0] > top and y.checklist(list).all(func(r): return r[3]): top = next[same][0]; out = next[same][1]
		if not out.is_empty() or next.is_empty(): break
		beam = next.values(); beam.sort_custom(func(l, r): return l[0] > r[0]); beam = beam.slice(0, WIDTH)
		if beam[0][0] > close[0] + 0.001: close = beam[0]
	if out.is_empty(): out = close[1]
	y.modules = own; memo[id] = out
	return out

static func draft(y, n: Array) -> Dictionary:
	return {"uid": "p%s%s" % [n[1].x, n[1].y], "type": n[0], "x": n[1].x, "y": n[1].y, "name": y.types[n[0]]["name"], "state": "plan"}

## Führt von außen ein gerader Weg hierher, der an einem Nachbarn endet?
static func open_way(y, c: Vector2i) -> bool:
	for d in y.DIRS:
		if y.find_at(y.modules, c - d).is_empty(): continue
		var step: Vector2i = c + d
		while y.inside(step) and y.find_at(y.modules, step).is_empty(): step += d
		if not y.inside(step): return true
	return false

func turn(c, i: int) -> void:
	var y = c.team.projects["shipyard"]
	if y.modules.is_empty(): return
	if not y.project.is_empty() and y.modules.size() == y.built().size() and not y.complete():
		for n in plan(y): c.add_module(i, n[0], n[1], y)
	for m in y.modules.duplicate():
		if m["state"] != "plan": continue
		if c.parts_problem(m["uid"]) == "": c.build_from_parts(i, m["uid"])
		elif y.approach(m["uid"]) >= 0 and c.team.money > c.module_price(m["uid"]) + 200: c.build_module(i, m["uid"])
	if y.lines < 1 and not y.project.is_empty() and c.line_problem(y) == "" and c.team.money > 1500: c.set_lines(i, 1, y)
	# Wer schmilzt, geht vor: Dorthin kommt notfalls jemand von der Station. Die übrigen Stellen bekommt, wer frei ist
	var jobs: Array = y.built().filter(func(m): return y.types[m["type"]].has("job") and c.team.crew.worker(m["uid"]) == "")
	jobs.sort_custom(func(l, r): return y.SMELTERS.get(l["type"], 0) > y.SMELTERS.get(r["type"], 0))
	for m in jobs:
		var free: Array = c.team.crew.members.filter(func(id): return c.team.crew.jobs[id] == "")
		if free.is_empty() and y.SMELTERS.has(m["type"]) and y.ore > 0: free = c.team.crew.members.filter(func(id): return not c.team.station.find(c.team.crew.jobs[id]).is_empty())
		if not free.is_empty(): c.team.crew.assign(free[0], m["uid"], y)

func fly(c, i: int, skill: String, score: float, out: Dictionary) -> bool:
	var y = c.team.projects["shipyard"]
	if y.modules.is_empty(): return false
	var chance: float = Skill.SKILL[skill][2]; var ready: Array = y.ready_modules().filter(func(uid): return y.approach(uid) >= 0); var full: bool = flown.get(i, [0, 0]) == [c.week, PER_WEEK]
	if not ready.is_empty() and not full and Advisor.best_dv(c.team, "fracht") >= NEED and score < 2500.0 * chance:
		flown[i] = [c.week, flown[i][1] + 1 if flown.has(i) and flown[i][0] == c.week else 1]; c.launch(i, [ready[0]]); out["flights"] += 1
		if randf() < chance: c.dock_module(i, ready[0])
		else: c.lose_module(ready[0])
		return land(c, i, 0.5)
	# Ein Asteroid lohnt sich, sobald eine Schmelze steht. Der seltene bringt gleich Geld und wartet nicht
	var smelter: bool = y.built().any(func(m): return y.SMELTERS.has(m["type"]))
	var rocks: Array = y.asteroids(c).filter(func(a): return a["money"] > 0 or smelter and y.ore == 0)
	if rocks.is_empty() or Advisor.best_dv(c.team, "") < HUNT: return false
	var best: Dictionary = rocks[-1]; var gain: float = best["money"] + ORE * best["ore"]
	if gain * chance * GRAB < score: return false
	c.launch(i, []); out["flights"] += 1
	if randf() < chance * GRAB: c.claim(i, best["id"]); y.bring_in(c, i, best["id"])
	return land(c, i, 1.0)

func land(c, i: int, days: float) -> bool:
	c.progs[i].settle_flight(60000.0, {"orbit": true}); c.land(i, days * Campaign.DAY)
	return true
