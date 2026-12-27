extends "res://tests/bots/helfer.gd"
## Der Start des Sternenschiffs, nur mit den Eingaben, die auch Spieler haben: Schub, Lenken, die Haltetaste und die Stufentaste.
const Start = preload("res://scripts/challenges/launch.gd")
const Schiff = preload("res://scripts/projects/starship.gd")
const Result = preload("res://scripts/result.gd")
## Güte der vier Teile: das einfachste Schiff, eines auf dem Weg zum nächsten Stern, ein riesiger Rumpf, ein starker Antrieb, das größte.
const SCHIFFE := {"einfach": [1, 1, 1, 1], "mittel": [4, 4, 4, 4], "riesiger Rumpf": [9, 1, 1, 1], "starker Antrieb": [1, 9, 1, 1], "alles": [9, 9, 9, 9]}

## Was die Herausforderung von einer Bildschirmhälfte braucht.
class Haelfte:
	var camp
	var mission
	var joint
	var player := 0
	var pilot := ""
	var simulation := false

## Ein Mensch am Steuer: schaut hin, drückt mit Verzögerung, jede Taste ganz oder gar nicht.
class Hand:
	var late := 0.25       # Pause zwischen Hinschauen und Drücken, in Sekunden
	var blur := 1.0        # so weit verschätzt er sich beim Kurs, in Grad
	var pace := 3.0        # Tempo im Dock
	var gas := 0.7         # so viel Schub will er
	var steers := true     # lenkt er überhaupt?
	var presses := true    # drückt er die Stufentaste, wenn es so weit ist?
	var mash := false      # hämmert er darauf?
	var rng := RandomNumberGenerator.new()
	var think := 0.0
	var seen := []
	var pressed := false   # eben gedrückt: Was er vor sich hat, ist noch das Bild von davor

	func fly(s, l, dt: float) -> void:
		think -= dt
		if think > 0.0: return
		think = late
		if not seen.is_empty(): _do(s, l, seen)       # gehandelt wird nach dem, was er vor einem Augenblick gesehen hat
		seen = [l.phase, l.waiting, l.x, l.vx, l.vy, l.head, l.om, rad_to_deg(l.off()) + rng.randfn() * blur, l.level, l.throttle]

	func _do(s, l, e: Array) -> void:
		s.turn_input = 0.0; s.throttle_input = 0.0; s.strafe = false
		pressed = not pressed and presses and _ready_to_press(e)
		if mash or pressed: s.next_stage()
		if l.phase == "ablegen" and not e[1]:
			s.throttle_input = 1.0 if e[4] < pace - 0.3 else (-1.0 if e[4] > pace + 0.3 else 0.0)
			if not steers: return
			var turn: float = e[5] + e[6] * 3.0
			if absf(turn) > 0.02: s.turn_input = -signf(turn)
			else: s.strafe = true; var want: float = clampf(-e[2] * 0.3, -0.4, 0.4) - e[3]; s.turn_input = signf(want) if absf(want) > 0.06 else 0.0
		elif l.phase != "ablegen":
			s.throttle_input = signf(gas - e[9]) if absf(gas - e[9]) > 0.12 else 0.0
			var off: float = e[7] + rad_to_deg(e[6]) * 0.6
			if steers and absf(off) > 2.0: s.turn_input = -signf(off)

	func _ready_to_press(e: Array) -> bool:
		return e[1] and (e[0] == "ablegen" or absf(e[7]) < 4.0) or e[0] == "trennen" and e[8] <= 0.0

func status(v: Array) -> Dictionary:
	var out := {"parts": {}}
	for i in 4: out["parts"][Schiff.PARTS[i]] = {"value": v[i]}
	return out

## Ein Flug vom Dock bis zum Ende. Gibt [Schiff, Herausforderung, Hälfte] zurück.
func begin(v: Array, c = camp, seed_value := 0) -> Array:
	var s = Ship.new(["kapsel", "tank_m", "luna"], {"computer": 3}); s.epoch = 1000.0 + seed_value
	var h := Haelfte.new(); h.camp = c; h.mission = Mission.new(c, 0)
	for k in s.challenges.values(): k.begin(s, h)
	var l = s.challenges["launch"]; l.start(s, status(v)); return [s, l, h]

func fly(a: Array, hand: Hand, most := 600.0) -> float:
	var s = a[0]; var l = a[1]; var t := 0.0
	while s.outcome == "" and t < most: hand.fly(s, l, D); s.update(D); t += D
	return t

## Mehrere Flüge mit demselben Schiff. Gibt [mittlere Summe der Noten, mittlere Wertung je Phase, längste Zeit] zurück.
func series(title: String, v: Array, setup: Callable, n := 8) -> Array:
	var sum := 0.0; var each := [0.0, 0.0, 0.0]; var longest := 0.0
	for i in n:
		var a := begin(v, camp, i); var hand := Hand.new(); hand.rng.seed = i; setup.call(hand); var t := fly(a, hand); longest = maxf(longest, t)
		check(a[0].outcome == "away" and a[1].scores.size() == 3, "%s: Der Flug endet nicht: %s in %s" % [title, a[0].outcome, a[1].phase])
		for k in 3: each[k] += a[1].scores.get(Start.PHASES[k], 0.0) / n; sum += a[1].grade(Start.PHASES[k]) / float(n)
	print("  %-34s Noten %+.1f, Ablegen %.2f, Kurs %.2f, Tanks %.2f, bis %d s" % [title, sum, each[0], each[1], each[2], longest])
	return [sum, each, longest]

func clumsy(h: Hand) -> void: h.late = 0.5; h.blur = 3.0
func hasty(h: Hand) -> void: h.pace = 8.0; h.gas = 1.0; h.late = 0.5; h.blur = 4.0
func passive(h: Hand) -> void: h.steers = false; h.gas = 1.0
func asleep(h: Hand) -> void: h.steers = false; h.presses = false; h.pace = 0.0
func masher(h: Hand) -> void: h.mash = true

## Gut geflogen gelingt es mit jedem Schiff, schlecht geflogen fehlt Reichweite, und verloren geht es nie.
func t_sternenstart() -> void:
	for k in SCHIFFE:
		var good := series("%s, geübt" % k, SCHIFFE[k], func(_h): pass); check(good[0] >= 2.0, "%s: Geübt zu schwer: %s" % [k, good])
		var bad_one := series("%s, nur Vollgas" % k, SCHIFFE[k], passive); check(bad_one[0] <= -2.0, "%s: Ohne Lenken geht es auch: %s" % [k, bad_one])
		var fair := series("%s, ungenau" % k, SCHIFFE[k], clumsy); check(fair[0] <= good[0] and fair[0] > bad_one[0], "%s: Ungenau: %s" % [k, fair])
		var rush := series("%s, hastig" % k, SCHIFFE[k], hasty); check(rush[0] < good[0], "%s: Hast kostet nichts: %s" % [k, rush])
	# Das gebaute Schiff entscheidet: Der große Rumpf ist träge, der starke Antrieb schnell fertig
	var small = begin(SCHIFFE["einfach"])[1]; var hull = begin(SCHIFFE["riesiger Rumpf"])[1]; var drive = begin(SCHIFFE["starker Antrieb"])[1]
	check(hull.mass > small.mass and hull.length > small.length and hull.tanks > small.tanks and drive.lasts(Start.BURN) < small.lasts(Start.BURN) and small.lasts(Start.BURN) < hull.lasts(Start.BURN), "Rumpf und Antrieb ändern den Flug nicht")
	verdict("STERNENSTART")

## Wer nichts tut, hämmert oder abbricht, bekommt trotzdem ein Ende. Kein Flug geht verloren, und jede Taste tut nur, was sie soll.
func t_sternenstart_tasten() -> void:
	for k in ["einfach", "alles"]:
		var out := series("%s, niemand am Steuer" % k, SCHIFFE[k], asleep, 2); check(out[0] == -3.0 and out[2] < 420.0, "%s: Niemand am Steuer: %s" % [k, out])
		out = series("%s, hämmert auf die Taste" % k, SCHIFFE[k], masher, 2); check(out[1][2] < Start.FAIR, "%s: Hämmern lohnt sich: %s" % [k, out])
	var a := begin(SCHIFFE["mittel"]); var s = a[0]; var l = a[1]; var parts: int = s.segs.size(); var seen := {}
	check(l.phase == "ablegen" and l.waiting and s.busy == l, "Der Start beginnt nicht im Dock")
	# Vor dem Lösen halten die Klammern
	s.throttle_input = 1.0; for i in 60: s.update(D)
	check(l.waiting and l.y == 0.0 and s.thrust_now == 0.0, "Die Klammern halten nicht"); check(s.nav_plan()[0].begins_with("Stufentaste"), "Ansage: %s" % [s.nav_plan()])
	s.next_stage(); s.update(D); check(not l.waiting and "launch_free" in s.events, "Die Stufentaste löst die Klammern nicht")
	# Schub, Lenken, Schieben, jedes für sich
	s.throttle_input = 1.0; for i in 60: s.update(D)
	check(l.vy > 0.3, "Schub wirkt nicht: %f" % l.vy); s.throttle_input = -1.0; for i in 40: s.update(D)
	check(l.vy < 0.2, "Bremsen wirkt nicht: %f" % l.vy); s.throttle_input = 0.0
	var om: float = l.om; s.turn_input = 1.0; for i in 30: s.update(D)
	check(l.om > om, "Lenken nach rechts dreht nicht nach rechts"); var vx: float = l.vx; om = l.om; s.strafe = true; for i in 30: s.update(D)
	check(l.vx > vx and l.om <= om, "Die Haltetaste schiebt nicht: %f, %f" % [l.vx - vx, l.om - om]); s.strafe = false; s.turn_input = 0.0
	# Bis zum Ende, und dabei jede Ansage einmal
	var hand := Hand.new(); var t := 0.0; var marks := {}
	while s.outcome == "" and t < 400.0:
		hand.fly(s, l, D); s.update(D); t += D; seen[l.phase] = true; var told: Array = s.nav_plan()
		if s.outcome == "": check(told.size() == 3 and told[0] != "" and not s.can_warp() and absf(s.earth_altitude()) > 90000.0, "Keine Ansage in %s: %s" % [l.phase, told])
		for e in s.events: marks[e] = true
		s.events.clear()
	check(s.segs.size() == parts and s.outcome == "away" and seen.keys() == Start.PHASES + ["fertig"], "Ablauf: %s, %s, %d Stufen" % [seen.keys(), s.outcome, s.segs.size()])
	for e in ["launch_brennen", "launch_ignite", "launch_trennen", "launch_empty", "launch_drop", "launch_away"]: check(marks.has(e), "%s fehlt: %s" % [e, marks.keys()])
	# Zu früh und zu spät abgeworfen zählt weniger als rechtzeitig
	var worth: Array = []
	for wait in [-2.0, 0.5, 3.0, 99.0]:
		a = begin(SCHIFFE["einfach"]); s = a[0]; l = a[1]; l._enter(s, "trennen", false); l.head = l.course; l.throttle = 0.7; t = 0.0; var empty: float = l.lasts(Start.TANK) / 0.7
		while l.dropped == 0 and t < 60.0:
			t += D
			if t >= empty + wait: s.next_stage()
			s.update(D); l.head = l.course; l.om = 0.0
			if wait > 50.0 and l.dropped > 0: check(l.late == 0.0 and t < empty + Start.TEAR + 0.2, "Der leere Tank reißt nicht ab")
		worth.append(l.drops[0])
	print("  zu früh %.2f, rechtzeitig %.2f, zu spät %.2f, abgerissen %.2f" % worth); check(worth[1] == 1.0 and worth[0] < 0.5 and worth[2] < 0.7 and worth[3] == 0.0, "Wertung der Tanks: %s" % [worth])
	verdict("STERNENSTART TASTEN")

func sternenschiff(kind := "industrie") -> Schiff:
	camp = Campaign.new(1); var z: Schiff = camp.team.projects["starship"]; z.start(camp, kind, 0); return z

## Die Noten kommen einmal im Sternenschiff an, ändern seine Reichweite, und andere Flüge merken nichts davon.
func t_sternenstart_wertung() -> void:
	var z := sternenschiff(); z.loads = {"rumpf": 3, "antrieb": 2, "energie": 3, "passagiere": 2}; z.bonus = {"rumpf": 1, "antrieb": 0, "energie": 0, "passagiere": 0}
	var before := z.status(camp); var reach := {}
	for how in ["gut", "schlecht", "abgebrochen"]:
		z.bonus = {"rumpf": 1, "antrieb": 0, "energie": 0, "passagiere": 0}; var a := begin([5, 3, 4, 3]); var hand := Hand.new()
		if how == "schlecht": hasty(hand); hand.steers = false
		if how == "abgebrochen": for i in 30: a[0].update(D)
		if how == "abgebrochen": a[0].outcome = "abort"
		else: fly(a, hand)
		var lines: Array = a[1].result(a[0], a[2]); var now := z.status(camp); reach[how] = now["stage"]; print("  %s: Stufe %d statt %d, %s" % [how, now["stage"], before["stage"], lines])
		check(lines.size() == 3 and lines.all(func(r): return Result.amounts(r[1]).is_empty()), "%s: Zeilen der Abrechnung: %s" % [how, lines])
		for p in Start.PHASES: var part: String = Start.INFO[p]["part"]; check(z.bonus[part] == a[1].grade(p) + int(part == "rumpf"), "%s: %s bekommt %d" % [how, part, z.bonus[part]])
		var once := z.bonus.duplicate(); check(a[1].result(a[0], a[2]) == [] and z.bonus == once, "%s: doppelt gebucht" % how)
		check(a[1].loss(a[0]) == [], "%s: Das Schiff gilt als verloren" % how)
	check(reach["gut"] > reach["schlecht"] and reach["schlecht"] >= 1 and reach["abgebrochen"] == 1, "Die Reichweite hängt nicht am Flug: %s" % reach)
	# Nach dem Start ändert ein Flug nichts mehr
	var a := begin([5, 3, 4, 3]); fly(a, Hand.new()); z.depart(camp); var kept := z.bonus.duplicate(); a[1].result(a[0], a[2]); check(z.bonus == kept, "Nach dem Start noch gebucht")
	# Ein gewöhnlicher Flug: dieselbe Bahn wie ohne die Herausforderung, keine Ansage, keine Zeile
	var ships: Array = [0, 1].map(func(_i): return Ship.new(["kapsel", "tank_m", "luna"], {"computer": 3})); ships[1].challenges.erase("launch")
	for s in ships:
		for i in 1200:
			if i == 0: s.next_stage()
			s.turn_input = 0.3 if i > 300 else 0.0; s.update(D)
	var l = ships[0].challenges["launch"]; check(ships[0].x == ships[1].x and ships[0].y == ships[1].y and ships[0].busy == null and l.plan(ships[0]) == [] and l.result(ships[0], a[2]) == [], "Gewöhnliche Flüge ändern sich")
	# Schiff und Herausforderung halten sich nicht gegenseitig im Speicher
	ships.clear(); l = null; var gone: WeakRef = weakref(begin([1, 1, 1, 1])[0]); check(gone.get_ref() == null, "Das Schiff bleibt im Speicher")
	verdict("STERNENSTART WERTUNG")
