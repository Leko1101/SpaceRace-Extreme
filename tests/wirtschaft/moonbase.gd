extends RefCounted
## So nutzt das Team die Mondbasis: Grundriss nach den Zielen, Module fliegen und besetzen, Waren holen, Mondfähre, verkaufen.
const Advisor = preload("res://scripts/advisor.gd")
const Campaign = preload("res://scripts/campaign.gd")
const Goods = preload("res://scripts/goods.gd")
const Moon = preload("res://scripts/production/moon.gd")
const Parts = preload("res://scripts/parts.gd")
const Skill = preload("res://tests/wirtschaft.gd")

const NEED := 2500.0       # Δv bis auf den Boden. Mit vollem Tank an der Station reicht weniger
const REFILLED := 2150.0
const BARE := 0.7          # so viel seltener klappt es ohne Landebeine: weicher als 6 m/s
const BACK := 0.85         # der Rückflug mit Waren kann auch noch schiefgehen
const PER_WEEK := 2        # so viele Mondflüge macht jeder höchstens in einer Woche
## Oberstufen und Unterstufen, aus denen ein Mensch seine Mondrakete baut. Nur Teile, die das Team hat.
const TOPS := [["tank_m", "funke"], ["tank_m", "wespe"], ["tank_m", "luna"], ["tank_m", "tank_m", "wespe"], ["tank_m", "tank_m", "luna"], ["tank_l", "wespe"], ["tank_l", "luna"]]
const LOWS := [["tank_m", "tank_m", "merkur"], ["tank_l", "merkur"], ["tank_l", "tank_m", "merkur"], ["tank_m", "tank_m", "titan"], ["tank_l", "tank_l", "titan"], ["tank_xl", "titan"]]

var flown := {}            # Person -> [Woche, Flüge]
static var memo := {}

## Wie nah ein Grundriss an den Zielen ist. Auch eine halbe Kette zählt etwas, sonst fände die Suche nie den Anfang.
static func fitness(b, list: Array, goal: Dictionary) -> float:
	var m: Dictionary = b.measure(list); var sum := -0.12 * maxf(0.0, m["bedarf"] - m["strom"]) + 0.02 * minf(4.0, m["strom"] - m["bedarf"])
	for k in goal: sum += minf(1.0, float(m[k]) / goal[k])
	for g in Moon.CHAINS:
		var best := 0.0
		for x in list: if x["type"] in Moon.MINES and not b.ore(x["x"]).is_empty() and b.ore(x["x"])[0] == Moon.CHAINS[g][0]: best = maxf(best, 0.06 + 0.02 * b.ore(x["x"])[1])
		sum += best + 0.02 * float(m["goods"][g])
	return sum

## Ganzer Bauplan bis zum Ziel, die Module in der Reihenfolge, in der sie Halt finden: [[Art, Feld], ...].
## Verfolgt immer die besten Ansätze gleichzeitig, weil eine Kette erst mit dem zweiten Modul etwas bringt.
static func plan(b) -> Array:
	var kind: String = b.project["kind"]; var goal: Dictionary = b.goal(kind); var id := JSON.stringify([b.site, kind, goal])
	if memo.has(id): return memo[id]
	var own: Array = b.modules; var beam: Array = [[0.0, []]]; var out: Array = []
	for depth in 9:
		var next := {}
		for old in beam:
			b.modules = own.slice(0, 1) + old[1].map(func(n): return {"uid": "p%d" % old[1].find(n), "type": n[0], "x": n[1].x, "y": n[1].y, "name": "", "state": "plan"})
			for x in b.COLS:
				for y in b.ROWS:
					if b.place_problem("", Vector2i(x, y)) != "": continue
					for t in b.allowed():
						if t in ["dock", "wohnen"] and not goal.has("platz") or t in Moon.MINES and (b.ore(x).is_empty() or not b.rock(Vector2i(x, y + 1)) and y < b.ROWS - 1): continue
						var list: Array = b.modules + [{"uid": "neu", "type": t, "x": x, "y": y, "name": "", "state": "plan"}]
						var names: Array = list.map(func(m): return "%s%d%d" % [m["type"], m["x"], m["y"]]); names.sort(); var same := "".join(names)
						if next.has(same): continue
						next[same] = [fitness(b, list, goal), old[1] + [[t, Vector2i(x, y)]]]
						if out.is_empty() and b.checklist(list).all(func(r): return r[3]): out = next[same][1]
		if not out.is_empty(): break
		beam = next.values(); beam.sort_custom(func(l, r): return l[0] > r[0]); beam = beam.slice(0, 25)
	b.modules = own; memo[id] = out
	return out

## Beste Rakete mit dieser Nutzlast, die von der Rampe kommt.
static func reach(team, head: Array) -> float:
	if not head.all(func(id): return team.owns(id)) or not team.owns("trenner"): return 0.0
	var best := 0.0
	for t in TOPS:
		for l in LOWS:
			if not (t + l).all(func(id): return team.owns(id)): continue
			var st: Array = Parts.stage_stats(head + t + ["trenner"] + l, team.levels)
			if st[0]["mass"] > team.pad_limit() or st[0]["twr"] < 1.15: continue
			best = maxf(best, st.reduce(func(sum, q): return sum + q["dv"], 0.0))
	return best

func turn(c, i: int) -> void:
	var b = c.team.base
	if b.site == "": return
	if b.open():
		if not b.project.is_empty() and b.modules.size() == b.built().size() and not b.complete():
			for n in plan(b):
				if b.at(n[1]).is_empty(): c.add_module(i, n[0], n[1], b); break
		for m in b.modules.duplicate():
			if m["state"] == "plan" and c.parts_problem(m["uid"]) == "": c.build_from_parts(i, m["uid"]); break
			if m["state"] == "plan" and c.team.level("fracht") > 0 and c.team.money > c.module_price(m["uid"]) + 200: c.build_module(i, m["uid"]); break
		if b.lines < 1 and c.line_problem(b) == "" and c.team.money > 1500: c.set_lines(i, 1, b)
		# Wer frei ist oder nur auf der Station hilft, geht in die Kette auf dem Mond
		for m in b.built():
			if not b.TYPES[m["type"]].has("job") or c.team.crew.worker(m["uid"]) != "": continue
			for id in c.team.crew.members:
				if c.team.crew.jobs[id] == "": c.team.crew.assign(id, m["uid"], b); break
	if b.project.is_empty() or not b.open():
		for g in Goods.KEYS:
			while c.team.goods[g] > (4 if g == "bauteile" and not c.team.station.project.is_empty() else 0): c.sell(i, g)
	else:
		for g in ["schmuck", "treibstoff"]:
			while c.team.goods[g] > 0: c.sell(i, g)

func fly(c, i: int, skill: String, score: float, out: Dictionary) -> bool:
	var b = c.team.base; var s: Array = Skill.SKILL[skill]
	if b.site == "" or (flown.get(i, [0, 0])[0] == c.week and flown[i][1] >= PER_WEEK): return false
	var legs: Array = ["beine"] if c.team.owns("beine") else []
	var need: float = REFILLED if c.team.station.measure(c.team.station.built())["tank"] >= 50 else NEED
	var chance: float = s[4] * (1.0 if not legs.is_empty() else BARE)
	var ready: Array = b.ready_modules()
	var head: Array = ["sonde"] if c.team.owns("sonde") else ["kapsel"]
	if not ready.is_empty() and reach(c.team, head + [ready[0]] + legs) >= need and score < 2500.0 * chance:
		go(c, i, [ready[0]], out)
		if randf() < chance: c.land_module(i, ready[0], 12.0 if randf() < s[4] * 0.5 else 80.0); out["landed"] += 1
		else: c.lose_module(ready[0])
		end(c, i, out); return true
	# Waren holt man selbst, bis die Mondfähre fährt, und danach nur, wenn sich ein Stapel lohnt
	if Goods.count(b.goods) >= (3 if b.pickups < Goods.PICKUPS else 8) and score < 1500.0 * chance and reach(c.team, ["kapsel", "schirm", "hitzeschild"] + legs) >= need + 250.0:
		go(c, i, [], out); var got: Dictionary = c.load_goods(i, Goods.CARRY)["goods"]
		if randf() < chance * BACK: c.bring_home(i, got); out["pickups"] += 1
		end(c, i, out); return true
	return false

func go(c, i: int, cargo: Array, out: Dictionary) -> void:
	flown[i] = [c.week, flown[i][1] + 1 if flown.has(i) and flown[i][0] == c.week else 1]
	c.launch(i, cargo); out["flights"] += 1

func end(c, i: int, out: Dictionary) -> void:
	c.progs[i].settle_flight(1.1e6, {"orbit": true, "soi": true}); c.land(i, 1.8 * Campaign.DAY); mark(c, out)

static func mark(c, out: Dictionary) -> void:
	if out["base"] == 99 and c.team.base.open(): out["base"] = c.week
	if out["basedone"] == 99 and not c.team.base.finished.is_empty(): out["basedone"] = c.week
