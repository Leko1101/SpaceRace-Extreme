extends RefCounted
## Schätzt, ob ein Spieler mit seiner Technik einen Auftrag schaffen kann.
## Grundlage ist das Δv der besten von einigen Standardraketen, geflogen wird dafür nicht.

const Parts = preload("res://scripts/parts.gd")

const DESIGNS := [
	["tank_s", "funke"], ["tank_s", "tank_s", "funke"], ["tank_m", "funke"], ["tank_m", "tank_s", "funke"], ["tank_m", "tank_m", "merkur"],
	["tank_s", "funke", "trenner", "tank_m", "funke"], ["tank_s", "funke", "trenner", "tank_m", "tank_m", "merkur"], ["tank_m", "funke", "trenner", "tank_m", "tank_m", "merkur"],
	["tank_m", "funke", "trenner", "tank_l", "merkur"], ["tank_m", "wespe", "trenner", "tank_l", "merkur"], ["tank_m", "wespe", "trenner", "tank_m", "tank_m", "merkur"], ["tank_m", "luna", "trenner", "tank_l", "merkur", "seitentank"], ["tank_m", "luna", "trenner", "tank_l", "merkur"], ["tank_m", "tank_s", "luna", "trenner", "tank_l", "tank_s", "merkur"],
]


## Was ein Auftrag verlangt: [Δv, Schwierigkeit 0 bis 4, Flugtage, nötiges Teil]
static func need(c: Dictionary) -> Array:
	if c.has("need"):
		return c["need"]
	match c["type"]:
		"alt": return [alt_dv(c["alt"]), 0, 0.05, "schirm" if c.get("ret", false) else ""]
		"measure":
			if c["body"] == 1:
				return [2050.0, 3, 1.7, ""]
			return [alt_dv(c["lo"]), 0, 0.05, ""]
		"signal": return [2050.0, 3, 1.7, ""]
		"speed": return [c["v"] * 1.7 + 150.0, 0, 0.03, ""]
		"space": return [1500.0, 0, 0.12, "schirm"]
		"orbit": return [1700.0, 1, 0.4, "schirm" if c.get("ret", false) else ""]
		"sat": return [2250.0, 3, 1.8, "satellit"] if c["body"] == 1 else [1700.0 + c["lo"] / 1500.0, 1, 0.5, "satellit"]
		"dock": return [1980.0, 2, 0.4, "fracht" if c["target"] == "station" else ""]
		"net": return [1730.0, 1, 0.5, "satellit"]
		"rescue": return [2150.0, 2, 0.6, "kapsel_l"]
		"salvage": return [2150.0, 2, 0.6, "greifarm"]
		"spot": return [maxf(380.0, 300.0 + absf(c["pos"]) * 0.05), 1, 0.05, "schirm"]
		"tour": return [alt_dv(c["alt"]), 0, 0.06, "schirm"]
		"soi": return [2250.0, 3, 3.4, "hitzeschild"]
	return [2500.0, 4, 1.8, "beine" if c["id"] == "moon" else ""]


## Δv für einen Flug auf diese Höhe. Bis 4 km an echten Startflügen gemessen.
static func alt_dv(h: float) -> float:
	if h < 4000.0:
		return 460.0 - 64.0 * (4.0 - h / 1000.0)
	return 480.0 + 30.0 * (h / 1000.0 - 4.0) if h < 25000.0 else minf(1250.0 + (h - 25000.0) / 250.0, 1950.0)


static func best_dv(p: RefCounted, extra: String) -> float:
	if extra != "" and not p.owns(extra):
		return 0.0
	var best := 0.0
	for d in DESIGNS:
		if not d.all(func(id: String) -> bool: return p.owns(id)):
			continue
		var stats := Parts.stage_stats(["kapsel", "messgeraet"] + ([extra] if extra != "" else []) + d, p.levels)
		if stats[0]["mass"] > p.pad_limit() or stats[0]["twr"] < 1.15:
			continue
		var dv := 0.0
		for s in stats:
			dv += s["dv"]
		best = maxf(best, dv)
	return best


## Leerer Text heißt: machbar. Sonst steht da, was fehlt.
static func missing(p: RefCounted, c: Dictionary) -> String:
	var n := need(c)
	# Der Fallschirm ist nach dem ersten Flug bezahlt und zählt deshalb nicht als Hürde.
	var extra: String = n[3] if n[3] != "schirm" or p.owns("schirm") else ""
	if extra != "" and not p.owns(extra):
		return "%s fehlt" % Parts.PARTS[extra]["name"]
	return "" if best_dv(p, extra) >= n[0] else "Rakete zu schwach"
