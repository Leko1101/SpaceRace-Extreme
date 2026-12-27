extends "res://tests/ui/helfer.gd"
## Spiegel aussetzen mit den echten Tasten: Klammern auf, Lage Prograd, warten, Lage Senkrecht, Flug beenden, Abrechnung.
## Beide zugleich, Person 2 einmal mit Controller und einmal mit Ersatztasten. Die Bahn setzt der Bot, alles andere sind Tastendrücke.
## lauf: takt bild
const Sun = preload("res://scripts/challenges/sun.gd")
const W = preload("res://scripts/widgets.gd")
const Style = preload("res://scripts/style.gd")
var bot = preload("res://tests/bots/sonnenflug.gd").new()

func ship(p: int): return main.views[p].ship
func rules(p: int): return ship(p).challenges["sun"]
func swarm(): return main.camp.team.projects["swarm"]

## Drückt die Taste für die Lagehilfe, bis sie stimmt.
func attitude(p: int, sas: int) -> void:
	for i in 8: if ship(p).sas != sas: await press(p, "sas")
	check(ship(p).sas == sas, "Person %d: Lage %d statt %d" % [p + 1, ship(p).sas, sas])

func calm() -> void:
	for v in main.views: v.messages.list.clear(); v.flight.hud.help_left = 0.0
	await frames(2)

func wait_for(p: int, ready: Callable, limit := 1200) -> void:
	for i in limit: if not ready.call(ship(p)) and ship(p).outcome == "": await process_frame

## Beide mit einem eigenen Modul auf dem Weg zum tiefsten Punkt low.
func start(types: Array, low: float) -> Array:
	fresh(3); var c = main.camp; await begin(); c.team.levels["computer"] = 3; c.team.money = 5000; var y = swarm(); y.start(c, "forschung", 0); var out := []
	for p in 2: var uid: String = y.add(types[p], Vector2i(2 + p, 0)); y.find(uid)["state"] = "bereit"; y.register(y.find(uid)); out.append(uid)
	for p in 2: main.views[p].prog.stack = ["kapsel", "schirm", "hitzeschild", out[p], "tank_l", "luna"]; main.views[p].launch(); ship(p).levels["computer"] = 3
	await frames(5)
	for p in 2:
		var s = ship(p); var o = bot.arrive(["kapsel", "schirm", "hitzeschild", "tank_l", "luna"], low, low * 1.01)
		for k in ["grounded", "ignited", "max_alt", "body", "x", "y", "vx", "vy", "ang"]: s.set(k, o.get(k))
		s.target = "sonne"; s.sas = 3; s.heat = Sun.goal(low, Sun.shade(s)); s.throttle = 0.0; s.predict()
	await frames(60); await calm(); return out

func test() -> void:
	var had: int = C.pad
	for pad in [0, -1]:
		C.pad = pad; C.setup(); var how := "Controller" if pad == 0 else "Ersatztasten"
		var ids := await start(["spiegel", "spiegel"], 1.2e7); await shot("spiegel_1_bereit_%d" % (pad + 1))
		for p in 2: check(main.views[p].flight.hud._phase(ship(p)) == "sonne" and main.views[p].flight.hud.bottom_y > main.views[p].flight.size.y * 0.5, "%s: Anzeige Person %d, %d" % [how, p + 1, main.views[p].flight.hud.bottom_y]); await press(p, "payload"); check(rules(p).clamps, "%s: Klammern von Person %d" % [how, p + 1])
		await calm(); await shot("spiegel_2_klammern_%d" % (pad + 1)); await press(1, "payload"); check(not rules(1).clamps, "Klammern gehen nicht wieder zu"); await press(1, "payload")
		for p in 2: await attitude(p, 1)
		await wait_for(0, func(_s) -> bool: return rules(0).held > 0.5); await shot("spiegel_3_halten_%d" % (pad + 1))
		for p in 2: await wait_for(p, func(s) -> bool: return s.flags.has("swarm_out")); await attitude(p, 3)
		await frames(20); await shot("spiegel_4_ausgesetzt_%d" % (pad + 1)); await frames(120)
		for p in 2: check(ship(p).outcome == "" and not ship(p).has_payload("modul") and swarm().find(ids[p])["state"] == "gebaut" and swarm().find(ids[p])["close"] > 0.7 and swarm().find(ids[p])["whole"] == 1.0 and ship(p).max_heat < Sun.SCORCH, "%s: Person %d, %s, Hitze %.2f" % [how, p + 1, swarm().find(ids[p]), ship(p).max_heat])
		for p in 2: ship(p).outcome = "abort"; main.views[p].finish_flight(); await frames(4)
		await frames(60); await shot("spiegel_5_abrechnung_%d" % (pad + 1))
		for p in 2: var lines: Array = main.views[p].result_lines; check(lines.any(func(l: Array) -> bool: return "über der Sonne, 100 % heil" in l[1]) and not lines.any(func(l: Array) -> bool: return "verloren" in l[1]), "Abrechnung: %s" % [lines])
	C.pad = had; C.setup()
	# Person 1 hat ein Labor an Bord, Person 2 verliert alle Spiegel
	var ids := await start(["labor", "spiegel"], 8.0e6); await press(0, "payload"); check(rules(0).clamps, "Labor lässt sich nicht aussetzen"); await attitude(0, 1); await wait_for(0, func(s) -> bool: return s.flags.has("swarm_out")); await attitude(0, 3)
	check(swarm().find(ids[0])["state"] == "gebaut" and not swarm().find(ids[0]).has("whole"), "Labor: %s" % swarm().find(ids[0])); rules(1).whole = 0.0001; ship(1).heat = 0.75; await frames(6); check(ship(1).flags.has("swarm_burned") and not ship(1).has_payload("modul"), "Spiegel verbrennen nicht"); await shot("spiegel_6_verbrannt")
	for p in 2: ship(p).outcome = "abort"; main.views[p].finish_flight(); await frames(4)
	check(swarm().find(ids[1])["state"] == "plan" and swarm().find(ids[1])["again"] and main.views[1].result_lines.any(func(l: Array) -> bool: return "verloren" in l[1]), "Verlust: %s, %s" % [swarm().find(ids[1]), main.views[1].result_lines])
	for text in ["Klammern offen: Nase in Flugrichtung, Schub aus", "Aussetzen: Schwebende Stadt"]: check(W.text_width(text, Style.SMALL) <= main.views[0].flight.size.x - 90.0, "Zu lang: " + text)
	check(W.text_width("Nase stillhalten", Style.MEDIUM) <= 158.0, "Beschriftung läuft in den Balken: %d" % W.text_width("Nase stillhalten", Style.MEDIUM))
