extends "res://tests/bots/helfer.gd"
## Wie viele Triebwerke unter eine Stufe passen: für jeden Tank die größte erlaubte und die kleinste verbotene Zahl, gemischte Stufen,
## die Meldung am Startknopf, alte Baupläne und die gezeichnete Breite.
const Lang = preload("res://scripts/lang.gd")
const W = preload("res://scripts/widgets.gd")
const ENGINES: Array[String] = ["wespe", "funke", "merkur", "luna", "titan"]
const MOST := {"tank_s": [4, 3, 2, 2, 1], "tank_m": [4, 3, 2, 2, 1], "tank_l": [5, 4, 2, 2, 1], "tank_xl": [6, 5, 3, 3, 2]}
const BUTTON := 200.0               # so breit ist der Platz für die Meldung auf dem Startknopf

func row(id: String, n: int) -> Array:
	var out: Array = []; out.resize(n); out.fill(id); return out

func problem(stack: Array) -> String:
	for id in stack: camp.team.levels[id] = 1
	camp.team.levels["rampe"] = 3; camp.progs[0].stack = stack; return camp.progs[0].launch_problem()

## Alle Triebwerke stehen lückenlos, mittig und innerhalb der erlaubten Breite.
func inside(stack: Array) -> void:
	for seg in Parts.build_segments(stack, {}):
		var spots: Array = Parts.engine_spots(seg); if spots.is_empty(): continue
		var room: float = maxf(Parts.tank_width(seg) + Parts.OVERHANG, Parts.part(seg["engines"][0])["w"]) * 0.5 + 0.001
		var left: float = spots[0][0] - spots[0][1] * 0.5; var right: float = spots[-1][0] + spots[-1][1] * 0.5
		check(spots.size() == seg["engines"].size() and is_equal_approx(left, -right) and right <= room, "%s ragt hinaus: %s bis %s, erlaubt %s" % [stack, left, right, room])
		for i in range(1, spots.size()): check(is_equal_approx(spots[i][0] - spots[i][1] * 0.5, spots[i - 1][0] + spots[i - 1][1] * 0.5), "%s: Triebwerke überdecken sich" % [stack])

func t_triebwerke() -> void:
	for tank: String in MOST:
		for i in ENGINES.size():
			var most: int = MOST[tank][i]
			for n in [1, most]:
				var s := problem(["kapsel", tank] + row(ENGINES[i], n)); check(not "nebeneinander" in s, "%d %s unter %s: %s" % [n, ENGINES[i], tank, s])
			for n in [most + 1, 12]:
				var s := problem(["kapsel", tank] + row(ENGINES[i], n)); check(s == "Stufe 1: höchstens %d Triebwerk%s nebeneinander" % [most, "" if most == 1 else "e"], "%d %s unter %s: %s" % [n, ENGINES[i], tank, s])
			for n in range(1, 13): inside(["kapsel", tank] + row(ENGINES[i], n))
	# Gemischt, und jede Stufe zählt für sich
	check(problem(["kapsel", "tank_m", "funke", "funke", "funke", "trenner", "tank_m", "tank_m", "merkur", "merkur"]) == "", "Zwei volle Stufen starten nicht: %s" % problem(camp.progs[0].stack))
	check(problem(["kapsel", "tank_m", "merkur", "funke"]) == "", "Merkur und Funke passen nicht zusammen"); inside(["kapsel", "tank_xl", "merkur", "funke", "funke", "funke"])
	# Der Bauplan aus dem ersten Spielabend: Er lädt unverändert, und die Meldung führt Stück für Stück zu einer Rakete, die startet
	var old := ["kapsel", "schirm", "tank_m", "merkur", "funke", "merkur", "funke", "funke", "funke", "funke", "trenner", "tank_m", "tank_m", "merkur", "merkur", "merkur"]
	check(problem(old) == "Stufe 1: höchstens 2 Triebwerke nebeneinander", "Unten: %s" % problem(old)); inside(old)
	var c := Campaign.new(1); c.from_dict(JSON.parse_string(JSON.stringify(camp.to_dict()))); check(c.progs[0].stack == old, "Der alte Bauplan ist weg: %s" % [c.progs[0].stack])
	old.pop_back(); check(problem(old).begins_with("Stufe 2: höchstens 3 "), "Oben: %s" % problem(old))
	for i in 5: old.remove_at(3)
	check(problem(old) == "", "Aufgeräumt startet sie nicht: %s" % problem(old))
	var before := Lang.now
	for lang: String in Lang.LANGS:
		Lang.choose(lang)
		for s in ["Stufe 2: höchstens 1 Triebwerk nebeneinander", "Stufe 1: höchstens 3 Triebwerke nebeneinander"]:
			check((lang == "de" or Lang.t(s) != s) and W.para_lines(s, BUTTON) <= 2, "%s: Die Meldung passt nicht: %s" % [lang, Lang.t(s)])
	Lang.choose(before)
	verdict("TRIEBWERKE")
