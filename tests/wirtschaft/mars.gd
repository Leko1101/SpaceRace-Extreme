extends RefCounted
## So nutzt das Team die Marsstadt: Grundriss mit Kuppeln und Eis, Module im Startfenster fliegen, Stellen besetzen, die Baufabrik weiterbauen lassen.
const Campaign = preload("res://scripts/campaign.gd")
const Mond = preload("res://tests/wirtschaft/moonbase.gd")
const Skill = preload("res://tests/wirtschaft.gd")

const NEED := 2500.0       # Δv bis auf den Boden der Stadt, ohne Rückflug: 1600 in die Umlaufbahn, 360 zum Mars, der Rest zum Zielen und Landen
const PER_WEEK := 2        # so viele Module fliegt jeder höchstens in einer Woche
const HARD := 0.85         # so viel schwerer als am Mond ist es: Korridor treffen, in der Luft bremsen und am Schirm zum Platz gleiten
const TRIP := 50.0         # Tage bis zur Landung
const WIDTH := 60          # so viele Ansätze verfolgt die Suche nach dem Grundriss gleichzeitig,
const ALIKE := 4           # davon höchstens so viele aus denselben Modulen, sonst verdrängen Spiegelungen alles andere

var flown := {}            # Person -> [Woche, Modulflüge]
static var memo := {}

## Wie nah ein Grundriss an den Zielen ist. Eine Kuppel zählt schon, bevor etwas daneben steht. Billig zählt ein wenig mit.
static func fitness(y, list: Array, goal: Dictionary) -> float:
	var m: Dictionary = y.measure(list); var sum: float = -0.12 * m["dark"].size()
	for k in goal: sum += minf(1.0, float(m[k]) / goal[k])
	if goal.has("platz") and list.any(func(x): return x["type"] in y.DOMES): sum += 0.1
	if list.any(func(x): return x["type"] == y.projects[y.project["kind"]]["special"]): sum += 0.1
	for x in list: sum -= 0.0002 * y.types[x["type"]]["cost"]
	return sum

## Ganzer Bauplan bis zum Ziel: [[Art, Feld], ...]. Genommen wird der billigste unter denen mit den wenigsten Modulen.
static func plan(y) -> Array:
	var there: Array = y.modules.map(func(m): return "%s%d%d" % [m["type"], m["x"], m["y"]]); there.sort()
	var goal: Dictionary = y.goal(y.project["kind"]); var id := JSON.stringify([y.project["kind"], goal, there])
	if memo.has(id): return memo[id]
	var own: Array = y.modules; var beam: Array = [[0.0, []]]; var out: Array = []; var top := -INF; var close: Array = [-INF, []]
	for depth in 9:
		var next := {}
		for old in beam:
			y.modules = own.duplicate(); for n in old[1]: y.modules.append(draft(y, n))
			for n in options(y):
				var list: Array = y.modules + [draft(y, n)]
				var names: Array = list.map(func(m): return "%s%d%d" % [m["type"], m["x"], m["y"]]); names.sort(); var same := "".join(names)
				if next.has(same): continue
				next[same] = [fitness(y, list, goal), old[1] + [n]]
				if next[same][0] > top and y.checklist(list).all(func(r): return r[3]): top = next[same][0]; out = next[same][1]
		if not out.is_empty() or next.is_empty(): break
		beam = varied(next.values())
		if beam[0][0] > close[0] + 0.001: close = beam[0]
	if out.is_empty(): out = close[1]
	y.modules = own; memo[id] = out
	return out

static func varied(list: Array) -> Array:
	list.sort_custom(func(l, r): return l[0] > r[0]); var seen := {}; var out: Array = []
	for e in list:
		var types: Array = e[1].map(func(n): return n[0]); types.sort(); var same := "".join(types); seen[same] = seen.get(same, 0) + 1
		if seen[same] <= ALIKE: out.append(e)
		if out.size() == WIDTH: break
	return out

## Alles, was ihr als Nächstes einzeichnen könntet, ohne Eisbohrer und Eislabor neben dem Eis.
static func options(y) -> Array:
	var out: Array = []
	for row in y.rows:
		for x in y.cols:
			var c := Vector2i(x, row)
			if y.place_problem("", c) != "": continue
			for t in y.allowed(): if not t in y.NEEDS_ICE or y.ice_at(c) > 0: out.append([t, c])
	return out

static func draft(y, n: Array) -> Dictionary:
	return {"uid": "p%s%s" % [n[1].x, n[1].y], "type": n[0], "x": n[1].x, "y": n[1].y, "name": y.types[n[0]]["name"], "state": "plan"}

## Was die Baufabrik als Nächstes hinstellen soll: Es bringt am meisten je Woche.
static func extend(y) -> Array:
	var best: Array = []; var top := worth(y, y.modules)
	for n in options(y):
		var value := worth(y, y.modules + [draft(y, n)])
		if value > top: top = value; best = n
	return best

static func worth(y, list: Array) -> float:
	var m: Dictionary = y.measure(list); return m["geld"] + 20.0 * m["wissen"] + 5.0 * minf(4.0, m["strom"] - m["bedarf"])

func turn(c, i: int) -> void:
	var y = c.team.projects["mars"]
	if y.modules.is_empty(): return
	if y.modules.size() == y.built().size():
		if not y.project.is_empty() and not y.complete(): for n in plan(y): c.add_module(i, n[0], n[1], y)
		elif y.project.is_empty() and y.built().any(func(m): return m["type"] == "baufabrik"): var n := extend(y); if not n.is_empty(): c.add_module(i, n[0], n[1], y)
	for m in y.modules.duplicate():
		if m["state"] != "plan" or y.project.is_empty(): continue      # nach dem Abschluss baut nur noch die Fabrik
		if c.parts_problem(m["uid"]) == "": c.build_from_parts(i, m["uid"])
		elif c.team.money > c.module_price(m["uid"]) + 200: c.build_module(i, m["uid"])
	if y.lines < 1 and not y.project.is_empty() and c.line_problem(y) == "" and c.team.money > 1500: c.set_lines(i, 1, y)
	for m in y.built():
		var free: Array = c.team.crew.members.filter(func(id): return c.team.crew.jobs[id] == "")
		if y.types[m["type"]].has("job") and c.team.crew.worker(m["uid"]) == "" and not free.is_empty(): c.team.crew.assign(free[0], m["uid"], y)

func fly(c, i: int, skill: String, score: float, out: Dictionary) -> bool:
	var y = c.team.projects["mars"]
	if y.modules.is_empty() or y.flight_problem(c) != "" or flown.get(i, [0, 0]) == [c.week, PER_WEEK]: return false
	var legs: Array = ["beine"] if c.team.owns("beine") else []; var chance: float = Skill.SKILL[skill][4] * HARD * (1.0 if not legs.is_empty() else Mond.BARE)
	var ready: Array = y.ready_modules().filter(func(uid): return y.approach(uid) >= 0)
	if ready.is_empty() or score >= 2500.0 * chance or Mond.reach(c.team, ["sonde" if c.team.owns("sonde") else "kapsel", "schirm", ready[0]] + legs) < NEED: return false
	flown[i] = [c.week, flown[i][1] + 1 if flown.has(i) and flown[i][0] == c.week else 1]; c.launch(i, [ready[0]]); out["flights"] += 1
	if randf() < chance: y.land(c, i, ready[0], 12.0 if randf() < chance * 0.5 else 80.0)
	else: c.lose_module(ready[0])
	c.progs[i].settle_flight(6.0e7, {"orbit": true}); c.land(i, TRIP * Campaign.DAY)
	return true
