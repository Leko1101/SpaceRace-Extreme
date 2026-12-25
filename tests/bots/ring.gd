extends "res://tests/bots/helfer.gd"
## Andocken am drehenden Ring des Luxushotels, nur mit den Eingaben, die auch Spieler haben: Schub, Drehen, Schieben, und die zweite Person bremst.
const Hotel = preload("res://scripts/projects/hotel.gd")
const Ring = preload("res://scripts/challenges/ring.gd")
const Joint = preload("res://scripts/joint.gd")
const RUND := [["wohnen", 2, 1], ["garten", 1, 1], ["wohnen", 0, 1], ["wohnen", 4, 1], ["bar", 5, 1]]
const SCHIEF := [["technik", 4, 1], ["wohnen", 4, 2]]
const TIEF := [["technik", 3, 2], ["wohnen", 3, 3], ["dock", 4, 3]]
const GAST := ["kapsel", "schirm", "tank_m", "luna"]
const HOTEL := {"id": "g1", "type": "dock", "name": "Gäste zum Hotel", "target": "hotel", "g": 4.0, "money": 900, "wissen": 0, "expires": 99, "need": [1980.0, 2, 0.4, ""], "text": "Gäste", "week": 1, "done": 0, "holder": -1}

## Was die Herausforderung von einer Bildschirmhälfte braucht.
class Haelfte:
	var camp
	var mission
	var joint
	var player := 0
	var simulation := false

## Ein Mensch am Steuer: schaut hin, drückt kurz, wartet ab. Er kennt nur Schub, Drehen und Schieben, jede Taste ganz oder gar nicht.
class Hand:
	var late := 0.3        # Pause zwischen Hinschauen und Drücken, in Sekunden
	var blur := 0.3        # so weit verschätzt er sich nah am Dock, in Metern
	var slip := 0.05       # und beim Tempo, in m/s
	var pace := 0.35       # Tempo auf den letzten Metern
	var haste := 1.0       # Eile auf dem Weg dorthin
	var follow := false    # die Lagehilfe dreht mit
	var lead := true       # rechnet er damit, dass das Dock weiterläuft?
	var rng := RandomNumberGenerator.new()
	var think := 0.0
	var left := {"rot": 0.0, "side": 0.0, "push": 0.0}
	var way := {"rot": 0.0, "side": 0.0, "push": 0.0}

	func steer(s, f, dt: float) -> void:
		f.follow = follow; think -= dt
		for k in left: left[k] = maxf(0.0, left[k] - dt)
		if think <= 0.0: _look(f)
		s.strafe = left["rot"] <= 0.0
		s.throttle_input = way["push"] if left["push"] > 0.0 else 0.0
		s.turn_input = (way["side"] if left["side"] > 0.0 else 0.0) if s.strafe else way["rot"]

	func _press(k: String, amount: float, secs: float, least: float) -> void:
		way[k] = signf(amount); left[k] = minf(secs, 1.5) if absf(amount) > least else 0.0

	func _look(f) -> void:
		var out: Vector2 = f.normal.rotated(f.turn); var port: Vector2 = f.port_now(); var half: float = f.length * 0.5; var far: float = f.reading()["far"]
		var here := Vector2(f.x, f.y) + Vector2(rng.randfn(), rng.randfn()) * blur * clampf(far / 10.0, 0.3, 3.0); var speed := Vector2(f.vx, f.vy) + Vector2(rng.randfn(), rng.randfn()) * slip
		var tip: Vector2 = here + Vector2.from_angle(f.ang) * half; var side := (tip - port).dot(out.orthogonal()); var tilt := angle_difference((-out).angle(), f.ang)
		think = late
		# Schief? Dann erst drehen, dem Ring ein Stück voraus
		var ahead := deg_to_rad(3.0) * signf(f.spin) if lead and not follow else 0.0
		if absf(tilt) > deg_to_rad(4.5): _press("rot", tilt - ahead, sqrt(absf(tilt - ahead) / f.TURN), 0.0); think += left["rot"]
		var lined: bool = absf(side) < 0.9 and absf(tilt) < deg_to_rad(9.0) and far < 14.0; var spin: float = f.spin if lead else 0.0; var goal := port + out * (half + 7.0)
		var round_it := angle_difference(here.angle(), goal.angle())
		if absf(round_it) > 0.5: goal = Vector2.from_angle(here.angle() + signf(round_it) * 0.5) * (f.port.length() + half + 10.0)
		var gap := goal - here; var want := gap.limit_length(1.0) * minf(clampf(gap.length() * 0.1, 0.0, 3.0) * haste, 4.0)
		if lined: want = -out * pace - out.orthogonal() * clampf(side * 0.35, -0.4, 0.4)
		want += Vector2(-spin * here.y, spin * here.x); var push: Vector2 = want - speed; var nose := Vector2.from_angle(f.ang)
		_press("push", push.dot(nose), absf(push.dot(nose)) / f.PUSH, 0.06); _press("side", push.dot(nose.orthogonal()), absf(push.dot(nose.orthogonal())) / f.SIDE, 0.06)

func hotel(c: Campaign, list: Array) -> Hotel:
	var h: Hotel = c.team.projects["hotel"]; h.start(c, "menschen", 0)
	for l in list: var uid := h.add(l[0], Vector2i(l[1], l[2])); check(uid != "", "Setzen: %s" % [l]); h.find(uid)["state"] = "gebaut"
	return h

## Ein Schiff kurz vor dem Hotel, aus der Richtung from. Gibt [Schiff, Herausforderung, Mission, Hälfte] zurück.
func near(c: Campaign, stack: Array, from: float, j = null, p := 0, sim := false) -> Array:
	var s = Ship.new(stack, {"computer": 3}); s.epoch = c.time + 1000.0; s.grounded = false; s.ignited = true; s.throttle = 0.0; s.max_alt = 90000.0; s.heat_proof = true; s.target = "hotel"
	var v := Haelfte.new(); v.camp = c; v.mission = Mission.new(c, p); v.joint = j; v.player = p; v.simulation = sim
	for h in s.challenges.values(): h.begin(s, v)
	var ref: WeakRef = weakref(s); var m = v.mission
	s.on_step = func(dt: float) -> void:
		if not sim: m.step(ref.get_ref(), dt)
		if j != null: j.step(ref.get_ref(), dt)
	var at: Array = Ship.target_state("hotel", s.now()); s.x = at[0] + cos(from) * 1000.0; s.y = at[1] + sin(from) * 1000.0; s.vx = at[2] - cos(from) * 5.0; s.vy = at[3] - sin(from) * 5.0
	s._step(D)
	return [s, s.challenges["ring"], m, v]

## Fliegt bis zum Andocken oder most Sekunden. brake = auf dieses Tempo bremst die zweite Person. Gibt [geschafft, Sekunden, Gas, Stoß, neue Anläufe] zurück.
func fly(a: Array, hand: Hand, j = null, brake := -1.0, most := 400.0) -> Array:
	var s = a[0]; var r = a[1]; var f = r.flight; var t := 0.0; var again := 0
	while r.flight != null and not f.berthed and s.outcome == "" and t < most:
		if j != null and j.calls(1) and brake >= 0.0: j.accept(1)
		if j != null and j.helps(1): j.take(0.0, -1.0 if r.rate > brake else 0.0, false, false)
		hand.steer(s, f, D); s.update(D); t += D; again += int("ring_again" in s.events); s.events.clear()
	return [f.docked, t, f.gas / f.GAS, f.hardest, again]

## Fliegt aus n Richtungen an und druckt, wie es ausging. Gibt [geschafft, sanft, gerammt, mittlere Zeit, wenigstes Gas, Gäste schweben] zurück.
func series(title: String, plan: Array, cargo: bool, setup: Callable, brake := -1.0, n := 8, most := 400.0) -> Array:
	var ok := 0; var soft := 0; var secs: Array = []; var gas: Array = []; var rough: Array = []; var crash := 0; var slow := 0
	for i in n:
		var c := Campaign.new(1); var h := hotel(c, plan); var stack := GAST
		if cargo: stack = ["kapsel", "schirm", ready_module(h), "tank_m", "luna"]
		var j = Joint.new() if brake >= 0.0 else null; var a := near(c, stack, i * TAU / n + 0.2, j); check(a[1].flight != null and a[1].flight.cargo == cargo, "%s: Kein Anflug" % title)
		if a[1].flight == null: continue
		var hand := Hand.new(); hand.rng.seed = i; setup.call(hand); var out := fly(a, hand, j, brake, most)
		ok += int(out[0]); crash += int(a[0].outcome == "crash"); soft += int(out[0] and out[3] <= Ring.Flight.SOFT); slow += int(a[0].flags.has("ring_slow")); secs.append(int(out[1])); gas.append(int(out[2] * 100.0)); rough.append(out[3])
	secs.sort(); gas.sort(); rough.sort()
	print("  %-30s %d von %d, sanft %d, gerammt %d, Zeit %d/%d/%d s, Gas übrig %d/%d %%, Stoß %.2f/%.2f" % [title, ok, n, soft, crash, secs[0], secs[n / 2], secs[-1], gas[0], gas[n / 2], rough[n / 2], rough[-1]])
	return [ok, soft, crash, secs[n / 2], gas[0], slow]

## Zeichnet einen Garten ein, zu dem ein Weg führt, und legt ihn in die Werkstatt.
func ready_module(h: Hotel) -> String:
	for y in [2, 1]: for x in Hotel.AROUND:
		var uid := h.add("garten", Vector2i(x, y))
		if uid == "": continue
		if h.approach(uid) >= 0: h.find(uid)["state"] = "bereit"; h.register(h.find(uid)); return uid
		h.modules.erase(h.find(uid))
	return ""

func clumsy(h: Hand) -> void: h.late = 0.6; h.blur = 0.7; h.slip = 0.1
func hasty(h: Hand) -> void: h.late = 0.8; h.blur = 1.2; h.slip = 0.2; h.pace = 0.8; h.haste = 2.5
func still(h: Hand) -> void: h.lead = false

## Allein: Wer mitfliegt, schafft es von überall sicher und meist sanft. Wer nur dorthin zielt, wo das Dock gerade ist, schafft es nicht.
func t_ring_allein() -> void:
	for k in [["Gäste, runder Ring", RUND, false], ["Gäste, taumelt", SCHIEF, false], ["Gäste, nur der Empfang", [], false], ["Modul, runder Ring", RUND, true], ["Modul, taumelt", SCHIEF, true]]:
		var r := series(k[0], k[1], k[2], func(_h): pass); check(r[0] == 8 and r[1] >= 6 and r[2] == 0 and r[4] > 0, "%s: %s" % [k[0], r])
	var r := series("mit Mitdrehen", RUND, false, func(h): h.follow = true); check(r[0] == 8 and r[1] == 8, "Mitdrehen: %s" % [r])
	r = series("ungenau und langsam", RUND, false, clumsy); check(r[0] >= 7, "Ungenau: %s" % [r])
	r = series("fliegt nicht mit", RUND, false, still, -1.0, 4, 150.0); check(r[0] == 0, "Ohne Mitfliegen geht es auch: %s" % [r])
	verdict("RING ALLEIN")

## Zu zweit: etwas bremsen hilft und kostet nichts, anhalten macht es leicht und kostet Sterne.
func t_ring_zuzweit() -> void:
	var alone := series("ganz außen, allein", TIEF, false, clumsy); var some := series("ganz außen, etwas gebremst", TIEF, false, clumsy, Ring.FREE + 0.05); check(some[0] == 8 and some[5] == 0 and some[3] <= alone[3], "Etwas bremsen: %s, allein %s" % [some, alone])
	some = series("hastig, etwas gebremst", RUND, false, hasty, Ring.FREE + 0.05); check(some[5] == 0, "Etwas bremsen kostet Sterne: %s" % [some])
	var stop := series("fliegt nicht mit, Ring steht", RUND, false, still, 0.0); check(stop[0] == 8 and stop[5] == 8, "Angehalten: %s" % [stop])
	stop = series("Modul, Ring steht", SCHIEF, true, still, 0.0); check(stop[0] == 8 and stop[5] == 8, "Angehalten mit Modul: %s" % [stop])
	verdict("RING ZUZWEIT")
