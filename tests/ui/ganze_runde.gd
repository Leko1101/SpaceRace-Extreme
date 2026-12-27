extends "res://tests/ui/ganzer_abend.gd"
## Eine ganze Runde wie zwei Leute am Abend: vom Titelbild durch zwölf Wochen zurück auf das Titelbild, nur mit Tasten.
## Beide bauen, forschen, fliegen und lesen die Abrechnung gleichzeitig, jeder in seinem Takt. Wer irgendwo nicht weiterkommt, fällt auf.
##
## 1. Tastatur und Controller: in den ersten drei Wochen jeder Start geflogen, der letzte bis in den Orbit und zurück, danach ein Hüpfer je Woche.
##    Das Spiel wird zwischendurch geschlossen und neu geöffnet: in der Besprechung, zwischen zwei Flügen, in der letzten Woche, nach dem Ende.
## 2. Tastatur und Ersatztasten: ein Team, das nur abstürzt und nie Geld hat. Auch das kommt bis zum Titelbild.
##
## Was ganzer_abend.gd schon prüft (Bauprojekte, Abschied, die drei Enden), steht dort. Besprechung und Ende kommen von dort.
const School = preload("res://scripts/school.gd")

const PATIENCE := 60 * 900          # so viele Bilder darf eine Woche höchstens dauern, bevor jemand als hängengeblieben gilt

var down := [{}, {}]                # gehaltene Tasten je Person
var rest := [0, 0]                  # Denkpause: vorher drückt diese Person nichts
var tick := 0
var goal := [0, 0]                  # so viele Starts will jeder diese Woche fliegen
var bought := 0                     # Woche, für die Person 1 schon im Labor war
var weak := false                   # das Team, dem nichts gelingt
var orbits := 0
var closing := false                # nach dem ersten Flug warten beide in der Werkstatt, dann wird das Spiel geschlossen

## Wie im Gerüst, nur ohne dessen Grenze: Sie zählt Spielzeit, und ein ganzer Abend hat mehr als 280 Sekunden davon. Hier gilt die Uhr, knapp unter der Grenze in ci.sh.
func _initialize() -> void:
	if OS.get_environment("XDG_DATA_HOME") == "": print("FEHLER: XDG_DATA_HOME fehlt, der Test würde echte Spielstände überschreiben"); quit(1); return
	main = load("res://scenes/main.tscn").instantiate(); root.add_child(main)
	await frames(30); await test()
	print("%s, %d Prüfungen" % ["in Ordnung" if bad.is_empty() else "FEHLER: %s" % [bad], count]); quit(int(not bad.is_empty() or count == 0))

func _process(_delta: float) -> bool:
	if Time.get_ticks_msec() > 840000: print("FEHLER: Zeitgrenze. %s, Zustand %s, Woche %d, bisher %s" % [run, main.state, main.camp.week, bad]); quit(1)
	return false

func test() -> void:
	var had: int = C.pad
	await evening_of("Runde", 0); await evening_of("Schwaches Team", -1)
	C.pad = had; C.setup()

func evening_of(name: String, pad: int) -> void:
	run = name; lifted = 0; weak = pad < 0; asked = []; bought = 0; orbits = 0; C.pad = pad; C.setup()
	if main.state != "titel": main.state = "titel"; main.menu.open("titel")
	await new_game(); var c = main.camp
	for week in range(1, c.WEEKS + 1):
		say(main.camp.week == week and main.state == "auswahl", "Keine Besprechung in Woche %d: %s" % [week, main.state])
		if week == 1: await shot("%s_1_leute" % run)
		await meeting({}); await fly_week(week); await read_report(week)
	c = main.camp; say(c.over, "Nach zwölf Wochen ist nicht Schluss"); say(c.last_flown and lifted > 0, "Das Sternenschiff ist nicht geflogen")
	var flown: int = c.progs[0].flights + c.progs[1].flights
	print("%s: %d Flüge, %d Orbits, %d € verdient, gelungen %s" % [run, flown, orbits, c.team.earned, c.chronicle.map(func(e: Array) -> String: return e[2])])
	if weak: say(c.find("s_orbit")["done"] == 0 and c.team.station.modules.size() <= 1, "Das schwache Team hat doch etwas geschafft")
	else: say(c.find("s_orbit")["done"] > 0, "Kein Orbit in der ganzen Runde")
	await finale(1); say(main.menu.page == "titel", "Kein Titelbild: %s" % main.menu.page)

## Beide nehmen je einen Wochenauftrag an. In Woche 2 wird das Spiel danach geschlossen, mitten in der Besprechung.
func contracts() -> void:
	var both := mini(2, main.camp.weekly().size()); say(both > 0, "Es gibt keine Wochenaufträge")
	for p in both:
		for i in p: await press(p, "down")
		await press(p, "ok")
	if main.camp.week == 2 and not weak: await restart(); await until(func() -> bool: return main.draft.age > 0.3)
	say(main.camp.weekly().filter(func(o: Dictionary) -> bool: return o["taken"]).size() == both, "Angenommen sind nicht %d Aufträge" % both)

# --- Titelbild, schließen und wieder öffnen ---------------------------------------------------------

func row(word: String) -> int:
	return main.menu.items.find_custom(func(i: Array) -> bool: return i[0].begins_with(word))

func pick(p: int, word: String) -> void:
	await frames(15); say(row(word) >= 0, "Kein Menüpunkt %s: %s" % [word, main.menu.items])
	for i in 12: if main.menu.cursor != row(word): await press(p, "down")
	await press(p, "ok"); await frames(12)

func new_game() -> void:
	await pick(0, "Neues Spiel")
	if main.state == "titel": await pick(0, "Ja")                   # die Rückfrage, wenn es schon einen Stand gibt
	await frames(10); say(main.state == "auswahl" and main.camp.week == 1 and main.camp.plan["stage"] == "leute", "Neues Spiel beginnt nicht: %s" % main.state)

## Fenster schließen und das Spiel neu starten. Es geht dort weiter, wo es war.
func restart() -> void:
	for p in 2: for a in down[p].keys(): key(p, a, false)
	var was: String = main.state; var before: Dictionary = main.camp.to_dict(); var pad: int = C.pad
	main.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST); main.queue_free(); await frames(5)
	main = load("res://scenes/main.tscn").instantiate(); root.add_child(main); await frames(20); C.pad = pad; C.setup()
	say(main.menu.items[main.menu.cursor][0] == "Weiterspielen", "Der Zeiger steht nicht auf Weiterspielen: %s" % [main.menu.items]); await press(0, "ok"); await frames(20)
	say(main.state == was, "Nach dem Neustart: %s statt %s" % [main.state, was])
	say(_same(JSON.parse_string(JSON.stringify(main.camp.to_dict())), JSON.parse_string(JSON.stringify(before))), "Nach dem Neustart ist der Stand ein anderer")

# --- Tasten halten ------------------------------------------------------------------------------------

func key(p: int, a: String, on: bool) -> void:
	if down[p].get(a, false) == on: return
	down[p][a] = on; var e: InputEvent
	if p == 1 and C.has_pad() and C.PAD_BUTTONS.has(a): e = InputEventJoypadButton.new(); e.device = C.pad; e.button_index = C.PAD_BUTTONS[a]; e.pressed = on
	elif p == 1 and C.has_pad(): e = InputEventJoypadMotion.new(); e.device = C.pad; e.axis = C.PAD_AXES[a][0]; e.axis_value = C.PAD_AXES[a][1] if on else 0.0
	else: e = InputEventKey.new(); e.physical_keycode = C.KEYS[p][a][0]; e.pressed = on
	Input.parse_input_event(e)

## Kurzer Druck, danach eine Denkpause.
func tap(p: int, a: String) -> void:
	key(p, a, true); rest[p] = tick + 14; await process_frame; await process_frame; key(p, a, false)

# --- Eine Woche -----------------------------------------------------------------------------------------

func fly_week(week: int) -> void:
	goal = [3, 3] if week <= 3 and not weak else [1, 1]
	if weak: main.camp.team.money = 0
	await until(func() -> bool: return main.views[0].active)
	if week in [1, 4, 9]: await frames(20); await shot("%s_werkstatt_%d" % [run, week])
	closing = not weak and week in [3, 12]; var n := 0
	RenderingServer.render_loop_enabled = false     # gezeichnet wird nur für Bilder, das spart fast die ganze Zeit. Braucht den festen Takt
	while main.state == "spiel" and n < PATIENCE:
		if closing and main.camp.used == [1, 1] and main.views.all(func(v) -> bool: return v.mode == "hangar"):
			closing = false; var used: Array = main.camp.used.duplicate(); await restart(); say(main.camp.used == used, "Nach dem Neustart zählen die Starts anders")
		for p in 2: act(p)
		for v in main.views: v.visible = v.mode != "flug" or n % 20 == 0     # im Flug reicht jedes zwanzigste Bild
		await process_frame; n += 1; tick += 1
	RenderingServer.render_loop_enabled = true
	for v in main.views: v.visible = true
	say(not closing, "Nie waren beide nach einem Flug in der Werkstatt")
	for p in 2: for a in down[p].keys(): key(p, a, false)
	say(main.state == "bericht", "Die Woche endet nicht: %s, Starts %s, fertig %s, Ansichten %s" % [main.state, main.camp.used, main.camp.ready, main.views.map(func(v) -> String: return v.mode)])
	print("%s, Woche %d: %d s Spielzeit, Uhr %d s, Starts %s, Geld %d, Orbits %d" % [run, week, n / 60, Time.get_ticks_msec() / 1000, main.camp.used, main.camp.team.money, orbits])
	await frames(5)

func read_report(week: int) -> void:
	if week in [1, 12]: await create_timer(1.0).timeout; await shot("%s_bericht_%d" % [run, week])
	for i in 12: if main.state == "bericht": await create_timer(0.4).timeout; await press(i % 2, "ok")
	await frames(20)

## Was diese Person jetzt drückt. Sie sieht nur, was auch auf dem Bildschirm steht.
func act(p: int) -> void:
	var v = main.views[p]
	match v.mode:
		"flug": steer(p, v)
		"hangar": workshop(p, v)
		"ergebnis":
			for a in ["left", "right", "thr_up", "thr_down", "hold"]: key(p, a, false)
			if v.last and v.mode_time < 0.05: lifted += 1; key(p, "ok", false)
			if tick >= rest[p] and v.mode_time > 1.0:
				if v.ship.flags.has("orbit"): orbits += 1
				tap(p, "ok")

func workshop(p: int, v) -> void:
	if main.camp.last_ready() and p == main.camp.lead():     # wer leitet, fliegt am Ende das Sternenschiff
		if tick < rest[p] or v.mode_time < 0.3 or closing: return
		key(p, "abort", false)
		if v.hangar.front() != v.hangar.tabs["build"]: tap(p, "tab_next")
		elif v.labels()["start"] != "": tap(p, "start")
		else: tap(p, "ok" if v.hangar.on_launch else "down")
		return
	for a in ["left", "right", "thr_up", "thr_down"]: if v.mode_time < 0.1: key(p, a, false)
	var c = main.camp; var h = v.hangar
	if tick < rest[p] or v.mode_time < 0.3 or closing and c.used[p] == 1: return
	if c.used[p] >= goal[p]: key(p, "abort", c.used[p] < c.STARTS and not c.ready[p]); return
	if p == 0 and bought < c.week:                          # einmal je Woche ins Labor, das Billigste kaufen, was geht
		if h.front() != h.tabs["lab"]: tap(p, "tab_next"); return
		var can: Array = range(Parts.RESEARCH.size()).filter(func(i: int) -> bool: var cost: Array = c.price(Parts.RESEARCH[i]); return v.prog.research_problem(Parts.RESEARCH[i]) == "" and not cost.is_empty() and cost[0] <= c.team.money - 200 and cost[1] <= c.team.wissen)
		if can.is_empty(): bought = c.week; return
		can.sort_custom(func(a: int, b: int) -> bool: return c.price(Parts.RESEARCH[a])[0] < c.price(Parts.RESEARCH[b])[0])
		if h.lab_cursor == can[0]: var money: int = c.team.money; bought = c.week; await tap(p, "ok"); await frames(2); say(c.team.money < money, "Forschen geht nicht")
		else: tap(p, way(h, can[0]))
		return
	if h.front() != h.tabs["build"]: tap(p, "tab_next"); return
	var want := 0 if c.week <= 3 and c.used[p] == 2 and not weak else 1     # erst zwei Hüpfer, dann die Rakete für den Orbit
	if v.prog.slot != want: tap(p, "slot_next"); return
	if c.launch_problem(p) != "": say(false, "Bauplan %d startet nicht: %s" % [want + 1, c.launch_problem(p)]); goal[p] = 0; return
	if v.labels()["start"] != "": tap(p, "start")
	else: tap(p, "ok" if h.on_launch else "down")

## Erste Taste auf dem kürzesten Weg zu dieser Forschung. Nur hinunter und nach rechts führt nicht überall hin.
func way(h, to: int) -> String:
	var steps := {"down": [0, 1], "up": [0, -1], "right": [1, 0], "left": [-1, 0]}; var first := {h.lab_cursor: ""}; var todo := [h.lab_cursor]
	while not todo.is_empty():
		var at: int = todo.pop_front()
		if at == to: return first[at]
		for k: String in steps:
			var next: int = h.lab_move(at, steps[k][0], steps[k][1])
			if not first.has(next): first[next] = k if first[at] == "" else first[at]; todo.append(next)
	say(false, "Im Labor führt kein Weg zu %s" % Parts.RESEARCH[to]["id"]); return "down"

## Den Startflug des Sternenschiffs fliegt dieselbe Hand wie in den Bots, hier aber mit echten Tasten.
class Pult:
	var turn_input := 0.0
	var throttle_input := 0.0
	var strafe := false
	var stage := false
	func next_stage() -> void: stage = true

var hand := Start.Hand.new()
var desk := Pult.new()
var lifted := 0                     # so oft flog das Sternenschiff

func lift(p: int, s) -> void:
	hand.fly(desk, s.challenges["launch"], 1.0 / 60.0)
	key(p, "left", desk.turn_input < 0.0); key(p, "right", desk.turn_input > 0.0); key(p, "hold", desk.strafe)
	key(p, "thr_up", desk.throttle_input > 0.0); key(p, "thr_down", desk.throttle_input < 0.0); key(p, "ok", desk.stage); desk.stage = false

# --- Fliegen --------------------------------------------------------------------------------------------------

func aim(p: int, want: float, now: float) -> void:
	var off := want - now
	if tick % 12 == 0 or absf(off) < 3.0: key(p, "right", off > 5.0); key(p, "left", off < -5.0)

func throttle(p: int, on: bool, ship) -> void:
	key(p, "thr_up", on and ship.throttle < 1.0); key(p, "thr_down", not on and ship.throttle > 0.0)

func steer(p: int, v) -> void:
	var s = v.ship
	if s == null or s.outcome != "": return
	if v.last: lift(p, s); return
	if not s.ignited:
		if tick >= rest[p] and v.mode_time > 0.5: tap(p, "ok")
		return
	var tilt := rad_to_deg(wrapf(s.up_angle() - s.ang, -PI, PI)); var empty: bool = s.delta_v() < 1.0; var go := ""
	if weak: aim(p, 80.0, tilt); return                      # zur Seite und in den Boden
	if v.prog.slot == 1:                                     # der Hüpfer: hinauf, Schub weg, Schirm, warten
		throttle(p, s.altitude() < 2500.0 and s.throttle > 0.0, s)
		if s.vertical_speed() < 0.0 and s.max_alt > 100.0: go = "skip" if s.chute_armed else "ok"
	else:
		var high: float = s.orbit()[0]; var low: float = s.orbit()[1]; var air := 20000.0
		if s.segs.size() > 1 and Parts.seg_fuel(s.bottom()) <= 0.0: go = "ok"
		elif s.chute_armed: go = "skip"
		elif s.flags.has("orbit") and low > 5000.0 and not empty: aim(p, -90.0, tilt); throttle(p, absf(tilt + 90.0) < 15.0, s)
		elif s.flags.has("orbit") and low <= 5000.0 or empty:
			throttle(p, false, s)
			if s.vertical_speed() < 0.0 or empty: go = "ok"
		elif high < School.HIGH and s.altitude() < air: aim(p, School.climb(s.altitude()), tilt); throttle(p, true, s)
		elif s.vertical_speed() > 20.0 and low < 0.0 or s.altitude() < air and high >= School.HIGH: throttle(p, false, s); aim(p, 90.0, tilt)
		else: aim(p, 90.0, tilt); throttle(p, low < air + 1000.0 and absf(tilt - 90.0) < 20.0, s)
	if go != "" and tick >= rest[p]: tap(p, go)
