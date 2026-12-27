extends "res://scripts/projects/project.gd"
## Sonnenschwarm: Spiegel um die Sonne, danach läuft eine Kette ohne Leute. Noch ausgeschaltet.
##
## Der Bauplatz ist der Raum um die Sonne, aufgeschnitten und flach hingelegt: Linker und rechter Rand sind Nachbarn, oben ist die
## Sonne. Jede Gruppe fliegt auf ihrer eigenen Bahn, deshalb muss nichts aneinander hängen, und nichts kann sich verdrehen.
## Statt des Gleichgewichts zählt der Schatten: Spiegel liefern den Strom, und wer hinter anderen steht, bekommt weniger Licht.
##
## Ein Modul „spiegel“ ist eine Gruppe aus vielen Spiegeln. Jede Gruppe ist viermal so groß wie die davor und liefert 1 Strom mehr.
## So groß wird sie durch ihre Stelle in der Liste, denn fertige Module stehen dort in der Reihenfolge, in der sie ankamen.
## Eigene Werte: close (wie nah an der Sonne ausgesetzt, 0 bis 1) und whole (wie viel davon heil blieb, 0 bis 1).
##
## Strom, den niemand braucht, ist nicht verloren: Das beste Modul aus SPARE macht mehr daraus.

const Goods = preload("res://scripts/goods.gd")

const PLAYABLE := false

const STATION := Vector2i(3, 4)     # Feld der Sammelstation, ganz außen
const MIRROR := "spiegel"
const POWER := 4.0                  # Strom der ersten Gruppe in vollem Licht, jede weitere liefert 1 mehr
const SHADE := 0.4                  # so viel Licht nimmt jedes Modul weg, das näher an der Sonne davorsteht
const CLOSE_BONUS := 1.0            # so viel mehr Licht bekommt, wer ganz nah ausgesetzt wurde
const BATCH := 10                   # so viele Spiegel hat die erste Gruppe, jede weitere GROWTH mal so viele
const GROWTH := 4
const STEPS := 6                    # so oft wächst eine Gruppe, dann ist jede gleich groß
## Was übriger Strom wert ist, das Beste zuerst: Modul -> [was es daraus macht, wie viel je Strom und Woche]
const SPARE := {"teleskop": ["wissen", 2], "erdsender": ["geld", 20], "lichtstadt": ["geld", 10], "sender": ["geld", 8]}
const RELEASE_FAR := 2.4e7          # ab hier gilt Aussetzen als fern, in Metern vom Mittelpunkt der Sonne
const RELEASE_NEAR := 8.0e6         # und hier als ganz nah
const SHIP_MIRRORS := 1000          # ab so vielen Spiegeln bekommt das Sternenschiff die meiste Energie
const SHIP_ENERGY := 2              # Energie fürs Sternenschiff, mit SHIP_MIRRORS eine mehr
const CHAIN_STAGE := "schwarm_kette"           # Schritt der Besprechung: Welche Kette läuft ohne Leute?

const TYPES := {
	"kern": {"name": "Sammelstation", "mass": 1.5, "cost": 0, "need": 0, "desc": "Sammelt das Licht der Spiegel ein: 2 Strom, 2 Plätze, 1 Dock."},
	"spiegel": {"name": "Spiegel", "mass": 0.6, "cost": 150, "need": 0, "desc": "4 Strom in vollem Licht, mehr nah an der Sonne, weniger im Schatten. Jede Gruppe ist viermal so groß wie die davor: 1 Strom mehr."},
	"wohnen": {"name": "Wohnen", "mass": 0.7, "cost": 200, "need": 1, "desc": "2 Plätze, neben Lärm nur 1."},
	"labor": {"name": "Labor", "mass": 0.7, "cost": 240, "need": 2, "job": true, "wissen": 16, "desc": "16 Wissen je Woche. Will Ruhe."},
	"dock": {"name": "Dock", "mass": 0.5, "cost": 170, "need": 1, "desc": "Platz für eine Frachtlinie. Laut: stört Labor und Wohnen daneben."},
	"sender": {"name": "Sender", "mass": 0.8, "cost": 280, "need": 3, "job": true, "geld": 200, "desc": "200 € je Woche, dazu 8 € für jeden übrigen Strom. Laut."},
	"teleskop": {"name": "Riesenteleskop", "mass": 1.1, "cost": 420, "need": 6, "job": true, "wissen": 36, "only": "forschung", "desc": "36 Wissen je Woche, dazu 2 für jeden übrigen Strom. Nur beim Projekt Forschung."},
	"erdsender": {"name": "Erdsender", "mass": 1.2, "cost": 420, "need": 8, "job": true, "geld": 420, "only": "industrie", "desc": "420 € je Woche, dazu 20 € für jeden übrigen Strom. Laut. Nur beim Projekt Industrie."},
	"lichtstadt": {"name": "Schwebende Stadt", "mass": 1.1, "cost": 420, "need": 4, "job": true, "geld": 160, "seats": 5, "only": "menschen", "desc": "5 Plätze und 160 € je Woche, dazu 10 € für jeden übrigen Strom. Nur beim Projekt Menschen."},
}
const ORDER: Array[String] = ["spiegel", "wohnen", "labor", "dock", "sender", "teleskop", "erdsender", "lichtstadt"]
const LOUD := ["dock", "sender", "erdsender"]

const PROJECTS := {
	"forschung": {"name": "Forschung", "title": "Riesenteleskop", "special": "teleskop", "goal": {"wissen": 80}, "extra": {},
		"desc": "Tausende Spiegel sehen zusammen bis zum Anfang der Welt.", "reward": "Zum Abschluss: 120 Wissen, und die günstigste offene Teileforschung geschenkt", "pay": {"wissen": 120, "teil": true}},
	"industrie": {"name": "Industrie", "title": "Strom für die Erde", "special": "erdsender", "goal": {"geld": 850}, "extra": {},
		"desc": "Genug Strom für alle Menschen, und sie zahlen gut dafür.", "reward": "Zum Abschluss: 3000 €", "pay": {"geld": 3000}},
	"menschen": {"name": "Menschen", "title": "Schwebende Städte", "special": "lichtstadt", "goal": {"platz": 14}, "extra": {},
		"desc": "Städte im ewigen Sonnenschein.", "reward": "Zum Abschluss: noch jemand für eure Besatzung und 1000 €", "pay": {"geld": 1000, "leute": 1}},
}

## Zur Hälfte bittet die Erde in einem kalten Winter um den ganzen Strom.
const WINTER := {
	"geben": {"title": "Der Erde den Strom geben", "desc": "Zwei Wochen lang wärmt euer Schwarm die ganze Erde.", "gain": "1500 € sofort. Ist noch jemand frei, kommt am Montag Verstärkung in eure Besatzung", "cost": "Zwei Wochen lang bringt der Schwarm kein Geld und kein Wissen"},
	"behalten": {"title": "Den Strom behalten", "desc": "Die Erde heizt anders, und ihr baut mit voller Kraft weiter.", "gain": "Die nächsten zwei Module für den Schwarm kosten nichts", "cost": "Kein Geld von der Erde, und niemand kommt dazu"},
}
const HALF := 3                     # so viele Module nach der Sammelstation gilt das Projekt als halb fertig
const WINTER_PAY := 1500
const WINTER_WEEKS := 2
const WINTER_GIFTS := 2

var lent := 0                       # so viele Wochen geht der Strom noch an die Erde
var free_chain := ""                # diese Ware entsteht ohne Leute: treibstoff, bauteile oder schmuck, "" = noch keine
var rethink := false                # am nächsten Montag wird neu gefragt, siehe ask_again()


func _init() -> void:
	setup("swarm", "Sonnenschwarm", "s", TYPES, ORDER, LOUD, PROJECTS)
	dilemma = WINTER
	dilemma_news = "Auf der Erde wird es ein sehr kalter Winter. Sie bittet um den Strom aus eurem Sonnenschwarm. Am Montag entscheidet ihr."
	basics = "Dazu genug Strom von den Spiegeln."


## Die Sammelstation ist schon da, alles andere bringt ihr hin.
func start(c, what: String, who: int) -> void:
	super.start(c, what, who)
	modules = [{"uid": "s0", "type": "kern", "x": STATION.x, "y": STATION.y, "name": "Sammelstation", "color": 0, "state": "gebaut", "by": -1, "side": -1, "again": false}]


# --- Der Raum um die Sonne. Oben ist nah, links und rechts geht es rundherum -------------------------------

func core() -> Vector2i:
	return STATION


## Dasselbe Feld, nachdem man links oder rechts über den Rand gegangen ist.
func wrap_cell(c: Vector2i) -> Vector2i:
	return Vector2i(posmod(c.x, cols), c.y)


func walk(c: Vector2i, d: Vector2i) -> Vector2i:
	return Vector2i(posmod(c.x + d.x, cols), clampi(c.y + d.y, 0, rows - 1))


func around(list: Array, m: Dictionary) -> Array:
	return DIRS.map(func(d: Vector2i) -> Dictionary: return find_at(list, wrap_cell(cell(m) + d))).filter(func(o: Dictionary) -> bool: return not o.is_empty())


## Nichts ist miteinander verbunden, jede Gruppe fliegt für sich.
func shared_edges(_list: Array, _m: Dictionary) -> Array:
	return []


func connected(_list: Array) -> bool:
	return true


func place_problem(uid: String, c: Vector2i) -> String:
	if is_core(uid):
		return "Die Sammelstation bleibt, wo sie ist"
	if not inside(c):
		return "Außerhalb des Bauplatzes"
	var there := at(c)
	return "Hier fliegt schon etwas" if not there.is_empty() and there["uid"] != uid else ""


func remove_problem(uid: String) -> String:
	return "Ausgesetzte Module könnt ihr versetzen, aber nicht wegnehmen" if find(uid).get("state", "gebaut") == "gebaut" else ""


## Ein Schiff setzt alles unterwegs aus, der Weg ist immer frei.
func approaches(uid: String) -> Array:
	return [] if find(uid).is_empty() else [0]


func line_problem() -> String:
	return "Setzt erst zwei Module selbst aus, dann geht es auch automatisch" if manual < LINE_AFTER else super.line_problem()


# --- Licht und Schatten. list ist ein Grundriss: built() für das Fertige, modules für den Plan ----------------------

## Alles, was von der Sonne aus vor diesem Feld steht, das Nächste an der Sonne zuerst.
func shaders(list: Array, c: Vector2i) -> Array:
	var out := list.filter(func(m: Dictionary) -> bool: return m["x"] == c.x and m["y"] < c.y)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["y"] < b["y"])
	return out


## So viel Licht kommt auf diesem Feld an: 1 = nichts steht davor, 0 = ganz im Schatten.
func light_at(list: Array, c: Vector2i) -> float:
	return maxf(0.0, 1.0 - SHADE * shaders(list, c).size())


## So viel Licht fängt diese Gruppe Spiegel ein: der Schatten, dazu wie nah sie ausgesetzt wurde und wie viele Spiegel heil sind.
func light(list: Array, m: Dictionary) -> float:
	return light_at(list, cell(m)) * (1.0 + CLOSE_BONUS * m.get("close", 0.0)) * m.get("whole", 1.0)


## Die wievielte Gruppe Spiegel das ist, 0 = die erste. Eingezeichnete kommen nach den fertigen.
static func step_of(list: Array, m: Dictionary) -> int:
	var groups := list.filter(func(o: Dictionary) -> bool: return o["type"] == MIRROR)
	return mini(STEPS, maxi(0, groups.find_custom(func(o: Dictionary) -> bool: return o["uid"] == m["uid"])))


## Strom einer Gruppe Spiegel in diesem Grundriss.
func mirror_power(list: Array, m: Dictionary) -> int:
	return roundi((POWER + step_of(list, m)) * light(list, m))


## Erste Regel: Nur die Spiegel liefern Strom, dazu 2 die Sammelstation. Reicht er nicht, bleiben die neuesten Module dunkel.
## Dazu kommen in measure(): licht (Gruppe -> was light() sagt) und frei (so viel Strom braucht niemand).
func power(list: Array, staff: Dictionary, crew, out: Dictionary) -> void:
	super.power(list, staff, crew, out)
	out["licht"] = {}
	out["dark"] = []
	for m in list:
		if m["type"] != MIRROR:
			continue
		out["licht"][m["uid"]] = light(list, m)
		out["strom"] += mirror_power(list, m)
		var before := shaders(list, cell(m)).size()
		if before > 0:
			out["notes"][m["uid"]] = ["Im Schatten: %d Modul%s näher an der Sonne" % [before, "" if before == 1 else "e"]]
	var left: int = out["strom"]
	for m in list:
		var need: int = types[m["type"]]["need"]
		if not crew is Dictionary and staff.has(m["uid"]):
			need = maxi(0, need - crew.count_pick(staff[m["uid"]], "modul", "spar"))
		if need > left:
			out["dark"].append(m["uid"])
		else:
			left -= need
	out["frei"] = maxi(0, left)


## Zweite Regel wie überall, dazu macht ein Modul etwas aus dem Strom, der übrig ist. In measure() steht unter rest, was und wie
## viel: [Kennung, "wissen" oder "geld", Menge], [] wenn niemand da ist.
func yields(list: Array, staff: Dictionary, crew, out: Dictionary) -> void:
	super.yields(list, staff, crew, out)
	out["rest"] = []
	for type: String in SPARE:
		var able := list.filter(func(m: Dictionary) -> bool: return m["type"] == type and out["yield"][m["uid"]] > 0.0)
		if able.is_empty() or out["frei"] == 0:
			continue
		able.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return out["yield"][a["uid"]] > out["yield"][b["uid"]])
		var uid: String = able[0]["uid"]
		var what: String = SPARE[type][0]
		var more: float = SPARE[type][1] * out["frei"] * out["yield"][uid]
		out[what] += more
		out["rest"] = [uid, what, roundi(more)]
		out["notes"][uid].append("%d Strom übrig: +%d Wissen" % [out["frei"], roundi(more)] if what == "wissen" else "%d Strom übrig: +%d €" % [out["frei"], roundi(more)])
		return


## Dritte Regel: Hier verdreht sich nichts, dafür zählt der Schatten, siehe power().
func balance(_list: Array, _out: Dictionary) -> void:
	pass


# --- Spiegel aussetzen ------------------------------------------------------------------------------

## So viele Spiegel hat die nächste Gruppe.
func batch() -> int:
	return size_of(built().filter(func(m: Dictionary) -> bool: return m["type"] == MIRROR).size())


## So groß ist die Gruppe an dieser Stelle.
static func size_of(step: int) -> int:
	return BATCH * int(pow(GROWTH, mini(step, STEPS)))


## So viele heile Spiegel hat diese Gruppe. Eingezeichnete haben noch keine.
func mirrors_in(m: Dictionary) -> int:
	return roundi(size_of(step_of(modules, m)) * m.get("whole", 1.0)) if m["type"] == MIRROR and m["state"] == "gebaut" else 0


## Alle Spiegel des Schwarms.
func mirrors() -> int:
	return modules.reduce(func(sum: int, m: Dictionary) -> int: return sum + mirrors_in(m), 0)


## Wie nah das ist: 0 fern, 1 ganz nah. dist in Metern vom Mittelpunkt der Sonne.
static func closeness(dist: float) -> float:
	return clampf((RELEASE_FAR - dist) / (RELEASE_FAR - RELEASE_NEAR), 0.0, 1.0)


## Jemand hat ein Modul an der Sonne ausgesetzt, dist wie bei closeness(). whole ist der Anteil der Spiegel, der die Hitze
## überstanden hat. Gibt die Meldung zurück.
func release(c, player: int, uid: String, dist: float, whole := 1.0) -> String:
	var m := find(uid)
	if m.get("state", "") != "bereit":
		return ""
	if m["type"] == MIRROR:
		m["close"] = closeness(dist)
		m["whole"] = clampf(whole, 0.0, 1.0)
	c.log_events.append(["released", player, {"type": m["type"], "close": closeness(dist), "whole": whole, "week": c.week}])
	c.dock_module(player, uid)
	return "%d Spiegel ausgesetzt, zusammen sind es jetzt %d" % [mirrors_in(m), mirrors()] if m["type"] == MIRROR else "Ausgesetzt: %s" % m["name"]


# --- Eine Kette ohne Leute ----------------------------------------------------------------------------

## Diese Kette läuft gerade ohne Leute, "" solange keine.
func chain_alone() -> String:
	return free_chain if not finished.is_empty() else ""


## Leerer Text heißt: Ihr könnt für den nächsten Montag eine neue Wahl anmelden.
func ask_again_problem() -> String:
	if chain_alone() == "":
		return "Erst muss der Sonnenschwarm fertig sein"
	return "Am Montag sprecht ihr schon darüber" if rethink else ""


## Am nächsten Montag wählt ihr die Kette neu, bis dahin läuft die alte weiter. Leerer Text heißt: hat geklappt.
func ask_again() -> String:
	var problem := ask_again_problem()
	if problem == "":
		rethink = true
	return problem


## Ist der Schwarm fertig, fragt er, welche Kette ohne Leute läuft. Antworten sind die Namen der Waren.
func question(c) -> Dictionary:
	var out := super.question(c)
	if out.is_empty() and not finished.is_empty() and (free_chain == "" or rethink):
		return {"stage": CHAIN_STAGE, "options": Goods.KEYS, "rank": FOLLOW, "file": "swarm_chain"}
	return out


func answer(c, stage: String, choice: String, who: int) -> void:
	if stage == CHAIN_STAGE:
		free_chain = choice
		rethink = false
	else:
		super.answer(c, stage, choice, who)


# --- Projekt und Woche ------------------------------------------------------------------------------

func half() -> bool:
	return built().size() > HALF


func solve(c, choice: String) -> void:
	if choice == "geben":
		c.team.add_money(WINTER_PAY)
		c.team.crew.hires += 1
		lent = WINTER_WEEKS
	else:
		gifts += WINTER_GIFTS


func week(c, staff: Dictionary, lines_out: Array, made: Array) -> int:
	if modules.is_empty():
		return 0
	var out := 0
	if lent > 0:
		lent -= 1
		lines_out.append(["%s: Strom für den Winter auf der Erde" % name, 0])
		freight(c, lines_out)
	else:
		out = super.week(c, staff, lines_out, made)
	check_dilemma(c)
	return out


func summary() -> Array:
	var out := super.summary()
	if not out.is_empty():
		out[0] += ", %d Spiegel" % mirrors()
	return out


## Energie für den Sprung zu den Sternen, mehr mit einem großen Schwarm.
func ship_part(_c) -> Dictionary:
	return {} if finished.is_empty() else {"energie": SHIP_ENERGY + int(mirrors() >= SHIP_MIRRORS)}


func to_dict() -> Dictionary:
	return super.to_dict().merged({"lent": lent, "free_chain": free_chain, "rethink": rethink})


func from_dict(d: Dictionary) -> void:
	super.from_dict(d)
	lent = int(d.get("lent", 0))
	free_chain = d.get("free_chain", "")
	rethink = d.get("rethink", false)
