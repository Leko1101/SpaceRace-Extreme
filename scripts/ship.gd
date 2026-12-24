extends RefCounted
## Flugsimulation eines Spielers. Reine Logik ohne Grafik, damit sie testbar bleibt.
##
## Koordinaten sind relativ zum Himmelskörper, in dessen Einflussbereich die Rakete ist
## (body, Nummer aus bodies.gd), y zeigt nach oben. Position und Geschwindigkeit liegen in
## einzelnen 64-Bit-Floats, weil Vector2 nur 32 Bit hat und auf Mondentfernung ruckeln würde.

const Parts = preload("res://scripts/parts.gd")
const Docking = preload("res://scripts/docking.gd")
const Base = preload("res://scripts/projects/moonbase.gd")

const Bodies = preload("res://scripts/bodies.gd")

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
## So weit kommen Schiffe heute. Ein Körper mehr in dieser Liste genügt, dann wechseln Flug und Vorhersage in seinen Bereich.
static var REACHABLE: Array[int] = [ERDE, MOND]
const HEAT_RATE := 0.42             # Aufheizung je Sekunde bei 1000 m/s in dichter Luft
const NOSE_FACTOR := 0.35           # beim Steigen schneidet die Spitze durch die Luft
const HEAT_COOL := 0.05             # Anteil der Hitze, der je Sekunde abgestrahlt wird
const SHIELD_FACTOR := 0.3          # so viel Hitze kommt durch den Hitzeschild
const RCS_RANGE := 5000.0            # weiter weg fressen die Bahnunterschiede das Düsengas auf
const CHUTE_G := 3.0                # so stark bremst der Schirm beim Entfalten, wenn genug Höhe bleibt
const SAS_NAMES: Array[String] = ["Halten", "Prograd", "Retrograd", "Senkrecht", "Ziel bremsen", "Zum Ziel", "Docken"]
const SKIP_SECONDS := 4.0           # so lange dauert jedes Vorspulen in echter Zeit

## Ziele auf Kreisbahnen um die Erde, im Uhrzeigersinn. r = Bahnradius.
const TARGETS := {
	"mond": {"name": "Mond", "r": MOON_DIST, "start": MOON_START},
	"station": {"name": "Raumstation", "r": 160000.0, "start": 0.4},
	"wrack": {"name": "Wrack", "r": 220000.0, "start": -1.2},
	"notruf": {"name": "Notruf", "r": 190000.0, "start": 2.1},      # nur bei offenem Rettungsauftrag
}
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
var depot := 0.0                    # so voll macht die eigene Station die laufende Stufe, 0 bis 1
var soft := 0.0                     # so viel m/s härter darf dank Besatzung die Landung sein
var berth := Callable()             # fragt die Station nach dem Andockplatz: berth(uid) -> Dictionary aus projects/project.gd
var site := ""                      # Ort der Mondbasis, "" solange es keine gibt. Nur dort hat der Mond echtes Gelände
var moon := Callable()              # fragt die Basis: moon() -> {"open", "boxes", "tank"}
var cargo := {}                     # Waren vom Mond an Bord
var miss := INF                     # so viele Meter neben dem Landeplatz träfe die Bahn ohne Schub auf, INF = gar nicht
var docking: Docking = null         # läuft, solange ein Modul von Hand angedockt wird
var dock_up := 0.0
var dock_check := 0.0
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

# Bahnvorhersage
var event_list: Array = []          # [Name, Zeitpunkt]
var closest_dist := INF
var closest_speed := 0.0
var closest_time := 0.0
var nav_burn := false               # das Startfenster ist da, der Transfer läuft
var dock_brake := false             # der Dockrechner bremst, bis das Tempo weg ist
var nav_idle := 0                   # so viele Vorhersagen lang ohne Schub im laufenden Transfer
var path_earth := PackedVector2Array()
var path_moon := PackedVector2Array()
var encounter: Array = []           # Mondposition beim Eintritt [x, y]
var path_impact := false
var path_moon_pe := INF


func _init(stack: Array, lv: Dictionary) -> void:
	levels = lv
	segs = Parts.build_segments(stack, lv)
	start_mass = Parts.total_mass(segs)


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


static func target_state(id: String, time: float) -> Array:
	if id == "mond":
		return moon_state(time)
	return circle_state(ERDE, TARGETS[id]["r"], TARGETS[id]["start"], time)


## Ort und Tempo auf einer Kreisbahn im Uhrzeigersinn, start ist der Winkel zur Weltzeit 0.
static func circle_state(around: int, r: float, start: float, time: float) -> Array:
	var w := -sqrt(MU[around] / (r * r * r))
	var a := start + w * time
	return [r * cos(a), r * sin(a), -r * w * sin(a), r * w * cos(a)]


## Relativ zum Ziel: [dx, dy, dvx, dvy, Abstand, Tempo]. Leer, wenn nicht im Erdbereich.
func target_relative(id: String) -> Array:
	if not at_home():
		return []
	var s := target_state(id, now())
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


## Meter rechts vom Landeplatz der Mondbasis. INF, wenn es hier keinen gibt.
func site_gap() -> float:
	if body != MOND or site == "":
		return INF
	return gap_at(x, y)


func gap_at(px: float, py: float) -> float:
	return wrapf(PI / 2.0 - atan2(py, px) - (PI / 2.0 - Base.SITES[site]["angle"]), -PI, PI) * RADIUS[MOND]


func ground_level() -> float:
	var d := site_gap()
	return Base.height(site, d) if absf(d) < 2500.0 else 0.0


## Steigung des Bodens nach rechts als Winkel.
func ground_slope() -> float:
	var d := site_gap()
	return Base.slope(site, d) if absf(d) < 2500.0 else 0.0


## Steht das Schiff so nah an der offenen Basis, dass sie es betanken und beladen kann?
func at_base() -> bool:
	return grounded and flags.has("at_base") and moon.is_valid() and moon.call()["open"] and Base.rating(site, site_gap()) >= 2


## Über der Seite des Mondes, von der man die Erde nicht sieht?
func far_side() -> bool:
	var m := moon_state(now())
	return body == MOND and x * m[0] + y * m[1] > 0.35 * radius() * MOON_DIST


func speed() -> float:
	return sqrt(vx * vx + vy * vy)


func vertical_speed() -> float:
	return (x * vx + y * vy) / radius()


func up_angle() -> float:
	if docking != null:
		return dock_up      # beim Andocken bleibt das Bild stehen, sonst wandert die Lenkung unter der Hand
	return atan2(y, x)


func earth_altitude() -> float:
	var b := body
	var ex := x
	var ey := y
	while not Bodies.is_home(b) and Bodies.LIST[b]["parent"] >= 0:
		var m := body_state(b, now())
		ex += m[0]
		ey += m[1]
		b = Bodies.LIST[b]["parent"]
	return sqrt(ex * ex + ey * ey) - RADIUS[b]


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
static func heating(v: float, density: float, shield: bool, climbing := false) -> float:
	return HEAT_RATE * sqrt(density) * pow(v / 1000.0, 5.0) * (SHIELD_FACTOR if shield else 1.0) * (NOSE_FACTOR if climbing else 1.0)


func _heat_up(dt: float) -> void:
	heat = (heat + (heating(speed(), air(), has_shield(), vertical_speed() > 0.0) * dt if Bodies.has_air(body) else 0.0)) * exp(-HEAT_COOL * dt)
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


func can_refuel() -> bool:
	var seg := bottom()
	return depot > 0.0 and not flags.has("refuel") and not seg["engines"].is_empty() and seg["fuel"] < seg["fuel_max"] * minf(depot, 0.95)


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


func cycle_sas() -> void:
	if not has_computer():
		return
	var near := false
	if target != "mond":
		var rel := target_relative(target)
		near = not rel.is_empty() and rel[4] < 40000.0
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
	return sqrt(2.0 * MU[ERDE] * (1.0 / r - 1.0 / (r + TARGETS[target]["r"]))) - speed()


## Merkt sich, dass der Transfer begonnen hat: Danach zeigt window_time schon auf das nächste Fenster.
func _track_transfer() -> void:
	if computer_level() < 2 or not at_home() or in_atmosphere():
		nav_burn = false
		return
	if nav_burn:
		nav_idle = 0 if thrust_now > 0.0 else nav_idle + 1
		var left := transfer_dv() * (1.0 if TARGETS[target]["r"] > radius() else -1.0)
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
	if body == MOND:
		return _moon_plan()
	if in_atmosphere():
		return []
	var dv := transfer_dv()
	var way := "in Flugrichtung" if dv > 0.0 else "gegen die Flugrichtung"
	if nav_burn:
		return ["JETZT VOLLGAS %s: noch %d m/s" % [way, int(absf(dv))], "Lage %s. Bei 0 den Schub aus." % ("Prograd" if dv > 0.0 else "Retrograd"), true]
	var w := window_time()
	if w == INF:
		return []
	w = maxf(0.0, w - absf(dv) / maxf(_full_accel(), 0.5) * 0.5)
	return ["Startfenster %s in %d:%02d" % [TARGETS[target]["name"], int(w) / 60, int(w) % 60], "Dann %d m/s %s. Du hast noch %d m/s." % [int(absf(dv)), way, int(delta_v())], false]


const DIVE := -5000.0                # so tief unter den Boden zielt die Bahn zur Mondbasis

## Umlauf um den Mond in Rechenform: [Radius, Winkel, Drehsinn, Winkeltempo], [] ohne ruhige Bahn.
func _moon_ring() -> Array:
	if body != MOND or grounded:
		return []
	var o := orbit()
	if o[1] < 1500.0 or o[0] > 90000.0 or o[2] > 0.35:
		return []
	var r: float = (o[0] + o[1]) * 0.5 + RADIUS[MOND]
	return [r, atan2(y, x), signf(x * vy - y * vx), sqrt(MU[MOND] / (r * r * r))]


## Wann und wie stark bremsen, damit die Bahn am Landeplatz auftrifft: [Sekunden, m/s]. Die letzten Meter bleiben Handarbeit.
func landing_burn() -> Array:
	var ring := _moon_ring()
	if ring.is_empty() or site == "":
		return []
	var ra: float = ring[0]
	var rp := RADIUS[MOND] + DIVE
	var e := (ra - rp) / (ra + rp)
	var p := rp * (1.0 + e)
	var travel := PI - acos(clampf((p / RADIUS[MOND] - 1.0) / e, -1.0, 1.0))
	var dv := sqrt(MU[MOND] / ra) - sqrt(2.0 * MU[MOND] * rp / (ra * (ra + rp)))
	var way: float = fposmod((Base.SITES[site]["angle"] - ring[1]) * ring[2] - travel, TAU)
	return [maxf(0.0, way / ring[3] - dv / maxf(_full_accel(), 0.5) * 0.5), dv]


## Vom Mondorbit nach Hause: Wann und wie viel in Flugrichtung, damit die Bahn knapp in die Lufthülle führt.
func home_burn() -> Array:
	var ring := _moon_ring()
	if ring.is_empty():
		return []
	var r: float = ring[0]
	var low := RADIUS[ERDE] + 9000.0
	var slow := sqrt(2.0 * MU[ERDE] * low / (MOON_DIST * (MOON_DIST + low)))
	var out := absf(MOON_OMEGA) * MOON_DIST - slow
	var v := sqrt(out * out + 2.0 * MU[MOND] * (1.0 / r - 1.0 / MOON_SOI))
	var e := maxf(r * v * v / MU[MOND] - 1.0, 1.01)
	var turn := acos(clampf(-1.0 / e, -1.0, 1.0))
	# Dorthin muss das Schiff den Mond verlassen: gegen dessen Flugrichtung, wenn es am Rand ankommt
	var leave := MOON_SOI / maxf(out * 1.15, 1.0)
	var m := moon_state(now() + leave)
	var goal := atan2(-m[3], -m[2])
	var way := fposmod((goal - ring[1]) * ring[2] - turn, TAU)
	var dv: float = v - sqrt(MU[MOND] / r)
	return [maxf(0.0, way / ring[3] - dv / maxf(_full_accel(), 0.5) * 0.5), dv]


## Am Mond: wie stark am tiefsten Punkt gebremst werden muss, um im Orbit zu bleiben.
func _moon_plan() -> Array:
	var r := radius()
	var energy := 0.5 * speed() * speed() - MU[MOND] / r
	var low: float = orbit()[1] + RADIUS[MOND]
	if energy < 0.0 and orbit()[0] < MOON_SOI * 0.5:
		var home := not cargo.is_empty() or flags.has("at_base")
		var burn := home_burn() if home else landing_burn()
		if burn.is_empty():
			return []
		var what := "in Flugrichtung" if home else "gegen die Flugrichtung bremsen"
		if burn[0] < 3.0:
			return ["JETZT %d m/s %s" % [int(burn[1]), what], "Lage %s. Danach auf der Karte nachbessern." % ("Prograd" if home else "Retrograd"), true]
		return ["%s in %d:%02d" % ["Heimflug" if home else "Abstieg zur Mondbasis", int(burn[0]) / 60, int(burn[0]) % 60], "Dann %d m/s %s. Du hast noch %d m/s." % [int(burn[1]), what, int(delta_v())], false]
	if low < RADIUS[MOND]:
		return ["Kurs trifft den Mond", "Zum Vorbeifliegen kurz Schub in Lage Senkrecht geben.", false] if altitude() > 30000.0 else []
	var dv := sqrt(2.0 * (energy + MU[MOND] / low)) - sqrt(MU[MOND] / low)
	var near := r < low * 1.05
	return ["JETZT gegen die Flugrichtung bremsen" if near else "Mondorbit: am tiefsten Punkt %d m/s bremsen" % int(dv), "Lage Retrograd, bis die Bahn auf der Karte geschlossen ist.", near]


## Was beim Docken gerade zu tun ist: [Phase, Sekunden bis zum Bremsen]. Leer, wenn das Ziel weit weg ist.
## Phasen: fertig, bremsen, warten, hin
func dock_phase() -> Array:
	if docking != null or computer_level() < 3 or target == "mond" or not at_home() or in_atmosphere():
		return []
	var rel := target_relative(target)
	var d: float = rel[4]
	var v: float = rel[5]
	if d > 60000.0:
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
	return clampf(d / 150.0, 12.0, 45.0)


## Ansage des Dockrechners: [Text, Zusatz, dringend] oder [].
func dock_plan() -> Array:
	if docking != null or flags.has("dock_module") and target == "station" and target_relative("station")[4] < DOCK_DIST:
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


func in_atmosphere() -> bool:
	return altitude() < (Bodies.atmo(body) if Bodies.has_air(body) else 3000.0)


func can_warp() -> bool:
	return outcome == "" and docking == null and not grounded and thrust_now <= 0.0 and not in_atmosphere()


## Nichts mehr zu tun: Treibstoff leer oder Schirm draußen, und es geht zurück zur Erde.
func hands_off() -> bool:
	if outcome != "" or docking != null or grounded or not at_home() or thrust_now > 0.0:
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
	for e in event_list:
		var dt: float = e[1] - t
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
	if computer_level() >= 2 and e[0].begins_with("Startfenster"):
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


## Zeit bis zum Zündpunkt für einen Hohmann-Transfer zum Ziel, INF wenn nicht sinnvoll.
func window_time() -> float:
	if not at_home() or in_atmosphere():
		return INF
	var o := orbit()
	if o[2] > 0.15 or x * vy - y * vx > 0.0 or o[1] < ATMO:
		return INF
	var r1: float = (o[0] + o[1]) * 0.5 + RADIUS[ERDE]
	var r2: float = TARGETS[target]["r"]
	if absf(r2 - r1) < 6000.0:
		return INF
	var n1 := sqrt(MU[ERDE] / (r1 * r1 * r1))
	var n2 := sqrt(MU[ERDE] / (r2 * r2 * r2))
	var semi := (r1 + r2) * 0.5
	var need := PI - n2 * PI * sqrt(semi * semi * semi / MU[ERDE])
	var s := target_state(target, now())
	var lead: float = up_angle() - atan2(s[1], s[0])
	var rate := n1 - n2
	if rate > 0.0:
		return fposmod(lead - need, TAU) / rate
	return fposmod(need - lead, TAU) / -rate


func update(real_dt: float) -> void:
	if outcome != "":
		return
	if finishing:
		_run_out()
		return
	if docking != null:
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
			total = minf(skip_left, skip_rate * real_dt)
			skip_left -= total
			if skip_left < 0.001:
				skip_left = 0.0
		else:
			total = real_dt * maxf(5.0, sqrt(r * r * r / MU[body]) * TAU / 15.0)
	else:
		skip_left = 0.0
	var max_step := 1.0 / 60.0
	if coasting:
		var r := radius()
		max_step = clampf(0.004 * sqrt(r * r * r / MU[body]), 0.25, 8.0)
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


## Rechnet den Rest eines entschiedenen Fluges zügig durch.
func _run_out() -> void:
	for i in 1200:
		coasting = not in_atmosphere()
		_step(0.5 if coasting else 1.0 / 60.0)
		if outcome != "":
			break
	coasting = false


func _step(dt: float) -> void:
	if docking != null:
		_step_docking(dt)
		return
	t += dt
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
	elif site != "" and body == MOND and outcome == "":
		_hit_base()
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
	if sas < 4 or coasting or thrust_now > 0.0 or grounded or target == "mond" or in_atmosphere():
		return
	var seg := _find_rcs()
	var rel := target_relative(target)
	if seg.is_empty() or rel.is_empty() or rel[4] > RCS_RANGE:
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
	elif sas == 1 and speed() > 1.0:
		aim = atan2(vy, vx)
	elif sas == 2:
		# Kurz vor dem Boden zieht die Senkrechte, damit die Rakete aufrecht aufsetzt.
		var r := radius()
		aim = atan2(-vy + y / r * 3.0, -vx + x / r * 3.0)
	elif sas == 3:
		aim = up_angle()
	elif sas >= 4 and target != "mond" and at_home():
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
	if turn_input != 0.0:
		want = -turn_input * 1.1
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
	_after_body_change()


func _after_body_change() -> void:
	stop_skip()
	dropped.clear()
	events.append("soi")


func _touch_down() -> void:
	impact_speed = speed()
	var level := ground_level()
	# Tief unter dem Boden heißt: seitlich in eine Wand geflogen, etwa am Schacht der Lavahöhle.
	# Wer schnell fällt, ist nach einem Schritt auch ohne Wand so tief: Das ist ein Aufschlag.
	if altitude() < level - 4.0 and vertical_speed() > -WALL_SINK:
		_hit_wall()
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
		_land_on_moon()
	elif max_alt > 50.0:
		outcome = "recovered"


## In der Nähe der Basis geht der Flug weiter: ausladen, tanken, Waren laden, wieder starten. Anderswo endet er.
func _land_on_moon() -> void:
	flags["moon"] = true
	throttle = 0.0
	var d := site_gap()
	if site == "" or Base.rating(site, d) == 0:
		outcome = "moon"
		return
	flags["at_base"] = true
	var uid := find_payload("modul")
	if uid != "" and Parts.part(uid)["place"] == "l":
		remove_payload("modul")
		flags["module_down"] = uid
		flags["module_off"] = d
		events.append("module_down")
	refuel_at_base(false)
	events.append("moon_base")


## Die Basis füllt die laufende Stufe halb, mit einem Treibstoff aus eigener Herstellung ganz.
func refuel_at_base(full: bool) -> void:
	var seg := bottom()
	if not at_base() or seg["engines"].is_empty():
		return
	var part: float = 1.0 if full else moon.call()["tank"] / 100.0
	if seg["fuel"] < seg["fuel_max"] * part:
		seg["fuel"] = seg["fuel_max"] * part
		seg["gas"] = seg["gas_max"]
		events.append("moon_fuel")


func cargo_count() -> int:
	return cargo.values().reduce(func(a: int, b: int) -> int: return a + b, 0)


func add_cargo(what: Dictionary) -> void:
	for g in what:
		cargo[g] = cargo.get(g, 0) + int(what[g])
		segs[0]["dry"] += int(what[g]) * Base.GOOD_MASS


func drop_cargo() -> Dictionary:
	var out := cargo
	segs[0]["dry"] -= cargo_count() * Base.GOOD_MASS
	cargo = {}
	return out


## Seitlich gegen Fels: langsam prallt das Schiff ab, schnell zerschellt es.
func _hit_wall() -> void:
	var up := Vector2(x, y).normalized()
	var right := Vector2(up.y, -up.x)
	var side := vx * right.x + vy * right.y
	if absf(side) > 4.0 + soft:
		flags["wall"] = true
		outcome = "crash"
		return
	# zurück zur Mitte des Schachts
	var back := -signf(site_gap())
	var push := back * absf(side) * 0.4 - side
	x += right.x * back * 0.6
	y += right.y * back * 0.6
	vx += right.x * push
	vy += right.y * push
	if absf(side) > 0.3:
		events.append("dock_bump")


## Auf die eigene Basis gestürzt?
func _hit_base() -> void:
	var d := site_gap()
	if absf(d) > 150.0 or altitude() > 60.0 or not moon.is_valid():
		return
	for b in moon.call()["boxes"]:
		if absf(d - b.x) < Base.CELL * 0.5 and altitude() < b.y + Base.CELL * 0.5:
			impact_speed = speed()
			flags["hit_base"] = true
			outcome = "crash"
			return


## Gibt es an diesem Ziel noch etwas zu tun?
func _wants(id: String) -> bool:
	match id:
		"station": return (has_payload("fracht") and not flags.has("dock_station")) or _station_module() or can_refuel() or not cargo.is_empty()
		"wrack": return not flags.has("dock_wrack") or (has_arm() and not flags.has("pick_wrack"))
	return not flags.has("dock_" + id)


func _station_module() -> bool:
	return has_payload("modul") and Parts.part(find_payload("modul")).get("place", "m") == "m"


func _dock(id: String) -> void:
	stop_skip()
	match id:
		"station":
			if not cargo.is_empty():
				events.append("goods_home")
			if _station_module():
				_begin_docking()
				if docking != null:
					return
			if has_payload("fracht") and not flags.has("dock_station"):
				flags["dock_station"] = true
				remove_payload("fracht")
				events.append("dock_station")
			if can_refuel():
				flags["refuel"] = true
				var seg := bottom()
				seg["fuel"] = seg["fuel_max"] * depot
				seg["gas"] = seg["gas_max"]
				events.append("refuel")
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


## Das Modul kommt auf die Nase, und die letzten Meter gehen von Hand. Bis dahin holt die Station das Schiff heran.
func _begin_docking() -> void:
	var at: Dictionary = berth.call(find_payload("modul")) if berth.is_valid() else {}
	if at.is_empty():
		if not flags.has("no_berth"):
			events.append("no_berth")
		flags["no_berth"] = true
		return
	var rel := target_relative("station")
	t += rel[4] / 20.0
	throttle = 0.0
	dock_up = up_angle()
	docking = Docking.new(at, _bare_height(), atan2(-rel[1], -rel[0]), rel[5], wrapf(deg_to_rad(at["phase"] + at["spin"] * now()), -PI, PI))
	events.append("docking")
	_follow_docking()


## Höhe der Rakete ohne das Modul, das beim Andocken auf der Nase sitzt.
func _bare_height() -> float:
	return Parts.total_height(segs) - Parts.PARTS["modul"]["h"]


## Setzt das Schiff dorthin, wo es beim Andocken relativ zur Station gerade ist.
func _follow_docking() -> void:
	var s := target_state("station", now())
	var half := docking.length * 0.5
	ang = docking.ang
	x = s[0] + docking.x - cos(ang) * half
	y = s[1] + docking.y - sin(ang) * half
	vx = s[2] + docking.vx
	vy = s[3] + docking.vy
	om = 0.0


func _step_docking(dt: float) -> void:
	t += dt
	thrust_now = 0.0
	dock_check -= dt
	if dock_check <= 0.0:
		dock_check = 0.25
		var at: Dictionary = berth.call(docking.uid) if berth.is_valid() else {}
		if at.is_empty():
			docking = null
			events.append("no_berth")
			flags["no_berth"] = true
			return
		docking.refresh(at)
	var turning := 0.0 if strafe else turn_input
	docking.step(dt, throttle_input, turn_input if strafe else 0.0, turning)
	_follow_docking()
	max_alt = maxf(max_alt, earth_altitude())
	events.append_array(docking.events.map(func(e: String) -> String: return "dock_" + e))
	docking.events.clear()
	if docking.crashed:
		impact_speed = docking.hit
		outcome = "crash"
	elif docking.docked:
		flags["dock_station"] = true
		flags["dock_module"] = docking.uid
		flags["dock_turn"] = docking.turn
		remove_payload("modul")
		# Das Modul bleibt, das Schiff löst sich davon und treibt langsam nach außen
		var out := docking.normal.rotated(docking.turn)
		var foot := docking.port_now() + out * (Docking.Station.CELL + 0.3 + Parts.total_height(segs))
		var s := target_state("station", now())
		ang = (-out).angle()
		x = s[0] + foot.x
		y = s[1] + foot.y
		vx = s[2] + out.x * 0.4
		vy = s[3] + out.y * 0.4
		docking = null
		events.append("dock_module")
	if on_step.is_valid():
		on_step.call(dt)


func _check_flags() -> void:
	if grounded or thrust_now > 0.0 or outcome != "":
		return
	if at_home():
		for id in targets:
			if id == "mond" or not _wants(id):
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


## Rechnet einen Fall durch die Luft voraus: [Bodenstrecke, Spitzenhitze].
func _fall(b: int, px: float, py: float, ux: float, uy: float, hot: float) -> Array:
	var peak := hot
	var shield := has_shield()
	var mass := Parts.total_mass(segs) * 1000.0
	var chute: bool = segs[0]["chute"]
	var open := chute_open
	var pull := 0.0
	var mu: float = MU[b]
	var roof := Bodies.atmo(b)
	for i in 1500:
		var r := sqrt(px * px + py * py)
		var alt := r - RADIUS[b]
		if alt <= 0.0:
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
			hot = (hot + heating(v, thick, shield, not falling) * dt) * exp(-HEAT_COOL * dt)
			peak = maxf(peak, hot)
			var f := 1.0 / (1.0 + 0.6 * thick * cda / mass * v * dt)
			pull = v * (1.0 - f) / dt / 9.81
			ux *= f
			uy *= f
		px += ux * dt
		py += uy * dt
	return [wrapf(PI / 2.0 - atan2(py, px), -PI, PI) * RADIUS[b], peak]


## Rechnet die antriebslose Bahn voraus, inklusive Eintritt in den Mondbereich.
func predict() -> void:
	path_earth = PackedVector2Array()
	path_moon = PackedVector2Array()
	encounter = []
	path_impact = false
	path_moon_pe = INF
	event_list = []
	closest_dist = INF
	miss = INF
	if docking != null:
		return
	_track_transfer()
	heat_forecast = _fall(body, x, y, vx, vy, heat)[1] if Bodies.has_air(body) and in_atmosphere() and not grounded and vertical_speed() < 0.0 else 0.0
	if grounded:
		return
	var brake := landing_burn()
	if has_computer() and not brake.is_empty():
		event_list.append(["Bremspunkt Mondbasis", t + brake[0] - 4.0])
	var home := home_burn()
	if has_computer() and not home.is_empty():
		event_list.append(["Heimflug", t + home[0] - 4.0])
	if has_computer():
		var w := window_time()
		if w < INF:
			var half := absf(transfer_dv()) / maxf(_full_accel(), 0.5) * 0.5 if computer_level() >= 2 else 0.0
			event_list.append(["Startfenster " + TARGETS[target]["name"], t + w - half - 4.0])
	var track := target != "mond"
	var was_high := not in_atmosphere()
	var landing_marked := not at_home() and altitude() < 15000.0
	var b := body
	var px := x
	var py := y
	var ux := vx
	var uy := vy
	var time := t
	var turned := 0.0
	var climb_before := x * vx + y * vy
	var last := atan2(py, px)
	if not Bodies.is_home(b):
		path_moon.append(Vector2(px, py))
	else:
		path_earth.append(Vector2(px, py))
	for i in 700:
		var mu: float = MU[b]
		var r := sqrt(px * px + py * py)
		var dt := 0.03 * sqrt(r * r * r / mu)
		var g := -mu / (r * r * r)
		ux += g * px * dt * 0.5
		uy += g * py * dt * 0.5
		px += ux * dt
		py += uy * dt
		r = sqrt(px * px + py * py)
		g = -mu / (r * r * r)
		ux += g * px * dt * 0.5
		uy += g * py * dt * 0.5
		time += dt
		var climb_now := px * ux + py * uy
		if i > 0 and climb_before > 0.0 and climb_now <= 0.0:
			event_list.append(["Apoapsis", time - dt * climb_now / minf(climb_now - climb_before, -0.001)])
		elif i > 0 and climb_before < 0.0 and climb_now >= 0.0:
			event_list.append(["Periapsis", time - dt * climb_now / maxf(climb_now - climb_before, 0.001)])
		climb_before = climb_now
		if Bodies.is_home(b):
			var high := r > RADIUS[b] + ATMO
			if was_high and not high:
				event_list.append(["Atmosphäre", time - dt])
				if heat_forecast == 0.0:
					heat_forecast = _fall(b, px, py, ux, uy, 0.0)[1]
			was_high = high
			if track:
				_track_target(px, py, ux, uy, time, dt)
		elif not landing_marked and r < RADIUS[b] + 15000.0:
			landing_marked = true
			event_list.append(["Landeanflug", time])
		if not Bodies.is_home(b):
			path_moon.append(Vector2(px, py))
			path_moon_pe = minf(path_moon_pe, r - RADIUS[b])
			if r > Bodies.soi(b) * 1.01:
				event_list.append([Bodies.LIST[b]["name"] + "bereich verlassen", time + 2.0])
				_add_closest()
				return
		else:
			path_earth.append(Vector2(px, py))
			if r > MOON_DIST * 2.5:
				_add_closest()
				return
		if r < RADIUS[b]:
			if b == MOND and site != "":
				# zwischen den beiden letzten Schritten genau treffen
				var back := (RADIUS[b] - r) / maxf(-climb_now / r * dt, 0.001)
				miss = gap_at(px - ux * dt * clampf(back, 0.0, 1.0), py - uy * dt * clampf(back, 0.0, 1.0))
			path_impact = true
			_add_closest()
			return
		var a := atan2(py, px)
		turned += absf(angle_difference(last, a))
		last = a
		if turned > TAU:
			_add_closest()
			return
		var next := body_at(b, px, py, epoch + time)
		if next != b and Bodies.LIST[next]["parent"] == b:
			var m := body_state(next, epoch + time)
			encounter = [m[0], m[1]]
			event_list.append([Bodies.LIST[next]["name"] + "bereich", time + 2.0])
			track = false
			b = next
			px -= m[0]
			py -= m[1]
			ux -= m[2]
			uy -= m[3]
			turned = 0.0
			last = atan2(py, px)
			climb_before = px * ux + py * uy
			path_moon.append(Vector2(px, py))
	_add_closest()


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


func _add_closest() -> void:
	if closest_dist > 60000.0:
		return
	var out := Parts.engine_output(bottom(), levels, 0.0)
	var accel: float = maxf(out[0] / Parts.total_mass(segs), 1.0)
	event_list.append(["Annäherung", closest_time - closest_speed / accel * 0.5 - 6.0])
