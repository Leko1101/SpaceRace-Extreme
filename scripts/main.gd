extends Node
## Geteilter Bildschirm, Wochenwechsel, Speichern, Pause, Ende und Bilanz.

const PlayerView = preload("res://scripts/player_view.gd")
const Campaign = preload("res://scripts/campaign.gd")
const Controls = preload("res://scripts/controls.gd")
const Telemetry = preload("res://scripts/telemetry.gd")
const Sfx = preload("res://scripts/sfx.gd")
const Menu = preload("res://scripts/menu.gd")
const Draft = preload("res://scripts/draft.gd")
const Style = preload("res://scripts/style.gd")
const Report = preload("res://scripts/report.gd")
const Summary = preload("res://scripts/summary.gd")
const Joint = preload("res://scripts/joint.gd")
const Ending = preload("res://scripts/ending.gd")
const Lang = preload("res://scripts/lang.gd")
const Pilot = preload("res://scripts/pilot.gd")
const School = preload("res://scripts/school.gd")

const SAVE_PATH := "user://kampagne.json"
const BACKUP_PATH := "user://kampagne_davor.json"   # letzter Stand vor "Neues Spiel" oder "Laden"
const SETTINGS_PATH := "user://einstellungen.cfg"
const SLOTS := 3
const PLAYERS_FOLDER := "SpaceRace Koop"   # Ordner der Version, die am Spieleabend läuft. Hier wird nur gelesen
const READING := 30.0               # so lange wartet das Wochenende höchstens, bis alle Abrechnungen gelesen sind
const COLORS := PlayerView.COLORS

var camp: Campaign
var views: Array[PlayerView] = []
var overlay: Control
var sfx: Node
var menu: Menu
var draft: Draft
var volume := 100
var computer := [Pilot.NAVI, Pilot.NAVI]      # Stufe des Bordcomputers je Person, siehe pilot.gd
var state := "titel"                # titel, spiel, bericht, auswahl, ende, bilanz, pause
var paused_state := "spiel"         # wohin es nach der Pause zurückgeht
var parked := false                 # wartet hinter dem Titelbild eine Runde aus der Pause? Siehe to_title()
var wait := 0.0
var has_save := false
var too_new := false               # der automatische Stand stammt aus einer neueren Version und bleibt liegen
var play_time := 0.0
var snapshot := 0.0
var report := {}
var report_view := Report.new()
var summary := Summary.new()
var ending := Ending.new()          # das Sternenschiff fliegt los, zwischen dem letzten Bericht und der Bilanz
var joint := Joint.new()            # das gemeinsame Manöver, wird nie gespeichert
var school := false                 # die Flugschule läuft: Beide üben in eigenen Runden, nichts davon wird gespeichert
var before_school := ""             # die Runde von vorher, wie im Spielstand


func _ready() -> void:
	Controls.find_pad()
	Input.joy_connection_changed.connect(_on_joy_changed)
	_adopt()
	Telemetry.open_session()
	sfx = Sfx.new()
	add_child(sfx)
	camp = Campaign.new()
	has_save = load_game()
	for i in 2:
		var v := PlayerView.new()
		v.player = i
		v.camp = camp
		v.joint = joint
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
	summary.main = self
	ending.main = self
	add_child(overlay)
	draft = Draft.new()
	draft.main = self
	add_child(draft)
	menu = Menu.new()
	menu.main = self
	add_child(menu)
	var cfg := ConfigFile.new()
	var stored := cfg.load(SETTINGS_PATH) == OK
	# SPRACHE=en stellt die Sprache nur für diesen Lauf ein, für Tests und Bilder
	Lang.choose(OS.get_environment("SPRACHE") if OS.has_environment("SPRACHE") else str(cfg.get_value("text", "sprache", "de")))
	if stored:
		set_volume(int(cfg.get_value("ton", "lautstaerke", 100)))
	for p in 2:
		var how := str(cfg.get_value("bordcomputer", "spieler%d" % (p + 1), Pilot.NAVI))
		views[p].set_computer(how if how in Pilot.MODES else Pilot.NAVI)
		computer[p] = views[p].computer
	get_viewport().size_changed.connect(_layout)
	_layout()
	menu.open("titel")


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and state != "titel":
		save_game()


func _exit_tree() -> void:
	joint.reset()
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
			if not school:
				play_time += delta
			joint.frame(delta)
			for v in views:
				v.step_joint(delta)
			if school:
				if views.any(func(v: PlayerView) -> bool: return v.school.closed) and views.all(func(v: PlayerView) -> bool: return v.school.closed or not v.school.touched):
					leave_school()
			else:
				_run_campaign(delta)
			if state == "spiel" and _any("menu"):
				pause_game()
		"bericht":
			report_view.step(delta)
			if wait > 0.8 and _any("ok"):
				_start()
			elif _any("menu"):
				pause_game()
		"auswahl":
			draft.step(delta)
			if state == "auswahl" and _any("menu"):
				pause_game()
		"ende":
			ending.step(delta)
			if ending.press():
				_start()
		"bilanz":
			summary.step(delta)
			if _any("ok") and summary.press():
				state = "titel"
				has_save = true
				menu.open("titel")
	overlay.queue_redraw()


func _run_campaign(delta: float) -> void:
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
			Telemetry.note("state", i, {"money": p.money, "wissen": p.wissen, "earned": p.earned, "sats": p.sats, "week": camp.week, "day": camp.day(), "mode": views[i].mode, "play_time": int(play_time)})
	if camp.week_finished() and not views.any(_busy):
		report = camp.next_week()
		_flush_log()
		Telemetry.note("week", -1, {"week": camp.week, "play_time": int(play_time)})
		_pause("bericht")
		report_view.open()
		sfx.play("buy")
		save_game()


## Fliegt noch oder liest gerade die Abrechnung.
func _busy(v: PlayerView) -> bool:
	return v.in_real_flight() or v.mode == "ergebnis" and not v.simulation and v.mode_time < READING


func _flush_log() -> void:
	for e in camp.log_events:
		Telemetry.note(e[0], e[1], e[2])
	camp.log_events.clear()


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
	else:
		_start()


## Weiterspielen auf dem Titelbild. Wer aus der Pause dorthin kam, macht genau da weiter, auch mitten im Flug.
func continue_game() -> void:
	if parked:
		parked = false
		resume()
		return
	_close_menu()
	_start()


## Aus der Pause auf das Titelbild. Die Runde ist gespeichert und bleibt daneben stehen, bis jemand etwas anderes anfängt.
func to_title() -> void:
	if not write_save(SAVE_PATH):
		menu.message = "Speichern hat nicht geklappt!"
		return
	has_save = true
	parked = true
	state = "titel"
	Telemetry.note("title", -1, {"from": paused_state})
	menu.open("titel")


func start_new() -> void:
	_close_menu()
	new_game()
	_start()


## Öffnet die Flugschule. Jede Hälfte übt in ihrer eigenen Runde, damit sich niemand in die Quere kommt.
func start_school() -> void:
	before_school = JSON.stringify({"time": play_time, "campaign": camp.to_dict()})
	Telemetry.note("school", -1, {"step": "auf"})
	school = true
	Telemetry.school = true
	joint.reset()
	for v in views:
		v.camp = School.campaign()
		v.school = School.new(v)
		v.reset()
	camp = views[0].camp
	_close_menu()
	_start()


## Zurück auf das Titelbild, mit der Runde von vorher.
func leave_school() -> void:
	school = false
	Telemetry.school = false
	Telemetry.note("school", -1, {"step": "zu"})
	for v in views:
		v.school = null
	_use(JSON.parse_string(before_school))
	_pause("titel")
	for i in 2:
		sfx.set_engine(i, 0.0)
	menu.open("titel")


func load_slot(path: String) -> bool:
	var data := _read(path)
	if data.is_empty() or _rules(data) > known_rules():
		return false
	if state == "pause":
		save_game()
	_keep_backup()
	_close_menu()
	_keep_old(data)
	_use(data)
	save_game()
	has_save = true
	too_new = false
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
	_keep_setting("ton", "lautstaerke", volume)


## Gilt sofort, auch mitten im Flug.
func set_computer(player: int, how: String) -> void:
	computer[player] = how
	views[player].set_computer(how)
	_keep_setting("bordcomputer", "spieler%d" % (player + 1), how)


func set_language(lang: String) -> void:
	Lang.choose(lang)
	_keep_setting("text", "sprache", Lang.now)


## Ändert eine Einstellung und lässt die anderen stehen.
func _keep_setting(section: String, key: String, value: Variant) -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value(section, key, value)
	cfg.save(SETTINGS_PATH)


func _any(action: String) -> bool:
	return Controls.pressed(0, action) or Controls.pressed(1, action)


func _start() -> void:
	if camp.over:
		draft.visible = false       # sie liegt über dem Ende, wenn der Stand aus einer Besprechung geladen wurde
		if not state in ["ende", "bilanz"] and Ending.due(camp):
			_pause("ende")
			ending.open()
			return
		if state != "bilanz":
			Telemetry.note("end", -1, {"play_time": int(play_time), "flights": [camp.progs[0].flights, camp.progs[1].flights], "earned": camp.team.earned})
		_pause("bilanz")
		summary.open()
		sfx.play("win")
		return
	if camp.plan["stage"] != "fertig":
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
	too_new = false
	_use({})
	save_game()


## Setzt eine Kampagne ein, ohne Daten eine neue.
func _use(data: Dictionary) -> void:
	parked = false
	play_time = float(data.get("time", 0.0))
	camp = Campaign.new()
	if data.has("campaign"):
		camp.from_dict(data["campaign"])
	joint.reset()
	for v in views:
		v.camp = camp
		v.reset()


## Holt beim ersten Start die Spielstände der Version vom Spieleabend. Kopiert nur, dort ändert sich nichts.
func _adopt() -> void:
	var own := OS.get_user_data_dir()
	var other := own.get_base_dir().path_join(PLAYERS_FOLDER)
	if other == own or not DirAccess.dir_exists_absolute(other):
		return
	var files := [SAVE_PATH, BACKUP_PATH, SETTINGS_PATH] + range(SLOTS).map(slot_path)
	if files.any(func(p: String) -> bool: return FileAccess.file_exists(p)):
		return
	for p: String in files:
		var from := other.path_join(p.get_file())
		if FileAccess.file_exists(from):
			DirAccess.copy_absolute(from, ProjectSettings.globalize_path(p))


## Stand der Regeln, den diese Version schreibt.
func known_rules() -> int:
	return int(Campaign.new().to_dict()["rules"])


func _rules(data: Dictionary) -> int:
	return int(data["campaign"].get("rules", 0)) if not data.is_empty() else known_rules()


func is_newer(path: String) -> bool:
	return _rules(_read(path)) > known_rules()


## Liegt hier ein Stand mit anderen Regeln? Den ersetzt das Spiel nie ohne Nachfrage.
func is_foreign(path: String) -> bool:
	return _rules(_read(path)) != known_rules()


func old_path(rules: int) -> String:
	return "user://kampagne_regeln_%d.json" % rules


## Der Stand vor dem letzten Wechsel auf neuere Regeln, "" wenn es keinen gibt.
func last_old() -> String:
	for r in range(known_rules() - 1, 0, -1):
		if FileAccess.file_exists(old_path(r)):
			return old_path(r)
	return ""


## Gleich wird ein Stand mit älteren Regeln umgestellt. Der erste bleibt so liegen, wie er war.
func _keep_old(data: Dictionary) -> void:
	var path := old_path(_rules(data))
	if _rules(data) < known_rules() and not FileAccess.file_exists(path):
		var f := FileAccess.open(path, FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify(data))


func _keep_backup() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.rename_absolute(ProjectSettings.globalize_path(SAVE_PATH), ProjectSettings.globalize_path(BACKUP_PATH))


func save_game() -> void:
	if school:
		return
	write_save(SAVE_PATH)


func slot_path(i: int) -> String:
	return "user://speicherplatz_%d.json" % (i + 1)


func write_save(path: String) -> bool:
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
	if _rules(data) > known_rules():
		return "aus einer neueren Version"
	var when: String = data.get("saved", "")
	var minutes := int(float(data.get("time", 0.0)) / 60.0)
	return "Woche %d, %d Minute%s gespielt" % [int(data["campaign"]["week"]), minutes, "" if minutes == 1 else "n"] + (", %s.%s. %s" % [when.substr(8, 2), when.substr(5, 2), when.substr(11, 5)] if when.length() >= 16 else "")


func load_game() -> bool:
	var data := _read(SAVE_PATH)
	too_new = _rules(data) > known_rules()
	if data.is_empty() or too_new:
		return false
	_keep_old(data)
	play_time = float(data.get("time", 0.0))
	camp.from_dict(data["campaign"])
	return true


func _draw_overlay() -> void:
	var s := overlay.size
	overlay.draw_rect(Rect2(s.x * 0.5 - 2, 0, 4, s.y), Style.DIVIDER)
	match state:
		"bericht": report_view.draw()
		"ende": ending.draw()
		"bilanz": summary.draw()
