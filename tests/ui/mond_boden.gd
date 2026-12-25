extends "res://tests/ui/helfer.gd"
## Gelände der Mondbasis: Der gezeichnete Boden ist an allen drei Orten der, auf dem das Schiff steht. Bilder in 2000 m, 200 m und gelandet.
## lauf: takt bild
const Base = preload("res://scripts/projects/moonbase.gd")
const Ship = preload("res://scripts/ship.gd")
const MOND := 1

func test() -> void:
	Parts.moon = true
	for site in Base.SITE_KEYS: await look(site)
	Parts.moon = false

func ships() -> Array: return [main.views[0].ship, main.views[1].ship]
func scene(p: int): return main.views[p].flight.scenes[1]

## Eine Runde, in der die Station fertig und alles erforscht ist. Die Besprechung fragt als Nächstes nach dem Mond.
func ready_for_moon() -> void:
	fresh(); var c = main.camp; c.decide()
	for id in ["s_space", "s_orbit", "s_station", "s_flyby", "s_probe", "moon"]: c.find(id)["done"] = 1
	for r in Parts.RESEARCH: if r["id"] != "schub": c.team.levels[r["id"]] = maxi(1, c.team.levels.get(r["id"], 0))
	c.team.levels["computer"] = 3; c.team.levels["rampe"] = 3; c.team.levels["fracht"] = 1; c.team.money = 20000
	c.team.station.finished = [["forschung", 1]]; c.week = 4; c.time = 21.0; c._next_stage()

## Schiff an diese Stelle über dem Mond: d Meter rechts vom Landeplatz, high Meter über dem Boden.
func put(s, d: float, high: float, down := 0.0, side := 0.0) -> void:
	var site: String = s.site; var a: float = Base.SITES[site]["angle"] - d / Base.MOON; var r: float = Base.MOON + Base.height(site, d) + high
	while s.segs.size() > 1 and not s.bottom()["legs"]: s.segs.pop_back()
	s.body = MOND; s.grounded = false; s.ignited = true; s.max_alt = 1.2e6; s.x = cos(a) * r; s.y = sin(a) * r; s.ang = a; s.om = 0.0; s.throttle = 0.0; s.segs[-1]["fuel"] = s.segs[-1]["fuel_max"]
	s.vx = sin(a) * side - cos(a) * down; s.vy = -cos(a) * side - sin(a) * down; s.predict()

const LANDER := ["sonde", "beine", "tank_m", "luna"]
const CREWED := ["kapsel", "schirm", "hitzeschild", "trenner", "beine", "tank_m", "tank_m", "luna"]

func start(a: Array, b: Array) -> Array:
	main.camp.used = [0, 0] as Array[int]
	for p in 2: main.views[p].prog.stack = [a, b][p].duplicate(); main.views[p].messages.list.clear(); main.views[p].launch()
	await frames(3); return ships()

## Farbe des Bildes an einer Stelle der Hälfte p.
func pixel(img: Image, p: int, at: Vector2) -> Color:
	var q: Vector2 = root.get_final_transform() * main.views[p].flight.get_global_transform() * at
	return img.get_pixelv(Vector2i(q.round()).clamp(Vector2i.ZERO, img.get_size() - Vector2i.ONE))

## Bilder in 2000 m, 200 m und gelandet, das Gelände passt zu dem, was das Schiff berührt.
func look(site: String) -> void:
	ready_for_moon(); var c = main.camp; c.decide("industrie", site); await begin(); var b = c.team.base
	b.find("l0")["state"] = "gebaut"; c.team.items.erase("l0")
	var spots: Dictionary = {"suedpol": [["solar", 3, 3], ["solar", 3, 2], ["mine", 4, 4], ["raffinerie", 2, 4], ["wohnen", 2, 3]], "ebene": [["solar", 3, 2], ["mine", 2, 3], ["werk", 1, 3], ["wohnen", 2, 2], ["mine", 0, 3]], "hoehle": [["mine", 2, 4], ["atelier", 1, 4], ["wohnen", 2, 3], ["mine", 4, 4], ["solar", 5, 4]]}
	for l in spots[site]: check(b.add(l[0], Vector2i(l[1], l[2])) != "", "%s passt nicht: %s, %s" % [l, site, b.place_problem("", Vector2i(l[1], l[2]))])
	for m in b.modules: m["state"] = "gebaut"
	var s := await start(LANDER, CREWED)
	put(s[0], -700.0, 2000.0, 40.0, 30.0); put(s[1], 12.0, 200.0, 10.0, -1.0); await frames(40); await shot("l_%s_1_anflug" % site)
	var rows: Array = scene(0).rows(s[0]); check(rows.size() >= 2 and rows[0][1].contains("rechts"), "Instrumente: %s" % [rows])
	# Beide stehen: der eine in der Mitte, der andere am Rand des Geländes, wo es nicht eben ist
	var off: float = {"suedpol": 90.0, "ebene": 70.0, "hoehle": -20.0}[site]
	put(s[0], 0.0, 0.5, 0.5); put(s[1], off, 0.5, 0.5); s[1].ang += s[1].ground_slope(); await frames(90)
	check(s[0].grounded and s[0].outcome == "" and absf(s[0].clearance()) < 0.05, "%s: steht nicht am Platz: %s" % [site, s[0].outcome]); check(s[1].outcome == "" or site == "suedpol", "%s: steht nicht am Hang: %s" % [site, s[1].outcome])
	await shot("l_%s_2_gelandet" % site); await RenderingServer.frame_post_draw; var img := root.get_texture().get_image()
	# Unter dem Schiff beginnt der Boden genau am Fuß, daneben dort, wo height() ihn hat
	for p in 2:
		var f = main.views[p].flight; var here: float = s[p].site_gap()
		var cam := [s[p].x + cos(s[p].ang) * Parts.total_height(s[p].segs) * 0.5, s[p].y + sin(s[p].ang) * Parts.total_height(s[p].segs) * 0.5, cos(s[p].up_angle()), sin(s[p].up_angle()), f.cam_scale, Vector2(f.size.x * 0.5, f.cam_y)]
		check(scene(p)._spot(cam, here, Base.height(site, here)).distance_to(scene(p).at(cam, s[p].x, s[p].y)) < 1.0, "%s: Fuß und Boden liegen auseinander" % site)
		for x in [-9.0, -5.0, 5.0, 9.0]:
			var d: float = here + x; var hit: Vector2 = scene(p)._spot(cam, d, Base.height(site, d))
			if hit.x < 8.0 or hit.x > f.size.x - 8.0 or hit.y < 330.0 or hit.y > 560.0 or absf(Base.slope(site, d)) > 0.6 or absf(absf(d) - Base.CLOSE) < 1.5 or absf(absf(d) - 22.0) < 1.5: continue
			var under := pixel(img, p, hit + Vector2(0, 9)); var over := pixel(img, p, hit - Vector2(0, 9))
			check(under.get_luminance() > over.get_luminance() + 0.03, "%s, d %.0f: kein Rand zwischen Boden und Himmel (%.2f, %.2f)" % [site, d, under.get_luminance(), over.get_luminance()])
	for p in 2: main.views[p].ship.outcome = "abort"; main.views[p].finish_flight()
	await frames(5)
