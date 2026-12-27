extends "res://tests/ui/helfer.gd"
## Fertige Module jedes Projekts stehen in der Werkstatt und fliegen mit: mit Tastatur, Controller, Ersatztasten und Maus gewählt.
## lauf: takt bild
const REST := ["schirm", "tank_m", "luna", "trenner", "tank_l", "tank_l", "titan"]

## Station, Mondbasis, Hotel und Raumwerft haben je ein Modul, das auf seinen Flug wartet. Gibt die Kennungen zurück.
func open() -> Array:
	fresh(); var c = main.camp; c.decide(); await begin(); c.team.money = 20000
	for id in ["schirm", "tank_m", "tank_l", "luna", "titan", "trenner"]: c.team.levels[id] = 1
	c.team.levels["rampe"] = 3; c.team.base.found("ebene", "industrie", 0, 4)
	var out: Array = ["", "l0", "", ""]; var at := 0
	for l in ["station", "", "hotel", "shipyard"]:
		if l != "":
			var p = c.team.projects[l]; if l != "station": p.start(c, "menschen" if l == "hotel" else "industrie", 0)
			var type: String = p.allowed()[0]
			var free: Array = []
			for x in 10: for y in 10: if p.place_problem("", Vector2i(x, y)) == "": free.append(Vector2i(x, y))
			var problem: String = c.add_module(0, type, free[0], p); check(problem == "", "%s: setzen %s" % [l, problem])
			var uid: String = p.modules[-1]["uid"]; problem = c.build_module(0, uid); check(problem == "", "%s: bauen %s" % [l, problem]); out[at] = uid
		at += 1
	return out

func test() -> void:
	Parts.moon = true; var had: int = C.pad
	for pad in [0, -1]:
		C.pad = pad; C.setup()
		for p in 2 if pad == 0 else [1]:
			var ids: Array = await open(); var v = main.views[p]; var h = v.hangar; h.set_tab(0); var b = h.tabs["build"]; await frames(3)
			check(b.palette_rows()[-1] == ["Spezialteile", ids], "Auswahl: %s statt %s" % [b.palette_rows()[-1], ids])
			for n in 4:
				# Von STARTEN hinauf in die Zeile der Module und nach rechts bis zum gesuchten
				v.prog.stack = ["kapsel"] + REST; h.on_launch = true; b.col = 0; await press(p, "up")
				for i in n: await press(p, "right")
				await press(p, "ok"); check(v.prog.modules_aboard() == [ids[n]], "Person %d lädt %s nicht: %s" % [p + 1, ids[n], v.prog.stack])
				check(not "nicht erforscht" in main.camp.launch_problem(p), "%s: %s" % [ids[n], main.camp.launch_problem(p)])
				if pad == 0 and n == 1: await shot("module_%d" % (p + 1))
			# Mit dem Basislager an Bord geht es wirklich los
			v.prog.stack = ["kapsel", "l0"] + REST; h.on_launch = true; await frames(2); var problem: String = main.camp.launch_problem(p); check(problem == "", "Kein Start mit dem Basislager: %s" % problem)
			await press(p, "ok"); await frames(3); check(v.mode == "flug" and "l0" in v.ship.parts_aboard() and main.camp.item_aloft("l0") == p, "Das Basislager fliegt nicht mit: %s" % v.mode)
	# Maus
	C.pad = had; C.setup(); var all: Array = await open(); var v = main.views[0]; v.hangar.set_tab(0); v.prog.stack = ["kapsel"] + REST; await frames(4)
	await click(v.hangar, v.hangar.tabs["build"].tiles["l0"].get_center()); check(v.prog.modules_aboard() == ["l0"] and all.size() == 4, "Maus lädt das Basislager nicht: %s" % [v.prog.stack])
	Parts.moon = false
