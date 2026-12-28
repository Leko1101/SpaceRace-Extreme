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
const Scenes = preload("res://scripts/scenes/index.gd")

const TEXT := Style.TEXT
const GOOD := Style.GOOD
const BAD := Style.BAD
const GOLD := Style.GOLD
const TARGET := Style.TARGET

## Diese Aufträge erfüllt man im All. Eine neue Art sagt es selbst mit "space": true im Auftrag.
const SPACE_TYPES := ["space", "orbit", "sat", "net", "dock", "rescue", "salvage", "soi", "land"]

var view
var hud := Hud.new()
var world := World.new()
var effects := Effects.new()
var scenes := Scenes.fresh(self)     # die Orte, siehe scenes/scene.gd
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
var map_reach := 140000.0           # so weit reicht die Karte bei map_zoom 1, vom Himmelskörper aus
var map_body := 0                   # von diesem Körper aus galt map_focus im letzten Bild
var map_focus := Vector2.ZERO       # Mitte der Karte ohne map_pan
var map_ship := Vector2.ZERO        # hier steht das eigene Schiff auf dem Schirm
var map_names := {}                 # Körper -> Feld seines Namens im letzten Bild
var map_marks := {}                 # Marke -> [Ort, Feld ihrer Beschriftung oder null, Text], für weite Ziele
var map_taken: Array[Rect2] = []    # hier steht in diesem Bild schon etwas
var map_slip := Vector2.ZERO        # springt die Mitte beim Wechsel des Körpers, gleitet sie um so viel nach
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
	map_body = view.ship.body
	map_slip = Vector2.ZERO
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
	for sc in scenes:
		sc.begin()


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
		for sc in scenes:
			sc.step(view.ship, delta)
		queue_redraw()
		panel.queue_redraw()


## Beim Wackeln bewegt sich nur die Welt. Sie wird dabei etwas größer, damit am Rand keine Lücke entsteht.
func _shake(by: Vector2) -> void:
	if by == Vector2.ZERO and position == Vector2.ZERO:
		return
	pivot_offset = size * 0.5
	scale = Vector2.ONE * (1.0 + 2.2 * maxf(absf(by.x), absf(by.y)) / size.x)
	position = by


## Der Ort, dem das Bild gerade gehört, oder null.
func stage() -> Scenes.Scene:
	for sc in scenes:
		if sc.owns(view.ship):
			return sc
	return null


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
	var free := true                    # false: ein Ort hat eigene Tasten
	for sc in scenes:
		free = not sc.input(ship) and free
	if view.pressed("ok") and free:
		ship.next_stage()
	ship.strafe = view.held("hold")
	_give_way(ship)
	if view.pressed("sas") and autopilot_takes(ship):
		_toggle_autopilot(ship)
	elif view.pressed("sas") and free:
		if ship.may_hold():
			ship.cycle_sas()
		else:
			view.toast("Lagehilfe: Flugcomputer im Labor freischalten", 5.0, Messages.ANTWORT)
	if view.pressed("target") and free and ship.pilot != null:
		ship.pilot.cycle(ship)
		var plain: bool = ship.body in [Bodies.ERDE, Bodies.MOND] and not ship.pilot.knows(ship) and not Ship.TARGETS.get(ship.pilot.goal, {}).has("body")
		view.toast("Ziel: " + ship.pilot.goal_name(ship) + (". Den Weg plant erst Flugcomputer 2" if plain else ""), 5.0, Messages.ANTWORT)
	elif view.pressed("target") and free:
		var ids: Array = ship.targets
		ship.target = ids[(ids.find(ship.target) + 1) % ids.size()]
		view.toast("Ziel: " + Ship.TARGETS[ship.target]["name"], 5.0, Messages.ANTWORT)
	if view.pressed("payload") and free:
		if view.simulation:
			view.toast("Im Simulator bleibt der Satellit an Bord", 5.0, Messages.ANTWORT)
		else:
			view.toast(view.mission.release_satellite(ship))
			view.used_items = view.used_items.filter(func(id: String) -> bool: return view.prog.items.has(id))
			view.sound("stage")
	if view.pressed("skip") and free:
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
	if view.pressed("map") and free:
		show_map = not show_map
		map_pan = Vector2.ZERO
	abort_hold = abort_hold + delta if view.held("abort") else 0.0
	if abort_hold > 1.0:
		ship.outcome = "abort"
		for sc in scenes:
			if sc.leave(ship) != "":
				ship.outcome = sc.leave(ship)
		view.finish_flight()
		return

	if view.pressed("thr_up") and ship.throttle >= 0.99 and ship.fire_afterburner():
		view.toast("NACHBRENNER!", 2.0, Messages.ANTWORT)
		view.sound("boom")
		Controls.rumble(view.player, 0.8, 1.0, 0.5)
	if ship.pilot != null:
		ship.pilot.look_ahead(ship)
	ship.update(minf(delta, 0.05))
	streak = fmod(streak + ship.speed() * delta * 7.0, 100000.0)
	for e in ship.events:
		if scenes.any(func(sc: Scenes.Scene) -> bool: return sc.event(ship, e)):
			continue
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


## Greift jemand selbst zum Steuer, gibt der Autopilot es sofort her.
func _give_way(ship: Ship) -> void:
	if ship.pilot == null or not ship.pilot.engaged or ship.grounded and ship.at_home():
		return
	if absf(ship.turn_input) > 0.4 or absf(ship.throttle_input) > 0.4:
		ship.pilot.release(ship)
		view.toast("Autopilot aus, ihr steuert selbst. %s schaltet ihn wieder ein" % view.labels()["sas"], 5.0, Messages.ANTWORT)
		view.sound("click")


## In der Stufe Autopilot schaltet die Taste der Lagehilfe ihn ein und aus, auch beim Andocken.
func autopilot_takes(ship: Ship) -> bool:
	return ship.pilot != null and ship.pilot.mode == ship.pilot.AUTO and ship.pilot.knows(ship)


func _toggle_autopilot(ship: Ship) -> void:
	ship.pilot.toggle(ship)
	view.toast("Autopilot an: " + ship.pilot.goal_name(ship) if ship.pilot.engaged else "Autopilot aus, ihr steuert selbst", 5.0, Messages.ANTWORT)
	view.sound("click")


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
		_map_zoom_by(exp(z * (1.8 if map_zoom > 0.3 else 3.2) * delta))      # der weite Weg zur Sonne geht schneller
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


## Die Karte reicht von einer Station bis zur Bahn des Mars. Um die Sonne ist bei CLOSE Schluss, dort sind die Zahlen zu groß für mehr.
func _map_zoom_by(f: float) -> void:
	map_zoom = clampf(map_zoom * f, minf(0.3, map_reach / WIDE), 400.0 if view.ship.body != Bodies.SONNE else map_reach / CLOSE)


## Maus für Spieler 1: Rad zoomt, Ziehen verschiebt die Karte.
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		var f := 1.0
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			f = 1.15
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			f = 1.0 / 1.15
		if show_map:
			_map_zoom_by(f)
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
const MIN_ROCKET := 46.0             # so hoch bleibt die Rakete im Landeanflug mindestens, in Pixeln
const MIN_CHUTE := 96.0              # dasselbe am Fallschirm, samt Schirm
const FREE_BOTTOM := 100.0          # so viel Platz brauchen Ansagen am unteren Rand


## Wohin die Kamera will: [Pixel je Meter, Bildhöhe der Raketenmitte].
## Am Fallschirm passt der ganze Schirm ins Bild, unter 450 m im Sinkflug zunehmend auch der Boden.
func _aim(ship: Ship) -> Array:
	for sc in scenes:
		var own := sc.aim(ship)
		if not own.is_empty():
			return own
	var half := Parts.total_height(ship.segs) * 0.5
	var free := close_scale(half * 2.0)
	var y := size.y * 0.5 + 30.0
	var alt := maxf(ship.clearance(), 0.0)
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


## Halbe Größe eines Anflugziels in Metern.
func target_size(id: String) -> float:
	for sc in scenes:
		if sc.size(id) > 0.0:
			return sc.size(id)
	return 4.0 if id == "notruf" else 8.0


## Größter Maßstab, bei dem Rakete und Ziel zwischen den Feldern Platz haben. Blendet mit der Nähe ein.
func _dock_scale(gap: Vector2, free: float, y: float, half: float) -> float:
	var reach := target_size(view.ship.target)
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
	var own := stage()
	if own != null:
		var mid := own.center(ship)
		camx = mid[0]
		camy = mid[1]
	var camr := sqrt(camx * camx + camy * camy)
	var big_r: float = Bodies.radius(body)
	var arc_pos := (PI / 2.0 - up) * big_r
	var top := c.y + (camr - big_r) * s
	world.draw_back(ship, c, top, s)
	if air > 0.02 and ship.speed() > 25.0:
		_draw_wind(up, air)
	var cam := [camx, camy, ux, uy, s, c]
	world.draw_ground(ship, c, camr, top, s)
	world.draw_rain()
	if Bodies.is_home(body) and alt < 60000.0:
		_draw_spots(c, top, arc_pos, s)

	for sc in scenes:
		sc.draw_back(ship, cam)
	effects.draw_back(cam)
	for d in ship.dropped:
		var h := Parts.seg_height(d["seg"]) * 0.5
		var pos := _to_screen(d["x"] + cos(d["ang"]) * h, d["y"] + sin(d["ang"]) * h, camx, camy, ux, uy, s, c)
		Art.rocket(self, pos, -angle_difference(up, d["ang"]), s, [d["seg"]], 0.0, 0.0, view.color)

	for id in ship.targets.slice(1):
		if Ship.target_body(id) != ship.body:
			continue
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
	var floor_y := top - ship.ground_level() * s      # Bildhöhe des Bodens unter der Rakete, auch über Gelände
	if own != null:
		own.draw_ship(ship, cam)
	elif ship.outcome != "crash":
		var flame := maxf(0.3, ship.throttle) if ship.thrust_now > 0.0 and ship.outcome == "" else 0.0
		var rot := -angle_difference(up, ship.ang)
		var nose := Vector2.from_angle(rot - PI / 2.0)
		# Winzig im Landeanflug: größer zeichnen, der Fuß bleibt genau an seinem Ort
		var rs := s * big
		var rc := c + nose * height * 0.5 * (rs - s)
		world.draw_shadow(ship, c.x, floor_y, Art.half_width(ship.segs) * rs)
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
		effects.draw_flag(c.x + maxf(5.0, Art.half_width(ship.segs) + 2.0) * s, floor_y, s)
	effects.draw_front(cam, big)
	for sc in scenes:
		sc.draw_front(ship, cam)

	if own != null:
		return
	if ship.outcome == "" and ship.speed() > 2.0:
		_arrow(c, -angle_difference(up, atan2(ship.vy, ship.vx)) - PI / 2.0, 150.0, GOOD, "")
	if ship.outcome == "" and ship.pilot != null and ship.pilot.points(ship):
		_arrow(c, -angle_difference(up, ship.pilot.aim) - PI / 2.0, 120.0, GOLD, "Nase")
	if ship.outcome == "" and ship.target != "mond" and ship.at_target_body():
		var rel := ship.target_relative(ship.target)
		if framed:
			# Ziel im Bild: Abstand direkt darunter statt Pfeil
			var at := _to_screen(ship.x + rel[0], ship.y + rel[1], camx, camy, ux, uy, s, c)
			var label: String = view.dist(rel[4])
			Widgets.plate(self, at + Vector2(-Widgets.text_width(label, Style.SMALL) * 0.5 - 6.0, target_size(ship.target) * 0.4 * s + 4.0), label, TARGET)
		elif rel[4] < 300000.0 and not ship.grounded:
			_arrow(c, -angle_difference(up, atan2(rel[1], rel[0])) - PI / 2.0, 185.0, TARGET, view.dist(rel[4]))


## Weg zum Andockplatz, für die Tests, siehe scenes/station.gd.
static func best_line(d: Ship.Docking) -> Array:
	return Scenes.scripts["station"].best_line(d)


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
	if not scenes.any(func(sc: Scenes.Scene) -> bool: return sc.draw_target(id, pos, k)):
		Craft.draw(self, id, pos, k, view.color)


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


const WIDE := 1.0e8                 # weiter hinaus geht die Karte nicht: Darin liegt die Bahn des Mars
const CLOSE := 20000.0
const TINY := 14.0                  # kleinere Bahnen sind auf der Karte nur noch ein Fleck und fallen weg, in Pixeln
const DOTS := {Bodies.SONNE: 7.0, Bodies.ERDE: 4.5, Bodies.MARS: 4.0, Bodies.MOND: 3.0, Bodies.ASTEROID: 3.0}      # so groß bleibt jeder Körper mindestens


## Karte von der Station bis zum Mars. Beim Hineinzoomen wandert die Mitte vom Himmelskörper zur Rakete, beim Herauszoomen zur Sonne.
func _draw_map() -> void:
	var ship: Ship = view.ship
	draw_rect(Rect2(Vector2.ZERO, size), Style.SPACE)
	world.draw_stars(0.0)
	map_reach = _map_reach()
	_map_zoom_by(1.0)
	var room := map_low - map_top
	var half := minf(size.x, room) * 0.5
	map_scale = exp(lerpf(log(map_scale), log(half * 0.92 / map_reach * map_zoom), 0.2))
	var s := map_scale
	if map_body != ship.body:
		var was := Ship.body_offset(map_body, ship.body, ship.now())
		map_slip = map_focus + Vector2(was[0], was[1]) - _map_middle(half / s)
		map_body = ship.body
	map_slip = (map_slip * 0.9).limit_length(half / s * 0.4)
	map_focus = _map_middle(half / s) + map_slip
	var focus := map_focus + map_pan
	var mid := Vector2(size.x * 0.5, map_top + room * 0.5)
	var c := mid + Vector2(-focus.x, focus.y) * s

	_draw_bodies(c, s)
	_draw_contract_rings(c, s)
	_draw_sats(c, s)
	_draw_targets(c, s)
	_path(ship.path_earth if ship.at_home() else ship.path_moon, c, s, view.color, true)
	map_taken = [Rect2(mid + Vector2(ship.x - focus.x, focus.y - ship.y) * s - Vector2(14, 14), Vector2(28, 28))]
	map_marks.clear()
	_draw_window(c, s)
	_draw_trip(c, s)
	_draw_pass(c, s)
	if not ship.encounter.is_empty():
		var met := _met_body()
		var ep := _map_at(Bodies.LIST[met]["parent"], c, s) + Vector2(ship.encounter[0], -ship.encounter[1]) * s
		_circle(ep, maxf(Bodies.radius(met) * s, 3.0), Color(1, 1, 1, 0.35))
		_ring(ep, Bodies.soi(met) * s, GOOD, true)
		_path(ship.path_moon if ship.at_home() else ship.path_next, ep, s, GOOD)

	var pos := mid + Vector2(ship.x - focus.x, focus.y - ship.y) * s
	map_ship = pos
	_draw_names(c, s, pos)
	var dir := Vector2(cos(ship.ang), -sin(ship.ang))
	draw_line(pos, pos + dir * 22.0, CONTOUR, 6.5)
	draw_line(pos, pos + dir * 20.0, TEXT, 2.5)
	Widgets.player_sign(self, pos, 8.0, view.player, true, TEXT)


## So weit muss die Karte ohne eigenen Zoom reichen: die Bahn und das Ziel.
func _map_reach() -> float:
	var ship: Ship = view.ship
	var reach: float = Bodies.radius(ship.body) * 1.4
	for p in (ship.path_earth if ship.at_home() else ship.path_moon):
		reach = maxf(reach, p.length())
	if ship.target != "mond" and ship.at_target_body():
		reach = maxf(reach, Ship.TARGETS[ship.target]["r"] * 1.05)
	elif ship.at_home() and reach > Bodies.dist(Bodies.MOND) * 0.4:
		reach = maxf(reach, Bodies.dist(Bodies.MOND) * 1.05)      # auch für Ziele, die um den Mond kreisen
	return minf(reach, Bodies.dist(Bodies.MOND) * 1.3 if ship.body != Bodies.SONNE else WIDE)


## Mitte der Karte, vom Körper des Schiffs aus. half ist die halbe Breite in Metern. Je weiter man herauszoomt, desto mehr rückt sie zum
## nächsthöheren Körper, aber nie so weit, dass das eigene Schiff aus dem Bild fällt.
func _map_middle(half: float) -> Vector2:
	var ship: Ship = view.ship
	var here := Vector2(ship.x, ship.y)
	if ship.body == Bodies.SONNE:
		return here * (1.0 - clampf((half - CLOSE * 8.0) * 0.92 / here.length(), 0.0, 1.0))
	var out := here * maxf(smoothstep(1.3, 4.0, map_zoom), 1.0 - half * 0.85 / here.length())
	var b := ship.body
	while Bodies.LIST[b]["parent"] >= 0:
		var up: int = Bodies.LIST[b]["parent"]
		var way := Ship.body_offset(up, b, ship.now())
		out += Vector2(way[0], way[1]) * clampf((half - Bodies.soi(b) * 1.5) * 0.92 / Bodies.dist(b), 0.0, 1.0)
		b = up
	return out


## Wo ein Körper auf der Karte steht. c ist der Ort des Körpers, um den das Schiff gerade fliegt.
func _map_at(b: int, c: Vector2, s: float) -> Vector2:
	var off := Ship.body_offset(b, view.ship.body, view.ship.now())
	return c + Vector2(off[0], -off[1]) * s


## Der Körper, dessen Bereich die Bahn als nächstes erreicht. Der Ort in ship.encounter gilt von dem aus, um den er kreist. Das ist der
## Körper des Schiffs oder, wenn die Bahn erst dort hinausführt, der nächsthöhere. Nach zwei Runden um die Sonne kann es auch wieder
## der eigene sein.
func _met_body() -> int:
	var far := Vector2(view.ship.encounter[0], view.ship.encounter[1]).length()
	var out: int = Bodies.MOND
	var best := INF
	for b in Bodies.LIST.size():
		var miss := absf(Bodies.dist(b) - far)
		if Bodies.LIST[b]["parent"] in [view.ship.body, Bodies.LIST[view.ship.body]["parent"]] and (b != view.ship.body or not view.ship.path_sun.is_empty()) and miss < best:
			best = miss
			out = b
	return out


## Alle Himmelskörper mit ihren Bahnen. Was von hier aus zu klein ist, bleibt ein Punkt. Die Bahnen um die Sonne und die des
## eigenen Körpers erscheinen erst, wenn man weit genug weg ist, sonst lägen sie als Strich über ihm.
func _draw_bodies(c: Vector2, s: float) -> void:
	var half := minf(size.x, map_low - map_top) * 0.5 / s
	for b: int in [Bodies.SONNE, Bodies.ASTEROID, Bodies.MARS, Bodies.ERDE, Bodies.MOND]:
		var pos := _map_at(b, c, s)
		var up: int = Bodies.LIST[b]["parent"]
		var path := Bodies.dist(b) * s
		if up >= 0 and b != view.ship.body and path < TINY:
			continue
		if up == Bodies.SONNE:
			_ring(_map_at(up, c, s), path, Color(1, 1, 1, 0.22 * smoothstep(1.0, 3.0, half / Bodies.soi(Bodies.ERDE))))
		elif up >= 0:
			_ring(_map_at(up, c, s), path, Color(1, 1, 1, 0.15 * (smoothstep(1.0, 3.0, half / Bodies.soi(b)) if b == view.ship.body else 1.0)))
		_draw_body(b, pos, s)
		if up >= 0 and Bodies.soi(b) * s > TINY:
			_ring(pos, Bodies.soi(b) * s, Color(1, 1, 1, 0.2 if b == Bodies.MOND else 0.12))


func _draw_body(b: int, pos: Vector2, s: float) -> void:
	var r := maxf(Bodies.radius(b) * s, DOTS[b])
	if b == Bodies.ERDE and Bodies.radius(b) * s > DOTS[b]:
		# Lufthülle bis zur Grenze zum Weltraum, nach innen dichter
		_air_ring(pos, s)
		_ring(pos, (Bodies.radius(b) + Bodies.atmo(b)) * s, Color(Style.AIR_GLOW, 0.3))
	if b == Bodies.ERDE:
		world.disc(pos, r, Tex.earth())
	elif b == Bodies.MOND:
		world.disc(pos, r, Tex.moon())
	else:
		for k in ([1.7, 1.3] if b == Bodies.SONNE else [(Bodies.radius(b) + Bodies.atmo(b)) / Bodies.radius(b)]):
			if k > 1.0:
				_circle(pos, r * k, Color(Bodies.LIST[b]["glow"], 0.18))
		_circle(pos, r, Bodies.LIST[b]["ground"])


## Namen der Himmelskörper, aber nur dort, wo sie weder das Schiff noch einander verdecken. Das gewählte Ziel kommt zuerst.
func _draw_names(c: Vector2, s: float, ship_at: Vector2) -> void:
	map_names.clear()
	var close: bool = minf(size.x, map_low - map_top) * 0.5 / s < Bodies.dist(Bodies.MOND) * 1.8 and view.ship.body != Bodies.SONNE
	var goal: int = Ship.TARGETS[view.ship.target].get("body", -1)
	var order: Array = [Bodies.SONNE, Bodies.ERDE, Bodies.MARS, Bodies.ASTEROID, Bodies.MOND]
	order.sort_custom(func(a: int, b: int) -> bool: return a == goal and b != goal)
	for b: int in order:
		if close and (b != view.ship.body or Bodies.radius(b) * s > 12.0):
			continue                    # so nah erkennt man Erde und Mond am Bild
		if Bodies.LIST[b]["parent"] >= 0 and Bodies.dist(b) * s < TINY * 2.0:
			continue
		var pos := _map_at(b, c, s)
		var r := maxf(Bodies.radius(b) * s, DOTS[b]) + 6.0
		if pos.distance_to(ship_at) < 14.0:
			r = maxf(r, 16.0 + pos.distance_to(ship_at))
		var name: String = Bodies.LIST[b]["name"]
		var box = _label(pos, r, name, TARGET if b == goal else TEXT)
		if box != null:
			map_names[b] = box


## Schreibt etwas neben einen Punkt der Karte, r Pixel weg, wo noch nichts steht. Zurück kommt das Feld, null ohne Platz.
func _label(pos: Vector2, r: float, text: String, col: Color) -> Variant:
	var plate := Vector2(Widgets.text_width(text, Style.SMALL) + 12.0, 22.0)
	var free := Rect2(4.0, map_top, size.x - 8.0, map_low - map_top)
	for spot: Vector2 in [Vector2(r, -11.0), Vector2(-r - plate.x, -11.0), Vector2(-plate.x * 0.5, r), Vector2(-plate.x * 0.5, -r - 22.0)]:
		var box := Rect2(pos + spot, plate)
		if free.encloses(box) and not map_taken.any(func(t: Rect2) -> bool: return t.intersects(box)):
			Widgets.plate(self, box.position, text, col)
			map_taken.append(box)
			return box
	return null


## Anflugziele mit ihrer Bahn, jedes um seinen Himmelskörper. c ist der Körper in der Mitte der Karte, dazu zählen auch die,
## die um ihn kreisen: Von der Erde aus sieht man die Ziele am Mond, am Mond nur seine eigenen.
func _draw_targets(c: Vector2, s: float) -> void:
	var ship: Ship = view.ship
	for id in ship.targets.slice(1):
		var around := Ship.target_body(id)
		if around != ship.body and Bodies.LIST[around]["parent"] != ship.body or Ship.TARGETS[id].has("body") or Ship.TARGETS[id]["r"] * s < (TINY if ship.target != id else TINY * 0.3):
			continue                    # Himmelskörper stehen schon auf der Karte, das gewählte Ziel bleibt länger zu sehen
		var off := Ship.body_offset(around, ship.body, ship.now())
		var mid := c + Vector2(off[0], -off[1]) * s
		var st := Ship.target_state(id, ship.now())
		var chosen: bool = ship.target == id
		var name: String = Ship.TARGETS[id]["name"]
		var holder: int = view.camp.claimed_by(id)
		if holder >= 0:
			name += ", an Bord bei Spieler %d" % (holder + 1)
		_ring(mid, Ship.TARGETS[id]["r"] * s, Color(TARGET, 0.45 if chosen else 0.12), chosen)
		var tp := mid + Vector2(st[0], -st[1]) * s
		draw_rect(Rect2(tp - Vector2(6, 6), Vector2(12, 12)), CONTOUR)
		draw_rect(Rect2(tp - Vector2(4, 4), Vector2(8, 8)), Color(TARGET, 1.0 if chosen else 0.5))
		if chosen or map_zoom > 1.5:
			Widgets.plate(self, tp + Vector2(10, -11), name, TARGET)


## Wo der Transfer zum Ziel beginnt, wenn der Bordcomputer ein Startfenster kennt.
func _draw_window(c: Vector2, s: float) -> void:
	var ship: Ship = view.ship
	if ship.pilot != null and ship.pilot.knows(ship):
		_draw_plan(c, s)
		return
	var window := ship.window_time() if ship.computer_level() >= 2 else INF
	if window == INF or ship.radius() * s < TINY:
		return
	var o := ship.orbit()
	var r1: float = (o[0] + o[1]) * 0.5 + Bodies.radius(ship.body)
	var a := atan2(ship.y, ship.x) - sqrt(Bodies.mu(ship.body) / (r1 * r1 * r1)) * window
	if ship.leaving():
		a = ship.nav_far["angle"]
	var bp := c + Vector2(cos(a), -sin(a)) * r1 * s
	draw_arc(bp, 7.0, 0, TAU, 24, CONTOUR, 6.5)
	draw_arc(bp, 7.0, 0, TAU, 24, TEXT, 2.5)
	var text := "hier zünden" if window < 86400.0 else "hier zünden, in %d Stunden" % int(window / 3600.0)
	map_taken.append(Widgets.plate(self, bp + Vector2(12, -11), text))


## Der Plan des Bordcomputers: wo gezündet wird und wie die Bahn danach läuft.
func _draw_plan(c: Vector2, s: float) -> void:
	var way: PackedVector2Array = view.ship.pilot.route(view.ship)
	if way.is_empty():
		return
	_path(way, c, s, GOLD)
	var from := c + Vector2(way[0].x, -way[0].y) * s
	draw_arc(from, 7.0, 0, TAU, 24, CONTOUR, 6.5)
	draw_arc(from, 7.0, 0, TAU, 24, GOLD, 2.5)
	map_taken.append(Widgets.plate(self, from + Vector2(12, -11), "hier zünden", GOLD))


## Der Weg zu einem anderen Himmelskörper, solange er noch vor einem liegt: von wo es wann losgeht und wo das Ziel dann steht.
func _draw_trip(c: Vector2, s: float) -> void:
	var ship: Ship = view.ship
	if ship.computer_level() < 2 or not ship.leaving() or not _far_view(s):
		return
	var window := ship.window_time()
	if window == INF:
		return
	var plan: Dictionary = ship.nav_far
	var sun := _map_at(Bodies.SONNE, c, s)
	var goal: int = Ship.TARGETS[ship.target]["body"]
	var gate := _spot(ship.body, ship.now() + window)
	var from: float = plan["away"]
	var far: float = Ship.TARGETS[ship.target]["r"]
	var ring := gate.length()
	# Bis zum Rand läuft das Schiff noch mit seinem Körper mit
	var along := fposmod(gate.angle() - from, TAU)
	for i in range(1, int(along * ring * s / 9.0)):
		var dir := gate.angle() - i * 9.0 / (ring * s)
		draw_circle(sun + Vector2(cos(dir), -sin(dir)) * ring * s, 1.6, Color(TARGET, 0.7))
	# Halbe Ellipse vom Rand des eigenen Bereichs zum Punkt gegenüber, im Uhrzeigersinn wie alles hier
	var e := (far - ring) / (far + ring)
	for i in 40:
		var turn := PI * i / 40.0
		var out := ring * (1.0 + e) / (1.0 + e * cos(turn))
		var dir := from - turn
		draw_circle(sun + Vector2(cos(dir), -sin(dir)) * out * s, 1.6, Color(TARGET, 0.7))
	var there := Vector2.from_angle(from - PI) * far
	if goal != Bodies.SONNE:
		there = _spot(goal, plan["leave"] + plan["travel"])
	var start := "Abflug jetzt"
	if window >= 3600.0:
		start = "Abflug in %d Stunden" % int(window / 3600.0)
	elif window >= 60.0:
		start = "Abflug in %d Minuten" % int(window / 60.0)
	_mark("ankunft", sun + Vector2(there.x, -there.y) * s, "%s nach %d Stunden Flug" % [Ship.TARGETS[ship.target]["name"], int((plan["climb"] + plan["travel"]) / 3600.0)], TARGET)
	_mark("abflug", sun + Vector2(gate.x, -gate.y) * s, start, TEXT)


## Die vorausberechnete Bahn um die Sonne und wo sie dem Ziel am nächsten kommt.
func _draw_pass(c: Vector2, s: float) -> void:
	var ship: Ship = view.ship
	if ship.grounded or not Ship.TARGETS[ship.target].has("body") or not _far_view(s):
		return
	var sun := _map_at(Bodies.SONNE, c, s)
	_path(ship.path_sun, sun, s, view.color)
	if ship.far_pass.is_empty() or not ship.encounter.is_empty() or ship.far_pass[3] < ship.now() + 1800.0:
		return
	var own := sun + Vector2(ship.far_pass[1].x, -ship.far_pass[1].y) * s
	var goal := sun + Vector2(ship.far_pass[2].x, -ship.far_pass[2].y) * s
	draw_line(own, goal, CONTOUR, 4.0)
	draw_line(own, goal, TARGET, 1.5)
	draw_circle(own, 4.0, view.color)
	_mark("naechster", goal, "%s: am nächsten %s" % [Ship.TARGETS[ship.target]["name"], view.dist(ship.far_pass[0])], TARGET)


## Zeigt die Karte so viel, dass Wege um die Sonne zu erkennen sind?
func _far_view(s: float) -> bool:
	return view.ship.body == Bodies.SONNE or minf(size.x, map_low - map_top) * 0.5 / s > Bodies.soi(Bodies.ERDE) * 1.5


## Ort eines Himmelskörpers zu einer Weltzeit, von dem aus, um den er kreist.
func _spot(b: int, when: float) -> Vector2:
	var st := Ship.body_state(b, when)
	return Vector2(st[0], st[1])


func _mark(id: String, pos: Vector2, text: String, col: Color) -> void:
	draw_arc(pos, 7.0, 0, TAU, 24, CONTOUR, 5.0)
	draw_arc(pos, 7.0, 0, TAU, 24, col, 2.0)
	map_marks[id] = [pos, _label(pos, 13.0, text, col), text]


## Satelliten des Teams, jeder an seinem Ort zur Weltzeit dieses Fluges und in der Farbe dessen, der ihn ausgesetzt hat.
func _draw_sats(c: Vector2, s: float) -> void:
	for o in view.prog.sat_orbits:
		if int(o[0]) != view.ship.body or (Bodies.radius(view.ship.body) + o[1]) * s < TINY:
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
		if k.is_empty() or k["type"] != "sat" or not view.camp.is_open(k) or k["body"] != view.ship.body or (Bodies.radius(view.ship.body) + k["hi"]) * s < TINY:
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
		var away: bool = a.get("space", a["type"] in SPACE_TYPES)
		if space and away != b.get("space", b["type"] in SPACE_TYPES):
			return away
		return a["expires"] > b["expires"] if a["expires"] != b["expires"] else a["money"] < b["money"])
	return open.slice(0, 4)
