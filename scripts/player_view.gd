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
var duel_flight := false            # Übungsflug nach dem letzten Kalendertag, der fürs Duell zählt
var closing := 0.0                  # so viele Sekunden bleibt die Woche noch offen, um im Duell zu antworten (setzt main)
var used_items: Array = []
var result_lines: Array = []
var flown: Array = []               # Bauplan beim Start, für das Bild in der Abrechnung
var before := [0, 0, 0]             # Geld, Wissen und entdeckte Zonen beim Start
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
	duel_flight = false
	closing = 0.0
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
	simulation = camp.is_waiting(player)
	duel_flight = simulation and camp.tries[player] > 0
	if duel_flight:
		camp.tries[player] -= 1
	prog.levels["montag"] = int(camp.is_monday(player))
	ship = Ship.new(prog.stack, prog.levels)
	mission = Mission.new(camp, player)
	ship.depot = prog.has_module(Parts.DEPOT_LEVEL)
	if camp.open_contracts(player).any(func(c: Dictionary) -> bool: return c["type"] == "rescue"):
		ship.targets.append("notruf")
	used_items = prog.stack.filter(func(id: String) -> bool: return prog.items.has(id))
	if not simulation:
		var m := mission
		var s := ship
		ship.on_step = func(dt: float) -> void: m.step(s, dt)
	flown = prog.stack.duplicate()
	before = [prog.money, prog.wissen, prog.zones.size()]
	flight.begin()
	flight_real_time = 0.0
	if not simulation and not camp.moon_steps(player).is_empty() and ship.crewed() and ship.has_legs():
		toast("Für den Sieg fehlt vorher noch: " + " und ".join(camp.moon_steps(player)), 8.0)
	var stats := Parts.stage_stats(prog.stack, prog.levels)
	var dv := 0.0
	for st in stats:
		dv += st["dv"]
	Telemetry.note("launch", player, {"sim": simulation, "stack": prog.stack.map(func(id: String) -> String: return Parts.base_of(id)), "items": used_items.size(), "mass": snappedf(stats[0]["mass"], 0.01), "dv": int(dv), "twr": snappedf(stats[0]["twr"], 0.01), "edits": edits, "build_secs": snappedf(mode_time, 0.1), "day": camp.clocks[player]})
	edits = 0
	set_mode("flug")


func finish_flight() -> void:
	ship.on_step = Callable()
	result_lines = []
	day_line = ""
	earned = [0, 0]
	var safe := ship.outcome in ["recovered", "moon"]
	if not simulation:
		result_lines = prog.settle_flight(ship.max_alt, ship.flags)
		for id in mission.done:
			result_lines.append([camp.find(id)["name"], ("+%d €" % mission.pays[id][0] + ("  +%d Wissen" % mission.pays[id][1] if mission.pays[id][1] > 0 else "")) if id != "moon" else "vorläufig"])
		if not ship.flags.has("orbit") and ship.orbit_gap < INF and camp.find("s_orbit")["done"][player] == 0:
			result_lines.append(["Zum ersten Orbit fehlten", "%d m/s" % maxi(1, int(ship.orbit_gap))])
		var score := camp.enter_duel(player, ship)
		if score >= 0.0:
			result_lines.append(["Duell: " + Campaign.DUELS[camp.duel["kind"]]["name"], Campaign.duel_score(camp.duel, score)])
		if ship.flags.has("pick_wrack") and ship.outcome == "recovered":
			var find := camp.salvage_find(player, ship.has_trait("golden"))
			if not find.is_empty():
				result_lines.append(["Fundstück im Schrott", find["name"]])
		var bet := camp.settle_bet(player, mission.done)
		if not bet.is_empty():
			result_lines.append(bet)
		if ship.life_used != "" and prog.items.has(ship.life_used):
			result_lines.append([prog.items[ship.life_used]["name"], "Zweites Leben verbraucht"])
			prog.lose_item(ship.life_used)
			used_items.erase(ship.life_used)
		result_lines.append_array(camp.settle_items(player, used_items, ship.parts_aboard(), safe))
		earned = [prog.money - before[0], prog.wissen - before[1]]
		_add_finds()
		camp.after_flight(player, mission.launch_clock, ship.t)
		var days := int(camp.clocks[player] - mission.launch_clock + 0.0001)
		if camp.is_waiting(player):
			day_line = "Deine Woche %d ist damit zu Ende." % camp.week
		elif days == 0:
			day_line = "Zusatzstart: Es ist noch %s, du darfst heute nochmal starten." % Campaign.day_name(camp.clocks[player])
		else:
			day_line = "%s vergangen. Jetzt ist %s, noch %d Start%s diese Woche." % ["Ein Tag ist" if days == 1 else "%d Tage sind" % days, Campaign.day_name(camp.clocks[player]), camp.starts_left(player), "" if camp.starts_left(player) == 1 else "s"]
	elif duel_flight:
		var score := camp.enter_duel(player, ship)
		result_lines.append(["Duell: " + Campaign.DUELS[camp.duel["kind"]]["name"], Campaign.duel_score(camp.duel, score) if score >= 0.0 else "ungültig"])
		if score >= 0.0:
			result_lines.append(["Dein bestes Ergebnis", Campaign.duel_score(camp.duel, camp.duel["scores"][player])])
		day_line = "Noch %d Duellfl%s diese Woche." % [camp.tries[player], "ug" if camp.tries[player] == 1 else "üge"]
	Telemetry.note("flight_end", player, {"sim": simulation, "duel": duel_flight, "outcome": ship.outcome, "alt": int(ship.max_alt), "speed": snappedf(ship.impact_speed, 0.1), "flight_secs": int(ship.t), "real_secs": snappedf(flight_real_time, 0.1), "dv_left": int(ship.delta_v()), "flags": ship.flags.keys(), "contracts": mission.done, "skips": flight.skips, "heat": snappedf(ship.max_heat, 0.01), "burned": ship.burned, "money": prog.money, "wissen": prog.wissen, "body": ship.body})
	saved_state.emit()
	set_mode("ergebnis")


## Messungen schreiben ihr Wissen schon im Flug gut. Damit die Summe aufgeht, stehen sie auch in der Abrechnung.
func _add_finds() -> void:
	var rest: int = earned[1]
	for l in result_lines:
		var sum := Result.amounts(l[1])
		if not sum.is_empty():
			rest -= sum[1]
	var zones := prog.zones.keys().slice(before[2])
	if rest <= 0 or zones.is_empty():
		return
	var label := "%d Entdeckungen" % zones.size()
	if zones.size() == 1:
		for z in Parts.ZONES:
			if z["id"] == zones[0]:
				label = "Entdeckung: " + z["name"]
	result_lines.append([label, "+%d Wissen" % rest])


## Warum die Rakete verloren ist: [groß, darunter, Zusatz für die Überschrift der Abrechnung]
func crash_cause() -> Array:
	var v := int(ship.impact_speed)
	if ship.burned:
		return ["Verglüht", "bei %d m/s in %s Höhe" % [v, dist(ship.altitude())], " bei %d m/s" % v]
	var limit: float = ship.bottom()["leg_limit"] if ship.bottom()["legs"] else 6.0
	if ship.chute_open > 0.5:
		limit = maxf(limit, 13.0)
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
		elif pressed("remove") and prog.launch_problem() == "":
			if camp.launch_blocked(player):
				toast("Sturm: heute keine Starts")
			else:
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
