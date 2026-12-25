extends RefCounted
## Verfolgt während eines Fluges, welche Aufträge erfüllt werden.

const Parts = preload("res://scripts/parts.gd")
const Ship = preload("res://scripts/ship.gd")
const Campaign = preload("res://scripts/campaign.gd")

var campaign: Campaign
var player := 0
var met := {}                       # Auftrag -> Bedingung erfüllt (Rückkehr kann noch fehlen)
var timers := {}
var done: Array = []                # in diesem Flug erfüllte Aufträge
var pays := {}                      # Auftrag -> [Geld, Wissen, Spezialteil]
var finds: Array = []               # in diesem Flug entdeckte Zonen: [Name, Wissen]
var fresh: Array = []               # neue Ereignisse für die Anzeige
var launch_clock := 0.0
var landing := 0.0                  # vorhergesagter Landepunkt
var pilot := ""                     # wer aus der Besatzung mitfliegt


func _init(c: Campaign, p: int) -> void:
	campaign = c
	player = p
	launch_clock = c.aloft[p].get("day", c.day())


func clock(ship: Ship) -> float:
	return launch_clock + ship.t / Campaign.DAY


## Läuft nach jedem Simulationsschritt, damit beim Vorspulen nichts verpasst wird.
func step(ship: Ship, dt: float) -> void:
	for c in campaign.contracts:
		if done.has(c["id"]) or not campaign.is_open(c):
			continue
		var id: String = c["id"]
		if not met.has(id) and _check(c, ship, dt):
			met[id] = true
			if c.get("ret", false) and _brings_home(c, ship):
				fresh.append("%s: jetzt sicher landen!" % c["name"])
		if met.has(id) and (not c.get("ret", false) or (ship.outcome == "recovered" and _brings_home(c, ship))):
			_report(c, ship)
	if ship.has_payload("messgeraet"):
		var alt := ship.altitude()
		var prog := campaign.progs[player]
		for z in Parts.ZONES:
			if not prog.zones.has(z["id"]) and z["body"] == ship.body and alt >= z["lo"] and alt <= z["hi"]:
				prog.zones[z["id"]] = true
				var gain := int(z["wissen"] * (1.0 + Parts.part(ship.find_payload("messgeraet")).get("yield", 0.0)) * (1.5 if pilot == "sanna" else 1.0))
				prog.wissen += gain
				finds.append([z["name"], gain])
				fresh.append("Entdeckung: %s  +%d Wissen" % [z["name"], gain])


## Rückkehraufträge brauchen eine Besatzung. Bergungsgut darf auch eine Sonde heimbringen.
static func _brings_home(c: Dictionary, ship: Ship) -> bool:
	return ship.crewed() or c["type"] == "salvage"


## Auftragsbonus aus Glücksbringern, Komfort und Sitzplätzen.
static func bonus(c: Dictionary, ship: Ship) -> float:
	var b := ship.luck()
	if c["type"] == "tour" or c.has("g"):
		b += comfort(ship, c.get("g", Campaign.COMFORT_G)) * (1.5 if ship.free_seats() > 0 else 1.0) - 1.0
	return b


## Zufriedenheit der Gäste: 1 = volles Geld, je g über der Grenze 20 % weniger. Ein Auftrag mit Gästen nennt seine Grenze unter "g".
static func comfort(ship: Ship, limit: float = Campaign.COMFORT_G) -> float:
	return clampf(1.0 - 0.2 * (ship.max_g - limit), 0.3, 1.0)


func _report(c: Dictionary, ship: Ship) -> void:
	var pay := campaign.complete(player, c["id"], launch_clock, bonus(c, ship), 0.5 if pilot == "sanna" and c["type"] in ["measure", "space"] else 0.0)
	if pay.is_empty():
		return
	done.append(c["id"])
	pays[c["id"]] = pay
	fresh.append("%s erfüllt!  +%d €" % [c["name"], pay[0]] + ("  +%d Wissen" % pay[1] if pay[1] > 0 else ""))


func _check(c: Dictionary, ship: Ship, dt: float) -> bool:
	match c["type"]:
		"alt": return ship.max_alt >= c["alt"]
		"measure":
			var alt := ship.altitude()
			return ship.body == c["body"] and alt >= c["lo"] and alt <= c["hi"] and ship.has_payload("messgeraet")
		"speed": return ship.at_home() and ship.altitude() < 10000.0 and ship.speed() >= c["v"]
		"space":
			var free: bool = ship.at_home() and ship.altitude() > Ship.ATMO and ship.thrust_now <= 0.0 and ship.has_payload("messgeraet")
			timers[c["id"]] = timers.get(c["id"], 0.0) + dt if free else 0.0
			return timers[c["id"]] >= c["secs"]
		"orbit": return ship.flags.has("orbit")
		"soi": return ship.flags.has("soi")
		"dock": return ship.flags.has("dock_" + c["target"]) and (not c.has("g") or ship.crewed())
		"rescue": return ship.flags.has("pick_notruf")
		"salvage": return ship.flags.has("pick_wrack")
		"net": return campaign.progs[player].net_size() >= int(c["count"])
		"signal": return ship.body == Ship.MOND and ship.altitude() <= c["hi"] and ship.far_side()
		"land": return ship.flags.has("moon") and (c["id"] != "moon" or ship.crewed() and not done.has("s_probe"))
		"spot": return ship.outcome == "recovered" and absf(ship.ground_pos() - c["pos"]) <= c["radius"]
		"tour": return ship.max_alt >= c["alt"] and ship.crewed()
	return ship.challenges.values().any(func(h) -> bool: return h.fulfils(ship, c))


## Satellit aussetzen. Gibt eine Meldung zurück.
func release_satellite(ship: Ship) -> String:
	if not ship.has_payload("satellit"):
		return "Kein Satellit an Bord"
	var o := ship.orbit()
	var floor_alt: float = Ship.Bodies.atmo(ship.body)
	var roof := Ship.orbit_roof(ship.body)
	if o[1] < floor_alt or o[0] > roof:
		return "Noch kein stabiler Orbit"
	var uid := ship.remove_payload("satellit")
	var prog := campaign.progs[player]
	# Er bleibt dort im All, wo er ausgesetzt wurde: auf einer Kreisbahn in mittlerer Höhe.
	var height: float = (o[0] + o[1]) * 0.5
	var r: float = Ship.RADIUS[ship.body] + height
	var start := wrapf(atan2(ship.y, ship.x) + sqrt(Ship.MU[ship.body] / (r * r * r)) * ship.now(), -PI, PI)
	var group := prog.add_sat(ship.body, height, 1.0 + Parts.part(uid).get("yield", 0.0), start, player)
	if prog.items.has(uid):
		campaign.lose_item(uid)
	var hit := false
	for c in campaign.contracts:
		if c["type"] == "sat" and campaign.is_open(c) and c["body"] == ship.body and o[1] >= c["lo"] and o[0] <= c["hi"]:
			_report(c, ship)
			hit = true
	campaign.log_events.append(["satellite", player, {"ap": o[0], "pe": o[1], "body": ship.body, "contract": hit, "group": group}])
	if group >= campaign.Progress.NET_SIZE:
		return "Satellitennetz mit %d Satelliten: 50 %% mehr Geld!" % group
	return "Satellit ausgesetzt. Fürs Netz: %d von %d auf dieser Höhe" % [group, campaign.Progress.NET_SIZE]


## Text für die Fluganzeige: [Text, erfüllt]
func progress_text(c: Dictionary, ship: Ship) -> Array:
	var ok := met.has(c["id"])
	var s: String = c["name"]
	if c["type"] == "space" and not ok:
		s += "  %d/%d s" % [int(timers.get(c["id"], 0.0)), int(c["secs"])]
	elif c["type"] == "sat":
		var o := ship.orbit()
		ok = c["body"] == ship.body and o[1] >= c["lo"] and o[0] <= c["hi"]
		s += "  %s bis %s" % [Campaign.km(c["lo"]), Campaign.km(c["hi"])]
	elif c["type"] == "measure" and Ship.Bodies.is_home(int(c["body"])):
		s += "  %s bis %s" % [Campaign.km(c["lo"]), Campaign.km(c["hi"])]
	elif c["type"] == "alt":
		s += "  ab %s" % Campaign.km(c["alt"])
	elif c["type"] == "signal":
		s += "  unter %s auf der Rückseite" % Campaign.km(c["hi"])
	elif c["type"] == "tour":
		s += "  ab %s, Komfort %d %%" % [Campaign.km(c["alt"]), roundi(comfort(ship) * 100.0)]
	elif c.has("g"):
		s += "  bis %s g, Komfort %d %%" % [String.num(c["g"], 1).replace(".", ","), roundi(comfort(ship, c["g"]) * 100.0)]
	elif c["type"] == "spot":
		s += "  %s, Kurs %s daneben" % [Campaign.place(c["pos"]).trim_suffix(" der Rampe"), Campaign.km(snappedf(absf(landing - c["pos"]), 100.0))]
	elif c["type"] == "rescue" and not ok:
		s += "  in 90 km" if ship.free_seats() > 0 else ": braucht die Große Kapsel"
	elif c["type"] == "salvage" and not ok:
		s += "  in 120 km" if ship.has_arm() else ": braucht den Greifarm"
	elif c["type"] == "net":
		s += "  %d/%d" % [campaign.progs[player].net_size(), int(c["count"])]
	elif c["type"] == "speed":
		s += "  %d m/s" % int(c["v"])
	if ok and c.get("ret", false):
		s += ": jetzt landen" if _brings_home(c, ship) else ": braucht eine Kapsel"
	return [s, ok]
