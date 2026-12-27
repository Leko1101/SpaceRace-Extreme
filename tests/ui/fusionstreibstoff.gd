extends "res://tests/ui/helfer.gd"
## Fusionstreibstoff in der Werkstatt: Der Schalter nennt den doppelten Bonus, der Start nimmt das bessere Stück zuerst, das Brett erklärt es.
## Beide Hälften mit ihren Tasten, die Worte in allen Sprachen. Mit SHOTS entstehen Bilder.
const Goods = preload("res://scripts/goods.gd")
const Lang = preload("res://scripts/lang.gd")
const W = preload("res://scripts/widgets.gd")
const Style = preload("res://scripts/style.gd")

func open() -> void:
	fresh(); var c = main.camp; c.decide(); c.team.station.finished = [["forschung", 1]]; c.week = 4; c.time = 21.0; c._next_stage(); c.decide("industrie", "ebene"); await begin()
	c.team.base.find("l0")["state"] = "gebaut"; c.team.goods = {"treibstoff": 2, "bauteile": 0, "schmuck": 0}; c.team.projects["mars"].fusion = 1

func test() -> void:
	var had: bool = Parts.moon; Parts.moon = true
	for p in 2:
		await open(); var c = main.camp; var v = main.views[p]; var h = v.hangar
		h.set_tab(0); h.on_launch = true; await frames(2); await press(p, "dup"); check(v.prog.moon_fuel and absf(v.prog.fuel_bonus() - 0.16) < 0.001, "Schalter: %.2f" % v.prog.fuel_bonus()); main.views[1 - p].hangar.set_tab(2); await frames(3); await shot("fusion_%d" % p)
		var far := func(l: Dictionary) -> float: return Parts.stage_stats(v.prog.stack, l).reduce(func(s: float, st: Dictionary) -> float: return s + st["dv"], 0.0)
		var plain: float = far.call(v.prog.levels); await press(p, "ok"); await frames(3); check(v.mode == "flug" and c.team.goods["treibstoff"] == 1 and c.team.projects["mars"].fusion == 0 and absf(v.ship.delta_v() / plain - 1.16 - c.team.crew.thrift(v.pilot)) < 0.05, "Start: %s, %.3f" % [c.team.goods, v.ship.delta_v() / plain])
		check(is_equal_approx(main.views[1 - p].prog.fuel_bonus(), 0.08), "Das zweite Stück ist kein normales")
	var before := Lang.now; var wide: float = main.views[0].size.x
	for lang: String in Lang.LANGS:
		Lang.choose(lang); await open(); for v in main.views: v.hangar.set_tab(2); v.hangar.board_cursor = v.hangar.board().size()
		await frames(4); await shot("fusion_brett_" + lang)
		check(W.text_width("Fusionstreibstoff +%d %%" % 24, Style.SMALL) < 248.0 - 60.0, "%s: Schalter zu schmal, %d" % [lang, W.text_width("Fusionstreibstoff +%d %%" % 24, Style.SMALL)])
	Lang.choose(before); Parts.moon = had
