extends "res://tests/ui/helfer.gd"
## Die Bilanz erzählt den Abend: Sätze zum Schiff, zu allen Leuten und zu den Projekten, der beste Flug jeder Person, dazu alle Zahlen.
## Geprüft wird, was wirklich gezeichnet ist: Jeder Text passt an seinen Platz, keine zwei liegen übereinander, nichts fehlt. In jeder Sprache,
## vom leeren Abend bis zur längsten Runde mit allen Projekten.
const Summary = preload("res://scripts/summary.gd")
const Ending = preload("res://scripts/ending.gd")
const Crew = preload("res://scripts/crew.gd")
const Lang = preload("res://scripts/lang.gd")
const W = preload("res://scripts/widgets.gd")
const Style = preload("res://scripts/style.gd")
const Schiff = preload("res://scripts/projects/starship.gd")

func ship(): return main.camp.team.projects["starship"]

func test() -> void:
	var had: Dictionary = Parts.playable.duplicate(); var before := Lang.now
	for lang: String in Lang.LANGS:
		Lang.choose(lang)
		await empty(lang); await usual(lang); await longest(lang)
	Lang.choose("de"); await people(); await flights(); await research(); await hint()
	Lang.choose(before); Parts.playable = had

## Zeigt die Bilanz dieser Runde, wie main.gd sie zeigt.
func show_it(name: String) -> void:
	main.camp.over = true; main._pause("bilanz"); main.summary.open(); main.summary.time = 5.0; await frames(6); await shot("rueckblick_" + name)

func crew(n: int, flying: int) -> void:
	var c = main.camp; c.team.crew.members.clear()
	for id in Crew.PEOPLE.keys().slice(0, n): c.team.crew.join(id)
	ship().aboard = c.team.crew.members.slice(0, flying)

## Die ersten n Meilensteine gelangen, abwechselnd beiden.
func goals(n: int) -> void:
	var c = main.camp; var list: Array = c.contracts.filter(func(x): return x["expires"] == 0)
	for k in mini(n, list.size()): list[k]["done"] = 1 + k * 11 / list.size(); list[k]["by"] = k % 2; c.chronicle.append([list[k]["done"], k % 2, list[k]["name"]])

func depart(kind: String, stage: int) -> void:
	var z = ship(); z.start(main.camp, kind, 0)
	if stage > 1:
		for part in Schiff.PARTS: z.add_bonus(part, Schiff.need(kind, stage)[part]); z.loads[part] = stage - 1
	z.depart(main.camp)
	check(z.departed["stage"] == stage, "Stufe %d statt %d" % [z.departed["stage"], stage])

## Forschung zählt nur, was dieses Team öffnen konnte: ohne Projekt keinen Zweig, danach die Zweige der begonnenen Richtungen.
func research() -> void:
	fresh(); await begin(); var c = main.camp; c.team.levels = {}
	for r in Parts.RESEARCH.slice(0, 25): c.team.levels[r["id"]] = r["costs"].size()
	var all: int = Parts.RESEARCH.slice(0, 25).reduce(func(n: int, r: Dictionary) -> int: return n + r["costs"].size(), 0)
	c.team.station.kind = ""; c.team.station.project = {}; await show_it("forschung_0"); shows("%d von %d" % [all, all], "Ohne Richtung")
	c.team.station.finished = [["forschung", 3], ["industrie", 6]]; c.team.levels["prototyp"] = 1; await show_it("forschung_2"); shows("%d von %d" % [all + 1, all + 4], "Zwei Richtungen")

## Kein Text ragt hinaus, ist abgeschnitten oder liegt auf einem anderen.
func fits(name: String) -> void:
	var s: Vector2 = main.overlay.size; var said: Array = main.summary.said; check(said.size() > 40, "%s: nur %d Texte" % [name, said.size()])
	for i in said.size():
		var r: Rect2 = said[i][1]; check(Rect2(0, 0, s.x, s.y - 58.0).encloses(r), "%s: „%s“ ragt hinaus: %s" % [name, said[i][0], r])
		check(said[i][2] < 0.0 or r.size.x <= said[i][2] + 0.5, "%s: „%s“ ist zu breit" % [name, said[i][0]])
		for j in i: check(not r.grow(-1.0).intersects(said[j][1].grow(-1.0)), "%s: „%s“ liegt auf „%s“" % [name, said[i][0], said[j][0]])

func shows(what: String, name: String) -> void: check(main.summary.said.any(func(e: Array) -> bool: return e[0] == what), "%s: „%s“ fehlt" % [name, what])

## Alles, was der Abend an Zahlen hat, steht da.
func numbers(name: String) -> void:
	var c = main.camp; shows("%d €" % c.team.earned, name); shows("%d" % c.team.sats, name)
	for p in 2:
		for k in c.progs[p].stats: shows("%d €" % c.progs[p].stats[k] if k == "money" else "%d" % c.progs[p].stats[k], "%s, Person %d, %s" % [name, p + 1, k])
		shows(main.views[p].dist(c.progs[p].best_alt), name)
	var open: Array = c.contracts.filter(func(x): return x["expires"] == 0)
	shows("Meilensteine: %d von %d" % [open.filter(func(x): return x["done"] > 0).size(), open.size()], name)
	# Zu lange Namen sind mit Auslassungspunkten gekürzt, die Woche oder „offen“ steht immer
	check(main.summary.said.filter(func(e: Array) -> bool: return e[0] == "offen").size() == open.filter(func(x): return x["done"] == 0).size(), name + ": Es fehlen offene Meilensteine")

func rich() -> void:
	var c = main.camp; c.team.earned = 126080; c.team.sats = 12; main.play_time = 10800.0
	for p in 2: c.progs[p].best_alt = [1.2e6, 381000.0][p]; c.progs[p].stats = {"flights": [44, 43][p], "landed": [39, 24][p], "crashed": [4, 18][p], "contracts": [37, 23][p], "money": [64250, 61830][p], "docks": 21 + p, "sats": 5 + p}

## Ein Abend, an dem nichts gelang und niemand mitflog.
func empty(lang: String) -> void:
	fresh(); crew(4, 0); depart("", 1); var name := "leer_" + lang; await show_it(name); fits(name); numbers(name)
	check(Summary.verdict(main.camp) == ["ZWÖLF WOCHEN SIND VORBEI", "Euer Sternenschiff hat den Rand des Sonnensystems erreicht."], "Leer: %s" % [Summary.verdict(main.camp)])
	check(Summary.best_flight(main.camp, 0).is_empty(), "Ein bester Flug ohne Flug"); shows(W.fit("nicht geflogen", Style.MEDIUM, 999.0), name)

## Station und Mondbasis mit fertigen Richtungen, das Schiff mit Leuten und der Antwort auf die Botschaft.
func usual(lang: String) -> void:
	fresh(); rich(); crew(6, 2); goals(12); var c = main.camp
	build("station", ["forschung", "industrie", "menschen"]); build("moonbase", ["industrie"]); depart("menschen", 2); ship().dilemma_state = "archiv"
	var name := "ueblich_" + lang; await show_it(name); fits(name); numbers(name)
	shows("Euer Generationenschiff hat den nächsten Stern erreicht.", name); shows("An Bord sind Juno und Emeka. Zu Hause winken Bo, Sanna, Kaya und Theo.", name)
	shows("Fertig: Forschungsstation, Tankstelle, Wohnstation", name); shows("Fertig: Mondwerft", name); shows(Ending.MESSAGES["archiv"], name)
	check(c.chronicle.filter(func(e): return e[2].begins_with(Summary.BUILT)).size() == 4, "Vier Bauprojekte erwartet")
	for w in ["Bauprojekt Forschungsstation", "Bauprojekt Mondwerft"]: check(main.summary.said.any(func(e: Array) -> bool: return e[0] == W.fit(w, Style.SMALL, 400.0)) or lang != "de", "%s: %s fehlt" % [name, w])

func build(key: String, kinds: Array) -> void:
	var p = main.camp.team.projects[key]
	for k in 12: p.modules.append({"uid": "%s%d" % [key, k], "type": p.order[k % p.order.size()], "state": "gebaut", "x": k % 6, "y": k / 6, "name": "Modul"})
	for kind in kinds: p.finished.append([kind, 9]); main.camp.chronicle.append([9, 0, "Bauprojekt %s" % p.projects[kind]["title"]])

## Jedes Projekt eingeschaltet und fertig, Station und Mondbasis in allen drei Richtungen, alle Meilensteine geschafft, acht Leute.
func longest(lang: String) -> void:
	for k in Parts.playable: Parts.playable[k] = true
	fresh(); rich(); crew(8, 4); goals(99); var c = main.camp
	for key in c.team.projects: if key != "starship": build(key, c.team.projects[key].projects.keys() if key in ["station", "moonbase"] else ["menschen"])
	depart("menschen", 3); ship().dilemma_state = "archiv"; var name := "lang_" + lang; await show_it(name); fits(name); numbers(name)
	check(Summary.projects(c).size() == c.team.projects.size(), "%s: Nicht jedes Projekt spricht" % name)

## Wer mitflog und wer blieb, von niemandem bis zu allen.
func people() -> void:
	for v in [[0, 0, ""], [3, 0, "Niemand aus eurer Besatzung flog mit. Zu Hause winken Juno, Emeka und Bo."], [2, 1, "An Bord ist Juno. Zu Hause winkt Emeka."], [2, 2, "An Bord sind Juno und Emeka."]]:
		fresh(); crew(v[0], v[1]); depart("forschung", 1); check(Summary.crew_line(main.camp) == v[2], "%s: %s" % [v, Summary.crew_line(main.camp)])
	# Ohne Schiff, wie in einer alten fertigen Runde
	fresh(); crew(2, 0); check(Summary.crew_line(main.camp) == "Eure Besatzung: Juno und Emeka." and Summary.verdict(main.camp)[1] == "Den Weltraum habt ihr diesmal nicht erreicht.", "Ohne Schiff"); await show_it("ohne_schiff"); fits("ohne Schiff")
	fresh(); var c = main.camp; var p = c.team.station; p.kind = "menschen"; p.project = {"kind": "menschen", "lead": 0, "week": 2}; build("station", []); check(Summary.projects(c)[0][2] == "Angefangen: Wohnstation", "Angefangen: %s" % [Summary.projects(c)])

## Der beste Flug ist der wertvollste Meilenstein dieser Person, auch nach dem Laden.
func flights() -> void:
	fresh(); var c = main.camp
	for v in [["s_back", 0, 1], ["s_orbit", 0, 3], ["s_space", 0, 2], ["moon", 1, 8]]: c.find(v[0])["done"] = v[2]; c.find(v[0])["by"] = v[1]
	var e := Campaign.new(1); e.from_dict(JSON.parse_string(JSON.stringify(c.to_dict())))
	for x in [c, e]: check(Summary.best_flight(x, 0) == ["Erster Orbit", 3] and Summary.best_flight(x, 1) == ["MONDLANDUNG", 8], "Bester Flug: %s, %s" % [Summary.best_flight(x, 0), Summary.best_flight(x, 1)])
	fresh(); rich(); await show_it("ohne_meilenstein"); shows("%s hoch" % main.views[1].dist(381000.0), "ohne Meilenstein"); fits("ohne Meilenstein")

## Nach dem letzten Flug nimmt niemand mehr „fertig“ zurück, auch wer noch Starts übrig hätte.
func hint() -> void:
	fresh(); var c = main.camp; c.decide(); for p in 2: c.agree(p)
	c.week = 12; c.plan["stage"] = "fertig"; ship().kind = "forschung"; main.state = "titel"; main._start(); await frames(12)
	c.set_ready(0, true); c.set_ready(1, true)
	check(c.launch_last(0), "Das Schiff startet nicht")
	await long_abort(); check(c.ready[1], "Während des letzten Flugs geht „doch noch fliegen“")

func long_abort() -> void:
	Input.action_press("p1_abort"); await create_timer(1.5).timeout; Input.action_release("p1_abort"); await frames(2)
