extends RefCounted
## Flugsimulation eines Spielers. Reine Logik ohne Grafik, damit sie testbar bleibt.
##
## Koordinaten sind relativ zum Himmelskörper, in dessen Einflussbereich die Rakete ist
## (body, Nummer aus bodies.gd), y zeigt nach oben. Position und Geschwindigkeit liegen in
## einzelnen 64-Bit-Floats, weil Vector2 nur 32 Bit hat und auf Mondentfernung ruckeln würde.

const Parts = preload("res://scripts/parts.gd")
const Docking = preload("res://scripts/docking.gd")
const Challenges = preload("res://scripts/challenges/index.gd")

const Bodies = preload("res://scripts/bodies.gd")
const Transfer = preload("res://scripts/transfer.gd")

const ERDE := Bodies.ERDE
const MOND := Bodies.MOND
## Kurze Namen für die Werte aus bodies.gd. RADIUS und MU sind nach Himmelskörper sortiert, der Rest gehört zu Mond und Erde.
static var RADIUS: Array[float] = _column("radius")
static var MU: Array[float] = _column("mu")
const MOON_DIST: float = Bodies.LIST[Bodies.MOND]["dist"]
const MOON_SOI: float = Bodies.LIST[Bodies.MOND]["soi"]
const MOON_OMEGA: float = Bodies.LIST[Bodies.MOND]["omega"]
const MOON_START: float = Bodies.LIST[Bodies.MOND]["start"]
const ATMO: float = Bodies.LIST[Bodies.ERDE]["atmo"]
## In die Bereiche dieser Körper wechseln Flug und Vorhersage.
static var REACHABLE: Array[int] = [ERDE, MOND, Bodies.MARS, Bodies.ASTEROID, Bodies.SONNE]
const HEAT_RATE := 0.42             # Aufheizung je Sekunde bei 1000 m/s in dichter Luft
const NOSE_FACTOR := 0.35           # beim Steigen schneidet die Spitze durch die Luft
const HEAT_COOL := 0.05             # Anteil der Hitze, der je Sekunde abgestrahlt wird
const SHIELD_FACTOR := 0.3          # so viel Hitze kommt durch den Hitzeschild
const RCS_RANGE := 5000.0            # weiter weg fressen die Bahnunterschiede das Düsengas auf
const CHUTE_G := 3.0                # so stark bremst der Schirm beim Entfalten, wenn genug Höhe bleibt
const SAS_NAMES: Array[String] = ["Halten", "Prograd", "Retrograd", "Senkrecht", "Ziel bremsen", "Zum Ziel", "Docken", "Nach Plan"]
## Ein Schritt der Vorhersage in drei Teilen (Verfahren von Yoshida). Um die Sonne läge sie mit einem einzigen Teil nach einer halben
## Runde um mehrere Kilometer daneben, das ist mehr als der Bereich des Asteroiden. Erde und Mond bleiben bei einem Teil.
const ONE_PART: Array[float] = [1.0]
const THREE_PARTS: Array[float] = [1.3512071919596578, -1.7024143839193153, 1.3512071919596578]
const SKIP_SECONDS := 4.0           # so lange dauert jedes Vorspulen in echter Zeit

## Ziele auf Kreisbahnen, im Uhrzeigersinn. r = Bahnradius, start = Winkel zur Weltzeit 0, around = Nummer des Himmelskörpers,
## um den sie kreisen, ohne Angabe die Erde. Neue Ziele stehen in der Datei ihrer Herausforderung unter GOALS, von dort kommen
## sie hier dazu.
static var TARGETS := Challenges.with_goals({
	"mond": {"name": "Mond", "r": MOON_DIST, "start": MOON_START},
	"station": {"name": "Raumstation", "r": 160000.0, "start": 0.4},
	"wrack": {"name": "Wrack", "r": 220000.0, "start": -1.2},
	"notruf": {"name": "Notruf", "r": 190000.0, "start": 2.1},      # nur bei offenem Rettungsauftrag
	# Himmelskörper um die Sonne. Ein Projekt nimmt sie in targets auf, die Erde kommt für den Heimweg von selbst dazu.
	# near: So weit weg beginnt der Anflug wie an einer Station, denn der Bereich des Asteroiden ist zu klein, um ihn zu treffen.
	"mars": {"name": "Mars", "r": Bodies.LIST[Bodies.MARS]["dist"], "start": Bodies.LIST[Bodies.MARS]["start"], "around": Bodies.SONNE, "body": Bodies.MARS},
	"asteroid": {"name": "Asteroid", "r": Bodies.LIST[Bodies.ASTEROID]["dist"], "start": Bodies.LIST[Bodies.ASTEROID]["start"], "around": Bodies.SONNE, "body": Bodies.ASTEROID, "near": 1.5e6},
	"sonne": {"name": "Sonne", "r": Bodies.SUN_PASS, "start": 0.0, "around": Bodies.SONNE, "body": Bodies.SONNE},
	"erde": {"name": "Erde", "r": Bodies.LIST[Bodies.ERDE]["dist"], "start": Bodies.LIST[Bodies.ERDE]["start"], "around": Bodies.SONNE, "body": Bodies.ERDE},
})
const WALL_SINK := 200.0             # bei 60 Schritten je Sekunde sind das 3,3 m je Schritt
const DOCK_DIST := 2000.0
const DOCK_SPEED := 15.0
const SALVAGE_MASS := 0.6
const RESCUE_MASS := 0.1

var levels: Dictionary
var segs: Array

var body := ERDE
var x := 0.0
var y: float = RADIUS[ERDE]
var vx := 0.0
var vy := 0.0
var t := 0.0                        # Flugzeit seit dem Start
var epoch := 0.0                    # Weltzeit beim Start, danach richten sich Mond, Station und alles andere im All
var ang := PI / 2.0
var om := 0.0

var throttle := 0.0
var ignited := false
var grounded := true
var chute_open := 0.0
var chute_armed := false
var target := "mond"
var targets: Array = ["mond", "station", "wrack"]
var soft := 0.0                     # so viel m/s härter darf dank Besatzung die Landung sein
var challenges := Challenges.fresh()  # Name -> Flugherausforderung, siehe challenges/challenge.gd
var busy = null                     # die Herausforderung, die gerade den ganzen Flug übernimmt
var strafe := false                 # beim Andocken: Lenken schiebt zur Seite, statt zu drehen
var passengers := 0                 # Gerettete an Bord
var skip_left := 0.0                # noch vorzuspulende Flugzeit
var skip_rate := 1.0
var hold_warp := false
var coasting := false               # im Zeitraffer: Triebwerk aus, Lage folgt der Automatik
var finishing := false              # Rest des Fluges wird abgewickelt
var claim := Callable()             # fragt die Welt, ob hier noch etwas zu holen ist: claim(id) -> bool. Ohne Welt immer ja.
var on_step := Callable()           # wird nach jedem Schritt mit dt aufgerufen
var sas := 0
var pilot = null                    # der Bordcomputer aus pilot.gd, null in der Stufe „Klassisch“
var turn_input := 0.0
var throttle_input := 0.0

var max_alt := 0.0
var flags := {}
var orbit_gap := INF                # so viel m/s fehlten höchstens noch zum Erdorbit, INF = nie im All
var outcome := ""                   # "", "crash", "recovered", "moon", "abort"
var impact_speed := 0.0
var thrust_now := 0.0
var stalled := false                # zickiges Triebwerk hat nicht gezündet
var after_left := 0.0               # Restzeit des Nachbrenners
var after_used := false
var rcs_x := 0.0                    # Beschleunigung der Steuerdüsen
var rcs_y := 0.0
var max_g := 0.0                    # stärkste spürbare Beschleunigung, geglättet
var felt_g := 0.0
var start_mass := 0.0
var time_10km := 0.0                # Flugzeit bis 10 km Höhe
var used_chute := false
var heat := 0.0                     # 1 = die Rakete verglüht
var max_heat := 0.0
var heat_proof := false             # nur für Tests und nach einem Zweiten Leben
var burned := false
var life_used := ""                 # Teil, dessen Zweites Leben verbraucht ist
var heat_forecast := 0.0            # erwartete Spitzenhitze beim nächsten Eintritt
var drag_g := 0.0
var events: Array = []              # für Grafik und Ton: "stage", "boosters", "chute", "soi"
var dropped: Array = []             # abgeworfene Stufen für die Grafik

# Kurze Wege zu den beiden fertigen Herausforderungen, für Anzeige und Tests. Neue brauchen das nicht: s.challenges["name"]
var docking: Docking:               # läuft, solange ein Modul von Hand angedockt wird
	get: return challenges["docking"].flight
	set(v): challenges["docking"].take_over(self, v)
var dock_up: float:
	get: return challenges["docking"].view_up
var berth: Callable:                # fragt die Station nach dem Andockplatz: berth(uid) -> Dictionary aus projects/project.gd
	get: return challenges["docking"].berth
	set(v): challenges["docking"].berth = v
var depot: float:                   # so voll macht die eigene Station die laufende Stufe, 0 bis 1
	get: return challenges["docking"].depot
	set(v): challenges["docking"].depot = v
var site: String:                   # Ort der Mondbasis, "" solange es keine gibt. Nur dort hat der Mond echtes Gelände
	get: return challenges["moonbase"].site
	set(v): challenges["moonbase"].site = v
var moon: Callable:                 # fragt die Basis: moon() -> {"open", "boxes", "tank"}
	get: return challenges["moonbase"].moon
	set(v): challenges["moonbase"].moon = v
var cargo: Dictionary:              # Waren vom Mond an Bord
	get: return challenges["moonbase"].cargo
var miss: float:                    # so viele Meter neben dem Landeplatz träfe die Bahn ohne Schub auf, INF = gar nicht
	get: return challenges["moonbase"].miss

# Bahnvorhersage
var event_list: Array = []          # [Name, Zeitpunkt]
var closest_dist := INF
var closest_speed := 0.0
var closest_time := 0.0
var nav_far := {}                   # Weg zu einem anderen Himmelskörper aus transfer.gd, solange target einer ist
var nav_burn := false               # das Startfenster ist da, der Transfer läuft
var dock_brake := false             # der Dockrechner bremst, bis das Tempo weg ist
var nav_idle := 0                   # so viele Vorhersagen lang ohne Schub im laufenden Transfer
var path_earth := PackedVector2Array()
var path_moon := PackedVector2Array()  # von der Erde aus: die Bahn nach dem Eintritt. Sonst die Bahn um den eigenen Körper
var path_next := PackedVector2Array()  # nicht von der Erde aus: die Bahn nach dem Eintritt in den nächsten Bereich
var path_sun := PackedVector2Array()      # hinter dem Rand des eigenen Bereichs weiter um die Sonne, nur auf dem Weg zu einem Himmelskörper
var far_pass := []                  # engste Stelle zwischen Bahn und Zielkörper um die Sonne: [Abstand, Ort des Schiffs, Ort des Ziels, Zeitpunkt]
var encounter: Array = []           # Ort des nächsten Körpers beim Eintritt [x, y]
var path_impact := false
var path_moon_pe := INF             # tiefster Punkt über dem letzten Körper der Vorhersage, außer an der Erde


func _init(stack: Array, lv: Dictionary) -> void:
	levels = lv
	segs = Parts.build_segments(stack, lv)
	start_mass = Parts.total_mass(segs)


## Der Flug beginnt in Ruhe neben diesem Ziel statt auf der Rampe, die Nase zeigt in Flugrichtung. Erst epoch setzen.
func start_beside(id: String, off: float) -> void:
	var s := target_state(id, now())
	var way := Vector2(s[2], s[3]).normalized()
	body = target_body(id)
	x = s[0] + way.x * off
	y = s[1] + way.y * off
	vx = s[2]
	vy = s[3]
	ang = way.angle()
	grounded = false
	flags["lifted"] = true
	max_alt = earth_altitude()
	target = id


## Weltzeit in Sekunden.
func now() -> float:
	return epoch + t


static func _column(key: String) -> Array[float]:
	var out: Array[float] = []
	for b in Bodies.LIST:
		out.append(b[key])
	return out


static func moon_state(time: float) -> Array:
	return body_state(MOND, time)


## Ort und Tempo eines Himmelskörpers, vom Körper aus gesehen, um den er kreist.
static func body_state(which: int, time: float) -> Array:
	var b: Dictionary = Bodies.LIST[which]
	var d: float = b["dist"]
	var a: float = b["start"] + b["omega"] * time
	var v: float = d * b["omega"]
	return [d * cos(a), d * sin(a), -v * sin(a), v * cos(a)]


## In wessen Bereich liegt dieser Punkt? Gibt den eigenen Körper zurück, einen, der um ihn kreist, oder den, um den er kreist.
## Beim Verlassen liegt die Grenze etwas weiter draußen, damit niemand am Rand hin und her springt.
static func body_at(b: int, px: float, py: float, time: float) -> int:
	var parent: int = Bodies.LIST[b]["parent"]
	var edge: float = Bodies.LIST[b]["soi"]
	if parent in REACHABLE and px * px + py * py > edge * edge * 1.01:
		return parent
	for k in REACHABLE:
		if Bodies.LIST[k]["parent"] != b:
			continue
		var m := body_state(k, time)
		var dx: float = px - m[0]
		var dy: float = py - m[1]
		var near: float = Bodies.LIST[k]["soi"]
		if dx * dx + dy * dy < near * near:
			return k
	return b


## Erde und alles, was um sie kreist.
static func _near_earth(b: int) -> bool:
	return Bodies.is_home(b) or Bodies.LIST[b]["parent"] == ERDE


## Kürzt einen Zeitschritt dort, wo er zu grob wäre: im schnellen Vorbeiflug und vor der Grenze zum Bereich eines Begleiters.
## Ein Schritt um die Sonne ist sonst viel länger als der ganze Bereich des Asteroiden. Erde und Mond behalten ihre Schritte.
static func fine_step(b: int, px: float, py: float, ux: float, uy: float, time: float, dt: float) -> float:
	if _near_earth(b):
		return dt
	dt = minf(dt, 0.05 * sqrt((px * px + py * py) / maxf(ux * ux + uy * uy, 0.000001)))
	for k in REACHABLE:
		if Bodies.LIST[k]["parent"] != b:
			continue
		var m := body_state(k, time)
		var dx: float = px - m[0]
		var dy: float = py - m[1]
		var dvx: float = ux - m[2]
		var dvy: float = uy - m[3]
		var near: float = Bodies.LIST[k]["soi"]
		var gap := maxf(sqrt(dx * dx + dy * dy) - near, near * 0.25)
		dt = minf(dt, 0.5 * gap / maxf(sqrt(dvx * dvx + dvy * dvy), 0.001))
	return dt


## Höchster Punkt einer Umlaufbahn, die weder dem Rand noch dem Bereich eines Begleiters zu nahe kommt.
static func orbit_roof(b: int) -> float:
	var out: float = Bodies.LIST[b]["soi"] - RADIUS[b]
	for k in REACHABLE:
		if Bodies.LIST[k]["parent"] == b:
			out = minf(out, Bodies.LIST[k]["dist"] - Bodies.LIST[k]["soi"] - RADIUS[b])
	return out


## Dichte der Luft in dieser Höhe, am Erdboden 1.
static func density(b: int, alt: float) -> float:
	var d: Dictionary = Bodies.LIST[b]
	return d["density"] * exp(-maxf(alt, 0.0) / d["scale_height"]) if alt < d["atmo"] else 0.0


## An der Erde: Hier gibt es Station, Wrack, Rampe und Fallschirmlandungen.
func at_home() -> bool:
	return Bodies.is_home(body)


## Um diesen Himmelskörper kreist das Ziel.
static func target_body(id: String) -> int:
	return TARGETS[id].get("around", ERDE)


## Ist das Schiff im Bereich des Himmelskörpers, um den sein Ziel kreist? Nur dort gelten Startfenster und Dockrechner.
func at_target_body() -> bool:
	return body == target_body(target)


## Ab dieser Entfernung beginnt der Anflug auf das Ziel. Um kleine Körper sind die Bahnen enger, dort beginnt er später.
## Für Station, Wrack und Notruf sind es 60 km.
func near_range() -> float:
	return TARGETS[target]["near"] if TARGETS[target].has("near") else minf(60000.0, TARGETS[target]["r"] * 0.375)


## Ist das Ziel ein Himmelskörper um die Sonne und das Schiff noch im Bereich eines anderen? Dann führt der Weg erst dort hinaus.
func leaving() -> bool:
	return TARGETS[target].has("body") and TARGETS[target]["body"] != body and Bodies.LIST[body]["parent"] == target_body(target)


## Kommt man an diesem Ziel wie an einer Station an, mit Dockrechner und Annäherung? Bei Himmelskörpern zählt sonst ihr Bereich.
func _meets() -> bool:
	return target != "mond" and (not TARGETS[target].has("body") or TARGETS[target].has("near"))


## Kann man das Ziel von hier aus anfliegen? Am Asteroiden gilt das auch noch in seinem eigenen kleinen Bereich.
func _beside_target() -> bool:
	return at_target_body() or TARGETS[target].get("body", -1) == body


## Ort und Tempo eines Ziels, vom Himmelskörper aus gesehen, um den es kreist.
static func target_state(id: String, time: float) -> Array:
	if id == "mond":
		return moon_state(time)
	if TARGETS[id].has("body"):
		return body_state(TARGETS[id]["body"], time) if TARGETS[id]["body"] != TARGETS[id]["around"] else [0.0, 0.0, 0.0, 0.0]
	return circle_state(target_body(id), TARGETS[id]["r"], TARGETS[id]["start"], time)


## Ort und Tempo auf einer Kreisbahn im Uhrzeigersinn, start ist der Winkel zur Weltzeit 0.
static func circle_state(around: int, r: float, start: float, time: float) -> Array:
	var w := -sqrt(MU[around] / (r * r * r))
	var a := start + w * time
	return [r * cos(a), r * sin(a), -r * w * sin(a), r * w * cos(a)]


## Ort und Tempo des Himmelskörpers which, vom Himmelskörper from aus gesehen. Beide Wege führen nur bis zum
## ersten gemeinsamen Körper hinauf: Der Umweg über die Sonne würde an Erde und Mond Stellen hinter dem Komma kosten.
static func body_offset(which: int, from: int, time: float) -> Array:
	var out := [0.0, 0.0, 0.0, 0.0]
	var above: Array[int] = [from]
	while Bodies.LIST[above[-1]]["parent"] >= 0:
		above.append(Bodies.LIST[above[-1]]["parent"])
	var shared := which
	while shared not in above:
		shared = Bodies.LIST[shared]["parent"]
	for way in [[which, 1.0], [from, -1.0]]:
		var b: int = way[0]
		while b != shared:
			var m := body_state(b, time)
			for i in 4:
				out[i] += way[1] * m[i]
			b = Bodies.LIST[b]["parent"]
	return out


## Relativ zum Ziel: [dx, dy, dvx, dvy, Abstand, Tempo]. Gilt auch, wenn das Ziel um einen anderen Himmelskörper kreist.
func target_relative(id: String) -> Array:
	var s := target_state(id, now())
	var around := target_body(id)
	if around != body:
		var m := body_offset(around, body, now())
		for i in 4:
			s[i] += m[i]
	var dx: float = s[0] - x
	var dy: float = s[1] - y
	var dvx: float = vx - s[2]
	var dvy: float = vy - s[3]
	return [dx, dy, dvx, dvy, sqrt(dx * dx + dy * dy), sqrt(dvx * dvx + dvy * dvy)]


## Sucht Nutzlast nach Grundtyp und gibt ihre Kennung zurück, "" wenn keine an Bord ist.
func find_payload(base: String) -> String:
	for seg in segs:
		for id in seg["payload"]:
			if Parts.base_of(id) == base:
				return id
	return ""


func has_payload(base: String) -> bool:
	return find_payload(base) != ""


func remove_payload(base: String) -> String:
	var id := find_payload(base)
	for seg in segs:
		if id in seg["payload"]:
			seg["payload"].erase(id)
			seg["ids"].erase(id)
			seg["dry"] -= Parts.part(id)["mass"]
			break
	return id


## Alle Teile, die noch an der Rakete sind.
func parts_aboard() -> Array:
	var out: Array = []
	for seg in segs:
		out.append_array(seg["ids"])
	return out


func radius() -> float:
	return sqrt(x * x + y * y)


func altitude() -> float:
	return radius() - RADIUS[body]


## Höhe über dem Boden, auch über Hängen und im Schacht der Mondbasis.
func clearance() -> float:
	return altitude() - ground_level()


func ground_level() -> float:
	var sum := 0.0
	for c in challenges.values():
		sum += c.ground(self)
	return sum


## Steigung des Bodens nach rechts als Winkel.
func ground_slope() -> float:
	var sum := 0.0
	for c in challenges.values():
		sum += c.slope(self)
	return sum


func site_gap() -> float:
	return challenges["moonbase"].site_gap(self)


func at_base() -> bool:
	return challenges["moonbase"].at_base(self)


func landing_burn() -> Array:
	return challenges["moonbase"].landing_burn(self)


func home_burn() -> Array:
	return challenges["moonbase"].home_burn(self)


func refuel_at_base(full: bool) -> void:
	challenges["moonbase"].refuel(self, full)


func cargo_count() -> int:
	return challenges["moonbase"].cargo_count()


func add_cargo(what: Dictionary) -> void:
	challenges["moonbase"].add_cargo(self, what)


func drop_cargo() -> Dictionary:
	return challenges["moonbase"].drop_cargo(self)


## Über der Seite des Mondes, von der man die Erde nicht sieht?
func far_side() -> bool:
	var m := moon_state(now())
	return body == MOND and x * m[0] + y * m[1] > 0.35 * radius() * MOON_DIST


func speed() -> float:
	return sqrt(vx * vx + vy * vy)


func vertical_speed() -> float:
	return (x * vx + y * vy) / radius()


func up_angle() -> float:
	return atan2(y, x) if busy == null else busy.up(self)


func earth_altitude() -> float:
	if at_home():
		return altitude()
	var m := body_offset(body, ERDE, now())
	var ex: float = x + m[0]
	var ey: float = y + m[1]
	return sqrt(ex * ex + ey * ey) - RADIUS[ERDE]


func air() -> float:
	return density(body, altitude()) if Bodies.has_air(body) else 0.0


func local_gravity() -> float:
	var r := radius()
	return MU[body] / (r * r)


func crewed() -> bool:
	return Parts.base_of(segs[0]["cap_id"]) in ["kapsel", "kapsel_l"]


func has_legs() -> bool:
	return segs.any(func(seg: Dictionary) -> bool: return seg["legs"])


func free_seats() -> int:
	return int(Parts.part(segs[0]["cap_id"]).get("seats", 0)) - passengers


func has_shield() -> bool:
	for seg in segs:
		if seg["shield"]:
			return true
	return false


## Aufheizung je Sekunde durch die Luftreibung.
static func heating(v: float, density: float, shield: bool, climbing := false, b := ERDE) -> float:
	return HEAT_RATE * Bodies.LIST[b].get("heat", 1.0) * sqrt(density) * pow(v / 1000.0, 5.0) * (SHIELD_FACTOR if shield else 1.0) * (NOSE_FACTOR if climbing else 1.0)


func _heat_up(dt: float) -> void:
	heat = (heat + (heating(speed(), air(), has_shield(), vertical_speed() > 0.0, body) * dt if Bodies.has_air(body) else 0.0)) * exp(-HEAT_COOL * dt)
	for c in challenges.values():
		heat += c.warmth(self) * dt
	max_heat = maxf(max_heat, heat)
	if heat >= 1.0 and not heat_proof:
		if _use_life():
			heat_proof = true
			return
		burned = true
		impact_speed = speed()
		outcome = "crash"


## Zweites Leben: rettet den Flug einmal, der Phönix immer. Zählt nur an der Erde.
func _use_life() -> bool:
	if not at_home():
		return false
	for id in parts_aboard():
		var p := Parts.part(id)
		if p.has("phoenix") or (p.has("life") and life_used == ""):
			if not p.has("phoenix"):
				life_used = id
			events.append("life")
			return true
	return false


func has_trait(trait_id: String) -> bool:
	for id in parts_aboard():
		if Parts.part(id).has(trait_id):
			return true
	return false


func has_arm() -> bool:
	for seg in segs:
		if seg["arm"]:
			return true
	return false


## Strecke am Boden seit der Startrampe in Metern, nach rechts positiv.
func ground_pos() -> float:
	return wrapf(PI / 2.0 - up_angle(), -PI, PI) * RADIUS[body]


## Auftragsbonus durch Glücksbringer an Bord.
func luck() -> float:
	var sum := 0.0
	for id in parts_aboard():
		sum += Parts.part(id).get("luck", 0.0)
	return minf(sum, 0.5)


## Einmal je Flug, wenn ein Triebwerk der laufenden Stufe diesen Trait hat.
func has_afterburner() -> bool:
	if after_used or not ignited or stalled:
		return false
	for id in bottom()["engines"]:
		if Parts.part(id).has("after"):
			return true
	return false


func fire_afterburner() -> bool:
	if not has_afterburner() or Parts.seg_fuel(bottom()) <= 0.0:
		return false
	after_used = true
	after_left = 10.0
	throttle = 1.0
	return true


## Würfelt, ob ein zickiges Triebwerk beim Zünden streikt.
func _try_ignite() -> void:
	stalled = false
	for id in bottom()["engines"]:
		if randf() < Parts.part(id).get("cranky", 0.0):
			stalled = true
	if stalled:
		events.append("stall")


func bottom() -> Dictionary:
	return segs[-1]


## Verbleibendes Δv der laufenden und aller weiteren Stufen im Vakuum.
func delta_v() -> float:
	var total := 0.0
	var rest: Array = segs.duplicate()
	while not rest.is_empty():
		var seg: Dictionary = rest[-1]
		var out := Parts.engine_output(seg, levels, 0.0)
		if out[1] > 0.0:
			var m := Parts.total_mass(rest)
			if seg["side_fuel"] > 0.0:
				total += out[0] / out[1] * log(m / (m - seg["side_fuel"]))
				m -= seg["side_fuel"] + seg["side_dry"]
			if seg["fuel"] > 0.0:
				total += out[0] / out[1] * log(m / (m - seg["fuel"]))
		rest.pop_back()
	return total


## Bahnelemente: [Apoapsis-Höhe, Periapsis-Höhe, Exzentrizität]
func orbit() -> Array:
	var mu: float = MU[body]
	var r := radius()
	var eps := 0.5 * (vx * vx + vy * vy) - mu / r
	var h := x * vy - y * vx
	var e := sqrt(maxf(0.0, 1.0 + 2.0 * eps * h * h / (mu * mu)))
	var pe := h * h / mu / (1.0 + e) - RADIUS[body]
	var ap := INF
	if eps < 0.0:
		ap = -mu / (2.0 * eps) * (1.0 + e) - RADIUS[body]
	return [ap, pe, e]


## Leertaste/Enter: zünden, Stufe trennen, zuletzt Fallschirm.
func next_stage() -> void:
	if outcome != "":
		return
	stop_skip()
	if not ignited:
		ignited = true
		throttle = 1.0
		events.append("stage")
		_try_ignite()
		return
	if stalled:
		stalled = false
		throttle = 1.0
		events.append("stage")
		return
	if segs.size() > 1:
		var seg: Dictionary = segs.pop_back()
		var h := Parts.seg_height(seg)
		dropped.append({"seg": seg, "x": x, "y": y, "vx": vx - cos(ang) * 3.0, "vy": vy - sin(ang) * 3.0, "ang": ang, "om": randf_range(-0.4, 0.4), "life": 20.0})
		x += cos(ang) * h
		y += sin(ang) * h
		after_left = 0.0
		events.append("stage")
		_try_ignite()
		return
	if bottom()["chute"] and not chute_armed:
		chute_armed = true
		used_chute = true
		throttle = 0.0
		events.append("chute")


func has_computer() -> bool:
	return int(levels.get("computer", 0)) > 0


## Kennt dieses Schiff schon eine Lagehilfe? Die Nase nach Plan hält der Bordcomputer auch ohne Forschung.
func may_hold() -> bool:
	return has_computer() or pilot != null and pilot.mode != pilot.PLAN and pilot.knows(self)


func cycle_sas() -> void:
	if not may_hold():
		return
	if pilot != null and pilot.mode != pilot.PLAN and pilot.knows(self):
		var own := [7, 0, 1, 2, 3] if has_computer() else [7, 0]
		sas = own[(own.find(sas) + 1) % own.size()]
		return
	var near := false
	if _meets():
		var rel := target_relative(target)
		near = at_target_body() and rel[4] < (minf(40000.0, near_range()) if not TARGETS[target].has("near") else near_range())
	if near and computer_level() >= 3:
		var modes := [0, 1, 2, 3, 6]     # die Automatik ersetzt die beiden einzelnen Zielmodi
		sas = modes[(modes.find(sas) + 1) % modes.size()]
	else:
		sas = (sas + 1) % (6 if near else 4)


func computer_level() -> int:
	return int(levels.get("computer", 0))


## Beschleunigung der laufenden Stufe bei Vollgas im Vakuum.
func _full_accel() -> float:
	return Parts.engine_output(bottom(), levels, 0.0)[0] / Parts.total_mass(segs)


## Wie viele m/s in Flugrichtung noch fehlen, bis die Bahn das Ziel erreicht. Negativ heißt bremsen.
func transfer_dv() -> float:
	var r := radius()
	if leaving():
		return sqrt(2.0 * (nav_far["energy"] + MU[body] / r)) - speed() if not nav_far.is_empty() else 0.0
	return sqrt(2.0 * MU[target_body(target)] * (1.0 / r - 1.0 / (r + TARGETS[target]["r"]))) - speed()


## Merkt sich, dass der Transfer begonnen hat: Danach zeigt window_time schon auf das nächste Fenster.
func _track_transfer() -> void:
	# Beim Ziel angekommen ist der Transfer vorbei, auch wenn beim Abflug noch etwas Schub fehlte
	if computer_level() < 2 or not (at_target_body() or leaving()) or in_atmosphere() or TARGETS[target].get("body", -1) == body:
		nav_burn = false
		return
	if nav_burn:
		nav_idle = 0 if thrust_now > 0.0 else nav_idle + 1
		var left := transfer_dv() * (1.0 if leaving() or TARGETS[target]["r"] > radius() else -1.0)
		if left < 1.0 or nav_idle > 120:
			nav_burn = false
	else:
		var w := window_time()
		if w < INF and w < absf(transfer_dv()) / maxf(_full_accel(), 0.5) * 0.5 + 3.0:
			nav_burn = true
			nav_idle = 0


## Ansage des Transferrechners: [Text, Zusatz, dringend] oder [].
func nav_plan() -> Array:
	if computer_level() < 2 or outcome != "" or grounded:
		return []
	for c in challenges.values():
		var told: Array = c.plan(self)
		if not told.is_empty():
			return told
	if not (at_target_body() or leaving()) or in_atmosphere():
		return []
	var dv := transfer_dv()
	var way := "in Flugrichtung" if dv > 0.0 else "gegen die Flugrichtung"
	if nav_burn:
		return ["JETZT VOLLGAS %s: noch %d m/s" % [way, int(absf(dv))], "Lage %s. Bei 0 den Schub aus." % ("Prograd" if dv > 0.0 else "Retrograd"), true]
	var w := window_time()
	if w == INF:
		return []
	w = maxf(0.0, w - absf(dv) / maxf(_full_accel(), 0.5) * 0.5)
	if w > 86400.0:
		return ["Startfenster %s in %d Stunden" % [TARGETS[target]["name"], int(w / 3600.0)], "Dann %d m/s %s. Du hast noch %d m/s." % [int(absf(dv)), way, int(delta_v())], false]
	return ["Startfenster %s in %d:%02d" % [TARGETS[target]["name"], int(w) / 60, int(w) % 60], "Dann %d m/s %s. Du hast noch %d m/s." % [int(absf(dv)), way, int(delta_v())], false]


## Was beim Docken gerade zu tun ist: [Phase, Sekunden bis zum Bremsen]. Leer, wenn das Ziel weit weg ist.
## Phasen: fertig, bremsen, warten, hin
func dock_phase() -> Array:
	if busy != null or computer_level() < 3 or not _meets() or not _beside_target() or in_atmosphere():
		return []
	var rel := target_relative(target)
	var d: float = rel[4]
	var v: float = rel[5]
	if d > near_range():
		dock_brake = false
		return []
	if d < DOCK_DIST:
		dock_brake = false
		return ["bremsen" if v > DOCK_SPEED else "fertig", 0.0]
	# Einmal angefangen, wird zu Ende gebremst: sonst springt die Ansage hin und her.
	if dock_brake and v > 5.0:
		return ["bremsen", 0.0]
	dock_brake = false
	var closing: float = (rel[0] * rel[2] + rel[1] * rel[3]) / d
	var accel := maxf(_full_accel(), 0.5)
	if v < 8.0 or closing > 0.9 * v and closing < approach_speed(d):
		return ["hin", 0.0]
	var miss := sqrt(maxf(0.0, 1.0 - closing * closing / (v * v))) * d
	var wait := 0.0
	if closing > 0.0 and miss < 1500.0:
		wait = (d - 1200.0 - v * v / (2.0 * accel)) / v
	elif closest_time - t > 20.0 and closest_dist < d:
		wait = closest_time - t - v / accel * 0.5
	elif closing > 0.0:
		wait = d * closing / (v * v) - v / accel * 0.5
	dock_brake = wait <= 1.0
	return ["bremsen" if dock_brake else "warten", maxf(wait, 0.0)]


## So schnell soll es aus dieser Entfernung zum Ziel gehen.
static func approach_speed(d: float) -> float:
	return clampf(d / 150.0, 12.0, maxf(45.0, d / 6000.0))      # nur zum Asteroiden sind es mehr als 60 km


## Ansage des Dockrechners: [Text, Zusatz, dringend] oder [].
func dock_plan() -> Array:
	if busy != null or challenges.values().any(func(c) -> bool: return c.quiet(self, target)):
		return []
	var p := dock_phase()
	if p.is_empty():
		return []
	var rel := target_relative(target)
	var info := "Abstand %.1f km, Tempo zum Ziel %d m/s" % [rel[4] / 1000.0, int(rel[5])]
	if sas != 6:
		info += ". Lagehilfe auf „Docken“ stellen"
	match p[0]:
		"fertig": return ["Angekommen: nah und langsam genug", info, false]
		"bremsen": return ["JETZT BREMSEN: Vollgas bis unter 5 m/s", info, true]
		"hin": return ["Wenig Schub zum Ziel, bis %d m/s" % int(approach_speed(rel[4])), info, true]
	return ["Schub aus. Bremsen in %d:%02d" % [int(p[1]) / 60, int(p[1]) % 60], info, false]


# --- Zeitraffer --------------------------------------------------------------

func stop_skip() -> void:
	skip_left = 0.0


## Ohne Luft zählt die Nähe zum Boden, am Asteroiden entsprechend weniger als am Mond.
func in_atmosphere() -> bool:
	return altitude() < (Bodies.atmo(body) if Bodies.has_air(body) else minf(3000.0, RADIUS[body]))


func can_warp() -> bool:
	return outcome == "" and busy == null and not grounded and thrust_now <= 0.0 and not in_atmosphere() and challenges.values().all(func(c) -> bool: return c.may_skip(self))


## Nichts mehr zu tun: Treibstoff leer oder Schirm draußen, und es geht zurück zur Erde.
func hands_off() -> bool:
	if outcome != "" or busy != null or grounded or not at_home() or thrust_now > 0.0:
		return false
	if not chute_armed and (delta_v() > 1.0 or bottom()["booster_fuel"] > 0.0):
		return false
	return orbit()[1] < ATMO and not escaping()


## Schneller als die Fluchtgeschwindigkeit der Erde: kommt ohne Schub nie zurück.
func escaping() -> bool:
	return at_home() and 0.5 * (vx * vx + vy * vy) - MU[ERDE] / sqrt(x * x + y * y) >= 0.0


func finish() -> void:
	if not hands_off():
		return
	# Nur Ballast abwerfen, den der Schirm nicht tragen kann: Spezialteile sollen heil ankommen.
	while segs.size() > 1 and (Parts.total_mass(segs) > 3.0 * segs[0]["chute_size"] or not segs[0]["chute"]):
		segs.pop_back()
	if segs[0]["chute"]:
		chute_armed = true
		used_chute = true
	throttle = 0.0
	sas = 0                 # mit „Prograd“ fiele die Kapsel Spitze voran und würde nie langsam genug für den Schirm
	finishing = true


## Nächster sinnvoller Haltepunkt: [Name, Sekunden bis dahin] oder [].
func next_event() -> Array:
	var best: Array = []
	if pilot != null and pilot.knows(self) and not pilot.event.is_empty():
		return [pilot.event[0], pilot.event[1] - t] if pilot.event[1] - t > 6.0 else []
	# Ein Fenster zu Mars oder Asteroid kann Hunderte Runden weg sein, da hält das Vorspulen nicht an jedem höchsten Punkt
	var waits := leaving() and event_list.any(func(e): return e[0].begins_with("Startfenster"))
	for e in event_list:
		var dt: float = e[1] - t
		if waits and e[0] in ["Apoapsis", "Periapsis"]:
			continue
		if e[0] == ("Bremspunkt Mondbasis" if flags.has("at_base") else "Heimflug"):
			continue        # nach dem Besuch der Basis geht es heim, vorher dorthin
		if dt > 6.0 and (best.is_empty() or dt < best[1]):
			best = [e[0], dt]
	return best


func skip_to_event() -> bool:
	if not can_warp():
		return false
	predict()
	var e := next_event()
	if e.is_empty():
		return false
	throttle = 0.0
	if pilot != null and pilot.knows(self):
		if pilot.mode != pilot.PLAN:
			sas = 7
	elif computer_level() >= 2 and e[0].begins_with("Startfenster"):
		sas = 1 if transfer_dv() > 0.0 else 2
	elif e[0].begins_with("Bremspunkt"):
		sas = 2
	elif e[0] == "Heimflug":
		sas = 1
	elif computer_level() >= 3 and e[0] == "Annäherung":
		sas = 6
	skip_left = e[1]
	skip_rate = maxf(4.0, skip_left / SKIP_SECONDS)
	return true


## Spult bis zu dieser Flugzeit vor.
func skip_until(when: float) -> void:
	throttle = 0.0
	skip_left = maxf(0.0, when - t)
	skip_rate = maxf(4.0, skip_left / SKIP_SECONDS)


## Sekunden, bis das Schiff auf seiner Bahn über den Winkel a kommt, höchstens eine Runde.
func _time_to(a: float) -> float:
	var mu: float = MU[body]
	var o := orbit()
	var semi: float = (o[0] + o[1]) * 0.5 + RADIUS[body]
	var e: float = o[2]
	var beat := sqrt(semi * semi * semi / mu)
	if e < 0.0001:
		return fposmod(up_angle() - a, TAU) * beat
	# Richtung des tiefsten Punktes, danach zählt die Zeit seit dem letzten Mal dort
	var h := x * vy - y * vx
	var low := atan2(-vx * h / mu - y / radius(), vy * h / mu - x / radius())
	var since := func(angle: float) -> float:
		var part := 2.0 * atan2(sqrt(1.0 - e) * sin((low - angle) * 0.5), sqrt(1.0 + e) * cos((low - angle) * 0.5))
		return fposmod(part - e * sin(part), TAU)
	return fposmod(since.call(a) - since.call(up_angle()), TAU) * beat


## Zeit bis zum Zündpunkt für den Weg zu einem anderen Himmelskörper um die Sonne, den Rest merkt sich nav_far.
func _far_window() -> float:
	if nav_burn and not nav_far.is_empty():
		return INF
	nav_far = {}
	var o := orbit()
	if o[2] > 0.15 or x * vy - y * vx > 0.0 or o[1] < Bodies.atmo(body) or in_atmosphere():
		return INF
	var goal: int = TARGETS[target]["body"]
	var far: float = TARGETS[target]["r"]
	var semi: float = (o[0] + o[1]) * 0.5 + RADIUS[body]
	var round_time := TAU * sqrt(semi * semi * semi / MU[body])
	var low := semi
	var plan := Transfer.window(body, goal, far, low, now(), 0.0)
	plan = Transfer.window(body, goal, far, low, now() + plan["climb"], round_time)
	var wait := _time_to(plan["angle"])
	if goal == target_body(target):
		# Zur Sonne geht es in jeder Runde einmal. Bis dahin hat sich die Erde nur ein wenig weiter gedreht.
		for i in 3:
			plan = Transfer.window(body, goal, far, low, now() + wait + plan["climb"], 0.0)
			wait = _time_to(plan["angle"])
	else:
		wait += maxf(roundf((plan["leave"] - plan["climb"] - now() - wait) / round_time), 0.0) * round_time
	nav_far = plan
	return wait


## Zeit bis zum Zündpunkt für einen Hohmann-Transfer zum Ziel, INF wenn nicht sinnvoll.
func window_time() -> float:
	if challenges.values().any(func(c) -> bool: return c.quiet(self, target)):
		return INF
	if leaving():
		return _far_window()
	if TARGETS[target].get("body", -1) == body:
		return INF
	if not at_target_body() or in_atmosphere():
		return INF
	var o := orbit()
	if o[2] > 0.15 or x * vy - y * vx > 0.0 or o[1] < Bodies.atmo(body):
		return INF
	var r1: float = (o[0] + o[1]) * 0.5 + RADIUS[body]
	var r2: float = TARGETS[target]["r"]
	if absf(r2 - r1) < minf(6000.0, RADIUS[body] * 0.25):
		return INF
	var far: bool = TARGETS[target].has("body")
	if far and minf(absf(o[0] + RADIUS[body] - r2), absf(o[1] + RADIUS[body] - r2)) < 0.03 * r2:
		return INF                      # die Bahn führt schon dorthin
	var n1 := sqrt(MU[body] / (r1 * r1 * r1))
	var n2 := sqrt(MU[body] / (r2 * r2 * r2))
	var semi := (r1 + r2) * 0.5
	var need := PI - n2 * PI * sqrt(semi * semi * semi / MU[body])
	var s := target_state(target, now())
	var lead: float = up_angle() - atan2(s[1], s[0])
	var rate := n1 - n2
	var left := fposmod((lead - need) * signf(rate), TAU)
	if far and left > TAU - 0.02:
		left = 0.0                      # um die Sonne zählt eine Stunde nicht, sonst wäre das Fenster nach dem Vorspulen knapp vorbei
	return left / absf(rate)


func update(real_dt: float) -> void:
	if outcome != "":
		return
	if finishing:
		_run_out()
		return
	if busy != null:
		stop_skip()
	else:
		throttle = clampf(throttle + throttle_input * 1.5 * real_dt, 0.0, 1.0)
	if throttle_input > 0.0 or absf(turn_input) > 0.3:
		stop_skip()
	var total := real_dt
	coasting = false
	if (skip_left > 0.0 or hold_warp) and can_warp():
		coasting = true
		throttle = 0.0
		var r := radius()
		if skip_left > 0.0:
			var secs := _whole_rounds(skip_rate * real_dt)
			total = fine_step(body, x, y, vx, vy, now(), minf(skip_left, secs))
			skip_left -= total
			if skip_left < 0.001:
				skip_left = 0.0
		else:
			total = fine_step(body, x, y, vx, vy, now(), real_dt * maxf(5.0, sqrt(r * r * r / MU[body]) * TAU / 15.0))
			if pilot != null and not pilot.event.is_empty():      # nicht über das Zünden hinweg
				total = clampf(pilot.event[1] - t, real_dt, total)
	else:
		skip_left = 0.0
	var max_step := 1.0 / 60.0
	if coasting:
		var r := radius()
		max_step = clampf(0.004 * sqrt(r * r * r / MU[body]), 0.25, 40.0 if body == Bodies.SONNE and TARGETS[target].has("body") else 8.0)      # 59 Tage zum Mars sollen nicht ruckeln
	var n := maxi(1, ceili(total / max_step - 0.001))
	var dt := total / n
	for i in n:
		_step(dt)
		if outcome != "":
			break
		if coasting and in_atmosphere():
			stop_skip()
			break
	coasting = false


## Auf ein Fenster zu Mars oder Asteroid wartet man oft viele Tage. Ganze Runden auf einer freien Bahn ändern nichts, deshalb
## vergeht dabei nur die Zeit. Zurück kommen die Sekunden, die in diesem Bild noch wie immer zu rechnen sind.
func _whole_rounds(secs: float) -> float:
	var o := orbit()
	if not leaving() or o[1] < Bodies.atmo(body) or o[0] > orbit_roof(body):
		return secs
	var semi: float = (o[0] + o[1]) * 0.5 + RADIUS[body]
	var round_time := TAU * sqrt(semi * semi * semi / MU[body])
	if secs < round_time / 15.0:
		return secs
	var gone := minf(ceilf(secs / round_time), floorf(skip_left / round_time)) * round_time
	t += gone
	skip_left -= gone
	return round_time / 15.0


## Rechnet den Rest eines entschiedenen Fluges zügig durch.
func _run_out() -> void:
	for i in 1200:
		coasting = not in_atmosphere()
		_step(0.5 if coasting else 1.0 / 60.0)
		if outcome != "":
			break
	coasting = false


func _step(dt: float) -> void:
	t += dt
	if pilot != null:
		pilot.step(self, dt)
	if busy != null:
		thrust_now = 0.0
		busy.step(self, dt)
		max_alt = maxf(max_alt, earth_altitude())
		if on_step.is_valid():
			on_step.call(dt)
		return
	_rotate(dt)
	var acc := _burn(dt)
	var r := radius()
	var mu: float = MU[body]
	if grounded:
		if acc <= mu / (r * r):
			return
		grounded = false
		flags["lifted"] = true
	_rcs(dt)
	var tx := cos(ang) * acc + rcs_x
	var ty := sin(ang) * acc + rcs_y
	for c in challenges.values():
		var extra: Vector2 = c.push(self, dt)
		tx += extra.x
		ty += extra.y
	if pilot != null:
		pilot.felt(tx, ty, dt)
	# Kick-Drift-Kick: hält Orbits auch im Zeitraffer stabil.
	var g := -mu / (r * r * r)
	vx += (g * x + tx) * dt * 0.5
	vy += (g * y + ty) * dt * 0.5
	x += vx * dt
	y += vy * dt
	r = radius()
	g = -mu / (r * r * r)
	vx += (g * x + tx) * dt * 0.5
	vy += (g * y + ty) * dt * 0.5
	var before := speed()
	_drag(dt)
	if not coasting:
		felt_g = lerpf(felt_g, maxf(acc, (before - speed()) / dt) / 9.81, minf(1.0, dt * 4.0))
		max_g = maxf(max_g, felt_g)
	_heat_up(dt)
	_change_body()
	max_alt = maxf(max_alt, earth_altitude())
	if time_10km == 0.0 and max_alt >= 10000.0:
		time_10km = t
	if altitude() <= ground_level() and outcome == "":
		_touch_down()
	elif outcome == "":
		for c in challenges.values():
			c.check(self, dt)
	if thrust_now <= 0.0 and not in_atmosphere():
		for seg in segs:
			if seg["regen"] > 0.0:
				seg["fuel"] = minf(seg["fuel_max"], seg["fuel"] + seg["regen"] * dt / 60.0)
	_check_flags()
	if on_step.is_valid():
		on_step.call(dt)


## Verbrennt Treibstoff und gibt die Schubbeschleunigung in m/s² zurück.
func _burn(dt: float) -> float:
	thrust_now = 0.0
	if not ignited or coasting:
		return 0.0
	var seg := bottom()
	var mass := Parts.total_mass(segs)
	after_left = maxf(0.0, after_left - dt)
	if throttle > 0.0 and not stalled and Parts.seg_fuel(seg) > 0.0:
		var out := Parts.engine_output(seg, levels, air(), after_left > 0.0)
		thrust_now += out[0] * throttle
		var use: float = out[1] * throttle * dt
		if seg["sides"] > 0:
			seg["side_fuel"] -= use
			if seg["side_fuel"] <= 0.0:
				seg["fuel"] = maxf(0.0, seg["fuel"] + seg["side_fuel"])
				_drop_sides(seg)
		else:
			seg["fuel"] = maxf(0.0, seg["fuel"] - use)
	if seg["boosters"] > 0:
		thrust_now += seg["booster_thrust"]
		seg["booster_fuel"] -= seg["booster_flow"] * dt
		if seg["booster_fuel"] <= 0.0:
			seg["booster_fuel"] = 0.0
			seg["boosters"] = 0
			seg["booster_dry"] = 0.0
			seg["booster_thrust"] = 0.0
			seg["booster_flow"] = 0.0
			seg["ids"] = seg["ids"].filter(func(id: String) -> bool: return Parts.part(id)["kind"] != "booster")
			events.append("boosters")
	return thrust_now / mass


func _drop_sides(seg: Dictionary) -> void:
	seg["side_fuel"] = 0.0
	seg["side_dry"] = 0.0
	seg["sides"] = 0
	seg["ids"] = seg["ids"].filter(func(id: String) -> bool: return Parts.part(id)["kind"] != "sidetank")
	events.append("sides")


func _find_rcs() -> Dictionary:
	for seg in segs:
		if seg["gas"] > 0.0:
			return seg
	return {}


## Steuerdüsen gleichen in den Ziel-Lagen das Tempo selbst an: "Ziel bremsen" auf null,
## "Zum Ziel" auf langsame Annäherung.
func _rcs(dt: float) -> void:
	rcs_x = 0.0
	rcs_y = 0.0
	if sas < 4 or coasting or thrust_now > 0.0 or grounded or not _meets() or in_atmosphere():
		return
	var seg := _find_rcs()
	var rel := target_relative(target)
	if seg.is_empty() or rel[4] > RCS_RANGE:
		return
	var closing := clampf(rel[4] / 60.0, 2.0, 18.0 if rel[4] > 3000.0 else 11.0) if sas == 5 else 0.0
	var ex: float = rel[0] / rel[4] * closing - rel[2]
	var ey: float = rel[1] / rel[4] * closing - rel[3]
	var e := sqrt(ex * ex + ey * ey)
	if e < 1.0:
		return
	var a := minf(1.5, e / dt)
	seg["gas"] = maxf(0.0, seg["gas"] - a * Parts.total_mass(segs) / 2500.0 * dt)
	rcs_x = ex / e * a
	rcs_y = ey / e * a


func _rotate(dt: float) -> void:
	if grounded:
		om = 0.0
		return
	var aim := ang
	var follow := true
	if chute_open > 0.0:
		aim = up_angle()
	elif pilot != null and pilot.steers(self):
		aim = pilot.aim
	elif sas == 1 and speed() > 1.0:
		aim = atan2(vy, vx)
	elif sas == 2:
		# Kurz vor dem Boden zieht die Senkrechte, damit die Rakete aufrecht aufsetzt.
		var r := radius()
		aim = atan2(-vy + y / r * 3.0, -vx + x / r * 3.0)
	elif sas == 3:
		aim = up_angle()
	elif sas >= 4 and sas < 7 and _meets() and _beside_target():
		var rel := target_relative(target)
		var phase := dock_phase() if sas == 6 else []
		if (sas == 4 or sas == 6 and (phase.is_empty() or phase[0] != "hin")) and rel[5] > 0.2:
			aim = atan2(-rel[3], -rel[2])
		elif sas >= 5:
			aim = atan2(rel[1], rel[0])
	elif Bodies.has_air(body) and in_atmosphere() and throttle <= 0.0 and vertical_speed() < 0.0 and (speed() > 400.0 or finishing):
		# Beim schnellen Eintritt dreht die Luft das schwere Heck nach vorn. Darauf baut auch die Hitze-Vorhersage.
		aim = atan2(-vy, -vx)
	else:
		follow = false
	if coasting:
		om = 0.0
		if follow:
			ang = aim
		return
	var accel := 2.5 / (1.0 + Parts.total_mass(segs) / 8.0) * (1.0 if _find_rcs().is_empty() else 2.5)
	var want := 0.0
	var turn := turn_input
	for c in challenges.values():
		turn = c.steer(self, turn)
	if turn != 0.0:
		want = -turn * 1.1
	elif follow:
		want = clampf(angle_difference(ang, aim) * 1.5, -1.0, 1.0)
	om = move_toward(om, want, accel * dt)
	ang = wrapf(ang + om * dt, -PI, PI)


## So stark (in g) darf der Schirm bremsen: sanft, aber hart genug, um rechtzeitig langsam zu sein.
func _chute_limit(v: float, alt: float) -> float:
	return maxf(CHUTE_G, 1.2 * (v * v / (2.0 * maxf(alt - 200.0, 1.0)) / 9.81 + 1.0))


func _drag(dt: float) -> void:
	var rho := air() * 1.2
	if rho <= 0.0:
		return
	var v := speed()
	if v < 0.001:
		return
	# Der Schirm entfaltet sich stufenweise: erst weiter, wenn die Bremsung erträglich ist.
	if chute_armed and altitude() < 8000.0 and v < segs[0]["chute_speed"] and drag_g < _chute_limit(v, altitude()):
		chute_open = minf(1.0, chute_open + dt / 3.0)
	var flow := ang - atan2(vy, vx)
	var side := sin(flow)
	# Mit dem flachen Heck voran bremst die Luft deutlich stärker als mit der Spitze.
	var tail := maxf(0.0, -cos(flow))
	var cda: float = 0.4 * (1.0 + 4.0 * side * side) + 1.2 * tail * tail + 0.15 * bottom()["sides"] + 400.0 * segs[0]["chute_size"] * chute_open * chute_open
	var k := 0.5 * rho * cda / (Parts.total_mass(segs) * 1000.0)
	var f := 1.0 / (1.0 + k * v * dt)
	drag_g = v * (1.0 - f) / dt / 9.81
	vx *= f
	vy *= f


func _change_body() -> void:
	var next := body_at(body, x, y, now())
	if next == body:
		return
	var inward: bool = Bodies.LIST[next]["parent"] == body
	var m := body_state(next if inward else body, now())
	var way := -1.0 if inward else 1.0
	x += way * m[0]
	y += way * m[1]
	vx += way * m[2]
	vy += way * m[3]
	body = next
	if body == MOND:
		flags["soi"] = true
	if not _near_earth(body) and not "erde" in targets:
		targets.append("erde")
	_after_body_change()


func _after_body_change() -> void:
	stop_skip()
	dropped.clear()
	events.append("soi")


func _touch_down() -> void:
	impact_speed = speed()
	if not Bodies.LIST[body]["solid"]:
		burned = true
		outcome = "crash"
		return
	var level := ground_level()
	# Tief unter dem Boden heißt: seitlich in eine Wand geflogen, etwa am Schacht der Lavahöhle.
	# Wer schnell fällt, ist nach einem Schritt auch ohne Wand so tief: Das ist ein Aufschlag.
	if altitude() < level - 4.0 and vertical_speed() > -WALL_SINK:
		for c in challenges.values():
			if c.wall(self):
				return
	var normal := up_angle() + ground_slope()
	var tilt := absf(angle_difference(normal, ang))
	var legs: bool = bottom()["legs"]
	var limit: float = bottom()["leg_limit"] if legs else 6.0
	limit += soft
	var max_tilt := deg_to_rad((25.0 if legs else 12.0) + 2.0 * soft)
	if chute_open > 0.5:
		limit = maxf(limit, 13.0 + soft)
		max_tilt = PI
	var r := radius()
	x *= (RADIUS[body] + level) / r
	y *= (RADIUS[body] + level) / r
	if (impact_speed > limit or tilt > max_tilt) and not _use_life():
		outcome = "crash"
		return
	vx = 0.0
	vy = 0.0
	om = 0.0
	ang = normal
	grounded = true
	if body == MOND:
		flags["moon"] = true
	if not at_home():
		throttle = 0.0
	for c in challenges.values():
		if c.landed(self):
			return
	if not at_home():
		outcome = "moon"
	elif max_alt > 50.0:
		outcome = "recovered"


## Gibt es an diesem Ziel noch etwas zu tun?
func _wants(id: String) -> bool:
	if challenges.values().any(func(c) -> bool: return c.wants(self, id)):
		return true
	match id:
		"wrack": return not flags.has("dock_wrack") or (has_arm() and not flags.has("pick_wrack"))
		"notruf": return not flags.has("dock_notruf")
	return false


func _dock(id: String) -> void:
	stop_skip()
	for c in challenges.values():
		if c.arrive(self, id):
			return
	match id:
		"wrack":
			flags["dock_wrack"] = true
			if has_arm():
				flags["pick_wrack"] = true
				segs[0]["cargo"] = 1
				segs[0]["dry"] += SALVAGE_MASS
				events.append("pick_wrack")
			else:
				events.append("dock_wrack")
		"notruf":
			flags["dock_notruf"] = true
			if free_seats() > 0 and claim.is_valid() and not claim.call("notruf"):
				# Wer in der Nähe bleibt, bekommt ihn, falls der andere abstürzt.
				flags.erase("dock_notruf")
				if not flags.has("taken_notruf"):
					events.append("taken_notruf")
				flags["taken_notruf"] = true
			elif free_seats() > 0:
				flags["pick_notruf"] = true
				passengers += 1
				segs[0]["dry"] += RESCUE_MASS
				events.append("pick_notruf")
			else:
				events.append("no_seat")


func _check_flags() -> void:
	if grounded or thrust_now > 0.0 or outcome != "":
		return
	for id in targets:
		if id == "mond" or body != target_body(id) or not _wants(id):
			continue
		var rel := target_relative(id)
		if rel[4] < DOCK_DIST and rel[5] < DOCK_SPEED:
			_dock(id)
	var o := orbit()
	if at_home() and o[1] > ATMO and o[0] < MOON_DIST:
		flags["orbit"] = true
	elif at_home() and o[0] > ATMO and o[0] < MOON_DIST:
		# am höchsten Punkt so viel schneller, und der tiefste läge über der Luft
		var ra: float = o[0] + RADIUS[ERDE]
		var rp := RADIUS[ERDE] + ATMO
		orbit_gap = minf(orbit_gap, sqrt(2.0 * MU[ERDE] * rp / (ra * (ra + rp))) - absf(x * vy - y * vx) / ra)
	elif body == MOND and o[1] > 0.0 and o[0] < MOON_SOI - RADIUS[MOND]:
		flags["morbit"] = true


## Schätzt, wo die Rakete ohne weiteren Schub aufkommt (Bodenstrecke wie ground_pos).
func landing_forecast() -> float:
	if not Bodies.has_air(body) or grounded:
		return ground_pos()
	return _fall(body, x, y, vx, vy, heat)[0]


## Rechnet einen Fall durch die Luft voraus: [Bodenstrecke, Spitzenhitze, Tempo am Boden, INF ohne Boden]. weight in Tonnen, ohne Angabe das ganze Schiff.
func _fall(b: int, px: float, py: float, ux: float, uy: float, hot: float, weight := 0.0) -> Array:
	var peak := hot
	var shield := has_shield()
	var mass := (weight if weight > 0.0 else Parts.total_mass(segs)) * 1000.0
	var down := INF
	var chute: bool = segs[0]["chute"]
	var open := chute_open
	var pull := 0.0
	var mu: float = MU[b]
	var roof := Bodies.atmo(b)
	for i in 1500:
		var r := sqrt(px * px + py * py)
		var alt := r - RADIUS[b]
		if alt <= 0.0:
			down = sqrt(ux * ux + uy * uy)
			break
		var dt := 0.1 if alt < 9000.0 else 0.5
		var g := -mu / (r * r * r)
		ux += g * px * dt
		uy += g * py * dt
		var v := sqrt(ux * ux + uy * uy)
		if alt < roof:
			var thick := density(b, alt)
			var falling := px * ux + py * uy < 0.0
			if chute and falling and alt < 8000.0 and v < segs[0]["chute_speed"] and pull < _chute_limit(v, alt):
				open = minf(1.0, open + dt / 3.0)
			var cda: float = (1.6 if falling else 0.4) + 400.0 * segs[0]["chute_size"] * open * open
			hot = (hot + heating(v, thick, shield, not falling, b) * dt) * exp(-HEAT_COOL * dt)
			peak = maxf(peak, hot)
			var f := 1.0 / (1.0 + 0.6 * thick * cda / mass * v * dt)
			pull = v * (1.0 - f) / dt / 9.81
			ux *= f
			uy *= f
		px += ux * dt
		py += uy * dt
	if down == INF and open >= 1.0:          # hängt noch am offenen Schirm: unten in der dichteren Luft ist er entsprechend langsamer
		down = sqrt((ux * ux + uy * uy) * density(b, sqrt(px * px + py * py) - RADIUS[b]) / density(b, 0.0))
	return [wrapf(PI / 2.0 - atan2(py, px), -PI, PI) * RADIUS[b], peak, down]


## Der Bereich um einen Himmelskörper, wie er in den Ereignissen heißt.
static func _area(b: int) -> String:
	return Bodies.LIST[b]["name"] + "bereich"


## Rechnet die antriebslose Bahn voraus, inklusive Eintritt in den Mondbereich.
func predict() -> void:
	path_earth = PackedVector2Array()
	path_moon = PackedVector2Array()
	path_next = PackedVector2Array()
	path_sun = PackedVector2Array()
	far_pass = []
	encounter = []
	path_impact = false
	path_moon_pe = INF
	event_list = []
	closest_dist = INF
	for c in challenges.values():
		c.forecast(self, -1, 0.0, 0.0)
	if busy != null:
		return
	_track_transfer()
	heat_forecast = _fall(body, x, y, vx, vy, heat)[1] if Bodies.has_air(body) and in_atmosphere() and not grounded and vertical_speed() < 0.0 else 0.0
	if grounded:
		return
	for c in challenges.values():
		event_list.append_array(c.marks(self))
	if has_computer():
		var w := window_time()
		if w < INF:
			var half := absf(transfer_dv()) / maxf(_full_accel(), 0.5) * 0.5 if computer_level() >= 2 else 0.0
			event_list.append(["Startfenster " + TARGETS[target]["name"], t + w - half - 4.0])
	var track := target_body(target) if _meets() else -1      # nur im Bereich dieses Himmelskörpers zählt die Annäherung
	var was_high := not in_atmosphere()
	var landing_marked := not at_home() and altitude() < _landing_height(body)
	var b := body
	var px := x
	var py := y
	var ux := vx
	var uy := vy
	var time := t
	var turned := 0.0
	var climb_before := x * vx + y * vy
	var last := atan2(py, px)
	_mark_path(px, py)
	var beyond := false                 # nach dem Verlassen des eigenen Bereichs zählen nur noch die Ereignisse, keine Bahn für die Karte
	for i in 700 if not leaving() else 1400:
		var mu: float = MU[b]
		var r := sqrt(px * px + py * py)
		var dt := fine_step(b, px, py, ux, uy, epoch + time, 0.03 * sqrt(r * r * r / mu))
		for part in ONE_PART if _near_earth(b) else THREE_PARTS:
			var h: float = dt * part
			var g := -mu / (r * r * r)
			ux += g * px * h * 0.5
			uy += g * py * h * 0.5
			px += ux * h
			py += uy * h
			r = sqrt(px * px + py * py)
			g = -mu / (r * r * r)
			ux += g * px * h * 0.5
			uy += g * py * h * 0.5
		time += dt
		var climb_now := px * ux + py * uy
		if i > 0 and climb_before > 0.0 and climb_now <= 0.0:
			event_list.append(["Apoapsis", time - dt * climb_now / minf(climb_now - climb_before, -0.001)])
		elif i > 0 and climb_before < 0.0 and climb_now >= 0.0:
			event_list.append(["Periapsis", time - dt * climb_now / maxf(climb_now - climb_before, 0.001)])
		climb_before = climb_now
		if Bodies.has_air(b):
			var high := r > RADIUS[b] + Bodies.atmo(b)
			if was_high and not high:
				event_list.append(["Atmosphäre", time - dt])
				if heat_forecast == 0.0:
					heat_forecast = _fall(b, px, py, ux, uy, 0.0)[1]
			was_high = high
		elif not landing_marked and r < RADIUS[b] + _landing_height(b):
			landing_marked = true
			event_list.append(["Landeanflug", time])
		if b == track:
			_track_target(px, py, ux, uy, time, dt)
		if not beyond:
			_mark_path(px, py)
		elif encounter.is_empty():
			path_sun.append(Vector2(px, py))
		if b == Bodies.SONNE and encounter.is_empty():
			_track_body(px, py, epoch + time)
		if leaving() and b == body and r > Bodies.soi(b) * Transfer.EDGE:
			if not encounter.is_empty():
				# Heimgekommen und wieder hinaus: So weit rechnet die Vorhersage nicht.
				_add_closest()
				return
			event_list.append([_area(b) + " verlassen", time + 2.0])
			beyond = true
			var off := body_state(b, epoch + time)
			px += off[0]
			py += off[1]
			ux += off[2]
			uy += off[3]
			b = Bodies.LIST[b]["parent"]
			turned = 0.0
			last = atan2(py, px)
			climb_before = px * ux + py * uy
			continue
		if not Bodies.is_home(b):
			path_moon_pe = minf(path_moon_pe, r - RADIUS[b])
			if r > Bodies.soi(b) * 1.01:
				event_list.append([_area(b) + " verlassen", time + 2.0])
				_add_closest()
				return
		elif r > MOON_DIST * 2.5 and climb_now > 0.0 and not leaving():
			_add_closest()
			return
		if r < RADIUS[b]:
			# zwischen den beiden letzten Schritten genau treffen
			var back := clampf((RADIUS[b] - r) / maxf(-climb_now / r * dt, 0.001), 0.0, 1.0)
			for c in challenges.values():
				c.forecast(self, b, px - ux * dt * back, py - uy * dt * back)
			path_impact = true
			_add_closest()
			return
		var a := atan2(py, px)
		turned += absf(angle_difference(last, a))
		last = a
		if turned > (TAU if not beyond or target != "sonne" else 2.2 * TAU):      # von der Sonne kommt man erst nach zwei Runden heim
			_add_closest()
			return
		var next := body_at(b, px, py, epoch + time)
		if next != b and Bodies.LIST[next]["parent"] == b:
			if not encounter.is_empty():
				# Einen zweiten Wechsel rechnet die Vorhersage nicht voraus.
				_add_closest()
				return
			var m := body_state(next, epoch + time)
			encounter = [m[0], m[1]]
			event_list.append([_area(next), time + 2.0])
			b = next
			px -= m[0]
			py -= m[1]
			ux -= m[2]
			uy -= m[3]
			turned = 0.0
			last = atan2(py, px)
			climb_before = px * ux + py * uy
			was_high = true
			path_moon_pe = INF
			if not beyond:
				_mark_path(px, py)
	_add_closest()


## Ein Punkt der Vorhersage. Jede Bahn enthält nur Orte, die vom selben Himmelskörper aus gemessen sind.
func _mark_path(px: float, py: float) -> void:
	if encounter.is_empty() and at_home():
		path_earth.append(Vector2(px, py))
	elif encounter.is_empty() or at_home():
		path_moon.append(Vector2(px, py))
	else:
		path_next.append(Vector2(px, py))


## Ab dieser Höhe über einem Körper ohne Luft kündigt die Vorhersage die Landung an.
static func _landing_height(b: int) -> float:
	return minf(15000.0, RADIUS[b] * 5.0) if Bodies.LIST[b]["solid"] else -INF


## Merkt sich die engste Annäherung an das Ziel, linear zwischen zwei Schritten verfeinert.
func _track_target(px: float, py: float, ux: float, uy: float, time: float, dt: float) -> void:
	var s := target_state(target, epoch + time)
	var dx: float = px - s[0]
	var dy: float = py - s[1]
	var dvx: float = ux - s[2]
	var dvy: float = uy - s[3]
	var v2 := dvx * dvx + dvy * dvy
	var back := clampf((dx * dvx + dy * dvy) / maxf(v2, 0.0001), 0.0, dt)
	dx -= dvx * back
	dy -= dvy * back
	var d := sqrt(dx * dx + dy * dy)
	if d < closest_dist:
		closest_dist = d
		closest_speed = sqrt(v2)
		closest_time = time - back


## Wie nah die Bahn dem Himmelskörper kommt, der das Ziel ist. Für die Karte genügt der nächste Rechenschritt.
func _track_body(px: float, py: float, when: float) -> void:
	var goal: int = TARGETS[target].get("body", Bodies.SONNE)
	if goal == Bodies.SONNE:
		return
	var there := body_state(goal, when)
	var d := Vector2(px - there[0], py - there[1]).length()
	if far_pass.is_empty() or d < far_pass[0]:
		far_pass = [d, Vector2(px, py), Vector2(there[0], there[1]), when]


func _add_closest() -> void:
	if closest_dist > near_range():
		return
	var out := Parts.engine_output(bottom(), levels, 0.0)
	var accel: float = maxf(out[0] / Parts.total_mass(segs), 1.0)
	event_list.append(["Annäherung", closest_time - closest_speed / accel * 0.5 - 6.0])
