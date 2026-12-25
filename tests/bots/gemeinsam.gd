extends "res://tests/bots/helfer.gd"
## Gemeinsames Manöver ohne Bildschirm: rufen, annehmen, helfen, vorspulen, pausieren, enden. Die Rolle ist eine Attrappe, zum Abschauen.
const Joint = preload("res://scripts/joint.gd")
const Challenges = preload("res://scripts/challenges/index.gd")

## Eine erfundene Rolle: Die zweite Person bremst eine drehende Trommel.
class Trommel extends "res://scripts/challenges/challenge.gd":
	const READY := true
	const ROLE := {"id": "trommel", "name": "Trommel bremsen", "text": "Halte die Trommel an.", "keys": [["turn", "bremsen"], ["payload", "Klammer"]]}
	var joint
	var pilot := 0
	var near := true
	var spin := 1.0
	var time := 0.0
	var clamps := 0
	var seen := {}
	func begin(_s, view) -> void:
		joint = view.joint; pilot = view.player
	func check(s, _dt: float) -> void:
		if near: joint.offer(pilot, self, s, ROLE)
	func assist(_s, hand: Dictionary, dt: float) -> void:
		time += dt; seen = hand.duplicate(); clamps += int(hand["payload"]); spin -= hand["turn"] * 0.5 * dt
		if spin <= 0.0: joint.end("Die Trommel steht.")

class Haelfte:
	var joint
	var player := 0

func _start(j, player := 0) -> Array:
	var s := Ship.new(["kapsel", "schirm", "tank_m", "funke"], {"computer": 3}); s.heat_proof = true; s.grounded = false; s.ignited = true; s.throttle = 0.0
	var r := 190000.0; s.x = 0.0; s.y = r; s.vx = sqrt(Ship.MU[0] / r); s.max_alt = 90000.0; s.target = "station"
	var v := Haelfte.new(); v.joint = j; v.player = player
	s.challenges["trommel"].begin(s, v); var ref: WeakRef = weakref(s)
	s.on_step = func(dt: float) -> void: j.step(ref.get_ref(), dt)
	s.predict(); return [s, s.challenges["trommel"]]

func t_gemeinsam() -> void:
	Challenges.scripts["trommel"] = Trommel; var j := Joint.new(); var a := _start(j); var s: Ship = a[0]; var h = a[1]
	# Rufen: Der Flug geht weiter, ohne dass jemand annimmt
	var before: float = s.t; for i in 60: s.update(D)
	check(j.state == "ruf" and j.calls(1) and not j.calls(0) and not j.helping(0), "Kein Ruf: %s" % j.state); check(absf(s.t - before - 1.0) < 0.001 and h.time == 0.0, "Ohne Hilfe steht der Flug")
	check("Spieler 2 ist gerufen" in j.status(0)[1] and j.status(1)[1] == "", "Anzeige beim Ruf: %s" % [j.status(0)])
	check(s.skip_to_event(), "Allein vorspulen geht nicht"); s.stop_skip()
	var b := _start(j, 1); b[0].update(D); check(j.pilot == 0 and not j.helping(1), "Zwei Rufe zugleich"); check(not j.accept(0) and j.accept(1) and not j.accept(1), "Annehmen")
	# Helfen: genau ein Aufruf je Rechenschritt, die Nutzlasttaste wirkt einmal
	j.frame(D); j.take(0.5, -1.0, true, true); before = s.t; for i in 60: s.update(D)
	check(absf(h.time - (s.t - before)) < 0.0001 and h.clamps == 1 and absf(h.spin - 0.75) < 0.001, "assist(): %f s, %d Klammern, Drehung %f" % [h.time, h.clamps, h.spin]); check(h.seen["thrust"] == -1.0 and h.seen["strafe"], "Eingaben: %s" % h.seen)
	b[0].update(D); check(h.seen == {"turn": 0.5, "thrust": -1.0, "strafe": true, "payload": false}, "Ein fremder Flug bewegt die Rolle")
	j.take(0.0, 0.0, false, false)
	# Vorspulen nur, wenn beide wollen, in beiden Reihenfolgen. Ein Wunsch lässt sich zurücknehmen und verfällt
	for first in 2:
		j.frame(D); check(j.ask_skip(first) and not j.go, "Vorspulen mit einer Stimme"); check(j.status(1 - first)[0] == "skip" and "zustimmt" in j.status(first)[1], "Wunsch nicht zu sehen: %s %s" % [j.status(0), j.status(1)])
		j.frame(D); check(j.ask_skip(1 - first) and j.go, "Vorspulen mit beiden Stimmen"); j.frame(D); check(not j.go, "Zustimmung gilt länger als ein Bild")
	j.ask_skip(0); j.ask_skip(0); j.ask_skip(1); check(not j.go, "Zurückgenommener Wunsch zählt"); j.frame(9.0); j.ask_skip(0); check(not j.go, "Verfallener Wunsch zählt"); j.ask_skip(1); check(j.go, "Zwei Stimmen")
	check(s.skip_to_event(), "Kein Haltepunkt"); check(j.status(0)[1] == j.status(1)[1] and j.status(0)[1] != "", "Vorspulen nicht auf beiden Hälften"); h.time = 0.0; before = s.t; for i in 30: s.update(D)
	check(s.t - before > 5.0 and absf(h.time - (s.t - before)) < 0.001, "Die Rolle verpasst beim Vorspulen Zeit: %f von %f" % [h.time, s.t - before]); j.take(1.0, 0.0, false, false); check(s.skip_left == 0.0, "Eingreifen hält das Vorspulen nicht an"); j.take(0.0, 0.0, false, false)
	for on in [[true, false], [false, true], [true, true]]:
		j.frame(D); for p in 2: j.ask_hold(p, on[p])
		check(j.warping() == (on == [true, true]) and j.status(0)[1] != "", "Zeitraffer %s" % [on])
	s.thrust_now = 5.0; j.frame(D); check(not j.ask_skip(1), "Vorspulen unter Schub"); s.thrust_now = 0.0
	# Aussteigen: beide warten, dann zurück, dann allein weiter. Derselbe Ruf kommt in diesem Flug nicht noch einmal
	j.leave(); check(j.waits(0) and j.calls(1) and not j.helping(0), "Aussteigen: %s" % j.state); check(j.accept(1) and j.helping(0), "Rückkehr"); j.leave(); j.alone(); h.time = 0.0; for i in 5: s.update(D)
	check(j.state == "" or j.pilot == 1, "Ruft nach dem Alleingang wieder: %s" % j.state); check(h.time == 0.0 and "allein" in j.note, "Hilft noch: " + j.note)
	b[0].update(D); check(j.pilot == 1 and j.calls(0), "Der wartende Ruf kommt nicht nach"); j.landed(1); check(j.state == "", "Nach dem Flug bleibt der Ruf")
	# Neuer Flug: ruft wieder, die Herausforderung beendet selbst, und alles ist losgelassen
	j.landed(0); s.update(D); check(j.calls(1) and j.accept(1), "Neuer Flug ruft nicht"); h.spin = 0.001; j.take(1.0, 0.0, false, false); s.update(D); check(j.state == "" and j.note == "Die Trommel steht." and j.ship == null and j.owner == null, "Ende durch die Rolle: %s" % j.note)
	j.reset(); s.update(D); j.accept(1); s.outcome = "crash"; j.leave(); check(j.state == "", "Nach einem Absturz wartet der Flug")
	j.reset(); s.outcome = ""; s.update(D); j.end("", true); s.update(D); check(j.calls(1), "again erlaubt keinen zweiten Ruf"); j.reset()
	h.near = false; var gone: WeakRef = weakref(s); a.clear(); h = null; s = null; check(gone.get_ref() == null, "Das Schiff bleibt im Speicher")
	Challenges.scripts.erase("trommel"); verdict("GEMEINSAM")
