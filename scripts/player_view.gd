extends Control
## Eine Bildschirmhälfte: schaltet zwischen Hangar, Flug, Abrechnung und der Hilfe bei einem gemeinsamen Manöver um.

const Parts = preload("res://scripts/parts.gd")
const Ship = preload("res://scripts/ship.gd")
const Campaign = preload("res://scripts/campaign.gd")
const Mission = preload("res://scripts/mission.gd")
const Progress = preload("res://scripts/progress.gd")
const Controls = preload("res://scripts/controls.gd")
const Telemetry = preload("res://scripts/telemetry.gd")
const Hangar = preload("res://scripts/hangar.gd")
const Flight = preload("res://scripts/flight.gd")
const Style = preload("res://scripts/style.gd")
const Widgets = preload("res://scripts/widgets.gd")
const Messages = preload("res://scripts/messages.gd")
const Result = preload("res://scripts/result.gd")
const Joint = preload("res://scripts/joint.gd")
const School = preload("res://scripts/school.gd")
const Pilot = preload("res://scripts/pilot.gd")
const Goods = preload("res://scripts/goods.gd")
const YARD_GAP := 60.0              # so viele Meter vor der Raumwerft beginnt ein Flug von dort, beide sind dann im Bild

const COLORS: Array[Color] = Style.PLAYERS
const TEXT := Style.TEXT
const DIM := Style.DIM
const GOOD := Style.GOOD
const BAD := Style.BAD
const GOLD := Style.GOLD
const LEAVE := 1.0                  # so lange hält man die Taste, um als Helfer auszusteigen
## Rechnet im Startflug des Sternenschiffs nur im Hintergrund mit, geflogen und gezeichnet wird das Schiff aus challenges/launch.gd.
const CARRIER := ["kapsel", "tank_m", "luna"]

signal saved_state

var player := 0
var camp: Campaign
var sfx: Node = null
var active := false
var joint := Joint.new()            # das gemeinsame Manöver, main.gd gibt beiden Hälften dasselbe Objekt

var computer := "navigator"         # Stufe des Bordcomputers, aus dem Menü
var school: School = null           # die Flugschule dieser Hälfte, sonst null

var mode := "hangar"                # hangar, flug, ergebnis, hilfe
var ship: Ship = null
var mission: Mission = null
var simulation := false             # Übungsflug: zählt nicht
var last := false                   # der letzte Flug der Runde, siehe launch_ship()
var used_items: Array = []
var pilot := ""                     # wer aus der Besatzung mitfliegt
var result_lines: Array = []
var flown: Array = []               # Bauplan beim Start, für das Bild in der Abrechnung
var earned := [0, 0]                # was dieser Flug wirklich gebracht hat: Geld, Wissen
var day_line := ""                  # was der Flug im Kalender gekostet hat
var messages := Messages.new()
var last_ok_frame := 0              # verhindert, dass ein Tastendruck zwei Ansichten steuert
var mode_time := 0.0
var flight_real_time := 0.0
var edits := 0

var hangar: Hangar
var flight: Flight
var result := Result.new()
var ash: Control
var desk: Control                   # Bild der zweiten Rolle, und der Hinweis, solange der eigene Flug wartet
var card: Control                   # Ruf der anderen Person, liegt in der Werkstatt auf dem Streifen für Meldungen
var leave_hold := 0.0
var stale := ""                     # diese Taste gilt erst wieder, wenn sie losgelassen war
var rung := false                   # der Ruf hat schon geklingelt

var prog: Progress:
	get:
		return camp.progs[player]
var color: Color:
	get:
		return COLORS[player]


func _ready() -> void:
	clip_contents = true
	hangar = Hangar.new()
	flight = Flight.new()
	for c in [hangar, flight]:
		c.view = self
		c.clip_contents = true
		c.mouse_filter = Control.MOUSE_FILTER_PASS if player == 0 else Control.MOUSE_FILTER_IGNORE
		add_child(c)
		c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(flight.panel)
	flight.panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	result.view = self
	# eigene Lage, weil sich verkohlte Teile nur als Ganzes abdunkeln lassen
	ash = Control.new()
	ash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ash.modulate = Style.CHAR
	ash.draw.connect(func() -> void: result.draw_ash(ash))
	add_child(ash)
	ash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	desk = _layer(_draw_desk)
	desk.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	card = _layer(_draw_card)
	card.mouse_filter = Control.MOUSE_FILTER_STOP if player == 0 else Control.MOUSE_FILTER_IGNORE
	card.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and active:
			_accept())
	flight.panel.draw.connect(_draw_partner)
	set_mode("hangar")


func _layer(paint: Callable) -> Control:
	var c := Control.new()
	c.visible = false
	c.clip_contents = true
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(paint)
	add_child(c)
	return c


func set_mode(m: String) -> void:
	Telemetry.note("mode", player, {"from": mode, "to": m, "secs": snappedf(mode_time, 0.1), "sim": simulation})
	if mode == "flug":
		messages.end_flight()
	for w in messages.list:
		w["visible"] = false        # erst wenn die neue Ansicht eine Meldung zeigt, läuft deren Zeit weiter
	mode = m
	mode_time = 0.0
	last_ok_frame = Engine.get_process_frames()
	hangar.visible = mode == "hangar"
	flight.visible = mode == "flug"
	flight.panel.visible = flight.visible
	ash.visible = mode == "ergebnis" and ship != null and ship.outcome == "crash" and ship.burned
	ash.queue_redraw()
	desk.visible = mode == "hilfe"
	card.visible = false
	leave_hold = 0.0
	sound("click")


func reset() -> void:
	ship = null
	mission = null
	simulation = false
	last = false
	messages.list.clear()
	hangar.reset()
	set_mode("hangar")


## Tasten gelten erst im Bild nach einem Ansichtswechsel.
func pressed(action: String) -> bool:
	if action == "skip" and _needs_partner():
		return joint.go
	return _tapped(action)


func held(action: String) -> bool:
	if action == "hold" and _needs_partner():
		return joint.warping()
	return _down(action)


func _tapped(action: String) -> bool:
	return active and Engine.get_process_frames() > last_ok_frame and Controls.pressed(player, action)


func _down(action: String) -> bool:
	var on := Controls.held(player, action)
	if action == stale:
		if on:
			return false
		stale = ""
	return active and on


## Verginge jetzt mit dieser Taste Zeit, die einem gemeinsamen Manöver fehlt? Dann müssen beide wollen.
func _needs_partner() -> bool:
	return mode == "flug" and joint.helping(player) and (ship.can_warp() or ship.hands_off())


func labels() -> Dictionary:
	return Controls.labels(player)


func sound(s: String) -> void:
	if sfx and active:
		sfx.play(s)


func toast(s: String, secs := 5.0, rank := Messages.EIGEN, tone := "") -> void:
	messages.add(s, secs, rank, true, tone)


## In der Flugschule geht es nur dann auf die Rampe, wenn die Lektion so weit ist.
func may_launch() -> bool:
	return school == null or school.may_launch()


func in_real_flight() -> bool:
	return mode == "flug" and not simulation


## Haben beide keine Starts mehr, wartet in der letzten Woche das Sternenschiff. Wer dann startet, fliegt es.
func may_fly_ship() -> bool:
	return school == null and camp.last_ready()


## Darf nach der Abrechnung dieselbe Rakete noch einmal los? Wartet das Sternenschiff, würde statt ihr das Schiff starten.
func may_repeat() -> bool:
	return may_launch() and not last and not may_fly_ship()


## Der letzte Flug der Runde: euer Sternenschiff statt der Rakete aus der Werkstatt. Er zählt nur für das Schiff, nicht für Aufträge und Rekorde.
func launch_ship() -> void:
	if not camp.launch_last(player):
		return
	last = true
	simulation = false
	used_items = []
	flown = []
	pilot = ""
	ship = Ship.new(CARRIER, prog.levels.duplicate())
	ship.epoch = camp.aloft[player]["start"]
	mission = Mission.new(camp, player)
	for c in ship.challenges.values():
		c.begin(ship, self)
	ship.challenges["launch"].start(ship, camp.team.projects["starship"].status(camp))
	var s := ship
	ship.on_step = func(dt: float) -> void: joint.step(s, dt)
	flight.begin()
	flight_real_time = 0.0
	Telemetry.note("ship_flight", player, {"day": camp.day()})
	set_mode("flug")


## Gibt dem Schiff den Bordcomputer der gewählten Stufe. In der Flugschule und im Sternenschiff gelten die Ansagen von früher.
func set_computer(how: String) -> void:
	computer = how
	if ship == null:
		return
	var goal := ""
	if ship.pilot != null:
		goal = ship.pilot.goal
	ship.pilot = null
	if ship.sas == 7:
		ship.sas = 0
	if how == Pilot.LEGACY or school != null or last or not in_flight():
		return
	ship.pilot = Pilot.new(how)
	if goal != "":
		ship.pilot.choose(ship, goal)
	else:
		ship.pilot.first_goal(ship)
	if how == Pilot.NAVI:
		ship.sas = 7


func in_flight() -> bool:
	return ship != null and ship.outcome == ""


func launch() -> void:
	if may_fly_ship():
		launch_ship()
		return
	last = false
	simulation = school != null or camp.starts_left(player) <= 0
	used_items = prog.stack.filter(func(id: String) -> bool: return prog.items.has(id))
	var from_yard := prog.from_yard and school == null
	var bonus := prog.fuel_bonus() if prog.moon_fuel else 0.0
	if not simulation:
		camp.launch(player, used_items + prog.modules_aboard(), from_yard)
		if prog.moon_fuel:
			Goods.Fusion.tank(camp.team)
	# eigene Kopie: Was der andere während des Fluges erforscht, wirkt erst beim nächsten Start
	var levels: Dictionary = prog.levels.duplicate()
	levels["montag"] = int(camp.is_monday())
	pilot = camp.team.crew.pilot(player, camp.week) if Parts.base_of(prog.stack[0]) != "sonde" else ""
	levels["sparsam"] = camp.team.crew.thrift(pilot) + bonus
	ship = Ship.new(prog.stack, levels)
	ship.soft = camp.team.crew.soft(pilot)
	ship.epoch = maxf(camp.time, camp.day() * Campaign.DAY) if simulation else camp.aloft[player]["start"]
	mission = Mission.new(camp, player)
	mission.pilot = pilot
	for c in ship.challenges.values():
		c.begin(ship, self)
	if from_yard:
		ship.start_beside("shipyard", YARD_GAP)
	if camp.open_contracts().any(func(c: Dictionary) -> bool: return c["type"] == "rescue"):
		ship.targets.append("notruf")
	if not simulation:
		var m := mission
		var s := ship
		ship.claim = func(what: String) -> bool: return camp.claim(player, what)
		ship.on_step = func(dt: float) -> void:
			m.step(s, dt)
			joint.step(s, dt)
	else:
		var s := ship
		ship.on_step = func(dt: float) -> void: joint.step(s, dt)
	flown = prog.stack.duplicate()
	set_computer(computer)
	flight.begin()
	flight_real_time = 0.0
	var stats := Parts.stage_stats(prog.stack, levels)
	var dv := 0.0
	for st in stats:
		dv += st["dv"]
	Telemetry.note("launch", player, {"sim": simulation, "stack": prog.stack.map(func(id: String) -> String: return Parts.base_of(id)), "items": used_items.size(), "mass": snappedf(stats[0]["mass"], 0.01), "dv": int(dv), "twr": snappedf(stats[0]["twr"], 0.01), "edits": edits, "build_secs": snappedf(mode_time, 0.1), "day": camp.day(), "yard": from_yard, "computer": computer})
	edits = 0
	if prog.moon_fuel and camp.team.goods["treibstoff"] <= 0:
		prog.moon_fuel = false
	if not simulation:
		prog.from_yard = false          # einer je Woche, der nächste Flug beginnt wieder am Boden
	set_mode("flug")


func finish_flight() -> void:
	ship.on_step = Callable()
	ship.claim = Callable()
	joint.landed(player)
	result_lines = []
	day_line = ""
	earned = [0, 0]
	var safe := ship.outcome in ["recovered", "moon"]
	if last:
		_settle_ship()
	elif not simulation:
		result_lines = prog.settle_flight(ship.max_alt, ship.flags)
		for id in mission.done:
			result_lines.append([camp.find(id)["name"], "+%d €" % mission.pays[id][0] + ("  +%d Wissen" % mission.pays[id][1] if mission.pays[id][1] > 0 else "")])
		if not ship.flags.has("orbit") and ship.orbit_gap < INF and camp.find("s_orbit")["done"] == 0:
			result_lines.append(["Zum ersten Orbit fehlten", "%d m/s" % maxi(1, int(ship.orbit_gap))])
		if ship.flags.has("pick_wrack") and ship.outcome == "recovered":
			var find := camp.salvage_find(player, ship.has_trait("golden"))
			if not find.is_empty():
				result_lines.append(["Fundstück im Schrott", find["name"]])
		if ship.life_used != "" and prog.items.has(ship.life_used):
			result_lines.append([prog.items[ship.life_used]["name"], "Zweites Leben verbraucht"])
			camp.lose_item(ship.life_used)
			used_items.erase(ship.life_used)
		result_lines.append_array(camp.settle_items(player, used_items, ship.parts_aboard(), safe))
		for id in flown:
			if camp.team.is_module(id) and not (safe and id in ship.parts_aboard()):
				result_lines.append([Parts.part(id)["name"], "verloren, Ersatz zum halben Preis" if id != "l0" else "verloren, der Ersatz steht bereit"])
				camp.lose_module(id)
		for c in ship.challenges.values():
			result_lines.append_array(c.result(ship, self))
		result_lines.append_array(camp.team.crew.after_flight(pilot, ship.outcome == "crash", ship.max_g, camp.week))
		_add_finds()
		# Das Konto gehört beiden und bewegt sich auch durch den anderen, deshalb zählen die Zeilen dieses Fluges.
		for l in result_lines:
			var sum := Result.amounts(l[1])
			if not sum.is_empty():
				earned[0] += sum[0]
				earned[1] += sum[1]
		camp.land(player, ship.t)
		if safe:
			prog.stats["landed"] += 1
		elif ship.outcome == "crash":
			prog.stats["crashed"] += 1
		var left := camp.starts_left(player)
		if left > 0:
			day_line = "Jetzt ist %s, du hast noch %d Start%s diese Woche." % [Campaign.day_name(camp.day()), left, "" if left == 1 else "s"]
		else:
			day_line = "Das war dein letzter Start in Woche %d." % camp.week
	Telemetry.note("flight_end", player, {"sim": simulation, "outcome": ship.outcome, "alt": int(ship.max_alt), "speed": snappedf(ship.impact_speed, 0.1), "flight_secs": int(ship.t), "real_secs": snappedf(flight_real_time, 0.1), "dv_left": int(ship.delta_v()), "flags": ship.flags.keys(), "contracts": mission.done, "skips": flight.skips, "heat": snappedf(ship.max_heat, 0.01), "burned": ship.burned, "money": prog.money, "wissen": prog.wissen, "body": ship.body})
	saved_state.emit()
	set_mode("ergebnis")


## Die Noten aus dem Startflug stehen sofort im Schiff, das Ziel ist danach entschieden. Los geht die Reise nach dem Wochenbericht.
func _settle_ship() -> void:
	for c in ship.challenges.values():
		result_lines.append_array(c.result(ship, self))
	camp.land(player, ship.t)
	result_lines.append(["So weit reicht es", camp.team.projects["starship"].status(camp)["name"]])
	day_line = "Das war der letzte Flug. Gleich seht ihr, wohin er führt."


## Messungen schreiben ihr Wissen schon im Flug gut. Damit die Summe aufgeht, stehen sie auch in der Abrechnung.
func _add_finds() -> void:
	var finds := mission.finds
	if finds.is_empty():
		return
	var all: int = finds.reduce(func(a: int, f: Array) -> int: return a + f[1], 0)
	result_lines.append(["Entdeckung: " + finds[0][0] if finds.size() == 1 else "%d Entdeckungen" % finds.size(), "+%d Wissen" % all])


## Warum die Rakete verloren ist: [groß, darunter, Zusatz für die Überschrift der Abrechnung]
func crash_cause() -> Array:
	var v := int(ship.impact_speed)
	for c in ship.challenges.values():
		var why: Array = c.loss(ship)
		if not why.is_empty():
			return why
	if ship.burned:
		return ["Verglüht", "bei %d m/s in %s Höhe" % [v, dist(ship.altitude())], " bei %d m/s" % v]
	var limit: float = ship.bottom()["leg_limit"] if ship.bottom()["legs"] else 6.0
	if ship.chute_open > 0.5:
		limit = maxf(limit, 13.0)
	limit += ship.soft
	if ship.impact_speed <= limit:
		return ["Umgekippt", "zu schräg aufgesetzt mit %d m/s" % v, " mit %d m/s" % v]
	return ["Zerschellt", "Aufschlag mit %d m/s, erlaubt sind %d m/s" % [v, int(limit)], " mit %d m/s" % v]


func _process(delta: float) -> void:
	mode_time += delta
	if school != null:
		school.step()
	var waiting := joint.waits(player)
	if not card.visible:
		messages.step(delta)            # verdeckte Meldungen laufen nicht ab
	if mode == "flug" and not waiting:
		flight_real_time += delta
	if mode == "ergebnis":
		if pressed("ok"):
			ship = null
			set_mode("hangar")
		elif pressed("remove") and may_repeat() and camp.launch_problem(player) == "":
			launch()
	var power := 0.0
	if mode == "flug" and active and not waiting and ship and ship.outcome == "" and ship.thrust_now > 0.0:
		power = 0.25 + 0.5 * clampf(ship.thrust_now / 300.0, 0.0, 1.0)
		Controls.rumble(player, 0.15 * power, 0.35 * power, 0.1)
	if sfx:
		sfx.set_engine(player, power)
	queue_redraw()


# --- Gemeinsames Manöver, die Regeln stehen in joint.gd -------------------------------------------

## Tasten für das Manöver. main.gd ruft das vor allen Ansichten auf, damit beide im selben Bild wirken.
func step_joint(delta: float) -> void:
	if mode == "hilfe" and not joint.helps(player):
		_leave_desk(joint.note)
	elif mode == "hilfe":
		_help_out(delta)
	elif mode == "flug" and joint.helping(player):
		if _needs_partner():
			if _tapped("skip"):
				joint.ask_skip(player)
			joint.ask_hold(player, _down("hold"))
	elif mode == "flug" and joint.waits(player) and _tapped("ok"):
		joint.alone()
		last_ok_frame = Engine.get_process_frames()     # derselbe Druck soll nicht die Stufe trennen
	elif mode == "hangar" and joint.calls(player) and _tapped("payload"):
		_accept()
	_show_layers()


func _show_layers() -> void:
	var frozen := mode == "flug" and joint.waits(player)
	flight.process_mode = Node.PROCESS_MODE_DISABLED if frozen else Node.PROCESS_MODE_INHERIT
	desk.visible = mode == "hilfe" or frozen
	desk.queue_redraw()
	# Haltebalken und Antworten auf eine Taste gehen vor
	var calls := mode == "hangar" and joint.calls(player)
	card.visible = calls and hangar.week_hold <= 0.0 and not messages.list.any(func(m: Dictionary) -> bool: return m["rank"] == Messages.ANTWORT)
	card.position = Vector2(Hangar.M, size.y - Hangar.HELP - Hangar.STRIP - 8.0)
	card.size = Vector2(size.x - 2.0 * Hangar.M, Hangar.STRIP)
	card.queue_redraw()
	if calls and not rung:
		sound("buy")
	rung = calls


func _accept() -> void:
	if joint.accept(player):
		Telemetry.note("joint", player, {"role": joint.role["id"], "what": "accept"})
		set_mode("hilfe")


func _help_out(delta: float) -> void:
	joint.take(Controls.steer(player) if active else 0.0, Controls.axis(player, "thr_down", "thr_up") if active else 0.0, _down("hold"), _tapped("payload"))
	joint.ask_hold(player, _down("hold"))
	if _tapped("skip") and not joint.ask_skip(player):
		toast("Vorspulen geht gerade nicht", 3.0, Messages.ANTWORT)
	leave_hold = leave_hold + delta if _down("abort") else 0.0
	if leave_hold > LEAVE:
		Telemetry.note("joint", player, {"role": joint.role["id"], "what": "leave"})
		joint.leave()
		_leave_desk("" if joint.calls(player) else joint.note)


func _leave_desk(why: String) -> void:
	stale = "abort"                 # sonst meldet weiteres Halten in der Werkstatt gleich die Woche fertig
	set_mode("hangar")
	if why != "":
		toast(why, 5.0, Messages.PARTNER)


## Die Hälfte der helfenden Person: oben die Aufgabe, in der Mitte das Bild des Ortes, unten Zeitraffer und Tasten.
func _draw_desk() -> void:
	if mode == "flug":
		_draw_wait()
		return
	desk.draw_rect(Rect2(Vector2.ZERO, size), Style.SPACE)
	if joint.ship == null:
		return
	var l := labels()
	var pad := Controls.on_pad(player)
	var keys := role_keys().map(func(k: Array) -> Array: return [l[k[0]], k[1]])
	var layout := Widgets.keys_layout(keys, size.x - 32.0)
	var foot: float = size.y - layout[-1] * 28.0 - 16.0
	var top := flight.hud.STRIP + 2.0
	var area := Rect2(0, top, size.x, foot - 40.0 - top)
	if not flight.scenes.any(func(sc) -> bool: return sc.draw_role(joint.role["id"], joint.ship, desk, area)):
		Widgets.para(desk, Vector2(40, area.get_center().y - 20.0), size.x - 80.0, joint.role["text"], TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	desk.draw_rect(Rect2(0, 0, size.x, top), Style.BACK)
	desk.draw_rect(Rect2(0, top - 2.0, size.x, 2), color)
	Widgets.player_sign(desk, Vector2(20, 16), 8.0, player)
	text(desk, Vector2(36, 22), "Spieler %d" % (player + 1), Style.MEDIUM, color)
	text(desk, Vector2(12, 45), Campaign.date_text(joint.ship.now() / Campaign.DAY), Style.SMALL)
	text(desk, Vector2(136, 24), Widgets.fit(joint.role["name"], Style.MEDIUM, size.x - 148.0), Style.MEDIUM)
	Widgets.para(desk, Vector2(136, 34), size.x - 148.0, joint.role["text"], DIM, HORIZONTAL_ALIGNMENT_LEFT, 2)
	desk.draw_rect(Rect2(0, foot - 40.0, size.x, size.y - foot + 40.0), Style.BACK)
	Widgets.keys(desk, Vector2(16, foot + 6.0), keys, layout, 1.0, pad)
	var line := joint.status(player)
	var answers := messages.ordered().filter(func(m: Dictionary) -> bool: return m["rank"] == Messages.ANTWORT)
	if leave_hold > 0.0:
		Widgets.hold_bar(desk, Rect2(16, foot - 32.0, size.x - 32.0, 26), minf(leave_hold / LEAVE, 1.0), "Aussteigen: weiter halten", Style.SELECTED)
	elif line[1] == "" and not answers.is_empty():
		answers[0]["visible"] = true
		text(desk, Vector2(16, foot - 13.0), Messages.label(answers[0]), Style.MEDIUM)
	else:
		_draw_line(desk, Vector2(16, foot - 31.0), line, size.x - 32.0)


## Tasten der zweiten Rolle: erst ihre eigenen, dann die, die immer gelten.
func role_keys() -> Array:
	var out: Array = joint.role["keys"].duplicate()
	out.append(["skip", "Vorspulen, wenn beide wollen"])
	if not joint.own_hold():
		out.append(["hold", "halten: Zeitraffer, wenn beide wollen"])
	return out + [["abort", "halten: aussteigen"]]


## [Kurzname der Taste oder "", Text], 24 Pixel hoch.
func _draw_line(ci: CanvasItem, at: Vector2, line: Array, width: float) -> void:
	if line[0] != "":
		var w := Widgets.key(ci, at, labels()[line[0]], 1.0, Controls.on_pad(player)) + 10.0
		at.x += w
		width -= w
	text(ci, at + Vector2(0, 18), Widgets.fit(line[1], Style.MEDIUM, width), Style.MEDIUM)


## Ruf der anderen Person in der Werkstatt.
func _draw_card() -> void:
	if not joint.calls(player):
		return
	var r := Rect2(Vector2.ZERO, card.size)
	var tone := COLORS[1 - player]
	card.draw_rect(r, Style.SELECTED)
	card.draw_rect(r.grow(-1.0), tone, false, 2.0)
	Widgets.player_sign(card, Vector2(24, r.size.y * 0.5), 8.0, 1 - player)
	var k: String = labels()["payload"]
	var act := "zurückkehren" if joint.state == "wartet" else "mitmachen"
	var x := r.size.x - 18.0 - Widgets.key_width(k) - Widgets.text_width(act, Style.MEDIUM)
	Widgets.key(card, Vector2(x, 14), k, 1.0, Controls.on_pad(player))
	text(card, Vector2(x + Widgets.key_width(k) + 8.0, 31), act, Style.MEDIUM)
	var what := "wartet auf dich" if joint.state == "wartet" else "ruft dich"
	text(card, Vector2(44, 21), Widgets.fit("Spieler %d %s: %s" % [2 - player, what, joint.role["name"]], Style.SMALL, x - 56.0), Style.SMALL)
	text(card, Vector2(44, 40), Widgets.fit("Das kostet dich keinen Start.", Style.SMALL, x - 56.0), Style.SMALL, DIM)


## Auf der Hälfte der fliegenden Person: eine Zeile über den Ansagen des Fluges. Läuft gleich nach hud.draw().
func _draw_partner() -> void:
	if mode != "flug" or ship == null or ship.outcome != "" or joint.waits(player):
		return
	var line := joint.status(player)
	if line[1] != "":
		flight.hud._prompt(labels()[line[0]] if line[0] != "" else "", line[1], Style.SMALL, 30.0)


## Der eigene Flug steht, weil die andere Person ausgestiegen ist.
func _draw_wait() -> void:
	desk.draw_rect(Rect2(Vector2.ZERO, size), Color(Style.VEIL, 0.6))
	var r := Rect2(size.x * 0.5 - 200.0, size.y * 0.5 - 70.0, 400, 140)
	Widgets.card(desk, r, false, Style.PANEL, color)
	text(desk, r.position + Vector2(0, 34), "Spieler %d ist ausgestiegen" % (2 - player), Style.MEDIUM, TEXT, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	text(desk, r.position + Vector2(0, 60), "Dein Flug steht so lange still.", Style.SMALL, DIM, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	var k: String = labels()["ok"]
	var width := Widgets.key_width(k) + 10.0 + Widgets.text_width("allein weiterfliegen", Style.MEDIUM)
	_draw_line(desk, r.position + Vector2((r.size.x - width) * 0.5, 92), ["ok", "allein weiterfliegen"], width + 4.0)


func text(ci: CanvasItem, pos: Vector2, s: String, px := 16, col := TEXT, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	Widgets.text(ci, pos, s, px, col, align, width)


func dist(m: float) -> String:
	if m == INF:
		return "Flucht"
	if absf(m) < 10000.0:
		return "%d m" % int(m)
	return "%.1f km" % (m / 1000.0) if absf(m) < 100000.0 else "%d km" % int(m / 1000.0)


## Abrechnung nach dem Flug
func _draw() -> void:
	if mode == "ergebnis" and ship != null:
		result.draw()
