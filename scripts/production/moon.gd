extends RefCounted
## Die drei Ketten der Mondbasis, je ein Schritt: Eine Mine fördert, eine Fabrik macht daraus die Ware.
## Läuft nur, wenn in Mine oder Fabrik jemand arbeitet. Direkte Nachbarn schaffen mehr.

## Ware -> [Rohstoff, Fabrik]
const CHAINS := {"treibstoff": ["eis", "raffinerie"], "bauteile": ["metall", "werk"], "schmuck": ["kristall", "atelier"]}
const RAW := {"eis": "Eis", "metall": "Metall", "kristall": "Kristalle"}
const NAMES := {"treibstoff": "Treibstoff", "bauteile": "Bauteile", "schmuck": "Schmuck"}
const MINES := ["mine", "bergwerk"]
const BIG := 2.0                    # so viel mehr fördert das Bergwerk
const NEAR := 1.5                   # Mine und Fabrik direkt nebeneinander
const PAIR := 1.5                   # zwei oder mehr Leute an einer Kette
const MORE := 1.5                   # Richtung Industrie: mehr Waren
const BETTER := 1.25                # Richtung Forschung: wertvollere Waren


## Ausgangslage für production/index.gd, je nach Richtung der Basis.
static func chains(kind: String) -> Dictionary:
	var out := {}
	for g in CHAINS:
		out[g] = {"name": NAMES[g], "price": BETTER if kind == "forschung" else 1.0, "factor": MORE if kind == "industrie" else 1.0, "extra": 0.0, "alone": false}
	return out


## Waren je Woche aus einer Kette, für den Grundriss in projects/moonbase.gd. out sammelt Hinweise je Modul.
## Ohne crew zählt überall eine Durchschnittskraft.
static func output(base, good: String, list: Array, out: Dictionary, staff: Dictionary, crew) -> float:
	var chain: Dictionary = base.chains[good]
	var raw: String = CHAINS[good][0]
	var plant: String = CHAINS[good][1]
	var on := func(m: Dictionary) -> bool: return not m["uid"] in out["dark"]
	var plants: Array = list.filter(func(m: Dictionary) -> bool: return m["type"] == plant and on.call(m))
	var mines: Array = list.filter(func(m: Dictionary) -> bool: return m["type"] in MINES and on.call(m) and not base.ore(m["x"]).is_empty() and base.ore(m["x"])[0] == raw)
	if mines.is_empty() and chain["extra"] <= 0.0:
		for m in plants:
			out["notes"][m["uid"]].append("Wartet auf %s: Es fehlt eine Mine" % RAW[raw])
		return 0.0
	for m in mines:
		out["notes"][m["uid"]].append("Fördert %s%s" % [RAW[raw], "" if not plants.is_empty() else ", es fehlt: %s" % base.types[plant]["name"]])
	if plants.is_empty():
		return 0.0
	var sum: float = chain["extra"]
	for m in mines:
		var near: bool = base.around(list, m).any(func(o: Dictionary) -> bool: return o in plants)
		if near:
			out["notes"][m["uid"]].append("Fabrik daneben: 50 % mehr")
		sum += base.ore(m["x"])[1] * (BIG if m["type"] == "bergwerk" else 1.0) * (NEAR if near else 1.0) * (base.FINE if m.get("fine", false) else 1.0)
	if not crew is Dictionary:
		var hands: Array = (mines + plants).filter(func(m: Dictionary) -> bool: return staff.has(m["uid"]))
		if hands.is_empty() and not chain["alone"]:
			for m in mines + plants:
				out["notes"][m["uid"]].append("Steht still: Hier arbeitet niemand")
			return 0.0
		var work := 1.0 if chain["alone"] else 0.0      # weniger als ohne Leute wird es durch niemanden
		for m in hands:
			work = maxf(work, crew.miner(staff[m["uid"]], m, base.around(list, m), staff, out["notes"][m["uid"]]))
		sum *= work * (PAIR if hands.size() > 1 else 1.0)
	return sum * chain["factor"]
