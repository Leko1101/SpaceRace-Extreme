extends RefCounted
## Spielregeln der Kampagne: Wochenkalender, Ereignistage und exklusive Aufträge.
##
## Jeder Spieler hat eine eigene Uhr (in Tagen seit Spielbeginn). Flüge und die Zeit auf der
## Rampe verbrauchen Kalenderzeit. Ein Auftrag gehört dem, der ihn zum früheren Kalender-
## Zeitpunkt erfüllt, egal wer in echter Zeit schneller ist. Er gilt deshalb erst als sicher,
## wenn auch die Uhr des Rivalen an diesem Zeitpunkt vorbei ist.

const Parts = preload("res://scripts/parts.gd")
const Market = preload("res://scripts/market.gd")
const Progress = preload("res://scripts/progress.gd")
const Advisor = preload("res://scripts/advisor.gd")

## Anteil des Rückstands, den der Zurückliegende jeden Sonntag als Geld bekommt.
const CATCH_UP := 0.2
const COMFORT_G := 4.0              # ab hier wird es Touristen ungemütlich
const DAY := 3600.0                 # so lange darf ein Flug dauern, ohne mehr als einen Tag zu kosten
const FIRST_BONUS := 0.5            # Zuschlag für den Ersten bei einem Meilenstein
const PICKS := 2                    # so viele Wochenaufträge wählt jeder reihum
const PRICE_MAX := 130              # Ausschreibung: Preis in Prozent der Auftragssumme
const PRICE_MIN := 50
const DUEL_TRIES := 3               # so viele Duellflüge hat jeder je Woche nach seinem letzten Kalendertag
const MOON_STEP_DAYS := 1.0         # schneller schafft niemand einen Flug zum Mond (sparsam sind es 1,5 Tage)
const DAYS: Array[String] = ["Mo", "Di", "Mi", "Do", "Fr", "Sa", "So"]
const DAY_NAMES: Array[String] = ["Montag", "Dienstag", "Mittwoch", "Donnerstag", "Freitag", "Samstag", "Sonntag"]

const EVENTS := {
	"sturm": {"name": "Sturm", "short": "kein Start", "desc": "Keine Starts, der Tag fällt für beide aus."},
	"messe": {"name": "Messe", "short": "+50 % Geld", "desc": "Aufträge bringen 50 % mehr Geld, wenn du an diesem Tag startest."},
	"rabatt": {"name": "Rabatt", "short": "Labor -25 %", "desc": "Alles im Labor ist 25 % günstiger, solange dieser Tag ist."},
	"forschung": {"name": "Forschung", "short": "2x Wissen", "desc": "Aufträge bringen doppelt Wissen, wenn du an diesem Tag startest."},
}

const DUELS := {
	"light": {"name": "Leichtgewicht", "desc": "Höchster Flug mit höchstens %.1f t Startmasse", "unit": "m", "more": true},
	"soft": {"name": "Samtpfote", "desc": "Sanfteste Landung nach mindestens 1 km Höhe, ohne Fallschirm", "unit": "m/s", "more": false},
	"sprint": {"name": "Sprint", "desc": "Schnellste Zeit vom Zünden bis 10 km Höhe", "unit": "s", "more": false},
	"spot": {"name": "Zielscheibe", "desc": "Möglichst nah am Punkt %s landen", "unit": "m", "more": false},
}

## type: alt, measure, speed, space, orbit, sat, dock, soi, land, spot, tour, net, rescue, salvage. ret = danach sicher auf der Erde landen.
const STORY := [
	{"id": "s_weather", "type": "measure", "name": "Wetterdaten", "lo": 2000.0, "hi": 4000.0, "body": 0, "money": 80, "wissen": 8, "req": []},
	{"id": "s_back", "type": "alt", "name": "Heil zurück", "alt": 3000.0, "ret": true, "money": 110, "wissen": 0, "req": []},
	{"id": "s_high", "type": "measure", "name": "Höhenluft", "lo": 12000.0, "hi": 18000.0, "body": 0, "money": 140, "wissen": 15, "req": []},
	{"id": "s_space", "type": "alt", "name": "Erster im Weltraum", "alt": 20000.0, "money": 180, "wissen": 0, "req": []},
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
	{"id": "moon", "type": "land", "name": "MONDLANDUNG", "money": 0, "wissen": 0, "req": ["s_probe", "s_mret"]},
]

## Schwere Aufträge bringen zusätzlich ein Spezialteil: Auftrag -> [Seltenheit, mögliche Teile]
## Landebeine und Luna fehlen vor der Rückkehr vom Mond, sonst ersparen sie die teuerste Forschung.
const STORY_ITEMS := {
	"s_zero": [1, ["tank_m", "messgeraet", "booster"]],
	"s_oret": [1, ["merkur", "tank_m", "schirm"]],
	"s_wreck": [2, ["merkur", "tank_l", "satellit"]],
	"s_sat2": [2, ["satellit", "tank_m", "merkur"]],
	"s_rescue": [2, ["merkur", "hitzeschild", "schirm"]],
	"s_salvage": [2, ["titan", "seitentank", "tank_xl"]],
	"s_flyby": [2, ["seitentank", "tank_l", "hitzeschild"]],
	"s_mret": [3, ["luna", "tank_m", "beine"]],
	"s_msat": [3, ["seitentank", "titan", "tank_l"]],
}

var progs: Array[Progress] = [Progress.new(), Progress.new()]
var clocks: Array[float] = [0.0, 0.0]  # Kalendertag je Spieler, ganzzahlig außer während eines Fluges
var today: Array[int] = [0, 0]      # Starts, die der Spieler heute schon gemacht hat
var extra_used: Array[int] = [0, 0] # verbrauchte Zusatzstarts der Bodencrew in dieser Woche
var draft := {}                     # Auftragsvergabe am Montag: stage, order, turn, bids, ready, results
var lazy: Array = [false, false]    # hat letzte Woche einen eigenen Auftrag liegen gelassen
var week := 1
var contracts: Array = []
var events := {}                    # Tag seit Spielbeginn -> Ereignis
var offers: Array = []              # Angebote dieser Woche
var duel := {}                      # Duell dieser Woche
var bets: Array = [{}, {}]          # je Spieler {"id", "stake"}: Wette auf den nächsten Flug
var tries: Array[int] = [DUEL_TRIES, DUEL_TRIES]   # Duellflüge, die diese Woche noch gehen
var spied: Array = [{}, {}]         # je Spieler gesehene Gebote: Angebot -> Betrag
var lost_uniques: Array = []        # verlorene Einzelstücke kommen wieder auf den Markt
var winner := -1
var seed_value := 0
var news: Array = []                # [Spieler (-1 = beide), Text], wird von main abgeholt
var log_events: Array = []          # für die Playtest-Aufzeichnung


func _init(new_seed := 0) -> void:
	seed_value = new_seed if new_seed != 0 else randi()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value, "story"])
	for s in STORY:
		var c := _open(s)
		if STORY_ITEMS.has(c["id"]):
			_add_item(c, STORY_ITEMS[c["id"]], rng)
		contracts.append(c)
	_plan_week()


## Meilensteine (expires 0) kann jeder einmal schaffen: "done" hält je Spieler die Woche fest, 0 = offen.
## Wochenaufträge gehören "holder" und zahlen "price" Prozent. Nur die Mondlandung ist ein Rennen (owner, time, locked).
func _open(base: Dictionary) -> Dictionary:
	var c := base.duplicate()
	c["done"] = [0, 0]
	c["holder"] = -1
	c["price"] = 100
	c["owner"] = -1
	c["time"] = 0.0
	c["locked"] = false
	c["expires"] = base.get("expires", 0)
	return c


func _add_item(c: Dictionary, spec: Array, rng: RandomNumberGenerator) -> void:
	var pool: Array = spec[1]
	c["item"] = Market.make_item("c_" + c["id"], pool[rng.randi_range(0, pool.size() - 1)], spec[0], rng)


# --- Kalender ----------------------------------------------------------------

func week_end() -> float:
	return week * 7.0


func is_waiting(player: int) -> bool:
	return clocks[player] >= week_end() - 0.0001


func event_at(time: float) -> String:
	return events.get(int(floorf(time + 0.0001)), "")


static func date_text(time: float) -> String:
	var day := int(floorf(time + 0.0001))
	var minutes := int((time - day) * 1440.0)
	return "%s %02d:%02d" % [DAYS[posmod(day, 7)], maxi(minutes, 0) / 60, maxi(minutes, 0) % 60]


func launch_blocked(player: int) -> bool:
	return event_at(clocks[player]) == "sturm" and not is_waiting(player)


static func day_name(time: float) -> String:
	return DAY_NAMES[posmod(int(floorf(time + 0.0001)), 7)]


## Zusatzstarts, die die Bodencrew diese Woche noch schafft. Je Tag geht höchstens einer.
func extra_left(player: int) -> int:
	return maxi(0, progs[player].extra_starts() - extra_used[player])


func starts_today(player: int) -> int:
	if is_waiting(player):
		return 0
	return 1 if today[player] > 0 or extra_left(player) == 0 else 2


func starts_left(player: int) -> int:
	if is_waiting(player):
		return 0
	var days := 0
	for d in range(int(floorf(clocks[player] + 0.0001)), int(week_end())):
		if events.get(d, "") != "sturm":
			days += 1
	return days + mini(extra_left(player), days - (1 if today[player] > 0 else 0))


## Stellt den Kalender auf einen Tag. An Sturmtagen passiert nichts, sie fallen aus.
func _go_to(player: int, day: float) -> void:
	today[player] = 0
	clocks[player] = minf(day, week_end())
	while launch_blocked(player):
		news.append([player, "%s: Sturm, der Tag fällt aus" % day_name(clocks[player])])
		clocks[player] = minf(clocks[player] + 1.0, week_end())
	settle()


## Wartet bis zum nächsten Morgen.
func wait_day(player: int) -> void:
	if not is_waiting(player):
		_go_to(player, floorf(clocks[player] + 0.0001) + 1.0)


func skip_week(player: int) -> void:
	clocks[player] = maxf(clocks[player], week_end())
	settle()


## Ein Start kostet einen Tag, sehr lange Flüge mehr, aber nie über den Sonntag hinaus.
## Mit Zusatzstarts der Bodencrew bleibt nach dem ersten kurzen Flug derselbe Tag.
func after_flight(player: int, launch_clock: float, flight_seconds: float) -> void:
	var day := floorf(launch_clock + 0.0001)
	var days := maxi(1, int(ceilf(flight_seconds / DAY - 0.0001)))
	if days == 1 and today[player] == 0 and extra_left(player) > 0:
		clocks[player] = day
		today[player] = 1
		extra_used[player] += 1
		settle()
	else:
		_go_to(player, day + days)


func week_finished() -> bool:
	return is_waiting(0) and is_waiting(1)


## Schließt die Woche ab: {"players": [Bericht je Spieler], "auctions": [...]}
func next_week() -> Dictionary:
	settle()
	var auctions := _resolve_auctions()
	var duel_result := _resolve_duel()
	var report: Array = []
	var grant := 200 + 40 * week
	for i in 2:
		var p := progs[i]
		var lines: Array = [["Förderung", grant]]
		var behind := progs[1 - i].earned - p.earned
		if behind > 200:
			lines.append(["Aufholbonus", mini(int(behind * CATCH_UP), grant * 5)])
		if p.sats > 0:
			var linked := p.sats_in_net()
			lines.append(["Satelliten (%d%s)" % [p.sats, ", %d im Netz" % linked if linked > 0 else ""], p.weekly_sat_income()])
		if p.hotel_income() > 0:
			lines.append(["Weltraumhotel", p.hotel_income()])
		var total := 0
		for l in lines:
			total += l[1]
		report.append({"lines": lines, "total": total, "wissen": p.weekly_science() + (mini(int(behind / 100.0), 10 + 4 * week) if behind > 200 else 0)})
	for i in 2:
		progs[i].add_money(report[i]["total"])
		progs[i].wissen += report[i]["wissen"]
		log_events.append(["week_income", i, {"week": week, "money": report[i]["total"], "wissen": report[i]["wissen"]}])
	for i in 2:
		lazy[i] = contracts.any(func(c: Dictionary) -> bool: return c["expires"] > 0 and c["holder"] == i and c["done"][i] == 0)
		for c in weekly(i):
			if c["done"][i] == 0:
				log_events.append(["contract_missed", i, {"id": c["id"], "type": c["type"], "week": week}])
	contracts = contracts.filter(func(c: Dictionary) -> bool: return c["expires"] == 0 or c["expires"] > week)
	for i in 2:
		if find(bets[i].get("id", "")).is_empty():
			bets[i] = {}
	week += 1
	_plan_week()
	for i in 2:
		_go_to(i, (week - 1) * 7.0)
	return {"players": report, "auctions": auctions, "duel": duel_result}


## Freies Geld nach Abzug der verdeckten Gebote.
func available(player: int) -> int:
	var sum := progs[player].money
	for o in offers:
		sum -= o["bids"][player]
	return sum - int(bets[player].get("stake", 0))


## Ändert ein Gebot. Unter dem Mindestgebot heißt: kein Gebot.
func change_bid(player: int, index: int, dir: int) -> bool:
	var o: Dictionary = offers[index]
	var bid: int = o["bids"][player]
	var step := maxi(10, int(o["min"] / 100.0) * 10)
	var wanted := bid + dir * step
	if bid == 0 and dir > 0:
		wanted = o["min"]
	elif wanted < o["min"]:
		wanted = 0
	if wanted - bid > available(player):
		return false
	o["bids"][player] = wanted
	return true


func _resolve_auctions() -> Array:
	var out: Array = []
	for o in offers:
		var a: int = o["bids"][0]
		var b: int = o["bids"][1]
		var who := -1
		if a > b:
			who = 0
		elif b > a:
			who = 1
		elif a > 0:
			who = 0 if progs[0].earned <= progs[1].earned else 1
		if who >= 0:
			var item: Dictionary = o["item"]
			progs[who].money -= o["bids"][who]
			progs[who].items[item["uid"]] = item
			Market.register(item)
		log_events.append(["auction", who, {"item": o["item"]["name"], "tier": o["item"]["tier"], "min": o["min"], "bids": o["bids"], "week": week}])
		out.append({"name": o["item"]["name"], "tier": o["item"]["tier"], "bids": o["bids"], "winner": who})
	return out


## Was nach dem Flug aus den Spezialteilen wird. Gibt Zeilen für die Abrechnung zurück.
func settle_items(player: int, used: Array, aboard: Array, safe: bool) -> Array:
	var lines: Array = []
	var p := progs[player]
	for uid in used:
		var found_unique := ""
		if not p.items.has(uid) or (safe and uid in aboard):
			continue
		var data := Parts.part(uid)
		if data.has("unique"):
			found_unique = data["unique"]
		var found: bool = randf() < data.get("recover", 0.0)
		lines.append([data["name"], "geborgen!" if found else "verloren"])
		log_events.append(["item_lost" if not found else "item_recovered", player, {"item": data["name"], "tier": data["tier"]}])
		if not found:
			p.lose_item(uid)
			if found_unique != "":
				lost_uniques.append(found_unique)
				news.append([-1, "%s ist verschollen und taucht bald wieder auf dem Schwarzmarkt auf" % data["name"]])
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
			if not progs[0].items.has("q_" + key) and not progs[1].items.has("q_" + key):
				unique = key
				break
	return Market.offers_for(w, seed_value, unique)


func is_monday(player: int) -> bool:
	return posmod(int(floorf(clocks[player] + 0.0001)), 7) == 0 and not is_waiting(player)


func _plan_week() -> void:
	offers = upcoming(week)
	lost_uniques.erase(offers[-1]["item"].get("unique", ""))
	spied = [{}, {}]
	_plan_duel()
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
	extra_used = [0, 0] as Array[int]
	tries = [DUEL_TRIES, DUEL_TRIES] as Array[int]
	contracts = contracts.filter(func(c: Dictionary) -> bool: return c["expires"] == 0)
	# In der ersten Woche gibt es genau so viele Aufträge, wie reihum gewählt werden.
	var plan := ["easy", "easy", "easy", "easy"]
	if week == 2:
		plan = ["easy", "low", "low", "low", "mid", "mid"]
	elif week <= 4 and week > 2:
		plan = ["low", "low", "low", "mid", "mid", "mid"]
	elif week > 4:
		plan = ["low", "low", "mid", "mid", "high", "high"]
	var used: Array = []
	var fresh: Array = []
	for i in plan.size():
		fresh.append(_make_weekly(rng, plan[i], used, i))
	# Jeder soll mindestens drei Aufträge finden, die seine Technik schafft.
	for i in range(fresh.size() - 1, -1, -1):
		if range(2).all(func(p: int) -> bool: return _doable(p, fresh) >= 3):
			break
		if range(2).any(func(p: int) -> bool: return _doable(p, fresh) < 3 and Advisor.missing(progs[p], fresh[i]) != ""):
			fresh[i] = _make_weekly(rng, "easy", used, i)
	fresh.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["money"] < b["money"])
	contracts.append_array(fresh)
	_plan_draft()


func _doable(player: int, list: Array) -> int:
	return list.filter(func(c: Dictionary) -> bool: return Advisor.missing(progs[player], c) == "").size()


func _make_weekly(rng: RandomNumberGenerator, tier: String, used: Array, i: int) -> Dictionary:
	var c := _weekly(rng, tier, used)
	c["id"] = "w%d_%d" % [week, i]
	c["expires"] = week
	c["req"] = []
	c["money"] = int(c["money"] * (1.0 + 0.08 * (week - 1)) / 10.0) * 10
	if tier == "mid" and rng.randf() < 0.35:
		_add_item(c, [1, Market.POOLS[1]], rng)
	elif tier == "high" and rng.randf() < 0.6:
		_add_item(c, [2, Market.POOLS[2]], rng)
	return _open(c)


# --- Auftragsvergabe am Montag ---------------------------------------------------

## Erst wählen beide reihum, dann geht der Rest in die Ausschreibung.
func _plan_draft() -> void:
	var first := 0 if progs[0].earned < progs[1].earned else 1
	if progs[0].earned == progs[1].earned:
		first = posmod(seed_value + week, 2)
	if lazy[0] != lazy[1]:
		first = 1 if lazy[0] else 0
	draft = {"stage": "wahl", "order": [first, 1 - first, 1 - first, first], "turn": 0, "bids": [{}, {}], "ready": [false, false], "results": [], "passed": [false, false]}


## Wer gerade wählen darf, -1 wenn die Wahl vorbei ist.
func picker() -> int:
	return int(draft["order"][draft["turn"]]) if draft.get("stage", "") == "wahl" else -1


func weekly(holder := -2) -> Array:
	return contracts.filter(func(c: Dictionary) -> bool: return c["expires"] > 0 and (holder == -2 or c["holder"] == holder))


## Nimmt einen Auftrag. Eine leere Kennung heißt: passen.
func pick(player: int, id: String) -> bool:
	if picker() != player:
		return false
	if id != "":
		var c := find(id)
		if c.is_empty() or c["expires"] == 0 or c["holder"] >= 0:
			return false
		c["holder"] = player
	else:
		draft["passed"][player] = true
	log_events.append(["pick", player, {"id": id, "type": find(id).get("type", ""), "week": week, "turn": draft["turn"]}])
	draft["turn"] += 1
	while draft["turn"] < draft["order"].size() and draft["passed"][draft["order"][draft["turn"]]]:
		draft["turn"] += 1
	if draft["turn"] >= draft["order"].size():
		draft["stage"] = "gebote" if not weekly(-1).is_empty() else "ergebnis"
	return true


func tender_price(player: int, id: String) -> int:
	return int(draft["bids"][player].get(id, 0))


## Ändert den geheimen Preis in Prozent. 0 heißt: kein Angebot.
func change_price(player: int, id: String, dir: int) -> void:
	var now := tender_price(player, id)
	var next := 100 if now == 0 else now + dir * 10
	draft["bids"][player][id] = next if next >= PRICE_MIN and next <= PRICE_MAX else 0


## Der günstigere Preis gewinnt, bei Gleichstand der mit weniger Verdienst.
func resolve_tender() -> void:
	var behind := 0 if progs[0].earned <= progs[1].earned else 1
	for c in weekly(-1):
		var a := tender_price(0, c["id"])
		var b := tender_price(1, c["id"])
		var who := -1
		if a > 0 and b > 0:
			who = behind if a == b else (0 if a < b else 1)
		elif a > 0 or b > 0:
			who = 0 if a > 0 else 1
		if who >= 0:
			c["holder"] = who
			c["price"] = [a, b][who]
		draft["results"].append({"id": c["id"], "prices": [a, b], "winner": who})
		log_events.append(["tender", who, {"id": c["id"], "type": c["type"], "prices": [a, b], "week": week}])
	draft["stage"] = "ergebnis"


func _plan_duel() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value, "duell", week])
	# Vier Wochen lang kommt jede Art einmal dran, der Sprint nie in der ersten Woche.
	var kinds := ["light", "soft", "spot", "sprint"]
	var kind: String = kinds[(week - 1 + posmod(seed_value, 3)) % 3] if week < 4 else kinds[(week + posmod(seed_value, 4)) % 4]
	duel = {"kind": kind, "limit": [2.0, 3.0, 5.0][clampi((week - 1) / 2, 0, 2)], "money": 200 + 100 * week, "wissen": 6 + 2 * week, "scores": [-1.0, -1.0],
		"pos": rng.randi_range(3, 9) * 1000.0 * (1.0 if rng.randf() < 0.5 else -1.0)}


static func place(pos: float) -> String:
	return "%s %s der Rampe" % [km(absf(pos)), "rechts" if pos > 0.0 else "links"]


static func duel_text(d: Dictionary) -> String:
	var s: String = DUELS[d["kind"]]["desc"]
	match d["kind"]:
		"light": return s % d["limit"]
		"spot": return s % place(d["pos"])
	return s


static func duel_score(d: Dictionary, score: float) -> String:
	if score < 0.0:
		return "noch kein Versuch"
	return ("%.1f %s" if d["kind"] in ["soft", "sprint"] else "%.0f %s") % [score, DUELS[d["kind"]]["unit"]]


## Wertet einen Flug fürs Duell. Gibt das Ergebnis zurück, -1 wenn er nicht zählt.
func enter_duel(player: int, ship: RefCounted) -> float:
	var score := -1.0
	match duel["kind"]:
		"light":
			if ship.start_mass <= duel["limit"] + 0.0001:
				score = ship.max_alt
		"soft":
			if ship.outcome == "recovered" and ship.max_alt >= 1000.0 and not ship.used_chute:
				score = ship.impact_speed
		"sprint":
			if ship.time_10km > 0.0:
				score = ship.time_10km
		"spot":
			if ship.outcome == "recovered":
				score = absf(ship.ground_pos() - duel["pos"])
	if score < 0.0:
		return -1.0
	var old: float = duel["scores"][player]
	var better: bool = old < 0.0 or (score > old if DUELS[duel["kind"]]["more"] else score < old)
	if better:
		duel["scores"][player] = score
		news.append([1 - player, "Duell: Spieler %d legt %s vor" % [player + 1, duel_score(duel, score)]])
	log_events.append(["duel_try", player, {"kind": duel["kind"], "score": snappedf(score, 0.1), "best": better}])
	return score


## Liegt im Duell zurück und hat noch Duellflüge: darf vor dem Wochenende noch antworten.
func chasing(player: int) -> bool:
	var own: float = duel["scores"][player]
	var other: float = duel["scores"][1 - player]
	if tries[player] <= 0 or other < 0.0:
		return false
	return own < 0.0 or (other > own if DUELS[duel["kind"]]["more"] else other < own)


func _resolve_duel() -> Dictionary:
	var a: float = duel["scores"][0]
	var b: float = duel["scores"][1]
	var who := -1
	if a >= 0.0 and b >= 0.0 and a != b:
		who = 0 if (a > b) == DUELS[duel["kind"]]["more"] else 1
	elif a >= 0.0 and b < 0.0:
		who = 0
	elif b >= 0.0 and a < 0.0:
		who = 1
	if who >= 0:
		progs[who].add_money(duel["money"])
		progs[who].wissen += duel["wissen"]
	log_events.append(["duel", who, {"kind": duel["kind"], "scores": duel["scores"], "week": week}])
	var out := duel.duplicate(true)
	out["winner"] = who
	return out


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


func open_contracts(player: int) -> Array:
	return contracts.filter(func(c: Dictionary) -> bool: return is_open(c, player))


## Ob dieser Spieler den Auftrag jetzt erfüllen kann.
func is_open(c: Dictionary, player: int) -> bool:
	if c["id"] == "moon":
		return not c["locked"] and c["owner"] != player and moon_steps(player).is_empty()
	if c["expires"] > 0:
		return c["holder"] == player and c["done"][player] == 0
	return c["done"][player] == 0 and c["req"].all(func(r: String) -> bool: return find(r)["done"][player] > 0)


## Was diesem Spieler vor der Mondlandung noch fehlt, als Namen der Meilensteine.
func moon_steps(player: int) -> Array:
	var steps: Array = find("moon")["req"]
	return contracts.filter(func(c: Dictionary) -> bool: return c["id"] in steps and c["done"][player] == 0).map(func(c: Dictionary) -> String: return c["name"])


## Meilensteine bringen mehr, solange der Rivale sie nicht in einer früheren Woche geschafft hat.
func is_first(c: Dictionary, player: int) -> bool:
	var rival := int(c["done"][1 - player])
	return c["expires"] == 0 and (rival == 0 or rival == week)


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
		"net": s = "%d eigene Satelliten auf ähnlicher Höhe (höchstens 15 %% Unterschied). Ein Netz bringt 50 %% mehr Geld" % int(c["count"])
		"rescue": s = "Mit Großer Kapsel den Gestrandeten in 90 km Höhe abholen (unter 2 km und 15 m/s)"
		"salvage": s = "Mit Greifarm Bergungsgut vom Wrack holen (120 km, unter 2 km und 15 m/s). Eine Sonde reicht"
		"soi": s = "Den Mond erreichen (für die Rückkehr brauchst du einen Hitzeschild)"
		"land": s = "Heil auf dem Mond aufsetzen, eine Sonde reicht. Die Generalprobe: Vorher zählt keine Landung für den Sieg" if c["id"] != "moon" else "Als Erster mit einer Kapsel sicher auf dem Mond landen: gewinnt das Spiel. Bei zwei Landungen in einer Woche zählt der frühere Kalendertag"
	if c.get("ret", false):
		s += ", dann sicher auf der Erde landen"
	return s


static func km(m: float) -> String:
	return "%.1f km" % (m / 1000.0) if fmod(m, 1000.0) > 0.5 else "%d km" % int(m / 1000.0)


## Lohn, wenn der Flug an diesem Kalendertag startet: [Geld, Wissen]
func reward(c: Dictionary, player: int, day: float, bonus := 0.0) -> Array:
	var money: float = c["money"] * c["price"] / 100.0 * (1.0 + bonus) * (1.0 + 0.1 * progs[player].level("sponsoren"))
	var science: int = c["wissen"]
	if is_first(c, player):
		money *= 1.0 + FIRST_BONUS
	match event_at(day):
		"messe": money *= 1.5
		"forschung": science *= 2
	return [int(money), science]


## Meldet einen erfüllten Auftrag und zahlt ihn sofort aus. day ist der Starttag, time der Zeitpunkt.
## Gibt [Geld, Wissen, Spezialteil] zurück, [] wenn er nicht zählt.
func complete(player: int, id: String, day: float, bonus := 0.0, time := -1.0) -> Array:
	var c := find(id)
	if c.is_empty() or not is_open(c, player):
		return []
	if id == "moon":
		return _land(c, player, minf(maxf(time, day), week_end()))
	var first := is_first(c, player)
	var pay := reward(c, player, day, bonus)
	c["done"][player] = week
	progs[player].add_money(pay[0])
	progs[player].wissen += pay[1]
	var item_name := ""
	if c.has("item") and (first or c["expires"] > 0):
		var item: Dictionary = c["item"].duplicate(true)
		item["uid"] = "%s_%d" % [item["uid"], player]
		_give_item(player, item)
		item_name = item["name"]
		news.append([player, "Spezialteil erhalten: %s (%s)" % [item["name"], Market.TIERS[int(item["tier"])]]])
	if c["expires"] == 0:
		news.append([1 - player, "Spieler %d hat den Meilenstein %s" % [player + 1, c["name"]] + (". Diese Woche gibt es für dich noch den vollen Bonus!" if first and c["done"][1 - player] == 0 else "")])
	log_events.append(["contract_done", player, {"id": id, "type": c["type"], "money": pay[0], "wissen": pay[1], "day": day, "week": week, "first": first and c["expires"] == 0, "price": c["price"]}])
	return [pay[0], pay[1], item_name]


## Die Mondlandung zählt endgültig, sobald der Rivale nicht mehr früher landen kann.
func _land(c: Dictionary, player: int, time: float) -> Array:
	if c["owner"] == 1 - player:
		if time >= c["time"]:
			return []
		news.append([1 - player, "Spieler %d ist an einem früheren Tag gelandet!" % (player + 1)])
	c["owner"] = player
	c["time"] = time
	settle()
	if not c["locked"]:
		news.append([1 - player, "Spieler %d ist auf dem Mond! Du gewinnst nur noch mit einer Landung vor %s" % [player + 1, date_text(time)]])
	return [0, 0, ""]


## Früher kann dieser Spieler unmöglich auf dem Mond landen. Damit endet das Rennen, sobald es entschieden ist.
func earliest_landing(player: int) -> float:
	var flights := moon_steps(player).size()
	# Wer gerade fliegt, ist mit diesem Flug vielleicht schon am Ziel. Sonst fehlt noch die Landung selbst.
	if absf(clocks[player] - roundf(clocks[player])) < 0.0001:
		flights += 1
	return clocks[player] + flights * MOON_STEP_DAYS


func settle() -> void:
	var c := find("moon")
	if c["owner"] >= 0 and not c["locked"] and earliest_landing(1 - c["owner"]) >= c["time"]:
		c["locked"] = true
		winner = c["owner"]


# --- Station, Bergung, Schmiede ---------------------------------------------------

## Fracht ist angekommen: baut die eigene Station aus. Gibt die Meldung zurück.
func deliver(player: int) -> String:
	var p := progs[player]
	p.supplies += 1
	log_events.append(["station", player, {"supplies": p.supplies, "week": week}])
	if p.supplies > Parts.MODULES.size():
		return "Fracht übergeben. Deine Station ist voll ausgebaut."
	var m: Dictionary = Parts.MODULES[p.supplies - 1]
	return "Neues Modul: %s (%s)" % [m["name"], m["desc"]]


## Heil gelandetes Bergungsgut enthält einmal je Woche ein seltenes Spezialteil. {} wenn nicht.
func salvage_find(player: int, golden := false) -> Dictionary:
	var p := progs[player]
	if p.salvage_week == week:
		return {}
	p.salvage_week = week
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value, "fund", player, week])
	var pool: Array = Market.POOLS[1]
	var item := Market.make_item("b%d_%d" % [player, week], pool[rng.randi_range(0, pool.size() - 1)], 2 if golden else 1, rng)
	_give_item(player, item)
	log_events.append(["salvage", player, {"item": item["name"], "week": week}])
	return item


func _give_item(player: int, item: Dictionary) -> void:
	progs[player].items[item["uid"]] = item
	Market.register(item)


## Leerer Text heißt: diese Teile lassen sich verschmelzen.
func forge_problem(player: int, uids: Array) -> String:
	var p := progs[player]
	var tier := 0
	for uid in uids:
		if not p.items.has(uid) or uids.count(uid) > 1:
			return "Teil nicht mehr da"
		var t := int(p.items[uid]["tier"])
		if t >= 3:
			return "Legendäre Teile kann man nicht mehr verbessern"
		if tier > 0 and t != tier:
			return "Alle drei Teile müssen gleich selten sein"
		tier = t
	return "" if uids.size() == 3 else "Wähle drei gleich seltene Teile"


## Drei Teile einer Stufe werden zu einem der nächsten. Das zuerst gewählte bestimmt die Art.
func forge(player: int, uids: Array) -> Dictionary:
	if forge_problem(player, uids) != "":
		return {}
	var p := progs[player]
	var base: String = p.items[uids[0]]["base"]
	var tier := int(p.items[uids[0]]["tier"]) + 1
	for uid in uids:
		p.lose_item(uid)
	p.forged += 1
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value, "schmiede", player, p.forged])
	var item := Market.make_item("f%d_%d" % [player, p.forged], base, tier, rng)
	_give_item(player, item)
	log_events.append(["forge", player, {"item": item["name"], "tier": tier, "week": week}])
	return item


# --- Wetten und Spione -------------------------------------------------------------

static func bet_odds(c: Dictionary) -> float:
	match c["type"]:
		"space", "orbit", "sat": return 1.5
		"dock", "net": return 1.9
		"soi", "rescue", "salvage": return 2.2
		"measure": return 2.2 if c["body"] == 1 else 1.25
	return 1.25


## Höchstens die halbe Auftragssumme, damit Wetten Würze bleiben und kein Geschäftsmodell.
static func bet_cap(c: Dictionary) -> int:
	return maxi(50, int(c["money"] * 0.5 / 50.0) * 50) if c["money"] > 0 else 0


## Ändert den Einsatz auf einen Auftrag. Es gibt nur eine Wette je Flug.
func change_bet(player: int, id: String, dir: int) -> bool:
	var c := find(id)
	if c.is_empty() or not is_open(c, player):
		return false
	var old := int(bets[player].get("stake", 0))
	var stake := old if bets[player].get("id", "") == id else 0
	var wanted := clampi(stake + dir * 50, 0, bet_cap(c))
	if wanted == stake or wanted - old > available(player):
		return false
	bets[player] = {"id": id, "stake": wanted} if wanted > 0 else {}
	return true


## Rechnet die Wette nach einem Flug ab. Gibt die Zeile für die Abrechnung zurück, [] ohne Wette.
func settle_bet(player: int, done: Array) -> Array:
	var bet: Dictionary = bets[player]
	bets[player] = {}
	if bet.is_empty():
		return []
	var c := find(bet["id"])
	if c.is_empty():
		return []
	var stake := int(bet["stake"])
	var won: bool = bet["id"] in done
	var profit := int(stake * (bet_odds(c) - 1.0))
	if won:
		progs[player].add_money(profit)
	else:
		progs[player].money -= stake
	log_events.append(["bet", player, {"id": bet["id"], "type": c["type"], "stake": stake, "won": won, "profit": profit if won else -stake}])
	news.append([1 - player, "Spieler %d %s eine Wette auf %s" % [player + 1, "gewinnt" if won else "verliert", c["name"]]])
	return ["Wette auf " + c["name"], "+%d €" % profit if won else "-%d €" % stake]


## Zeigt das aktuelle Gebot des Rivalen. Leerer Text heißt: hat geklappt.
func spy(player: int, index: int) -> String:
	var p := progs[player]
	var parts: Array = p.items.keys().map(func(uid: String) -> Dictionary: return Parts.part(uid))
	var eye := parts.any(func(d: Dictionary) -> bool: return d.has("eye"))
	if not eye and not parts.any(func(d: Dictionary) -> bool: return d.has("spy")):
		return "Dafür brauchst du ein Teil mit dem Trait Spion"
	if not eye and not spied[player].is_empty():
		return "Dein Spion war diese Woche schon unterwegs"
	spied[player][str(index)] = int(offers[index]["bids"][1 - player])
	news.append([1 - player, "Ein Spion hat eines deiner Gebote gesehen!"])
	log_events.append(["spy", player, {"item": offers[index]["item"]["name"], "bid": offers[index]["bids"][1 - player], "week": week}])
	return ""


# --- Labor ---------------------------------------------------------------------

## [Geld, Wissen] für die nächste Stufe, [] wenn voll ausgebaut.
func price(player: int, r: Dictionary) -> Array:
	var lv := progs[player].level(r["id"])
	if lv >= r["costs"].size():
		return []
	var factor := 1.0
	if progs[1 - player].level(r["id"]) > lv:
		factor *= 0.75
	if event_at(clocks[player]) == "rabatt":
		factor *= 0.75
	return [int(r["costs"][lv][0] * factor / 5.0) * 5, int(ceilf(r["costs"][lv][1] * factor))]


func can_buy(player: int, r: Dictionary) -> bool:
	var cost := price(player, r)
	return not cost.is_empty() and available(player) >= cost[0] and progs[player].wissen >= cost[1]


func buy(player: int, r: Dictionary) -> bool:
	if not can_buy(player, r):
		return false
	var cost := price(player, r)
	var p := progs[player]
	p.money -= cost[0]
	p.wissen -= cost[1]
	p.levels[r["id"]] = p.level(r["id"]) + 1
	log_events.append(["buy", player, {"id": r["id"], "level": p.level(r["id"]), "money": cost[0], "wissen": cost[1], "day": clocks[player]}])
	return true


# --- Speichern -----------------------------------------------------------------

func to_dict() -> Dictionary:
	return {"week": week, "clocks": clocks, "contracts": contracts, "events": events, "offers": offers, "duel": duel, "bets": bets, "spied": spied, "lost": lost_uniques, "seed": seed_value,
		"rules": 3, "tries": tries, "today": today, "extra": extra_used, "draft": draft, "lazy": lazy,
		"players": [progs[0].to_dict(), progs[1].to_dict()]}


func from_dict(d: Dictionary) -> void:
	week = int(d["week"])
	seed_value = int(d["seed"])
	events = {}
	for k in d["events"]:
		events[int(k)] = d["events"][k]
	contracts = []
	for c in d["contracts"]:
		for k in ["owner", "expires", "money", "wissen", "body", "holder", "price"]:
			if c.has(k):
				c[k] = int(c[k])
		if c.has("done"):
			c["done"] = [int(c["done"][0]), int(c["done"][1])]
		contracts.append(c)
	offers = d.get("offers", [])
	bets = d.get("bets", [{}, {}])
	spied = d.get("spied", [{}, {}])
	lost_uniques = d.get("lost", [])
	duel = d.get("duel", {})
	if duel.is_empty():
		_plan_duel()
	duel["money"] = int(duel["money"])
	duel["wissen"] = int(duel["wissen"])
	for o in offers:
		o["min"] = int(o["min"])
		o["bids"] = [int(o["bids"][0]), int(o["bids"][1])]
	for pd in d["players"]:
		for uid in pd.get("items", {}):
			Market.register(pd["items"][uid])
	for i in 2:
		clocks[i] = float(d["clocks"][i])
		progs[i].from_dict(d["players"][i])
	if int(d.get("rules", 1)) < 2:
		_upgrade()
		return
	if int(d["rules"]) < 3:
		_add_program()
	for i in 2:
		tries[i] = int(d.get("tries", [DUEL_TRIES, DUEL_TRIES])[i])
		today[i] = int(d["today"][i])
		extra_used[i] = int(d["extra"][i])
	lazy = d["lazy"]
	draft = d["draft"]
	draft["turn"] = int(draft["turn"])
	draft["order"] = draft["order"].map(func(v: float) -> int: return int(v))


## Spielstände mit den alten Regeln: Wer einen Auftrag hatte, behält ihn, der andere darf ihn nachholen.
## Die laufende Woche beginnt mit neuen Aufträgen von vorn.
func _upgrade() -> void:
	var old := contracts
	contracts = []
	for c in old:
		if c["expires"] > 0 or c["id"] == "s_probe":
			continue
		var n := _open(c)
		for q in STORY:
			if q["id"] == c["id"]:
				n["money"] = q["money"]
		if c["locked"] and c["owner"] >= 0:
			n["done"][int(c["owner"])] = maxi(1, week - 1)
		contracts.append(n)
	_add_program()
	bets = [{}, {}]
	var first := (week - 1) * 7
	for i in 7:
		events.erase(first + i)
	var kept := offers
	_plan_week()
	offers = kept
	for i in 2:
		_go_to(i, float(first))
	news.clear()


## Spielstände vor dem Mondprogramm: Landeprobe und Rückkehr werden Pflicht. Wer schon gelandet ist, behält das.
## Offene Meilensteine, deren Spezialteil es dort nicht mehr gibt, bekommen ein neues.
func _add_program() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value, "mondprogramm"])
	for c in contracts:
		if c.has("item") and STORY_ITEMS.has(c["id"]) and c["done"] == [0, 0] and not c["item"]["base"] in STORY_ITEMS[c["id"]][1]:
			_add_item(c, STORY_ITEMS[c["id"]], rng)
	var moon := find("moon")
	for s in STORY:
		if s["id"] == "s_probe" and find("s_probe").is_empty():
			contracts.insert(contracts.find(moon), _open(s))
		elif s["id"] == "moon" and moon["owner"] < 0:
			moon["req"] = s["req"].duplicate()
