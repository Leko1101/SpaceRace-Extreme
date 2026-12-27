extends "res://tests/ui/helfer.gd"
## Die Raumwerft und die Asteroiden im Flug mit echten Tasten: Beide Hälften greifen einen Asteroiden, Person 1 lässt wieder los. Er dreht sich gleichmäßig,
## die Anzeige nennt Größe, Drehung und Tempo, und alles passt auf 640 px. Mit SHOTS entstehen Bilder: fern, nah, gegriffen, Werft, Karte und eine Bildfolge.
## lauf: takt bild
const Ship = preload("res://scripts/ship.gd")
const Asteroid = preload("res://scripts/challenges/asteroid.gd")
const Bot = preload("res://tests/bots/asteroid.gd")
const Shipyard = preload("res://scripts/projects/shipyard.gd")
const W = preload("res://scripts/widgets.gd")
const Style = preload("res://scripts/style.gd")
const Lang = preload("res://scripts/lang.gd")
const D := 1.0 / 60.0
const FAST := 3.0                   # so viel schneller läuft die Zeit beim Fliegen, mehr lässt flight.gd je Bild nicht zu
const STACK := ["kapsel", "schirm", "tank_m", "luna"]
const LIST := [["solar", 0, 3], ["kran", 1, 3], ["schmelze", 0, 1], ["giesserei", 1, 1], ["dock", 0, 4], ["wohnen", 2, 3], ["solar", 3, 3]]
const SIZES := ["klein", "gross", "selten"]
const MOVES := ["thr_down", "thr_up", "left", "right", "hold"]
const FOLGE := 6

## Was die Hand aus den Bots drücken will. drive() macht daraus echte Tasten.
class Wish:
	var strafe := false
	var throttle_input := 0.0
	var turn_input := 0.0

var down := {}
var y: Shipyard

## Hält eine Taste, einen Knopf oder eine Achse. amount 0 lässt los.
func set_key(p: int, action: String, amount: float) -> void:
	if down.get([p, action], 0.0) == amount: return
	down[[p, action]] = amount; var e: InputEvent
	if p == 1 and C.has_pad() and C.PAD_AXES.has(action): e = InputEventJoypadMotion.new(); e.device = C.pad; e.axis = C.PAD_AXES[action][0]; e.axis_value = C.PAD_AXES[action][1] * amount
	elif p == 1 and C.has_pad(): e = InputEventJoypadButton.new(); e.device = C.pad; e.button_index = C.PAD_BUTTONS[action]; e.pressed = amount > 0.0
	else: e = InputEventKey.new(); e.physical_keycode = C.KEYS[p][action][0]; e.pressed = amount > 0.0
	Input.parse_input_event(e)

func both(p: int, less: String, more: String, v: float) -> void:
	set_key(p, more if v < 0.0 else less, 0.0); if v != 0.0: set_key(p, less if v < 0.0 else more, 1.0)

func let_go(p: int) -> void:
	for a in MOVES: set_key(p, a, 0.0)

## Gezeichnet wird nur für die Bilder. Das braucht --fixed-fps, sonst laufen die Bilder ohne Zeichnen zu schnell.
func shot(name: String) -> void:
	if not OS.has_environment("SHOTS"): await process_frame; return
	RenderingServer.render_loop_enabled = true; await frames(4); await super.shot(name); RenderingServer.render_loop_enabled = false

func scene(p: int): return main.views[p].flight.scenes.filter(func(s) -> bool: return s.has_method("place") and s.place() == "shipyard")[0]

func rule(p: int): return main.views[p].ship.challenges["asteroid"]

## Setzt das Schiff einer Hälfte neben ein Ziel. off in Metern, move in m/s.
func beside(p: int, id: String, off: Vector2, move := Vector2.ZERO) -> void:
	var s = main.views[p].ship; var o: Array = Ship.target_state(id, s.now())
	s.target = id; s.grounded = false; s.ignited = true; s.body = 0; s.max_alt = 90000.0; s.throttle = 0.0; s.heat_proof = true
	s.x = o[0] + off.x; s.y = o[1] + off.y; s.vx = o[2] + move.x; s.vy = o[3] + move.y

func calm() -> void:
	for v in main.views: v.messages.list.clear(); v.flight.hud.help_left = 0.0; v.flight.cam_scale = 0.0
	await frames(3)

func test() -> void:
	RenderingServer.render_loop_enabled = false
	fresh(3); await begin(); y = main.camp.team.projects["shipyard"]; y.start(main.camp, "industrie", 0)
	for l in LIST:
		var uid: String = y.add(l[0], Vector2i(l[1], l[2])); check(uid != "", "Setzen geht nicht: %s" % [l]); y.find(uid)["state"] = "gebaut"
	y.rare_week = main.camp.week
	for v in main.views: v.prog.stack = STACK.duplicate(); v.launch(); v.ship.levels["computer"] = 3 - v.player * 2
	await frames(5); check(SIZES.all(func(k: String) -> bool: return Asteroid.GOAL + k in main.views[0].ship.targets) and "shipyard" in main.views[0].ship.targets, "Ziele: %s" % [main.views[0].ship.targets])
	await values(); await yard(); await grabbing()

## Noch weit weg: Bei den Bahnwerten stehen Größe, Masse, Drehung und Tempo, jede Zeile passt in ihre Spalte, in jeder Sprache.
func values() -> void:
	for p in 2: beside(p, Asteroid.GOAL + ["gross", "selten"][p], Vector2(5200, 900), Vector2(-20, 0))
	await calm(); await shot("asteroid_fern"); var before := Lang.now; var cell: float = (main.views[0].flight.size.x * 0.5 - 12.0 - 32.0) * 0.5
	for size in SIZES:
		beside(0, Asteroid.GOAL + size, Vector2(5000, 0), Vector2(-99.9, 0)); var a: Dictionary = Shipyard.ASTEROIDS[size]; var rows: Array = scene(0).rows(main.views[0].ship)
		check(rows.size() == 4 and rows[0][1] == "%d m" % roundi(a["radius"] * 2.0) and rows[1][1].begins_with(str(int(a["mass"]))) and rows[2][1].begins_with(str(int(a["turn"]))) and rows[3][1].begins_with("99,9"), "%s: %s" % [size, rows])
		for lang: String in Lang.LANGS:
			Lang.choose(lang)
			for r in rows: check(W.text_width(r[0], Style.SMALL) + W.text_width(r[1], Style.SMALL) + 6.0 <= cell, "%s: Zeile zu breit: %s" % [lang, r])
		Lang.choose(before); check(scene(0).size(Asteroid.GOAL + size) >= a["radius"], "Größe im Bild")
	main.views[0].ship.target = "station"; check(scene(0).rows(main.views[0].ship).is_empty() and scene(0).size("station") == 0.0, "Werte eines Asteroiden bei der Station")

## Die Werft mit und ohne Erz daneben. Der Asteroid hängt neben der Ecke: Kein Feld und kein gerader Anflug von außen führt durch ihn.
func yard() -> void:
	var bare: float = scene(0).size("shipyard"); check(scene(0)._moored() == null and bare > 20.0 and bare < 45.0, "Werft reicht %.1f m" % bare)
	for p in 2: beside(p, "shipyard", [Vector2(180, 40), Vector2(-50, 30)][p])
	await calm(); await frames(20); await shot("werft"); var rock = rule(0).rocks[Asteroid.GOAL + "gross"]
	y.caught.append(rock.id); y.ore = 10; var a = scene(0)._moored(); check(a.id == rock.id and a.outline(40) == rock.outline(40), "An der Werft hängt ein anderer Asteroid")
	var at: Vector2 = scene(0)._mooring(a); check(at.x + a.radius < -3.0 and at.y - a.radius > (y.rows - 0.5 - Shipyard.OFFICE.y) * Shipyard.CELL, "Der Asteroid hängt im Weg: %s" % at)
	for p in 2: beside(p, "shipyard", [Vector2(90, 40), Vector2(-60, 30)][p])
	await calm(); await frames(20); await shot("werft_erz"); check(scene(0).size("shipyard") > bare, "Der Asteroid fehlt in der Größe")
	await press(0, "map"); await press(1, "map"); await frames(10); await shot("karte"); await press(0, "map"); await press(1, "map")
	y.ore = 0; check(scene(0)._moored() == null, "Ohne Erz hängt noch ein Asteroid da")

## Beide greifen gleichzeitig, jede Hälfte mit ihren Tasten. Person 1 lässt den Computer mitdrehen, Person 2 hat nur den kleinen und muss alles selbst lenken.
func grabbing() -> void:
	var hands: Array = []; var out := {}; var ids := ["selten", "klein"]
	for p in 2:
		beside(p, Asteroid.GOAL + ids[p], Vector2(1000, 0).rotated(1.0 + p), Vector2(-5, 0).rotated(1.0 + p)); var h = Bot.Hand.new(); h.rng.seed = p + 1; h.follow = p == 0; hands.append(h)
	await frames(5)
	for p in 2:
		var v = main.views[p]; check(rule(p).flight != null and v.flight.hud.phase == "asteroid" and scene(p).owns(v.ship) and v.messages.list.any(func(m: Dictionary) -> bool: return "taumelt" in str(m)), "Person %d: kein Anflug, %s" % [p + 1, v.flight.hud.phase])
	await press(0, "sas"); check(rule(0).flight.follow, "Mitdrehen geht nicht an"); await press(0, "sas"); check(not rule(0).flight.follow, "Mitdrehen geht nicht aus")
	await press(1, "sas"); check(not rule(1).flight.follow, "Mitdrehen ohne Computer"); await turning()
	await frames(30); await shot("anflug"); Engine.time_scale = FAST; var near := [[30.0, "nah_0"], [8.0, "nah_1"], [2.0, "nah_2"]]
	for i in int(200.0 / D / FAST):
		if range(2).all(func(p: int) -> bool: return rule(p).flight.docked or main.views[p].ship.outcome != ""): break
		for p in 2:
			var f = rule(p).flight
			if f.docked: let_go(p); continue
			var w := Wish.new(); hands[p].steer(w, f, D * FAST); both(p, "thr_down", "thr_up", w.throttle_input); both(p, "left", "right", w.turn_input); set_key(p, "hold", float(w.strafe))
		await process_frame
		for p in 2:
			if not inside(p): out[p] = true
		if not near.is_empty() and rule(0).flight.reading()["gap"] < near[0][0]: Engine.time_scale = 1.0; await shot(near.pop_front()[1]); Engine.time_scale = FAST
	Engine.time_scale = 1.0; for p in 2: let_go(p)
	await frames(5); check(out.is_empty(), "Schiff oder Asteroid ragt aus dem Bild: %s" % out)
	for p in 2:
		var v = main.views[p]; check(rule(p).flight != null and rule(p).flight.docked and v.ship.outcome == "" and v.flight.hud.phase == "gegriffen" and "Klammern" in v.flight.hud._hint(v.ship, v.labels())[1], "Person %d hat nicht gegriffen: %s %s" % [p + 1, v.ship.outcome, v.flight.hud.phase])
	await shot("gegriffen"); await frames(60); await shot("gegriffen_spaeter")
	set_key(0, "thr_down", 1.0); await frames(10); set_key(0, "thr_down", 0.0); check(rule(0).flight == null and main.views[0].ship.busy == null and rule(1).flight != null, "Loslassen geht nicht"); await frames(60); await shot("losgelassen")
	# Jeder Grund, warum es nicht hält, hat eine Meldung, und die Taste für die nächste Stufe ruht dabei
	for why in ["schnell", "rutscht", "schief"]:
		rule(1).flight.why = why; main.views[1].messages.list.clear(); scene(1).event(main.views[1].ship, "asteroid_bump"); check(main.views[1].messages.list.size() == 1, "Keine Meldung: %s" % why)

## Ganz im Bild, nach den Seiten gemessen. Die Kamera zieht weich nach, darum ein paar Pixel Nachsicht.
func inside(p: int) -> bool:
	var f = rule(p).flight; var k: float = main.views[p].flight.cam_scale; var gap := Vector2(f.x, f.y).rotated(PI / 2.0 - main.views[p].ship.up_angle()).abs() * 0.5
	return (gap.x + f.rock.radius) * k < main.views[p].flight.size.x * 0.5 + 8.0

## Aufeinanderfolgende Bilder: Die Drehung läuft gleichmäßig mit der Weltzeit, ohne Sprung.
func turning() -> void:
	var f = rule(0).flight; var s = main.views[0].ship; var steps: Array = []
	for i in FOLGE:
		var was := [f.turn, s.now()]; await frames(30); steps.append(angle_difference(was[0], f.turn) / (s.now() - was[1])); await shot("folge_%d" % i)
	check(steps.all(func(v: float) -> bool: return absf(v - f.rock.spin) < 0.0005) and absf(angle_difference(f.turn, f.rock.turn(s.now()))) < 0.002, "Dreht ungleichmäßig: %s, soll %.4f" % [steps, f.rock.spin])
