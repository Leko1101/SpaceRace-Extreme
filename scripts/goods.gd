extends RefCounted
## Waren: was es gibt, was sie wert sind, Verkauf und Transport. Ein Lager ist immer ein Dictionary Ware -> Anzahl.
## Zu Hause liegen sie in team.goods, auf dem Mond in base.goods, und was ein Schiff geladen hat, steht in campaign.aloft.
##
## Mit Geld und Wissen sind das die fünf Vorräte des Spiels. Mehr werden es nie, das ist eine Entscheidung der Spieler.
## Ein späteres Projekt macht eine Ware besser, statt eine neue einzuführen, siehe production/index.gd.
## c ist die Kampagne aus campaign.gd.

const Production = preload("res://scripts/production/index.gd")
const Fusion = preload("res://scripts/production/mars.gd")

const LIST := {
	"treibstoff": {"name": "Treibstoff", "price": 110},
	"bauteile": {"name": "Bauteile", "price": 120},
	"schmuck": {"name": "Schmuck", "price": 220},
}
const KEYS: Array[String] = ["treibstoff", "bauteile", "schmuck"]
const VALUABLE: Array[String] = ["schmuck", "bauteile", "treibstoff"]     # in dieser Reihenfolge wird geladen
const MASS := 0.05                  # Tonnen je Stück
const SALE := 3                     # so viele gehen auf einmal weg
const WANTED := 1.5                 # so viel mehr bringt die gefragte Ware der Woche
const INES := 1.4                   # so viel mehr holt Ines heraus

const CARRY := 8                    # so viele passen in ein Schiff
const PICKUPS := 2                  # so oft müsst ihr sie selbst holen, danach fliegt die Mondfähre
const FERRY_COST := 300             # je Fähre und Woche
const FERRY_LOAD := 6               # so viele bringt sie mit


# --- Lager ---------------------------------------------------------------------

static func count(pile: Dictionary) -> int:
	return pile.values().reduce(func(a: int, b: int) -> int: return a + b, 0)


static func put(pile: Dictionary, what: Dictionary) -> void:
	for g in what:
		pile[g] += int(what[g])


## Nimmt bis zu so viele Waren vom Stapel, das Wertvollste zuerst.
static func take(pile: Dictionary, limit: int) -> Dictionary:
	var out := {}
	for g in VALUABLE:
		var n: int = mini(pile[g], limit)
		if n > 0:
			out[g] = n
			pile[g] -= n
			limit -= n
	return out


## „3 Bauteile, 1 Schmuck“, leer ohne Waren. Mit chains aus production/index.gd heißen sie so, wie eure Projekte sie gerade machen.
static func text(what: Dictionary, chains := {}) -> String:
	return ", ".join(what.keys().filter(func(g: String) -> bool: return what[g] > 0).map(func(g: String) -> String: return "%d %s" % [what[g], chains.get(g, LIST[g])["name"]]))


## Mit Waren handelt ihr, sobald es eine Mondbasis gibt oder etwas auf Lager liegt.
static func trade(c) -> bool:
	return c.Parts.moon and (c.team.base.open() or count(c.team.goods) > 0)


# --- Verkauf -------------------------------------------------------------------

## Diese Ware ist in dieser Woche besonders gefragt.
static func wanted(c) -> String:
	return KEYS[absi(hash([c.seed_value, "gefragt", c.week])) % KEYS.size()]


static func price(c, good: String) -> int:
	var better: float = Production.chains(c)[good]["price"]
	return int(LIST[good]["price"] * (WANTED if good == wanted(c) else 1.0) * better * (INES if "ines" in c.team.crew.members else 1.0) / 5.0) * 5


## Verkauft bis zu SALE Stück. Gibt das Geld zurück, 0 wenn nichts da ist.
static func sell(c, player: int, good: String) -> int:
	var n := mini(SALE, c.team.goods[good])
	var money := n * price(c, good)
	if n == 0:
		return 0
	c.team.goods[good] -= n
	Fusion.trim(c.team)
	c.team.add_money(money)
	c.news.append([1 - player, "Spieler %d hat verkauft: %d %s" % [player + 1, n, Production.chains(c)[good]["name"]]])
	c.log_events.append(["sell", player, {"good": good, "count": n, "money": money, "week": c.week}])
	return money


# --- Transport vom Mond ---------------------------------------------------------

## Belädt ein Schiff an der Basis. Gibt zurück, was an Bord kommt. tank heißt: Ein Treibstoff davon füllt gleich die Tanks.
static func load_ship(c, player: int, room: int, tank: bool) -> Dictionary:
	var pile: Dictionary = c.team.base.goods
	var out := {"fuel": tank and pile["treibstoff"] > 0}
	if out["fuel"]:
		pile["treibstoff"] -= 1
	out["goods"] = take(pile, room)
	if not c.aloft[player].is_empty():
		var held: Dictionary = c.aloft[player].get_or_add("goods", {})
		for g in out["goods"]:
			held[g] = held.get(g, 0) + out["goods"][g]
	return out


## Waren sind auf der Erde oder an der Station angekommen. Gibt die Meldung zurück.
static func bring_home(c, player: int, what: Dictionary) -> String:
	var said := text(what, Production.chains(c))
	put(c.team.goods, what)
	c.aloft[player].erase("goods")
	c.team.base.pickups += 1
	c.week_log.append([player, "Waren geholt: %s" % said])
	c.news.append([1 - player, "Spieler %d bringt vom Mond: %s" % [player + 1, said]])
	if c.team.base.pickups == PICKUPS:
		c.news.append([-1, "Zweimal Waren geholt: Ab jetzt kann eine Mondfähre fliegen, ihr richtet sie im Basislager ein"])
	c.log_events.append(["pickup", player, {"goods": what, "week": c.week}])
	return "Abgeliefert: %s" % said


## Die Waren stehen noch auf dem Mond, etwa weil der Flug dort endete.
static func give_back(c, player: int, what: Dictionary) -> void:
	put(c.team.base.goods, what)
	c.aloft[player].erase("goods")


## Der Stapel auf dem Mond, wie er in den Spielstand gehört: samt allem, was gerade in Schiffen unterwegs ist.
## Laufende Flüge werden nicht gespeichert, sonst wäre ihre Ladung nach dem Laden weg.
static func moon_pile(c) -> Dictionary:
	var out: Dictionary = c.team.base.goods.duplicate()
	for flight in c.aloft:
		put(out, flight.get("goods", {}))
	return out


## Die Fähren holen am Wochenende ab, solange etwas da liegt und das Konto reicht.
static func ferry(c, lines: Array, made: Array) -> void:
	var base = c.team.base
	base.lines_fit()
	var spare: int = c.spare_money(lines)
	for i in base.lines:
		if count(base.goods) == 0:
			break
		if spare < FERRY_COST:
			lines.append(["Mondfähre wartet: zu wenig Geld", 0])
			break
		spare -= FERRY_COST
		lines.append(["Mondfähre", -FERRY_COST])
		var cargo := take(base.goods, FERRY_LOAD)
		put(c.team.goods, cargo)
		made.append(["Mit der Mondfähre angekommen", text(cargo, Production.chains(c))])
