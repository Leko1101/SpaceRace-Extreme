extends RefCounted
## Spielregeln einer Runde: zwölf Wochen, ein Kalender, ein Konto.
##
## Jeder hat drei Starts je Woche. Jeder Start, egal von wem, rückt den gemeinsamen Kalender einen Tag weiter.
## Flüge laufen nebeneinander in ihrer eigenen Zeit und wirken auf die Welt, sobald sie ankommen.
## "time" ist die Weltzeit in Sekunden: Jeder Flug beginnt dort und schiebt sie bei der Landung vor.

const Parts = preload("res://scripts/parts.gd")
const Market = preload("res://scripts/market.gd")
const Team = preload("res://scripts/team.gd")
const Progress = preload("res://scripts/progress.gd")
const Advisor = preload("res://scripts/advisor.gd")
const Station = preload("res://scripts/station.gd")
const Base = preload("res://scripts/base.gd")
const Crew = preload("res://scripts/crew.gd")

const WEEKS := 12                   # so lange dauert eine Runde
const STARTS := 3                   # Starts je Person und Woche
const RULES := 12                   # Stand der Regeln im Spielstand, 11 = Etappe 3 ohne Mondbasis
const TAKE := 4                     # so viele Wochenaufträge nimmt das Team höchstens an
const STORY_PAY := 0.75             # Löhne für ein gemeinsames Konto, abgestimmt mit tests/wirtschaft.gd
const WEEKLY_PAY := 0.6
const COMFORT_G := 4.0              # ab hier wird es Touristen ungemütlich
const DELIVERY := 2                 # so viele Bauteile bringt eine Fracht zur Station
const SALE := 3                     # so viele Waren gehen auf einmal weg
const DAY := 3600.0                 # ein Kalendertag in Sekunden Flugzeit
const DAYS: Array[String] = ["Mo", "Di", "Mi", "Do", "Fr", "Sa", "So"]
const DAY_NAMES: Array[String] = ["Montag", "Dienstag", "Mittwoch", "Donnerstag", "Freitag", "Samstag", "Sonntag"]

const EVENTS := {
	"sturm": {"name": "Sturm", "short": "fällt aus", "desc": "Keine Starts, der Kalender springt über diesen Tag."},
	"messe": {"name": "Messe", "short": "+50 % Geld", "desc": "Aufträge bringen 50 % mehr Geld, wenn ihr an diesem Tag startet."},
	"rabatt": {"name": "Rabatt", "short": "Labor -25 %", "desc": "Alles im Labor ist 25 % günstiger, solange dieser Tag ist."},
	"forschung": {"name": "Forschung", "short": "2x Wissen", "desc": "Aufträge bringen doppelt Wissen, wenn ihr an diesem Tag startet."},
}

## type: alt, measure, speed, space, orbit, sat, dock, soi, land, spot, tour, net, rescue, salvage. ret = danach sicher auf der Erde landen.
const STORY := [
	{"id": "s_weather", "type": "measure", "name": "Wetterdaten", "lo": 2000.0, "hi": 4000.0, "body": 0, "money": 80, "wissen": 8, "req": []},
	{"id": "s_back", "type": "alt", "name": "Heil zurück", "alt": 3000.0, "ret": true, "money": 110, "wissen": 0, "req": []},
	{"id": "s_high", "type": "measure", "name": "Höhenluft", "lo": 12000.0, "hi": 18000.0, "body": 0, "money": 140, "wissen": 15, "req": []},
	{"id": "s_space", "type": "alt", "name": "Bis in den Weltraum", "alt": 20000.0, "money": 180, "wissen": 0, "req": []},
	{"id": "s_crew", "type": "alt", "name": "Weltraumtourist", "alt": 20000.0, "ret": true, "money": 230, "wissen": 10, "req": ["s_space"]},
	{"id": "s_zero", "type": "space", "name": "Schwerelosigkeit", "secs": 120.0, "ret": true, "money": 260, "wissen": 25, "req": ["s_space"]},
	{"id": "s_orbit", "type": "orbit", "name": "Erster Orbit", "money": 500, "wissen": 20, "req": ["s_space"]},
	{"id": "s_oret", "type": "orbit", "name": "Einmal rum und zurück", "ret": true, "money": 500, "wissen": 25, "req": ["s_orbit"]},
	{"id": "s_sat", "type": "sat", "name": "Funksatellit", "lo": 25000.0, "hi": 90000.0, "body": 0, "money": 500, "wissen": 10, "req": ["s_orbit"]},
	{"id": "s_station", "type": "dock", "name": "Nachschub für die Station", "target": "station", "money": 720, "wissen": 40, "req": ["s_orbit"]},
	{"id": "s_sat2", "type": "sat", "name": "Navigationssatellit", "lo": 300000.0, "hi": 450000.0, "body": 0, "money": 940, "wissen": 20, "req": ["s_sat"]},
	{"id": "s_wreck", "type": "dock", "name": "Das alte Wrack", "target": "wrack", "money": 830, "wissen": 40, "req": ["s_orbit"]},
	{"id": "s_net", "type": "net", "name": "Satellitennetz", "count": 3, "money": 830, "wissen": 25, "req": ["s_sat"]},
	{"id": "s_rescue", "type": "rescue", "name": "Rettungsmission", "ret": true, "money": 1270, "wissen": 40, "req": ["s_station"]},
	{"id": "s_salvage", "type": "salvage", "name": "Schrottsammler", "ret": true, "money": 830, "wissen": 40, "req": ["s_wreck"]},
	{"id": "s_flyby", "type": "measure", "name": "Mondvorbeiflug", "lo": 0.0, "hi": 60000.0, "body": 1, "money": 1000, "wissen": 60, "req": ["s_orbit"]},
	{"id": "s_mret", "type": "soi", "name": "Zum Mond und zurück", "ret": true, "money": 1160, "wissen": 50, "req": ["s_flyby"]},
	{"id": "s_msat", "type": "sat", "name": "Mondsatellit", "lo": 1000.0, "hi": 160000.0, "body": 1, "money": 1430, "wissen": 40, "req": ["s_flyby"]},
	{"id": "s_probe", "type": "land", "name": "Landeprobe", "money": 1500, "wissen": 50, "req": ["s_flyby"]},
	{"id": "moon", "type": "land", "name": "MONDLANDUNG", "money": 4000, "wissen": 120, "req": ["s_probe"]},
]

## Schwere Aufträge bringen zusätzlich ein Spezialteil: Auftrag -> [Seltenheit, mögliche Teile]
## Landebeine und Luna fehlen, sonst ersparen sie die teuerste Forschung.
const STORY_ITEMS := {
	"s_zero": [1, ["tank_m", "messgeraet", "booster"]],
	"s_oret": [1, ["merkur", "tank_m", "schirm"]],
	"s_wreck": [2, ["merkur", "tank_l", "satellit"]],
	"s_sat2": [2, ["satellit", "tank_m", "merkur"]],
	"s_rescue": [2, ["merkur", "hitzeschild", "schirm"]],
	"s_salvage": [2, ["titan", "seitentank", "tank_xl"]],
	"s_flyby": [2, ["seitentank", "tank_l", "hitzeschild"]],
	"s_mret": [3, ["tank_m", "tank_l", "seitentank"]],
	"s_msat": [3, ["seitentank", "titan", "tank_l"]],
}

var team := Team.new()              # Konto, Forschung, Teile und Satelliten des Teams
var progs: Array[Progress] = [Progress.new(team), Progress.new(team)]
var week := 1
var used: Array[int] = [0, 0]       # Starts dieser Woche je Spieler
var ready: Array[bool] = [false, false]   # will die Woche beenden, obwohl noch Starts übrig sind
var time := 0.0                     # Weltzeit in Sekunden
var aloft: Array = [{}, {}]         # laufender Flug je Spieler: {"day", "start", "items", "claims"}
var plan := {}                      # Besprechung am Montag: stage (leute, signal, projekt, basis, ort, planung, fertig), ready, turns (wer noch jemanden aussucht), votes
var over := false                   # die zwölf Wochen sind vorbei
var contracts: Array = []
var events := {}                    # Tag seit Spielbeginn -> Ereignis
var offers: Array = []              # Angebote dieser Woche: {"item", "price", "sold"}
var lost_uniques: Array = []        # verlorene Einzelstücke kommen wieder auf den Markt
var week_log: Array = []            # was diese Woche gelang: [Spieler, Text]
var chronicle: Array = []           # erreichte Meilensteine: [Woche, Spieler, Name]
var seed_value := 0
var news: Array = []                # [Spieler (-1 = beide), Text], wird von main abgeholt
var log_events: Array = []          # für die Playtest-Aufzeichnung


func _init(new_seed := 0) -> void:
	seed_value = new_seed if new_seed != 0 else randi()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value, "story"])
	for s in STORY:
		var c := _open(s)
		c["money"] = int(c["money"] * STORY_PAY / 10.0) * 10
		if STORY_ITEMS.has(c["id"]):
			_add_item(c, STORY_ITEMS[c["id"]], rng)
		contracts.append(c)
	_plan_week()


## done ist die Woche, in der ein Auftrag gelang (0 = offen), by der Spieler. Meilensteine haben expires 0.
## Wochenaufträge zählen nur, wenn das Team sie am Montag angenommen hat (taken).
func _open(base: Dictionary) -> Dictionary:
	var c := base.duplicate()
	c["done"] = 0
	c["by"] = -1
	c["taken"] = false
	c["expires"] = base.get("expires", 0)
	return c


func _add_item(c: Dictionary, spec: Array, rng: RandomNumberGenerator) -> void:
	var pool: Array = spec[1]
	c["item"] = Market.make_item("c_" + c["id"], pool[rng.randi_range(0, pool.size() - 1)], spec[0], rng)


# --- Kalender ----------------------------------------------------------------

## Der heutige Kalendertag, gezählt seit Spielbeginn. Sturmtage überspringt der Kalender.
func day() -> int:
	var first := (week - 1) * 7
	var left := used[0] + used[1]
	for d in 7:
		if events.get(first + d, "") == "sturm":
			continue
		if left == 0:
			return first + d
		left -= 1
	return first + 6


func event_at(at: float) -> String:
	return events.get(int(floorf(at + 0.0001)), "")


static func date_text(at: float) -> String:
	var d := int(floorf(at + 0.0001))
	var minutes := int((at - d) * 1440.0)
	return "%s %02d:%02d" % [DAYS[posmod(d, 7)], maxi(minutes, 0) / 60, maxi(minutes, 0) % 60]


static func day_name(at: float) -> String:
	return DAY_NAMES[posmod(int(floorf(at + 0.0001)), 7)]


func is_monday() -> bool:
	return posmod(day(), 7) == 0


func weeks_left() -> int:
	return WEEKS - week


func starts_left(player: int) -> int:
	return 0 if ready[player] else STARTS - used[player]


## Hat diese Woche nichts mehr vor. Weitere Flüge sind Übung.
func is_waiting(player: int) -> bool:
	return starts_left(player) <= 0 and aloft[player].is_empty()


## Ein Start beginnt zur Weltzeit, frühestens am Morgen des heutigen Tages.
func launch(player: int, items: Array) -> void:
	var today := day()
	time = maxf(time, today * DAY)
	aloft[player] = {"day": today, "start": time, "items": items, "claims": []}
	used[player] += 1


## Beansprucht etwas in der Welt, das es nur einmal gibt, etwa den Gestrandeten oder einen Andockplatz.
## Wer zuerst da ist, bekommt es, bis er landet oder es freigibt. Der andere bekommt false.
func claim(player: int, what: String) -> bool:
	if aloft[1 - player].get("claims", []).has(what):
		return false
	# schon zu Hause abgeliefert, während der andere noch unterwegs war
	if what == "notruf" and not open_contracts().any(func(c: Dictionary) -> bool: return c["type"] == "rescue"):
		return false
	if aloft[player].is_empty():
		return true
	if not what in aloft[player]["claims"]:
		aloft[player]["claims"].append(what)
	return true


func release(player: int, what: String) -> void:
	aloft[player].get("claims", []).erase(what)


## Wer etwas gerade beansprucht, -1 wenn es frei ist.
func claimed_by(what: String) -> int:
	for i in 2:
		if what in aloft[i].get("claims", []):
			return i
	return -1


func land(player: int, seconds: float) -> void:
	if aloft[player].is_empty():
		return
	time = maxf(time, aloft[player]["start"] + seconds)
	aloft[player] = {}


## Meldet jemanden für diese Woche fertig oder nimmt das zurück. Wer keine Starts mehr hat, ist es ohnehin.
func set_ready(player: int, on: bool) -> void:
	ready[player] = on


func week_finished() -> bool:
	return is_waiting(0) and is_waiting(1)


func grant() -> int:
	return 300 + 60 * week


## Schließt die Woche ab und gibt den Bericht zurück. Nach der letzten Woche ist die Runde vorbei.
func next_week() -> Dictionary:
	var lines: Array = [["Förderung", grant()]]
	if team.sats > 0:
		var linked := team.sats_in_net()
		lines.append(["Satelliten (%d%s)" % [team.sats, ", %d im Netz" % linked if linked > 0 else ""], team.weekly_sat_income()])
	var made: Array = []
	var science := _station_week(lines) + _base_week(lines, made)
	var total := 0
	for l in lines:
		total += l[1]
	team.add_money(total)
	team.wissen += science
	log_events.append(["week_income", -1, {"week": week, "money": total, "wissen": science}])
	var missed: Array = []
	for c in taken() + extras():
		if c["done"] == 0:
			missed.append(c["name"])
			log_events.append(["contract_missed", -1, {"id": c["id"], "type": c["type"], "week": week}])
	var report := {"week": week, "lines": lines, "total": total, "wissen": science, "goods": made, "done": week_log, "missed": missed, "flights": used.duplicate()}
	week_log = []
	used = [0, 0] as Array[int]
	ready = [false, false] as Array[bool]
	if week >= WEEKS:
		over = true
		plan["stage"] = "fertig"
		return report
	week += 1
	time = maxf(time, (week - 1) * 7 * DAY)
	_plan_week()
	return report


## Kauft ein Angebot für das Team. Leerer Text heißt: hat geklappt.
func buy_offer(player: int, index: int) -> String:
	var o: Dictionary = offers[index]
	if o["sold"] >= 0:
		return "Das Teil habt ihr schon"
	if team.money < o["price"]:
		return "Nicht genug Geld"
	team.money -= o["price"]
	o["sold"] = player
	_give_item(player, o["item"])
	news.append([1 - player, "Spieler %d hat gekauft: %s" % [player + 1, o["item"]["name"]]])
	log_events.append(["market", player, {"item": o["item"]["name"], "tier": o["item"]["tier"], "price": o["price"], "week": week}])
	return ""


## Fliegt dieses Spezialteil gerade mit? Jedes gibt es nur einmal, beide dürfen es einplanen.
func item_aloft(uid: String) -> int:
	for i in 2:
		if uid in aloft[i].get("items", []):
			return i
	return -1


## Leerer Text heißt: startklar.
func launch_problem(player: int) -> String:
	var p := progs[player]
	var problem := p.launch_problem()
	if problem == "" and not is_waiting(player):
		for id in p.stack:
			if (team.items.has(id) or team.is_module(id)) and item_aloft(id) == 1 - player:
				return "%s fliegt gerade mit Spieler %d" % [Parts.part(id)["name"], 2 - player]
	return problem


func lose_item(uid: String) -> void:
	for p in progs:
		p.drop_item(uid)
	team.items.erase(uid)


## Was nach dem Flug aus den Spezialteilen wird. Gibt Zeilen für die Abrechnung zurück.
func settle_items(player: int, flown: Array, aboard: Array, safe: bool) -> Array:
	var lines: Array = []
	for uid in flown:
		if not team.items.has(uid) or (safe and uid in aboard):
			continue
		var data := Parts.part(uid)
		var found: bool = randf() < data.get("recover", 0.0)
		lines.append([data["name"], "geborgen!" if found else "verloren"])
		log_events.append(["item_lost" if not found else "item_recovered", player, {"item": data["name"], "tier": data["tier"]}])
		if not found:
			lose_item(uid)
			if data.has("unique"):
				lost_uniques.append(data["unique"])
				news.append([-1, "%s ist verschollen und taucht bald wieder auf dem Markt auf" % data["name"]])
	return lines


## Angebote einer Woche. Ab Woche 4 kommt alle zwei Wochen ein Einzelstück, verlorene sofort.
func upcoming(w: int) -> Array:
	var unique := ""
	if not lost_uniques.is_empty():
		unique = lost_uniques[0]
	elif w >= 4 and w % 2 == 0:
		var keys: Array = Market.UNIQUES.keys()
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([seed_value, "einzel"])
		for i in range(keys.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var k: String = keys[i]
			keys[i] = keys[j]
			keys[j] = k
		for i in keys.size():
			var key: String = keys[((w - 4) / 2 + i) % keys.size()]
			if not team.items.has("q_" + key):
				unique = key
				break
	return Market.offers_for(w, seed_value, unique)


func _plan_week() -> void:
	offers = upcoming(week)
	lost_uniques.erase(offers[-1]["item"].get("unique", ""))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value, week])
	var first_day := (week - 1) * 7
	var kinds := ["messe", "rabatt", "forschung", "sturm"]
	for i in (1 if week == 1 else 2):
		var kind: String = kinds.pop_at(rng.randi_range(0, kinds.size() - 1))
		var day := first_day + rng.randi_range(1, 6)
		while events.has(day):
			day = first_day + rng.randi_range(1, 6)
		events[day] = kind
	contracts = contracts.filter(func(c: Dictionary) -> bool: return c["expires"] == 0)
	var tiers := ["low", "mid", "mid", "mid", "high", "high"]
	if week == 1:
		tiers = ["easy", "easy", "easy", "low", "low"]
	elif week == 2:
		tiers = ["easy", "low", "low", "low", "mid", "mid"]
	elif week <= 4:
		tiers = ["low", "low", "mid", "mid", "mid", "high"]
	var kinds_used: Array = []
	var fresh: Array = []
	for i in tiers.size():
		fresh.append(_make_weekly(rng, tiers[i], kinds_used, i))
	# Mindestens vier Aufträge sollen mit der Technik des Teams machbar sein.
	for i in range(fresh.size() - 1, -1, -1):
		if _doable(fresh) >= TAKE or kinds_used.count("e_measure") + kinds_used.count("e_ret") + kinds_used.count("e_speed") + kinds_used.count("e_tour") + kinds_used.count("e_spot") >= 5:
			break
		if Advisor.missing(team, fresh[i]) != "":
			fresh[i] = _make_weekly(rng, "easy", kinds_used, i)
	fresh.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["money"] < b["money"])
	contracts.append_array(fresh)
	plan = {"ready": [false, false], "turns": [], "votes": ["", ""]}
	if team.crew.members.is_empty():
		plan["turns"] = range(Crew.TEAM).map(func(i: int) -> int: return i % 2)
	elif team.crew.hires > 0 and not team.crew.leftover().is_empty():
		plan["turns"] = [week % 2]
	_next_stage()


## Was die Besprechung als Nächstes braucht: Leute aussuchen, ein Bauprojekt wählen, dann die Aufträge.
## Nach dem ersten Stationsprojekt folgt die Mondbasis. Solange dort gebaut wird, ruht die Station.
func _next_stage() -> void:
	plan["votes"] = ["", ""]
	var free: bool = team.station.project.is_empty() and team.base.project.is_empty()
	if not plan["turns"].is_empty():
		plan["stage"] = "leute"
	elif team.base.signal_state == "wartet":
		plan["stage"] = "signal"
	elif Parts.moon and free and team.base.site == "" and not team.station.finished.is_empty():
		plan["stage"] = "ort" if plan.get("kind", "") != "" else "basis"
	elif free and find("s_orbit").get("done", 0) > 0:
		plan["stage"] = "projekt"
	else:
		plan["stage"] = "planung"


## Wer dran ist, holt jemanden in die Besatzung.
func hire(player: int, id: String) -> bool:
	if plan["stage"] != "leute" or plan["turns"][0] != player or not id in team.crew.leftover():
		return false
	var first: bool = week == 1 and team.crew.members.size() < 2
	team.crew.join(id)
	if first and id != "rosa":
		team.crew.assign(id, "flug%d" % player, team.station)
	plan["turns"].pop_front()
	if week > 1 and team.crew.hires > 0:
		team.crew.hires = maxi(0, team.crew.hires - 1)
	log_events.append(["hire", player, {"id": id, "week": week}])
	_next_stage()
	return true


## Wer dieses Projekt leitet, hat bei Uneinigkeit das letzte Wort. Das wechselt mit jedem Projekt.
func lead() -> int:
	return (team.station.finished.size() + team.base.finished.size()) % 2


## Worüber gerade abgestimmt wird, [] wenn über nichts.
func choices() -> Array:
	match plan["stage"]:
		"projekt", "basis": return Station.KINDS
		"ort": return Base.SITE_KEYS
		"signal": return Base.SIGNAL_KEYS
	return []


## Stimme für eine Richtung, nochmal drücken nimmt sie zurück. Haben beide gestimmt, steht die Entscheidung.
func vote(player: int, what: String) -> bool:
	if not what in choices():
		return false
	plan["votes"][player] = "" if plan["votes"][player] == what else what
	if "" in plan["votes"]:
		return false
	var choice: String = plan["votes"][lead()]
	log_events.append([plan["stage"], lead(), {"kind": choice, "votes": plan["votes"].duplicate(), "week": week}])
	match plan["stage"]:
		"projekt": team.station.project = {"kind": choice, "lead": lead(), "week": week}
		"basis": plan["kind"] = choice
		"ort":
			team.base.found(choice, plan["kind"], lead(), week)
			if plan["kind"] == "menschen" and not team.crew.leftover().is_empty():
				plan["turns"] = [lead()]
			plan.erase("kind")
		"signal": _answer_signal(choice)
	_next_stage()
	return true


## Das Signal von der Rückseite: hinfliegen bringt Wissen und ein Teil, weiterbauen schenkt zwei Module.
func _answer_signal(choice: String) -> void:
	team.base.signal_state = choice
	if choice == "bauen":
		team.base.gifts = 2
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value, "signal"])
	var c := {"id": "signal", "type": "signal", "name": "Das Signal", "body": 1, "hi": 15000.0, "money": 300, "wissen": 80, "req": [], "expires": week, "extra": true}
	_add_item(c, [3, ["merkur", "tank_l", "tank_m"]], rng)
	c = _open(c)
	c["taken"] = true
	contracts.append(c)


## Trifft alle offenen Entscheidungen der Besprechung selbst, für Tests und Bots.
func decide(kind := "forschung", site := "ebene", answer := "bauen") -> void:
	while plan["stage"] not in ["planung", "fertig"]:
		if plan["stage"] == "leute":
			hire(plan["turns"][0], team.crew.leftover()[0])
			continue
		var what: String = {"ort": site, "signal": answer}.get(plan["stage"], kind)
		for i in 2:
			vote(i, what)


func _doable(list: Array) -> int:
	return list.filter(func(c: Dictionary) -> bool: return Advisor.missing(team, c) == "").size()


func _make_weekly(rng: RandomNumberGenerator, tier: String, used: Array, i: int) -> Dictionary:
	var c := _weekly(rng, tier, used)
	c["id"] = "w%d_%d" % [week, i]
	c["expires"] = week
	c["req"] = []
	c["money"] = int(c["money"] * WEEKLY_PAY * (1.0 + 0.08 * (week - 1)) / 10.0) * 10
	if tier == "mid" and rng.randf() < 0.35:
		_add_item(c, [1, Market.POOLS[1]], rng)
	elif tier == "high" and rng.randf() < 0.6:
		_add_item(c, [2, Market.POOLS[2]], rng)
	return _open(c)


# --- Besprechung am Montag ---------------------------------------------------------

## Die Tafel am Montag, ohne Sonderaufträge wie das Signal.
func weekly() -> Array:
	return contracts.filter(func(c: Dictionary) -> bool: return c["expires"] > 0 and not c.get("extra", false))


func extras() -> Array:
	return contracts.filter(func(c: Dictionary) -> bool: return c.get("extra", false))


func taken() -> Array:
	return weekly().filter(func(c: Dictionary) -> bool: return c["taken"])


## Nimmt einen Wochenauftrag an oder legt ihn zurück. Danach müssen beide neu zustimmen.
func toggle(player: int, id: String) -> bool:
	var c := find(id)
	if plan["stage"] != "planung" or c.is_empty() or c["expires"] == 0 or not c["taken"] and taken().size() >= TAKE:
		return false
	c["taken"] = not c["taken"]
	plan["ready"] = [false, false]
	log_events.append(["pick" if c["taken"] else "unpick", player, {"id": id, "type": c["type"], "week": week}])
	return true


## Stimmt dem Plan zu oder zieht die Zustimmung zurück. Stimmen beide zu, beginnt die Woche.
func agree(player: int) -> bool:
	if plan["stage"] != "planung":
		return plan["stage"] == "fertig"
	plan["ready"][player] = not plan["ready"][player]
	if plan["ready"][0] and plan["ready"][1]:
		plan["stage"] = "fertig"
	return plan["stage"] == "fertig"


static func place(pos: float) -> String:
	return "%s %s der Rampe" % [km(absf(pos)), "rechts" if pos > 0.0 else "links"]


func _weekly(rng: RandomNumberGenerator, tier: String, used: Array) -> Dictionary:
	var options: Array = {
		"easy": ["e_measure", "e_ret", "e_speed", "e_tour", "e_spot"],
		"low": ["measure", "ret", "speed", "measure2", "spot", "tour"],
		"mid": ["space", "sat", "ret2", "sat2", "tour2"],
		"high": ["station", "wrack", "deep", "moon", "rescue", "salvage"],
	}[tier].filter(func(k: String) -> bool: return not (k in used))
	var kind: String = options[rng.randi_range(0, options.size() - 1)]
	used.append(kind)
	match kind:
		"e_measure":
			var lo := rng.randi_range(2, 5) * 500.0
			return {"type": "measure", "name": "Bodennebel messen", "lo": lo, "hi": lo + 1000.0, "body": 0, "money": 90, "wissen": 6}
		"e_ret":
			return {"type": "alt", "name": "Kleiner Hüpfer", "alt": rng.randi_range(3, 5) * 500.0, "ret": true, "money": 130, "wissen": 3}
		"e_speed":
			return {"type": "speed", "name": "Bremsentest", "v": rng.randi_range(15, 18) * 10.0, "money": 100, "wissen": 5}
		"e_tour":
			return {"type": "tour", "name": "Rundflug", "alt": rng.randi_range(3, 5) * 500.0, "ret": true, "money": 150, "wissen": 2}
		"e_spot":
			return {"type": "spot", "name": "Vor der Haustür", "pos": rng.randi_range(2, 4) * 500.0 * (1.0 if rng.randf() < 0.5 else -1.0), "radius": 1000.0, "money": 140, "wissen": 4}
		"measure", "measure2":
			var lo := rng.randi_range(2, 6) * 1000.0 if kind == "measure" else rng.randi_range(8, 16) * 1000.0
			return {"type": "measure", "name": "Luftprobe", "lo": lo, "hi": lo + 1500.0, "body": 0, "money": 90 + int(lo / 100.0), "wissen": 6 + int(lo / 2000.0)}
		"ret":
			var alt := rng.randi_range(4, 14) * 1000.0
			return {"type": "alt", "name": "Kapseltest", "alt": alt, "ret": true, "money": 130 + int(alt / 80.0), "wissen": 2}
		"speed":
			var v := rng.randi_range(6, 9) * 50.0
			return {"type": "speed", "name": "Tempotest", "v": v, "money": int(v * 0.6), "wissen": 4}
		"spot":
			var pos := rng.randi_range(4, 12) * 1000.0 * (1.0 if rng.randf() < 0.5 else -1.0)
			return {"type": "spot", "name": "Punktlandung", "pos": pos, "radius": 1000.0, "money": 180 + int(absf(pos) / 80.0), "wissen": 5}
		"tour", "tour2":
			var alt := rng.randi_range(5, 12) * 1000.0 if kind == "tour" else rng.randi_range(25, 60) * 1000.0
			return {"type": "tour", "name": "Touristenflug", "alt": alt, "ret": true, "money": 180 + int(alt / 120.0), "wissen": 2}
		"space":
			var secs := rng.randi_range(3, 8) * 60.0
			return {"type": "space", "name": "Langzeitversuch", "secs": secs, "ret": true, "money": 350 + int(secs * 0.6), "wissen": 15}
		"ret2":
			var alt := rng.randi_range(4, 12) * 10000.0
			return {"type": "alt", "name": "Hoch hinaus", "alt": alt, "ret": true, "money": 380 + int(alt / 400.0), "wissen": 8}
		"sat", "sat2":
			var lo := rng.randi_range(3, 12) * 10000.0 if kind == "sat" else rng.randi_range(15, 50) * 10000.0
			return {"type": "sat", "name": "Kundensatellit", "lo": lo, "hi": lo * 1.4 + 20000.0, "body": 0, "money": 700 + int(lo / 600.0), "wissen": 5}
		"station":
			return {"type": "dock", "name": "Stationsnachschub", "target": "station", "money": 1100, "wissen": 20}
		"wrack":
			return {"type": "dock", "name": "Wrack-Inspektion", "target": "wrack", "money": 1100, "wissen": 25}
		"rescue":
			return {"type": "rescue", "name": "Notruf aus dem All", "ret": true, "money": 1700, "wissen": 20}
		"salvage":
			return {"type": "salvage", "name": "Trümmer bergen", "ret": true, "money": 1300, "wissen": 25}
		"deep":
			var lo := rng.randi_range(4, 8) * 100000.0
			return {"type": "measure", "name": "Tiefraummessung", "lo": lo, "hi": lo + 100000.0, "body": 0, "money": 900, "wissen": 25}
	return {"type": "measure", "name": "Mondaufnahmen", "lo": 0.0, "hi": 40000.0, "body": 1, "money": 1500, "wissen": 35}


# --- Aufträge ------------------------------------------------------------------

func find(id: String) -> Dictionary:
	for c in contracts:
		if c["id"] == id:
			return c
	return {}


func open_contracts() -> Array:
	return contracts.filter(is_open)


## Ob das Team den Auftrag jetzt erfüllen kann.
func is_open(c: Dictionary) -> bool:
	if c["done"] > 0:
		return false
	return c["taken"] if c["expires"] > 0 else open_steps(c).is_empty()


## Was vor diesem Meilenstein noch fehlt, als Namen.
func open_steps(c: Dictionary) -> Array:
	return c["req"].map(find).filter(func(r: Dictionary) -> bool: return r["done"] == 0).map(func(r: Dictionary) -> String: return r["name"])


static func describe(c: Dictionary) -> String:
	var s := ""
	match c["type"]:
		"alt": s = "Mindestens %s Höhe erreichen" % km(c["alt"])
		"measure":
			if c["body"] == 1:
				s = "Messgerät unter %s über dem Mond" % km(c["hi"])
			else:
				s = "Messgerät zwischen %s und %s" % [km(c["lo"]), km(c["hi"])]
		"speed": s = "%d m/s unter 10 km Höhe erreichen" % int(c["v"])
		"space": s = "Mit Messgerät %d s am Stück antriebslos im All (über 20 km)" % int(c["secs"])
		"orbit": s = "Stabiler Erdorbit, tiefster Punkt über 20 km"
		"sat": s = "Satellit aussetzen: %sorbit zwischen %s und %s" % ["Mond" if c["body"] == 1 else "Erd", km(c["lo"]), km(c["hi"])]
		"dock":
			s = "Fracht zur Raumstation (60 km)" if c["target"] == "station" else "Wrack im Orbit (120 km) besuchen"
			s += ": unter 2 km Abstand und 15 m/s"
		"spot": s = "Sicher landen: höchstens %s neben dem Punkt %s" % [km(c["radius"]), place(c["pos"])]
		"tour": s = "Mit Touristen auf %s. Über %.0f g gibt es weniger Geld" % [km(c["alt"]), COMFORT_G]
		"net": s = "%d Satelliten auf ähnlicher Höhe (höchstens 15 %% Unterschied). Ein Netz bringt 50 %% mehr Geld" % int(c["count"])
		"rescue": s = "Mit Großer Kapsel den Gestrandeten in 90 km Höhe abholen (unter 2 km und 15 m/s)"
		"salvage": s = "Mit Greifarm Bergungsgut vom Wrack holen (120 km, unter 2 km und 15 m/s). Eine Sonde reicht"
		"signal": s = "Unter %s über die Rückseite des Mondes fliegen, wo man die Erde nicht sieht. Nur diese Woche" % km(c["hi"])
		"soi": s = "Den Mond erreichen (für die Rückkehr brauchst du einen Hitzeschild)"
		"land": s = "Heil auf dem Mond aufsetzen, eine Sonde reicht" if c["id"] != "moon" else "Mit einer Kapsel sicher auf dem Mond landen, in einem eigenen Flug nach der Landeprobe"
	if c.get("ret", false):
		s += ", dann sicher auf der Erde landen"
	return s


static func km(m: float) -> String:
	return "%.1f km" % (m / 1000.0) if fmod(m, 1000.0) > 0.5 else "%d km" % int(m / 1000.0)


## Lohn, wenn der Flug an diesem Kalendertag startet: [Geld, Wissen]
func reward(c: Dictionary, at: float, bonus := 0.0) -> Array:
	var money: float = c["money"] * (1.0 + bonus) * (1.0 + 0.1 * team.level("sponsoren"))
	var science: int = c["wissen"]
	match event_at(at):
		"messe": money *= 1.5
		"forschung": science *= 2
	return [int(money), science]


## Meldet einen erfüllten Auftrag und zahlt ihn sofort aus, at ist der Starttag. Wer zuerst ankommt, bekommt ihn.
## Gibt [Geld, Wissen, Spezialteil] zurück, [] wenn er nicht zählt.
func complete(player: int, id: String, at: float, bonus := 0.0, extra_science := 0.0) -> Array:
	var c := find(id)
	if c.is_empty() or not is_open(c):
		return []
	var pay := reward(c, at, bonus)
	pay[1] = roundi(pay[1] * (1.0 + extra_science))
	c["done"] = week
	c["by"] = player
	team.add_money(pay[0])
	team.wissen += pay[1]
	progs[player].stats["contracts"] += 1
	progs[player].stats["money"] += pay[0]
	week_log.append([player, c["name"]])
	if c["expires"] == 0:
		chronicle.append([week, player, c["name"]])
	var item_name := ""
	if c.has("item"):
		var item: Dictionary = c["item"].duplicate(true)
		_give_item(player, item)
		item_name = item["name"]
		news.append([-1, "Spezialteil erhalten: %s (%s)" % [item["name"], Market.TIERS[int(item["tier"])]]])
	news.append([1 - player, "Spieler %d schafft %s: +%d €" % [player + 1, c["name"], pay[0]]])
	if c["type"] == "rescue" and not team.crew.leftover().is_empty() and not team.crew.members.is_empty():
		var open := team.crew.leftover()
		var who: String = open[absi(hash([seed_value, "rettung", week])) % open.size()]
		team.crew.join(who)
		news.append([-1, "Gerettet: %s bleibt bei euch in der Besatzung!" % Crew.PEOPLE[who]["name"]])
		log_events.append(["hire", player, {"id": who, "week": week, "rescue": true}])
	log_events.append(["contract_done", player, {"id": id, "type": c["type"], "money": pay[0], "wissen": pay[1], "day": at, "week": week}])
	return [pay[0], pay[1], item_name]


# --- Station, Bergung, Schmiede ---------------------------------------------------

## Fracht ist angekommen. Gibt die Meldung zurück.
func deliver(player: int) -> String:
	team.goods["bauteile"] += DELIVERY
	progs[player].stats["docks"] += 1
	log_events.append(["station", player, {"bauteile": team.goods["bauteile"], "week": week}])
	if not Parts.moon:
		return "Fracht übergeben. Euer nächstes Modul kostet nur die Hälfte."
	return "Fracht übergeben: +%d Bauteile. Damit entstehen Module ohne Flug." % DELIVERY


## Ohne Mondbasis macht jede gelieferte Fracht ein Modul halb so teuer. Danach sind ihre Bauteile verbraucht.
func delivery_helps(uid := "") -> bool:
	return not Parts.moon and team.goods["bauteile"] >= DELIVERY and not (uid != "" and team.home(uid).find(uid)["again"])


## So viel kostet ein eingezeichnetes Modul gerade.
func module_price(uid: String) -> int:
	return int(team.home(uid).price(uid) * (0.5 if delivery_helps(uid) else 1.0))


## Leerer Text heißt: Dieses eingezeichnete Modul lässt sich jetzt als Fracht bauen.
func build_problem(uid: String) -> String:
	var m := team.home(uid).find(uid)
	if m.is_empty() or m["state"] != "plan":
		return "Dieses Modul ist schon gebaut"
	if team.level("fracht") == 0:
		return "Erforscht zuerst Fracht im Labor"
	if team.money < module_price(uid):
		return "Nicht genug Geld"
	return ""


## Baut ein eingezeichnetes Modul. Danach liegt es als Nutzlast in der Werkstatt.
func build_module(player: int, uid: String) -> String:
	var problem := build_problem(uid)
	if problem != "":
		return problem
	var home := team.home(uid)
	var m := home.find(uid)
	var cost := module_price(uid)
	team.money -= cost
	if delivery_helps(uid):
		team.goods["bauteile"] -= DELIVERY
	log_events.append(["module_built", player, {"type": m["type"], "money": cost, "week": week}])
	if home == team.base and team.base.gifts > 0:
		team.base.gifts -= 1
		# Das erste Geschenk nach dem Signal packen alle zusammen gleich auf dem Mond aus
		if team.base.gifts == 1 and home.approach(uid) >= 0:
			_settle(player, uid)
			return ""
	m["state"] = "bereit"
	m["again"] = false
	home.register(m)
	news.append([1 - player, "Spieler %d hat gebaut: %s" % [player + 1, m["name"]]])
	return ""


## So viele Bauteile liegen dort, wo dieses Modul hinsoll.
func parts_at(uid: String) -> int:
	return team.base.goods["bauteile"] if team.home(uid) == team.base else team.goods["bauteile"]


func parts_price(uid: String) -> int:
	return team.home(uid).parts_price(uid, team.base.kind == "forschung")


## Leerer Text heißt: Das Modul kann gleich an Ort und Stelle aus Bauteilen entstehen.
func parts_problem(uid: String) -> String:
	var home := team.home(uid)
	var m := home.find(uid)
	if m.is_empty() or m["state"] != "plan" or uid == "l0":
		return "Das geht nur mit einem eingezeichneten Modul"
	if home.approach(uid) < 0:
		return "Erst muss der Nachbar fertig sein"
	if parts_at(uid) < parts_price(uid):
		return "Dafür braucht ihr dort %d Bauteile" % parts_price(uid)
	return ""


func build_from_parts(player: int, uid: String) -> String:
	var problem := parts_problem(uid)
	if problem != "":
		return problem
	var pile: Dictionary = team.base.goods if team.home(uid) == team.base else team.goods
	pile["bauteile"] -= parts_price(uid)
	log_events.append(["module_parts", player, {"type": team.home(uid).find(uid)["type"], "week": week}])
	_settle(player, uid)
	return ""


## Ein Modul steht an seinem Platz, ohne dass es jemand geflogen hat.
func _settle(player: int, uid: String) -> void:
	var m := team.home(uid).find(uid)
	m["by"] = player
	_fix(uid)
	week_log.append([maxi(player, 0), "Gebaut: %s" % m["name"]])
	news.append([1 - player, "Spieler %d hat an Ort und Stelle gebaut: %s" % [player + 1, m["name"]]])
	_check_project(player, team.home(uid))


## Macht ein Modul fertig. Die Reihenfolge entscheidet, wer bei zu wenig Strom dunkel bleibt: das neueste zuerst.
func _fix(uid: String, now := time, lie := INF) -> void:
	var home := team.home(uid)
	var m := home.find(uid)
	if lie == INF:
		lie = home.angle_at(now)
	m["state"] = "gebaut"
	home.modules.erase(m)
	home.modules.insert(home.built().size(), m)
	home.hold_turn(lie, now)
	_unload(uid)


## Zeichnet ein Modul ein, versetzt es oder nimmt es weg. Was gerade jemand anfliegt, bleibt dabei erreichbar.
func add_module(player: int, type: String, at: Vector2i, home: Station = team.station) -> String:
	var problem := home.place_problem("", at)
	if problem == "" and not type in home.allowed():
		problem = "Das könnt ihr gerade nicht bauen"
	if problem == "":
		if home.add(type, at) == "":
			return "Eine Mine muss auf dem Fels stehen"
		log_events.append(["module_plan", player, {"type": type, "x": at.x, "y": at.y, "week": week}])
	return problem


func move_module(player: int, uid: String, at: Vector2i) -> String:
	var home := team.home(uid)
	var problem := move_problem(uid, at)
	if problem == "":
		var m := home.find(uid)
		var lie := home.angle_at(time)
		m["x"] = at.x
		m["y"] = at.y
		home.hold_turn(lie, time)
		log_events.append(["module_move", player, {"type": m["type"], "x": at.x, "y": at.y, "week": week}])
		if m["state"] == "gebaut":
			_check_project(player, home)
	return problem


## Geht das, ohne jemandem den Anflug zu verbauen? Ändert nichts.
func move_problem(uid: String, at: Vector2i) -> String:
	var home := team.home(uid)
	var problem := home.place_problem(uid, at)
	if problem != "":
		return problem
	var busy := range(2).filter(func(i: int) -> bool: return module_aloft(i) != "" and team.home(module_aloft(i)) == home)
	if busy.is_empty():
		return ""
	var m := home.find(uid)
	var was := Station.cell(m)
	var before := busy.map(func(i: int) -> Dictionary: return home.berth(module_aloft(i)))
	m["x"] = at.x
	m["y"] = at.y
	for k in busy.size():
		var after := home.berth(module_aloft(busy[k]))
		if uid == module_aloft(busy[k]) or after.get("port") != before[k].get("port") or after.get("normal") != before[k].get("normal"):
			problem = "Hier fliegt gerade Spieler %d ein Modul an" % (busy[k] + 1)
	m["x"] = was.x
	m["y"] = was.y
	return problem


func remove_module(player: int, uid: String) -> String:
	var home := team.home(uid)
	if module_aloft(0) == uid or module_aloft(1) == uid:
		return "Dieses Modul fliegt gerade"
	var problem := home.remove_problem(uid)
	if problem == "":
		var m := home.find(uid)
		if m["state"] == "bereit":
			team.add_money(home.price(uid) / 2)
			team.earned -= home.price(uid) / 2
			_unload(uid)
		home.modules.erase(m)
		log_events.append(["module_drop", player, {"type": m["type"], "week": week}])
	return problem


## Kennung des Moduls, das dieser Spieler gerade fliegt.
func module_aloft(player: int) -> String:
	for id in aloft[player].get("items", []):
		if not team.items.has(id) and not team.home(id).find(id).is_empty():
			return id
	return ""


## Ein Modul ist angedockt, von Hand oder mit der Frachtlinie (player -1). Gibt die Meldung zurück.
## now ist die Weltzeit des Fluges, lie die Lage der Station in diesem Moment.
func dock_module(player: int, uid: String, now := time, lie := INF) -> String:
	var m := team.station.find(uid)
	if m.is_empty() or m["state"] == "gebaut":
		return ""
	m["by"] = player
	_fix(uid, now, lie)
	if player >= 0:
		team.station.manual += 1
		progs[player].stats["docks"] += 1
		week_log.append([player, "Modul angedockt: %s" % m["name"]])
		news.append([1 - player, "Spieler %d hat angedockt: %s" % [player + 1, m["name"]]])
		if team.station.manual == Station.LINE_AFTER:
			news.append([-1, "Zwei Module von Hand angedockt: Ab jetzt könnt ihr Frachtlinien einrichten"])
	log_events.append(["module_docked", player, {"type": m["type"], "week": week}])
	_check_project(player, team.station)
	return "Angedockt: %s sitzt fest!" % m["name"]


## Ein Modul steht auf dem Mond, off Meter neben dem Landeplatz. Wie nah, entscheidet, was es taugt. Gibt die Meldung zurück.
func land_module(player: int, uid: String, off: float) -> String:
	var base := team.base
	var m := base.find(uid)
	if m.is_empty() or m["state"] != "bereit":
		return ""
	var how := Base.rating(base.site, off)
	m["by"] = player
	m["fine"] = how == 3
	base.manual += 1
	progs[player].stats["docks"] += 1
	week_log.append([player, "Auf dem Mond gelandet: %s" % m["name"]])
	news.append([1 - player, "Spieler %d hat auf dem Mond gelandet: %s" % [player + 1, m["name"]]])
	log_events.append(["module_landed", player, {"type": m["type"], "off": roundi(off), "rating": how, "week": week}])
	if how == 1:
		m["state"] = "unterwegs"
		_unload(uid)
		return "%s steht %s neben dem Landeplatz. Der Rover holt es bis zum Wochenende." % [m["name"], km(absf(off)) if absf(off) >= 1000.0 else "%d m" % int(absf(off))]
	_fix(uid)
	_check_project(player, base)
	_check_signal()
	return "Punktlandung! %s arbeitet dafür 10 %% besser." % m["name"] if how == 3 else "%s steht. Bis %d m am Landeplatz wäre es eine Punktlandung." % [m["name"], int(Base.CLOSE)]


## Ist das Projekt auf dem Mond halb fertig, meldet sich am nächsten Montag etwas von der Rückseite.
func _check_signal() -> void:
	var base := team.base
	if base.signal_state == "" and not base.project.is_empty() and base.open() and base.built().size() > Base.HALF:
		base.signal_state = "wartet"
		news.append([-1, "Von der Rückseite des Mondes kommt ein seltsames Signal. Am Montag sprecht ihr darüber."])


## Das Modul ging mit dem Flug verloren. Der Ersatz kostet die Hälfte.
func lose_module(uid: String) -> void:
	var m := team.home(uid).find(uid)
	if m.is_empty() or m["state"] != "bereit":
		return
	m["state"] = "plan" if uid != "l0" else "bereit"      # ein neues Basislager steht sofort bereit
	m["again"] = true
	_unload(uid)


func _unload(uid: String) -> void:
	for p in progs:
		for b in p.blueprints:
			b.erase(uid)


func _check_project(player: int, st: Station) -> void:
	if not st.complete():
		return
	var kind: String = st.project["kind"]
	var title: String = st.projects[kind]["title"]
	st.finished.append([kind, week])
	st.project = {}
	var got := ""
	match kind:
		"forschung":
			var gain := 80 if st == team.base else 60
			team.wissen += gain
			got = "+%d Wissen" % gain
			var open := Parts.RESEARCH.filter(func(r: Dictionary) -> bool: return r.get("part", false) and team.level(r["id"]) == 0)
			open.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["costs"][0][0] < b["costs"][0][0])
			if not open.is_empty():
				team.levels[open[0]["id"]] = 1
				got += " und %s geschenkt" % open[0]["name"]
		"industrie":
			team.add_money(2500)
			got = "+2500 €"
		"menschen":
			team.add_money(800)
			team.crew.hires += 1
			got = "+800 €, und am Montag kommt jemand dazu"
	week_log.append([maxi(player, 0), "%s fertig" % title])
	chronicle.append([week, maxi(player, 0), "Bauprojekt %s" % title])
	news.append([-1, "%s fertig! %s" % [title, got]])
	log_events.append(["project_done", player, {"kind": kind, "week": week}])


## Leerer Text heißt: Eine weitere Frachtlinie ist möglich.
func line_problem(home: Station = team.station) -> String:
	if home == team.base:
		if team.base.pickups < Base.PICKUPS:
			return "Holt erst zweimal selbst Waren vom Mond ab, dann geht es auch automatisch"
	elif home.manual < Station.LINE_AFTER:
		return "Erst zwei Module von Hand andocken, dann geht es auch automatisch"
	if home.lines >= home.measure(home.built())["docks"]:
		return "Jede Frachtlinie braucht %s" % ("eine eigene Rampe" if home == team.base else "ein eigenes Dock")
	return ""


func set_lines(player: int, by: int, home: Station = team.station) -> String:
	if by > 0:
		var problem := line_problem(home)
		if problem != "":
			return problem
	home.lines = maxi(0, home.lines + by)
	log_events.append(["lines", player, {"lines": home.lines, "moon": home == team.base, "week": week}])
	return ""


## Was Station und Besatzung in dieser Woche bringen und kosten. Gibt das Wissen zurück.
func _station_week(lines: Array) -> int:
	var st := team.station
	var out := st.measure(st.built(), st.here(team.crew.staff(week)), team.crew)
	if out["geld"] > 0:
		lines.append(["Station", out["geld"]])
	if "ines" in team.crew.members:
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([seed_value, "unsinn", week])
		lines.append(["Ines kauft %s" % Crew.NONSENSE[rng.randi_range(0, Crew.NONSENSE.size() - 1)], -10 * rng.randi_range(2, 6)])
	# Frachtlinien bringen je ein eingezeichnetes Modul, wenn das Konto dafür reicht
	st.lines = mini(st.lines, st.measure(st.built())["docks"])
	var spare: int = team.money + lines.reduce(func(sum: int, l: Array) -> int: return sum + l[1], 0)
	for i in st.lines:
		var uid := st.next_for_line()
		if uid == "":
			break
		var m := st.find(uid)
		var cost: int = Station.LINE_COST + (0 if m["state"] == "bereit" else st.price(uid))
		if spare < cost:
			lines.append(["Frachtlinie wartet: zu wenig Geld", 0])
			break
		spare -= cost
		lines.append(["Frachtlinie bringt %s" % m["name"], -cost])
		dock_module(-1, uid)
	return out["wissen"]


## Die Woche auf dem Mond: Ketten liefern, Frachtlinien holen ab, der Rover bringt Module, und auf der Ebene fallen Meteoriten.
## made bekommt Zeilen für den Wochenbericht: [Text, Waren]. Gibt das Wissen zurück.
func _base_week(lines: Array, made: Array) -> int:
	var base := team.base
	var there := base.here(team.crew.staff(week))
	team.crew.week_end(week)
	if base.site == "":
		return 0
	var out := base.measure(base.built(), there, team.crew)
	if base.open():
		if out["geld"] > 0:
			lines.append(["Mondbasis", out["geld"]])
		var fresh := base.produce(there, team.crew)
		if Base.list_text(fresh) != "":
			made.append(["Auf dem Mond hergestellt", Base.list_text(fresh)])
		base.lines = mini(base.lines, base.measure(base.built())["docks"])
		var spare: int = team.money + lines.reduce(func(sum: int, l: Array) -> int: return sum + l[1], 0)
		for i in base.lines:
			if base.waiting() == 0:
				break
			if spare < Base.FERRY_COST:
				lines.append(["Mondfähre wartet: zu wenig Geld", 0])
				break
			spare -= Base.FERRY_COST
			lines.append(["Mondfähre", -Base.FERRY_COST])
			var cargo := base.take(Base.FERRY_LOAD)
			_store(cargo)
			made.append(["Mit der Mondfähre angekommen", Base.list_text(cargo)])
	base.meteor = ""
	for m in base.modules.duplicate():
		m["hit"] = 0
		if m["state"] == "unterwegs" and base.approach(m["uid"]) >= 0:
			_fix(m["uid"])
			made.append(["Der Rover hat gebracht", m["name"]])
			_check_project(m["by"], base)
	_check_signal()
	if base.site == "ebene" and base.open():
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([seed_value, "meteor", week])
		var bare: Array = base.built().filter(func(m: Dictionary) -> bool: return m["type"] != "kern" and Station.find_at(base.built(), Station.cell(m) - Vector2i(0, 1)).is_empty())
		if not bare.is_empty() and rng.randf() < 0.5:
			var m: Dictionary = bare[rng.randi_range(0, bare.size() - 1)]
			m["hit"] = 1
			base.meteor = m["name"]
			made.append(["Meteorit! Eine Woche still", m["name"]])
	return out["wissen"]


## Was ein Schiff am Mond von der Basis wissen muss, siehe ship.gd.
func moon_info() -> Dictionary:
	return {"open": team.base.open(), "boxes": team.base.boxes(), "tank": 50}


# --- Waren vom Mond ---------------------------------------------------------------

func _store(what: Dictionary) -> void:
	for g in what:
		team.goods[g] += int(what[g])


## Belädt ein Schiff an der Basis. Gibt zurück, was an Bord kommt. tank heißt: Ein Treibstoff davon füllt gleich die Tanks.
func load_goods(player: int, room: int, tank := false) -> Dictionary:
	var out := {"fuel": tank and team.base.goods["treibstoff"] > 0}
	if out["fuel"]:
		team.base.goods["treibstoff"] -= 1
	out["goods"] = team.base.take(room)
	if not aloft[player].is_empty():
		var held: Dictionary = aloft[player].get_or_add("goods", {})
		for g in out["goods"]:
			held[g] = held.get(g, 0) + out["goods"][g]
	return out


## Waren sind auf der Erde oder an der Station angekommen. Gibt die Meldung zurück.
func bring_home(player: int, what: Dictionary) -> String:
	_store(what)
	aloft[player].erase("goods")
	team.base.pickups += 1
	week_log.append([player, "Waren geholt: %s" % Base.list_text(what)])
	news.append([1 - player, "Spieler %d bringt vom Mond: %s" % [player + 1, Base.list_text(what)]])
	if team.base.pickups == Base.PICKUPS:
		news.append([-1, "Zweimal Waren geholt: Ab jetzt kann eine Mondfähre fliegen, ihr richtet sie im Basislager ein"])
	log_events.append(["pickup", player, {"goods": what, "week": week}])
	return "Abgeliefert: %s" % Base.list_text(what)


## Die Waren stehen noch auf dem Mond, etwa weil der Flug dort endete.
func return_goods(player: int, what: Dictionary) -> void:
	team.base.put(what)
	aloft[player].erase("goods")


## Diese Ware ist in dieser Woche besonders gefragt.
func wanted() -> String:
	return Base.GOODS[absi(hash([seed_value, "gefragt", week])) % Base.GOODS.size()]


func good_price(good: String) -> int:
	return int(Base.PRICES[good] * (1.5 if good == wanted() else 1.0) * (1.25 if team.base.kind == "forschung" else 1.0) * (1.4 if "ines" in team.crew.members else 1.0) / 5.0) * 5


## Verkauft bis zu SALE Stück. Gibt das Geld zurück, 0 wenn nichts da ist.
func sell(player: int, good: String) -> int:
	var n := mini(SALE, team.goods[good])
	var money := n * good_price(good)
	if n == 0:
		return 0
	team.goods[good] -= n
	team.add_money(money)
	news.append([1 - player, "Spieler %d hat verkauft: %d %s" % [player + 1, n, Base.GOOD_NAMES[good]]])
	log_events.append(["sell", player, {"good": good, "count": n, "money": money, "week": week}])
	return money


## Heil gelandetes Bergungsgut enthält einmal je Woche ein seltenes Spezialteil. {} wenn nicht.
func salvage_find(player: int, golden := false) -> Dictionary:
	var p := team
	if p.salvage_week == week:
		return {}
	p.salvage_week = week
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value, "fund", week])
	var pool: Array = Market.POOLS[1]
	var item := Market.make_item("b%d" % week, pool[rng.randi_range(0, pool.size() - 1)], 2 if golden else 1, rng)
	_give_item(player, item)
	log_events.append(["salvage", player, {"item": item["name"], "week": week}])
	return item


func _give_item(_player: int, item: Dictionary) -> void:
	team.items[item["uid"]] = item
	Market.register(item)


## Leerer Text heißt: diese Teile lassen sich verschmelzen.
func forge_problem(uids: Array) -> String:
	var p := team
	var tier := 0
	for uid in uids:
		if not p.items.has(uid) or uids.count(uid) > 1:
			return "Teil nicht mehr da"
		if item_aloft(uid) >= 0:
			return "%s fliegt gerade" % p.items[uid]["name"]
		var t := int(p.items[uid]["tier"])
		if t >= 3:
			return "Legendäre Teile kann man nicht mehr verbessern"
		if tier > 0 and t != tier:
			return "Alle drei Teile müssen gleich selten sein"
		tier = t
	return "" if uids.size() == 3 else "Wähle drei gleich seltene Teile"


## Drei Teile einer Stufe werden zu einem der nächsten. Das zuerst gewählte bestimmt die Art.
func forge(player: int, uids: Array) -> Dictionary:
	if forge_problem(uids) != "":
		return {}
	var p := team
	var base: String = p.items[uids[0]]["base"]
	var tier := int(p.items[uids[0]]["tier"]) + 1
	for uid in uids:
		lose_item(uid)
	p.forged += 1
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value, "schmiede", p.forged])
	var item := Market.make_item("f%d" % p.forged, base, tier, rng)
	_give_item(player, item)
	log_events.append(["forge", player, {"item": item["name"], "tier": tier, "week": week}])
	return item


# --- Labor ---------------------------------------------------------------------

## [Geld, Wissen] für die nächste Stufe, [] wenn voll ausgebaut.
func price(r: Dictionary) -> Array:
	var lv := team.level(r["id"])
	if lv >= r["costs"].size():
		return []
	var factor := 0.75 if event_at(day()) == "rabatt" else 1.0
	return [int(r["costs"][lv][0] * factor / 5.0) * 5, int(ceilf(r["costs"][lv][1] * factor))]


func can_buy(r: Dictionary) -> bool:
	var cost := price(r)
	return not cost.is_empty() and team.money >= cost[0] and team.wissen >= cost[1]


func buy(player: int, r: Dictionary) -> bool:
	if not can_buy(r):
		return false
	var cost := price(r)
	team.money -= cost[0]
	team.wissen -= cost[1]
	team.levels[r["id"]] = team.level(r["id"]) + 1
	news.append([1 - player, "Spieler %d hat erforscht: %s" % [player + 1, r["name"]]])
	log_events.append(["buy", player, {"id": r["id"], "level": team.level(r["id"]), "money": cost[0], "wissen": cost[1], "day": day()}])
	return true


# --- Speichern -----------------------------------------------------------------

## Ein laufender Flug wird nicht gespeichert, sein Start zählt dann als nicht verbraucht.
func to_dict() -> Dictionary:
	var shared := team.to_dict()
	var pile: Dictionary = shared["base"]["goods"].duplicate()
	for i in 2:
		for g in aloft[i].get("goods", {}):
			pile[g] += aloft[i]["goods"][g]
	shared["base"]["goods"] = pile
	return {"rules": RULES, "week": week, "over": over, "time": time, "seed": seed_value, "ready": ready, "plan": plan,
		"used": range(2).map(func(i: int) -> int: return used[i] - int(not aloft[i].is_empty())),
		"contracts": contracts, "events": events, "offers": offers, "lost": lost_uniques, "week_log": week_log, "chronicle": chronicle,
		"team": shared, "players": [progs[0].to_dict(), progs[1].to_dict()]}


func from_dict(d: Dictionary) -> void:
	week = int(d["week"])
	over = d["over"]
	time = float(d["time"])
	seed_value = int(d["seed"])
	plan = d["plan"]
	plan["turns"] = plan.get("turns", []).map(func(i: float) -> int: return int(i))
	plan["votes"] = plan.get("votes", ["", ""])
	events = {}
	for k in d["events"]:
		events[int(k)] = d["events"][k]
	contracts = d["contracts"]
	for c in contracts:
		for k in ["done", "by", "expires", "money", "wissen", "body", "count"]:
			if c.has(k):
				c[k] = int(c[k])
	offers = d["offers"]
	for o in offers:
		o["price"] = int(o["price"])
		o["sold"] = int(o["sold"])
	lost_uniques = d["lost"]
	week_log = d["week_log"].map(func(l: Array) -> Array: return [int(l[0]), l[1]])
	chronicle = d["chronicle"].map(func(l: Array) -> Array: return [int(l[0]), int(l[1]), l[2]])
	team.from_dict(d["team"])
	for uid in team.items:
		Market.register(team.items[uid])
	aloft = [{}, {}]
	for i in 2:
		used[i] = int(d["used"][i])
		ready[i] = d["ready"][i]
		progs[i].from_dict(d["players"][i])
