extends SceneTree
## Simuliert ganze Kampagnen mit zwei Bots, um das Tempo der Wirtschaft zu prüfen.
## Geflogen wird nicht: Ob ein Auftrag machbar ist, entscheidet das Δv der besten Rakete, der Erfolg ein Würfel.
## Aufruf: godot --headless --path . -s tests/wirtschaft.gd
const Campaign = preload("res://scripts/campaign.gd")
const Parts = preload("res://scripts/parts.gd")
const Advisor = preload("res://scripts/advisor.gd")

## Zum Abstimmen: Aufruf mit -- 0.8 rechnet mit 80 % Lohn für Meilensteine
var FACTOR := float(OS.get_cmdline_user_args()[0]) if OS.get_cmdline_user_args().size() > 0 else 1.0
const ORDER := ["rampe", "schirm", "tank_m", "sponsoren", "trenner", "merkur", "crew", "rampe", "satellit", "sonde", "wespe", "tank_l", "computer", "fracht", "duesen", "kapsel_l", "greifarm", "hitzeschild", "seitentank", "effizienz", "leichtbau", "crew", "sponsoren", "effizienz", "beine", "luna"]
## Erfolgschance je Schwierigkeit: [Hüpfer, Orbit, Station, Mond, Landung]. "partie" ist an der Partie vom 24.12.2026 geschätzt.
const SKILL := {"perfekt": [0.97, 0.95, 0.9, 0.9, 0.9], "mensch": [0.8, 0.55, 0.35, 0.35, 0.3], "partie": [0.85, 0.75, 0.65, 0.7, 0.75]}

func need(c: Dictionary) -> Array: return Advisor.need(c)
func best_dv(p, extra: String) -> float: return Advisor.best_dv(p, extra)

## Montag: jeder nimmt den wertvollsten machbaren Auftrag, beim Rest bietet er einen zufälligen Preis.
func deal(c, skill: String) -> void:
	while c.picker() >= 0:
		var i: int = c.picker(); var best := ""; var top := 0.0
		for k in c.weekly(-1):
			if Advisor.missing(c.progs[i], k) != "": continue
			var v: float = (k["money"] + 20.0 * k["wissen"]) * SKILL[skill][need(k)[1]]
			if v > top: top = v; best = k["id"]
		c.pick(i, best)
	if c.draft["stage"] != "gebote": return
	for i in 2:
		for k in c.weekly(-1):
			if Advisor.missing(c.progs[i], k) == "": c.draft["bids"][i][k["id"]] = randi_range(5, 13) * 10
	c.resolve_tender()

func net(c, i: int, time: float) -> void:
	var k = c.find("s_net")
	if c.progs[i].net_size() >= 3 and k in c.open_contracts(i): c.complete(i, "s_net", time)

func play(skill: String, sd: int, verbose: bool) -> Array:
	seed(sd)
	var c = Campaign.new(sd)
	var orders := [ORDER.duplicate(), ORDER.duplicate()]
	var fails := [0, 0]
	var lead3 := -1
	var gap := 1.0
	if FACTOR != 1.0:
		for k in c.contracts: if k["expires"] == 0: k["money"] = int(k["money"] * FACTOR)
	deal(c, skill)
	while c.winner < 0 and c.week < 40:
		if c.week_finished():
			if verbose: print("  W%d: verdient %d/%d, Wissen %d/%d, Geld %d/%d, Flüge %d/%d, Technik bis %s" % [c.week, c.progs[0].earned, c.progs[1].earned, c.progs[0].wissen, c.progs[1].wissen, c.progs[0].money, c.progs[1].money, c.progs[0].flights, c.progs[1].flights, orders.map(func(o): return o[0] if o.size() > 0 else "fertig")])
			if c.week == 3: lead3 = 0 if c.progs[0].earned > c.progs[1].earned else 1
			gap = float(maxi(c.progs[0].earned, c.progs[1].earned)) / maxf(mini(c.progs[0].earned, c.progs[1].earned), 1.0)
			c.next_week(); deal(c, skill)
		var i := 0 if c.clocks[0] <= c.clocks[1] else 1
		if c.is_waiting(i): i = 1 - i
		var p = c.progs[i]
		while orders[i].size() > 0:
			var r = Parts.RESEARCH.filter(func(q): return q["id"] == orders[i][0])[0]
			if not c.buy(i, r): break
			orders[i].pop_front()
		if c.launch_blocked(i): c.wait_day(i); continue
		var best = null; var score := 0.0; var bn := []
		for k in c.open_contracts(i):
			var n := need(k)
			if k["id"] == "moon" and p.has_module(Parts.DEPOT_LEVEL): n[0] = 2150.0      # unterwegs an der Station tanken
			if best_dv(p, n[3]) < n[0]: continue
			var v: float = (k["money"] + 20.0 * k["wissen"] + (100000.0 if k["id"] == "moon" else 0.0)) * SKILL[skill][n[1]] / ceilf(n[2])
			if v > score: score = v; best = k; bn = n
		if best != null:
			for k in 40: c.change_bet(i, best["id"], 1)      # wettet immer das Maximum
		var bet_id: String = c.bets[i].get("id", ""); var hit := false
		var alt := 4000.0; var flags := {}; var start: float = c.clocks[i]; var days := 0.05
		if best == null and p.has_part("satellit") and best_dv(p, "satellit") > 1700.0:
			days = 0.4; alt = 30000.0
			if randf() < SKILL[skill][1]: p.add_sat(0, 40000.0); flags["orbit"] = true; net(c, i, start + days)
		elif best != null:
			days = bn[2]
			if randf() < SKILL[skill][bn[1]]:
				hit = true
				alt = {0: best.get("alt", best.get("lo", 5000.0)), 1: 30000.0 if best["type"] != "spot" else 5000.0, 2: 60000.0}.get(bn[1], 1.1e6)
				if bn[1] > 0 and best["type"] != "spot": flags["orbit"] = true
				if bn[1] > 2: flags["soi"] = true
				if best["type"] == "sat": p.add_sat(best["body"], (best["lo"] + best["hi"]) * 0.5); net(c, i, start + days)
				if best["type"] == "net": p.add_sat(0, 40000.0); net(c, i, start + days)
				if best["type"] == "salvage": c.salvage_find(i)
				if best["type"] == "dock" and best["target"] == "station": p.supplies += 1
				if best["type"] != "net": c.complete(i, best["id"], start, 0.0, start + days)
				for k in c.open_contracts(i):      # leichte Aufträge auf dem Weg mitnehmen
					var n := need(k)
					if n[1] == 0 and n[0] < bn[0] and n[3] in ["", bn[3]]: c.complete(i, k["id"], start + days)
			else: fails[i] += 1
		for z in Parts.ZONES:
			if not p.zones.has(z["id"]) and (z["lo"] < alt and z["body"] == 0 or flags.has("soi")): p.zones[z["id"]] = true; p.wissen += z["wissen"]
		c.settle_bet(i, [bet_id] if hit else [])
		p.settle_flight(alt, flags)
		if randf() < 0.4: c.duel["scores"][i] = randf() * 100.0
		c.after_flight(i, start, days * Campaign.DAY)
	return [c.week, c.progs[0].flights, c.progs[1].flights, c.winner, lead3, gap]

func _initialize() -> void:
	for skill in SKILL:
		print("== ", skill); play(skill, 3, true)
		var weeks: Array = []; var flights: Array = []
		var turned := 0; var gaps := 0.0
		for sd in range(1, 41):
			var r := play(skill, sd, false)
			if r[3] != r[4]: turned += 1
			gaps += r[5] / 40.0
			weeks.append(r[0]); flights.append(maxi(r[1], r[2]))
		weeks.sort(); flights.sort()
		print("  40 Spiele: Siegwoche %d bis %d, Mitte %d | Flüge %d bis %d, Mitte %d | Führender nach Woche 3 verliert in %d %% | Verdienst am Ende x%.1f" % [weeks[0], weeks[-1], weeks[20], flights[0], flights[-1], flights[20], turned * 100 / 40, gaps])
	quit()
