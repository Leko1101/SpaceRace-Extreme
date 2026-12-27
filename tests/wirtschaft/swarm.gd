extends RefCounted
## So nutzt das Team den Sonnenschwarm: Spiegel nebeneinander nach oben, alles andere darunter, Module zur Sonne fliegen oder aus
## Bauteilen setzen. Ist der Schwarm fertig, läuft die Kette mit dem höchsten Erlös ohne Leute.
const Advisor = preload("res://scripts/advisor.gd")
const Campaign = preload("res://scripts/campaign.gd")
const Skill = preload("res://tests/wirtschaft.gd")

const NEED := 2400.0       # Δv von der Rampe zur Sonne und zurück, mit Reserve für eine Korrektur auf dem Heimweg
const PER_WEEK := 2        # so viele Module fliegt jeder höchstens in einer Woche
const DAYS := 85.0         # so lange ist ein Schiff unterwegs, siehe tests/bots/swarm_reise.gd
const BACK := 0.8          # so viele von denen, die aussetzen, kommen auch heil heim
## So nah setzen sie aus, vom Mittelpunkt der Sonne. Der Flugcomputer führt auf etwa 1,1e7, wer ungenau fliegt, bleibt weiter weg.
const NEAR := {"perfekt": 1.1e7, "partie": 1.3e7, "mensch": 1.6e7}
const HOPE := 0.5          # so nah an der Sonne rechnet das Team seine Spiegel beim Planen, siehe closeness() in projects/swarm.gd
const CHAIN := "schmuck"   # diese Kette läuft nach dem Projekt ohne Leute
const WIDTH := 24          # so viele Ansätze verfolgt die Suche nach dem Grundriss gleichzeitig

var flown := {}            # Person -> [Woche, Modulflüge]
static var memo := {}

## Wie nah ein Grundriss an den Zielen ist. Billig zählt ein wenig mit.
static func fitness(y, list: Array, goal: Dictionary) -> float:
	var m: Dictionary = y.measure(list); var sum: float = -0.1 * m["dark"].size() + 0.01 * minf(m["frei"], 10.0)
	for k in goal: sum += minf(1.0, float(m[k]) / goal[k])
	for x in list: sum -= 0.0002 * y.types[x["type"]]["cost"]
	return sum

## Ganzer Bauplan bis zum Ziel: [[Art, Feld], ...], mit den wenigsten Modulen und darunter der billigste. Findet die Suche keinen
## Weg bis zum Ziel, gilt der Plan, der am nächsten herankommt.
static func plan(y) -> Array:
	var there: Array = y.modules.map(func(m): return "%s%d%d%.1f" % [m["type"], m["x"], m["y"], m.get("close", 0.0)])
	var id := JSON.stringify([y.project["kind"], y.goal(y.project["kind"]), there])
	if memo.has(id): return memo[id]
	var goal: Dictionary = y.goal(y.project["kind"]); var own: Array = y.modules; var free: Array = []
	for row in y.rows: for x in y.cols: if y.place_problem("", Vector2i(x, row)) == "": free.append(Vector2i(x, row))
	var beam: Array = [[0.0, []]]; var out: Array = []; var top := -INF; var close: Array = [-INF, []]
	for depth in 9:
		var next := {}
		for old in beam:
			y.modules = own.duplicate(); for n in old[1]: y.modules.append(draft(y, n))
			for t in y.allowed():
				for c in free:
					if (t == y.MIRROR) != (c.y == 0) or c.y == 1 or y.place_problem("", c) != "": continue      # Spiegel stehen ganz oben, darunter bleibt eine Reihe leer
					var list: Array = y.modules + [draft(y, [t, c])]
					var names: Array = list.map(func(m): return "%s%d%d" % [m["type"], m["x"], m["y"]]); names.sort(); var same := "".join(names)
					if next.has(same): continue
					next[same] = [fitness(y, list, goal), old[1] + [[t, c]]]
					if next[same][0] > top and y.checklist(list).all(func(r): return r[3]): top = next[same][0]; out = next[same][1]
		if not out.is_empty() or next.is_empty(): break
		beam = next.values(); beam.sort_custom(func(l, r): return l[0] > r[0]); beam = beam.slice(0, WIDTH)
		if beam[0][0] > close[0] + 0.001: close = beam[0]
	if out.is_empty(): out = close[1]
	y.modules = own; out = out.filter(func(n): return n[0] == y.MIRROR) + out.filter(func(n): return n[0] != y.MIRROR); memo[id] = out
	return out

static func draft(y, n: Array) -> Dictionary:
	return {"uid": "p%s%s" % [n[1].x, n[1].y], "type": n[0], "x": n[1].x, "y": n[1].y, "name": y.types[n[0]]["name"], "state": "plan", "close": HOPE}

func turn(c, i: int) -> void:
	var y = c.team.projects["swarm"]
	if y.modules.is_empty(): return
	if y.chain_alone() != "": y.free_chain = CHAIN
	if not y.project.is_empty() and y.modules.size() == y.built().size() and not y.complete():
		for n in plan(y): c.add_module(i, n[0], n[1], y)
	for m in y.modules.duplicate():
		if m["state"] != "plan": continue
		if m["type"] != y.MIRROR and c.parts_problem(m["uid"]) == "": c.build_from_parts(i, m["uid"])      # Spiegel lieber selbst aussetzen, nah an der Sonne bringen sie mehr
		elif c.team.money > c.module_price(m["uid"]) + 200: c.build_module(i, m["uid"])
	if y.lines < 1 and not y.project.is_empty() and c.line_problem(y) == "" and c.team.money > 1500: c.set_lines(i, 1, y)
	for m in y.built():
		var free: Array = c.team.crew.members.filter(func(id): return c.team.crew.jobs[id] == "")
		if y.types[m["type"]].has("job") and c.team.crew.worker(m["uid"]) == "" and not free.is_empty(): c.team.crew.assign(free[0], m["uid"], y)

func fly(c, i: int, skill: String, score: float, out: Dictionary) -> bool:
	var y = c.team.projects["swarm"]
	if y.modules.is_empty(): return false
	var chance: float = Skill.SKILL[skill][2]; var ready: Array = y.ready_modules(); var full: bool = flown.get(i, [0, 0]) == [c.week, PER_WEEK]
	if ready.is_empty() or full or Advisor.best_dv(c.team, "fracht") < NEED or score >= 2500.0 * chance: return false
	flown[i] = [c.week, flown[i][1] + 1 if flown.has(i) and flown[i][0] == c.week else 1]; c.launch(i, [ready[0]]); out["flights"] += 1
	if randf() < chance: y.release(c, i, ready[0], NEAR[skill])
	else: c.lose_module(ready[0])
	# Ausgesetzt ist ausgesetzt, auch wenn der Heimweg misslingt. Dann fehlt nur, was die Landung bringt
	if randf() < BACK: c.progs[i].settle_flight(1.0e7, {"orbit": true})
	c.land(i, DAYS * Campaign.DAY)
	return true
