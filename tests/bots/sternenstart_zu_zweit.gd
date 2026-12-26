extends "res://tests/bots/helfer.gd"
## Der Start des Sternenschiffs mit zwei Personen: Eine lenkt, die andere hat Schub, Stufen und Energie. Beide drücken nur, was Spieler drücken können.
const Joint = preload("res://scripts/joint.gd")
const Start = preload("res://scripts/challenges/launch.gd")
const Solo = preload("res://tests/bots/sternenstart.gd")
const Controls = preload("res://scripts/controls.gd")
const W = preload("res://scripts/widgets.gd")

## Die Person in der Werkstatt: schaut hin, drückt mit Verzögerung, jede Taste ganz oder gar nicht.
class Partner:
	var late := 0.25
	var blur := 1.0        # so weit verschätzt sie sich beim Kurs, in Grad
	var pace := 3.0        # Tempo im Dock
	var gas := 0.7
	var share := true      # verteilt sie die Energie?
	var fixed := 0.0       # oder lässt sie den Hebel dort stehen
	var presses := true
	var mash := false
	var rng := RandomNumberGenerator.new()
	var think := 0.0
	var seen := []
	var pressed := false

	func fly(j, l, dt: float) -> void:
		think -= dt
		if think > 0.0: return
		think = late
		if not seen.is_empty(): _do(j, seen)
		seen = [l.phase, l.waiting, l.vy, absf(rad_to_deg(l.off()) + rng.randfn() * blur), l.level, l.throttle, l.energy]

	func _do(j, e: Array) -> void:
		var push := 0.0; var turn := 0.0
		pressed = not pressed and presses and (e[1] and (e[0] == "ablegen" or e[3] < 4.0) or e[0] == "trennen" and e[4] <= 0.0)
		if e[0] == "ablegen" and not e[1]: push = 1.0 if e[2] < pace - 0.3 else (-1.0 if e[2] > pace + 0.3 else 0.0)
		elif e[0] != "ablegen" and absf(gas - e[5]) > 0.12: push = signf(gas - e[5])
		var want := fixed                      # neben dem Kurs in die Steuerung, sonst in den Antrieb
		if share: want = 0.6 if e[3] > 5.0 or e[0] == "ablegen" or e[1] else -0.3
		if absf(want - e[6]) > 0.12: turn = signf(want - e[6])
		j.take(turn, push, false, mash or pressed)

## Wie im Spiel: Das Manöver rechnet nach jedem Schritt des Schiffs. Gibt [Schiff, Herausforderung, Hälfte, Manöver] zurück.
func begin(v: Array, seed_value := 0, p := 0, c = camp) -> Array:
	var j := Joint.new(); var s = Ship.new(["kapsel", "tank_m", "luna"], {"computer": 3}); s.epoch = 1000.0 + seed_value
	var h := Solo.Haelfte.new(); h.camp = c; h.mission = Mission.new(c, p); h.joint = j; h.player = p
	for k in s.challenges.values(): k.begin(s, h)
	var ref: WeakRef = weakref(s); s.on_step = func(dt: float) -> void: j.step(ref.get_ref(), dt)
	var parts := {}
	for i in 4: parts[Solo.Schiff.PARTS[i]] = {"value": v[i]}
	s.challenges["launch"].start(s, {"parts": parts}); return [s, s.challenges["launch"], h, j]

func fly(a: Array, hand, partner, joins := 0.0, most := 600.0) -> float:
	var s = a[0]; var l = a[1]; var j = a[3]; var q: int = 1 - a[2].player; var t := 0.0
	while s.outcome == "" and t < most:
		if t >= joins and j.calls(q): j.accept(q)
		hand.fly(s, l, D)
		if j.helps(q): partner.fly(j, l, D)
		s.update(D); t += D
	return t

## Mehrere Flüge mit demselben Schiff. Gibt [mittlere Summe der Noten, mittlere Wertung je Phase, längste Zeit] zurück.
func series(title: String, v: Array, pilot: Callable, helper: Callable, n := 8) -> Array:
	var sum := 0.0; var each := [0.0, 0.0, 0.0]; var longest := 0.0
	for i in n:
		var a := begin(v, i, i % 2); var hand := Solo.Hand.new(); hand.rng.seed = i; hand.presses = false; pilot.call(hand)
		var partner := Partner.new(); partner.rng.seed = 100 + i; helper.call(partner); longest = maxf(longest, fly(a, hand, partner))
		check(a[0].outcome == "away" and a[1].scores.size() == 3 and a[3].state == "" and "unterwegs" in a[3].note, "%s: Der Flug endet nicht: %s in %s, %s" % [title, a[0].outcome, a[1].phase, a[3].state])
		for k in 3: each[k] += a[1].scores.get(Start.PHASES[k], 0.0) / n; sum += a[1].grade(Start.PHASES[k]) / float(n)
	print("  %-46s Noten %+.1f, Ablegen %.2f, Kurs %.2f, Tanks %.2f, bis %d s" % [title, sum, each[0], each[1], each[2], longest])
	return [sum, each, longest]

func good(_h) -> void: pass
func clumsy(h) -> void: h.late = 0.5; h.blur = 3.0
func hasty(h) -> void: h.pace = 8.0; h.gas = 1.0; h.late = 0.5; h.blur = 4.0
func no_steering(h) -> void: h.steers = false
func asleep(h) -> void: h.presses = false; h.pace = 0.0; h.share = false; h.gas = 0.7
func masher(h) -> void: h.mash = true
func all_drive(h) -> void: h.share = false; h.fixed = -1.0
func all_steering(h) -> void: h.share = false; h.fixed = 1.0

## Zu zweit gelingt es mit jedem Schiff. Macht eine der beiden Personen ihren Teil schlecht, kostet das Reichweite, aber nie das Schiff.
func t_sternenstart_zu_zweit() -> void:
	for k in Solo.SCHIFFE:
		var v: Array = Solo.SCHIFFE[k]
		var both := series("%s, beide geübt" % k, v, good, good); check(both[0] >= 2.0, "%s: Zu zweit zu schwer: %s" % [k, both])
		var fair := series("%s, beide ungenau" % k, v, clumsy, clumsy); check(fair[0] <= both[0] and fair[0] > 0.0, "%s: Ungenau: %s" % [k, fair])
		var rush := series("%s, Hast am Schub" % k, v, good, hasty); check(rush[0] < both[0], "%s: Hast am Schub kostet nichts: %s" % [k, rush])
		var lost := series("%s, niemand lenkt" % k, v, no_steering, good); check(lost[0] < fair[0] and lost[1][0] < Start.GOOD, "%s: Ohne Lenken geht es auch: %s" % [k, lost])
	for k in ["einfach", "alles"]:
		var out := series("%s, niemand am Schub" % k, Solo.SCHIFFE[k], good, asleep, 2); check(out[0] < 0.0 and out[2] < 420.0, "%s: Niemand am Schub: %s" % [k, out])
		out = series("%s, hämmert auf die Taste" % k, Solo.SCHIFFE[k], good, masher, 2); check(out[1][2] < Start.FAIR, "%s: Hämmern lohnt sich: %s" % [k, out])
	verdict("STERNENSTART ZU ZWEIT")

## Die Energie hält das Schiff ruhig oder gibt dem Antrieb mehr, beides zugleich geht nicht.
func t_sternenstart_energie() -> void:
	var l = begin([1, 1, 1, 1])[1]; l.energy = 1.0; check(l.unrest() == 1.0 and l.drive() == 1.0, "Die Energie wirkt auch allein")
	# Gleiche Eingaben, andere Verteilung: im Dock Tempo nach vorn und zur Seite, Ertrag und Tempo beim Brennen, Zug am Schiff, Ruck beim Abwerfen
	var out := {}
	for e in [-1.0, 0.0, 1.0]:
		var a := begin([4, 4, 4, 4]); var s = a[0]; l = a[1]; var j = a[3]; s.update(D); j.accept(1); l.energy = e; j.take(0.0, 1.0, false, true)
		for i in 3: s.update(D)
		check(not l.waiting, "Klammern"); l.vx = 0.0; l.om = 0.0; s.strafe = true; s.turn_input = 1.0
		for i in 60: s.update(D)
		var row := [l.vy, l.vx]; s.strafe = false; s.turn_input = 0.0; j.take(0.0, 0.0, false, false); l._enter(s, "brennen", false); l.throttle = 0.7
		for i in 120: l.head = l.course; l.om = 0.0; s.update(D)
		row += [l.gain, l.speed]; l.head = l.course + 0.1; l.om = 0.0; for i in 10: s.update(D)
		row.append(absf(l.om)); l._enter(s, "trennen", false); l.om = 0.0; l._drop(s, 1.0, Start.KICK); out[e] = row + [absf(l.om)]
	print("  ", out)
	for i in 6:
		var values: Array = [out[-1.0][i], out[0.0][i], out[1.0][i]]
		check(values[0] > values[1] and values[1] > values[2] if i != 1 else values[0] < values[1] and values[1] < values[2], "Die Energie wirkt nicht auf Wert %d: %s" % [i, values])
	# Wer den Hebel ganz auf eine Seite stellt und dort lässt, verschenkt die beste Note: in der Steuerung fehlt Schub, im Antrieb reißt jeder Abwurf das Schiff vom Kurs
	for k in ["einfach", "mittel", "alles"]:
		var v: Array = Solo.SCHIFFE[k]; var both := series(k + ", verteilt", v, good, good); var turned := series(k + ", alles in die Steuerung", v, good, all_steering); var driven := series(k + ", alles in den Antrieb", v, good, all_drive)
		check(turned[0] < both[0] and turned[1][1] < Start.GOOD, "%s: Alles in die Steuerung ist genauso gut: %s, %s" % [k, turned, both]); check(driven[0] < both[0] and driven[1][2] < Start.GOOD, "%s: Alles in den Antrieb ist genauso gut: %s, %s" % [k, driven, both])
	verdict("STERNENSTART ENERGIE")

## Rufen, einsteigen, aussteigen, allein weiter: Jede Taste gehört genau einer Person.
func t_sternenstart_rollen() -> void:
	for p in 2:
		var a := begin(Solo.SCHIFFE["mittel"], 0, p); var s = a[0]; var l = a[1]; var j = a[3]; var q := 1 - p; var other := "Spieler %d" % (q + 1)
		s.update(D); check(j.calls(q) and not l.helped() and j.role["id"] == "antrieb", "Kein Ruf im Dock"); check(s.nav_plan()[0].begins_with("Stufentaste"), "Ansage allein: %s" % [s.nav_plan()])
		j.accept(q); s.update(D); check(l.helped() and other in s.nav_plan()[0] and ("Spieler %d bereit" % (p + 1)) in j.role["text"], "Ansagen zu zweit: %s, %s" % [s.nav_plan(), j.role["text"]])
		# Stufentaste und Schub der fliegenden Person tun nichts mehr, ihr Lenken schon
		s.next_stage(); s.throttle_input = 1.0; for i in 30: s.update(D)
		check(l.waiting and l.y == 0.0, "Die fliegende Person löst die Klammern"); j.take(0.0, 0.0, false, true); for i in 30: s.update(D)
		check(not l.waiting and l.vy == 0.0, "Klammern lösen: %s, Schub der fliegenden Person: %f" % [l.waiting, l.vy]); s.throttle_input = 0.0; j.take(0.0, 1.0, false, false); s.turn_input = 1.0; var om: float = l.om; for i in 30: s.update(D)
		check(l.vy > 0.1 and l.om > om, "Schub der helfenden Person: %f, Lenken: %f" % [l.vy, l.om])
		# Die Energie der helfenden Person lenkt nicht
		s.turn_input = 0.0; s.strafe = false; var before: float = l.energy; om = l.om; j.take(-1.0, 0.0, false, false); for i in 30: s.update(D)
		check(l.energy < before - 0.3 and l.om <= om, "Energie verteilen: %f, Drehung %f" % [l.energy, l.om - om])
		# Aussteigen: der Flug steht, dann allein weiter mit allen Tasten. Zurückkommen geht nicht mehr
		j.leave(); check(j.waits(p) and not l.helped(), "Aussteigen: %s" % j.state); j.alone(); var vy: float = l.vy; s.throttle_input = 1.0; for i in 30: s.update(D)
		check(l.vy > vy and l.unrest() == 1.0 and j.state == "", "Allein weiter: %f, %s" % [l.vy - vy, j.state]); s.throttle_input = 0.0
		var hand := Solo.Hand.new(); fly(a, hand, Partner.new()); check(s.outcome == "away" and l.grade("trennen") >= 0, "Allein zu Ende geflogen: %s, %s" % [s.outcome, l.scores])
	# Wer erst mitten im Flug einsteigt, übernimmt den Antrieb, wie er gerade läuft
	for joins in [15.0, 45.0, 70.0]:
		var a := begin(Solo.SCHIFFE["einfach"]); var hand := Solo.Hand.new(); fly(a, hand, Partner.new(), joins); check(a[0].outcome == "away" and Start.PHASES.all(func(x): return a[1].grade(x) >= 0), "Einstieg nach %d s: %s" % [joins, a[1].scores])
	# Die Noten kommen auch zu zweit im Sternenschiff an
	camp = Campaign.new(1); var z = camp.team.projects["starship"]; z.start(camp, "industrie", 0); var a := begin(Solo.SCHIFFE["mittel"], 0, 0, camp); fly(a, Solo.Hand.new(), Partner.new()); a[1].result(a[0], a[2])
	for x in Start.PHASES: check(z.bonus[Start.INFO[x]["part"]] == a[1].grade(x), "Note für %s: %s" % [x, z.bonus])
	# Schiff und Herausforderung bleiben nicht im Manöver hängen
	var gone: WeakRef = weakref(a[0]); a[0].on_step = Callable(); a.clear(); check(gone.get_ref() == null, "Das Schiff bleibt im Speicher")
	verdict("STERNENSTART ROLLEN")

## Bei 640 Pixeln passen alle Ansagen, mit Tastatur, Ersatztasten und Controller.
func t_sternenstart_texte() -> void:
	for source in ["keys0", "keys1", "pad"]:
		for k in Start.ROLE["keys"]: check(k[1] != "" and Controls.SHORT[k[0]].size() == Controls.names(source, Controls.SHORT[k[0]]).size(), "%s: Taste fehlt: %s" % [source, k])
	var a := begin(Solo.SCHIFFE["alles"]); var s = a[0]; var l = a[1]; var j = a[3]; var hand := Solo.Hand.new(); hand.presses = false; var partner := Partner.new(); hasty(partner); var longest := ""; var seen := {}; var t := 0.0
	s.update(D); j.accept(1)
	while s.outcome == "" and t < 600.0:
		hand.fly(s, l, D); partner.fly(j, l, D); s.update(D); t += D
		if s.outcome != "": break
		var said: String = j.role["text"]; seen[said.split(" ")[0]] = true; longest = said if said.length() > longest.length() else longest
		check(W.para_lines(said, 640.0 - 148.0) <= 2, "Ansage zu lang: " + said)
		check(s.nav_plan().size() == 3 and s.nav_plan()[0] != "" and not "Stufentaste" in s.nav_plan()[0], "Ansage der fliegenden Person: %s" % [s.nav_plan()])
	print("  längste Ansage: ", longest, "\n  ", seen.keys())
	check(seen.size() >= 6 and Start.ROLE["text"].begins_with("Du gibst"), "Ansagen fehlen: %s" % [seen.keys()]); verdict("STERNENSTART TEXTE")
