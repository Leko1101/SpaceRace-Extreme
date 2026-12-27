extends SceneTree
## Simuliert ganze Runden mit einem Team aus zwei Bots, um das Tempo der Wirtschaft zu prüfen.
## Geflogen wird nicht: Ob ein Auftrag machbar ist, entscheidet das Δv der besten Rakete, der Erfolg ein Würfel.
## Wie das Team ein Bauprojekt nutzt, steht je Projekt in tests/wirtschaft/, siehe dort beispiel.gd. Neue Dateien laufen von selbst mit.
## Aufruf: godot --headless --path . -s tests/wirtschaft.gd   (einzelne Spielstärken laufen auch nebeneinander: -- mensch)
const Campaign = preload("res://scripts/campaign.gd")
const Parts = preload("res://scripts/parts.gd")
const Projects = preload("res://scripts/projects/index.gd")
const Advisor = preload("res://scripts/advisor.gd")

const ORDER := ["satellit", "effizienz", "computer", "sponsoren", "booster", "leichtbau", "effizienz", "wespe", "fracht", "hitzeschild", "tank_l", "sonde", "kapsel_l", "duesen", "greifarm", "seitentank", "computer", "luna", "beine", "sponsoren", "effizienz", "leichtbau", "computer", "tank_xl", "rampe", "titan"]
const WAYS := ["forschung", "industrie", "menschen"]      # die Richtungen der Zukunftsprojekte, sie wechseln von Runde zu Runde
## Erfolgschance je Schwierigkeit: [Hüpfer, Orbit, Station, Mond, Landung]. "partie" ist an der Partie vom 24.12.2026 geschätzt.
const SKILL := {"perfekt": [0.97, 0.95, 0.9, 0.9, 0.9], "mensch": [0.8, 0.55, 0.35, 0.35, 0.3], "partie": [0.85, 0.75, 0.65, 0.7, 0.75]}

## Alle Dateien aus tests/wirtschaft/ in der Reihenfolge ihrer Namen.
static var STRATEGIES: Array = Array(DirAccess.get_files_at("res://tests/wirtschaft/")).filter(func(f): return f.ends_with(".gd")).map(func(f): return load("res://tests/wirtschaft/" + f))

## Montag: das Team nimmt die wertvollsten machbaren Aufträge an.
func deal(c, skill: String) -> void:
	var list: Array = c.weekly().filter(func(k): return Advisor.missing(c.team, k) == "")
	list.sort_custom(func(a, b): return worth(a, skill) > worth(b, skill))
	for k in list.slice(0, c.TAKE): c.toggle(0, k["id"])
	c.agree(0); c.agree(1)

func worth(k: Dictionary, skill: String) -> float:
	var n: Array = Advisor.need(k)
	return (k["money"] + 20.0 * k["wissen"] + (3000.0 if k["id"] == "moon" else 0.0)) * SKILL[skill][n[1]]

func net(c, i: int, day: int) -> void:
	if c.team.net_size() >= 3 and c.is_open(c.find("s_net")): c.complete(i, "s_net", day)

func play(skill: String, sd: int, verbose: bool) -> Dictionary:
	seed(sd)
	var c = Campaign.new(sd); var kinds := ["industrie", "forschung", "menschen", "industrie", "forschung"]; c.decide()
	var order := ORDER.duplicate()
	var out := {"orbit": 99, "station": 99, "moon": 99, "flights": 0, "done": 0, "tech": 99, "project": 99, "modules": 0, "projects": 0, "base": 99, "basedone": 99, "landed": 0, "pickups": 0, "goods": 0}
	c.log_events.clear()
	var plans: Array = STRATEGIES.map(func(t): return t.new())
	deal(c, skill)
	while not c.over:
		if c.last_ready(): c.launch_last(0); c.land(0, 150.0); out["flights"] += 1      # das Sternenschiff, an Geld und Wissen ändert es nichts
		if c.week_finished():
			if verbose: print("  W%d: verdient %d, Geld %d, Wissen %d, Technik bis %s, gelungen %s" % [c.week, c.team.earned, c.team.money, c.team.wissen, order[0] if order.size() > 0 else "fertig", c.week_log.map(func(l): return l[1])])
			c.next_week()
			for k in [["base", c.team.base.open()], ["basedone", not c.team.base.finished.is_empty()], ["project", not c.team.station.finished.is_empty()]]:
				if out[k[0]] == 99 and k[1]: out[k[0]] = c.week - 1      # über das Wochenende, mit Rover oder Frachtlinie
			if c.over: break
			# Richtung und Ort der Mondbasis wechseln von Runde zu Runde, damit keine Strategie unbemerkt feststeckt
			c.decide(WAYS[(sd + sd / 3) % 3] if not c.team.base.finished.is_empty() else kinds[(sd / 3 if c.plan["stage"] == "basis" else c.team.station.finished.size()) % 5], ["suedpol", "ebene", "hoehle"][sd % 3])
			deal(c, skill)
		var i := 0 if c.starts_left(0) >= c.starts_left(1) else 1
		var p = c.progs[i]
		while order.size() > 0:
			if c.team.level(order[0]) > 0 and Parts.RESEARCH.filter(func(q): return q["id"] == order[0])[0]["costs"].size() == c.team.level(order[0]): order.pop_front(); continue      # schon geschenkt
			var r = Parts.RESEARCH.filter(func(q): return q["id"] == order[0])[0]
			if not c.buy(i, r): break
			order.pop_front()
			if order.is_empty(): out["tech"] = c.week
		for t in plans: t.turn(c, i)
		var best = null; var score := 0.0; var bn := []
		for k in c.open_contracts():
			var n: Array = Advisor.need(k)
			if Advisor.best_dv(c.team, n[3]) < (2150.0 if k["id"] == "moon" and c.team.station.measure(c.team.station.built())["tank"] >= 50 else n[0]): continue
			var v := worth(k, skill)
			if v > score: score = v; best = k; bn = n
		var flew := false
		for t in plans:
			if t.fly(c, i, skill, score, out): flew = true; break
		if flew: continue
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
	# Je begonnenem Zukunftsprojekt: Richtung, Wochen seit der Mondbasis und die Woche, 99 = nicht fertig geworden
	out["future"] = Projects.future.filter(func(k): return c.team.projects[k].picked).map(func(k):
		var p = c.team.projects[k]; var done: int = 99 if p.finished.is_empty() else p.finished[0][1]
		return {"key": k, "kind": p.kind, "after": 99 if done == 99 else done - c.team.base.finished[0][1], "week": done, "earned": c.team.earned, "modules": p.built().size() - 1})
	out["goods"] = c.log_events.filter(func(e): return e[0] == "sell").reduce(func(sum, e): return sum + e[2]["money"], 0)
	return out

func _initialize() -> void:
	var only := OS.get_cmdline_user_args()
	for skill in (Array(only) if only.size() > 0 else SKILL.keys()):
		print("== ", skill); play(skill, 3, true)
		var all: Array = range(1, 41).map(func(sd): return play(skill, sd, false))
		var span := func(rows: Array, k: String) -> String:
			var v: Array = rows.map(func(r): return r[k]); v.sort()
			return "%d (%d bis %d)" % [v[v.size() / 2], v[v.size() / 10], v[v.size() * 7 / 8]]
		var mid := func(k: String) -> String: return span.call(all, k)
		print("  40 Runden, Mitte (übliche Spanne), 99 = nie: Orbit W%s | Station W%s | Mondlandung W%s | Technik fertig W%s | Flüge %s | Meilensteine %s von 20 | verdient %s | erstes Projekt W%s | Module %s | Projekte %s | Basislager W%s | Mondbasis fertig W%s | Module auf dem Mond %s | Abholungen %s | Waren verkauft für %s" % ["orbit", "station", "moon", "tech", "flights", "done", "earned", "project", "modules", "projects", "base", "basedone", "landed", "pickups", "goods"].map(func(k): return mid.call(k)))
		var future: Array = all.reduce(func(sum, r): return sum + r["future"], [])
		for key in Projects.future:
			for way in WAYS:
				var rows: Array = future.filter(func(f): return f["key"] == key and f["kind"] == way)
				if not rows.is_empty(): print("  %s, %s: in %d Runden begonnen, in %d fertig | Wochen nach der Mondbasis %s | fertig W%s | Module %s | verdient %s" % ([key, way, rows.size(), rows.filter(func(f): return f["week"] < 99).size()] + ["after", "week", "modules", "earned"].map(func(k): return span.call(rows, k))))
	quit()
