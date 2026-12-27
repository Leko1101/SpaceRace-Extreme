extends RefCounted
## Teilekatalog, Forschung und Meilensteine.
## Einheiten: Tonnen, Kilonewton, Meter, Sekunden. ve = Ausströmgeschwindigkeit in m/s.

const PARTS := {
	"kapsel": {"name": "Kapsel", "kind": "capsule", "mass": 0.8, "h": 1.6, "w": 1.2},
	"kapsel_l": {"name": "Große Kapsel", "kind": "capsule", "mass": 1.6, "h": 2.2, "w": 1.7, "seats": 2},
	"kapsel_xl": {"name": "Reisekapsel", "kind": "capsule", "base": "kapsel_l", "mass": 2.4, "h": 2.2, "w": 1.7, "seats": 5, "luck": 0.2},   # sieht aus wie die Große Kapsel und zählt überall als solche
	"sonde": {"name": "Sonde", "kind": "capsule", "mass": 0.3, "h": 0.8, "w": 1.0},
	"tank_s": {"name": "Tank S", "kind": "tank", "mass": 0.07, "fuel": 0.5, "h": 1.0, "w": 1.2},
	"tank_m": {"name": "Tank M", "kind": "tank", "mass": 0.18, "fuel": 1.5, "h": 2.6, "w": 1.2},
	"tank_l": {"name": "Tank L", "kind": "tank", "mass": 0.42, "fuel": 4.0, "h": 4.4, "w": 1.7},
	"tank_xl": {"name": "Tank XL", "kind": "tank", "mass": 0.95, "fuel": 10.0, "h": 6.4, "w": 2.2},
	"seitentank": {"name": "Seitentank-Paar", "kind": "sidetank", "mass": 0.16, "fuel": 2.0, "h": 0.0, "w": 0.6},
	"wespe": {"name": "Triebwerk Wespe", "kind": "engine", "mass": 0.1, "thrust": 12.0, "ve": 1900.0, "atm_loss": 0.4, "h": 0.6, "w": 0.55},
	"funke": {"name": "Triebwerk Funke", "kind": "engine", "mass": 0.25, "thrust": 40.0, "ve": 1300.0, "atm_loss": 0.1, "h": 0.8, "w": 0.7},
	"merkur": {"name": "Triebwerk Merkur", "kind": "engine", "mass": 0.8, "thrust": 120.0, "ve": 1700.0, "atm_loss": 0.1, "h": 1.3, "w": 1.1},
	"luna": {"name": "Triebwerk Luna (Vakuum)", "kind": "engine", "mass": 0.3, "thrust": 30.0, "ve": 2300.0, "atm_loss": 0.6, "h": 1.1, "w": 1.0},
	"titan": {"name": "Triebwerk Titan", "kind": "engine", "mass": 2.0, "thrust": 350.0, "ve": 1800.0, "atm_loss": 0.1, "h": 1.8, "w": 1.6},
	"testtriebwerk": {"name": "Triebwerk Nova", "kind": "engine", "mass": 1.2, "thrust": 45.0, "ve": 3000.0, "atm_loss": 0.8, "h": 1.6, "w": 1.3},   # gibt es nur aus der Versuchswerft, siehe projects/shipyard.gd
	"trenner": {"name": "Stufentrenner", "kind": "decoupler", "mass": 0.05, "h": 0.3, "w": 1.3},
	"booster": {"name": "Booster-Paar", "kind": "booster", "mass": 0.4, "fuel": 2.0, "thrust": 120.0, "ve": 1200.0, "h": 0.0, "w": 0.6},
	"beine": {"name": "Landebeine", "kind": "legs", "mass": 0.15, "h": 0.0, "w": 0.0},
	"schirm": {"name": "Fallschirm", "kind": "chute", "mass": 0.08, "h": 0.0, "w": 0.0},
	"duesen": {"name": "Steuerdüsen", "kind": "rcs", "mass": 0.06, "gas": 0.12, "h": 0.0, "w": 0.0},
	"hitzeschild": {"name": "Hitzeschild", "kind": "shield", "mass": 0.15, "h": 0.0, "w": 0.0},
	"greifarm": {"name": "Greifarm", "kind": "arm", "mass": 0.25, "h": 0.0, "w": 0.0},
	"messgeraet": {"name": "Messgerät", "kind": "payload", "mass": 0.1, "h": 0.4, "w": 1.1},
	"satellit": {"name": "Satellit", "kind": "payload", "mass": 0.3, "h": 1.0, "w": 1.1},
	"fracht": {"name": "Fracht", "kind": "payload", "mass": 0.5, "h": 1.1, "w": 1.2},
	"modul": {"name": "Stationsmodul", "kind": "payload", "mass": 0.7, "h": 2.2, "w": 1.7},   # gebaute Module stehen in special, siehe projects/project.gd
}

const INFO := {
	"kapsel": "Mit Besatzung: nötig für Rückkehraufträge, Touristen und die Mondlandung.",
	"kapsel_l": "Zwei freie Plätze: nötig für Rettungen, Touristen zahlen 50 % mehr.",
	"kapsel_xl": "Wie die Große Kapsel, aber mit fünf Plätzen und 20 % mehr Geld aus jedem Auftrag.",
	"hitzeschild": "Lässt nur 30 % der Hitze durch. Nötig für die Rückkehr vom Mond, gut bei schweren Rückflügen.",
	"greifarm": "Holt Bergungsgut vom Wrack (120 km). Heil zur Erde bringen, gern auch mit einer Sonde.",
	"sonde": "Leicht, aber unbemannt: keine Rückkehraufträge, keine Touristen, keine große Mondlandung.",
	"tank_xl": "Riesentank, am besten mit Titan.",
	"seitentank": "Wird zuerst geleert und fällt dann ab. Etwas mehr Luftwiderstand.",
	"wespe": "Winzig und sparsam: ideal, um Satelliten zu platzieren.",
	"duesen": "Dreht schneller. Mit Flugcomputer unter 5 km Abstand: bremst und nähert sich dem Ziel selbst.",
	"tank_s": "Kleiner Tank für die ersten Hüpfer.",
	"tank_m": "Solider Tank für Oberstufen.",
	"tank_l": "Großer Tank für die erste Stufe.",
	"funke": "Leicht und schwach. Mehrere nebeneinander gehen auch.",
	"merkur": "Kräftig: gut für die erste Stufe.",
	"luna": "Sparsam im Vakuum, schwach in der Luft: für Oberstufen.",
	"titan": "Enormer Schub für schwere Raketen.",
	"testtriebwerk": "Sehr sparsam im Vakuum, aber schwer: lohnt sich erst mit großem Tank und viel Last.",
	"trenner": "Alles darunter wird abgeworfen, wenn du die Stufe trennst.",
	"booster": "Seitliche Starthilfe für 20 s, fällt leer ab.",
	"beine": "Landung bis 12 m/s statt 6 m/s. Gehört an die oberste Stufe.",
	"schirm": "Bremst dich in der Erdatmosphäre. Öffnet unter 250 m/s.",
	"messgeraet": "Misst unterwegs automatisch: bringt Wissen und erfüllt Messaufträge.",
	"satellit": "Im stabilen Orbit aussetzen: bringt jede Woche Geld. Drei auf ähnlicher Höhe bilden ein Netz.",
	"fracht": "Zur Station (bis 2 km, höchstens 15 m/s): Euer nächstes Modul kostet dann nur die Hälfte.",
	"modul": "Bringt es zur Station: unter 2 km und 15 m/s heran, dann von Hand an seinen Platz andocken.",
}
## Andere Texte, sobald es die Mondbasis gibt.
const MOON_INFO := {
	"fracht": "Zur Station (bis 2 km, höchstens 15 m/s): 2 Bauteile, daraus entstehen Module ohne Flug.",
}
## Wohin ein Modul gehört und was dort zu tun ist, nach dem Anfang seiner Kennung (prefix in projects/). Ohne Eintrag gilt INFO.
const PLACE_INFO := {
	"l": "Bringt es zum Mond: nah am Landeplatz eurer Basis aufsetzen.",
	"h": "Bringt es zum Hotel: mit dem Ring mitfliegen, dann von Hand an seinen Platz andocken.",
	"y": "Bringt es zur Raumwerft: unter 2 km und 15 m/s heran, dann von Hand an seinen Platz andocken.",
	"r": "Bringt es zum Mars: nah am Landeplatz eurer Stadt aufsetzen.",
	"s": "Bringt es zur Sonne und setzt es dort aus. Mit Hitzeschild und dem Heck zur Sonne bleibt es kühl.",
}

const PALETTE := [
	["Tanks", ["tank_s", "tank_m", "tank_l", "tank_xl", "seitentank"]],
	["Triebwerke und Düsen", ["funke", "wespe", "merkur", "luna", "titan", "testtriebwerk", "duesen"]],
	["Aufbau", ["trenner", "booster", "beine", "schirm", "hitzeschild", "greifarm"]],
	["Kopf und Nutzlast", ["kapsel", "kapsel_l", "sonde", "messgeraet", "satellit", "fracht", "kapsel_xl"]],
]

const START_PARTS := ["kapsel", "tank_s", "funke", "messgeraet"]
const CLOSER := 1.4                 # mehrere Triebwerke rücken um so viel enger zusammen
const OVERHANG := 0.4               # so viele Meter dürfen sie zusammen breiter sein als der Tank darüber
const PAD_LIMIT: Array[float] = [2.0, 5.0, 12.0, 30.0]

## Forschung: "part" schaltet ein Teil frei, sonst ist es ein Upgrade.
## costs: je Stufe [Geld, Wissen].
## branch: gehört zum Zweig dieser Richtung und bleibt gesperrt, bis ein Projekt der Richtung beginnt. after: braucht zuerst diese Forschung.
## Zweige stehen immer am Ende und ohne "part", sonst verschenkt ein fertiges Projekt sie als günstigste Teileforschung.
const RESEARCH := [
	{"id": "schirm", "name": "Fallschirm", "part": true, "costs": [[80, 0]], "desc": "Für Rückkehraufträge: sanft zurück zur Erde."},
	{"id": "rampe", "name": "Startrampe", "costs": [[150, 0], [2000, 25], [8000, 70]], "desc": "Erlaubt schwerere Raketen: 5 t, 12 t, 30 t."},
	{"id": "tank_m", "name": "Tank M", "part": true, "costs": [[200, 0]], "desc": "1,5 t Treibstoff."},
	{"id": "schub", "name": "Schub", "costs": [[150, 0], [270, 4], [490, 8], [880, 12], [1600, 16]], "desc": "+8 % Schub je Stufe."},
	{"id": "leichtbau", "name": "Leichtbau", "costs": [[150, 0], [270, 4], [490, 8], [880, 12], [1600, 16]], "desc": "-8 % Leergewicht der Tanks je Stufe."},
	{"id": "effizienz", "name": "Effizienz", "costs": [[200, 0], [360, 5], [650, 10], [1200, 15], [2100, 20]], "desc": "+5 % Ausströmgeschwindigkeit je Stufe (mehr Δv)."},
	{"id": "sponsoren", "name": "Sponsoren", "costs": [[250, 0], [500, 0], [1000, 0], [2000, 0]], "desc": "+10 % Geld aus Aufträgen je Stufe."},
	{"id": "booster", "name": "Booster-Paar", "part": true, "costs": [[300, 0]], "desc": "Feststoffbooster: viel Schub für den Start."},
	{"id": "trenner", "name": "Stufentrenner", "part": true, "costs": [[400, 10]], "desc": "Leere Stufen abwerfen: der Schlüssel zum Orbit."},
	{"id": "computer", "name": "Flugcomputer", "costs": [[500, 15], [900, 25], [1500, 40]], "desc": "1: Lagehilfe und Startfenster. 2: sagt, wann und wie viel du zu Mond und Station zünden musst. 3: Hilfe beim Docken."},
	{"id": "satellit", "name": "Satellit", "part": true, "costs": [[700, 10]], "desc": "Nutzlast: Satelliten bringen jede Woche Geld."},
	{"id": "sonde", "name": "Sonde", "part": true, "costs": [[350, 5]], "desc": "Unbemannter Kopf: 0,3 t statt 0,8 t, aber nicht für Rückkehraufträge."},
	{"id": "wespe", "name": "Triebwerk Wespe", "part": true, "costs": [[900, 15]], "desc": "Winziges, sparsames Triebwerk für kleine Oberstufen."},
	{"id": "duesen", "name": "Steuerdüsen", "part": true, "costs": [[650, 15]], "desc": "Dreht schneller. Mit Flugcomputer übernimmt es die letzten 5 km zur Station."},
	{"id": "seitentank", "name": "Seitentanks", "part": true, "costs": [[3800, 55]], "desc": "Zusatztanks, die leer abfallen: mehr Δv ohne neue Stufe."},
	{"id": "merkur", "name": "Triebwerk Merkur", "part": true, "costs": [[800, 15]], "desc": "120 kN, starkes Triebwerk für die erste Stufe."},
	{"id": "fracht", "name": "Fracht", "part": true, "costs": [[900, 20]], "desc": "Nachschub für die Raumstation, und ihr könnt eigene Module bauen und hinaufbringen."},
	{"id": "kapsel_l", "name": "Große Kapsel", "part": true, "costs": [[1800, 30]], "desc": "Zwei freie Plätze: für Rettungen, und Touristen zahlen 50 % mehr. Wiegt 1,6 t."},
	{"id": "hitzeschild", "name": "Hitzeschild", "part": true, "costs": [[1200, 25]], "desc": "Hält 70 % der Wiedereintrittshitze ab. Vom Mond kommt man sonst kaum heil zurück."},
	{"id": "greifarm", "name": "Greifarm", "part": true, "costs": [[2000, 35]], "desc": "Holt Bergungsgut vom Wrack. Bringt einmal je Woche ein seltenes Spezialteil."},
	{"id": "tank_l", "name": "Tank L", "part": true, "costs": [[3800, 45]], "desc": "4 t Treibstoff."},
	{"id": "beine", "name": "Landebeine", "part": true, "costs": [[10000, 110]], "desc": "Landung bis 12 m/s statt 6 m/s."},
	{"id": "luna", "name": "Triebwerk Luna", "part": true, "costs": [[8500, 120]], "desc": "Sehr sparsam im Vakuum, schwach in der Luft."},
	{"id": "tank_xl", "name": "Tank XL", "part": true, "costs": [[5000, 60]], "desc": "10 t Treibstoff für schwere Raketen."},
	{"id": "titan", "name": "Triebwerk Titan", "part": true, "costs": [[8500, 80]], "desc": "350 kN für richtig große Raketen."},
	{"id": "prototyp", "branch": "forschung", "name": "Prototypen", "costs": [[1200, 40]], "desc": "Jede Rakete darf ein Teil tragen, das ihr noch nicht erforscht habt. Nur Landebeine und Luna nicht."},
	{"id": "eigenbau", "branch": "forschung", "name": "Eigenbau", "costs": [[900, 30]], "desc": "Teile kosten im Labor 30 % weniger Geld, aber 50 % mehr Wissen."},
	{"id": "serienbau", "branch": "industrie", "name": "Serienbau", "costs": [[1000, 25]], "desc": "Jedes Modul, das ihr selbst abliefert, bringt dort 1 Bauteil zurück. Aus Bauteilen entstehen Module ohne Flug."},
	{"id": "container", "branch": "industrie", "name": "Container", "costs": [[1400, 30]], "desc": "Jede Fracht zur Station bringt 4 statt 2 Bauteile, zum Bauen oder Verkaufen."},
	{"id": "bordschule", "branch": "menschen", "name": "Bordschule", "costs": [[900, 25]], "desc": "Wer an der Station andockt, bringt allen in den Modulen so viel bei wie eine ganze Arbeitswoche."},
	{"id": "kapsel_xl", "branch": "menschen", "after": "kapsel_l", "name": "Reisekapsel", "costs": [[2200, 40]], "desc": "Fünf Plätze für zahlende Gäste: 20 % mehr Geld aus jedem Auftrag. Wiegt 2,4 t, dreimal so viel wie die Kapsel."},
]
## Diese Teile gibt es nie als Prototyp, sonst wäre der Mond zu früh erreicht.
const NO_PROTOTYPE := ["beine", "luna"]
const OWN_MONEY := 0.7              # so viel kosten Teile mit Eigenbau
const OWN_SCIENCE := 1.5
const SERIES := 1                   # so viele Bauteile bringt ein abgeliefertes Modul mit Serienbau zurück
const CONTAINER := 2                # so viele Bauteile mehr stecken mit Container in einer Fracht

## Erste Male: bekommt das Team einmal, egal wer fliegt.
const MILESTONES := [
	{"id": "h1", "name": "1 km Höhe", "alt": 1000.0, "money": 60},
	{"id": "h5", "name": "5 km Höhe", "alt": 5000.0, "money": 100},
	{"id": "h10", "name": "10 km Höhe", "alt": 10000.0, "money": 150},
	{"id": "space", "name": "Weltraum (20 km)", "alt": 20000.0, "money": 250},
	{"id": "h100", "name": "100 km Höhe", "alt": 100000.0, "money": 350},
	{"id": "orbit", "name": "Stabiler Erdorbit", "money": 500},
	{"id": "soi", "name": "Mond erreicht", "money": 700},
	{"id": "morbit", "name": "Mondorbit", "money": 700},
]

## Entdeckungen mit dem Messgerät: einmal Wissen je Zone.
const ZONES := [
	{"id": "z_low", "name": "Untere Atmosphäre", "body": 0, "lo": 1000.0, "hi": 8000.0, "wissen": 5},
	{"id": "z_high", "name": "Obere Atmosphäre", "body": 0, "lo": 10000.0, "hi": 20000.0, "wissen": 10},
	{"id": "z_space", "name": "Erdnaher Weltraum", "body": 0, "lo": 20000.0, "hi": 100000.0, "wissen": 15},
	{"id": "z_deep", "name": "Tiefer Weltraum", "body": 0, "lo": 250000.0, "hi": 1.0e9, "wissen": 20},
	{"id": "z_moon", "name": "Mondnähe", "body": 1, "lo": 0.0, "hi": 100000.0, "wissen": 40},
]


## Schalter für die Mondbasis, an seit PLAYABLE in projects/moonbase.gd. Aus gelten die Regeln der Station allein, das brauchen nur noch Tests.
static var moon: bool:
	get:
		return playable.get("moonbase", false)
	set(value):
		playable["moonbase"] = value
static var playable := {}           # Bauprojekt -> spielbar? Füllt projects/index.gd aus PLAYABLE in jeder Projektdatei
static var special := {}            # Spezialteile: uid -> Teiledaten


static func part(id: String) -> Dictionary:
	return special[id] if special.has(id) else PARTS[id]


## Grundtyp, bei Spezialteilen also das Teil, auf dem sie beruhen.
static func base_of(id: String) -> String:
	return part(id).get("base", id)


## Der Eintrag einer Forschung, {} wenn es sie nicht gibt.
static func research(id: String) -> Dictionary:
	for r in RESEARCH:
		if r["id"] == id:
			return r
	return {}


## Darf dieses Teil unerforscht als Prototyp mitfliegen? Teile aus den Zweigen der Richtungen nie.
static func is_prototype(id: String) -> bool:
	return research(id).get("part", false) and not id in NO_PROTOTYPE


static func new_segment() -> Dictionary:
	return {
		"capsule": false, "cap_id": "", "side_fuel": 0.0, "side_max": 0.0, "side_dry": 0.0, "sides": 0, "regen": 0.0, "shield": false, "arm": false, "cargo": 0, "rcs": 0, "gas": 0.0, "gas_max": 0.0, "tanks": [], "engines": [], "legs": false, "chute": false,
		"leg_limit": 12.0, "chute_speed": 250.0, "chute_size": 1.0, "ids": [],
		"decoupler": false, "boosters": 0, "booster_fuel": 0.0, "booster_dry": 0.0, "booster_thrust": 0.0, "booster_flow": 0.0,
		"fuel": 0.0, "fuel_max": 0.0, "dry": 0.0, "payload": [],
	}


## Teilt den Stapel (oben nach unten) an den Stufentrennern in Stufen.
static func build_segments(stack: Array, levels: Dictionary) -> Array:
	var tank_factor: float = 1.0 - 0.08 * float(levels.get("leichtbau", 0))
	var segs: Array = []
	var cur := new_segment()
	for id in stack:
		var p := part(id)
		if p["kind"] != "decoupler":
			cur["ids"].append(id)
		match p["kind"]:
			"capsule":
				cur["capsule"] = true
				cur["cap_id"] = id
				cur["dry"] += p["mass"]
			"tank":
				cur["tanks"].append(id)
				cur["dry"] += p["mass"] * tank_factor
				cur["fuel"] += p["fuel"]
				cur["fuel_max"] += p["fuel"]
				cur["regen"] += p.get("regen", 0.0)
			"engine":
				cur["engines"].append(id)
				cur["dry"] += p["mass"]
			"booster":
				cur["boosters"] += 1
				cur["booster_fuel"] += p["fuel"]
				cur["booster_dry"] += p["mass"]
				cur["booster_thrust"] += p["thrust"]
				cur["booster_flow"] += p["thrust"] / p["ve"]
			"legs":
				cur["legs"] = true
				cur["leg_limit"] = maxf(cur["leg_limit"], 12.0 + p.get("tough", 0.0))
				cur["dry"] += p["mass"]
			"chute":
				cur["chute"] = true
				cur["chute_speed"] = maxf(cur["chute_speed"], 250.0 + p.get("fast", 0.0))
				cur["chute_size"] = maxf(cur["chute_size"], 1.0 + p.get("soft", 0.0))
				cur["dry"] += p["mass"]
			"sidetank":
				cur["sides"] += 1
				cur["side_dry"] += p["mass"] * tank_factor
				cur["side_fuel"] += p["fuel"]
				cur["side_max"] += p["fuel"]
			"rcs":
				cur["rcs"] += 1
				cur["dry"] += p["mass"]
				cur["gas"] += p["gas"]
				cur["gas_max"] += p["gas"]
			"shield":
				cur["shield"] = true
				cur["dry"] += p["mass"]
			"arm":
				cur["arm"] = true
				cur["dry"] += p["mass"]
			"payload":
				cur["payload"].append(id)
				cur["dry"] += p["mass"]
			"decoupler":
				segs.append(cur)
				cur = new_segment()
				cur["decoupler"] = true
				cur["dry"] += p["mass"]
	segs.append(cur)
	return segs


## Breite des dicksten Tanks einer Stufe, ohne Tank so breit wie die Kapsel.
static func tank_width(seg: Dictionary) -> float:
	return seg["tanks"].reduce(func(w: float, id: String) -> float: return maxf(w, part(id)["w"]), 1.2)


## So breit stehen diese Triebwerke nebeneinander. Mehrere rücken enger zusammen, als sie allein breit sind.
static func engines_width(engines: Array) -> float:
	return engines.reduce(func(w: float, id: String) -> float: return w + part(id)["w"], 0.0) / (1.0 if engines.size() < 2 else CLOSER)


## So viele von den Triebwerken dieser Stufe passen höchstens unter ihren Tank, die schmalsten zuerst gezählt. Eines passt immer.
static func engines_fit(seg: Dictionary) -> int:
	var list: Array = seg["engines"].duplicate()
	list.sort_custom(func(a: String, b: String) -> bool: return part(a)["w"] < part(b)["w"])
	while list.size() > 1 and engines_width(list) > tank_width(seg) + OVERHANG + 0.0001:
		list.pop_back()
	return list.size()


## Stehen mehr Triebwerke unter der Stufe, als nebeneinander passen?
static func crowded(seg: Dictionary) -> bool:
	return engines_fit(seg) < seg["engines"].size()


## Wo jedes Triebwerk hängt: [Mitte, Breite]. Sind es zu viele, werden sie schmaler gezeichnet, damit die Rakete in ihrem Bild bleibt.
static func engine_spots(seg: Dictionary) -> Array:
	var all := engines_width(seg["engines"])
	var k := (1.0 if seg["engines"].size() < 2 else 1.0 / CLOSER) * (minf(1.0, (tank_width(seg) + OVERHANG) / all) if crowded(seg) else 1.0)
	var x := -0.5 * seg["engines"].reduce(func(w: float, id: String) -> float: return w + part(id)["w"] * k, 0.0) as float
	var out: Array = []
	for id in seg["engines"]:
		var w: float = part(id)["w"] * k
		out.append([x + w * 0.5, w])
		x += w
	return out


static func seg_mass(seg: Dictionary) -> float:
	return seg["dry"] + seg["fuel"] + seg["side_fuel"] + seg["side_dry"] + seg["gas"] + seg["booster_fuel"] + seg["booster_dry"]


## Treibstoff für die Haupttriebwerke, samt Seitentanks.
static func seg_fuel(seg: Dictionary) -> float:
	return seg["fuel"] + seg["side_fuel"]


static func total_mass(segs: Array) -> float:
	var m := 0.0
	for s in segs:
		m += seg_mass(s)
	return m


static func seg_height(seg: Dictionary) -> float:
	var h := 0.0
	if seg["capsule"]:
		h += part(seg["cap_id"])["h"]
	if seg["decoupler"]:
		h += PARTS["trenner"]["h"]
	for id in seg["tanks"] + seg["payload"]:
		h += part(id)["h"]
	var eh := 0.0
	for id in seg["engines"]:
		eh = maxf(eh, part(id)["h"])
	return h + eh


static func total_height(segs: Array) -> float:
	var h := 0.0
	for s in segs:
		h += seg_height(s)
	return h


## Schub (kN) und Treibstofffluss (t/s) der Haupttriebwerke bei Vollgas.
static func engine_output(seg: Dictionary, levels: Dictionary, air: float, boost := false) -> Array:
	var thrust_factor: float = 1.0 + 0.08 * float(levels.get("schub", 0))
	var ve_factor: float = 1.0 + 0.05 * float(levels.get("effizienz", 0)) + float(levels.get("sparsam", 0.0))
	var force := 0.0
	var flow := 0.0
	for id in seg["engines"]:
		var p := part(id)
		var f: float = p["thrust"] * thrust_factor
		if levels.get("montag", 0) > 0:
			f *= 1.0 - p.get("monday", 0.0)
		if boost:
			f *= 1.0 + p.get("after", 0.0)
		flow += f / (p["ve"] * ve_factor)
		force += f * (1.0 - p["atm_loss"] * air)
	return [force, flow]


## Kennzahlen je Stufe, von unten (zündet zuerst) nach oben.
static func stage_stats(stack: Array, levels: Dictionary) -> Array:
	var segs := build_segments(stack, levels)
	var out: Array = []
	while not segs.is_empty():
		var seg: Dictionary = segs[-1]
		var m0 := total_mass(segs)
		var ground := out.is_empty()
		var eng := engine_output(seg, levels, 1.0 if ground else 0.0)
		var vac := engine_output(seg, levels, 0.0)
		var force: float = eng[0]
		var dv := 0.0
		# Seitentanks laufen zuerst leer und fallen dann ab.
		if vac[1] > 0.0 and seg["side_fuel"] > 0.0:
			dv += vac[0] / vac[1] * log(m0 / (m0 - seg["side_fuel"]))
			m0 -= seg["side_fuel"] + seg["side_dry"]
		var burned: float = seg["fuel"] if vac[1] > 0.0 else 0.0
		var impulse: float = burned * (vac[0] / vac[1]) if vac[1] > 0.0 else 0.0
		if seg["boosters"] > 0:
			force += seg["booster_thrust"]
			burned += seg["booster_fuel"]
			impulse += seg["booster_fuel"] * seg["booster_thrust"] / seg["booster_flow"]
		if burned > 0.0:
			dv += impulse / burned * log(m0 / (m0 - burned))
		var start_mass := total_mass(segs)
		out.append({"mass": start_mass, "dv": dv, "twr": force / (start_mass * 9.81)})
		segs.pop_back()
	return out


## Was ein Teil kann, in einem Satz. Bei Modulen steht dort, wohin sie gehören.
static func info(id: String) -> String:
	if not PARTS.has(id):
		var place: String = part(id).get("place", "")
		if PLACE_INFO.has(place):
			return PLACE_INFO[place]
		id = base_of(id)
	return MOON_INFO[id] if moon and MOON_INFO.has(id) else INFO.get(id, "")
