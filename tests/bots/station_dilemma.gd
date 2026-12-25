extends "res://tests/bots/helfer.gd"
## Die Zwickmühle der Station bis zum Ende: ausweichen, einfangen mit Netz, einfangen ohne Netz. Dazu Speichern mitten in der Frage.

## Eine Station mit drei Modulen, das vierte dockt gerade an.
func half_way() -> Campaign:
	Parts.moon = false; var c := Campaign.new(21); c.decide()
	for id in ["s_space", "s_orbit", "s_station"]: c.find(id)["done"] = 1
	c.next_week(); c.decide("forschung"); c.agree(0); c.agree(1); c.team.levels["fracht"] = 1; c.team.money = 9000; var st := c.team.station
	for l in [["solar", 2, 2], ["labor", 3, 1], ["dock", 4, 2]]: check(c.add_module(0, l[0], Vector2i(l[1], l[2])) == "", "Setzen %s" % [l])
	for uid in ["m1", "m2"]: c.dock_module(0, uid)
	check(st.dilemma_state == "", "Der Satellit kommt zu früh"); c.dock_module(1, "m3"); check(st.dilemma_state == "wartet", "Zur Hälfte kommt kein Satellit")
	c.team.crew.join("sanna"); c.team.crew.assign("sanna", "m3", st); c.used = [3, 3] as Array[int]; c.next_week(); camp = c
	check(c.plan["stage"] == "zwickmuehle_station" and c.choices() == ["weg", "fangen"], "Die Frage kommt nicht: %s" % c.plan)
	return c

func reload(c: Campaign) -> void: c.from_dict(JSON.parse_string(JSON.stringify(c.to_dict())))

func t_satellit() -> void:
	# Ausweichen: dreht sich, bis zwei neue Module dran sind. Die Lage springt dabei nie
	var c := half_way(); c.vote(0, "weg"); reload(c); check(c.plan["stage"] == "zwickmuehle_station" and c.plan["votes"] == ["weg", ""], "Mitten in der Frage gespeichert: %s" % c.plan)
	var st := c.team.station; var calm := st.spin(); var lie := st.angle_at(c.time); c.vote(1, "weg")
	check(st.dilemma_state == "weg" and absf(absf(st.spin()) - absf(calm) - st.SHOVE) < 0.01 and absf(angle_difference(lie, st.angle_at(c.time))) < 0.001, "Ausweichen: vorher %.2f, jetzt %.2f" % [calm, st.spin()])
	check(st.built().size() == 4 and c.find("fangnetz").is_empty(), "Ausweichen kostet ein Modul"); c.agree(0); c.agree(1)
	for k in [["wohnen", 3, 3, true], ["solar", 1, 2, false]]:
		check(c.add_module(0, k[0], Vector2i(k[1], k[2])) == "", "Setzen %s" % [k]); reload(c); st = c.team.station; var now: float = c.time + 500.0; lie = st.angle_at(now); c.dock_module(0, st.modules[-1]["uid"], now)
		check(absf(angle_difference(lie, st.angle_at(now))) < 0.001 and (st.built().size() < st.calm_at) == k[3], "Nach %s: %d Module, ruhig ab %d" % [k[0], st.built().size(), st.calm_at])
	var plain: float = Station.new().measure(st.built())["spin"]; check(absf(st.spin() - plain) < 0.001, "Dreht sich nach zwei Modulen noch: %.2f statt %.2f" % [st.spin(), plain])
	# An der taumelnden Station lässt sich noch andocken, auch wenn sie ohnehin schief hängt
	var worst := 0.0
	for spin in [st.SHOVE, st.SPIN_MAX + st.SHOVE, -st.SPIN_MAX - st.SHOVE]:
		var other := built([["dock", 4, 2]]); var uid := other.add("solar", Vector2i(3, 1)); var berth := other.berth(uid); berth["spin"] = spin; var s = Ship.new(["kapsel", "tank_m", "funke"], {}); s.grounded = false
		s.docking = Docking.new(berth, 6.0, 1.6, 8.0, 0.3); var t := 0.0
		while pilot_dock(s) and not s.docking.docked and not s.docking.crashed and t < 400.0: s.docking.follow = true; s.docking.step(D, s.throttle_input, s.turn_input if s.strafe else 0.0, 0.0 if s.strafe else s.turn_input); t += D
		check(s.docking.docked, "Kein Andocken bei %.1f Grad/s" % spin); worst = maxf(worst, t)
	print("  längstes Andocken an der taumelnden Station: %d s" % int(worst))
	# Einfangen: Ein Auftrag für diese Woche. Ein Modul zählt nicht, Fracht mit dem Netz schon
	c = half_way(); c.vote(0, "fangen"); c.vote(1, "fangen"); st = c.team.station; reload(c); st = c.team.station; var job := c.find("fangnetz")
	check(st.dilemma_state == "fangen" and st.calm_at == 0 and job["taken"] and int(job["expires"]) == c.week and int(job["item"]["tier"]) == 2 and Campaign.Advisor.need(job)[3] == "fracht", "Auftrag: %s" % job); c.agree(0); c.agree(1)
	for net in [false, true]:
		var a = make(["kapsel", "tank_m", "wespe"] if not net else ["kapsel", "fracht", "tank_m", "wespe"], {}); var s = a[0]; s.grounded = false; s.t = 100.0; s.targets = ["mond", "station"]; s.target = "station"
		var at = Ship.target_state("station", s.now()); s.x = at[0] + 500.0; s.y = at[1]; s.vx = at[2]; s.vy = at[3]
		if not net: s.flags["dock_station"] = true
		s._step(D); s._step(D); check((job["done"] > 0) == net and s.flags.has("dock_netz") == net, "Netz an Bord %s: erledigt %s, %s" % [net, job["done"], s.flags.keys()])
	check(c.team.items.size() >= 1 and c.team.items.values().any(func(i: Dictionary) -> bool: return int(i["tier"]) == 2), "Kein Spezialteil: %s" % [c.team.items]); c.used = [3, 3] as Array[int]; c.next_week(); check(st.built().size() == 4, "Trotz Netz fehlt ein Modul")
	# Kein Netz bis Sonntag: Das jüngste Modul ist weg, ein neues kostet die Hälfte, wer dort arbeitete, ist frei
	c = half_way(); c.vote(0, "fangen"); c.vote(1, "fangen"); c.agree(0); c.agree(1); st = c.team.station; c.used = [3, 3] as Array[int]; var report := c.next_week()
	check(st.built().size() == 3 and st.find("m3")["state"] == "plan" and st.price("m3") * 2 == Station.TYPES["dock"]["cost"] and st.connected(st.built()) and c.team.crew.jobs["sanna"] == "" and report["goods"].any(func(l: Array) -> bool: return l[1] == "Dock"), "Treffer: %s, %s" % [st.modules, report["goods"]])
	c.agree(0); c.agree(1); c.used = [3, 3] as Array[int]; c.next_week(); check(st.built().size() == 3, "Der Satellit trifft jede Woche")
	reload(c); check(c.team.station.dilemma_state == "fangen" and c.team.station.find("m3")["again"], "Nach dem Laden")
	# Beide Antworten lassen das Projekt fertig werden, und ein Stand ohne die neuen Werte lädt
	var d: Dictionary = JSON.parse_string(JSON.stringify(c.to_dict())); d["team"]["station"].erase("calm_at"); d["team"]["station"].erase("dilemma"); c.from_dict(d); check(c.team.station.calm_at == 0 and c.team.station.dilemma_state == "", "Alter Stand")
	verdict("SATELLIT")
