extends "res://tests/bots/asteroid.gd"
## Zu zweit greifen: Eine Person fliegt, die andere wirft den Anker und holt das Seil ein. Beide nur mit ihren eigenen Tasten.
const Joint = preload("res://scripts/joint.gd")

## Die zweite Person am Anker: zielt auf den Rand vor der Nase, wirft, sobald es reicht, und hält dann die Taste zum Einholen.
class Mate:
	var late := 0.3
	var skew := 3.0         # so weit zielt sie daneben, in Grad
	var range_m := 22.0     # so nah lässt sie das Schiff herankommen, bevor sie wirft
	var rng := RandomNumberGenerator.new()
	var think := 0.0
	var way := 0.0
	var pull := 0.0

	func act(joint, f, dt: float) -> void:
		think -= dt; var throw := false
		if think <= 0.0:
			think = late; var goal := angle_difference(f.ang, (-Vector2(f.x, f.y)).angle()); var off := rad_to_deg(angle_difference(f.aim, goal)) + rng.randfn() * skew
			way = 0.0 if absf(off) < 4.0 or f.anchored else -signf(off); throw = not f.anchored and absf(off) < 8.0 and f.reload <= 0.0 and f.reading()["gap"] < range_m; pull = 1.0 if f.anchored else 0.0
		joint.take(way, pull, false, throw)

func pair(c: Campaign, size: String, from: float) -> Array:
	var id := Asteroid.GOAL + size; var a := near(c, size, from); a[1].take_over(a[0], null); var j := Joint.new(); a[2].joint = j; a[1].joint = j; a[1].resting = ""
	a[0].on_step = func(dt: float) -> void: j.step(a[0], dt)
	beside(a[0], id, from); check(a[1].flight != null, "Kein Anflug"); a[0]._step(D); check(j.state == "ruf" and j.calls(1) and not j.calls(0), "Kein Ruf: „%s“" % j.state); return [a[0], a[1], a[2], j]

## Wie fly(), nur hilft jemand mit: [geschafft, Sekunden, Gas übrig, Aufsetzer, die nicht hielten]
func both(a: Array, hand: Hand, mate: Mate, most := 300.0) -> Array:
	var s = a[0]; var j = a[3]; var f = a[1].flight; var t := 0.0; var bumps := 0; check(j.accept(1), "Annehmen geht nicht")
	while not f.docked and s.outcome == "" and t < most:
		mate.act(j, f, D); hand.steer(s, f, D); s.update(D); t += D; bumps += s.events.count("asteroid_bump"); s.events.erase("asteroid_bump")
	s.throttle_input = 0.0; s.turn_input = 0.0; s.strafe = false; return [f.docked, t, f.gas / f.GAS, bumps]

func pairs(title: String, size: String, setup: Callable, mates := Callable(), most := 300.0) -> Array:
	var ok := 0; var crash := 0; var secs: Array = []; var gas := 1.0; var bumps := 0
	for i in 8:
		var c := Campaign.new(i + 1); yard(c); var a := pair(c, size, i * TAU / 8.0 + 0.2); var hand := Hand.new(); hand.rng.seed = i; setup.call(hand); var mate := Mate.new(); mate.rng.seed = i + 50; if mates.is_valid(): mates.call(mate)
		var out := both(a, hand, mate, most); ok += int(out[0]); crash += int(a[0].outcome == "crash"); secs.append(int(out[1])); gas = minf(gas, out[2]); bumps += out[3]; a[0].on_step = Callable()
	secs.sort(); print("  %-28s %-7s %d von 8, gerammt %d, Zeit %d/%d/%d s, Gas übrig %d %%, abgeprallt %d" % [title, size, ok, crash, secs[0], secs[4], secs[-1], int(gas * 100.0), bumps]); return [ok, crash, secs[4], gas, bumps]

## Zu zweit halten alle, auch wer ungenau oder hastig fliegt. Allein geht es weiter wie bisher, das prüft asteroid_greifen.
func t_asteroid_zu_zweit() -> void:
	for size in SIZES:
		for k in [["geübt", func(_h): pass], ["ungenau und langsam", clumsy], ["hastig", hasty], ["zieht nicht mit", still]]:
			var r := pairs(k[0], size, k[1], Callable(), 200.0); check(r[0] == 8 and r[1] == 0, "%s, %s: %s" % [k[0], size, r])
	for size in ["gross", "selten"]:
		var alone := series("ungenau, allein", size, clumsy); var two := pairs("ungenau, zu zweit", size, clumsy); check(two[0] > alone[0] and two[2] < alone[2], "Der Anker hilft nicht, %s: %s statt %s" % [size, two, alone])
	# Eine zweite Person, die nur danebensteht, schadet nicht
	var lazy := pairs("Anker nie geworfen", "gross", func(_h): pass, func(m): m.range_m = -99.0); check(lazy[0] == 8, "Ohne Wurf: %s" % [lazy]); verdict("ASTEROID ZU ZWEIT")

## Zielen, verfehlen, treffen, einholen, lösen, aussteigen, zu Ende.
func t_asteroid_anker() -> void:
	var c := Campaign.new(2); yard(c); var a := pair(c, "gross", 0.0); var s = a[0]; var r = a[1]; var j = a[3]; var f = r.flight; j.accept(1)
	var act := func(turn: float, thrust: float, throw: bool, secs: float) -> void: for i in maxi(1, int(secs * 60.0)): j.take(turn, thrust, false, throw and i == 0); s.update(D)
	# Der Anker dreht sich nach rechts und links, aber nicht beliebig weit, und trifft von weit weg nichts
	act.call(1.0, 0.0, false, 0.5); check(absf(rad_to_deg(f.aim) + 20.0) < 1.5, "Rechts: %.1f°" % rad_to_deg(f.aim)); act.call(-1.0, 0.0, false, 9.0); check(absf(rad_to_deg(f.aim) - f.AIM) < 0.1, "Links bis %.1f°" % rad_to_deg(f.aim))
	s.events.clear(); f.aim = 0.0; act.call(0.0, 0.0, true, 0.1); check(f.target() == INF and not f.anchored and "asteroid_miss" in s.events and f.reload > 1.0, "Trifft auf %.0f m: %s" % [f.reading()["gap"], s.events]); s.events.clear(); act.call(0.0, 0.0, true, 0.1); check(s.events.is_empty(), "Wirft schon wieder: %s" % [s.events])
	# Näher heran. Das Seil zieht zum Rand, langsamer als erlaubt, und nimmt das Schiff mit
	f.x = f.rock.radius + 20.0 + f.length * 0.5; f.y = 0.0; f.vx = 0.0; f.vy = 0.0; f.om = 0.0; f.ang = PI; f.aim = 0.0; f.reload = 0.0; act.call(0.0, 0.0, true, 0.1); check(f.anchored and "asteroid_anchor" in s.events and f.slip() > f.SLIDE and f.tip().distance_to(f.hook()) < 22.0, "Sitzt nicht: %s" % [s.events])
	var where: float = f.mark; var far: float = f.tip().distance_to(f.hook()); act.call(0.0, 0.0, false, 5.0); check(is_equal_approx(f.mark, where) and f.reading()["gap"] > 5.0, "Zieht von selbst"); act.call(0.0, 1.0, false, 20.0)
	check(f.tip().distance_to(f.hook()) < far - 4.0 and f._speed_at(f.tip()).length() < f.TOUCH, "Einholen: %.1f statt %.1f m, %.2f m/s" % [f.tip().distance_to(f.hook()), far, f._speed_at(f.tip()).length()]); check(signf(f.x * f.vy - f.y * f.vx) == signf(f.spin), "Das Seil führt nicht mit")
	# Lösen geht immer. Danach gilt wieder die strenge Grenze
	s.events.clear(); act.call(0.0, 0.0, true, 0.1); check(not f.anchored and "asteroid_free" in s.events and f.slip() == f.SLIDE, "Lösen geht nicht: %s" % [s.events])
	# Wer aussteigt, lässt das Seil los, sobald der andere allein weiterfliegt. Der Anflug geht weiter
	f.x = f.rock.radius + 15.0 + f.length * 0.5; f.y = 0.0; f.vx = 0.0; f.vy = 0.0; f.ang = PI; f.aim = 0.0; act.call(0.0, 0.0, true, 0.1); check(f.anchored, "Kein zweiter Wurf"); j.leave(); check(j.waits(0), "Der Flug steht nicht"); j.alone(); s.update(D); check(not f.anchored and r.flight == f and j.state == "", "Allein mit Seil weiter")
	# Greift das Schiff, ist die Aufgabe zu Ende. Beim nächsten Asteroiden ruft es wieder
	a = pair(c, "klein", 1.0); check(both(a, Hand.new(), Mate.new())[0] and a[3].state == "" and not a[1].flight.anchored and "Klammern" in a[3].note, "Nach dem Greifen: „%s“ %s" % [a[3].state, a[3].note])
	a[0].throttle_input = 0.0; a[0]._step(D); a[0].throttle_input = -1.0; a[0]._step(D); check(a[1].flight == null and a[3].state == "", "Loslassen ruft noch"); a[0].throttle_input = 0.0; beside(a[0], "asteroid_gross", 1.0); a[0]._step(D); check(a[3].calls(1), "Beim nächsten ruft niemand")
	# Zerschellt oder abgebrochen: Niemand bleibt am Seil hängen
	a[3].accept(1); var g = a[1].flight; var way: Vector2 = Vector2(-g.x, -g.y).normalized() * 9.0; g.vx = way.x; g.vy = way.y; for i in 60 * 20: if a[0].outcome == "": a[0].update(D)
	check(a[0].outcome == "crash" and a[3].state == "", "Nach dem Aufprall: %s, „%s“" % [a[0].outcome, a[3].state])
	a[0].on_step = Callable(); s.on_step = Callable(); act = Callable(); var gone: WeakRef = weakref(a[0]); a.clear(); check(gone.get_ref() == null, "Das Schiff bleibt im Speicher"); verdict("ASTEROID ANKER")
