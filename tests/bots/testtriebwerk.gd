extends "res://tests/bots/helfer.gd"
## Das Triebwerk Nova aus der Versuchswerft: verdienen, in der Werkstatt sehen, damit fliegen, speichern, und wofür es taugt.
const Shipyard = preload("res://scripts/projects/shipyard.gd")
const Build = preload("res://scripts/tabs/build.gd")
const Lang = preload("res://scripts/lang.gd")
const W = preload("res://scripts/widgets.gd")

const NOVA := Shipyard.ENGINE
const WIDE := 356.0      # so breit ist die Beschreibung in der Werkstatt einer Bildschirmhälfte, unter zwei Zeilen steht schon das Δv
## Eine Versuchswerft, der letzte Eintrag ist das Modul, mit dem sie fertig wird: [Art, Spalte, Reihe]
const YARD := [["solar", 0, 3], ["pruefstand", 1, 3], ["dock", 2, 3], ["labor", 0, 1], ["pruefstand", 1, 4], ["solar", 2, 4]]
const ROCKET := ["kapsel", "fracht", "tank_l", NOVA, "trenner", "tank_xl", "titan"]

## So viel Werkstatt, wie die Teileauswahl braucht.
class Half extends RefCounted:
	var camp; var prog; var player := 0
class Shed extends Control:
	var view

## Alle Teile, die ein Spieler in der Werkstatt sieht.
func seen(c: Campaign, p := 0) -> Array:
	var shed := Shed.new(); shed.view = Half.new(); shed.view.camp = c; shed.view.prog = c.progs[p]
	var tab := Build.new(); tab.attach(shed); var out: Array = []
	for group in tab.palette_rows(): out.append_array(group[1])
	shed.free(); return out

## Eine Runde mit der Raumwerft kurz vor dem Abschluss, das letzte Modul wird noch angedockt.
func finish_yard(kind: String) -> Campaign:
	var c := with_base("ebene"); c.team.station.project = {}; c.team.base.project = {}; c.team.money = 9000
	var y: Shipyard = c.team.projects["shipyard"]; y.start(c, kind, 0); check(y.busy(), "%s: kein Baubeginn" % kind)
	check(not NOVA in seen(c) and not c.progs[0].has_part(NOVA), "%s: Nova ist schon vor dem Abschluss da" % kind)
	if kind != "forschung": c.team.projects["shipyard"].finish(c, kind); return c
	for i in YARD.size():
		check(not c.team.has_part(NOVA), "Nova gibt es schon nach %d Modulen" % i)
		var uid := "y%d" % (i + 1); check(c.add_module(i % 2, YARD[i][0], Vector2i(YARD[i][1], YARD[i][2]), y) == "" and c.build_module(i % 2, uid) == "", "Bau von %s" % [YARD[i]])
		c.dock_module(i % 2, uid)
	check(y.engine_earned(), "Die Versuchswerft ist nicht fertig: %s" % [y.checklist(y.built())])
	return c

func again(c: Campaign) -> Campaign:
	var e := Campaign.new(1); e.from_dict(JSON.parse_string(JSON.stringify(c.to_dict()))); return e

## Nur die Versuchswerft bringt das Triebwerk, und zwar beiden. Es überlebt das Speichern.
func t_nova_verdienen() -> void:
	var before: Array = seen(Campaign.new(1)); check(not NOVA in before and "titan" in before and "duesen" in before, "Auswahl ohne Raumwerft: %s" % [before])
	for kind in ["industrie", "menschen"]:
		var c := finish_yard(kind); check(not c.team.has_part(NOVA) and not NOVA in seen(c), "%s bringt das Triebwerk auch" % kind)
	var c := finish_yard("forschung")
	for p in 2: check(c.progs[p].has_part(NOVA) and seen(c, p).count(NOVA) == 1, "Spieler %d sieht Nova nicht" % (p + 1))
	check(c.news.any(func(n: Array) -> bool: return "+80 Wissen und Triebwerk Nova geschenkt" in n[1]), "Keine Nachricht: %s" % [c.news])
	c.progs[0].stack = ROCKET.duplicate(); var e := again(c)
	check(e.progs[0].stack == ROCKET and e.team.has_part(NOVA) and e.team.levels[NOVA] is int and NOVA in seen(e), "Nach dem Laden: %s, %s" % [e.progs[0].stack, e.team.levels])
	# Ältere Stände kennen es nicht und laden trotzdem
	var old: Dictionary = JSON.parse_string(JSON.stringify(c.to_dict())); old["team"]["levels"].erase(NOVA); e = Campaign.new(1); e.from_dict(old)
	check(not e.team.has_part(NOVA) and e.launch_problem(0) != "", "Ein alter Stand hat Nova: %s" % e.launch_problem(0))
	check(not Parts.is_prototype(NOVA) and Parts.research(NOVA).is_empty(), "Nova lässt sich ohne Raumwerft bekommen")
	verdict("NOVA VERDIENEN")

## Mit dem verdienten Triebwerk in den Orbit und von dort bis zum Mond.
func t_nova_fliegen() -> void:
	var c := finish_yard("forschung"); var a := moon_ship(c, 0, ROCKET); var s = a[0]
	check(c.progs[0].launch_problem() == "", "Kein Start: %s" % c.progs[0].launch_problem())
	check(orbit(s) and s.outcome == "" and s.bottom()["engines"] == [NOVA], "Kein Orbit: %s, Stufe %s" % [s.orbit(), s.bottom()["engines"]])
	var had: float = s.delta_v(); var fuel: float = s.bottom()["fuel"]
	while s.orbit()[0] < 1.0e6 and s.delta_v() > 0.0 and s.outcome == "": burn(s, atan2(s.vy, s.vx))
	off(s); check(s.orbit()[0] >= 1.0e6 and s.bottom()["fuel"] < fuel, "Nova trägt nicht zum Mond: %s" % [s.orbit()])
	print("  im Orbit noch %d m/s, danach %d m/s, höchster Punkt %d km" % [had, s.delta_v(), s.orbit()[0] / 1000.0]); verdict("NOVA FLIEGEN")

## Gut bei großen Tanks und schwerer Last, sonst nicht das beste, und nie für den Start.
func t_nova_vergleich() -> void:
	var dv := func(top: Array, tank: String, engine: String) -> float: return Parts.stage_stats(top + [tank, engine, "trenner", "tank_l", "titan"], {})[1]["dv"]
	for tank in ["tank_s", "tank_m", "tank_l"]: check(dv.call(["kapsel"], tank, NOVA) < dv.call(["kapsel"], tank, "luna"), "Ohne Last ist Nova auch unter %s besser als Luna" % tank)
	for tank in ["tank_l", "tank_xl"]: check(dv.call(["kapsel", "fracht"], tank, NOVA) > dv.call(["kapsel", "fracht"], tank, "luna"), "Mit Fracht ist Nova unter %s nicht besser als Luna" % tank)
	camp = finish_yard("forschung"); var p = camp.progs[0]
	for tank in ["tank_s", "tank_m", "tank_l", "tank_xl"]:
		p.stack = ["kapsel", tank, NOVA]; check(p.launch_problem() == "Zu wenig Schub zum Abheben", "Vom Boden mit %s: %s" % [tank, p.launch_problem()])
	var most: float = Parts.PARTS[NOVA]["ve"]; check(Parts.PARTS.values().all(func(q: Dictionary) -> bool: return q.get("ve", 0.0) <= most), "Etwas ist sparsamer als Nova")
	verdict("NOVA VERGLEICH")

## Die Beschreibung passt in jeder Sprache über das Δv.
func t_nova_text() -> void:
	var before := Lang.now; var text: String = Parts.info(NOVA)
	for lang: String in Lang.LANGS:
		Lang.choose(lang); check((lang == "de") == (Lang.t(text) == text), "%s: keine Übersetzung" % lang); check(W.para_lines(text, WIDE) <= 2, "%s: %d Zeilen: %s" % [lang, W.para_lines(text, WIDE), Lang.t(text)])
	Lang.choose(before); verdict("NOVA TEXT")
