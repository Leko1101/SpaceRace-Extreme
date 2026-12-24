extends RefCounted
## Markt: erzeugt Spezialteile mit Seltenheit und Traits.

const Parts = preload("res://scripts/parts.gd")
const Style = preload("res://scripts/style.gd")

const TIERS: Array[String] = ["", "Selten", "Episch", "Legendär", "Einzelstück"]
const TIER_COLORS: Array[Color] = Style.TIERS

## [schwächster, stärkster Wert]. kinds = für welche Teilearten der Trait möglich ist.
const GOOD := {
	"thrust": {"name": "Schub", "tag": "Turbo", "range": [0.10, 0.60], "kinds": ["engine", "booster"]},
	"ve": {"name": "Effizienz", "tag": "Sparfuchs", "range": [0.05, 0.25], "kinds": ["engine", "booster"]},
	"after": {"name": "Nachbrenner 10 s: Schub", "tag": "Inferno", "range": [0.50, 1.20], "kinds": ["engine"]},
	"luck": {"name": "Glücksbringer: Auftragsgeld", "tag": "Kleeblatt", "range": [0.05, 0.30], "kinds": ["engine", "tank", "sidetank", "booster", "legs", "chute", "payload", "shield"]},
	"light": {"name": "Leichter", "tag": "Feder", "range": [0.20, 0.70], "kinds": ["engine", "tank", "sidetank", "legs", "payload", "shield"]},
	"fuel": {"name": "Treibstoff", "tag": "Mega", "range": [0.10, 0.45], "kinds": ["tank", "sidetank", "booster"]},
	"tough": {"name": "Landetempo", "tag": "Fels", "range": [3.0, 12.0], "kinds": ["legs"], "unit": "m/s"},
	"fast": {"name": "Öffnet früher", "tag": "Blitz", "range": [60.0, 250.0], "kinds": ["chute"], "unit": "m/s"},
	"soft": {"name": "Größerer Schirm", "tag": "Wolke", "range": [0.20, 1.00], "kinds": ["chute"]},
	"life": {"name": "Zweites Leben: übersteht einen Absturz auf der Erde", "tag": "Katze", "range": [1.0, 1.0], "kinds": ["engine", "tank", "sidetank", "legs", "chute", "shield"], "min_tier": 2, "plain": true},
	"yield": {"name": "Ertrag", "tag": "Goldesel", "range": [0.30, 1.50], "kinds": ["payload"]},
}
const BAD := {
	"heavy": {"name": "Schwerer", "range": [0.15, 0.50], "kinds": ["engine", "tank", "sidetank", "legs", "payload", "chute", "shield"]},
	"weak": {"name": "Weniger Schub", "range": [0.08, 0.20], "kinds": ["engine", "booster"]},
	"thirsty": {"name": "Durstig", "range": [0.04, 0.12], "kinds": ["engine", "booster"]},
	"leaky": {"name": "Weniger Treibstoff", "range": [0.08, 0.20], "kinds": ["tank", "sidetank", "booster"]},
	"monday": {"name": "Montagsmodell, montags weniger Schub", "range": [0.20, 0.60], "kinds": ["engine"]},
	"cranky": {"name": "Zickig (Fehlzündung)", "range": [0.15, 0.50], "kinds": ["engine"]},
}
## Nur bei Einzelstücken.
const UNIQUE_TEXT := {
	"regen": "Füllt sich im All langsam von selbst",
	"phoenix": "Übersteht jeden Absturz auf der Erde",
	"golden": "Fundstücke vom Wrack sind episch",
}
## Jedes gibt es nur einmal. Geht eines verloren, taucht es wieder auf dem Markt auf.
const UNIQUES := {
	"schwamm": {"name": "Der Schwamm", "base": "tank_m", "min": 2400, "story": "Niemand weiß, woher der Treibstoff kommt.", "traits": [["regen", 0.05], ["fuel", 0.3], ["recover", 0.9]]},
	"komet": {"name": "Kometenherz", "base": "luna", "min": 4000, "story": "Aus einem Meteoriten gefräst.", "traits": [["thrust", 1.0], ["ve", 0.15], ["recover", 0.9]]},
	"phoenix": {"name": "Phönix", "base": "kapsel", "min": 2200, "story": "Wurde schon elfmal zusammengeklebt.", "traits": [["phoenix", 1.0], ["light", 0.3], ["recover", 0.9]]},
	"goldfinger": {"name": "Goldfinger", "base": "greifarm", "min": 1800, "story": "Greift nie daneben.", "traits": [["golden", 1.0], ["light", 0.5], ["recover", 0.9]]},
	"auge": {"name": "Das Auge", "base": "messgeraet", "min": 1500, "story": "Es blinzelt nicht.", "traits": [["yield", 2.0], ["light", 0.5], ["recover", 0.9]]},
	"riese": {"name": "Kleiner Riese", "base": "titan", "min": 4500, "story": "Passt in keine Schublade.", "traits": [["light", 0.7], ["after", 1.0], ["recover", 0.9]]},
}
## Einzelstücke, die ihr euch verdient, statt sie zu kaufen, siehe directions.gd. Auf den Markt kommt so eins nur, wenn es verloren ging.
const REWARDS := {
	"polarstern": {"name": "Polarstern", "base": "luna", "min": 3500, "story": "Aus zwei Forschungsprojekten entstanden.", "traits": [["ve", 0.25], ["thrust", 0.5], ["recover", 0.9]]},
	"fass": {"name": "Fass ohne Boden", "base": "tank_l", "min": 2800, "story": "Aus zwei Industrieprojekten entstanden.", "traits": [["fuel", 0.4], ["light", 0.6], ["recover", 0.9]]},
	"stube": {"name": "Gute Stube", "base": "kapsel_l", "min": 2600, "story": "Aus zwei Wohnprojekten entstanden.", "traits": [["light", 0.5], ["luck", 0.2], ["recover", 0.9]]},
}
## Welche Nachteile sich mit einem Vorteil beißen würden.
const CONFLICTS := {"thrust": "weak", "ve": "thirsty", "light": "heavy", "fuel": "leaky"}

const POOLS := [
	["funke", "tank_s", "tank_m", "messgeraet", "schirm", "booster"],
	["funke", "merkur", "tank_m", "tank_l", "wespe", "seitentank", "satellit", "booster", "schirm", "hitzeschild"],
	["luna", "merkur", "tank_l", "tank_m", "beine", "titan", "tank_xl", "seitentank", "wespe", "satellit"],
]
const BASE_PRICE := {
	"funke": 120, "tank_s": 80, "tank_m": 150, "messgeraet": 100, "schirm": 100, "booster": 180,
	"merkur": 400, "tank_l": 500, "satellit": 300, "luna": 2500, "beine": 3000, "titan": 1300,
	"wespe": 300, "hitzeschild": 250, "seitentank": 400, "tank_xl": 900,
}


static func offers_for(week: int, seed_value: int, unique := "") -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value, "markt", week])
	var tiers := [1]
	if week == 2:
		tiers = [1, 1]
	elif week == 3:
		tiers = [1, 2]
	elif week > 3:
		tiers = [1, 2, 3] if rng.randf() < 0.65 else [1, 2, 2]
	var out: Array = []
	var used: Array = []
	for i in tiers.size():
		var pool: Array = POOLS[clampi((week - 1) / 2, 0, 2)].filter(func(b: String) -> bool: return not (b in used))
		var base: String = pool[rng.randi_range(0, pool.size() - 1)]
		used.append(base)
		var item := make_item("x%d_%d" % [week, i], base, tiers[i], rng)
		out.append({"item": item, "price": int(BASE_PRICE[base] * [0.0, 1.0, 2.0, 3.5][tiers[i]] / 10.0) * 10, "sold": -1})
	if unique != "":
		out[-1] = {"item": make_unique(unique), "price": unique_data(unique)["min"], "sold": -1}
	return out


static func unique_data(key: String) -> Dictionary:
	return UNIQUES[key] if UNIQUES.has(key) else REWARDS[key]


static func make_unique(key: String) -> Dictionary:
	var u := unique_data(key)
	return {"uid": "q_" + key, "base": u["base"], "tier": 4, "name": u["name"], "unique": key, "story": u["story"],
		"traits": u["traits"].map(func(t: Array) -> Dictionary: return {"id": t[0], "value": t[1]})}


static func make_item(uid: String, base: String, tier: int, rng: RandomNumberGenerator) -> Dictionary:
	var kind: String = Parts.PARTS[base]["kind"]
	var good: Array = GOOD.keys().filter(func(k: String) -> bool:
		return kind in GOOD[k]["kinds"] and tier >= GOOD[k].get("min_tier", 1) and not (k == "yield" and base == "fracht"))
	var traits: Array = []
	var best_tag := ""
	var best_roll := -1.0
	for i in mini(tier, good.size()):
		var id: String = good.pop_at(rng.randi_range(0, good.size() - 1))
		var roll := _roll(tier, rng)
		traits.append({"id": id, "value": _value(GOOD[id]["range"], roll)})
		if roll > best_roll:
			best_roll = roll
			best_tag = GOOD[id]["tag"]
	if rng.randf() < [0.0, 0.7, 0.9, 1.0][tier]:
		traits.append({"id": "recover", "value": snappedf(lerpf(0.2, 0.95, _roll(tier, rng)), 0.05)})
	if rng.randf() < [0.0, 1.0, 0.5, 0.0][tier]:
		var have: Array = traits.map(func(t: Dictionary) -> String: return t["id"])
		var bad: Array = BAD.keys().filter(func(k: String) -> bool:
			if not (kind in BAD[k]["kinds"]):
				return false
			for g in have:
				if CONFLICTS.get(g, "") == k:
					return false
			return true)
		if not bad.is_empty():
			var id: String = bad[rng.randi_range(0, bad.size() - 1)]
			traits.append({"id": id, "value": _value(BAD[id]["range"], rng.randf() * (1.0 if tier == 1 else 0.6))})
	return {"uid": uid, "base": base, "tier": tier, "traits": traits, "name": "%s „%s“" % [Parts.PARTS[base]["name"], best_tag]}


static func _roll(tier: int, rng: RandomNumberGenerator) -> float:
	return rng.randf_range([0.0, 0.0, 0.3, 0.6][tier], [0.0, 0.5, 0.8, 1.0][tier])


static func _value(span: Array, roll: float) -> float:
	var v := lerpf(span[0], span[1], roll)
	return roundf(v) if span[1] > 2.0 else snappedf(v, 0.01)


## Trägt das Teil mit seinen veränderten Werten in den Katalog ein.
static func register(item: Dictionary) -> void:
	var p: Dictionary = Parts.PARTS[item["base"]].duplicate()
	p["base"] = item["base"]
	p["name"] = item["name"]
	p["tier"] = int(item["tier"])
	p["traits"] = item["traits"]
	if item.has("unique"):
		p["unique"] = item["unique"]
	for t in item["traits"]:
		var v: float = t["value"]
		match t["id"]:
			"thrust": p["thrust"] *= 1.0 + v
			"weak": p["thrust"] *= 1.0 - v
			"ve": p["ve"] *= 1.0 + v
			"thirsty": p["ve"] *= 1.0 - v
			"light": p["mass"] *= 1.0 - v
			"heavy": p["mass"] *= 1.0 + v
			"fuel": p["fuel"] *= 1.0 + v
			"leaky": p["fuel"] *= 1.0 - v
			_: p[t["id"]] = v
	Parts.special[item["uid"]] = p


## [Text, gut?] für jeden Trait.
static func trait_lines(item: Dictionary) -> Array:
	var out: Array = []
	for t in item["traits"]:
		var v: float = t["value"]
		if t["id"] == "recover":
			out.append(["Peilsender: %d %% Bergungschance" % roundi(v * 100.0), true])
		elif UNIQUE_TEXT.has(t["id"]):
			out.append([UNIQUE_TEXT[t["id"]], true])
		elif GOOD.has(t["id"]) and GOOD[t["id"]].has("plain"):
			out.append([GOOD[t["id"]]["name"], true])
		elif GOOD.has(t["id"]):
			var g: Dictionary = GOOD[t["id"]]
			out.append(["%s %s" % [g["name"], "+%d m/s" % int(v) if g.has("unit") else ("-%d %%" if t["id"] == "light" else "+%d %%") % roundi(v * 100.0)], true])
		else:
			out.append(["%s: %d %%" % [BAD[t["id"]]["name"], roundi(v * 100.0)], false])
	return out
