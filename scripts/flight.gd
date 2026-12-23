extends Control
## Flugansicht: Nahansicht mit Zoom und bewegliche Karte. Die Instrumente zeichnet hud.gd.

const Parts = preload("res://scripts/parts.gd")
const Ship = preload("res://scripts/ship.gd")
const Campaign = preload("res://scripts/campaign.gd")
const Mission = preload("res://scripts/mission.gd")
const Controls = preload("res://scripts/controls.gd")
const Telemetry = preload("res://scripts/telemetry.gd")
const Art = preload("res://scripts/art.gd")
const Style = preload("res://scripts/style.gd")
const Widgets = preload("res://scripts/widgets.gd")
const Hud = preload("res://scripts/hud.gd")
const Messages = preload("res://scripts/messages.gd")

const TEXT := Style.TEXT
const GOOD := Style.GOOD
const BAD := Style.BAD
const GOLD := Style.GOLD
const TARGET := Style.TARGET

const SPACE_TYPES := ["space", "orbit", "sat", "net", "dock", "rescue", "salvage", "soi", "land"]

var view
var hud := Hud.new()
var show_map := false
var zoom := 1.0                     # Nahansicht, bleibt zwischen Flügen erhalten
var cam_scale := 0.0                # Pixel je Meter, folgt weich dem Ziel aus _aim(). 0 = sofort übernehmen
var cam_y := 0.0                    # Bildhöhe der Raketenmitte
var framed := false                 # Docken: Rakete und Ziel bleiben zusammen im Bild
var landing := false                # Landeanflug: Rakete und Boden bleiben zusammen im Bild
var landing_zoom := 1.0             # eigener Zoom während Landeanflug, Fallschirm und Docken
var map_zoom := 1.0
var map_pan := Vector2.ZERO         # in Metern
var map_scale := 0.001
var map_top := MAP_TOP              # Oberkante der Karte, weicht Meldungen aus
var map_low := 620.0                # bis hier darf die Karte reichen, darunter liegen Ansagen
var skips := 0
var end_timer := 0.0
var abort_hold := 0.0
var predict_timer := 0.0
var streak := 0.0
var forecast := 0.0
var particles: Array = []
var stars: Array = []


func _ready() -> void:
	hud.flight = self
	hud.view = view
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 160:
		stars.append([Vector2(rng.randf_range(-800, 800), rng.randf_range(-800, 800)), rng.randf_range(0.6, 1.7), rng.randf_range(0.3, 1.0)])


func begin() -> void:
	particles.clear()
	show_map = false
	map_zoom = 1.0
	map_pan = Vector2.ZERO
	skips = 0
	end_timer = 0.0
	abort_hold = 0.0
	predict_timer = 0.0
	cam_scale = 0.0
	landing = false
	landing_zoom = 1.0
	hud.begin()


func _process(delta: float) -> void:
	if not visible or view.ship == null:
		return
	if view.active:
		_fly(delta)
	if visible:
		_update_particles(delta)
		_move_camera(delta)
		hud.step(delta)
		queue_redraw()


func _fly(delta: float) -> void:
	var ship: Ship = view.ship
	if ship.outcome != "":
		end_timer += delta
		if end_timer > (2.5 if ship.outcome == "moon" else 1.6):
			view.finish_flight()
		return
	_camera_input(delta)
	ship.turn_input = Controls.steer(view.player)
	ship.throttle_input = Controls.axis(view.player, "thr_down", "thr_up")
	ship.hold_warp = view.held("hold")
	if view.pressed("ok"):
		ship.next_stage()
	if view.pressed("sas"):
		if ship.has_computer():
			ship.cycle_sas()
		else:
			view.toast("Lagehilfe: Flugcomputer im Labor freischalten", 5.0, Messages.ANTWORT)
	if view.pressed("target"):
		var ids: Array = ship.targets
		ship.target = ids[(ids.find(ship.target) + 1) % ids.size()]
		view.toast("Ziel: " + Ship.TARGETS[ship.target]["name"], 5.0, Messages.ANTWORT)
	if view.pressed("payload"):
		if view.simulation:
			view.toast("Im Simulator bleibt der Satellit an Bord", 5.0, Messages.ANTWORT)
		else:
			view.toast(view.mission.release_satellite(ship))
			view.used_items = view.used_items.filter(func(id: String) -> bool: return view.prog.items.has(id))
			view.sound("stage")
	if view.pressed("skip"):
		if ship.hands_off():
			ship.finish()
			skips += 1
		elif ship.skip_to_event():
			skips += 1
		elif ship.thrust_now > 0.0:
			view.toast("Zum Vorspulen erst den Schub auf 0 stellen", 5.0, Messages.ANTWORT)
		elif ship.in_atmosphere():
			view.toast("Vorspulen geht erst im Weltraum", 5.0, Messages.ANTWORT)
	if view.pressed("help"):
		hud.toggle_help()
	if view.pressed("map"):
		show_map = not show_map
		map_pan = Vector2.ZERO
	abort_hold = abort_hold + delta if view.held("abort") else 0.0
	if abort_hold > 1.0:
		ship.outcome = "abort"
		view.finish_flight()
		return

	if view.pressed("thr_up") and ship.throttle >= 0.99 and ship.fire_afterburner():
		view.toast("NACHBRENNER!", 2.0, Messages.ANTWORT)
		view.sound("boom")
		Controls.rumble(view.player, 0.8, 1.0, 0.5)
	ship.update(minf(delta, 0.05))
	streak = fmod(streak + ship.speed() * delta * 7.0, 100000.0)
	for e in ship.events:
		match e:
			"stage", "boosters": view.sound("stage")
			"sides":
				view.sound("stage")
				view.toast("Seitentanks leer und abgeworfen", 3.0)
			"stall":
				view.toast("Triebwerk zündet nicht! %s nochmal drücken" % view.labels()["ok"], 5.0, Messages.ANTWORT)
				view.sound("click")
			"chute": view.toast("Fallschirm bereit: öffnet unter %d m/s" % int(ship.segs[0]["chute_speed"]))
			"soi": view.toast("Im Einflussbereich: " + Ship.NAMES[ship.body])
			"dock_station":
				view.toast("Fracht übergeben!" if view.simulation else view.camp.deliver(view.player), 7.0)
				view.sound("buy")
			"refuel":
				view.toast("Tankdepot: vollgetankt, jetzt %d m/s Δv" % int(ship.delta_v()), 6.0)
				view.sound("buy")
			"pick_wrack":
				view.toast("Bergungsgut an Bord (0,6 t). Jetzt heil zur Erde!", 7.0)
				view.sound("buy")
			"pick_notruf":
				view.toast("Gestrandeter an Bord! Jetzt sicher zur Erde.", 7.0)
				view.sound("buy")
			"life":
				view.toast("ZWEITES LEBEN! Gerade noch mal gut gegangen.", 7.0)
				view.sound("boom")
				Controls.rumble(view.player, 0.6, 0.8, 0.4)
			"no_seat":
				view.toast("Kein freier Platz: dafür brauchst du die Große Kapsel", 7.0)
				view.sound("click")
			"dock_wrack":
				view.toast("Wrack erreicht und untersucht!")
				view.sound("buy")
	ship.events.clear()
	for s in view.mission.fresh:
		view.toast(s, 6.0)
		view.sound("buy")
	view.mission.fresh.clear()
	_emit_smoke(delta)
	predict_timer -= delta
	if predict_timer <= 0.0:
		predict_timer = 0.25
		ship.predict()
		if ship.body == 0 and ship.altitude() < 80000.0 and spot_targets().size() > 0:
			forecast = ship.landing_forecast()
			view.mission.landing = forecast
	if ship.outcome == "crash":
		_explode()
		view.sound("boom")
		Controls.rumble(view.player, 1.0, 1.0, 0.6)


## Bodenziele aus Aufträgen und Duell: [Position, Farbe]
func spot_targets() -> Array:
	var out: Array = []
	if view.simulation:
		return out
	for c in view.camp.open_contracts(view.player):
		if c["type"] == "spot":
			out.append([c["pos"], GOLD])
	if view.camp.duel["kind"] == "spot":
		out.append([view.camp.duel["pos"], Style.DUEL])
	return out


func _camera_input(delta: float) -> void:
	var z := Controls.axis(view.player, "zoom_out", "zoom_in")
	if show_map:
		map_zoom = clampf(map_zoom * exp(z * 1.8 * delta), 0.3, 400.0)
		var pan := Vector2(Controls.axis(view.player, "pan_left", "pan_right"), Controls.axis(view.player, "pan_down", "pan_up"))
		map_pan += pan * delta * 420.0 / map_scale
	else:
		z -= Controls.axis(view.player, "pan_up", "pan_down")
		_zoom_by(exp(z * 1.8 * delta))


## Eigener Zoom. Im Landeanflug, am Schirm und beim Docken verändert er nur diesen Abschnitt, danach gilt wieder der alte.
func _zoom_by(f: float) -> void:
	if landing or framed or view.ship.chute_open > 0.0:
		landing_zoom = clampf(landing_zoom * f, 0.1, 10.0)
	else:
		zoom = clampf(zoom * f, 0.02, 4.0)


## Maus für Spieler 1: Rad zoomt, Ziehen verschiebt die Karte.
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		var f := 1.0
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			f = 1.15
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			f = 1.0 / 1.15
		if show_map:
			map_zoom = clampf(map_zoom * f, 0.3, 400.0)
		else:
			_zoom_by(f)
	elif event is InputEventMouseMotion and event.button_mask & (MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_RIGHT) and show_map:
		map_pan += Vector2(-event.relative.x, event.relative.y) / map_scale


# --- Effekte -------------------------------------------------------------------

func _emit_smoke(delta: float) -> void:
	var ship: Ship = view.ship
	if ship.thrust_now <= 0.0 or ship.air() < 0.01 or particles.size() > 140 or randf() > delta * 60.0:
		return
	particles.append({
		"x": ship.x, "y": ship.y,
		"vx": ship.vx - cos(ship.ang) * 25.0 + randf_range(-4, 4),
		"vy": ship.vy - sin(ship.ang) * 25.0 + randf_range(-4, 4),
		"life": 1.6, "max": 1.6, "size": 0.5, "grow": 1.6, "col": Color(0.88, 0.88, 0.9),
	})


func _explode() -> void:
	var ship: Ship = view.ship
	for i in 70:
		var a := randf() * TAU
		var v := randf_range(2.0, 22.0)
		var life := randf_range(0.6, 1.6)
		particles.append({
			"x": ship.x, "y": ship.y, "vx": cos(a) * v, "vy": sin(a) * v,
			"life": life, "max": life, "size": randf_range(0.3, 1.1), "grow": 1.2,
			"col": [Color("ffdd66"), Color("ff8833"), Color("666666")][randi() % 3],
		})


func _update_particles(delta: float) -> void:
	var ship: Ship = view.ship
	if ship == null:
		return
	var ground: float = Ship.RADIUS[ship.body]
	for p in particles:
		p["life"] -= delta
		p["x"] += p["vx"] * delta
		p["y"] += p["vy"] * delta
		p["vx"] *= 1.0 - delta
		p["vy"] *= 1.0 - delta
		p["size"] += p["grow"] * delta
		var pr := sqrt(p["x"] * p["x"] + p["y"] * p["y"])
		if pr < ground:
			p["x"] *= ground / pr
			p["y"] *= ground / pr
	particles = particles.filter(func(p: Dictionary) -> bool: return p["life"] > 0.0)
	if ship.skip_left > 0.0 or ship.hold_warp or ship.finishing:
		ship.dropped.clear()
	for d in ship.dropped:
		var r := sqrt(d["x"] * d["x"] + d["y"] * d["y"])
		var g: float = -Ship.MU[ship.body] / (r * r * r)
		d["life"] -= delta
		d["vx"] += g * d["x"] * delta
		d["vy"] += g * d["y"] * delta
		d["x"] += d["vx"] * delta
		d["y"] += d["vy"] * delta
		d["ang"] += d["om"] * delta
	ship.dropped = ship.dropped.filter(func(d: Dictionary) -> bool: return d["life"] > 0.0)


# --- Zeichnen --------------------------------------------------------------------

func _draw() -> void:
	if view.ship == null:
		return
	if show_map:
		_draw_map()
	else:
		_draw_close()
	hud.draw()


func _draw_stars(rot: float) -> void:
	draw_set_transform(size / 2.0, rot)
	for st in stars:
		draw_circle(st[0], st[1], Color(1, 1, 1, st[2]))
	draw_set_transform(Vector2.ZERO)


func close_scale(height: float) -> float:
	return clampf(200.0 / maxf(height, 1.0), 9.0, 42.0) * zoom


const FREE_TOP := 200.0             # darüber liegen die Felder der Anzeige
const DOCK_VIEW := 100.0             # Meter, ab hier kommt das Ziel mit ins Bild
const DOCK_SIZE := {"station": 18.0, "wrack": 8.0, "notruf": 4.0}  # halbe Größe in Metern
const FREE_BOTTOM := 100.0          # so viel Platz brauchen Ansagen am unteren Rand


## Wohin die Kamera will: [Pixel je Meter, Bildhöhe der Raketenmitte].
## Am Fallschirm passt der ganze Schirm ins Bild, unter 450 m im Sinkflug zunehmend auch der Boden.
func _aim(ship: Ship) -> Array:
	var half := Parts.total_height(ship.segs) * 0.5
	var free := close_scale(half * 2.0)
	var y := size.y * 0.5 + 30.0
	var alt := maxf(ship.altitude(), 0.0)
	var vs := ship.vertical_speed()
	if ship.outcome == "":
		landing = not ship.grounded and ship.max_alt > 50.0 and alt < 450.0 and (vs < -1.0 or landing and vs < 4.0)
	var chute := ship.chute_open > 0.0
	if not landing and not chute:
		var gap := _dock_gap(ship)
		if framed != (gap.length() < DOCK_VIEW):
			framed = not framed
			landing_zoom = 1.0
		if not framed:
			landing_zoom = 1.0
			return [free, y]
		return [_dock_scale(gap, free, y, half) * landing_zoom, y]
	framed = false
	var above := half
	if chute:
		above += Art.chute_height(ship.segs[0])
	var room := size.y - FREE_TOP - FREE_BOTTOM
	var s := minf(free, room / (above + half))
	if chute:
		s = minf(s, (size.x * 0.5 - Hud.TOAST_WIDTH - 16.0) / Art.chute_radius(ship.segs[0], 1.0))
	var at := maxf(y, FREE_TOP + above * s)
	if landing:
		var below := alt + half
		var near := minf(s, room / (above + below))
		var ground := clampf(y, FREE_TOP + above * near, maxf(FREE_TOP + above * near, size.y - FREE_BOTTOM - below * near))
		var k := smoothstep(450.0, 220.0, alt)
		s = exp(lerpf(log(s), log(near), k))
		at = lerpf(at, ground, k)
	return [s * landing_zoom, at]


## Weg von der Raketenmitte zum Ziel in Metern, x nach rechts, y nach unten. INF, wenn keins in Frage kommt.
func _dock_gap(ship: Ship) -> Vector2:
	if ship.outcome != "" or not hud.docking(ship):
		return Vector2.INF
	var rel := ship.target_relative(ship.target)
	var up := ship.up_angle()
	var half := Parts.total_height(ship.segs) * 0.5
	return _to_screen(rel[0], rel[1], cos(ship.ang) * half, sin(ship.ang) * half, cos(up), sin(up), 1.0, Vector2.ZERO)


## Größter Maßstab, bei dem Rakete und Ziel zwischen den Feldern Platz haben. Blendet mit der Nähe ein.
func _dock_scale(gap: Vector2, free: float, y: float, half: float) -> float:
	var reach: float = DOCK_SIZE[view.ship.target]
	var below := maxf(gap.y + reach, half)
	var above := maxf(reach - gap.y, half)
	var fit := minf((size.x * 0.5 - 16.0) / (absf(gap.x) + reach), minf((hud.bottom_y - y - 8.0) / below, (y - clampf(hud.toast_y + 8.0, FREE_TOP, y - 120.0)) / above))
	return exp(lerpf(log(free), log(minf(free, fit)), smoothstep(DOCK_VIEW, DOCK_VIEW * 0.6, gap.length())))


func _move_camera(delta: float) -> void:
	var goal := _aim(view.ship)
	map_low = lerpf(map_low, hud.bottom_y, 1.0 - exp(-6.0 * delta))
	map_top = lerpf(map_top, maxf(MAP_TOP, hud.toast_y + 8.0), 1.0 - exp(-6.0 * delta))
	if cam_scale <= 0.0:
		cam_scale = goal[0]
		cam_y = goal[1]
		return
	var k := 1.0 - exp(-6.0 * delta)
	cam_scale = exp(lerpf(log(cam_scale), log(goal[0]), k))
	cam_y = lerpf(cam_y, goal[1], k)


## Nahansicht: "oben" ist immer weg vom Himmelskörper.
func _draw_close() -> void:
	var ship: Ship = view.ship
	var c := Vector2(size.x * 0.5, cam_y)
	var up := ship.up_angle()
	var ux := cos(up)
	var uy := sin(up)
	var air := ship.air()
	var body := ship.body
	var alt := ship.altitude()
	draw_rect(Rect2(Vector2.ZERO, size), Style.SPACE.lerp(Style.SKY, pow(air, 0.7)))
	if air < 0.35:
		_draw_stars(up)

	var height := Parts.total_height(ship.segs)
	var s := cam_scale
	var camx := ship.x + cos(ship.ang) * height * 0.5
	var camy := ship.y + sin(ship.ang) * height * 0.5
	var camr := sqrt(camx * camx + camy * camy)
	var big_r: float = Ship.RADIUS[body]
	var arc_pos := (PI / 2.0 - up) * big_r
	var half := size.x / s * 0.5

	if body == 0 and alt < 14000.0:
		_draw_clouds(arc_pos, alt, clampf(s * 0.12, 0.35, 3.0), c)
	if air > 0.02 and ship.speed() > 25.0:
		_draw_wind(up, air)

	# Boden
	var top := c.y + (camr - big_r) * s
	if top < size.y + 40.0:
		var pts := PackedVector2Array()
		var dmax := minf(half * 1.15 / big_r, 1.2)
		for k in range(-20, 21):
			var d := dmax * k / 20.0
			pts.append(c + Vector2(big_r * sin(d) * s, (camr - big_r * cos(d)) * s))
		var low := maxf(size.y, pts[0].y) + 300.0
		pts.append(Vector2(pts[-1].x, low))
		pts.append(Vector2(pts[0].x, low))
		draw_colored_polygon(pts, Color("4c8a45") if body == 0 else Color("9a9aa2"))
		if s > 0.8:
			_draw_ground(arc_pos, half, top, s, c.x, body)
	if body == 0 and alt < 60000.0:
		_draw_spots(c, top, arc_pos, s)

	for p in particles:
		var k: float = p["life"] / p["max"]
		draw_circle(_to_screen(p["x"], p["y"], camx, camy, ux, uy, s, c), maxf(p["size"] * s, 1.0), Color(p["col"], k * 0.7))
	for d in ship.dropped:
		var h := Parts.seg_height(d["seg"]) * 0.5
		var pos := _to_screen(d["x"] + cos(d["ang"]) * h, d["y"] + sin(d["ang"]) * h, camx, camy, ux, uy, s, c)
		Art.rocket(self, pos, -angle_difference(up, d["ang"]), s, [d["seg"]], 0.0, 0.0, view.color)

	if ship.body == 0:
		for id in ship.targets.slice(1):
			var rel := ship.target_relative(id)
			if rel[4] * s < size.y:
				_draw_target_craft(id, _to_screen(ship.x + rel[0], ship.y + rel[1], camx, camy, ux, uy, s, c), s)

	if ship.outcome != "crash":
		var flame := maxf(0.3, ship.throttle) if ship.thrust_now > 0.0 else 0.0
		var rot := -angle_difference(up, ship.ang)
		# Umriss: dunkel vor hellem Himmel, hell im All
		Art.outline(self, c, rot, s, ship.segs, ship.chute_open, Style.BACK.lerp(Style.DIM, 1.0 - smoothstep(0.1, 0.4, air)))
		Art.rocket(self, c, rot, s, ship.segs, flame, ship.chute_open, view.color)
		if ship.air() > 0.0 and ship.outcome == "":
			_draw_plasma(ship, c, up, maxf(height * s * 0.5, 8.0))
		if height * s < 24.0 and ship.chute_open <= 0.0:
			Widgets.player_sign(self, c, 20.0, view.player, false)
		else:
			Widgets.player_sign(self, c + Vector2.from_angle(rot + PI) * (Art.half_width(ship.segs) * s + 20.0), 7.0, view.player)
	if ship.outcome == "moon":
		var fx := c.x + 5.0 * s
		draw_line(Vector2(fx, top), Vector2(fx, top - 4.0 * s), Color.WHITE, 2.0)
		draw_rect(Rect2(fx, top - 4.0 * s, 2.6 * s, 1.6 * s), view.color)

	if ship.outcome == "" and ship.speed() > 2.0:
		_arrow(c, -angle_difference(up, atan2(ship.vy, ship.vx)) - PI / 2.0, 150.0, GOOD, "")
	if ship.outcome == "" and ship.target != "mond" and ship.body == 0:
		var rel := ship.target_relative(ship.target)
		if framed:
			# Ziel im Bild: Abstand direkt darunter statt Pfeil
			var at := _to_screen(ship.x + rel[0], ship.y + rel[1], camx, camy, ux, uy, s, c)
			var label: String = view.dist(rel[4])
			Widgets.plate(self, at + Vector2(-Widgets.text_width(label, Style.SMALL) * 0.5 - 6.0, DOCK_SIZE[ship.target] * 0.4 * s + 4.0), label, TARGET)
		elif rel[4] < 300000.0 and not ship.grounded:
			_arrow(c, -angle_difference(up, atan2(rel[1], rel[0])) - PI / 2.0, 185.0, TARGET, view.dist(rel[4]))


## Glühende Luft vor der Rakete, je heißer desto heller.
func _draw_plasma(ship: Ship, c: Vector2, up: float, r: float) -> void:
	var k := clampf(Ship.heating(ship.speed(), ship.air(), false, ship.vertical_speed() > 0.0) * 9.0, 0.0, 1.0)
	if k < 0.05:
		return
	var a := -angle_difference(up, atan2(ship.vy, ship.vx)) - PI / 2.0
	var dir := Vector2.from_angle(a)
	for layer in 4:
		var w := r * (1.5 - layer * 0.22) * randf_range(0.95, 1.05)
		var pts := PackedVector2Array()
		for i in 13:
			pts.append(c + Vector2.from_angle(a - PI / 2.0 + PI * i / 12.0) * w)
		pts.append(c - dir * w * (3.4 - layer * 0.5) * randf_range(0.9, 1.1))
		draw_colored_polygon(pts, Color([Color("ff5a1f"), Color("ff8a2d"), Color("ffb84d"), Color("fff0b8")][layer], 0.16 * k))


func _arrow(c: Vector2, a: float, r: float, col: Color, label: String) -> void:
	var dir := Vector2.from_angle(a)
	var tip := c + dir * r
	draw_line(tip - dir * 24.0, tip, col, 2.0)
	draw_colored_polygon(PackedVector2Array([tip + dir * 9.0, tip + dir.orthogonal() * 6.0, tip - dir.orthogonal() * 6.0]), col)
	if label != "":
		var w := Widgets.text_width(label, Style.SMALL) + 12.0
		Widgets.plate(self, tip + dir * (16.0 + w * 0.5) - Vector2(w * 0.5, 11), label, col)


func _draw_target_craft(id: String, pos: Vector2, s: float) -> void:
	var k := maxf(s, 0.8)
	if id == "station":
		draw_rect(Rect2(pos + Vector2(-9, -1.6) * k, Vector2(18, 3.2) * k), Style.METAL)
		draw_rect(Rect2(pos + Vector2(-2.2, -6) * k, Vector2(4.4, 12) * k), Color("aab2c0"))
		for x in [-17.0, 10.0]:
			draw_rect(Rect2(pos + Vector2(x, -4.5) * k, Vector2(7, 9) * k), Color("2f5fae"))
		# eigene Module
		for m in mini(view.prog.supplies, Parts.MODULES.size()):
			var at := pos + Vector2(-8.0 + (m % 2) * 11.5, 1.8 if m < 2 else -4.8) * k
			draw_rect(Rect2(at, Vector2(4.5, 3) * k), view.color)
	elif id == "notruf":
		draw_colored_polygon(PackedVector2Array([pos + Vector2(-1.2, 1.6) * k, pos + Vector2(1.2, 1.6) * k, pos + Vector2(0.6, -1.6) * k, pos + Vector2(-0.6, -1.6) * k]), Color("d8dde6"))
		if fmod(Time.get_ticks_msec() / 1000.0, 1.0) < 0.5:
			draw_circle(pos + Vector2(0, -2.2) * k, maxf(0.7 * k, 2.5), BAD)
	else:
		draw_rect(Rect2(pos + Vector2(-3, -1.5) * k, Vector2(6, 3) * k), Style.SCRAP)
		draw_line(pos + Vector2(3, 0) * k, pos + Vector2(7, -3) * k, Style.SCRAP_DARK, maxf(0.6 * k, 1.0))
	draw_arc(pos, maxf(20.0 * k, 12.0), 0, TAU, 128, Color(TARGET, 0.6), 1.5)


func _draw_clouds(arc_pos: float, alt: float, s: float, c: Vector2) -> void:
	var half := size.x / s * 0.5
	var half_h := size.y / s * 0.5
	for cx in range(floori((arc_pos - half) / 300.0) - 1, ceili((arc_pos + half) / 300.0) + 1):
		for cy in range(maxi(2, floori((alt - half_h) / 220.0) - 1), mini(50, ceili((alt + half_h) / 220.0) + 1)):
			var h := absi(hash(Vector2i(cx, cy)))
			if h % 4 > 1:
				continue
			var pos := c + Vector2(cx * 300.0 + h % 200 - arc_pos, alt - cy * 220.0 - (h >> 8) % 120) * s
			var r := (18.0 + (h >> 16) % 26) * s
			for k in 3:
				draw_circle(pos + Vector2((k - 1) * r * 0.9, r * 0.2 if k != 1 else 0.0), r * (1.0 if k == 1 else 0.7), Color(1, 1, 1, 0.28))


## Fahrtwind macht das Tempo sichtbar, auch wenn man nah an der Rakete ist.
func _draw_wind(up: float, air: float) -> void:
	var ship: Ship = view.ship
	var dir := Vector2.from_angle(-angle_difference(up, atan2(ship.vy, ship.vx)) - PI / 2.0)
	var side := dir.orthogonal()
	var length := clampf(ship.speed() * 0.35, 12.0, 160.0)
	var alpha := clampf(ship.speed() / 400.0, 0.08, 0.35) * sqrt(air)
	for i in 22:
		var h := absi(hash(i * 77 + 5))
		var along := 500.0 - fposmod(float(h % 1000) + streak * (0.7 + (h >> 10) % 5 * 0.12), 1000.0)
		var pos := size / 2.0 + dir * along + side * (float((h >> 14) % 1000) - 500.0)
		draw_line(pos, pos - dir * length, Color(1, 1, 1, alpha), 1.5)


func _draw_ground(arc_pos: float, half: float, top: float, s: float, cx: float, body: int) -> void:
	var cell_size := 25.0 if s > 3.0 else 100.0
	for cell in range(floori((arc_pos - half) / cell_size) - 1, ceili((arc_pos + half) / cell_size) + 1):
		var h := absi(hash(cell * 31 + body))
		var gx := cx + (cell * cell_size + h % 18 - arc_pos) * s
		if body == 1:
			draw_rect(Rect2(gx, top + 1.2 * s, (2.0 + (h >> 6) % 7) * s, 0.5 * s), Color("7c7c86"))
			if h % 3 == 0:
				draw_circle(Vector2(gx + 9.0 * s, top), 0.5 * s, Color("85858f"))
		elif absi(cell) > 1 and h % 3 > 0:
			var th := (4.0 + (h >> 6) % 5) * s
			draw_rect(Rect2(gx - 0.25 * s, top - th * 0.4, 0.5 * s, th * 0.4), Color("6b4a2f"))
			for k in 3:
				var ty := top - th * (0.25 + 0.22 * k)
				var tw := th * (0.3 - 0.07 * k)
				draw_colored_polygon(PackedVector2Array([Vector2(gx - tw, ty), Vector2(gx + tw, ty), Vector2(gx, ty - th * 0.38)]), Color("2f6b35").lightened(0.06 * k))
	if body == 0:
		var pad := cx - arc_pos * s
		draw_rect(Rect2(pad - 7.0 * s, top, 14.0 * s, 1.0 * s), Color("8a8f99"))
		draw_rect(Rect2(pad - 5.0 * s, top - 14.0 * s, 0.35 * s, 14.0 * s), Color("b04a3a"))
		draw_rect(Rect2(pad - 4.0 * s, top - 14.0 * s, 0.35 * s, 14.0 * s), Color("b04a3a"))
		for k in 7:
			draw_line(Vector2(pad - 4.9 * s, top - k * 2.0 * s), Vector2(pad - 3.8 * s, top - (k + 1) * 2.0 * s), Color("8f3a2d"), maxf(0.15 * s, 1.0))


## Zielflaggen am Boden. Richtung und Abstand stehen in der Anzeige.
func _draw_spots(c: Vector2, top: float, arc_pos: float, s: float) -> void:
	for t in spot_targets():
		var gx: float = c.x + (t[0] - arc_pos) * s
		if gx > 0.0 and gx < size.x and top < size.y:
			draw_line(Vector2(gx, top), Vector2(gx, top - 90.0), Style.BACK, 5.0)
			draw_rect(Rect2(gx - 1, top - 91.0, 36, 22), Style.BACK)
			draw_line(Vector2(gx, top), Vector2(gx, top - 90.0), t[1], 3.0)
			draw_rect(Rect2(gx, top - 90.0, 34, 20), t[1])


func _to_screen(px: float, py: float, camx: float, camy: float, ux: float, uy: float, s: float, c: Vector2) -> Vector2:
	var dx := px - camx
	var dy := py - camy
	return c + Vector2(dx * uy - dy * ux, -(dx * ux + dy * uy)) * s


const MAP_TOP := 160.0              # Platz für die Felder der Anzeige


## Karte. Beim Hineinzoomen wandert der Mittelpunkt vom Himmelskörper zur Rakete.
func _draw_map() -> void:
	var ship: Ship = view.ship
	draw_rect(Rect2(Vector2.ZERO, size), Style.SPACE)
	_draw_stars(0.0)
	var reach: float = Ship.RADIUS[ship.body] * 1.4
	for p in (ship.path_moon if ship.body == 1 else ship.path_earth):
		reach = maxf(reach, p.length())
	if ship.body == 0:
		if ship.target != "mond":
			reach = maxf(reach, Ship.TARGETS[ship.target]["r"] * 1.05)
		elif reach > Ship.MOON_DIST * 0.4:
			reach = maxf(reach, Ship.MOON_DIST * 1.05)
	reach = minf(reach, Ship.MOON_DIST * 1.3)
	var room := map_low - map_top
	var want := minf(size.x, room) * 0.46 / reach * map_zoom
	map_scale = exp(lerpf(log(map_scale), log(want), 0.2))
	var s := map_scale
	var follow := smoothstep(1.3, 4.0, map_zoom)
	var focus := Vector2(ship.x, ship.y) * follow + map_pan
	var c := Vector2(size.x * 0.5, map_top + room * 0.5) + Vector2(-focus.x, focus.y) * s

	if ship.body == 0:
		_circle(c, (Ship.RADIUS[0] + Ship.ATMO) * s, Color(0.36, 0.66, 0.91, 0.2))
		_circle(c, Ship.RADIUS[0] * s, Color("3b78b5"))
		var moon := Ship.moon_state(ship.t)
		_ring(c, Ship.MOON_DIST * s, Color(1, 1, 1, 0.15))
		var mp := c + Vector2(moon[0], -moon[1]) * s
		_circle(mp, maxf(Ship.RADIUS[1] * s, 3.0), Style.MOON)
		_ring(mp, Ship.MOON_SOI * s, Color(1, 1, 1, 0.2))
		_draw_contract_rings(c, s)
		for o in view.prog.sat_orbits:
			if int(o[0]) == 0:
				_ring(c, (Ship.RADIUS[0] + o[1]) * s, Color(view.color, 0.22))
		for id in ship.targets.slice(1):
			var st := Ship.target_state(id, ship.t)
			var chosen: bool = ship.target == id
			_ring(c, Ship.TARGETS[id]["r"] * s, Color(TARGET, 0.45 if chosen else 0.12))
			var tp := c + Vector2(st[0], -st[1]) * s
			draw_rect(Rect2(tp - Vector2(4, 4), Vector2(8, 8)), Color(TARGET, 1.0 if chosen else 0.5))
			if chosen or map_zoom > 1.5:
				Widgets.plate(self, tp + Vector2(10, -11), Ship.TARGETS[id]["name"], TARGET)
		_path(ship.path_earth, c, s, view.color, true)
		var window := ship.window_time() if ship.computer_level() >= 2 else INF
		if window < INF:
			var o := ship.orbit()
			var r1: float = (o[0] + o[1]) * 0.5 + Ship.RADIUS[0]
			var a := atan2(ship.y, ship.x) - sqrt(Ship.MU[0] / (r1 * r1 * r1)) * window
			var bp := c + Vector2(cos(a), -sin(a)) * r1 * s
			draw_arc(bp, 7.0, 0, TAU, 24, TEXT, 2.5)
			Widgets.plate(self, bp + Vector2(12, -11), "hier zünden")
		if not ship.encounter.is_empty():
			var ep := c + Vector2(ship.encounter[0], -ship.encounter[1]) * s
			_circle(ep, maxf(Ship.RADIUS[1] * s, 3.0), Color(1, 1, 1, 0.35))
			_ring(ep, Ship.MOON_SOI * s, GOOD)
			_path(ship.path_moon, ep, s, GOOD)
	else:
		_circle(c, Ship.RADIUS[1] * s, Style.MOON)
		_draw_contract_rings(c, s)
		_path(ship.path_moon, c, s, view.color, true)

	var pos := c + Vector2(ship.x, -ship.y) * s
	var dir := Vector2(cos(ship.ang), -sin(ship.ang))
	draw_line(pos, pos + dir * 20.0, TEXT, 2.5)
	Widgets.player_sign(self, pos, 8.0, view.player, true, TEXT)


## Zielbahnen angehefteter Satellitenaufträge.
func _draw_contract_rings(c: Vector2, s: float) -> void:
	for id in view.prog.pins:
		var k: Dictionary = view.camp.find(id)
		if k.is_empty() or k["type"] != "sat" or not view.camp.is_open(k, view.player) or k["body"] != view.ship.body:
			continue
		for h in [k["lo"], k["hi"]]:
			_ring(c, (Ship.RADIUS[view.ship.body] + h) * s, Color(GOLD, 0.5))


func _circle(pos: Vector2, r: float, col: Color) -> void:
	if r > 4000.0:
		_big_circle(pos, r, col)
		return
	if not Rect2(-r, -r, size.x + 2.0 * r, size.y + 2.0 * r).has_point(pos):
		return
	var pts := PackedVector2Array()
	for k in 128:
		pts.append(pos + Vector2.from_angle(TAU * k / 128.0) * r)
	draw_colored_polygon(pts, col)


## Stark vergrößerter Himmelskörper: nur der sichtbare Bogen.
func _big_circle(pos: Vector2, r: float, col: Color) -> void:
	var to_view := size / 2.0 - pos
	if to_view.length() > r + size.length():
		return
	if to_view.length() < r - size.length():
		draw_rect(Rect2(Vector2.ZERO, size), col)
		return
	var a := to_view.angle()
	var span := minf(size.length() * 1.5 / r, PI)
	var pts := PackedVector2Array()
	for k in range(-24, 25):
		pts.append(pos + Vector2.from_angle(a + span * k / 24.0) * r)
	var inward := -Vector2.from_angle(a) * size.length() * 2.0
	pts.append(pts[-1] + inward)
	pts.append(pts[0] + inward)
	draw_colored_polygon(pts, col)


func _ring(pos: Vector2, r: float, col: Color) -> void:
	if r < 4000.0:
		draw_arc(pos, r, 0, TAU, 128, col, 1.0)
		return
	var a := (size / 2.0 - pos).angle()
	var span := minf(size.length() * 1.5 / r, PI)
	draw_arc(pos, r, a - span, a + span, 48, col, 1.0)


## own = eigene Bahn: trägt in der Mitte das Zeichen des Spielers.
func _path(path: PackedVector2Array, origin: Vector2, s: float, col: Color, own := false) -> void:
	if path.size() < 2:
		return
	var pts := PackedVector2Array()
	for p in path:
		pts.append(origin + Vector2(p.x, -p.y) * s)
	draw_polyline(pts, col, 2.0)
	if own and pts.size() > 8:
		Widgets.player_sign(self, pts[int(pts.size() / 2.0)], 5.0, view.player)


## Angeheftete Aufträge, sonst die ersten passenden vom Brett. Im All zuerst die, die man dort erfüllt.
func tracked() -> Array:
	var open: Array = view.camp.open_contracts(view.player)
	var pinned := open.filter(func(c: Dictionary) -> bool: return c["id"] in view.prog.pins)
	if not pinned.is_empty():
		return pinned
	open = open.filter(func(c: Dictionary) -> bool: return c["id"] != "moon")
	var space: bool = not view.ship.in_atmosphere() or view.ship.body == 1
	open.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var away: bool = a["type"] in SPACE_TYPES
		if space and away != (b["type"] in SPACE_TYPES):
			return away
		return a["expires"] > b["expires"] if a["expires"] != b["expires"] else a["money"] < b["money"])
	return open.slice(0, 4)
