extends RefCounted
## Die letzten Meter zur Station, von Hand geflogen: ein Modul sitzt auf der Nase und muss an einen bestimmten Platz.
##
## Gerechnet wird um den Kern der Station, x nach rechts, y nach oben, Meter und Sekunden. Die Bahn um die Erde spürt man
## auf diese Entfernung nicht. Die Station dreht sich mit ihrem eigenen Tempo, wenn ihr Schwerpunkt nicht im Kern liegt.

const Station = preload("res://scripts/projects/station.gd")

const BEGIN := 90.0                 # hier beginnt der Anflug
const LOST := 220.0                 # weiter weg fängt der Anflug neu an
const REACH := 1.2                  # so nah muss die Modulkante dem Andockplatz kommen, in Metern
const SPEED := 1.0                  # höchstens so schnell, in m/s
const ANGLE := 10.0                 # höchstens so schief, in Grad
const CRASH := 4.0                  # härter hält es niemand aus
const PUSH := 0.45                  # Beschleunigung längs in m/s²
const SIDE := 0.25                  # und quer
const TURN := 0.9                   # Drehbeschleunigung in rad/s²
const TURN_MAX := 0.7
const GAS := 45.0                   # reicht für so viele m/s, danach drücken die Düsen nur noch schwach
const HALF_BOX := Station.CELL * 0.5

var x := 0.0                        # Mitte des Schiffs
var y := 0.0
var vx := 0.0
var vy := 0.0
var ang := 0.0                      # Richtung der Nase
var om := 0.0
var turn := 0.0                     # Lage der Station
var spin := 0.0                     # rad/s
var uid := ""
var port := Vector2.ZERO            # Andockplatz und Richtung nach außen, im Raster der Station
var normal := Vector2.RIGHT
var boxes: Array = []
var length := 8.0                   # Schiff samt Modul auf der Nase
var gas := GAS
var follow := false                 # Lagehilfe: dreht mit der Station mit
var docked := false
var crashed := false
var hit := 0.0                      # Tempo des letzten Stoßes, für Grafik und Ton
var events: Array = []              # "bump", "again"


## from ist die Richtung, aus der das Schiff kommt, speed sein Tempo zur Station.
func _init(berth: Dictionary, ship_length: float, from: float, speed: float, station_angle: float) -> void:
	uid = berth["uid"]
	port = berth["port"]
	normal = berth["normal"]
	boxes = berth["boxes"]
	spin = deg_to_rad(berth["spin"])
	turn = station_angle
	length = ship_length + Station.CELL
	_begin(from, clampf(speed * 0.2, 0.8, 2.5))


## Der andere hat inzwischen angedockt oder umgebaut: neue Wände, neues Tempo, vielleicht eine neue Richtung.
func refresh(berth: Dictionary) -> void:
	port = berth["port"]
	normal = berth["normal"]
	boxes = berth["boxes"]
	spin = deg_to_rad(berth["spin"])


func _begin(from: float, speed: float) -> void:
	x = cos(from) * BEGIN
	y = sin(from) * BEGIN
	vx = -cos(from) * speed
	vy = -sin(from) * speed
	ang = from + PI
	om = 0.0


## Ort des Andockplatzes jetzt, von der Mitte der Station aus.
func port_now() -> Vector2:
	return port.rotated(turn)


func tip() -> Vector2:
	return Vector2(x, y) + Vector2.from_angle(ang) * length * 0.5


## Wie der Anflug steht: seitlicher Versatz, Abstand nach vorn, Tempo zum Platz (alles in m und m/s) und Schieflage in Grad.
func reading() -> Dictionary:
	var out := normal.rotated(turn)
	var gap := tip() - port_now()
	var move := _speed_at(tip())
	return {"off": gap.dot(out.orthogonal()), "gap": gap.dot(out), "far": gap.length(), "speed": move.length(), "closing": -move.dot(out), "slide": move.dot(out.orthogonal()), "tilt": rad_to_deg(angle_difference((-out).angle(), ang))}


## Tempo eines Punktes am Schiff gegenüber der Station an derselben Stelle.
func _speed_at(p: Vector2) -> Vector2:
	var arm := p - Vector2(x, y)
	return Vector2(vx - om * arm.y + spin * p.y, vy + om * arm.x - spin * p.x)


## forward, side und rot von -1 bis 1. side positiv heißt nach rechts, von der Nase aus gesehen.
func step(dt: float, forward: float, side: float, rot: float) -> void:
	if docked or crashed:
		return
	turn = wrapf(turn + spin * dt, -PI, PI)
	var weak := 1.0 if gas > 0.0 else 0.35
	var nose := Vector2.from_angle(ang)
	var push := (nose * forward * PUSH + nose.orthogonal() * side * SIDE) * weak
	gas = maxf(0.0, gas - push.length() * dt)
	vx += push.x * dt
	vy += push.y * dt
	x += vx * dt
	y += vy * dt
	# Ohne Eingabe bremst die Lageregelung die Drehung von selbst
	var hold := spin if follow else 0.0
	if absf(rot) > 0.05:
		om = clampf(om - rot * TURN * dt, -TURN_MAX, TURN_MAX)
	else:
		om = move_toward(om, hold, TURN * dt)
	ang = wrapf(ang + om * dt, -PI, PI)
	var r := reading()
	if r["far"] <= REACH and r["speed"] <= SPEED and r["closing"] > -0.05 and absf(r["tilt"]) <= ANGLE and r["gap"] > -REACH:
		docked = true
		return
	_collide()
	if Vector2(x, y).length() > LOST:
		_begin(atan2(y, x), 0.8)
		events.append("again")


## Stößt das Schiff an ein Modul, prallt es ab. Zu hart, und es ist hin.
func _collide() -> void:
	var nose := Vector2.from_angle(ang)
	var wide := nose.orthogonal()
	var c := Vector2(x, y)
	var half := length * 0.5
	var points := [c + nose * half, c + nose * half + wide * 1.8, c + nose * half - wide * 1.8, c + nose * (half - Station.CELL) + wide * 1.8, c + nose * (half - Station.CELL) - wide * 1.8, c, c - nose * half]
	for p in points:
		var local: Vector2 = p.rotated(-turn)
		for b in boxes:
			var d: Vector2 = local - b
			if absf(d.x) >= HALF_BOX or absf(d.y) >= HALF_BOX:
				continue
			var out := Vector2(signf(d.x), 0) if absf(d.x) > absf(d.y) else Vector2(0, signf(d.y))
			var depth := HALF_BOX - maxf(absf(d.x), absf(d.y))
			var n := out.rotated(turn)
			var move := _speed_at(p)
			var into := -move.dot(n)
			x += n.x * (depth + 0.02)
			y += n.y * (depth + 0.02)
			if into <= 0.0:
				return
			if into > CRASH:
				crashed = true
				hit = into
				return
			vx += n.x * into * 1.35
			vy += n.y * into * 1.35
			om *= 0.4
			if into > 0.25:
				hit = into
				events.append("bump")
			return
