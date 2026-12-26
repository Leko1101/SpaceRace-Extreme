extends "res://tests/ui/helfer.gd"
## Ein erfundenes Ziel, das um den Mond kreist: Es steht am richtigen Ort auf der Karte von der Erde aus, auf der Karte am Mond und
## in der Nahansicht, dort mit Pfeil, Abstand und Tastenhilfe zum Docken. Ziele an der Erde zeigen sich am Mond weiterhin nicht.
## lauf: takt bild
const Challenges = preload("res://scripts/challenges/index.gd")
const Scene = preload("res://scripts/scenes/scene.gd")
const Ship = preload("res://scripts/ship.gd")
const Style = preload("res://scripts/style.gd")
const ERDE := Ship.ERDE
const MOND := Ship.MOND
const ROCKET := ["kapsel", "tank_m", "tank_m", "luna"]

class Mondziel extends "res://scripts/challenges/challenge.gd":
	const READY := true
	const GOALS := {"mondziel": {"name": "Mondziel", "r": 60000.0, "start": 0.7, "around": MOND}}

	func begin(s, _view) -> void:
		s.targets.append("mondziel")

## Schreibt mit, welche Ziele die Nahansicht wohin zeichnet.
class Zeuge extends Scene:
	var seen := {}

	func draw_target(target: String, pos: Vector2, _k: float) -> bool:
		seen[target] = pos
		return false

var eyes: Array = []

func test() -> void:
	Challenges.scripts["mondziel"] = Mondziel; Challenges.with_goals(Ship.TARGETS)
	fresh(); await begin()
	main.camp.team.levels["computer"] = 3
	for v in main.views:
		v.prog.stack = ROCKET.duplicate(); v.launch()
		var z := Zeuge.new(); z.flight = v.flight; v.flight.scenes.append(z); eyes.append(z)
	await frames(5)
	await map_from_earth(); await map_at_moon(); await close_view()
	for v in main.views: v.ship.target = "mond"; v.ship.targets.erase("mondziel")
	Challenges.scripts.erase("mondziel"); Ship.TARGETS.erase("mondziel")

func put(s, body: int, x: float, y: float, vx: float, vy: float) -> void:
	s.body = body; s.x = x; s.y = y; s.vx = vx; s.vy = vy; s.ang = atan2(vy, vx); s.om = 0.0; s.throttle = 0.0
	s.grounded = false; s.ignited = true; s.heat_proof = true; s.max_alt = 90000.0; s.predict()

func maps(on: bool) -> void:
	for v in main.views: v.flight.show_map = on; v.flight.map_zoom = 1.0; v.flight.map_pan = Vector2.ZERO; v.messages.list.clear()

## Das nächste fertige Bild. Schiffe, Kamera und Karte stehen danach genau so, wie es sie zeigt.
func picture(name: String) -> Image:
	for z in eyes: z.seen.clear()
	await process_frame; await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if OS.has_environment("SHOTS"): img.save_png(OS.get_environment("SHOTS").path_join(name + ".png"))
	return img

func pixel(img: Image, p: int, at: Vector2) -> Color:
	var q: Vector2 = root.get_final_transform() * main.views[p].flight.get_global_transform() * at
	return img.get_pixelv(Vector2i(q.round()).clamp(Vector2i.ZERO, img.get_size() - Vector2i.ONE))

func like(a: Color, b: Color, gap := 0.1) -> bool:
	return absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) < gap

## Ort auf der Karte ohne eigenen Zoom, x und y vom Körper in ihrer Mitte aus.
func on_map(p: int, x: float, y: float) -> Vector2:
	var f = main.views[p].flight
	return Vector2(f.size.x * 0.5, (f.map_top + f.map_low) * 0.5) + Vector2(x, -y) * f.map_scale

## Spieler 1 fliegt zum Mond und hat das Mondziel gewählt, Spieler 2 kreist um die Erde und zielt auf die Station.
func map_from_earth() -> void:
	var s = main.views[0].ship; var m: Array = Ship.moon_state(s.now()); var a := atan2(m[1], m[0]) + PI
	put(s, ERDE, m[0] + cos(a) * 200000.0, m[1] + sin(a) * 200000.0, m[2] - cos(a) * 150.0 - sin(a) * 60.0, m[3] - sin(a) * 150.0 + cos(a) * 60.0)
	put(main.views[1].ship, ERDE, 0.0, 127000.0, 878.9, 0.0)
	s.target = "mondziel"; main.views[1].ship.target = "station"
	maps(true); await frames(60); var img := await picture("ziele_mond_1_karte_erde")
	m = Ship.moon_state(s.now()); var st: Array = Ship.target_state("mondziel", s.now())
	check(s.body == ERDE and like(pixel(img, 0, on_map(0, m[0] + st[0], m[1] + st[1])), Style.TARGET), "Karte von der Erde: Das Ziel steht nicht am Mond")
	var other = main.views[1].ship; st = Ship.target_state("station", other.now())
	check(like(pixel(img, 1, on_map(1, st[0], st[1])), Style.TARGET), "Karte von der Erde: Die Station fehlt")
	st = Ship.target_state("mondziel", other.now()); var near := on_map(1, 0.0, 0.0).distance_to(on_map(1, st[0], st[1]))
	check(near > 20.0 and not like(pixel(img, 1, on_map(1, st[0], st[1])), Style.SPACE.lerp(Style.TARGET, 0.5), 0.25), "Das Mondziel kreist noch um die Erde")

## Beide kreisen um den Mond. Spieler 1 zielt auf das Mondziel, Spieler 2 auf die Station, die weit weg an der Erde ist.
func map_at_moon() -> void:
	for p in 2: put(main.views[p].ship, MOND, 0.0, 37000.0, sqrt(Ship.MU[MOND] / 37000.0), 0.0)
	main.views[0].ship.target = "mondziel"; main.views[1].ship.target = "station"
	maps(true); await frames(60); var img := await picture("ziele_mond_2_karte_mond")
	var s = main.views[0].ship; var st: Array = Ship.target_state("mondziel", s.now()); var at := on_map(0, st[0], st[1])
	check(like(pixel(img, 0, at), Style.TARGET), "Karte am Mond: Das Ziel fehlt oder steht falsch")
	check(at.x > 0.0 and at.x < main.views[0].flight.size.x and 60000.0 * main.views[0].flight.map_scale < (main.views[0].flight.map_low - main.views[0].flight.map_top) * 0.5, "Karte am Mond: Die Bahn des Ziels passt nicht ins Bild")
	check(s.window_time() < INF, "Am Mond gibt es kein Startfenster zum Mondziel")

## Spieler 1 ist fast am Ziel, Spieler 2 noch 5 km weg. Danach wählt Spieler 2 die Station.
func close_view() -> void:
	for p in 2:
		var s = main.views[p].ship; var st: Array = Ship.target_state("mondziel", s.now()); s.target = "mondziel"
		put(s, MOND, st[0] + [30.0, 4000.0][p], st[1] + [10.0, 3000.0][p], st[2], st[3])
	maps(false); await frames(90); var img := await picture("ziele_mond_3_nah")
	for p in 2:
		var f = main.views[p].flight
		check(f.hud.docking(main.views[p].ship) and f.hud.phase == "docken", "Spieler %d: keine Hilfe zum Docken, sondern %s" % [p + 1, f.hud.phase])
	var f = main.views[0].flight; var s = main.views[0].ship; var rel: Array = s.target_relative("mondziel"); var up: float = s.up_angle()
	check(f.framed and eyes[0].seen.has("mondziel"), "Das Ziel ist nah, aber nicht im Bild")
	if eyes[0].seen.has("mondziel"):
		var half := Parts.total_height(s.segs) * 0.5; var dx: float = rel[0] - cos(s.ang) * half; var dy: float = rel[1] - sin(s.ang) * half
		var want: Vector2 = Vector2(f.size.x * 0.5, f.cam_y) + Vector2(dx * sin(up) - dy * cos(up), -(dx * cos(up) + dy * sin(up))) * f.cam_scale
		check(eyes[0].seen["mondziel"].distance_to(want) < 1.0, "Das Bild des Ziels steht bei %s statt %s" % [eyes[0].seen["mondziel"], want])
	check(not eyes[0].seen.has("station") and not eyes[0].seen.has("wrack"), "Am Mond ist ein Ziel der Erde zu sehen: %s" % [eyes[0].seen])
	check(like(pixel(img, 1, arrow(1)), Style.TARGET), "Der Pfeil zum Ziel fehlt")
	main.views[1].ship.target = "station"; await frames(3); img = await picture("ziele_mond_4_station")
	check(not like(pixel(img, 1, arrow(1)), Style.TARGET) and main.views[1].flight.hud.phase == "mond", "Am Mond zeigt sich die Station")

## Spitze des Pfeils zum Mondziel in der Hälfte p.
func arrow(p: int) -> Vector2:
	var s = main.views[p].ship; var rel: Array = s.target_relative("mondziel"); var f = main.views[p].flight
	return Vector2(f.size.x * 0.5, f.cam_y) + Vector2.from_angle(-angle_difference(s.up_angle(), atan2(rel[1], rel[0])) - PI / 2.0) * 187.0
