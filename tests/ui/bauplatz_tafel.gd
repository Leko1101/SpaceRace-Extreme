extends "res://tests/ui/helfer.gd"
## Die Tafel neben jedem Bauplatz: Sie nennt das laufende oder das zuletzt fertige Projekt, und der Satz zu den Erträgen passt in allen Sprachen.
## lauf: takt bild
const Lang = preload("res://scripts/lang.gd")
const Style = preload("res://scripts/style.gd")
const W = preload("res://scripts/widgets.gd")
const SITES := ["station", "moonbase", "hotel", "shipyard"]
const WIDE := 224.0                 # so breit ist der Text der Tafel in einer Hälfte von 640 Pixeln

func yards() -> Array: return [main.views[0].hangar.yard, main.views[1].hangar.yard]

func test() -> void:
	var before := Lang.now; var had: Dictionary = Parts.playable.duplicate(); Parts.moon = true
	for k in ["hotel", "shipyard"]: Parts.playable[k] = true
	fresh(); var c = main.camp; c.decide(); c.week = 6; c.team.station.finished = [["forschung", 1]]; c._next_stage(); c.decide(); await begin()
	c.team.base.site = "ebene"
	for key in SITES: await site(key)
	Lang.choose(before); Parts.playable.merge(had, true); Parts.moon = false

func site(key: String) -> void:
	var c = main.camp; var s = c.team.projects[key]; if s.modules.is_empty(): s.start(c, "industrie", 0)
	for p in 2: main.views[p].hangar.set_tab(5); main.views[p].hangar.tabs["sites"].choose(key); yards()[p].reset()
	var y = yards()[0]; check(y.st() == s and yards()[1].st() == s, "%s: nicht auf dem Bauplatz" % key)
	# Nichts gebaut, dann ein fertiges, ein zweites läuft, dann zwei fertige
	s.project = {}; s.finished = []; check(y.idle_head()[0] == "Noch kein Bauprojekt", "%s: %s" % [key, y.idle_head()])
	for kind in s.projects:
		s.finished = [[kind, 5]]; check(y.idle_head() == [s.projects[kind]["title"], "Projekt fertig"], "%s: %s" % [key, y.idle_head()])
		for lang: String in Lang.LANGS:
			Lang.choose(lang); check(W.text_width(y.idle_head()[0], Style.MEDIUM) * W.SLIMMEST / 100.0 <= WIDE - 2.0, "%s, %s: Titel zu lang: %s" % [key, lang, W.text_width(y.idle_head()[0], Style.MEDIUM)])
		Lang.choose("de")
	s.finished = [["forschung", 4]]; s.project = {"kind": "menschen", "lead": 1, "week": 6}; await frames(3); await shot("tafel_%s_laeuft" % key)
	s.project = {}; s.finished = [["forschung", 4], ["menschen", 6]]; check(y.idle_head() == [s.projects["menschen"]["title"], "2 Projekte fertig"], "%s: %s" % [key, y.idle_head()])
	for lang: String in Lang.LANGS:
		Lang.choose(lang); s.lines = 1; check(is_equal_approx(main.views[0].hangar.size.x - 416.0, WIDE), "Die Tafel ist anders breit: %s" % main.views[0].hangar.size.x)
		check(W.para_lines(y.look.line_note(s), WIDE) <= 2, "%s, %s: Der Satz zu den Erträgen ist abgeschnitten: %s" % [key, lang, Lang.t(y.look.line_note(s))])
		check(W.text_width("2 Projekte fertig", Style.SMALL) <= WIDE - 18.0, "%s: Zeile zu lang" % lang); await frames(3); await shot("tafel_%s_%s" % [key, lang])
	Lang.choose("de"); s.lines = 0
