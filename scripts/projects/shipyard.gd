extends "res://scripts/projects/project.gd"
## Raumwerft: Fängt Asteroiden und macht aus ihnen ganze Rümpfe. Noch ausgeschaltet.
##
## Statt des Gleichgewichts zählt der freie Platz (balance): In der Mitte liegt das Baudock, dort wächst der Rumpf. Module dürfen
## hinein, nehmen ihm aber die Länge. Fertig wird die Werft erst, wenn ein ganzer Rumpf hineinpasst, siehe checklist().
## Links hält die Leitstelle alles zusammen, rechts fährt das fertige Schiff hinaus.
##
## Erz ist kein Vorrat zum Ausgeben: Ein gefangener Asteroid hängt an der Werft und wird Woche für Woche weniger, siehe ore.

const PLAYABLE := false

const OFFICE := Vector2i(0, 2)      # Feld der Leitstelle
const HULL_ROW := 2                 # Reihe des Baudocks, es reicht von der Leitstelle bis zum rechten Rand
const HULL_LENGTH := 5              # so viele freie Felder am Stück braucht ein Rumpf
const HULL_WEEKS := 2.0             # so lange dauert ein Rumpf, wenn niemand hilft
const CRANE := 0.5                  # so viel schneller geht es mit jedem Kran, in dem jemand arbeitet
const HULL_VALUE := 2               # so viele Bauteile ist ein Rumpfstück wert, siehe production/shipyard.gd
const SHIP_HULL := 3                # höchstens so viel Rumpf fürs Sternenschiff
const ORBIT_STARTS := 1             # so viele Raketen je Woche starten von der fertigen Werft statt vom Boden
const ENGINE := "testtriebwerk"     # Kennung des Triebwerks aus der Versuchswerft, das Teil selbst steht in parts.gd

## Schmelzen und wie viel Erz jede in einer Woche schafft.
const SMELTERS := {"schmelze": 2, "giesserei": 4}

const TYPES := {
	"kern": {"name": "Leitstelle", "mass": 1.5, "cost": 0, "need": 0, "desc": "Hier beginnt das Baudock: 2 Strom, 2 Plätze, 1 Dock."},
	"solar": {"name": "Solar", "mass": 0.4, "cost": 140, "need": 0, "desc": "2 Strom je freiem Feld daneben, höchstens 4."},
	"wohnen": {"name": "Wohnen", "mass": 0.7, "cost": 200, "need": 1, "desc": "2 Plätze, neben Lärm nur 1."},
	"labor": {"name": "Labor", "mass": 0.7, "cost": 240, "need": 2, "job": true, "wissen": 14, "desc": "14 Wissen je Woche. Will Ruhe."},
	"dock": {"name": "Dock", "mass": 0.5, "cost": 170, "need": 1, "desc": "Platz für eine Frachtlinie. Laut: stört Labor und Wohnen daneben."},
	"kran": {"name": "Kran", "mass": 0.8, "cost": 250, "need": 1, "job": true, "geld": 80, "desc": "80 € je Woche für Reparaturen. Arbeitet hier jemand, wächst der Rumpf schneller. Laut."},
	"schmelze": {"name": "Schmelze", "mass": 1.0, "cost": 280, "need": 2, "job": true, "geld": 100, "desc": "100 € je Woche. Arbeitet hier jemand, wird aus dem Erz eines Asteroiden Metall für Bauteile. Laut."},
	"pruefstand": {"name": "Prüfstand", "mass": 1.1, "cost": 400, "need": 2, "job": true, "wissen": 26, "only": "forschung", "desc": "26 Wissen je Woche: Hier laufen neue Triebwerke zur Probe. Laut. Nur beim Projekt Forschung."},
	"giesserei": {"name": "Gießerei", "mass": 1.2, "cost": 400, "need": 2, "job": true, "geld": 260, "only": "industrie", "desc": "260 € je Woche und eine Schmelze, die doppelt so viel Erz schafft. Laut. Nur beim Projekt Industrie."},
	"kabinen": {"name": "Kabinenbau", "mass": 1.0, "cost": 400, "need": 1, "job": true, "geld": 180, "seats": 2, "only": "menschen", "desc": "180 € je Woche und 2 Plätze zum Probewohnen. Nur beim Projekt Menschen."},
}
const ORDER: Array[String] = ["solar", "wohnen", "labor", "dock", "kran", "schmelze", "pruefstand", "giesserei", "kabinen"]
const LOUD := ["dock", "kran", "schmelze", "pruefstand", "giesserei"]

const PROJECTS := {
	"forschung": {"name": "Forschung", "title": "Versuchswerft", "special": "pruefstand", "goal": {"wissen": 40, "docks": 2}, "extra": {},
		"desc": "Ein Prüfstand für Triebwerke, die es noch nirgends gibt.", "reward": "Zum Abschluss: 80 Wissen und ein neues Triebwerk", "pay": {"wissen": 80}},
	"industrie": {"name": "Industrie", "title": "Schmelze", "special": "giesserei", "goal": {"geld": 450, "docks": 2}, "extra": {},
		"desc": "Aus Asteroiden werden Metall und Bauteile, mehr als irgendwo sonst.", "reward": "Zum Abschluss: 2500 €", "pay": {"geld": 2500}},
	"menschen": {"name": "Menschen", "title": "Werft für Passagierschiffe", "special": "kabinen", "goal": {"platz": 8, "geld": 200}, "extra": {},
		"desc": "Schiffe, in denen viele Leute bequem reisen.", "reward": "Zum Abschluss: noch jemand für eure Besatzung und 800 €", "pay": {"geld": 800, "leute": 1}},
}

## Zur Hälfte kommt ein Asteroid mit seltenem Erz der Erde nahe: fangen oder wegschieben.
const NEAR_MISS := {
	"fangen": {"title": "Den Asteroiden fangen", "desc": "Er steckt voller seltenem Erz. Fliegt noch diese Woche hin und holt ihn zur Werft.", "gain": "Mehr Erz als jeder andere Asteroid und 1200 €, sobald er an der Werft ist", "cost": "Ein schwerer Flug. Bis Sonntag muss er da sein, sonst ist er weg."},
	"schieben": {"title": "Den Asteroiden wegschieben", "desc": "Eine Sonde gibt ihm einen Schubs, und alle auf der Erde atmen auf.", "gain": "600 € sofort, und am Montag kommt jemand Neues in eure Besatzung", "cost": "Das seltene Erz fliegt für immer davon."},
}
const HALF := 3                     # so viele Module nach der Leitstelle gilt das Projekt als halb fertig
const THANKS := 600                 # € fürs Wegschieben

## Was es zu fangen gibt. radius in m, mass in t, turn = Drehung in Grad je Sekunde, off = so weit liegt der Schwerpunkt neben
## der Mitte, als Anteil des Radius, ore = Wochenladungen Erz, money = € beim Abliefern.
const ASTEROIDS := {
	"klein": {"name": "Kleiner Asteroid", "radius": 5.0, "mass": 3.0, "turn": 3.0, "off": 0.15, "ore": 4, "money": 0},
	"gross": {"name": "Großer Asteroid", "radius": 9.0, "mass": 8.0, "turn": 5.0, "off": 0.3, "ore": 10, "money": 0},
	"selten": {"name": "Asteroid mit seltenem Erz", "radius": 7.0, "mass": 6.0, "turn": 7.0, "off": 0.35, "ore": 14, "money": 1200},
}

var ore := 0                        # Erz, das noch an der Werft hängt
var hull := 0.0                     # so weit ist der nächste Rumpf, 0 bis 1
var hulls := 0                      # fertige Rümpfe
var rare_week := 0                  # in dieser Woche lässt sich der Asteroid der Zwickmühle fangen, 0 = nie
var caught: Array = []              # Kennungen gefangener Asteroiden, siehe asteroids()
var drift := {}                     # Kennung -> neue Bahn [Radius in m, Winkel zur Weltzeit 0], wenn jemand ihn unterwegs losließ. [] = verloren
var orbit_week := 0                 # Woche des letzten Starts von der Werft
var orbit_used := 0                 # und so viele waren es in dieser Woche


func _init() -> void:
	setup("shipyard", "Raumwerft", "y", TYPES, ORDER, LOUD, PROJECTS)
	basics = "Dazu genug Strom und %d freie Felder im Baudock." % HULL_LENGTH
	dilemma = NEAR_MISS
	dilemma_news = "Ein Asteroid mit seltenem Erz kommt der Erde sehr nahe. Am Montag entscheidet ihr, was ihr tut."


## Die Leitstelle hängt schon im Orbit, alles andere bringt ihr hin.
func start(c, what: String, who: int) -> void:
	super.start(c, what, who)
	modules = [{"uid": "y0", "type": "kern", "x": OFFICE.x, "y": OFFICE.y, "name": "Leitstelle", "color": 0, "state": "gebaut", "by": -1, "side": -1, "again": false}]


func core() -> Vector2i:
	return OFFICE


func place_problem(uid: String, c: Vector2i) -> String:
	if is_core(uid):
		return "Die Leitstelle bleibt, wo sie ist"
	return super.place_problem(uid, c).replace("der Station", "der Werft")


# --- Das Baudock. list ist ein Grundriss: built() für das Fertige, modules für den Plan ----------------------

## Gehört dieses Feld zum Baudock?
func in_hull_dock(c: Vector2i) -> bool:
	return inside(c) and c.y == HULL_ROW and c.x > OFFICE.x


## Alle Felder des Baudocks von links nach rechts.
func hull_cells() -> Array:
	return range(OFFICE.x + 1, cols).map(func(x: int) -> Vector2i: return Vector2i(x, HULL_ROW))


## Die Felder, die noch frei sind.
func hull_free(list: Array) -> Array:
	return hull_cells().filter(func(c: Vector2i) -> bool: return find_at(list, c).is_empty())


## Die Module, die im Baudock im Weg stehen.
func hull_blocks(list: Array) -> Array:
	return list.filter(func(m: Dictionary) -> bool: return in_hull_dock(cell(m)))


## Das längste freie Stück am Stück, hier liegt der Rumpf. [] wenn nichts frei ist.
func hull_bay(list: Array) -> Array:
	var best: Array = []
	var run: Array = []
	for c in hull_cells():
		run = run + [c] if find_at(list, c).is_empty() else []
		if run.size() > best.size():
			best = run
	return best


## Passt ein Rumpf hinein?
func hull_fits(list: Array) -> bool:
	return hull_bay(list).size() >= HULL_LENGTH


## Dritte Regel, hier der freie Platz statt des Gleichgewichts: Die Werft dreht sich nie. Dazu kommen in measure():
## bucht (längstes freies Stück des Baudocks in Feldern) und passt (reicht das für einen Rumpf?).
func balance(list: Array, out: Dictionary) -> void:
	out["bucht"] = hull_bay(list).size()
	out["passt"] = hull_fits(list)
	if out["passt"]:
		return
	for m in hull_blocks(list):
		out["notes"][m["uid"]].append("Steht im Baudock: Ein Rumpf braucht %d freie Felder am Stück" % HULL_LENGTH)


# --- Der Rumpf ---------------------------------------------------------------------------

## So weit ist der Rumpf im Baudock, 0 bis 1.
func hull_progress() -> float:
	return hull


## So viel kommt in einer Woche dazu. 0, wenn nicht gebaut wird oder etwas im Weg steht. staff und crew wie bei measure().
func hull_rate(staff := {}, crew = {}) -> float:
	if modules.is_empty() or not hull_fits(built()):
		return 0.0
	return (1.0 + CRANE * working("kran", staff, crew).size()) / HULL_WEEKS


## Die fertigen Module dieser Art, die Strom haben und in denen jemand arbeitet.
func working(type: String, staff: Dictionary, crew = {}) -> Array:
	var fixed := built()
	var dark: Array = measure(fixed, staff, crew)["dark"]
	return fixed.filter(func(m: Dictionary) -> bool: return m["type"] == type and staff.has(m["uid"]) and not m["uid"] in dark)


# --- Asteroiden und ihr Erz ------------------------------------------------------------------

## Diese Asteroiden kann man diese Woche fangen, der leichteste zuerst: Einträge aus ASTEROIDS, dazu id, size (Name dort)
## und seed für die Form. Leer, solange es keine Werft gibt.
func asteroids(c) -> Array:
	if modules.is_empty():
		return []
	var out: Array = []
	for size in ASTEROIDS:
		var id := "%s%d" % [size, c.week]
		if not is_gone(id) and (size != "selten" or rare_week == c.week):
			out.append(ASTEROIDS[size].merged({"id": id, "size": size, "seed": hash([c.seed_value, "asteroid", id])}))
	return out


## Ist er gefangen oder verloren? Dann gibt es ihn nicht mehr.
func is_gone(id: String) -> bool:
	return id in caught or drift.get(id) == []


## Dieser Asteroid ist an der Werft angekommen, id kommt aus asteroids(). Gibt die Meldung zurück, "" wenn es ihn nicht mehr gibt.
func bring_in(c, player: int, id: String) -> String:
	for a in asteroids(c):
		if a["id"] == id:
			caught.append(id)
			ore += a["ore"]
			c.team.add_money(a["money"])
			c.week_log.append([player, "%s gefangen" % a["name"]])
			c.log_events.append(["asteroid", player, {"size": a["size"], "ore": a["ore"], "week": c.week}])
			return "%s hängt an der Werft: Erz für die Schmelze%s" % [a["name"], " und %d €" % a["money"] if a["money"] > 0 else ""]
	return ""


## So viel Erz ist noch da.
func ore_left() -> int:
	return ore


## So viel Erz schmelzen eure Leute diese Woche. 0 ohne Erz, ohne Schmelze oder wenn dort niemand arbeitet. Verbraucht nichts.
func ore_rate(c) -> int:
	var staff := here(c.team.crew.staff(c.week))
	var most := 0
	for type in SMELTERS:
		most += SMELTERS[type] * working(type, staff, c.team.crew).size()
	return mini(ore, most)


## Verbraucht Erz und gibt zurück, wie viel es wirklich war.
func use_ore(amount: int) -> int:
	var used := clampi(amount, 0, ore)
	ore -= used
	return used


# --- Was die Werft euch bringt ------------------------------------------------------------------

func done(what := "") -> bool:
	return finished.any(func(f: Array) -> bool: return what in ["", f[0]])


## Habt ihr das neue Triebwerk der Versuchswerft (ENGINE) verdient?
func engine_earned() -> bool:
	return done("forschung")


## Die Versuchswerft schenkt euch das neue Triebwerk. Es zählt wie ein erforschtes Teil und wird mit der Forschung gespeichert.
func finish(c, what: String) -> String:
	var text := super.finish(c, what)
	if what == "forschung":
		c.team.levels[ENGINE] = 1
		text += " und %s geschenkt" % Parts.part(ENGINE)["name"]
	return text


## Leerer Text heißt: Jetzt darf eine Rakete von der Werft starten. Sie ist schon im Orbit und braucht keine erste Stufe.
func orbit_start_problem(c) -> String:
	if not done():
		return "Dafür muss die Raumwerft fertig sein"
	if orbit_week == c.week and orbit_used >= ORBIT_STARTS:
		return "Diese Woche ist hier schon eine Rakete gestartet"
	return ""


## Eine Rakete startet von der Werft. Leerer Text heißt: hat geklappt.
func use_orbit_start(c) -> String:
	var problem := orbit_start_problem(c)
	if problem == "":
		orbit_used = orbit_used + 1 if orbit_week == c.week else 1
		orbit_week = c.week
	return problem


## Ein riesiger Rumpf fürs Sternenschiff, mehr mit jedem fertigen Rumpf.
func ship_part(_c) -> Dictionary:
	return {"rumpf": mini(SHIP_HULL, 1 + hulls)} if done() else {}


# --- Projekt und Woche ---------------------------------------------------------------------

## Zu den Zielen jeder Richtung gehört ein Baudock, in das ein Rumpf passt. Es heißt "bucht" wie in measure().
func checklist(list: Array) -> Array:
	var out := super.checklist(list)
	if not out.is_empty():
		out.append(["bucht", hull_bay(list).size(), HULL_LENGTH, hull_fits(list)])
	return out


func half() -> bool:
	return built().size() > HALF


## Fangen: Der Asteroid steht diese Woche in asteroids(). Schieben: Geld und jemand Neues.
func solve(c, choice: String) -> void:
	if choice == "fangen":
		rare_week = c.week
	else:
		c.team.add_money(THANKS)
		c.team.crew.hires += 1


func week(c, staff: Dictionary, lines_out: Array, made: Array) -> int:
	if modules.is_empty():
		return 0
	drift.clear()                   # nächste Woche ziehen andere vorbei
	hull += hull_rate(here(staff), c.team.crew)
	while hull >= 1.0:
		hull -= 1.0                 # was übrig ist, gehört schon zum nächsten
		hulls += 1
		made.append(["Im Baudock fertig geworden", "ein Rumpf"])
	var out := super.week(c, staff, lines_out, made)
	check_dilemma(c)
	return out


func summary() -> Array:
	var out := super.summary()
	if not out.is_empty() and hulls > 0:
		out[0] += ", %d %s" % [hulls, "Rumpf" if hulls == 1 else "Rümpfe"]
	return out


func to_dict() -> Dictionary:
	return super.to_dict().merged({"ore": ore, "hull": hull, "hulls": hulls, "rare_week": rare_week, "caught": caught, "drift": drift, "orbit_week": orbit_week, "orbit_used": orbit_used})


func from_dict(d: Dictionary) -> void:
	ore = int(d.get("ore", 0))
	hull = float(d.get("hull", 0.0))
	hulls = int(d.get("hulls", 0))
	rare_week = int(d.get("rare_week", 0))
	caught = d.get("caught", [])
	drift = d.get("drift", {})
	orbit_week = int(d.get("orbit_week", 0))
	orbit_used = int(d.get("orbit_used", 0))
	super.from_dict(d)
