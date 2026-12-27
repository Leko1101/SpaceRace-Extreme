extends "res://tests/bots/helfer.gd"
## Andocken am drehenden Ring des Luxushotels, nur mit den Eingaben, die auch Spieler haben: Schub, Drehen, Schieben, und die zweite Person bremst.
const Hotel = preload("res://scripts/projects/hotel.gd")
const Ring = preload("res://scripts/challenges/ring.gd")
const Joint = preload("res://scripts/joint.gd")
const RUND := [["wohnen", 2, 1], ["garten", 1, 1], ["wohnen", 0, 1], ["wohnen", 4, 1], ["bar", 5, 1]]
const SCHIEF := [["technik", 4, 1], ["wohnen", 4, 2]]
const TIEF := [["technik", 3, 2], ["wohnen", 3, 3], ["dock", 4, 3]]
const Controls = preload("res://scripts/controls.gd")
const Style = preload("res://scripts/style.gd")
const W = preload("res://scripts/widgets.gd")
const Result = preload("res://scripts/result.gd")
const GAST := ["kapsel", "schirm", "tank_m", "luna"]
const GAESTE := {"type": "dock", "name": "Gäste zum Hotel", "g": 4.0, "money": 900, "wissen": 0, "need": [1980.0, 2, 0.4, ""], "text": "Bringt Gäste ins Hotel"}

## Was die Herausforderung von einer Bildschirmhälfte braucht.
class Haelfte:
	var camp
	var mission
	var joint
	var player := 0
	var pilot := ""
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
	for i in 2: s._step(D)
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

func order(c: Campaign, target := "hotel", id := "g1") -> void: c.add_extra(GAESTE.merged({"target": target, "id": id}))

## Weit weg, damit ein neuer Anflug beginnen darf, und wieder her.
func leave_and_return(s, moon: bool) -> void:
	s.x *= 1.5; s.y *= 1.5
	if moon: s.body = Ship.MOND; s.x = 60000.0; s.y = 0.0; s.vx = 0.0; s.vy = 160.0
	s._step(D); s.body = Ship.ERDE; s.flags["soi"] = s.flags.get("soi", moon)
	var at: Array = Ship.target_state("hotel", s.now()); s.x = at[0]; s.y = at[1] + 1500.0; s.vx = at[2]; s.vy = at[3] - 5.0
	for i in 2: s._step(D)

## Gäste absetzen, ablegen, um den Mond, wieder anlegen. Dann die Abrechnung.
func t_ring_gaeste() -> void:
	# Ohne Hotel ändert die Herausforderung nichts am Schiff
	var c := Campaign.new(1); var a := near(c, GAST, 0.0); check(a[0].targets == ["mond", "station", "wrack"] and a[1].flight == null and a[1].result(a[0], a[3]) == [] and not a[1].wants(a[0], "hotel"), "Ohne Hotel: %s" % [a[0].targets])
	c = Campaign.new(1); var h := hotel(c, RUND); order(c); order(c, "kreuzfahrt", "g2"); var j := Joint.new(); a = near(c, GAST, 1.0, j); var s = a[0]; var r = a[1]
	check(s.targets.has("hotel") and r.limit(s) == 4.0 and j.calls(1), "Anflug mit Gästen: %s" % [s.targets]); s.max_g = 5.0
	var stars: float = h.measure(h.built())["sterne"]; var money: int = c.team.money; var calm := Hand.new(); calm.follow = true; calm.pace = 0.25; var out := fly(a, calm, j, 1.3); check(out[0] and s.busy == r and r.flight.berthed, "Nicht angelegt: %s" % [out])
	check("g1" in a[2].done and not "g2" in a[2].done and c.team.money > money and not s.flags.has("dock_kreuzfahrt") and j.state == "", "Auftrag: %s, Hilfe %s" % [a[2].done, j.state])
	check(h.comfort == -1.0 and h.troubles == [], "Das Hotel weiß es vor der Abrechnung"); s.max_g = 9.0      # der Heimflug zählt für die Gäste nicht
	# Angelegt dreht das Schiff mit. Rückwärts legt ab, aber erst, wenn alle ausgestiegen sind
	s.throttle_input = -1.0; s.strafe = false; s.turn_input = 0.0; var lie: float = r.turn(s); for i in 60: s.update(D)
	check(r.flight != null and absf(angle_difference(lie, r.turn(s))) > 0.01 and r.flight.reading()["speed"] < 0.001 and r.flight.reading()["far"] < 0.01, "Angelegt und nicht fest")
	for i in 90: s.update(D)
	check(r.flight == null and s.busy == null and "ring_off" in s.events and s.outcome == "", "Ablegen geht nicht"); s.throttle_input = 0.0; s.throttle = 0.0
	for i in 60 * 30: s._step(D)
	check(s.target_relative("hotel")[4] > 50.0 and r.flight == null and s.dock_plan().is_empty(), "Treibt nicht weg oder dockt gleich wieder: %s" % [s.target_relative("hotel")])
	leave_and_return(s, false); check(r.flight == null, "Zweiter Anflug ohne Kreuzfahrt"); leave_and_return(s, true); check(r.flight != null and r.toured and j.calls(1), "Nach dem Mond kein zweiter Anflug")
	out = fly(a, calm); check(out[0] and s.flags.has("dock_kreuzfahrt") and "g2" in a[2].done, "Kreuzfahrt: %s %s" % [out, a[2].done])
	var rows: Array = r.result(s, a[3]); check(is_equal_approx(h.comfort, 0.3) and rows[0] == ["Komfort eurer Gäste", "30 %"], "Komfort: %s %s" % [h.comfort, rows]); check(h.troubles == [] and h.measure(h.built())["sterne"] <= stars, "Ärger ohne Grund: %s" % [h.troubles])
	# Erst um den Mond und dann zum ersten Mal ins Hotel ist keine Kreuzfahrt
	c = Campaign.new(1); hotel(c, []); a = near(c, GAST, 1.0); a[0].flags["soi"] = true; fly(a, Hand.new()); check(a[0].flags.has("dock_hotel") and not a[0].flags.has("dock_kreuzfahrt"), "Kreuzfahrt ohne Hotel davor")
	# Kurgäste vertragen nur 3 g: Es zählt die Grenze aus dem Auftrag. Fliegen beide mit, gilt der unzufriedenste Gast
	for k in [[[3.0], 0.8], [[4.0], 1.0], [[4.0, 3.0], 0.8]]:
		c = Campaign.new(1); h = hotel(c, []); for i in k[0].size(): c.add_extra(GAESTE.merged({"target": "hotel", "id": "k%d" % i, "g": k[0][i]}, true))
		a = near(c, GAST, 1.0); a[0].max_g = 4.0; check(a[1].limit(a[0]) == k[0].min(), "Grenze %s: %s" % [k[0], a[1].limit(a[0])]); fly(a, calm); a[0].max_g = 9.0; rows = a[1].result(a[0], a[3])
		check(is_equal_approx(h.comfort, k[1]) and rows == [["Komfort eurer Gäste", "%d %%" % roundi(k[1] * 100.0)]], "Komfort bei %s g: %s %s" % [k[0], h.comfort, rows])
	# Eine Sonde hat keine Gäste, und ohne freies Dock legt niemand an
	a = near(c, ["sonde", "tank_m", "luna"], 1.0); check(a[1].flight == null and a[0].events == [], "Die Sonde will anlegen")
	c = Campaign.new(1); hotel(c, [["technik", 3, 2]]); a = near(c, GAST, 1.0); for i in 30: a[0]._step(D)
	check(a[1].flight == null and a[0].events == ["ring_full"], "Kein Dock frei: %s" % [a[0].events])
	var gone: WeakRef = weakref(a[0]); a.clear(); s = null; r = null; check(gone.get_ref() == null, "Das Schiff bleibt im Speicher")
	verdict("RING GAESTE")

## Was ein grobes Andocken und ein angehaltener Ring kosten, auch nach dem Speichern. Dazu ein Modul, das unterwegs den Weg verliert, und ein Unfall.
func t_ring_folgen() -> void:
	var c := Campaign.new(1); var h := hotel(c, RUND); var uid := ready_module(h); var j := Joint.new(); var a := near(c, ["kapsel", "schirm", uid, "tank_m", "luna"], 2.0, j); var s = a[0]; var r = a[1]; var hand := Hand.new(); hand.pace = 0.9
	fly(a, hand, j, 0.0); check(s.flags.get("ring_module", "") == uid and r.flight == null and not s.has_payload("modul"), "Modul nicht angedockt: %s" % [s.flags]); check(s.flags.has("ring_slow") and s.flags.has("ring_hard"), "Merker: %s" % [s.flags])
	c.dock_module(0, uid, s.now(), s.flags["ring_turn"]); check(h.find(uid)["state"] == "gebaut" and h.manual == 1 and absf(angle_difference(h.angle_at(s.now()), r.lie)) < 0.001, "Der Ring springt beim Andocken")
	check(h.troubles == [] and h.spin() == Hotel.RING_SPIN, "Die Welt ändert sich schon im Flug"); var rows: Array = r.result(s, a[3]); print("  ", rows)
	check(h.troubles == ["grob", "gebremst"] and h.spin() == Hotel.SLOW_SPIN and rows.size() == 3, "Folgen: %s %s" % [h.troubles, rows]); check(r.result(s, a[3]).size() == 1, "Ärger zählt zweimal")
	for i in 60 * 30: s._step(D)
	check(s.outcome == "" and s.target_relative("hotel")[4] > 40.0 and r.flight == null, "Treibt in den Ring: %s" % [s.target_relative("hotel")])
	var e := Campaign.new(1); e.from_dict(JSON.parse_string(JSON.stringify(c.to_dict()))); check(e.team.projects["hotel"].troubles == ["grob", "gebremst"] and e.team.projects["hotel"].spin() == Hotel.SLOW_SPIN, "Nach dem Laden vergessen")
	# In dieser Woche dreht er für alle langsam, schneller geht nicht und mehr Ärger auch nicht
	j = Joint.new(); a = near(e, GAST, 0.5, j); j.accept(1); j.take(0.0, 1.0, false, false); for i in 120: a[0]._step(D)
	check(a[1].rate == Hotel.SLOW_SPIN, "Schneller als erlaubt: %s" % a[1].rate); j.take(0.0, -1.0, false, false); for i in 400: a[0]._step(D)
	check(a[1].rate == 0.0 and not a[0].flags.has("ring_slow"), "Zweimal Ärger: %s" % a[1].rate); j.leave(); j.alone(); for i in 600: a[0]._step(D)
	check(absf(a[1].rate - Hotel.SLOW_SPIN) < 0.001 and j.state == "", "Allein läuft der Ring nicht wieder an: %s" % a[1].rate)
	# Jemand verbaut den Weg
	c = Campaign.new(1); h = hotel(c, RUND); uid = ready_module(h); a = near(c, ["kapsel", uid, "tank_m", "luna"], 2.0); var at: Dictionary = h.find(uid)
	h.modules.append({"uid": "x", "type": "garten", "x": at["x"], "y": 3, "name": "", "color": 0, "state": "gebaut", "by": 0, "side": -1, "again": false}); a[0].events.clear(); for i in 60: a[0]._step(D)
	check(a[1].flight == null and a[0].busy == null and a[0].events == ["ring_no_way"] and a[0].has_payload("modul"), "Zugebaut: %s" % [a[0].events])
	# Rammen, prallen, abtreiben. Durch Nabe, Gänge und Module kommt niemand
	c = Campaign.new(1); hotel(c, RUND)
	for k in [[9.0, "crash"], [1.5, ""]]:
		for i in 12:
			a = near(c, GAST, i * TAU / 12.0); var f = a[1].flight; var way: Vector2 = Vector2(-f.x, -f.y).normalized() * k[0]; f.vx = way.x; f.vy = way.y; var inner := INF
			for n in 60 * 100: if a[0].outcome == "" and a[1].flight != null and not f.berthed: a[0]._step(D); inner = minf(inner, f.tip().length())
			check(a[0].outcome == k[1] or f.berthed, "Mit %s m/s aus %d: %s" % [k[0], i, a[0].outcome]); check(inner > 9.5, "Durch die Wand bis %.1f m" % inner)
	check(near(c, GAST, 0.0)[1].loss(a[0]) == [], "Verlust ohne Unfall")
	verdict("RING FOLGEN")

## Vom Boden bis ans Dock und wieder weg, mit der Bahn des Hotels als Ziel. Zu zweit, und die Gäste vertragen den Start.
func t_ring_flug() -> void:
	var c := Campaign.new(1); hotel(c, RUND); order(c); var a := near(c, ["kapsel", "schirm", "tank_m", "luna", "trenner", "tank_l", "merkur"], 0.0); var v: Haelfte = a[3]; var s = Ship.new(["kapsel", "schirm", "tank_m", "luna", "trenner", "tank_l", "merkur"], {"computer": 3}); s.epoch = 5000.0
	for h in s.challenges.values(): h.begin(s, v)
	var m = v.mission; s.on_step = func(dt: float) -> void: m.step(s, dt)
	s.target = "hotel"; orbit(s, 27000.0, 13000.0); print("  ", skip(s, "Startfenster"), ", stärkste Belastung %.1f g" % s.max_g)
	while s.delta_v() > 0 and s.orbit()[0] <= Ship.TARGETS["hotel"]["r"] - 92000.0:
		if s.orbit()[0] > Ship.TARGETS["hotel"]["r"] - 100500.0 and pred(s) < 1500.0: break
		burn(s, atan2(s.vy, s.vx))
	off(s); skip(s, "Ann"); s.sas = 4; var r = s.challenges["ring"]; var g := 0
	while r.flight == null and g < 60 * 400 and s.outcome == "":
		g += 1; var rel = s.target_relative("hotel"); var closing: float = (rel[0] * rel[2] + rel[1] * rel[3]) / rel[4]
		if rel[4] > 2500.0 and closing < 10.0: s.sas = 5; s.throttle = 0.3
		elif rel[4] < 6000.0 or closing <= 0: s.sas = 4; s.throttle = 1.0 if rel[5] > 12.0 and rel[4] < 200.0 + rel[5] * rel[5] / 4.0 + 1800.0 else 0.0
		else: s.throttle = 0.0
		s._step(D)
	check(r.flight != null, "Kommt nicht am Hotel an: %s" % [s.target_relative("hotel")]); var out := fly([s, r, m, v], Hand.new()); check(out[0] and "g1" in m.done, "Gäste nicht abgeliefert: %s %s" % [out, m.done])
	print("  angelegt nach %d s Flug, die letzten Meter %d s, noch %d m/s Δv" % [s.t, out[1], s.delta_v()]); s.on_step = Callable(); verdict("RING FLUG")

## Alles bleibt bei 640 px je Person lesbar, und die zweite Rolle hat Tasten auf Tastatur, Controller und Ersatztasten.
func t_ring_texte() -> void:
	check(W.para_lines(Ring.ROLE["text"], 640.0 - 148.0) <= 2, "Der Text der Rolle braucht mehr als zwei Zeilen"); check(W.text_width(Ring.ROLE["name"], Style.MEDIUM) <= 640.0 - 148.0, "Name der Rolle zu lang")
	# Der Ruf in der Werkstatt teilt sich die Zeile mit Taste und "mitmachen"
	check(W.text_width("Spieler 2 wartet auf dich: %s" % Ring.ROLE["name"], Style.SMALL) <= 640.0 - 240.0, "Ruf zu lang")
	for k in Ring.ROLE["keys"]:
		for source in ["keys0", "keys1", "pad"]: check(Controls.names(source, Controls.SHORT[k[0]]).size() >= 1, "Keine Taste für %s auf %s" % [k[0], source])
	for g in Ring.GOALS.values(): check(W.text_width("Startfenster %s" % g["name"], Style.SMALL) <= 300.0, "Name des Ziels zu lang")
	# Unfall: groß im Flug, darunter die Erklärung, in der Abrechnung als Überschrift
	var c := Campaign.new(1); var h := hotel(c, RUND); var a := near(c, GAST, 1.0); var s = a[0]; var r = a[1]; s.impact_speed = 12.3; var why: Array = r.loss(s)
	check(why.size() == 3 and "12,3" in why[1], "Unfall: %s" % [why]); check(W.text_width(why[0], Style.LARGE) <= 560.0 and W.text_width(why[1], Style.SMALL) <= 560.0 and W.text_width(why[0] + why[2], Style.LARGE) <= 600.0, "Unfall zu lang: %s" % [why])
	# Die volle Abrechnung, der längste Name steht rechts
	var uid := ready_module(h); s.flags.merge({"ring_module": uid, "ring_hard": 0.9, "ring_slow": true}); r.moods = {"g1": 0.35}; var rows: Array = r.result(s, a[3]); check(rows.size() == 4, "Abrechnung: %s" % [rows])
	var room := 640.0 - Result.LEFT - 14.0 - Result.EDGE - 10.0      # die Spalte mit den Beträgen in scripts/result.gd
	for l in rows: check(W.text_width(l[0], 17) + W.text_width(l[1], 17) <= room, "Zeile zu lang, %d von %d: %s" % [W.text_width(l[0], 17) + W.text_width(l[1], 17), room, l])
	verdict("RING TEXTE")
