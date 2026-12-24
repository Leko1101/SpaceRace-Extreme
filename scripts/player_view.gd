extends Control
## Eine Bildschirmhälfte: schaltet zwischen Hangar, Flug und Abrechnung um.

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

const COLORS: Array[Color] = Style.PLAYERS
const TEXT := Style.TEXT
const DIM := Style.DIM
const GOOD := Style.GOOD
const BAD := Style.BAD
const GOLD := Style.GOLD

signal saved_state

var player := 0
var camp: Campaign
var sfx: Node = null
var active := false

var mode := "hangar"                # hangar, flug, ergebnis
var ship: Ship = null
var mission: Mission = null
var simulation := false             # Übungsflug: zählt nicht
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
	set_mode("hangar")


func set_mode(m: String) -> void:
	Telemetry.note("mode", player, {"from": mode, "to": m, "secs": snappedf(mode_time, 0.1), "sim": simulation})
	if mode == "flug":
		messages.end_flight()
	mode = m
	mode_time = 0.0
	last_ok_frame = Engine.get_process_frames()
	hangar.visible = mode == "hangar"
	flight.visible = mode == "flug"
	flight.panel.visible = flight.visible
	ash.visible = mode == "ergebnis" and ship != null and ship.outcome == "crash" and ship.burned
	ash.queue_redraw()
	sound("click")


func reset() -> void:
	ship = null
	mission = null
	simulation = false
	messages.list.clear()
	hangar.reset()
	set_mode("hangar")


## Tasten gelten erst im Bild nach einem Ansichtswechsel.
func pressed(action: String) -> bool:
	return active and Engine.get_process_frames() > last_ok_frame and Controls.pressed(player, action)


func held(action: String) -> bool:
	return active and Controls.held(player, action)


func labels() -> Dictionary:
	return Controls.labels(player)


func sound(s: String) -> void:
	if sfx and active:
		sfx.play(s)


func toast(s: String, secs := 5.0, rank := Messages.EIGEN, tone := "") -> void:
	messages.add(s, secs, rank, true, tone)


func in_real_flight() -> bool:
	return mode == "flug" and not simulation


func launch() -> void:
	simulation = camp.starts_left(player) <= 0
	used_items = prog.stack.filter(func(id: String) -> bool: return prog.items.has(id))
	if not simulation:
		camp.launch(player, used_items + prog.modules_aboard())
		if prog.moon_fuel:
			camp.team.goods["treibstoff"] -= 1
	# eigene Kopie: Was der andere während des Fluges erforscht, wirkt erst beim nächsten Start
	var levels: Dictionary = prog.levels.duplicate()
	levels["montag"] = int(camp.is_monday())
	pilot = camp.team.crew.pilot(player, camp.week) if Parts.base_of(prog.stack[0]) != "sonde" else ""
	levels["sparsam"] = camp.team.crew.thrift(pilot) + (prog.fuel_bonus() if prog.moon_fuel else 0.0)
	ship = Ship.new(prog.stack, levels)
	ship.soft = camp.team.crew.soft(pilot)
	ship.berth = camp.team.station.berth
	ship.site = camp.team.base.site
	ship.moon = camp.moon_info
	ship.epoch = maxf(camp.time, camp.day() * Campaign.DAY) if simulation else camp.aloft[player]["start"]
	mission = Mission.new(camp, player)
	mission.pilot = pilot
	var there := camp.team.station.measure(camp.team.station.built())
	ship.depot = there["tank"] / 100.0
	if camp.open_contracts().any(func(c: Dictionary) -> bool: return c["type"] == "rescue"):
		ship.targets.append("notruf")
	if not simulation:
		var m := mission
		var s := ship
		ship.claim = func(what: String) -> bool: return camp.claim(player, what)
		ship.on_step = func(dt: float) -> void: m.step(s, dt)
	flown = prog.stack.duplicate()
	flight.begin()
	flight_real_time = 0.0
	var stats := Parts.stage_stats(prog.stack, levels)
	var dv := 0.0
	for st in stats:
		dv += st["dv"]
	Telemetry.note("launch", player, {"sim": simulation, "stack": prog.stack.map(func(id: String) -> String: return Parts.base_of(id)), "items": used_items.size(), "mass": snappedf(stats[0]["mass"], 0.01), "dv": int(dv), "twr": snappedf(stats[0]["twr"], 0.01), "edits": edits, "build_secs": snappedf(mode_time, 0.1), "day": camp.day()})
	edits = 0
	if prog.moon_fuel and camp.team.goods["treibstoff"] <= 0:
		prog.moon_fuel = false
	set_mode("flug")


func finish_flight() -> void:
	ship.on_step = Callable()
	ship.claim = Callable()
	result_lines = []
	day_line = ""
	earned = [0, 0]
	var safe := ship.outcome in ["recovered", "moon"]
	if not simulation:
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
		if ship.flags.has("dock_module"):
			result_lines.append(["Angedockt", camp.team.station.find(ship.flags["dock_module"]).get("name", "Modul")])
		if ship.flags.has("module_down"):
			var m: Dictionary = camp.team.base.find(ship.flags["module_down"])
			result_lines.append([m.get("name", "Modul"), "kommt mit dem Rover" if m.get("state", "") == "unterwegs" else ("Punktlandung" if m.get("fine", false) else "steht auf dem Mond")])
		if not ship.cargo.is_empty():
			var goods := Campaign.Base.list_text(ship.cargo)
			if ship.outcome == "recovered":
				camp.bring_home(player, ship.drop_cargo())
				result_lines.append(["Waren vom Mond", goods])
			elif ship.outcome == "moon":
				camp.return_goods(player, ship.drop_cargo())
			else:
				result_lines.append(["Waren verloren", goods])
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
	if ship.docking != null:
		return ["Station gerammt", "mit %.1f m/s, abprallen geht bis %d m/s" % [ship.impact_speed, int(Ship.Docking.CRASH)], " an der Station"]
	if ship.flags.has("hit_base"):
		return ["Auf die Basis gestürzt", "der Landeplatz liegt rechts daneben", " auf eurer Mondbasis"]
	if ship.flags.has("wall"):
		return ["Gegen den Fels geflogen", "mit %d m/s, abprallen geht bis 4 m/s" % v, " im Schacht"]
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
	messages.step(delta)
	if mode == "flug":
		flight_real_time += delta
	if mode == "ergebnis":
		if pressed("ok"):
			ship = null
			set_mode("hangar")
		elif pressed("remove") and camp.launch_problem(player) == "":
			launch()
	var power := 0.0
	if mode == "flug" and active and ship and ship.outcome == "" and ship.thrust_now > 0.0:
		power = 0.25 + 0.5 * clampf(ship.thrust_now / 300.0, 0.0, 1.0)
		Controls.rumble(player, 0.15 * power, 0.35 * power, 0.1)
	if sfx:
		sfx.set_engine(player, power)
	queue_redraw()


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
