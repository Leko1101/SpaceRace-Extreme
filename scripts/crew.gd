extends RefCounted
## Die Besatzung: acht Bewerber mit Stärken und Macken, ihre Einteilung und was sie dazulernen.
##
## Jede Person hat eine Aufgabe (jobs): "" frei, "flug0" oder "flug1" fliegt mit diesem Spieler, sonst die Kennung eines Moduls.
## Wer in dieser Woche geflogen ist, zählt erst ab der nächsten im Modul.

const Parts = preload("res://scripts/parts.gd")
const Bodies = preload("res://scripts/bodies.gd")

const PEOPLE := {
	"juno": {"name": "Juno Albrecht", "role": "Pilotin", "good": "Landungen dürfen 3 m/s härter und schräger sein", "bad": "Ungeduldig am Boden: im Modul nur 70 %"},
	"emeka": {"name": "Emeka Obi", "role": "Ingenieur", "good": "Triebwerke holen 6 % mehr aus dem Treibstoff", "bad": "Schnarcht: Auf der Station ist sein Zimmer laut"},
	"bo": {"name": "Bo Nakamura", "role": "Lotse", "good": "Zeigt beim Andocken die beste Linie", "bad": "Redet ohne Pause: Labore neben seinem Modul bringen 25 % weniger, sein eigenes die Hälfte"},
	"sanna": {"name": "Sanna Lind", "role": "Forscherin", "good": "Messungen bringen 50 % mehr Wissen, im Labor auch", "bad": "Arbeitet nur allein gut: Mit Kollegen nebenan die Hälfte"},
	"kaya": {"name": "Kaya Demir", "role": "Geologin", "good": "Kennt sich mit Metall aus: das Werk bringt 40 % mehr", "bad": "Nimmt sich jede dritte Woche frei"},
	"theo": {"name": "Theo Marek", "role": "Koch", "good": "Alle in den Modulen neben ihm schaffen 25 % mehr", "bad": "Verträgt keine harten Starts: über 4 g fällt er eine Woche aus"},
	"rosa": {"name": "Rosa Quispe", "role": "Ärztin", "good": "Auf der Station macht sie Verletzte sofort wieder fit", "bad": "Hat Flugangst: fliegt nur zur Arbeit, nie mit euch"},
	"ines": {"name": "Ines Falk", "role": "Händlerin", "good": "Von der Station aus verhandelt sie: 30 % mehr Geld aus allen Modulen", "bad": "Gibt jede Woche 20 bis 60 € für Unsinn aus"},
}
## Kaya und Ines gehören zur Produktion auf dem Mond. Bis es sie gibt (Parts.moon), helfen beide auf der Station.
const MOON_GOOD := {
	"kaya": "Findet die besten Adern: Minen auf dem Mond bringen 50 % mehr, wenn sie dort arbeitet",
	"ines": "Verkauft alles: Waren vom Mond bringen 40 % mehr Geld",
}
const NONSENSE: Array[String] = ["Schneekugeln", "eine Discokugel", "Leuchtsterne", "ein Gummiboot", "Zauberwürfel", "ein Banjo", "Gartenzwerge", "Seifenblasen"]
const TEAM := 4                     # so viele sucht ihr euch am Anfang aus
const HARD_G := 4.0                 # ab hier wird es Theo schlecht

## Zwei Verbesserungen je Tätigkeit, ihr wählt jedes Mal eine davon.
const PICKS := {
	"flug": {"ruhig": ["Ruhige Hand", "Landungen dürfen 2 m/s härter sein"], "sparsam": ["Sparsam", "3 % mehr aus dem Treibstoff"]},
	"modul": {"routine": ["Routine", "20 % mehr Ertrag im Modul"], "spar": ["Stromsparer", "das Modul braucht 1 Strom weniger"]},
}
const STEPS := {"flug": [3, 8], "modul": [2, 5]}   # so viele Flüge oder Wochen bis zur nächsten Verbesserung

var members: Array = []
var jobs := {}                      # Name -> Aufgabe
var flown := {}                     # Name -> Woche des letzten Fluges
var rest := {}                      # Name -> fällt bis einschließlich dieser Woche aus
var stranded := {}                  # Name -> sitzt im All fest: {"body", "r", "start", "player", "week"}, siehe challenges/rescue.gd
var xp := {}                        # Name -> {"flug", "modul"}
var picks := {}                     # Name -> {"flug": [...], "modul": [...]}
var hires := 0                      # so viele dürft ihr bei der nächsten Besprechung noch dazuholen


func leftover() -> Array:
	return PEOPLE.keys().filter(func(id: String) -> bool: return not id in members)


func join(id: String) -> void:
	if id in members:
		return
	members.append(id)
	jobs[id] = ""
	xp[id] = {"flug": 0, "modul": 0}
	picks[id] = {"flug": [], "modul": []}


## Stärke ("good") oder Macke ("bad") in einem Satz.
static func about(id: String, k: String) -> String:
	return MOON_GOOD[id] if Parts.moon and k == "good" and MOON_GOOD.has(id) else PEOPLE[id][k]


static func first_name(id: String) -> String:
	return PEOPLE[id]["name"].get_slice(" ", 0)


static func orbit_name(body: int) -> String:
	return "Erdorbit" if Bodies.is_home(body) else "Mondorbit"


## Warum jemand diese Woche ausfällt, "" wenn alles gut ist.
func away(id: String, week: int) -> String:
	if stranded.has(id):
		return "wartet im %s" % orbit_name(stranded[id]["body"])
	if rest.get(id, 0) >= week:
		return "fällt aus bis Woche %d" % rest[id] if rest[id] > week else "fällt diese Woche aus"
	if id == "kaya" and week % 3 == 0:
		return "hat diese Woche frei"
	return ""


## Wer mit diesem Spieler fliegt, "" wenn niemand eingeteilt oder die Person gerade ausfällt.
func pilot(player: int, week: int) -> String:
	for id in members:
		if jobs[id] == "flug%d" % player and away(id, week) == "":
			return id
	return ""


## Wer diese Woche wirklich in den Modulen arbeitet: uid -> Name.
func staff(week: int) -> Dictionary:
	var out := {}
	for id in members:
		var job: String = jobs[id]
		if job != "" and not job.begins_with("flug") and away(id, week) == "" and flown.get(id, 0) != week:
			out[job] = id
	return out


func worker(uid: String) -> String:
	for id in members:
		if jobs[id] == uid:
			return id
	return ""


## Teilt jemanden ein. Wer die Aufgabe bisher hatte, ist danach frei. Leerer Text heißt: hat geklappt.
func assign(id: String, job: String, station) -> String:
	if not id in members:
		return "Gehört nicht zu eurer Besatzung"
	if job.begins_with("flug") and id == "rosa":
		return "Rosa hat Flugangst"
	var before := worker(job) if job != "" else ""
	if job != "" and not job.begins_with("flug"):
		var m: Dictionary = station.find(job)
		if m.is_empty() or m["state"] != "gebaut" or not station.types[m["type"]].has("job"):
			return "Dort gibt es keine Arbeit"
		var busy := members.filter(func(o: String) -> bool: return o != id and o != before and not station.find(jobs[o]).is_empty()).size()
		if busy >= station.measure(station.built())["platz"]:
			return "Dort ist kein Platz mehr, baut Wohnen an"
	if before != "" and before != id:
		jobs[before] = ""
	jobs[id] = job
	return ""


## Leistung eines Moduls durch die Person darin und ihre Nachbarn, für station.measure().
func output(m: Dictionary, around: Array, staffed: Dictionary, notes: Array) -> float:
	var lab: bool = m["type"] in ["labor", "sternwarte"]
	var near: Array = around.filter(func(o: Dictionary) -> bool: return staffed.has(o["uid"])).map(func(o: Dictionary) -> String: return staffed[o["uid"]])
	var f := 1.0
	if lab and "bo" in near:
		f *= 0.75
		notes.append("Bo redet nebenan")
	if not Parts.moon and m["type"] in ["werk", "raffinerie", "garten", "kuppel"] and "ines" in staffed.values():
		f *= 1.3
	if not staffed.has(m["uid"]):
		notes.append("Niemand arbeitet hier: nur 40 %")
		return f * 0.4
	var id: String = staffed[m["uid"]]
	match id:
		"juno": f *= 0.7
		"bo": f *= 0.5 if lab else 1.0
		"sanna":
			f *= 1.5 if lab else 1.0
			if not near.is_empty():
				f *= 0.5
				notes.append("Sanna will allein arbeiten")
		"kaya": f *= 1.4 if not Parts.moon and m["type"] == "werk" else 1.0
	if "theo" in near:
		f *= 1.25
		notes.append("Theo kocht nebenan")
	return f * (1.0 + 0.2 * count_pick(id, "modul", "routine"))


## So viel schafft diese Person in einer Mine oder Fabrik auf dem Mond. around sind die Nachbarmodule.
func miner(id: String, m: Dictionary, around: Array, staffed: Dictionary, notes: Array) -> float:
	var f := 0.7 if id == "juno" else 1.0
	if id == "kaya" and m["type"] in ["mine", "bergwerk"]:
		f *= 1.5
		notes.append("Kaya findet die besten Adern")
	var near: Array = around.filter(func(o: Dictionary) -> bool: return staffed.has(o["uid"])).map(func(o: Dictionary) -> String: return staffed[o["uid"]])
	if id == "sanna" and not near.is_empty():
		f *= 0.5
		notes.append("Sanna will allein arbeiten")
	if "theo" in near:
		f *= 1.25
		notes.append("Theo kocht nebenan")
	return f * (1.0 + 0.2 * count_pick(id, "modul", "routine"))


# --- Lernen ----------------------------------------------------------------------

func count_pick(id: String, what: String, pick: String) -> int:
	return picks[id][what].count(pick) if picks.has(id) else 0


## Tätigkeit, für die eine Verbesserung wartet, "" wenn keine.
func waiting(id: String) -> String:
	for what in ["flug", "modul"]:
		var have: int = picks[id][what].size()
		if have < STEPS[what].size() and xp[id][what] >= STEPS[what][have]:
			return what
	return ""


func choose(id: String, pick: String) -> bool:
	var what := waiting(id)
	if what == "" or not PICKS[what].has(pick):
		return false
	picks[id][what].append(pick)
	return true


## Zusätzliche Ausströmgeschwindigkeit durch die Person an Bord, als Anteil.
func thrift(id: String) -> float:
	return 0.0 if id == "" else (0.06 if id == "emeka" else 0.0) + 0.03 * count_pick(id, "flug", "sparsam")


## So viel m/s härter darf die Landung sein.
func soft(id: String) -> float:
	return 0.0 if id == "" else (3.0 if id == "juno" else 0.0) + 2.0 * count_pick(id, "flug", "ruhig")


# --- Was passiert -------------------------------------------------------------------

## Nach einem echten Flug. Gibt Zeilen für die Abrechnung zurück.
func after_flight(id: String, crashed: bool, max_g: float, week: int) -> Array:
	if id == "":
		return []
	flown[id] = week
	var who := first_name(id)
	if crashed or id == "theo" and max_g > HARD_G:
		var why := "ist verletzt" if crashed else "ist der Start auf den Magen geschlagen"
		if "rosa" in staff(week).values():
			return [[who, "Rosa hat geholfen"]]
		rest[id] = week + 1
		return [[who, "%s, fällt aus" % why if crashed else "Übel vom Start, fällt aus"]]
	xp[id]["flug"] += 1
	return [[who, "hat dazugelernt"]] if waiting(id) != "" else []


## Zum Wochenende: Wer im Modul gearbeitet hat, lernt dazu. Rosa macht die Verletzten fit.
func week_end(week: int) -> void:
	var there := staff(week)
	for id in there.values():
		xp[id]["modul"] += 1
	if "rosa" in there.values():
		rest.clear()


func to_dict() -> Dictionary:
	return {"members": members, "jobs": jobs, "flown": flown, "rest": rest, "stranded": stranded, "xp": xp, "picks": picks, "hires": hires}


func from_dict(d: Dictionary) -> void:
	members = d.get("members", [])
	jobs = d.get("jobs", {})
	flown = _ints(d.get("flown", {}))
	rest = _ints(d.get("rest", {}))
	stranded = d.get("stranded", {})
	for o in stranded.values():
		for k in ["body", "player", "week"]:
			o[k] = int(o[k])
	xp = {}
	for id in d.get("xp", {}):
		xp[id] = _ints(d["xp"][id])
	picks = d.get("picks", {})
	hires = int(d.get("hires", 0))


static func _ints(d: Dictionary) -> Dictionary:
	var out := {}
	for k in d:
		out[k] = int(d[k])
	return out
