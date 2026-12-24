extends Control
## Flugansicht: Nahansicht mit Zoom und bewegliche Karte. Die Instrumente zeichnet hud.gd.

const Parts = preload("res://scripts/parts.gd")
const Ship = preload("res://scripts/ship.gd")
const Bodies = preload("res://scripts/bodies.gd")
const Campaign = preload("res://scripts/campaign.gd")
const Mission = preload("res://scripts/mission.gd")
const Controls = preload("res://scripts/controls.gd")
const Telemetry = preload("res://scripts/telemetry.gd")
const Art = preload("res://scripts/art.gd")
const Style = preload("res://scripts/style.gd")
const Widgets = preload("res://scripts/widgets.gd")
const Hud = preload("res://scripts/hud.gd")
const Messages = preload("res://scripts/messages.gd")
const World = preload("res://scripts/world.gd")
const Tex = preload("res://scripts/textures.gd")
const Craft = preload("res://scripts/craft.gd")
const Effects = preload("res://scripts/effects.gd")

const Station = preload("res://scripts/projects/station.gd")

const TEXT := Style.TEXT
const GOOD := Style.GOOD
const BAD := Style.BAD
const GOLD := Style.GOLD
const TARGET := Style.TARGET

const SPACE_TYPES := ["space", "orbit", "sat", "net", "dock", "rescue", "salvage", "soi", "land"]

var view
var hud := Hud.new()
var world := World.new()
var effects := Effects.new()
var panel := Control.new()          # Lage der Anzeigen über der Welt, von player_view eingehängt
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
var enlarge := 0.0                  # 1 = im Landeanflug wird eine winzige Rakete größer gezeichnet


func _ready() -> void:
	hud.flight = self
	hud.view = view
	hud.ci = panel
	panel.mouse_filter = MOUSE_FILTER_IGNORE
	panel.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	panel.draw.connect(func() -> void:
		if visible and view.ship:
			hud.draw())
	effects.flight = self
	effects.view = view
	world.flight = self
	world.view = view
	world.setup()
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func begin() -> void:
	effects.begin()
	panel.modulate.a = 1.0
	_shake(Vector2.ZERO)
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
	enlarge = 0.0
	hud.begin()
	world.begin()


func _process(delta: float) -> void:
	if not visible or view.ship == null:
		return
	if view.active:
		_fly(delta)
	if visible:
		_move_dropped(delta)
		_move_camera(delta)
		effects.step(delta)
		_shake(effects.shake())
		if effects.landed >= 0.0:
			panel.modulate.a = move_toward(panel.modulate.a, 0.0, delta * 2.5)
		hud.step(delta)
		world.step(delta)
		queue_redraw()
		panel.queue_redraw()


## Beim Wackeln bewegt sich nur die Welt. Sie wird dabei etwas größer, damit am Rand keine Lücke entsteht.
func _shake(by: Vector2) -> void:
	if by == Vector2.ZERO and position == Vector2.ZERO:
		return
	pivot_offset = size * 0.5
	scale = Vector2.ONE * (1.0 + 2.2 * maxf(absf(by.x), absf(by.y)) / size.x)
	position = by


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
	if view.pressed("ok") and ship.docking == null:
		ship.next_stage()
	ship.strafe = view.held("hold")
	if ship.docking != null and view.pressed("sas"):
		if ship.computer_level() >= 2:
			ship.docking.follow = not ship.docking.follow
			view.sound("click")
		else:
			view.toast("Mitdrehen kann erst der Flugcomputer Stufe 2", 5.0, Messages.ANTWORT)
	elif view.pressed("sas"):
		if ship.has_computer():
			ship.cycle_sas()
		else:
			view.toast("Lagehilfe: Flugcomputer im Labor freischalten", 5.0, Messages.ANTWORT)
	if view.pressed("target") and ship.docking == null:
		var ids: Array = ship.targets
		ship.target = ids[(ids.find(ship.target) + 1) % ids.size()]
		view.toast("Ziel: " + Ship.TARGETS[ship.target]["name"], 5.0, Messages.ANTWORT)
	if view.pressed("payload") and ship.docking == null:
		if view.simulation:
			view.toast("Im Simulator bleibt der Satellit an Bord", 5.0, Messages.ANTWORT)
		else:
			view.toast(view.mission.release_satellite(ship))
			view.used_items = view.used_items.filter(func(id: String) -> bool: return view.prog.items.has(id))
			view.sound("stage")
	if view.pressed("skip") and ship.docking == null:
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
	if view.pressed("map") and ship.docking == null:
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
			"soi": view.toast("Im Einflussbereich: " + Bodies.LIST[ship.body]["name"])
			"dock_station":
				view.toast("Fracht übergeben!" if view.simulation else view.camp.deliver(view.player), 7.0)
				view.sound("buy")
			"docking":
				show_map = false
				view.toast("Das Modul sitzt jetzt auf der Nase. Bringt es an seinen Platz!", 7.0, Messages.ANTWORT)
				view.sound("stage")
			"dock_bump":
				view.sound("click")
				Controls.rumble(view.player, 0.5, 0.7, 0.2)
			"dock_again": view.toast("Zu weit abgetrieben. Neuer Anflug.", 5.0, Messages.ANTWORT)
			"no_berth": view.toast("Für dieses Modul ist gerade kein Weg zur Station frei", 7.0)
			"dock_module":
				view.toast("Angedockt! (Übung, zählt nicht)" if view.simulation else view.camp.dock_module(view.player, ship.flags["dock_module"], ship.now(), ship.flags["dock_turn"]), 7.0)
				view.sound("win")
				Controls.rumble(view.player, 0.6, 0.9, 0.4)
			"refuel":
				view.toast("Station: aufgetankt, jetzt %d m/s Δv" % int(ship.delta_v()), 6.0)
				view.sound("buy")
			"pick_wrack":
				view.toast("Bergungsgut an Bord (0,6 t). Jetzt heil zur Erde!", 7.0)
				view.sound("buy")
			"pick_notruf":
				view.toast("Gestrandeter an Bord! Jetzt sicher zur Erde.", 7.0)
				view.sound("buy")
			"taken_notruf":
				view.toast("Spieler %d hat den Gestrandeten schon an Bord" % (2 - view.player), 7.0)
				view.sound("click")
			"life":
				view.toast("ZWEITES LEBEN! Gerade noch mal gut gegangen.", 7.0)
				view.sound("buy")
				effects.save_life()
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
	predict_timer -= delta
	if predict_timer <= 0.0:
		predict_timer = 0.25
		ship.predict()
		if Bodies.is_home(ship.body) and ship.altitude() < 80000.0 and spot_targets().size() > 0:
			forecast = ship.landing_forecast()
			view.mission.landing = forecast
	if ship.outcome in ["crash", "moon"]:
		show_map = false
	if ship.outcome == "moon":
		view.sound("stage")
	if ship.outcome == "crash":
		effects.explode()
		view.sound("boom")
		Controls.rumble(view.player, 1.0, 1.0, 0.6)


## Bodenziele aus Aufträgen: [Position, Farbe]
func spot_targets() -> Array:
	var out: Array = []
	if view.simulation:
		return out
	for c in view.camp.open_contracts():
		if c["type"] == "spot":
			out.append([c["pos"], GOLD])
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


## Abgeworfene Stufen fallen frei weiter.
func _move_dropped(delta: float) -> void:
	var ship: Ship = view.ship
	if ship.skip_left > 0.0 or ship.hold_warp or ship.finishing:
		ship.dropped.clear()
	for d in ship.dropped:
		var r := sqrt(d["x"] * d["x"] + d["y"] * d["y"])
		var g: float = -Bodies.mu(ship.body) / (r * r * r)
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
		effects.draw_landing()


func close_scale(height: float) -> float:
	return clampf(200.0 / maxf(height, 1.0), 9.0, 42.0) * zoom


const FREE_TOP := 200.0             # darüber liegen die Felder der Anzeige
const DOCK_VIEW := 100.0             # Meter, ab hier kommt das Ziel mit ins Bild
const DOCK_SIZE := {"station": 18.0, "wrack": 8.0, "notruf": 4.0}  # halbe Größe in Metern
const MIN_ROCKET := 46.0             # so hoch bleibt die Rakete im Landeanflug mindestens, in Pixeln
const MIN_CHUTE := 96.0              # dasselbe am Fallschirm, samt Schirm
const FREE_BOTTOM := 100.0          # so viel Platz brauchen Ansagen am unteren Rand


## Wohin die Kamera will: [Pixel je Meter, Bildhöhe der Raketenmitte].
## Am Fallschirm passt der ganze Schirm ins Bild, unter 450 m im Sinkflug zunehmend auch der Boden.
func _aim(ship: Ship) -> Array:
	if ship.docking != null:
		return _aim_docking(ship)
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
		# Platz für die vergrößerte Rakete, sie wächst von ihrem Fuß aus nach oben
		var least := MIN_CHUTE if chute else MIN_ROCKET
		if (above + half) * near < least:
			near = minf(near, (room - least) / maxf(alt, 1.0))
			above = least / near - half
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
	enlarge = lerpf(enlarge, 1.0 if landing else 0.0, k)
	cam_scale = exp(lerpf(log(cam_scale), log(goal[0]), k))
	cam_y = lerpf(cam_y, goal[1], k)


## Nahansicht: "oben" ist immer weg vom Himmelskörper.
func _draw_close() -> void:
	var ship: Ship = view.ship
	if cam_scale <= 0.0:
		_move_camera(0.0)
		world.step(0.0)
	var c := Vector2(size.x * 0.5, cam_y)
	var up := ship.up_angle()
	var ux := cos(up)
	var uy := sin(up)
	var air := ship.air()
	var body := ship.body
	var alt := ship.altitude()
	var height := Parts.total_height(ship.segs)
	var s := cam_scale
	var camx := ship.x + cos(ship.ang) * height * 0.5
	var camy := ship.y + sin(ship.ang) * height * 0.5
	if ship.docking != null:
		var mid := _dock_mid(ship)
		var st := Ship.target_state("station", ship.now())
		camx = st[0] + mid.x
		camy = st[1] + mid.y
	var camr := sqrt(camx * camx + camy * camy)
	var big_r: float = Bodies.radius(body)
	var arc_pos := (PI / 2.0 - up) * big_r
	var top := c.y + (camr - big_r) * s
	world.draw_back(ship, c, top, s)
	if air > 0.02 and ship.speed() > 25.0:
		_draw_wind(up, air)
	world.draw_ground(ship, c, camr, top, s)
	world.draw_rain()
	if Bodies.is_home(body) and alt < 60000.0:
		_draw_spots(c, top, arc_pos, s)

	var cam := [camx, camy, ux, uy, s, c]
	effects.draw_back(cam)
	for d in ship.dropped:
		var h := Parts.seg_height(d["seg"]) * 0.5
		var pos := _to_screen(d["x"] + cos(d["ang"]) * h, d["y"] + sin(d["ang"]) * h, camx, camy, ux, uy, s, c)
		Art.rocket(self, pos, -angle_difference(up, d["ang"]), s, [d["seg"]], 0.0, 0.0, view.color)

	if Bodies.is_home(ship.body):
		for id in ship.targets.slice(1):
			var rel := ship.target_relative(id)
			if rel[4] * s < size.y and (id != "notruf" or view.camp.claimed_by("notruf") < 0):
				_draw_target_craft(id, _to_screen(ship.x + rel[0], ship.y + rel[1], camx, camy, ux, uy, s, c), s)

	for o in view.prog.sat_orbits:
		if int(o[0]) == ship.body:
			var st := _sat_state(o)
			if Vector2(st[0] - ship.x, st[1] - ship.y).length() * s < size.y:
				Craft.draw(self, "satellit", _to_screen(st[0], st[1], camx, camy, ux, uy, s, c), maxf(s, 0.8), Style.PLAYERS[int(o[4])])

	var least := MIN_ROCKET / height if ship.chute_open <= 0.0 else MIN_CHUTE / (height + Art.chute_height(ship.segs[0]))
	var big := lerpf(1.0, maxf(1.0, least / s), enlarge)
	if ship.docking != null:
		_draw_docking(ship, cam)
	elif ship.outcome != "crash":
		var flame := maxf(0.3, ship.throttle) if ship.thrust_now > 0.0 and ship.outcome == "" else 0.0
		var rot := -angle_difference(up, ship.ang)
		var nose := Vector2.from_angle(rot - PI / 2.0)
		# Winzig im Landeanflug: größer zeichnen, der Fuß bleibt genau an seinem Ort
		var rs := s * big
		var rc := c + nose * height * 0.5 * (rs - s)
		world.draw_shadow(ship, c.x, top, Art.half_width(ship.segs) * rs)
		var course := -angle_difference(up, atan2(ship.vy, ship.vx)) - PI / 2.0
		var lean := absf(sin(course - rot + PI / 2.0))
		var long := lerpf(height * 0.5, Art.half_width(ship.segs), lean) * rs
		var wide := lerpf(Art.half_width(ship.segs), height * 0.5, lean) * rs
		if ship.outcome == "":
			world.draw_heat(ship, rc, course, long, wide)
		# Umriss: dunkel vor hellem Himmel, hell im All
		Art.outline(self, rc, rot, rs, ship.segs, ship.chute_open, Style.BACK.lerp(Style.DIM, 1.0 - smoothstep(0.02, 0.06, air)))
		Art.rocket(self, rc, rot, rs, ship.segs, flame, ship.chute_open, view.color)
		if ship.outcome == "":
			world.draw_bow(ship, rc, course, long, wide)
		if height * rs < 24.0 and ship.chute_open <= 0.0:
			Widgets.player_sign(self, rc, 20.0, view.player, false)
		else:
			Widgets.player_sign(self, rc - Vector2.from_angle(rot) * (Art.half_width(ship.segs) * rs + 20.0), 7.0, view.player)
	if ship.outcome == "moon":
		effects.draw_flag(c.x + maxf(5.0, Art.half_width(ship.segs) + 2.0) * s, top, s)
	effects.draw_front(cam, big)

	if ship.docking != null:
		return
	if ship.outcome == "" and ship.speed() > 2.0:
		_arrow(c, -angle_difference(up, atan2(ship.vy, ship.vx)) - PI / 2.0, 150.0, GOOD, "")
	if ship.outcome == "" and ship.target != "mond" and Bodies.is_home(ship.body):
		var rel := ship.target_relative(ship.target)
		if framed:
			# Ziel im Bild: Abstand direkt darunter statt Pfeil
			var at := _to_screen(ship.x + rel[0], ship.y + rel[1], camx, camy, ux, uy, s, c)
			var label: String = view.dist(rel[4])
			Widgets.plate(self, at + Vector2(-Widgets.text_width(label, Style.SMALL) * 0.5 - 6.0, DOCK_SIZE[ship.target] * 0.4 * s + 4.0), label, TARGET)
		elif rel[4] < 300000.0 and not ship.grounded:
			_arrow(c, -angle_difference(up, atan2(rel[1], rel[0])) - PI / 2.0, 185.0, TARGET, view.dist(rel[4]))


# --- Andocken von Hand --------------------------------------------------------------------

## Mitte des Bildes beim Andocken, vom Kern der Station aus: zwischen Schiff und Andockplatz.
func _dock_mid(ship: Ship) -> Vector2:
	return (Vector2(ship.docking.x, ship.docking.y) + ship.docking.port_now()) * 0.5


## Schiff und Andockplatz bleiben zusammen im Bild, je näher, desto größer.
func _aim_docking(ship: Ship) -> Array:
	var d: Ship.Docking = ship.docking
	var gap := (Vector2(d.x, d.y) - d.port_now()).rotated(PI / 2.0 - ship.dock_up).abs() * 0.5 + Vector2.ONE * (d.length * 0.5 + 4.0)
	var low := maxf(hud.bottom_y - 8.0, FREE_TOP + 160.0)
	framed = true
	return [minf(22.0, minf((size.x * 0.5 - 14.0) / gap.x, (low - FREE_TOP) * 0.5 / gap.y)) * landing_zoom, (FREE_TOP + low) * 0.5]


## Andockplatz, Hilfslinien und das Schiff mit dem Modul auf der Nase.
func _draw_docking(ship: Ship, cam: Array) -> void:
	var d: Ship.Docking = ship.docking
	var here := Ship.target_state("station", ship.now())
	var on := func(p: Vector2) -> Vector2: return _to_screen(here[0] + p.x, here[1] + p.y, cam[0], cam[1], cam[2], cam[3], cam[4], cam[5])
	var s: float = cam[4]
	var r := d.reading()
	var out := d.normal.rotated(d.turn)
	var side := out.orthogonal()
	var port := d.port_now()
	var fits: bool = absf(r["off"]) < 0.8 and absf(r["tilt"]) < Ship.Docking.ANGLE
	var tone := GOOD if fits else TARGET
	# Platz des Moduls als Rahmen, davor die Einflugschneise
	var half := Station.CELL * 0.5
	var frame := [port + side * half, port + side * half + out * Station.CELL, port - side * half + out * Station.CELL, port - side * half]
	for k in 4:
		draw_dashed_line(on.call(frame[k]), on.call(frame[(k + 1) % 4]), Color(tone, 0.9), 2.0, 6.0)
	for k in [-1.0, 1.0]:
		draw_dashed_line(on.call(port + out * Station.CELL + side * k * 1.2), on.call(port + out * 34.0 + side * k * 1.2), Color(tone, 0.45), 1.5, 8.0)
	var guide: bool = ship.computer_level() >= 3 or view.pilot == "bo"
	if guide and ship.outcome == "":
		var points := best_line(d)
		for k in points.size() - 1:
			draw_dashed_line(on.call(points[k]), on.call(points[k + 1]), GOLD, 2.0, 5.0)
		# Wohin das Schiff in den nächsten Sekunden treibt
		for k in range(1, 9):
			draw_circle(on.call(Vector2(d.x, d.y) + Vector2(d.vx, d.vy) * k * 1.5), 2.2, Color(TEXT, 0.8 - 0.07 * k))
	if ship.outcome == "crash":
		return
	var mid := Vector2(d.x, d.y)
	var nose := Vector2.from_angle(d.ang)
	var rot: float = -angle_difference(ship.dock_up, d.ang)
	var segs := Art.without_module(ship.segs)
	var body := on.call(mid - nose * Station.CELL * 0.5) as Vector2
	Art.outline(self, body, rot, s, segs, 0.0, Style.DIM)
	Art.rocket(self, body, rot, s, segs, 0.0, 0.0, view.color)
	_draw_jets(ship, on, s)
	# Das Modul liegt so, wie es nachher an der Station sitzt
	var m: Dictionary = view.camp.team.station.find(d.uid)
	if not m.is_empty():
		var tilt := rot + angle_difference(Vector2(d.normal.x, -d.normal.y).angle(), PI / 2.0)
		draw_set_transform(on.call(mid + nose * (d.length - Station.CELL) * 0.5), tilt, Vector2.ONE * s)
		Craft.module(self, m["type"], Craft.PAINT[m["color"]])
		draw_set_transform(Vector2.ZERO)
	var tip: Vector2 = on.call(d.tip())
	draw_circle(tip, 4.0, Style.BACK)
	draw_circle(tip, 2.8, tone)
	Widgets.player_sign(self, on.call(mid - nose * (d.length * 0.5 + 2.0)), 7.0, view.player)
	if r["speed"] > 0.05:
		var way := Vector2(d.vx, d.vy) - Vector2(-d.spin * d.y, d.spin * d.x)
		_arrow(on.call(mid), (on.call(mid + way) - on.call(mid)).angle(), 46.0 + minf(way.length() * 14.0, 60.0), GOOD if r["speed"] <= Ship.Docking.SPEED else BAD, "%.1f m/s" % r["speed"])


## Weg für die Mitte des Schiffs: außen um die Station herum, dann gerade in die Schneise.
static func best_line(d: Ship.Docking) -> Array:
	var out := d.normal.rotated(d.turn)
	var last := d.port_now() + out * d.length * 0.5
	var door := d.port_now() + out * (d.length * 0.5 + 12.0)
	var here := Vector2(d.x, d.y)
	var points: Array = [here]
	if absf((here - d.port_now()).dot(out.orthogonal())) > 1.0:
		var way := angle_difference(here.angle(), door.angle())
		var n := int(absf(way) / 0.5)
		for k in range(1, n + 1):
			points.append(Vector2.from_angle(here.angle() + way * k / (n + 1)) * maxf(lerpf(here.length(), door.length(), float(k) / (n + 1)), 34.0))
		points.append(door)
	points.append(last)
	return points


## Kleine Gasstöße auf der Gegenseite der Schubrichtung.
func _draw_jets(ship: Ship, on: Callable, s: float) -> void:
	if ship.outcome != "":
		return
	var d: Ship.Docking = ship.docking
	var nose := Vector2.from_angle(d.ang)
	var right := nose.orthogonal()
	var mid := Vector2(d.x, d.y)
	var jets: Array = []
	var f := ship.throttle_input
	var q := ship.turn_input
	if absf(f) > 0.1:
		var back := mid - nose * d.length * 0.5 if f > 0.0 else mid + nose * (d.length * 0.5 - Station.CELL)
		for k in [-1.0, 1.0]:
			jets.append([back + right * k * 1.1, -nose * signf(f)])
	if absf(q) > 0.1:
		var a := mid + nose * (d.length * 0.5 - Station.CELL)
		var b := mid - nose * d.length * 0.5
		jets.append([a - right * signf(q) * 1.1, -right * signf(q)])
		jets.append([b - right * signf(q) * 1.1, -right * signf(q)] if ship.strafe else [b + right * signf(q) * 1.1, right * signf(q)])
	for j in jets:
		var from: Vector2 = on.call(j[0])
		var to: Vector2 = on.call(j[0] + j[1] * 2.6)
		var wide := (to - from).orthogonal() * 0.28
		draw_colored_polygon(PackedVector2Array([from, to + wide, to - wide]), Color(1, 1, 1, 0.55))


func _arrow(c: Vector2, a: float, r: float, col: Color, label: String) -> void:
	var dir := Vector2.from_angle(a)
	var tip := c + dir * r
	# dunkler Rand, damit der Pfeil auch vor hellem Himmel und Wolken steht
	draw_line(tip - dir * 25.5, tip, Color(Style.BACK, 0.75), 5.0)
	draw_colored_polygon(PackedVector2Array([tip + dir * 13.0, tip - dir * 2.0 + dir.orthogonal() * 9.5, tip - dir * 2.0 - dir.orthogonal() * 9.5]), Color(Style.BACK, 0.75))
	draw_line(tip - dir * 24.0, tip, col, 2.0)
	draw_colored_polygon(PackedVector2Array([tip + dir * 9.0, tip + dir.orthogonal() * 6.0, tip - dir.orthogonal() * 6.0]), col)
	if label != "":
		var w := Widgets.text_width(label, Style.SMALL) + 12.0
		Widgets.plate(self, tip + dir * (16.0 + w * 0.5) - Vector2(w * 0.5, 11), label, col)


func _draw_target_craft(id: String, pos: Vector2, s: float) -> void:
	var k := maxf(s, 0.8)
	if id == "station":
		var st = view.camp.team.station
		var up: float = view.ship.up_angle()
		Craft.station(self, st.built(), pos, k, -station_turn() + up - PI / 2.0, st.measure(st.built())["dark"])
	else:
		Craft.draw(self, id, pos, k, view.color)


## Lage der Station im Raum zur Weltzeit dieses Fluges, gegen den Uhrzeigersinn.
func station_turn() -> float:
	return view.ship.docking.turn if view.ship.docking != null else view.camp.team.station.angle_at(view.ship.now())


## Fahrtwind macht das Tempo sichtbar, auch wenn man nah an der Rakete ist.
func _draw_wind(up: float, air: float) -> void:
	var ship: Ship = view.ship
	var dir := Vector2.from_angle(-angle_difference(up, atan2(ship.vy, ship.vx)) - PI / 2.0)
	var side := dir.orthogonal()
	# lang, breit und weich auslaufend, damit sie nicht wie Regen aussehen
	var length := clampf(ship.speed() * 0.6, 60.0, 320.0)
	var alpha := clampf(ship.speed() / 550.0, 0.16, 0.65) * pow(air, 0.3) * (1.0 - 0.5 * world.storm)
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	for i in 20:
		var h := absi(hash(i * 77 + 5))
		var along := 650.0 - fposmod(float(h % 1300) + streak * (0.7 + (h >> 10) % 5 * 0.12) * 1.3, 1300.0)
		var pos := size / 2.0 + dir * along + side * (float((h >> 14) % 1000) - 500.0)
		var n := pts.size()
		var wide := 1.5 + (h >> 5) % 3
		for k in 3:
			var at := pos - dir * length * k * 0.5
			pts.append_array([at - side * wide, at, at + side * wide])
			var clear := Color(1, 1, 1, 0)
			cols.append_array([clear, Color(1, 1, 1, alpha) if k == 1 else clear, clear])
		for q in [0, 1, 3, 4]:
			idx.append_array([n + q, n + q + 1, n + q + 4, n + q, n + q + 4, n + q + 3])
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), idx, pts, cols)


## Zielflaggen am Boden. Richtung und Abstand stehen in der Anzeige.
func _draw_spots(c: Vector2, top: float, arc_pos: float, s: float) -> void:
	for t in spot_targets():
		var gx: float = c.x + (t[0] - arc_pos) * s
		if gx > 0.0 and gx < size.x and top < size.y:
			draw_line(Vector2(gx, top + 2.0), Vector2(gx, top - 90.0), Style.BACK, 7.0)
			draw_rect(Rect2(gx - 3.5, top - 93.0, 40, 26), Style.BACK)
			draw_line(Vector2(gx, top), Vector2(gx, top - 90.0), t[1], 3.0)
			draw_rect(Rect2(gx, top - 90.0, 34, 20), t[1])


func _to_screen(px: float, py: float, camx: float, camy: float, ux: float, uy: float, s: float, c: Vector2) -> Vector2:
	var dx := px - camx
	var dy := py - camy
	return c + Vector2(dx * uy - dy * ux, -(dx * ux + dy * uy)) * s


const CONTOUR := Color(Style.SPACE, 0.85)  # hinter Bahnen und Marken der Karte, vor schwarzem Himmel unsichtbar
const MAP_TOP := 160.0              # Platz für die Felder der Anzeige


## Karte. Beim Hineinzoomen wandert der Mittelpunkt vom Himmelskörper zur Rakete.
func _draw_map() -> void:
	var ship: Ship = view.ship
	draw_rect(Rect2(Vector2.ZERO, size), Style.SPACE)
	world.draw_stars(0.0)
	var reach: float = Bodies.radius(ship.body) * 1.4
	for p in (ship.path_earth if Bodies.is_home(ship.body) else ship.path_moon):
		reach = maxf(reach, p.length())
	if Bodies.is_home(ship.body):
		if ship.target != "mond":
			reach = maxf(reach, Ship.TARGETS[ship.target]["r"] * 1.05)
		elif reach > Bodies.dist(Bodies.MOND) * 0.4:
			reach = maxf(reach, Bodies.dist(Bodies.MOND) * 1.05)
	reach = minf(reach, Bodies.dist(Bodies.MOND) * 1.3)
	var room := map_low - map_top
	var want := minf(size.x, room) * 0.46 / reach * map_zoom
	map_scale = exp(lerpf(log(map_scale), log(want), 0.2))
	var s := map_scale
	var follow := smoothstep(1.3, 4.0, map_zoom)
	var focus := Vector2(ship.x, ship.y) * follow + map_pan
	var c := Vector2(size.x * 0.5, map_top + room * 0.5) + Vector2(-focus.x, focus.y) * s

	if Bodies.is_home(ship.body):
		# Lufthülle bis zur Grenze zum Weltraum, nach innen dichter
		_air_ring(c, s)
		_ring(c, (Bodies.radius(Bodies.ERDE) + Bodies.atmo(Bodies.ERDE)) * s, Color(Style.AIR_GLOW, 0.3))
		world.disc(c, Bodies.radius(Bodies.ERDE) * s, Tex.earth())
		var moon := Ship.moon_state(ship.now())
		_ring(c, Bodies.dist(Bodies.MOND) * s, Color(1, 1, 1, 0.15))
		var mp := c + Vector2(moon[0], -moon[1]) * s
		world.disc(mp, maxf(Bodies.radius(Bodies.MOND) * s, 3.0), Tex.moon())
		_ring(mp, Bodies.soi(Bodies.MOND) * s, Color(1, 1, 1, 0.2))
		_draw_contract_rings(c, s)
		_draw_sats(c, s)
		for id in ship.targets.slice(1):
			var st := Ship.target_state(id, ship.now())
			var chosen: bool = ship.target == id
			var name: String = Ship.TARGETS[id]["name"]
			var holder: int = view.camp.claimed_by(id)
			if holder >= 0:
				name += ", an Bord bei Spieler %d" % (holder + 1)
			_ring(c, Ship.TARGETS[id]["r"] * s, Color(TARGET, 0.45 if chosen else 0.12), chosen)
			var tp := c + Vector2(st[0], -st[1]) * s
			draw_rect(Rect2(tp - Vector2(6, 6), Vector2(12, 12)), CONTOUR)
			draw_rect(Rect2(tp - Vector2(4, 4), Vector2(8, 8)), Color(TARGET, 1.0 if chosen else 0.5))
			if chosen or map_zoom > 1.5:
				Widgets.plate(self, tp + Vector2(10, -11), name, TARGET)
		_path(ship.path_earth, c, s, view.color, true)
		var window := ship.window_time() if ship.computer_level() >= 2 else INF
		if window < INF:
			var o := ship.orbit()
			var r1: float = (o[0] + o[1]) * 0.5 + Bodies.radius(Bodies.ERDE)
			var a := atan2(ship.y, ship.x) - sqrt(Bodies.mu(Bodies.ERDE) / (r1 * r1 * r1)) * window
			var bp := c + Vector2(cos(a), -sin(a)) * r1 * s
			draw_arc(bp, 7.0, 0, TAU, 24, CONTOUR, 6.5)
			draw_arc(bp, 7.0, 0, TAU, 24, TEXT, 2.5)
			Widgets.plate(self, bp + Vector2(12, -11), "hier zünden")
		if not ship.encounter.is_empty():
			var ep := c + Vector2(ship.encounter[0], -ship.encounter[1]) * s
			_circle(ep, maxf(Bodies.radius(Bodies.MOND) * s, 3.0), Color(1, 1, 1, 0.35))
			_ring(ep, Bodies.soi(Bodies.MOND) * s, GOOD, true)
			_path(ship.path_moon, ep, s, GOOD)
	else:
		world.disc(c, Bodies.radius(Bodies.MOND) * s, Tex.moon())
		_draw_contract_rings(c, s)
		_draw_sats(c, s)
		_path(ship.path_moon, c, s, view.color, true)

	var pos := c + Vector2(ship.x, -ship.y) * s
	var dir := Vector2(cos(ship.ang), -sin(ship.ang))
	draw_line(pos, pos + dir * 22.0, CONTOUR, 6.5)
	draw_line(pos, pos + dir * 20.0, TEXT, 2.5)
	Widgets.player_sign(self, pos, 8.0, view.player, true, TEXT)


## Satelliten des Teams, jeder an seinem Ort zur Weltzeit dieses Fluges und in der Farbe dessen, der ihn ausgesetzt hat.
func _draw_sats(c: Vector2, s: float) -> void:
	for o in view.prog.sat_orbits:
		if int(o[0]) != view.ship.body:
			continue
		var col: Color = Style.PLAYERS[int(o[4])]
		_ring(c, (Bodies.radius(view.ship.body) + o[1]) * s, Color(col, 0.22))
		var st := _sat_state(o)
		var at := c + Vector2(st[0], -st[1]) * s
		draw_rect(Rect2(at - Vector2(7.0, 2.5), Vector2(14, 5)), CONTOUR)
		draw_rect(Rect2(at - Vector2(6.0, 1.5), Vector2(12, 3)), Color(col, 0.75))
		draw_rect(Rect2(at - Vector2(2.5, 2.5), Vector2(5, 5)), TEXT)


func _sat_state(o: Array) -> Array:
	return Ship.circle_state(int(o[0]), Bodies.radius(int(o[0])) + o[1], o[3], view.ship.now())


## Zielbahnen angehefteter Satellitenaufträge.
func _draw_contract_rings(c: Vector2, s: float) -> void:
	for id in view.prog.pins:
		var k: Dictionary = view.camp.find(id)
		if k.is_empty() or k["type"] != "sat" or not view.camp.is_open(k) or k["body"] != view.ship.body:
			continue
		for h in [k["lo"], k["hi"]]:
			_ring(c, (Bodies.radius(view.ship.body) + h) * s, Color(GOLD, 0.5), true)


## Weicher Verlauf vom Weltraum bis zum Boden, stark vergrößert nur der sichtbare Bogen.
func _air_ring(c: Vector2, s: float) -> void:
	const STEPS := 6
	var a := (size / 2.0 - c).angle()
	var span := minf(size.length() * 1.5 / (Bodies.radius(Bodies.ERDE) * s), PI)
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	for i in 97:
		var dir := Vector2.from_angle(a + span * (i / 48.0 - 1.0))
		for k in STEPS + 1:
			var deep := float(k) / STEPS
			pts.append(c + dir * (Bodies.radius(Bodies.ERDE) + Bodies.atmo(Bodies.ERDE) * (1.0 - deep)) * s)
			cols.append(Color(Style.SKY, 1.0 - pow(0.955, 12.0 * deep)))
			if i > 0 and k > 0:
				var n := i * (STEPS + 1) + k
				idx.append_array([n - STEPS - 2, n - STEPS - 1, n, n - STEPS - 2, n, n - 1])
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), idx, pts, cols)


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


## back = mit dunkler Kontur, damit die Bahn auch vor Erde und Mond zu sehen ist.
func _ring(pos: Vector2, r: float, col: Color, back := false) -> void:
	if r < 4000.0:
		if back:
			draw_arc(pos, r, 0, TAU, 128, CONTOUR, 4.0)
		draw_arc(pos, r, 0, TAU, 128, col, 1.0)
		return
	var a := (size / 2.0 - pos).angle()
	var span := minf(size.length() * 1.5 / r, PI)
	if back:
		draw_arc(pos, r, a - span, a + span, 48, CONTOUR, 4.0)
	draw_arc(pos, r, a - span, a + span, 48, col, 1.0)


## own = eigene Bahn: trägt in der Mitte das Zeichen des Spielers.
func _path(path: PackedVector2Array, origin: Vector2, s: float, col: Color, own := false) -> void:
	if path.size() < 2:
		return
	var pts := PackedVector2Array()
	for p in path:
		pts.append(origin + Vector2(p.x, -p.y) * s)
	draw_polyline(pts, CONTOUR, 5.5)
	draw_polyline(pts, col, 2.0)
	if own and pts.size() > 8:
		Widgets.player_sign(self, pts[int(pts.size() / 2.0)], 5.0, view.player)


## Angeheftete Aufträge, sonst die ersten passenden vom Brett. Im All zuerst die, die man dort erfüllt.
func tracked() -> Array:
	var open: Array = view.camp.open_contracts()
	var pinned := open.filter(func(c: Dictionary) -> bool: return c["id"] in view.prog.pins)
	if not pinned.is_empty():
		return pinned
	open = open.filter(func(c: Dictionary) -> bool: return c["id"] != "moon")
	var space: bool = not view.ship.in_atmosphere() or not Bodies.has_air(view.ship.body)
	open.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var away: bool = a["type"] in SPACE_TYPES
		if space and away != (b["type"] in SPACE_TYPES):
			return away
		return a["expires"] > b["expires"] if a["expires"] != b["expires"] else a["money"] < b["money"])
	return open.slice(0, 4)
