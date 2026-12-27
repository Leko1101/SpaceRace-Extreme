extends "res://tests/bots/shipyard_regeln.gd"
## Module von Hand zur Raumwerft bringen, nur mit den drei Eingaben, die auch Spieler haben.
const Dock = preload("res://scripts/challenges/docking.gd")
const Project = preload("res://scripts/projects/project.gd")

const WIDE := 60.0      # die Werft ragt weiter hinaus als die Station
const STACK := ["kapsel", "schirm", "", "tank_m", "luna", "trenner", "tank_l", "merkur"]
const HOLD := 400.0     # so viele Sekunden darf ein Anflug dauern

## Was die Herausforderung von einer Bildschirmhälfte braucht.
class Haelfte:
	var camp
	var mission
	var joint
	var player := 0
	var pilot := ""
	var simulation := false

func ready_ship(c: Campaign, p: int, uid: String) -> Array:
	var stack := STACK.duplicate(); stack[2] = uid; c.progs[p].stack = stack; check(c.launch_problem(p) == "", "Nicht startklar mit %s: %s" % [uid, c.launch_problem(p)])
	c.launch(p, [uid]); var s = Ship.new(stack, c.team.levels.duplicate()); s.epoch = c.aloft[p]["start"]; var m := Mission.new(c, p); var v := Haelfte.new(); v.camp = c; v.player = p; v.mission = m
	for h in s.challenges.values(): h.begin(s, v)
	s.on_step = func(dt: float) -> void: m.step(s, dt)
	return [s, m]

## Zwei Module vom Boden bis an die Werft, beide Spieler nebeneinander. Danach übernimmt eine Frachtlinie, auch nach dem Laden.
func t_werft_andocken() -> void:
	var c := round_with_yard("industrie"); var y: Shipyard = c.team.projects["shipyard"]; c.agree(0); c.agree(1)
	c.team.levels.merge({"fracht": 1, "rampe": 3, "tank_l": 1, "luna": 1, "computer": 3}, true)
	for l in [[0, "solar", 0, 3], [1, "dock", 0, 1], [0, "solar", 0, 4]]: check(c.add_module(l[0], l[1], Vector2i(l[2], l[3]), y) == "", "Setzen geht nicht: %s" % [l])
	for i in 2: check(c.build_module(i, "y%d" % (i + 1)) == "", "Bauen geht nicht: y%d" % (i + 1))
	check(c.set_lines(0, 1, y) != "", "Frachtlinie ohne ein Modul von Hand"); var before: int = c.team.station.built().size(); var ships: Array = []
	for p in 2:
		ships.append(ready_ship(c, p, "y%d" % (p + 1))); var s = ships[p][0]; check("shipyard" in s.targets, "Die Werft ist kein Ziel")
		dock_flight(s, "shipyard"); check(s.docking != null and s.challenges["docking"].goal == "shipyard", "Spieler %d kommt nicht an: %s" % [p + 1, s.target_relative("shipyard")])
		print("  Spieler ", p + 1, ": an der Werft nach ", int(s.t), " s, dv ", int(s.delta_v()))
	var g := 0.0
	while g < HOLD and ships.any(func(f): return f[0].docking != null and f[0].outcome == ""):
		for p in 2:
			var s = ships[p][0]
			if pilot_dock(s, WIDE):
				s.docking.follow = true; s.update(D)
				if s.docking == null and s.flags.has("dock_module"): c.dock_module(p, s.flags["dock_module"], s.now(), s.flags["dock_turn"])
		g += D
	for p in 2:
		var s = ships[p][0]; check(s.flags.get("dock_module", "") == "y%d" % (p + 1) and s.outcome == "" and not s.flags.has("dock_station"), "Spieler %d hat nicht angedockt: %s %s" % [p + 1, s.flags, s.outcome])
		for i in 60 * 20: s._step(D)
		check(s.docking == null and s.outcome == "" and s.target_relative("shipyard")[4] > 14.0, "Schiff treibt nach dem Andocken in die Werft")
	check(y.built().size() == 3 and y.manual == 2 and c.team.station.built().size() == before, "Werft: %s" % [y.modules]); print("  beide angedockt nach ", int(g), " s")
	c.land(0, ships[0][0].t); c.land(1, ships[1][0].t)
	# Ab jetzt kommt das dritte Modul mit der Linie, auch in einem geladenen Spielstand
	var e := again(c); var z: Shipyard = e.team.projects["shipyard"]; check(z.manual == 2 and z.built().size() == 3 and JSON.stringify(z.to_dict()) == JSON.stringify(y.to_dict()), "Laden ändert die Werft")
	check(e.set_lines(0, 1, z) == "" and z.lines == 1, "Keine Frachtlinie: %s" % e.line_problem(z)); check(e.build_module(0, "y3") == "", "Bauen geht nicht: y3"); e.next_week()
	check(z.find("y3")["state"] == "gebaut" and z.manual == 2, "Die Linie bringt das Modul nicht: %s" % [z.find("y3")]); verdict("WERFT ANDOCKEN")

## Gerechnet wird um die Leitstelle: Alle Wände und jeder Andockplatz liegen genau dort, wo das Bild die Module zeigt.
func t_werft_anflug() -> void:
	var y := yard([["solar", 0, 3], ["dock", 1, 3], ["kran", 2, 3], ["solar", 3, 3], ["dock", 4, 3], ["solar", 5, 3]]); var times: Array = []
	var d := Dock.new(); d.yard = y
	for at in [Vector2i(6, 3), Vector2i(0, 1), Vector2i(5, 4)]:
		var uid := y.add("solar", at); var b: Dictionary = d._yard_berth(uid); check(not b.is_empty(), "Kein Platz bei %s" % at)
		if b.is_empty(): continue
		check(Vector2.ZERO in b["boxes"] and b["boxes"].size() == y.built().size() and b["spin"] == 0.0, "Die Leitstelle liegt nicht in der Mitte: %s" % [b["boxes"]])
		check((b["port"] + b["normal"] * Project.CELL * 0.5).is_equal_approx(Vector2(at.x - Shipyard.OFFICE.x, Shipyard.OFFICE.y - at.y) * Project.CELL), "Falscher Platz für %s: %s" % [at, b])
		for from in [0.0, 1.6, 3.1, -1.6]:
			var s = Ship.new(["kapsel", "tank_m", "funke"], {}); s.grounded = false; s.docking = Docking.new(b, 6.0, from, 8.0, y.angle_at(0.0)); var t := 0.0
			while pilot_dock(s, WIDE) and not s.docking.docked and not s.docking.crashed and t < HOLD: s.docking.follow = true; s.docking.step(D, s.throttle_input, s.turn_input if s.strafe else 0.0, 0.0 if s.strafe else s.turn_input); t += D
			check(s.docking.docked, "Kein Andocken bei %s von %.1f: %s" % [at, from, s.docking.reading()]); times.append(int(t))
		y.modules.erase(y.find(uid))
	print("  Sekunden bis zum Andocken: ", times); verdict("WERFT ANFLUG")

## Jedes Modul will nur an seinen eigenen Ort, und ohne Werft gibt es dort kein Ziel.
func t_werft_ziel() -> void:
	var c := round_with_yard("industrie"); var y: Shipyard = c.team.projects["shipyard"]; c.agree(0); c.agree(1); c.team.levels.merge({"fracht": 1, "rampe": 3}, true)
	c.add_module(0, "solar", Vector2i(0, 3), y); c.build_module(0, "y1"); var v := Haelfte.new(); v.camp = c
	var s = Ship.new(["kapsel", "y1", "tank_m", "luna"], {}); var d = s.challenges["docking"]; d.begin(s, v)
	check(d.wants(s, "shipyard") and not d.wants(s, "station") and not d.arrive(s, "station"), "Ein Modul der Werft will zur Station")
	s = Ship.new(["kapsel", "fracht", "tank_m", "luna"], {}); d = s.challenges["docking"]; d.begin(s, v); check(d.wants(s, "station") and not d.wants(s, "shipyard"), "Fracht will zur Werft")
	Parts.special["m99"] = Parts.special["y1"].merged({"place": "m"}, true); s = Ship.new(["kapsel", "m99", "tank_m", "luna"], {}); d = s.challenges["docking"]; d.begin(s, v)
	check(d.wants(s, "station") and not d.wants(s, "shipyard"), "Ein Modul der Station will zur Werft"); Parts.special.erase("m99")
	# Zu hart ist zu hart, und der Bericht nennt die Werft
	s = Ship.new(["kapsel", "y1", "tank_m", "luna"], {}); d = s.challenges["docking"]; d.begin(s, v); d.goal = "shipyard"; s.busy = d; check("Werft gerammt" == d.loss(s)[0] and "Raumwerft" in d.loss(s)[2], "Falscher Verlust: %s" % [d.loss(s)])
	v.camp = Campaign.new(3); s = Ship.new(["kapsel", "tank_m", "luna"], {}); s.challenges["docking"].begin(s, v); check(not "shipyard" in s.targets, "Ziel ohne Werft"); verdict("WERFT ZIEL")
