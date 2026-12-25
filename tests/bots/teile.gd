extends "res://tests/bots/helfer.gd"
## Spezialteile, Einzelstücke, Schmiede und ihre Risiken.

func t_teile() -> void:
	# Seitentanks: geflogenes Δv im Vakuum gegen die Anzeige der Werkstatt
	var st := ["sonde", "satellit", "tank_m", "wespe", "seitentank"]
	var s = Ship.new(st, {}); s.next_stage(); s.grounded = false; s.y = 5.0e7; s.vx = 0.0
	var want: float = Parts.stage_stats(st, {})[0]["dv"]
	print("SEITENTANK anzeige %d ship %d" % [want, s.delta_v()])
	var sum := 0.0
	while s.delta_v() > 0.5 and s.t < 2000: s.throttle = 1.0; sum += s._burn(D) * D; s.t += D
	print("  geflogen ", int(sum), " ereignisse ", s.events, " teile ", s.parts_aboard())
	# Zickig und Nachbrenner
	item("z", "funke", [{"id": "cranky", "value": 1.0}, {"id": "after", "value": 1.0}, {"id": "luck", "value": 0.2}])
	s = Ship.new(["kapsel", "tank_s", "z"], {}); s.next_stage(); s._step(D)
	print("ZICKIG streikt ", s.stalled, " schub ", s.thrust_now); s.next_stage(); s._step(D); print("  danach ", s.stalled, " schub ", s.thrust_now)
	print("  nachbrenner ", s.fire_afterburner(), " "); s._step(D); print("  schub ", s.thrust_now, " nochmal ", s.fire_afterburner(), " glueck ", s.luck())
	# Sonde
	var had: int = camp.team.money; camp.complete(0, "s_weather", 0.0, 0.5); print("GLUECK s_weather %d * 1.5 = %d" % [camp.find("s_weather")["money"], camp.team.money - had])

func t_risiko() -> void:
	# Zweites Leben: harter Aufschlag, danach verbraucht. Am Mond zählt es nicht.
	item("k", "tank_s", [{"id": "life", "value": 1.0}])
	Market.register(Market.make_unique("phoenix")); Market.register(Market.make_unique("schwamm"))
	for v in [["kapsel", "k", "funke", 0], ["kapsel", "k", "funke", 1], ["q_phoenix", "tank_s", "funke", 0], ["kapsel", "tank_s", "funke", 0]]:
		var s = Ship.new(v.slice(0, 3), {}); s.next_stage(); s.throttle = 0.0; s.grounded = false; s.body = v[3]
		s.x = 0.0; s.y = Ship.RADIUS[v[3]] + 200.0; s.vy = -80.0; s.vx = 0.0; s.max_alt = 5000.0
		while s.outcome == "": s._step(D)
		print("LEBEN ", v, " ", s.outcome, " verbraucht '", s.life_used, "' v ", int(s.impact_speed))
	# Verglühen mit und ohne Leben, Vorhersage gegen Wirklichkeit
	for st in [["kapsel", "schirm", "tank_m", "funke"], ["kapsel", "schirm", "k", "tank_m", "funke"], ["kapsel", "schirm", "hitzeschild", "tank_m", "funke"]]:
		var s = Ship.new(st, {}); s.next_stage(); s.throttle = 0.0; s.grounded = false; s.chute_armed = true; s.x = 0.0; s.y = 121000.0; s.vx = 1100.0; s.vy = -520.0
		s.predict(); var f: float = s.heat_forecast; s.finish(); var g := 0
		while s.outcome == "" and g < 100000: s.update(D); g += 1
		print("GLUT ", st.slice(2), " vorhersage %.2f wirklich %.2f %s verglueht %s leben %s" % [f, s.max_heat, s.outcome, s.burned, s.life_used])
	# Montagsmodell und Schwamm
	item("mo", "funke", [{"id": "monday", "value": 0.4}])
	print("MONTAG ", Parts.stage_stats(["kapsel", "tank_s", "mo"], {"montag": 1})[0]["twr"], " sonst ", Parts.stage_stats(["kapsel", "tank_s", "mo"], {"montag": 0})[0]["twr"])
	var s = Ship.new(["kapsel", "q_schwamm", "funke"], {}); s.next_stage(); s.throttle = 0.0; s.grounded = false; s.x = 0.0; s.y = 150000.0; s.vx = 808.0; s.bottom()["fuel"] = 0.1
	for i in 600: s._step(1.0)
	print("SCHWAMM nach 10 min ", s.bottom()["fuel"], " von ", s.bottom()["fuel_max"])

## Einzelstücke: Plan, Verlust, Rückkehr auf den Markt
func t_einzel() -> void:
	var c = Campaign.new(5); var p = c.team
	var plan: Array = []
	for w in range(4, 13): plan.append(c.upcoming(w)[-1]["item"].get("unique", "-"))
	print("EINZEL ", plan); seed(1); var tries := 0
	c._give_item(0, Market.make_unique("riese"))
	while p.items.has("q_riese") and tries < 200: c.settle_items(0, ["q_riese"], [], false); tries += 1
	print("  verloren nach ", tries, " Verlusten, wartet ", c.lost_uniques, " naechste Woche ", c.upcoming(2)[-1]["item"]["name"]); c.next_week(); print("  im Angebot ", c.offers[-1]["item"]["name"], " für ", c.offers[-1]["price"], " wartet ", c.lost_uniques)
	check(c.offers[-1]["item"].get("unique", "") == "riese" and c.lost_uniques.is_empty(), "Verlorenes Einzelstück kommt nicht wieder")
	for key in Market.UNIQUES: print("  ", Market.make_unique(key)["name"], " ", Market.trait_lines(Market.make_unique(key)).map(func(t): return t[0]))
	verdict("EINZEL")

func t_schmiede() -> void:
	var p = camp.progs[0]; var rng := RandomNumberGenerator.new(); rng.seed = 3
	for i in 4:
		camp._give_item(0, Market.make_item("t%d" % i, ["merkur", "tank_m", "booster", "tank_m"][i], 2 if i == 3 else 1, rng))
	p.levels = {"merkur": 1}; p.stack = ["kapsel", "t1", "t0"]
	print("SCHMIEDE ", camp.forge_problem(["t0", "t1"]), " | ", camp.forge_problem(["t0", "t1", "t3"]), " | ", camp.forge_problem(["t0", "t0", "t1"]), " | ", camp.forge(0, ["t0", "t3", "t1"]))
	var item = camp.forge(0, ["t0", "t1", "t2"])
	print("  neu ", item["name"], " stufe ", item["tier"], " ", Market.trait_lines(item).map(func(t): return t[0]), " bestand ", p.items.keys(), " bauplan ", p.stack)
	# alle neuen Aufträge haben Beschreibung und Platz auf dem Brett
	for id in ["s_net", "s_rescue", "s_salvage"]: print("  ", Campaign.describe(camp.find(id)))
	var kinds := {}
	for w in range(5, 60):
		camp.week = w; camp._plan_week()
	for c in camp.contracts: kinds[c["type"]] = kinds.get(c["type"], 0) + 1
	print("  arten ", kinds)
