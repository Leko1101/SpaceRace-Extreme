extends SceneTree
## Simuliert ganze Runden mit einem Team aus zwei Bots, um das Tempo der Wirtschaft zu prüfen.
## Geflogen wird nicht: Ob ein Auftrag machbar ist, entscheidet das Δv der besten Rakete, der Erfolg ein Würfel.
## Aufruf: godot --headless --path . -s tests/wirtschaft.gd   (einzelne Spielstärken laufen auch nebeneinander: -- mensch)
const Campaign = preload("res://scripts/campaign.gd")
const Parts = preload("res://scripts/parts.gd")
const Advisor = preload("res://scripts/advisor.gd")

const ORDER := ["satellit", "effizienz", "computer", "sponsoren", "booster", "leichtbau", "effizienz", "wespe", "fracht", "hitzeschild", "tank_l", "sonde", "kapsel_l", "duesen", "greifarm", "seitentank", "computer", "luna", "beine", "sponsoren", "effizienz", "leichtbau", "computer", "tank_xl", "rampe", "titan"]
## Erfolgschance je Schwierigkeit: [Hüpfer, Orbit, Station, Mond, Landung]. "partie" ist an der Partie vom 24.12.2026 geschätzt.
const SKILL := {"perfekt": [0.97, 0.95, 0.9, 0.9, 0.9], "mensch": [0.8, 0.55, 0.35, 0.35, 0.3], "partie": [0.85, 0.75, 0.65, 0.7, 0.75]}

## Montag: das Team nimmt die wertvollsten machbaren Aufträge an.
func deal(c, skill: String) -> void:
	var list: Array = c.weekly().filter(func(k): return Advisor.missing(c.team, k) == "")
	list.sort_custom(func(a, b): return worth(a, skill) > worth(b, skill))
	for k in list.slice(0, c.TAKE): c.toggle(0, k["id"])
	c.agree(0); c.agree(1)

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
func build(c, i: int) -> void:
	var st = c.team.station
	if st.project.is_empty() or c.team.level("fracht") == 0: return
	if st.modules.size() == st.built().size() and not st.complete():
		var n: Array = next_module(st)
		if not n.is_empty(): c.add_module(i, n[0], n[1])
	for m in st.modules:
		if m["state"] == "plan" and c.team.money > st.price(m["uid"], c.team.supplies > 0) + 200: c.build_module(i, m["uid"]); break
	if st.lines < 1 and st.manual >= 2 and c.team.money > 2500: c.set_lines(i, 1)
	for m in st.built():
		if st.TYPES[m["type"]].has("job") and c.team.crew.worker(m["uid"]) == "":
			for id in c.team.crew.members:
				if c.team.crew.jobs[id] == "": c.team.crew.assign(id, m["uid"], st); break

func worth(k: Dictionary, skill: String) -> float:
	var n: Array = Advisor.need(k)
	return (k["money"] + 20.0 * k["wissen"] + (3000.0 if k["id"] == "moon" else 0.0)) * SKILL[skill][n[1]]

func net(c, i: int, day: int) -> void:
	if c.team.net_size() >= 3 and c.is_open(c.find("s_net")): c.complete(i, "s_net", day)

func play(skill: String, sd: int, verbose: bool) -> Dictionary:
	seed(sd)
	var c = Campaign.new(sd); var kinds := ["industrie", "forschung", "menschen", "industrie", "forschung"]; c.decide()
	var order := ORDER.duplicate()
	var out := {"orbit": 99, "station": 99, "moon": 99, "flights": 0, "done": 0, "tech": 99, "project": 99, "modules": 0, "projects": 0}
	var flown := [0, 0]
	deal(c, skill)
	while not c.over:
		if c.week_finished():
			if verbose: print("  W%d: verdient %d, Geld %d, Wissen %d, Technik bis %s, gelungen %s" % [c.week, c.team.earned, c.team.money, c.team.wissen, order[0] if order.size() > 0 else "fertig", c.week_log.map(func(l): return l[1])])
			c.next_week()
			if c.over: break
			c.decide(kinds[c.team.station.finished.size() % 5])
			deal(c, skill)
		var i := 0 if c.starts_left(0) >= c.starts_left(1) else 1
		var p = c.progs[i]
		while order.size() > 0:
			var r = Parts.RESEARCH.filter(func(q): return q["id"] == order[0])[0]
			if not c.buy(i, r): break
			order.pop_front()
			if order.is_empty(): out["tech"] = c.week
		build(c, i)
		var best = null; var score := 0.0; var bn := []
		for k in c.open_contracts():
			var n: Array = Advisor.need(k)
			if Advisor.best_dv(c.team, n[3]) < (2150.0 if k["id"] == "moon" and c.team.station.measure(c.team.station.built())["tank"] >= 50 else n[0]): continue
			var v := worth(k, skill)
			if v > score: score = v; best = k; bn = n
		# Wartet ein Modul, fliegt es mit, sobald die Rakete zur Station reicht und kein wertvollerer Auftrag offen ist
		var cargo: Array = c.team.station.ready_modules()
		if cargo.size() > 0 and Advisor.best_dv(c.team, "fracht") >= 2000.0 and score < 1500.0 * SKILL[skill][2] and flown[i] != c.week:
			flown[i] = c.week; var at: int = c.day(); c.launch(i, [cargo[0]]); out["flights"] += 1
			if randf() < SKILL[skill][2]: c.dock_module(i, cargo[0]); if c.is_open(c.find("s_station")): c.complete(i, "s_station", at)
			else: c.lose_module(cargo[0])
			p.settle_flight(60000.0, {"orbit": true}); c.land(i, 0.5 * Campaign.DAY)
			if out["project"] == 99 and c.team.station.finished.size() > 0: out["project"] = c.week
			if out["station"] == 99 and c.find("s_station")["done"] > 0: out["station"] = c.week
			continue
		var day: int = c.day(); c.launch(i, [])
		var alt := 4000.0; var flags := {}; var days := 0.05
		out["flights"] += 1
		if best == null and c.team.has_part("satellit"):
			days = 0.4; alt = 30000.0
			if randf() < SKILL[skill][1]: p.add_sat(0, 40000.0); flags["orbit"] = true; net(c, i, day)
		elif best != null:
			days = bn[2]
			if randf() < SKILL[skill][bn[1]]:
				alt = {0: best.get("alt", best.get("lo", 5000.0)), 1: 30000.0 if best["type"] != "spot" else 5000.0, 2: 60000.0}.get(bn[1], 1.1e6)
				if bn[1] > 0 and best["type"] != "spot": flags["orbit"] = true
				if bn[1] > 2: flags["soi"] = true
				if best["type"] == "sat": p.add_sat(best["body"], (best["lo"] + best["hi"]) * 0.5); net(c, i, day)
				if best["type"] == "net": p.add_sat(0, 40000.0); net(c, i, day)
				if best["type"] == "salvage": c.salvage_find(i)
				if best["type"] == "dock" and best["target"] == "station": c.deliver(i)
				if best["type"] != "net": c.complete(i, best["id"], day)
				for k in c.open_contracts():      # leichte Aufträge auf dem Weg mitnehmen
					var n: Array = Advisor.need(k)
					if n[1] == 0 and n[0] < bn[0] and n[3] in ["", bn[3]]: c.complete(i, k["id"], day)
		for z in Parts.ZONES:
			if not c.team.zones.has(z["id"]) and (z["lo"] < alt and z["body"] == 0 or flags.has("soi")): c.team.zones[z["id"]] = true; c.team.wissen += z["wissen"]
		p.settle_flight(alt, flags)
		c.land(i, days * Campaign.DAY)
		for q in [["orbit", "s_orbit"], ["station", "s_station"], ["moon", "moon"]]:
			if out[q[0]] == 99 and c.find(q[1])["done"] > 0: out[q[0]] = c.week
	out["done"] = c.contracts.filter(func(k): return k["expires"] == 0 and k["done"] > 0).size()
	out["earned"] = c.team.earned; out["modules"] = c.team.station.built().size() - 1; out["projects"] = c.team.station.finished.size()
	return out

func _initialize() -> void:
	var only := OS.get_cmdline_user_args()
	for skill in (Array(only) if only.size() > 0 else SKILL.keys()):
		print("== ", skill); play(skill, 3, true)
		var all: Array = range(1, 41).map(func(sd): return play(skill, sd, false))
		var mid := func(k: String) -> String:
			var v: Array = all.map(func(r): return r[k]); v.sort()
			return "%d (%d bis %d)" % [v[20], v[4], v[35]]
		print("  40 Runden, Mitte (übliche Spanne), 99 = nie: Orbit W%s | Station W%s | Mondlandung W%s | Technik fertig W%s | Flüge %s | Meilensteine %s von 20 | verdient %s | erstes Projekt W%s | Module %s | Projekte %s" % ["orbit", "station", "moon", "tech", "flights", "done", "earned", "project", "modules", "projects"].map(func(k): return mid.call(k)))
	quit()
