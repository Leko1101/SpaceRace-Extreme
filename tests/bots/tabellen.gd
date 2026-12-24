extends "res://tests/bots/helfer.gd"
## Prüft, ob in den Tabellen nichts fehlt: Bauprojekte und Himmelskörper. Jede Meldung sagt, welche Datei was braucht.
## Wer eine neue Tabelle anlegt, ergänzt hier eine Funktion, die Fehlertexte zurückgibt, und nimmt sie in t_tabellen auf.
const Projects = preload("res://scripts/projects/index.gd")
const Bodies = preload("res://scripts/bodies.gd")
const Turm = preload("res://tests/attrappen/leuchtturm.gd")
const HELPERS := ["index.gd", "project.gd"]      # im Ordner scripts/projects/, aber selbst kein Projekt

func t_tabellen() -> void:
	bad = projects_problems() + bodies_problems()
	# Der Test muss Lücken auch finden: Jede eingebaute Lücke nennt genau das, was fehlt
	for k in [["TYPES", "lampe", "desc"], ["TYPES", "solar", "mass"], ["PROJECTS", "industrie", "pay"], ["PROJECTS", "menschen", "goal"], ["MOTTEN", "fangen", "cost"]]:
		var t = Turm.new(); var table: Dictionary = {"TYPES": t.types, "PROJECTS": t.projects, "MOTTEN": t.dilemma}[k[0]].duplicate(true); table[k[1]].erase(k[2])
		match k[0]:
			"TYPES": t.types = table
			"PROJECTS": t.projects = table
			"MOTTEN": t.dilemma = table
		var found := project_problems("leuchtturm.gd", t, true); check(found.size() == 1 and k[1] in found[0] and k[2] in found[0], "Lücke %s nicht erkannt: %s" % [k, found])
	check(project_problems("leuchtturm.gd", Turm.new(), true).is_empty(), "Das vollständige Beispiel gilt als lückenhaft: %s" % [project_problems("leuchtturm.gd", Turm.new(), true)])
	verdict("TABELLEN")

## Fehlt einem Eintrag etwas? keys: Name -> Typ.
func lacks(where: String, entry: Dictionary, keys: Dictionary) -> Array:
	var out: Array = []
	for k in keys:
		if not entry.has(k): out.append("%s: „%s“ fehlt" % [where, k])
		elif typeof(entry[k]) != keys[k] and not (keys[k] == TYPE_FLOAT and entry[k] is int): out.append("%s: „%s“ hat den falschen Typ (%s)" % [where, k, type_string(typeof(entry[k]))])
	return out

func projects_problems() -> Array:
	var out: Array = []; var prefixes := {}; var known: Array = []
	for k in Projects.scripts:
		var file: String = Projects.scripts[k].resource_path.get_file(); known.append(file); var p = Projects.scripts[k].new()
		if not Projects.scripts[k].get_script_constant_map().has("PLAYABLE"): out.append("%s: const PLAYABLE fehlt" % file)
		if p.key != k: out.append("%s: setup() nennt „%s“, index.gd aber „%s“" % [file, p.key, k])
		if prefixes.has(p.prefix) or p.prefix.length() != 1: out.append("%s: Der Anfang der Modulkennungen „%s“ muss ein Buchstabe sein, den kein anderes Projekt hat (%s)" % [file, p.prefix, prefixes.get(p.prefix, "-")])
		prefixes[p.prefix] = file
		out += project_problems(file, p, not p.types.is_empty() or Projects.playable(k))
	for f in DirAccess.get_files_at("res://scripts/projects/"):
		if f.ends_with(".gd") and not f in known + HELPERS and "\nconst PLAYABLE" in FileAccess.get_file_as_string("res://scripts/projects/" + f): out.append("%s steht nicht in scripts/projects/index.gd" % f)
	return out

## full = false für Projekte, die noch leer sind: Dann zählt nur der Name.
func project_problems(file: String, p, full: bool) -> Array:
	var out: Array = []
	if p.name == "": out.append("%s: Name fehlt in setup()" % file)
	if not full: return out
	if not p.types.has("kern"): out.append("%s: In TYPES fehlt das erste Modul „kern“" % file)
	for t in p.types:
		out += lacks("%s: Modul „%s“" % [file, t], p.types[t], {"name": TYPE_STRING, "mass": TYPE_FLOAT, "cost": TYPE_INT, "need": TYPE_INT, "desc": TYPE_STRING})
		if t != "kern" and not t in p.order: out.append("%s: Modul „%s“ fehlt in ORDER" % [file, t])
		if p.types[t].get("only", "industrie") not in p.KINDS: out.append("%s: Modul „%s“ gehört zu einer unbekannten Richtung" % [file, t])
	for t in p.order + p.loud:
		if not p.types.has(t): out.append("%s: ORDER oder LOUD nennt „%s“, das es in TYPES nicht gibt" % [file, t])
	for kind in p.KINDS:
		if not p.projects.has(kind): out.append("%s: In PROJECTS fehlt die Richtung „%s“" % [file, kind]); continue
		var d: Dictionary = p.projects[kind]
		out += lacks("%s: Richtung „%s“" % [file, kind], d, {"name": TYPE_STRING, "title": TYPE_STRING, "goal": TYPE_DICTIONARY, "extra": TYPE_DICTIONARY, "desc": TYPE_STRING, "reward": TYPE_STRING, "pay": TYPE_DICTIONARY})
		for g in d.get("goal", {}):
			if not p.GOAL_NAMES.has(g): out.append("%s: Ziel „%s“ der Richtung „%s“ hat keinen Namen in GOAL_NAMES (project.gd)" % [file, g, kind])
		for g in d.get("extra", {}):
			if not d.get("goal", {}).has(g): out.append("%s: „extra“ der Richtung „%s“ nennt „%s“, das kein Ziel ist" % [file, kind, g])
		for g in d.get("pay", {}):
			if not g in ["geld", "wissen", "teil", "leute"]: out.append("%s: „pay“ der Richtung „%s“ kennt „%s“ nicht" % [file, kind, g])
		if d.has("special") and not p.types.has(d["special"]): out.append("%s: Das besondere Modul „%s“ gibt es nicht" % [file, d["special"]])
	for a in p.dilemma: out += lacks("%s: Antwort „%s“ der Zwickmühle" % [file, a], p.dilemma[a], {"title": TYPE_STRING, "desc": TYPE_STRING, "gain": TYPE_STRING, "cost": TYPE_STRING})
	if not p.dilemma.is_empty() and (p.dilemma.size() != 2 or p.dilemma_news == ""): out.append("%s: Eine Zwickmühle braucht zwei Antworten und dilemma_news" % file)
	return out

func bodies_problems() -> Array:
	var out: Array = []; var keys := {"name": TYPE_STRING, "radius": TYPE_FLOAT, "mu": TYPE_FLOAT, "soi": TYPE_FLOAT, "atmo": TYPE_FLOAT, "scale_height": TYPE_FLOAT, "density": TYPE_FLOAT, "parent": TYPE_INT, "dist": TYPE_FLOAT, "omega": TYPE_FLOAT, "start": TYPE_FLOAT, "ground": TYPE_COLOR, "far": TYPE_COLOR, "glow": TYPE_COLOR, "solid": TYPE_BOOL, "biome": TYPE_BOOL, "craters": TYPE_BOOL, "home": TYPE_BOOL}
	for i in Bodies.LIST.size():
		var b: Dictionary = Bodies.LIST[i]; var where := "bodies.gd: Himmelskörper %d „%s“" % [i, b.get("name", "?")]; var gaps := lacks(where, b, keys); out += gaps
		if not gaps.is_empty(): continue
		if b["radius"] <= 0.0 or b["mu"] <= 0.0 or b["soi"] <= b["radius"]: out.append("%s: radius und mu müssen über 0 liegen, soi über dem Radius" % where)
		if b["atmo"] > 0.0 and (b["scale_height"] <= 0.0 or b["density"] <= 0.0): out.append("%s hat Luft, aber keine scale_height oder density" % where)
		if b["parent"] >= Bodies.LIST.size() or b["parent"] == i: out.append("%s: „parent“ %d gibt es nicht" % [where, b["parent"]])
		elif b["parent"] >= 0 and b["dist"] <= Bodies.LIST[b["parent"]]["radius"]: out.append("%s: „dist“ liegt im Inneren von %s" % [where, Bodies.LIST[b["parent"]]["name"]])
	return out
