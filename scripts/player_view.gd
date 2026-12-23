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
var result_lines: Array = []
var day_line := ""                  # was der Flug im Kalender gekostet hat
var messages := Messages.new()
var last_ok_frame := 0              # verhindert, dass ein Tastendruck zwei Ansichten steuert
var mode_time := 0.0
var flight_real_time := 0.0
var edits := 0

var hangar: Hangar
var flight: Flight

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


func toast(s: String, secs := 5.0, rank := Messages.EIGEN) -> void:
	messages.add(s, secs, rank, mode != "hangar")


func in_real_flight() -> bool:
	return mode == "flug" and not simulation


func launch() -> void:
	simulation = camp.is_waiting(player)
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
	flight.begin()
	flight_real_time = 0.0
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
	var safe := ship.outcome in ["recovered", "moon"]
	if not simulation:
		result_lines = prog.settle_flight(ship.max_alt, ship.flags)
		for id in mission.done:
			result_lines.append([camp.find(id)["name"], ("+%d €" % mission.pays[id][0] + ("  +%d Wissen" % mission.pays[id][1] if mission.pays[id][1] > 0 else "")) if id != "moon" else "vorläufig"])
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
		camp.after_flight(player, mission.launch_clock, ship.t)
		var days := int(camp.clocks[player] - mission.launch_clock + 0.0001)
		if camp.is_waiting(player):
			day_line = "Deine Woche %d ist damit zu Ende." % camp.week
		elif days == 0:
			day_line = "Zusatzstart: Es ist noch %s, du darfst heute nochmal starten." % Campaign.day_name(camp.clocks[player])
		else:
			day_line = "%s vergangen. Jetzt ist %s, noch %d Starts diese Woche." % ["Ein Tag ist" if days == 1 else "%d Tage sind" % days, Campaign.day_name(camp.clocks[player]), camp.starts_left(player)]
	Telemetry.note("flight_end", player, {"sim": simulation, "outcome": ship.outcome, "alt": int(ship.max_alt), "speed": snappedf(ship.impact_speed, 0.1), "flight_secs": int(ship.t), "real_secs": snappedf(flight_real_time, 0.1), "dv_left": int(ship.delta_v()), "flags": ship.flags.keys(), "contracts": mission.done, "skips": flight.skips, "heat": snappedf(ship.max_heat, 0.01), "burned": ship.burned, "money": prog.money, "wissen": prog.wissen, "body": ship.body})
	saved_state.emit()
	set_mode("ergebnis")


func _process(delta: float) -> void:
	mode_time += delta
	messages.step(delta, mode != "hangar")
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


func draw_toasts(ci: CanvasItem, bottom: float) -> void:
	var shown := messages.list.slice(-Messages.MAX_HANGAR) if mode == "hangar" else messages.ordered().slice(0, Messages.MAX_HANGAR)
	for m in messages.list:
		m["visible"] = m in shown
	for i in shown.size():
		var m: Dictionary = shown[shown.size() - 1 - i]
		var s := Messages.label(m)
		var w := minf(Widgets.text_width(s, 15) + 24.0, size.x - 12.0)
		var y := bottom - i * 28.0
		var a := clampf(m["left"], 0.0, 1.0)
		ci.draw_rect(Rect2((size.x - w) * 0.5, y - 20, w, 26), Color(0.05, 0.07, 0.12, 0.92 * a))
		ci.draw_rect(Rect2((size.x - w) * 0.5, y - 20, 3, 26), Color(color, a))
		text(ci, Vector2((size.x - w) * 0.5 + 12, y - 2), s, 15, Color(GOLD, a), HORIZONTAL_ALIGNMENT_LEFT, w - 16)


## Abrechnung nach dem Flug
func _draw() -> void:
	if mode != "ergebnis" or ship == null:
		return
	draw_rect(Rect2(Vector2.ZERO, size), Style.BACK)
	var title: String = {
		"crash": ("Verglüht bei %d m/s" if ship.burned else "Zerschellt mit %d m/s") % int(ship.impact_speed), "recovered": "Sicher zurück auf der Erde!",
		"abort": "Flug beendet", "moon": "Auf dem Mond gelandet!" if ship.crewed() else "Sonde auf dem Mond: zählt nicht als Sieg",
	}.get(ship.outcome, "")
	text(self, Vector2(0, 110), title, 28, BAD if ship.outcome == "crash" else GOOD, HORIZONTAL_ALIGNMENT_CENTER, size.x)
	text(self, Vector2(0, 142), "Maximale Höhe: %s" % dist(ship.max_alt), 17, DIM, HORIZONTAL_ALIGNMENT_CENTER, size.x)
	if simulation:
		text(self, Vector2(0, 220), "Simulatorflug: zählt nicht, kostet nichts.", 20, GOLD, HORIZONTAL_ALIGNMENT_CENTER, size.x)
	var x0 := size.x * 0.1
	for i in result_lines.size():
		var y := 195.0 + i * minf(28.0, (size.y - 330.0) / result_lines.size())
		text(self, Vector2(x0, y), result_lines[i][0], 17)
		var s: String = result_lines[i][1]
		var col := BAD if s == "verloren" or s.begins_with("Rivale") or s.begins_with("-") else (GOLD if s.begins_with("vorl") else GOOD)
		text(self, Vector2(x0, y), s, 17, col, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 2.0 * x0)
	if result_lines.is_empty() and not simulation:
		text(self, Vector2(0, 220), "Nichts Neues erreicht. Schau auf dem Auftragsbrett vorbei!", 17, DIM, HORIZONTAL_ALIGNMENT_CENTER, size.x)
	text(self, Vector2(0, size.y - 110), day_line, 17, GOLD, HORIZONTAL_ALIGNMENT_CENTER, size.x)
	text(self, Vector2(0, size.y - 70), "%s: Hangar      %s: gleiche Rakete nochmal" % [labels()["ok"], labels()["remove"]], 18, TEXT, HORIZONTAL_ALIGNMENT_CENTER, size.x)
	draw_toasts(self, size.y - 150)
