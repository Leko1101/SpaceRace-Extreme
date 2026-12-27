extends "res://tests/ui/shipyard_flug.gd"
## Zu zweit greifen mit echten Tasten: Eine Hälfte fliegt, die andere nimmt den Ruf an, wirft den Anker und holt das Seil ein. Danach andersherum.
## Dazu passen die Worte der zweiten Rolle in jeder Sprache auf 640 px. Mit SHOTS entstehen Bilder von jedem Abschnitt.
## lauf: takt bild
const Zwei = preload("res://tests/bots/asteroid_zu_zweit.gd")

## Was die helfende Person drücken will. Statt des Manövers bekommt es die Tasten.
class Keys:
	var turn := 0.0
	var thrust := 0.0
	var throw := false

	func take(a: float, b: float, _hold: bool, c: bool) -> void:
		turn = a; thrust = b; throw = c

func test() -> void:
	RenderingServer.render_loop_enabled = false
	for p in 2: await together(p, ["gross", "selten"][p])
	words()

func together(p: int, size: String) -> void:
	fresh(3); main.joint.reset(); await begin(); y = main.camp.team.projects["shipyard"]; y.start(main.camp, "industrie", 0); y.rare_week = main.camp.week
	var q := 1 - p; var a = main.views[p]; var b = main.views[q]; var id: String = Asteroid.GOAL + size
	a.prog.stack = STACK.duplicate(); a.launch(); a.ship.levels["computer"] = 3; await frames(5); beside(p, id, Vector2(1000, 0).rotated(2.0), Vector2(-5, 0).rotated(2.0)); await frames(10)
	check(rule(p).flight != null and main.joint.calls(q) and b.card.visible and main.camp.starts_left(q) == 3, "Kein Ruf in der Werkstatt"); await shot("anker_%d_ruf" % p); await press(q, "payload"); check(b.mode == "hilfe" and main.joint.helping(p), "Annehmen: %s" % b.mode)
	await frames(5); await shot("anker_%d_fern" % p); var f = rule(p).flight; var hand := Bot.Hand.new(); hand.rng.seed = 3; hand.follow = false; var mate := Zwei.Mate.new(); mate.rng.seed = 4; var keys := Keys.new(); var pics := {}; Engine.time_scale = FAST
	for i in int(200.0 / D / FAST):
		if f.docked or a.ship.outcome != "": break
		var w := Wish.new(); hand.steer(w, f, D * FAST); both(p, "thr_down", "thr_up", w.throttle_input); both(p, "left", "right", w.turn_input); set_key(p, "hold", float(w.strafe))
		mate.act(keys, f, D * FAST); both(q, "left", "right", keys.turn); both(q, "thr_down", "thr_up", keys.thrust)
		if keys.throw: await picture(pics, "anker_%d_wurf" % p); await press(q, "payload"); check(f.anchored or f.reload > 0.0, "Die Taste wirft nicht")
		await process_frame
		if f.anchored and f.reading()["gap"] < 11.0: await picture(pics, "anker_%d_seil" % p)
	Engine.time_scale = 1.0; for v in 2: let_go(v)
	await frames(10); check(f.docked and a.ship.outcome == "" and pics.has("anker_%d_seil" % p), "Person %d und %d greifen nicht: %s %s" % [p + 1, q + 1, a.ship.outcome, pics]); check(b.mode == "hangar" and main.joint.state == "" and main.camp.starts_left(q) == 3 and "Klammern" in str(b.messages.list), "Nach dem Greifen: %s, %s" % [b.mode, b.messages.list]); await shot("anker_%d_fertig" % p)

func picture(pics: Dictionary, name: String) -> void:
	if pics.has(name): return
	pics[name] = true; Engine.time_scale = 1.0; await shot(name); Engine.time_scale = FAST

func words() -> void:
	var before := Lang.now; var wide: float = main.views[0].size.x - 56.0
	for lang: String in Lang.LANGS:
		Lang.choose(lang)
		for t in ["Der Anker sitzt. Hol das Seil ein", "Daneben. Das Seil kommt zurück", "Jetzt werfen!", "Noch zu weit weg", "Ziel auf den Asteroiden"]: check(W.text_width(t, Style.MEDIUM) <= wide and (lang == "de" or Lang.t(t) != t), "%s: %s" % [lang, t])
		for t in ["Seil %.1f m, bis zum Rand %.1f m" % [29.9, 99.9], "Seil reicht %d m, bis zum Rand %.1f m" % [30, 199.9]]: check(W.text_width(t, Style.SMALL) <= wide, "%s: %s" % [lang, t])
		check(W.text_width(Asteroid.ROLE["text"], Style.SMALL) <= 1.9 * (main.views[0].size.x - 148.0), "%s: Aufgabe zu lang" % lang)
		check(W.text_width("Das Seil zieht dich mit der Drehung mit. Setz sanft auf", Style.MEDIUM) <= wide, "%s: Hinweis zu lang" % lang)
	Lang.choose(before)
