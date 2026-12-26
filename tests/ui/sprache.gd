extends "res://tests/ui/helfer.gd"
## Sprachwahl: Beide wählen sie auf dem Titelbild und in der Pause, sie bleibt gespeichert und wirkt sofort. Danach die Einträge in scripts/lang/ selbst.
const Lang = preload("res://scripts/lang.gd")
const W = preload("res://scripts/widgets.gd")

func test() -> void:
	OS.unset_environment("SPRACHE_FEHLT")        # was hier fehlt, ist Absicht
	var before := Lang.now
	Lang.choose("de"); main.menu.open("titel")
	for p in 2:
		await choose(p, 1); check(Lang.now == "en" and stored() == "en", "Person %d stellt nicht auf Englisch um: %s, %s" % [p + 1, Lang.now, stored()])
		check(Lang.t("Woche 3 von 12") == "Week 3 of 12", "Menü bleibt deutsch"); await shot("sprache_en_%d" % p)
		await press(p, "menu"); check(main.menu.page == "titel", "Zurück führt nicht auf das Titelbild"); await shot("titel_en_%d" % p)
		await choose(p, 2); check(Lang.now == "es" and stored() == "es", "Person %d stellt nicht auf Spanisch um" % (p + 1)); await press(p, "menu"); await shot("titel_es_%d" % p)
		await choose(p, 0); check(Lang.now == "de" and stored() == "de", "Person %d stellt nicht auf Deutsch zurück" % (p + 1)); await press(p, "menu")
	main.set_volume(40); main.set_language("es"); main.set_volume(70)
	var cfg := ConfigFile.new(); cfg.load(main.SETTINGS_PATH)
	check(cfg.get_value("text", "sprache") == "es" and cfg.get_value("ton", "lautstaerke") == 70, "Lautstärke und Sprache überschreiben sich")
	fresh(); await begin(); await press(1, "menu"); await choose(1, 1); check(Lang.now == "en", "In der Pause geht es nicht"); await press(1, "menu"); check(main.menu.page == "pause", "Zurück führt nicht in die Pause")
	await frames(15); await press(1, "menu"); check(main.state == "spiel", "Das Spiel geht nicht weiter")
	Lang.choose("xx"); check(Lang.now == "de" and Lang.t("Zurück") == "Zurück", "Unbekannte Sprache ist nicht Deutsch")
	for lang: String in ["en", "es"]: rules(lang); entries(lang)
	Lang.choose(before)

## Die Seite über die Menütasten öffnen und eine Zeile wählen.
func choose(p: int, row: int) -> void:
	var m = main.menu; var at: int = m.items.find_custom(func(i: Array) -> bool: return i[0].begins_with("Sprache"))
	check(at >= 0, "Kein Menüpunkt Sprache"); await frames(15)
	while m.cursor != at: await press(p, "down")
	await press(p, "ok"); check(m.page == "sprache" and m.items.size() == 4 and m.cursor == Lang.LANGS.keys().find(Lang.now), "Seite Sprache öffnet nicht"); await frames(15)
	while m.cursor != row: await press(p, "down")
	await press(p, "ok")

func stored() -> String:
	var cfg := ConfigFile.new(); cfg.load(main.SETTINGS_PATH); return cfg.get_value("text", "sprache", "")

## Wie t() zusammengesetzte Texte findet.
func rules(lang: String) -> void:
	Lang.choose(lang); var en := lang == "en"
	for c in [["Woche 3 von 12", "Week 3 of 12", "Semana 3 de 12"], ["STEUERUNG", "CONTROLS", "CONTROLES"], ["Hitzeschild „Feder“ (Selten), 80 €", "Heat shield “Feather” (Rare), 80 €", "Escudo térmico «Pluma» (Raro), 80 €"],
		["Abstand 4,5 km", "Distance 4.5 km", "Distancia 4,5 km"], ["Bauteile und Schmuck", "Kits and Jewellery", "Kits y Joyas"], ["12,5 t", "12.5 t", "12,5 t"], ["Bo Nakamura", "Bo Nakamura", "Bo Nakamura"], ["Gibt es nicht", "Gibt es nicht", "Gibt es nicht"]]:
		check(Lang.t(c[0]) == c[1 if en else 2], "%s: %s" % [lang, Lang.t(c[0])])
	check(W.text_width("Zurück", 16) == W.text_width(Lang.t("Zurück"), 16), "Gemessen wird ein anderer Text als gezeichnet")
	var short := W.fit("Bestätigen, anbauen, kaufen", 16, 90.0); check(Lang.t(short) == short, "Gekürzter Text wird noch einmal übersetzt: " + short)

## Jeder Eintrag ist vollständig, hat dieselben Platzhalter und bleibt gleich, wenn der übersetzte Text noch einmal durch t() geht.
func entries(lang: String) -> void:
	var slots := RegEx.create_from_string("%[-+0-9.]*[dfs]|\\{\\d\\}"); var seen := {}
	for e in Lang.entries(lang):
		check(not seen.has(e[0]), "Doppelt in %s: %s" % [e[2], e[0]]); seen[e[0]] = true
		check(e[1] != "" and slots.search_all(e[0]).size() == slots.search_all(e[1]).size(), "%s, %s: Platzhalter passen nicht: %s" % [e[2], lang, e[0]])
		var full := RegEx.create_from_string("%[-+0-9.]*[df]").sub(e[0].replace("%s", "Juno").replace("%%", "%"), "5", true)
		var once := Lang.t(full); Lang._out.clear(); Lang._done.clear(); Lang._known.clear()
		check(Lang.t(once) == once, "%s: „%s“ wird zweimal übersetzt: %s, dann %s" % [lang, full, once, Lang.t(once)])
