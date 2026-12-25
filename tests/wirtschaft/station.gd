extends RefCounted
## So nutzt das Team die Raumstation: Grundriss nach den Projektzielen, Module bauen, fliegen und besetzen.
const Advisor = preload("res://scripts/advisor.gd")
const Parts = preload("res://scripts/parts.gd")
const Campaign = preload("res://scripts/campaign.gd")
const Skill = preload("res://tests/wirtschaft.gd")

const PER_WEEK := 2        # so viele Module fliegt jeder höchstens in einer Woche
var flown := [[0, 0], [0, 0]]     # je Person: Woche und Modulflüge darin
static var memo := {}

## Wie nah ein Grundriss an den Zielen ist. Fehlender Strom zählt dagegen.
static func fitness(St, list: Array, goal: Dictionary) -> float:
	var m: Dictionary = St.measure(list)
	var sum := -0.12 * maxf(0.0, m["bedarf"] - m["strom"]) + 0.02 * minf(4.0, m["strom"] - m["bedarf"]) - 0.02 * absf(m["spin"])
	for k in goal: sum += minf(1.0, float(m[k]) / goal[k])
	return sum

## Nächstes sinnvolles Modul für das Projekt: probiert jede Art auf jedem Feld, auch mit einem Solarmodul dazu.
static func next_module(st) -> Array:
	var id := JSON.stringify([st.project["kind"], st.finished.size(), st.modules.map(func(m): return [m["type"], m["x"], m["y"]])])
	if memo.has(id): return memo[id]
	var goal: Dictionary = st.goal(st.project["kind"]); var best := []; var top: float = fitness(st, st.modules, goal) + 0.001
	for x in st.COLS:
		for y in st.ROWS:
			if st.place_problem("", Vector2i(x, y)) != "": continue
			for t in st.allowed():
				var f: float = fitness(st, st.modules + [{"uid": "neu", "type": t, "x": x, "y": y, "name": ""}], goal)
				if f > top: top = f; best = [t, Vector2i(x, y)]
	memo[id] = best
	return best

## Zeichnet das nächste Modul ein, baut es, wenn das Konto es hergibt, und verteilt die Leute auf die Module.
func turn(c, i: int) -> void:
	var st = c.team.station
	if st.project.is_empty() or c.team.level("fracht") == 0: return
	if st.modules.size() == st.built().size() and not st.complete():
		var n: Array = next_module(st)
		if not n.is_empty(): c.add_module(i, n[0], n[1])
	for m in st.modules.duplicate():
		if m["state"] == "plan" and Parts.moon and c.parts_problem(m["uid"]) == "": c.build_from_parts(i, m["uid"]); break
		if m["state"] == "plan" and c.team.money > c.module_price(m["uid"]) + 200: c.build_module(i, m["uid"]); break
	if st.lines < 1 and st.manual >= 2 and c.team.money > 2500: c.set_lines(i, 1)
	for m in st.built():
		if st.TYPES[m["type"]].has("job") and c.team.crew.worker(m["uid"]) == "":
			for id in c.team.crew.members:
				if c.team.crew.jobs[id] == "": c.team.crew.assign(id, m["uid"], st); break

## Wartet ein Modul, fliegt es mit, sobald die Rakete zur Station reicht und kein wertvollerer Auftrag offen ist.
func fly(c, i: int, skill: String, score: float, out: Dictionary) -> bool:
	var chance: float = Skill.SKILL[skill][2]; var cargo: Array = c.team.station.ready_modules()
	if cargo.is_empty() or Advisor.best_dv(c.team, "fracht") < 2000.0 or score >= 1500.0 * chance or flown[i] == [c.week, PER_WEEK]: return false
	flown[i] = [c.week, flown[i][1] + 1 if flown[i][0] == c.week else 1]; var at: int = c.day(); c.launch(i, [cargo[0]]); out["flights"] += 1
	if randf() < chance: c.dock_module(i, cargo[0]); if c.is_open(c.find("s_station")): c.complete(i, "s_station", at)
	else: c.lose_module(cargo[0])
	c.progs[i].settle_flight(60000.0, {"orbit": true}); c.land(i, 0.5 * Campaign.DAY)
	if out["project"] == 99 and c.team.station.finished.size() > 0: out["project"] = c.week
	if out["station"] == 99 and c.find("s_station")["done"] > 0: out["station"] = c.week
	return true
