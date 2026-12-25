extends Node
## Split Screen, Wochenwechsel, Speichern, Pause und Siegerbildschirm.

const PlayerView = preload("res://scripts/player_view.gd")
const Campaign = preload("res://scripts/campaign.gd")
const Controls = preload("res://scripts/controls.gd")
const Telemetry = preload("res://scripts/telemetry.gd")
const Sfx = preload("res://scripts/sfx.gd")
const Menu = preload("res://scripts/menu.gd")
const Draft = preload("res://scripts/draft.gd")
const Style = preload("res://scripts/style.gd")
const Report = preload("res://scripts/report.gd")
const Victory = preload("res://scripts/victory.gd")

const SAVE_PATH := "user://kampagne.json"
const BACKUP_PATH := "user://kampagne_davor.json"   # letzter Stand vor "Neues Spiel" oder "Laden"
const SETTINGS_PATH := "user://einstellungen.cfg"
const SLOTS := 3
const ANSWER := 45.0                # so lange bleibt die Woche offen, wenn jemand im Duell noch antworten kann
const DUEL_LIMIT := 180.0           # länger hält ein Duellflug das Wochenende nicht auf
const COLORS := PlayerView.COLORS

var camp: Campaign
var views: Array[PlayerView] = []
var overlay: Control
var sfx: Node
var menu: Menu
var draft: Draft
var volume := 100
var state := "titel"                # titel, spiel, bericht, auswahl, sieg, pause
var paused_state := "spiel"         # wohin es nach der Pause zurückgeht
var wait := 0.0
var has_save := false
var play_time := 0.0
var snapshot := 0.0
var closing := ANSWER
var report := {}
var report_view := Report.new()
var victory := Victory.new()


func _ready() -> void:
	Controls.find_pad()
	Input.joy_connection_changed.connect(_on_joy_changed)
	Telemetry.open_session()
	sfx = Sfx.new()
	add_child(sfx)
	camp = Campaign.new()
	has_save = load_game()
	for i in 2:
		var v := PlayerView.new()
		v.player = i
		v.camp = camp
		v.sfx = sfx
		v.mouse_filter = Control.MOUSE_FILTER_PASS if i == 0 else Control.MOUSE_FILTER_IGNORE
		v.saved_state.connect(save_game)
		add_child(v)
		views.append(v)
	overlay = Control.new()
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	overlay.draw.connect(_draw_overlay)
	report_view.main = self
	victory.main = self
	add_child(overlay)
	draft = Draft.new()
	draft.main = self
	add_child(draft)
	menu = Menu.new()
	menu.main = self
	add_child(menu)
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		set_volume(int(cfg.get_value("ton", "lautstaerke", 100)))
	get_viewport().size_changed.connect(_layout)
	_layout()
	menu.open("titel")


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and state != "titel" and state != "sieg":
		save_game()


func _exit_tree() -> void:
	Telemetry.close()


func _on_joy_changed(_device: int, _connected: bool) -> void:
	var had := Controls.has_pad()
	Controls.find_pad()
	if had and not Controls.has_pad() and state == "spiel":
		pause_game("Controller getrennt: wieder einschalten und weiterspielen")


func _layout() -> void:
	var s := get_viewport().get_visible_rect().size
	for i in 2:
		views[i].position = Vector2(s.x * 0.5 * i, 0)
		views[i].size = Vector2(s.x * 0.5, s.y)
	overlay.size = s
	menu.size = s
	draft.size = s


func _process(delta: float) -> void:
	wait += delta
	match state:
		"titel", "pause":
			menu.step(delta)
		"spiel":
			play_time += delta
			_run_campaign(delta)
			if state == "spiel" and _any("menu"):
				pause_game()
		"bericht":
			report_view.step(delta)
			if wait > 1.0 and _any("ok"):
				# der erste Druck deckt nur auf, damit niemand ein Ergebnis verpasst
				if not report_view.done():
					report_view.skip()
				elif report_view.finished > 0.3:
					_start()
			elif _any("menu"):
				pause_game()
		"auswahl":
			draft.step(delta)
			if state == "auswahl" and _any("menu"):
				pause_game()
		"sieg":
			victory.step(delta)
			if _any("ok") and victory.press():
				new_game()
				_start()
	overlay.queue_redraw()


func _run_campaign(delta: float) -> void:
	for v in views:
		if v.in_real_flight() and v.ship:
			camp.clocks[v.player] = v.mission.clock(v.ship)
	camp.settle()
	for n in camp.news:
		for v in views:
			if n[0] < 0 or n[0] == v.player:
				v.toast(n[1], 6.0)
	camp.news.clear()
	_flush_log()
	snapshot -= delta
	if snapshot <= 0.0:
		snapshot = 20.0
		for i in 2:
			var p := camp.progs[i]
			Telemetry.note("state", i, {"money": p.money, "wissen": p.wissen, "earned": p.earned, "sats": p.sats, "week": camp.week, "day": snappedf(camp.clocks[i], 0.01), "mode": views[i].mode, "play_time": int(play_time)})
	if camp.winner >= 0:
		_win()
	elif camp.week_finished() and not views[0].in_real_flight() and not views[1].in_real_flight() and _duel_over(delta):
		report = camp.next_week()
		_flush_log()
		Telemetry.note("week", -1, {"week": camp.week, "play_time": int(play_time)})
		_pause("bericht")
		report_view.open()
		sfx.play("buy")
		save_game()


## Wer im Duell hinten liegt, darf vor dem Wochenbericht noch antworten. Ohne offenes Duell geht es sofort weiter.
func _duel_over(delta: float) -> bool:
	var flying := views.any(func(v: PlayerView) -> bool: return v.mode == "flug" and v.duel_flight and v.flight_real_time < DUEL_LIMIT)
	var open := range(2).filter(func(i: int) -> bool: return camp.chasing(i))
	closing = ANSWER if flying else closing - delta
	for i in 2:
		views[i].closing = closing if i in open and not flying else 0.0
	if flying or (closing > 0.0 and not open.is_empty()):
		return false
	closing = ANSWER
	for v in views:
		v.closing = 0.0
	return true


func _flush_log() -> void:
	for e in camp.log_events:
		Telemetry.note(e[0], e[1], e[2])
	camp.log_events.clear()


func _win() -> void:
	Telemetry.note("win", camp.winner, {"week": camp.week, "play_time": int(play_time), "flights": [camp.progs[0].flights, camp.progs[1].flights]})
	_pause("sieg")
	victory.open()
	sfx.play("win")
	has_save = false
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))


func _pause(new_state: String) -> void:
	state = new_state
	wait = 0.0
	for v in views:
		v.active = false


func pause_game(note := "") -> void:
	paused_state = state
	_pause("pause")
	for i in 2:
		views[i].process_mode = Node.PROCESS_MODE_DISABLED
		sfx.set_engine(i, 0.0)
	Telemetry.note("pause", -1, {"note": note})
	menu.open("pause", note)


## Schließt das Menü und gibt die Ansichten wieder frei.
func _close_menu() -> void:
	menu.open("")
	for v in views:
		v.process_mode = Node.PROCESS_MODE_INHERIT


func resume() -> void:
	_close_menu()
	if paused_state in ["bericht", "auswahl"]:
		state = paused_state
		wait = 10.0
		if state == "bericht":
			report_view.skip()
	else:
		_start()


func continue_game() -> void:
	_close_menu()
	_start()


func start_new() -> void:
	_close_menu()
	new_game()
	_start()


func load_slot(path: String) -> bool:
	var data := _read(path)
	if data.is_empty():
		return false
	if state == "pause":
		save_game()
	_keep_backup()
	_close_menu()
	_use(data)
	save_game()
	has_save = true
	Telemetry.note("load", -1, {"week": camp.week})
	_start()
	return true


func quit_game() -> void:
	if state == "pause":
		save_game()
	get_tree().quit()


func set_volume(v: int) -> void:
	volume = clampi(v, 0, 100)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume / 100.0, 0.0001)))
	var cfg := ConfigFile.new()
	cfg.set_value("ton", "lautstaerke", volume)
	cfg.save(SETTINGS_PATH)


func _any(action: String) -> bool:
	return Controls.pressed(0, action) or Controls.pressed(1, action)


func _start() -> void:
	if camp.draft["stage"] != "fertig":
		_pause("auswahl")
		draft.open()
		return
	draft.visible = false
	Telemetry.note("play", -1, {"continued": has_save, "week": camp.week, "pad": Controls.has_pad()})
	state = "spiel"
	# Erst im nächsten Bild aktivieren, damit derselbe Tastendruck nicht gleich weiterwirkt.
	await get_tree().process_frame
	for v in views:
		v.active = true


func leave_draft() -> void:
	_start()


func new_game() -> void:
	_keep_backup()
	_use({})
	save_game()


## Setzt eine Kampagne ein, ohne Daten eine neue.
func _use(data: Dictionary) -> void:
	play_time = float(data.get("time", 0.0))
	camp = Campaign.new()
	if data.has("campaign"):
		camp.from_dict(data["campaign"])
	for v in views:
		v.camp = camp
		v.reset()


func _keep_backup() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.rename_absolute(ProjectSettings.globalize_path(SAVE_PATH), ProjectSettings.globalize_path(BACKUP_PATH))


func save_game() -> void:
	write_save(SAVE_PATH)


func slot_path(i: int) -> String:
	return "user://speicherplatz_%d.json" % (i + 1)


func write_save(path: String) -> bool:
	if camp.winner >= 0:
		return false
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify({"time": play_time, "saved": Time.get_datetime_string_from_system(false, true), "campaign": camp.to_dict()}))
	return true


func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	return data if data is Dictionary and data.has("campaign") else {}


## Kurzbeschreibung eines Spielstands, leer wenn es keinen gibt.
func save_info(path: String) -> String:
	var data := _read(path)
	if data.is_empty():
		return ""
	var when: String = data.get("saved", "")
	var minutes := int(float(data.get("time", 0.0)) / 60.0)
	return "Woche %d, %d Minute%s gespielt" % [int(data["campaign"]["week"]), minutes, "" if minutes == 1 else "n"] + (", %s.%s. %s" % [when.substr(8, 2), when.substr(5, 2), when.substr(11, 5)] if when.length() >= 16 else "")


func load_game() -> bool:
	var data := _read(SAVE_PATH)
	if data.is_empty():
		return false
	play_time = float(data.get("time", 0.0))
	camp.from_dict(data["campaign"])
	return true


func _draw_overlay() -> void:
	var s := overlay.size
	overlay.draw_rect(Rect2(s.x * 0.5 - 2, 0, 4, s.y), Style.DIVIDER)
	match state:
		"bericht": report_view.draw()
		"sieg": victory.draw()
