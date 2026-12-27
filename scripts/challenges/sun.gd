extends "res://scripts/challenges/challenge.gd"
## Der Flug nah an die Sonne. Heiß wird, wer ihr die Seite zeigt. Im Schatten des eigenen Hecks kühlt das Schiff wieder ab.
##
## Das Heck zeigt zur Sonne, wenn die Nase von ihr weg zeigt, das hält die Lage „Senkrecht“. Dann schluckt der Hitzeschild fast alles,
## ohne ihn das Triebwerk immerhin den größten Teil. Wer bremst oder beschleunigt, muss sich herausdrehen, und das geht nur kurz.
## Erst verbrennen die Spiegel an Bord, dann das Schiff. Der Rechner sagt nur an, wie lange es noch geht. Drehen müssen die Spieler.
##
## Aussetzen braucht genau so einen Moment: Klammern öffnen, Nase in Flugrichtung, HOLD Sekunden stillhalten. Hier zählt nur, wie nah
## an der Sonne das war und wie viele Spiegel heil sind. Was es dem Schwarm bringt, steht in projects/swarm.gd.
##
## Die Hitze strebt immer auf einen Wert zu, der von Abstand und Lage abhängt, siehe goal(). In voller Sonne ist er bei DEADLY genau 1.
## Alle Abstände zählen vom Mittelpunkt der Sonne aus, in den Ansagen steht die Höhe darüber.

const Bodies = preload("res://scripts/bodies.gd")
const Parts = preload("res://scripts/parts.gd")
const Swarm = preload("res://scripts/projects/swarm.gd")

const READY := true
const SONNE := Bodies.SONNE
const DEADLY := 1.6e7               # näher überlebt kein Schiff, das der Sonne für immer die Seite zeigt
const PACE := 0.02                 # Anteil des Unterschieds zu goal(), der je Sekunde dazukommt oder abkühlt
const BEHIND_SHIELD := 0.07          # so viel Sonne kommt hinter dem Hitzeschild noch an
const BEHIND_TAIL := 0.25           # und so viel, wenn nur das Triebwerk davorsteht
const FULL_SHADE := 0.25            # bis zu diesem Winkel neben der Richtung zur Sonne liegt das ganze Schiff im Schatten
const NO_SHADE := 0.7               # ab hier gar nichts mehr
const SCORCH := 0.7                 # ab dieser Hitze verbrennen Spiegel, danach das Schiff
const LOSS_RATE := 0.08             # so viele Spiegel verbrennen je Sekunde, kurz bevor das Schiff verglüht
const AIM := 0.3                    # so genau muss die Nase zum Aussetzen in Flugrichtung zeigen
const HOLD := 1.5                   # und so viele Sekunden am Stück
const TURN_BACK := 2.0              # so viele Sekunden braucht man, um das Heck wieder zur Sonne zu drehen

var active := false                 # nur Teams mit einem Sonnenschwarm fliegen hierher
var whole := 1.0                    # Anteil der Spiegel an Bord, die noch heil sind
var clamps := false                 # Die Klammern sind offen: Sobald die Nase stimmt, gleitet die Ladung hinaus
var held := 0.0                     # so viele Sekunden stimmt sie schon
var _dt := 1.0 / 60.0               # Länge des laufenden Schritts, beim Vorspulen viele Sekunden


func begin(s, view) -> void:
	if view.camp.team.projects["swarm"].modules.is_empty():
		return
	active = true
	s.targets.append("sonne")


# --- Hitze --------------------------------------------------------------------------------

## So viel Sonne trifft das Schiff in dieser Lage: 1 = alles, sonst was Schild oder Heck noch durchlassen.
static func lit(s) -> float:
	return lit_at(s, s.ang)


static func lit_at(s, ang: float) -> float:
	var off := absf(angle_difference(ang, s.up_angle()))
	return lerpf(shade(s), 1.0, smoothstep(FULL_SHADE, NO_SHADE, off))


static func shade(s) -> float:
	return BEHIND_SHIELD if s.has_shield() else BEHIND_TAIL


## Auf diese Hitze läuft es in diesem Abstand hinaus, wenn man lange genug wartet.
static func goal(dist: float, sun: float) -> float:
	return sun * DEADLY * DEADLY / (dist * dist)


## So nah darf man kommen, bis auch der Schatten nicht mehr reicht.
static func nearest(s) -> float:
	return DEADLY * sqrt(shade(s) / SCORCH)


## Ab hier wird es in voller Sonne irgendwann zu heiß für die Spiegel. Weiter draußen ist die Lage egal.
static func hot_zone() -> float:
	return DEADLY / sqrt(SCORCH)


## Sekunden, bis volle Sonne ein Schiff mit dieser Hitze auf limit bringt. INF = nie.
static func seconds(dist: float, heat: float, limit := SCORCH) -> float:
	var end := goal(dist, 1.0)
	if heat >= limit:
		return 0.0
	return log((end - heat) / (end - limit)) / PACE if end > limit else INF


func near(s) -> bool:
	return active and s.body == SONNE and not s.grounded


## Läuft in jedem Schritt vor warmth() und merkt sich nur dessen Länge.
func push(_s, dt: float) -> Vector2:
	_dt = dt
	return Vector2.ZERO


## Das Schiff kühlt sonst schneller aus. Hier gilt PACE, und die Rechnung stimmt auch für die langen Schritte beim Vorspulen.
func warmth(s) -> float:
	if not near(s):
		return 0.0
	var before: float = s.heat * exp(s.HEAT_COOL * _dt)
	var after := lerpf(goal(s.radius(), lit(s)), before, exp(-PACE * _dt))
	return (after - s.heat) / _dt


## In voller Sonne nur, wo sie harmlos ist: Ein einziger Schritt beim Vorspulen dauert hier länger, als das Schiff es aushielte.
func may_skip(s) -> bool:
	if clamps:
		return false
	if not near(s) or s.radius() >= hot_zone():
		return true
	var ang: float = s.ang
	match s.sas:
		1: ang = atan2(s.vy, s.vx)
		2: ang = atan2(-s.vy, -s.vx)
		3: ang = s.up_angle()
	return goal(s.radius(), lit_at(s, ang)) < SCORCH


func check(s, dt: float) -> void:
	if not near(s):
		clamps = false
		return
	if s.heat >= SCORCH:
		s.stop_skip()
		if has_mirrors(s):
			_scorch(s, dt)
	if clamps:
		_let_go(s, dt)


## Ein Teil der Spiegel verbrennt. Ist keiner mehr heil, ist die Gruppe verloren.
func _scorch(s, dt: float) -> void:
	whole = maxf(0.0, whole - LOSS_RATE * clampf((s.heat - SCORCH) / (1.0 - SCORCH), 0.1, 1.0) * dt)
	if whole <= 0.0:
		s.flags["swarm_burned"] = cargo(s)
		s.remove_payload("modul")
		clamps = false
		s.events.append("swarm_burned")


## Das Modul für den Schwarm an Bord, "" wenn keines da ist.
static func cargo(s) -> String:
	var uid: String = s.find_payload("modul")
	return uid if uid != "" and Parts.part(uid).get("place", "") == "s" else ""


## Hat das Schiff eine Gruppe Spiegel geladen?
static func has_mirrors(s) -> bool:
	return cargo(s) != "" and Parts.part(cargo(s)).get("module", "") == Swarm.MIRROR


# --- Aussetzen ----------------------------------------------------------------------------------

## Leerer Text heißt: Hier lässt sich die Ladung aussetzen.
func release_problem(s) -> String:
	if not near(s) or cargo(s) == "":
		return "Kein Modul für den Sonnenschwarm an Bord"
	if s.radius() > Swarm.RELEASE_FAR:
		return "Noch zu weit weg: Aussetzen geht ab %d km" % int((Swarm.RELEASE_FAR - Bodies.radius(SONNE)) / 1000.0)
	var o: Array = s.orbit()
	if o[2] >= 1.0:
		return "Zu schnell: Auf dieser Bahn flöge das Modul davon"
	return "Zu tief: Auf dieser Bahn stürzt das Modul in die Sonne" if o[1] <= 0.0 else ""


## Öffnet oder schließt die Klammern. Leerer Text heißt: hat geklappt.
func toggle(s) -> String:
	var problem := release_problem(s)
	if clamps or problem == "":
		clamps = not clamps
		held = 0.0
		s.stop_skip()
		return ""
	return problem


## Zeigt die Nase genau genug in Flugrichtung, und ist das Triebwerk aus?
static func aimed(s) -> bool:
	return s.thrust_now <= 0.0 and absf(angle_difference(s.ang, atan2(s.vy, s.vx))) < AIM


## Stimmt die Lage HOLD Sekunden lang, ist die Ladung draußen. Wer wackelt, fängt von vorn an.
func _let_go(s, dt: float) -> void:
	if release_problem(s) != "":
		clamps = false
		return
	held = held + dt if aimed(s) else 0.0
	if held < HOLD:
		return
	s.flags["swarm_out"] = cargo(s)
	s.flags["swarm_dist"] = s.radius()
	s.flags["swarm_whole"] = whole if has_mirrors(s) else 1.0
	s.remove_payload("modul")
	clamps = false
	s.events.append("swarm_out")


# --- Ansagen ----------------------------------------------------------------------------------

## Wie lange man sich jetzt noch wegdrehen kann, ohne dass Spiegel verbrennen, die Zeit zum Zurückdrehen schon abgezogen.
func spare(s) -> float:
	return maxf(0.0, seconds(s.radius(), s.heat) - TURN_BACK)


## Dasselbe am tiefsten Punkt der Bahn, wenn man bis dahin im Schatten bleibt.
func spare_at(s, dist: float) -> float:
	return maxf(0.0, seconds(dist, goal(dist, shade(s))) - TURN_BACK)


func marks(s) -> Array:
	if not near(s) or s.radius() <= hot_zone() or s.vertical_speed() > 0.0 and s.orbit()[2] >= 1.0:
		return []
	var o: Array = s.orbit()
	var low: float = o[1] + Bodies.radius(SONNE)
	if low >= hot_zone() or o[2] < 0.001 or o[2] >= 1.0:
		return []
	# Winkel vor dem tiefsten Punkt, in dem die Bahn die heiße Zone erreicht
	var before := acos(clampf((low * (1.0 + o[2]) / hot_zone() - 1.0) / o[2], -1.0, 1.0))
	var turn := signf(s.x * s.vy - s.y * s.vx)
	return [["Heiße Zone", s.t + s._time_to(_low_angle(s) - turn * before)]]


## Richtung des tiefsten Punkts der Bahn, von der Sonne aus.
static func _low_angle(s) -> float:
	var h: float = s.x * s.vy - s.y * s.vx
	var mu := Bodies.mu(SONNE)
	return atan2(-s.vx * h / mu - s.y / s.radius(), s.vy * h / mu - s.x / s.radius())


func plan(s) -> Array:
	if not near(s) or s.nav_burn:
		return []
	if s.radius() < hot_zone():
		return _plan_hot(s)
	var o: Array = s.orbit()
	var low: float = o[1] + Bodies.radius(SONNE)
	if low >= hot_zone() or s.vertical_speed() > 0.0 and s.target != "sonne":
		return []
	if o[1] <= 0.0:
		return ["Ihr stürzt in die Sonne", "In Flugrichtung beschleunigen, je früher, desto billiger.", true]
	if low < nearest(s):
		return ["Zu nah: Selbst im Schatten zu heiß", "Tiefster Punkt mindestens %d km. In Flugrichtung beschleunigen." % ceili((nearest(s) - Bodies.radius(SONNE)) / 1000.0), true]
	var time := spare_at(s, low)
	return ["Zur Sonne, tiefster Punkt %d km" % int(o[1] / 1000.0), "Dort im Schatten %d %% Hitze. " % roundi(goal(low, shade(s)) * 100.0) + ("Höchstens %d s wegdrehen." % int(time) if time < 300.0 else "Wegdrehen geht lange."), false]


func _plan_hot(s) -> Array:
	var turned := lit(s) > 0.5
	if s.radius() < nearest(s):      # Heck zur Sonne allein hilft hier nicht mehr
		return ["Zu nah: Selbst im Schatten zu heiß", "Heck zur Sonne und Schub: hinauf auf %d km." % ceili((nearest(s) - Bodies.radius(SONNE)) / 1000.0), true]
	if s.heat >= SCORCH:
		return ["ZU HEISS: Heck zur Sonne", "Lage Senkrecht. " + ("Die Spiegel verbrennen." if has_mirrors(s) and whole > 0.0 else "Sonst verglüht das Schiff."), true]
	var time := spare(s)
	if turned:
		return ["Zurück in den Schatten" if time < 1.0 else "Noch %s in der Sonne" % _span(time), "Lage Senkrecht dreht das Heck zur Sonne.", time < 4.0]
	if time < 1.0:
		return ["Im Schatten abkühlen", "Haltet das Heck zur Sonne, bis die Hitze sinkt.", false]
	return ["Im Schatten eures Hitzeschilds" if s.has_shield() else "Im Schatten des Triebwerks", "Bis zu %s könnt ihr euch wegdrehen, etwa für einen Schub." % _span(time), false]


static func _span(secs: float) -> String:
	return "%d s" % int(secs) if secs < 100.0 else "%d min" % int(minf(secs, 5940.0) / 60.0)


# --- Danach ------------------------------------------------------------------------------------

func loss(s) -> Array:
	return ["An der Sonne verglüht", "nur im Schatten des eigenen Hecks bleibt es kühl", ""] if near(s) and s.burned else []


## Verbrannte Spiegel zählen als verlorenes Modul, das bucht player_view.gd wie bei jedem anderen.
func result(s, view) -> Array:
	var project: Swarm = view.camp.team.projects["swarm"]
	if not s.flags.has("swarm_out"):
		return []
	var m: Dictionary = project.find(s.flags["swarm_out"])
	var km := int((s.flags["swarm_dist"] - Bodies.radius(SONNE)) / 1000.0)
	return [[m.get("name", "Modul"), "%d km über der Sonne, %d %% heil" % [km, roundi(m["whole"] * 100.0)] if m.has("whole") else "%d km über der Sonne" % km]]
