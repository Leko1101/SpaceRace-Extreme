extends Control
## Flugansicht: Nahansicht mit Zoom, bewegliche Karte und Instrumente.

const Parts = preload("res://scripts/parts.gd")
const Ship = preload("res://scripts/ship.gd")
const Campaign = preload("res://scripts/campaign.gd")
const Mission = preload("res://scripts/mission.gd")
const Controls = preload("res://scripts/controls.gd")
const Telemetry = preload("res://scripts/telemetry.gd")
const Art = preload("res://scripts/art.gd")
const Style = preload("res://scripts/style.gd")
const Widgets = preload("res://scripts/widgets.gd")

const TEXT := Style.TEXT
const DIM := Style.DIM
const GOOD := Style.GOOD
const BAD := Style.BAD
const GOLD := Style.GOLD
const TARGET := Style.TARGET

var view
var nav_box := 0.0                 # 1 = der Bordcomputer zeigt gerade eine Ansage
var show_map := false
var zoom := 1.0                     # Nahansicht, bleibt zwischen Flügen erhalten
var map_zoom := 1.0
var map_pan := Vector2.ZERO         # in Metern
var map_scale := 0.001
var skips := 0
var end_timer := 0.0
var abort_hold := 0.0
var predict_timer := 0.0
var streak := 0.0
var forecast := 0.0
var particles: Array = []
var stars: Array = []


func _ready() -> void:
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


func _process(delta: float) -> void:
	if not visible or view.ship == null:
		return
	if view.active:
		_fly(delta)
	if visible:
		_update_particles(delta)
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
			view.toast("Lagehilfe: Flugcomputer im Labor freischalten")
	if view.pressed("target"):
		var ids: Array = ship.targets
		ship.target = ids[(ids.find(ship.target) + 1) % ids.size()]
		view.toast("Ziel: " + Ship.TARGETS[ship.target]["name"])
	if view.pressed("payload"):
		if view.simulation:
			view.toast("Im Simulator bleibt der Satellit an Bord")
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
			view.toast("Zum Vorspulen erst den Schub auf 0 stellen")
		elif ship.in_atmosphere():
			view.toast("Vorspulen geht erst im Weltraum")
	if view.pressed("map"):
		show_map = not show_map
		map_pan = Vector2.ZERO
	abort_hold = abort_hold + delta if view.held("abort") else 0.0
	if abort_hold > 1.0:
		ship.outcome = "abort"
		view.finish_flight()
		return

	if view.pressed("thr_up") and ship.throttle >= 0.99 and ship.fire_afterburner():
		view.toast("NACHBRENNER!", 2.0)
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
				view.toast("Triebwerk zündet nicht! %s nochmal drücken" % view.labels()["ok"])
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
		if ship.body == 0 and ship.altitude() < 80000.0 and _spot_targets().size() > 0:
			forecast = ship.landing_forecast()
			view.mission.landing = forecast
	if ship.outcome == "crash":
		_explode()
		view.sound("boom")
		Controls.rumble(view.player, 1.0, 1.0, 0.6)


## Bodenziele aus Aufträgen und Duell: [Position, Farbe]
func _spot_targets() -> Array:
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
		zoom = clampf(zoom * exp(z * 1.8 * delta), 0.02, 4.0)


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
			zoom = clampf(zoom * f, 0.02, 4.0)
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
	_draw_hud()
	view.draw_toasts(self, size.y - (92 if nav_box == 0.0 else 164))


func _draw_stars(rot: float) -> void:
	draw_set_transform(size / 2.0, rot)
	for st in stars:
		draw_circle(st[0], st[1], Color(1, 1, 1, st[2]))
	draw_set_transform(Vector2.ZERO)


func close_scale(height: float) -> float:
	return clampf(200.0 / maxf(height, 1.0), 9.0, 42.0) * zoom


## Nahansicht: "oben" ist immer weg vom Himmelskörper.
func _draw_close() -> void:
	var ship: Ship = view.ship
	var c := size / 2.0 + Vector2(0, 30)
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
	var s := close_scale(height)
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
		Art.rocket(self, c, -angle_difference(up, ship.ang), s, ship.segs, flame, ship.chute_open, view.color)
		if ship.air() > 0.0 and ship.outcome == "":
			_draw_plasma(ship, c, up, maxf(height * s * 0.5, 8.0))
		if height * s < 14.0:
			draw_arc(c, 14.0, 0, TAU, 24, view.color, 1.5)
	if ship.outcome == "moon":
		var fx := c.x + 5.0 * s
		draw_line(Vector2(fx, top), Vector2(fx, top - 4.0 * s), Color.WHITE, 2.0)
		draw_rect(Rect2(fx, top - 4.0 * s, 2.6 * s, 1.6 * s), view.color)

	if ship.outcome == "" and ship.speed() > 2.0:
		_arrow(c, -angle_difference(up, atan2(ship.vy, ship.vx)) - PI / 2.0, 150.0, GOOD, "")
	if ship.outcome == "" and ship.target != "mond" and ship.body == 0:
		var rel := ship.target_relative(ship.target)
		if rel[4] < 300000.0 and not ship.grounded:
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
		view.text(self, tip + dir * 26.0 + Vector2(-30, 5), label, 14, col, HORIZONTAL_ALIGNMENT_CENTER, 60)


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
	draw_arc(pos, maxf(20.0 * k, 12.0), 0, TAU, 32, Color(TARGET, 0.6), 1.5)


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


## Zielflaggen am Boden, dazu Pfeile an den Rand, wenn sie außerhalb des Bildes liegen.
func _draw_spots(c: Vector2, top: float, arc_pos: float, s: float) -> void:
	var ship: Ship = view.ship
	var y := 126.0 + 18.0 * (_tracked().size() + 1) + 10.0
	for t in _spot_targets():
		var gap: float = t[0] - arc_pos
		var gx := c.x + gap * s
		if gx > 0.0 and gx < size.x and top < size.y:
			draw_line(Vector2(gx, top), Vector2(gx, top - 90.0), t[1], 3.0)
			draw_rect(Rect2(gx, top - 90.0, 34, 20), t[1])
		if ship.outcome == "":
			var right := gap > 0.0
			var ex := size.x - 16.0 if right else 16.0
			var dx := -12.0 if right else 12.0
			draw_colored_polygon(PackedVector2Array([Vector2(ex, y), Vector2(ex + dx, y - 9), Vector2(ex + dx, y + 9)]), t[1])
			var label := "Ziel %s" % view.dist(absf(gap))
			if not ship.grounded:
				label += "   Landung %s daneben" % view.dist(absf(forecast - t[0]))
			view.text(self, Vector2(34, y + 5), label, 14, t[1], HORIZONTAL_ALIGNMENT_RIGHT if right else HORIZONTAL_ALIGNMENT_LEFT, size.x - 68)
		y += 26.0


func _to_screen(px: float, py: float, camx: float, camy: float, ux: float, uy: float, s: float, c: Vector2) -> Vector2:
	var dx := px - camx
	var dy := py - camy
	return c + Vector2(dx * uy - dy * ux, -(dx * ux + dy * uy)) * s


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
	var want := minf(size.x, size.y - 160.0) * 0.46 / reach * map_zoom
	map_scale = exp(lerpf(log(map_scale), log(want), 0.2))
	var s := map_scale
	var follow := smoothstep(1.3, 4.0, map_zoom)
	var focus := Vector2(ship.x, ship.y) * follow + map_pan
	var c := size / 2.0 + Vector2(0, 20) + Vector2(-focus.x, focus.y) * s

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
				view.text(self, tp + Vector2(8, 4), Ship.TARGETS[id]["name"], 12, Color(TARGET, 0.9))
		_path(ship.path_earth, c, s, view.color)
		var window := ship.window_time() if ship.computer_level() >= 2 else INF
		if window < INF:
			var o := ship.orbit()
			var r1: float = (o[0] + o[1]) * 0.5 + Ship.RADIUS[0]
			var a := atan2(ship.y, ship.x) - sqrt(Ship.MU[0] / (r1 * r1 * r1)) * window
			var bp := c + Vector2(cos(a), -sin(a)) * r1 * s
			draw_arc(bp, 7.0, 0, TAU, 24, GOLD, 2.5)
			view.text(self, bp + Vector2(11, 5), "hier zünden", 12, GOLD)
		if not ship.encounter.is_empty():
			var ep := c + Vector2(ship.encounter[0], -ship.encounter[1]) * s
			_circle(ep, maxf(Ship.RADIUS[1] * s, 3.0), Color(1, 1, 1, 0.35))
			_ring(ep, Ship.MOON_SOI * s, GOOD)
			_path(ship.path_moon, ep, s, GOOD)
	else:
		_circle(c, Ship.RADIUS[1] * s, Style.MOON)
		_draw_contract_rings(c, s)
		_path(ship.path_moon, c, s, view.color)

	var pos := c + Vector2(ship.x, -ship.y) * s
	var dir := Vector2(cos(ship.ang), -sin(ship.ang))
	draw_colored_polygon(PackedVector2Array([pos + dir * 12.0, pos - dir * 7.0 + dir.orthogonal() * 7.0, pos - dir * 7.0 - dir.orthogonal() * 7.0]), Color.WHITE)

	var info := ""
	if not ship.encounter.is_empty():
		info = "Mondbegegnung! " + ("Kurs: Aufschlag" if ship.path_impact else "Vorbeiflug in %s" % view.dist(ship.path_moon_pe))
	elif ship.target != "mond" and ship.closest_dist < 60000.0:
		info = "Nächste Annäherung: %s mit %d m/s" % [view.dist(ship.closest_dist), int(ship.closest_speed)]
	if info != "":
		view.text(self, Vector2(0, 128), info, 16, GOOD, HORIZONTAL_ALIGNMENT_CENTER, size.x)
	view.text(self, Vector2(0, 148), "Ziel: %s (%s)   Zoom: %s   Bewegen: %s" % [Ship.TARGETS[ship.target]["name"], view.labels()["target"], view.labels()["zoom"], view.labels()["pan"]], 12, DIM, HORIZONTAL_ALIGNMENT_CENTER, size.x)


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


func _path(path: PackedVector2Array, origin: Vector2, s: float, col: Color) -> void:
	if path.size() < 2:
		return
	var pts := PackedVector2Array()
	for p in path:
		pts.append(origin + Vector2(p.x, -p.y) * s)
	draw_polyline(pts, col, 2.0)


# --- Instrumente ------------------------------------------------------------------

func _draw_hud() -> void:
	var ship: Ship = view.ship
	var l: Dictionary = view.labels()
	draw_rect(Rect2(0, 0, size.x, 104), Color(0.03, 0.05, 0.09, 0.78))
	draw_rect(Rect2(0, 102, size.x, 2), view.color)
	var o := ship.orbit()
	var vs := ship.vertical_speed()
	view.text(self, Vector2(14, 26), "Höhe  " + view.dist(maxf(0.0, ship.altitude())), 19)
	view.text(self, Vector2(14, 50), "Tempo  %d m/s" % int(ship.speed()), 17)
	view.text(self, Vector2(14, 72), "Steigen  %+.1f m/s" % vs, 15, BAD if vs < -6.0 and ship.altitude() < 3000.0 else DIM)
	var clock: String = "Simulator" if view.simulation else Campaign.date_text(view.mission.clock(ship))
	view.text(self, Vector2(14, 93), clock, 14, GOLD)
	var x1 := size.x * 0.35
	view.text(self, Vector2(x1, 26), "Apoapsis  " + view.dist(o[0]), 15)
	view.text(self, Vector2(x1, 48), "Periapsis  " + view.dist(o[1]), 15, GOOD if o[1] > (Ship.ATMO if ship.body == 0 else 0.0) else TEXT)
	view.text(self, Vector2(x1, 70), "Δv übrig  %d m/s" % int(ship.delta_v()), 15)
	view.text(self, Vector2(x1, 93), "Lage: " + Ship.SAS_NAMES[ship.sas], 14, DIM)
	var x2 := size.x * 0.68
	var bw := size.x - x2 - 14.0
	var seg := ship.bottom()
	var fuel: float = Parts.seg_fuel(seg) / maxf(seg["fuel_max"] + (seg["side_max"] if seg["sides"] > 0 else 0.0), 0.001)
	_bar(Rect2(x2, 12, bw, 18), fuel, GOOD if fuel > 0.25 else BAD, "Treibstoff")
	_bar(Rect2(x2, 36, bw, 18), ship.throttle, Color("ff9a3d"), "Schub %d %%" % int(ship.throttle * 100.0))
	view.text(self, Vector2(x2, 74), "Stufen: %d" % ship.segs.size(), 14)
	var gas := 0.0
	var gas_max := 0.0
	for g in ship.segs:
		gas += g["gas"]
		gas_max += g["gas_max"]
	if gas_max > 0.0:
		_bar(Rect2(x2 + 80, 61, bw - 80, 16), gas / gas_max, Color("9ec5ff"), "Düsen")
	_draw_brake(ship, Rect2(x2, 80, bw, 18), vs)

	if ship.has_afterburner() and ship.thrust_now > 0.0:
		view.text(self, Vector2(0, size.y - 78), "Nachbrenner bereit: bei Vollgas %s nochmal drücken" % ("W" if view.player == 0 else ("RT" if Controls.has_pad() else "Hoch")), 14, Color("ff9a3d"), HORIZONTAL_ALIGNMENT_CENTER, size.x)
	elif ship.after_left > 0.0:
		_bar(Rect2(size.x * 0.3, size.y - 96, size.x * 0.4, 18), ship.after_left / 10.0, Color("ff6a2d"), "NACHBRENNER")
	_draw_heat(ship)
	# Aufträge
	var y := 172.0 if show_map else 126.0
	if not view.simulation:
		for c in _tracked():
			var p: Array = view.mission.progress_text(c, ship)
			view.text(self, Vector2(14, y), ("✓ " if p[1] else "• ") + p[0], 13, GOOD if p[1] else Color(TEXT, 0.85))
			y += 18.0
		view.text(self, Vector2(14, y), "Duell: " + _duel_line(ship), 13, Style.DUEL)

	var plan := ship.dock_plan()
	if plan.is_empty():
		plan = ship.nav_plan()
	nav_box = 0.0
	if not plan.is_empty() and ship.skip_left <= 0.0 and not ship.finishing:
		nav_box = 1.0
		var box := Rect2(size.x * 0.5 - 230, size.y - 146, 460, 46)
		draw_rect(box, Color(0.03, 0.05, 0.09, 0.85))
		draw_rect(box, GOLD if plan[2] else TARGET, false, 2.0 if plan[2] else 1.0)
		view.text(self, box.position + Vector2(0, 20), plan[0], 17, GOLD if plan[2] else TEXT, HORIZONTAL_ALIGNMENT_CENTER, box.size.x)
		view.text(self, box.position + Vector2(0, 38), plan[1], 13, DIM, HORIZONTAL_ALIGNMENT_CENTER, box.size.x)

	if not ship.ignited:
		view.text(self, Vector2(0, size.y - 96), "%s: ZÜNDEN" % l["ok"], 30, GOLD, HORIZONTAL_ALIGNMENT_CENTER, size.x)
	draw_rect(Rect2(0, size.y - 76, size.x, 76), Color(0.03, 0.05, 0.09, 0.7))
	var hint := ""
	if ship.finishing:
		hint = "Flug wird abgeschlossen ..."
	elif ship.skip_left > 0.0:
		hint = "Vorspulen ..."
	elif ship.hands_off():
		hint = "%s: Flug abschließen" % l["skip"] + (" (Vorsicht, Hitze!)" if ship.heat_forecast >= 0.95 and not ship.heat_proof else "")
	elif ship.escaping() and ship.delta_v() < 1.0 and ship.next_event().is_empty():
		hint = "Verlässt die Erde für immer: %s halten zum Beenden" % l["abort"]
	elif ship.can_warp():
		var e := ship.next_event()
		if not e.is_empty():
			hint = "%s: vorspulen zu %s (in %d:%02d)" % [l["skip"], e[0], int(e[1]) / 60, int(e[1]) % 60]
	var weather: Dictionary = view.camp.find("s_weather")
	if hint == "" and not view.simulation and view.camp.is_open(weather, view.player) and ship.max_alt < 2000.0 and ship.outcome == "":
		hint = "Erster Auftrag: Vollgas, nicht lenken. Ab 2 km gibt es Wetterdaten"
	view.text(self, Vector2(0, size.y - 55), hint, 16, GOLD, HORIZONTAL_ALIGNMENT_CENTER, size.x)
	view.text(self, Vector2(12, size.y - 31), "%s: Schub  %s: Drehen  %s: Stufe/Schirm  %s: Karte  %s: Zoom" % [l["thr"], l["turn"], l["ok"], l["map"], l["zoom"]], 13, DIM, HORIZONTAL_ALIGNMENT_LEFT, size.x - 24)
	view.text(self, Vector2(12, size.y - 11), "%s: Lagehilfe  %s: Ziel  %s: Satellit  %s halten: Zeitraffer  %s halten: beenden" % [l["sas"], l["target"], l["payload"], l["hold"], l["abort"]], 13, DIM, HORIZONTAL_ALIGNMENT_LEFT, size.x - 24)
	if abort_hold > 0.0:
		_bar(Rect2(size.x * 0.3, size.y * 0.6, size.x * 0.4, 20), abort_hold, BAD, "Flug beenden")


## Hitzebalken und Warnung vor dem nächsten Eintritt.
func _draw_heat(ship: Ship) -> void:
	var y := size.y * 0.67
	if ship.heat > 0.05 and ship.outcome == "":
		_bar(Rect2(size.x * 0.3, y, size.x * 0.4, 20), ship.heat, BAD if ship.heat > 0.7 else Color("ff9a3d"), "Hitze %d %%" % int(ship.heat * 100.0))
	var f := ship.heat_forecast
	if f < 0.5 or ship.heat_proof or ship.outcome != "" or ship.thrust_now > 0.0 and ship.vertical_speed() > 0.0:
		return
	var warning := "Wiedereintritt: etwa %d %% Hitze" % (roundi(f * 10.0) * 10)
	if f >= 0.95:
		warning += ". Vorher bremsen" + (" oder Ballast abwerfen!" if ship.segs.size() > 1 else "!")
	view.text(self, Vector2(0, y - 10), warning, 16, BAD if f >= 0.95 else GOLD, HORIZONTAL_ALIGNMENT_CENTER, size.x)


func _duel_line(ship: Ship) -> String:
	var d: Dictionary = view.camp.duel
	var rival: String = Campaign.duel_score(d, d["scores"][1 - view.player])
	var now := ""
	match d["kind"]:
		"light": now = "Höhe %s" % view.dist(ship.max_alt) if ship.start_mass <= d["limit"] + 0.0001 else "zu schwer (max. %.1f t)" % d["limit"]
		"soft": now = "ohne Schirm sanft landen" if not ship.used_chute else "Schirm benutzt"
		"sprint": now = "%.1f s bis 10 km" % (ship.time_10km if ship.time_10km > 0.0 else ship.t)
		"spot": now = "Ziel " + Campaign.place(d["pos"])
	return "%s   Rivale: %s" % [now, rival]


## Angeheftete Aufträge, sonst die ersten passenden vom Brett.
func _tracked() -> Array:
	var open: Array = view.camp.open_contracts(view.player)
	var pinned := open.filter(func(c: Dictionary) -> bool: return c["id"] in view.prog.pins)
	if not pinned.is_empty():
		return pinned
	open = open.filter(func(c: Dictionary) -> bool: return c["id"] != "moon")
	open.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["expires"] > b["expires"] if a["expires"] != b["expires"] else a["money"] < b["money"])
	return open.slice(0, 4)


## Bremsanzeige: wie viel der Resthöhe der Bremsweg bei Vollgas braucht.
func _draw_brake(ship: Ship, r: Rect2, vs: float) -> void:
	if vs > -3.0 or ship.altitude() > (3000.0 if ship.body == 0 else 30000.0) or ship.chute_open > 0.0 or ship.delta_v() < 1.0:
		return
	var out := Parts.engine_output(ship.bottom(), ship.levels, ship.air())
	var a: float = out[0] / Parts.total_mass(ship.segs) - ship.local_gravity()
	if a <= 0.1:
		return
	var need := ship.speed() * ship.speed() / (2.0 * a) / maxf(ship.altitude(), 1.0)
	_bar(r, need, BAD if need > 0.75 else (GOLD if need > 0.5 else GOOD), "JETZT BREMSEN" if need > 0.75 else "Bremsweg %d %%" % int(need * 100.0))


func _bar(r: Rect2, value: float, col: Color, label: String) -> void:
	draw_rect(r, Color(1, 1, 1, 0.12))
	draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(value, 0.0, 1.0), r.size.y)), Color(col, 0.75))
	view.text(self, r.position + Vector2(6, r.size.y - 4.5), label, 13)
