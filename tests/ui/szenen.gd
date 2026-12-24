extends "res://tests/ui/helfer.gd"
## Ein erfundener Ort zeigt im Flug alles selbst: Boden, Ziel, Schiff, Kamera, Instrumente, Tasten, Meldung und Überschrift. Die andere Hälfte merkt nichts davon.
const Scenes = preload("res://scripts/scenes/index.gd")
const Ort = preload("res://tests/attrappen/ort.gd")
const Symbols = preload("res://scripts/symbols.gd")

func test() -> void:
	fresh(); await begin()
	for v in main.views: check(v.flight.scenes.size() == Scenes.scripts.size() and v.flight.scenes[0] != main.views[1 - v.player].flight.scenes[0], "Die Hälften teilen sich ihre Orte")
	var o := Ort.new(); o.flight = main.views[0].flight; main.views[0].flight.scenes.push_front(o)
	for v in main.views: v.prog.stack = ["kapsel", "schirm", "tank_s", "merkur"]; v.launch()
	await frames(5); var s = main.views[0].ship; var hud = main.views[0].flight.hud
	for k in ["begin", "step", "input", "rough", "height", "light", "draw_back", "draw_front", "hint", "strip", "bottom"]: check(o.calls.has(k), "Nie gefragt: " + k)
	await shot("szenen_boden"); check(not o.calls.has("draw_ship"), "Zeichnet das Schiff, ohne dass ihm das Bild gehört")
	s.events.append("sturm"); await frames(3); check(o.calls.has("event") and main.views[0].messages.list.any(func(m: Dictionary) -> bool: return "Sturm" in str(m)), "Eigenes Ereignis bleibt stumm")
	# In der Umlaufbahn: eigenes Ziel, eigene Bahnwerte, dann gehört ihm das Bild und die Tasten ruhen
	for v in main.views:
		var k = v.ship; k.grounded = false; k.ignited = true; k.max_alt = 90000.0; k.target = "wrack"; var t = k.target_state("wrack", k.now()); k.x = t[0] + 30.0; k.y = t[1]; k.vx = t[2] + 5.0; k.vy = t[3]
	await frames(5)
	for k in ["draw_target", "rows"]: check(o.calls.has(k), "Nie gefragt: " + k)
	check(main.views[0].flight.target_size("wrack") == 12.0 and main.views[1].flight.target_size("wrack") == 8.0 and main.views[1].flight.target_size("station") == 18.0, "Größe des Ziels")
	check(hud.phase == "sturm" and hud.help_of("sturm")[0][1] == "festhalten" and main.views[1].flight.hud.phase != "sturm", "Eigene Tastenhilfe: %s" % hud.phase)
	o.mine = true; await frames(3); var target: String = s.target; await press(0, "target"); await press(0, "map")
	check(o.calls.has("draw_ship") and o.calls.has("center") and s.target == target and not main.views[0].flight.show_map, "Das Bild gehört ihm nicht ganz")
	await shot("szenen_eigenes_bild"); o.mine = false; await press(0, "map"); check(main.views[0].flight.show_map, "Danach gehen die Tasten nicht wieder")
	s.outcome = "abort"; main.views[0].finish_flight(); await frames(3); check(o.calls.has("title"), "Eigene Überschrift fehlt")
	# Unbekannte Auftragsarten finden ihr Zeichen im Ort
	Scenes.scripts["ort"] = Ort; var c := Control.new(); root.add_child(c); var found := [false]
	c.draw.connect(func() -> void: found[0] = Scenes.sign(c, "sturm", Vector2.ZERO, 5.0, Color.WHITE, 1.0) and not Scenes.sign(c, "gibtsnicht", Vector2.ZERO, 5.0, Color.WHITE, 1.0); Symbols.draw(c, "sturm", Vector2.ZERO, 5.0); Symbols.draw(c, "gibtsnicht", Vector2.ZERO, 5.0))
	await frames(4); check(found[0], "Eigenes Zeichen fehlt"); c.queue_free(); Scenes.scripts.erase("ort")
