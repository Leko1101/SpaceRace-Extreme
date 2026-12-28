extends RefCounted
## Bahnen ohne Schub, exakt gerechnet: wo ein Schiff später ist und wie schnell es sein muss, um zur rechten Zeit an einem Ort zu sein.
## Reine Rechnung für den Bordcomputer (pilot.gd). Ein Zustand ist immer [x, y, vx, vy] von der Mitte des Himmelskörpers aus.


## Hilfsfunktionen der universellen Bahngleichung: [C(z), S(z)]
static func _stumpff(z: float) -> Array:
	if z > 0.000001:
		var q := sqrt(z)
		return [(1.0 - cos(q)) / z, (q - sin(q)) / (q * z)]
	if z < -0.000001:
		var q := sqrt(-z)
		return [(cosh(q) - 1.0) / -z, (sinh(q) - q) / (q * -z)]
	return [0.5 - z / 24.0, 1.0 / 6.0 - z / 120.0]


## Der Zustand nach dt Sekunden ohne Schub.
static func coast(mu: float, s: Array, dt: float) -> Array:
	if dt == 0.0:
		return s.duplicate()
	var r := sqrt(s[0] * s[0] + s[1] * s[1])
	var v2: float = s[2] * s[2] + s[3] * s[3]
	var q := sqrt(mu)
	var climb: float = (s[0] * s[2] + s[1] * s[3]) / q
	var alpha := 2.0 / r - v2 / mu
	if alpha > 0.0:                     # ganze Runden ändern nichts
		dt = fmod(dt, TAU / (q * alpha * sqrt(alpha)))
	# Verfahren von Laguerre und Conway: findet auch auf offenen und sehr schiefen Bahnen sicher hin
	var chi := q * dt * alpha if alpha > 0.0 else q * dt / r
	if alpha <= 0.0:
		chi = minf(absf(chi), 3.0 * pow(q * absf(dt), 1.0 / 3.0) + sqrt(r)) * signf(dt)
	var c := 0.0
	var k := 0.0
	var z := 0.0
	for i in 40:
		z = alpha * chi * chi
		var cs := _stumpff(z)
		c = cs[0]
		k = cs[1]
		var f := climb * chi * chi * c + (1.0 - alpha * r) * chi * chi * chi * k + r * chi - q * dt
		var d := climb * chi * (1.0 - z * k) + (1.0 - alpha * r) * chi * chi * c + r
		var dd := climb * (1.0 - z * c) + (1.0 - alpha * r) * chi * (1.0 - z * k)
		var root := sqrt(absf(16.0 * d * d - 20.0 * f * dd))
		var by := 5.0 * f / (d + signf(d) * root)
		chi -= by
		if absf(by) < 0.0000001 * maxf(absf(chi), 1.0):
			break
	z = alpha * chi * chi
	var last := _stumpff(z)
	c = last[0]
	k = last[1]
	var a := 1.0 - chi * chi / r * c
	var b := dt - chi * chi * chi / q * k
	var x: float = a * s[0] + b * s[2]
	var y: float = a * s[1] + b * s[3]
	var far := sqrt(x * x + y * y)
	var da := q / (far * r) * chi * (z * k - 1.0)
	var db := 1.0 - chi * chi / far * c
	return [x, y, da * s[0] + db * s[2], da * s[1] + db * s[3]]


## Mit welchem Tempo kommt man in dt Sekunden von from nach to? Zurück kommen beide Geschwindigkeiten [vx, vy, wx, wy], [] wenn es
## nicht geht. way: -1 im Uhrzeigersinn um den Himmelskörper, 1 dagegen. Weniger als eine Runde.
static func reach(mu: float, from: Array, to: Array, dt: float, way := -1.0) -> Array:
	if dt <= 0.0:
		return []
	var r1 := sqrt(from[0] * from[0] + from[1] * from[1])
	var r2 := sqrt(to[0] * to[0] + to[1] * to[1])
	var turn := fposmod(way * (atan2(to[1], to[0]) - atan2(from[1], from[0])), TAU)
	if absf(turn - PI) < 0.0001:        # genau gegenüber ist die Rechnung unbestimmt
		turn = PI - 0.0001
	var a := sin(turn) * sqrt(r1 * r2 / maxf(1.0 - cos(turn), 0.0000000001))
	if absf(a) < 0.000001:
		return []
	var q := sqrt(mu)
	var low := -100.0
	var high := 4.0 * PI * PI - 0.0001
	var y := 0.0
	var z := 0.0
	# Die Flugzeit wächst mit z: einschließen und schneiden, mit Abkürzung über die Gerade (Illinois-Verfahren)
	var f_low := NAN
	var f_high := NAN
	var side := 0
	for i in 60:
		if is_nan(f_low) or is_nan(f_high) or not is_finite(f_high) or i % 4 == 3:
			z = (low + high) * 0.5
		else:
			z = (low * f_high - high * f_low) / (f_high - f_low)
			if z <= low or z >= high:
				z = (low + high) * 0.5
		var cs := _stumpff(z)
		y = r1 + r2 + a * (z * cs[1] - 1.0) / sqrt(cs[0])
		var f := -INF
		if y > 0.0:
			var chi := sqrt(y / cs[0])
			f = (chi * chi * chi * cs[1] + a * sqrt(y)) / q - dt
		if absf(f) < 0.0001 or high - low < 0.0000000001:
			break
		if f < 0.0:
			low = z
			f_low = f if is_finite(f) else NAN
			if side == -1 and not is_nan(f_high):
				f_high *= 0.5
			side = -1
		else:
			high = z
			f_high = f
			if side == 1 and not is_nan(f_low):
				f_low *= 0.5
			side = 1
	if y <= 0.0:
		return []
	var g := a * sqrt(y / mu)
	if absf(g) < 0.000001:
		return []
	var p := 1.0 - y / r1
	var e := 1.0 - y / r2
	return [(to[0] - p * from[0]) / g, (to[1] - p * from[1]) / g, (e * to[0] - from[0]) / g, (e * to[1] - from[1]) / g]


## Kennwerte: {"a": große Halbachse, "e", "low", "high": tiefster und höchster Abstand von der Mitte (INF auf offener Bahn), "way", "n"}
static func shape(mu: float, s: Array) -> Dictionary:
	var r := sqrt(s[0] * s[0] + s[1] * s[1])
	var energy: float = 0.5 * (s[2] * s[2] + s[3] * s[3]) - mu / r
	var h: float = s[0] * s[3] - s[1] * s[2]
	var e := sqrt(maxf(0.0, 1.0 + 2.0 * energy * h * h / (mu * mu)))
	var a := -mu / (2.0 * energy) if absf(energy) > 0.000001 else INF
	return {"a": a, "e": e, "low": h * h / mu / (1.0 + e), "high": a * (1.0 + e) if energy < 0.0 else INF, "way": signf(h), "n": sqrt(mu / absf(a * a * a))}


## Sekunden vom tiefsten Punkt bis zum Abstand r auf dem Weg nach oben, INF wenn die Bahn nie dorthin führt.
static func climb_time(o: Dictionary, r: float) -> float:
	if r < o["low"] - 0.001 or r > o["high"]:
		return INF
	if o["e"] < 0.0000001:
		return 0.0
	if o["a"] > 0.0:
		var c := acos(clampf((1.0 - r / o["a"]) / o["e"], -1.0, 1.0))
		return (c - o["e"] * sin(c)) / o["n"]
	var f := acosh(maxf((1.0 - r / o["a"]) / o["e"], 1.0))
	return (o["e"] * sinh(f) - f) / o["n"]


## Sekunden bis zum nächsten tiefsten (low) oder höchsten Punkt, INF wenn keiner mehr kommt.
static func time_to(mu: float, s: Array, low: bool) -> float:
	var o := shape(mu, s)
	var since := climb_time(o, clampf(sqrt(s[0] * s[0] + s[1] * s[1]), o["low"], o["high"]))
	if s[0] * s[2] + s[1] * s[3] < 0.0:
		since = -since
	if o["a"] < 0.0:
		return -since if low and since <= 0.0 else INF
	var round_time: float = TAU / o["n"]
	return fposmod((0.0 if low else round_time * 0.5) - since, round_time)


## Sekunden, bis das Schiff zum ersten Mal den Abstand r erreicht, INF wenn nie.
static func time_at(mu: float, s: Array, r: float) -> float:
	var o := shape(mu, s)
	var there := climb_time(o, r)
	if there == INF:
		return INF
	var since := climb_time(o, clampf(sqrt(s[0] * s[0] + s[1] * s[1]), o["low"], o["high"]))
	if s[0] * s[2] + s[1] * s[3] < 0.0:
		since = -since
	var best := INF
	for k in [there - since, -there - since]:
		if o["a"] > 0.0:
			k = fposmod(k, TAU / o["n"])
		if k > 0.0:
			best = minf(best, k)
	return best
