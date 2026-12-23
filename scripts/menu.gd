extends Control
## Titel- und Pausenmenü: Speichern, Laden, Einstellungen, Steuerung, Beenden.
## Beide Spieler können es bedienen, Spieler 1 auch mit der Maus.

const Controls = preload("res://scripts/controls.gd")
const Style = preload("res://scripts/style.gd")
const Widgets = preload("res://scripts/widgets.gd")

const TEXT := Style.TEXT
const DIM := Style.DIM
const GOLD := Style.GOLD
const GOOD := Style.GOOD
const ROW := 46.0

var main                            # main.gd (ohne Typ wegen gegenseitigem Laden)
var page := ""                      # "" = geschlossen, titel, pause, speichern, laden, neu, steuerung
var home := "titel"                 # Seite, zu der „Zurück“ führt
var items: Array = []               # [Text, Callable, Zusatz, Callable für links/rechts]
var cursor := 0
var age := 0.0
var message := ""


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP


func open(p: String, note := "") -> void:
	page = p
	if p in ["titel", "pause"]:
		home = p
	visible = p != ""
	cursor = 0
	age = 0.0
	message = note
	_build()
	queue_redraw()


func _build() -> void:
	items = []
	match page:
		"titel":
			if main.has_save:
				items.append(["Weiterspielen", main.continue_game, "Woche %d" % main.camp.week])
			items.append(["Neues Spiel", _new])
			items.append(["Spielstand laden", open.bind("laden")])
			items.append(["Steuerung", open.bind("steuerung")])
			items.append(["Lautstärke", _volume.bind(1), "‹ %d %% ›" % main.volume, _volume])
			items.append(["Vollbild", _fullscreen, "an" if _is_full() else "aus"])
			items.append(["Beenden", main.quit_game])
		"pause":
			items.append(["Weiterspielen", main.resume])
			items.append(["Speichern", open.bind("speichern")])
			items.append(["Spielstand laden", open.bind("laden")])
			items.append(["Steuerung", open.bind("steuerung")])
			items.append(["Lautstärke", _volume.bind(1), "‹ %d %% ›" % main.volume, _volume])
			items.append(["Vollbild", _fullscreen, "an" if _is_full() else "aus"])
			items.append(["Neues Spiel", _new])
			items.append(["Speichern und beenden", main.quit_game])
		"speichern":
			for i in main.SLOTS:
				items.append(["Platz %d" % (i + 1), _save.bind(i), main.save_info(main.slot_path(i))])
			items.append(["Zurück", _back])
		"laden":
			for s in [["Automatisch gespeichert", main.SAVE_PATH], ["Stand davor", main.BACKUP_PATH]]:
				if main.save_info(s[1]) != "":
					items.append([s[0], _load.bind(s[1]), main.save_info(s[1])])
			for i in main.SLOTS:
				if main.save_info(main.slot_path(i)) != "":
					items.append(["Platz %d" % (i + 1), _load.bind(main.slot_path(i)), main.save_info(main.slot_path(i))])
			if items.is_empty():
				message = "Noch kein Spielstand vorhanden"
			items.append(["Zurück", _back])
		"neu":
			items.append(["Nein, zurück", _back])
			items.append(["Ja, neu anfangen", main.start_new])
		"steuerung":
			items.append(["Zurück", _back])
	cursor = clampi(cursor, 0, maxi(0, items.size() - 1))


func _new() -> void:
	if home == "pause" or main.has_save:
		open("neu")
	else:
		main.start_new()


func _back() -> void:
	open(home)


func _save(i: int) -> void:
	message = "Gespeichert auf Platz %d" % (i + 1) if main.write_save(main.slot_path(i)) else "Speichern hat nicht geklappt!"
	_build()


func _load(path: String) -> void:
	if not main.load_slot(path):
		message = "Dieser Spielstand lässt sich nicht laden"


func _volume(dir: int) -> void:
	main.set_volume(posmod(main.volume + dir * 10, 110))
	_build()


func _is_full() -> bool:
	return DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]


func _fullscreen() -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if _is_full() else DisplayServer.WINDOW_MODE_FULLSCREEN)
	_build()


func _any(action: String) -> bool:
	return Controls.pressed(0, action) or Controls.pressed(1, action)


## Wird von main.gd aufgerufen, damit eine Taste nie zugleich öffnet und schließt.
func step(delta: float) -> void:
	age += delta
	queue_redraw()
	if age < 0.15 or items.is_empty():
		return
	var dy := int(_any("down")) - int(_any("up"))
	if dy != 0:
		cursor = posmod(cursor + dy, items.size())
		main.sfx.play("click")
	var dx := int(_any("right")) - int(_any("left"))
	if dx != 0 and items[cursor].size() > 3:
		items[cursor][3].call(dx)
		main.sfx.play("click")
	elif _any("ok"):
		main.sfx.play("click")
		items[cursor][1].call()
	elif _any("menu") or _any("remove"):
		if page == "pause":
			main.resume()
		elif page != "titel":
			_back()


func _row_rect(i: int) -> Rect2:
	var w := minf(620.0, size.x - 40.0)
	var top := size.y * 0.5 - items.size() * ROW * 0.5 + 60.0
	if page == "steuerung":
		top = size.y - 74.0
	return Rect2((size.x - w) * 0.5, top + i * ROW, w, ROW - 6.0)


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouse) or page == "":
		return
	for i in items.size():
		if _row_rect(i).has_point(event.position):
			cursor = i
			if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and age > 0.15:
				main.sfx.play("click")
				items[i][1].call()
			break
	accept_event()


func _text(pos: Vector2, s: String, px: int, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT, w := -1.0) -> void:
	Widgets.text(self, pos, s, px, col, align, w)


func _draw() -> void:
	if page == "":
		return
	draw_rect(Rect2(Vector2.ZERO, size), Style.BACK_MENU if home == "titel" else Color(Style.VEIL, 0.93))
	var center := HORIZONTAL_ALIGNMENT_CENTER
	if page == "titel":
		draw_circle(Vector2(size.x * 0.82, size.y * 0.16), 56, Style.MOON)
		draw_circle(Vector2(size.x * 0.8, size.y * 0.14), 11, Style.CRATER)
		draw_circle(Vector2(size.x * 0.84, size.y * 0.19), 8, Style.CRATER)
		_text(Vector2(0, 104), "BAU UND START", 60, TEXT, center, size.x)
		_text(Vector2(0, 142), "Aufträge, Schwarzmarkt und ein Ziel: als Erster auf dem Mond landen", 20, DIM, center, size.x)
		_text(Vector2(0, 184), "Spieler 1: Tastatur und Maus", 18, main.COLORS[0], center, size.x)
		var pad := "Controller (%s)" % Controls.pad_name() if Controls.has_pad() else "kein Controller gefunden, Ersatztasten rechts auf der Tastatur"
		_text(Vector2(0, 210), "Spieler 2: " + pad, 18, main.COLORS[1], center, size.x)
		_text(Vector2(0, size.y - 14), "Playtest-Daten werden nur auf diesem Rechner gespeichert", 13, Style.FOOTNOTE, center, size.x)
	else:
		var title: String = {"pause": "PAUSE", "speichern": "SPEICHERN", "laden": "SPIELSTAND LADEN", "neu": "NEUES SPIEL?", "steuerung": "STEUERUNG"}[page]
		_text(Vector2(0, 74), title, 40, TEXT, center, size.x)
	match page:
		"pause": _text(Vector2(0, 110), "Das Spiel speichert auch automatisch: nach jedem Flug, Kauf und Tag und beim Beenden", 16, DIM, center, size.x)
		"speichern": _text(Vector2(0, 110), "Ein laufender Flug wird nicht mitgespeichert", 16, DIM, center, size.x)
		"laden": _text(Vector2(0, 110), "Der jetzige Stand bleibt als „Stand davor“ erhalten", 16, DIM, center, size.x)
		"neu": _text(Vector2(0, 110), "Der jetzige Stand bleibt als „Stand davor“ erhalten", 16, DIM, center, size.x)
		"steuerung": _draw_controls()
	if message != "":
		_text(Vector2(0, 146 if page != "titel" else 238), message, 18, GOOD if message.begins_with("Gesp") else GOLD, center, size.x)
	for i in items.size():
		var r := _row_rect(i)
		draw_rect(r, Style.SELECTED if i == cursor else Style.PANEL)
		if i == cursor:
			draw_rect(r, GOLD, false, 2.0)
		var extra: String = items[i][2] if items[i].size() > 2 else ""
		if page == "speichern" and extra == "" and i < items.size() - 1:
			extra = "leer"
		_text(r.position + Vector2(18, 27), items[i][0], 19, TEXT)
		_text(r.position + Vector2(0, 27), extra, 15, DIM, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 18)


func _draw_controls() -> void:
	var a := Controls.labels(0)
	var b := Controls.labels(1)
	var x := size.x * 0.5 - 480.0
	var parts := [
		["Hangar", [["Auswählen", "move"], ["Bestätigen, anbauen, kaufen", "ok"], ["Rakete starten", "launch"], ["Teil entfernen", "remove"], ["Verdoppeln, schmieden, Spion", "dup"], ["Reiter wechseln", "tabs"], ["Bauplan wechseln", "slot"], ["Einen Tag warten (halten)", "day"], ["Woche beenden (halten)", "abort"]]],
		["Flug", [["Schub", "thr"], ["Drehen", "turn"], ["Zünden, nächste Stufe, Fallschirm", "ok"], ["Vorspulen, Flug abschließen", "skip"], ["Zeitraffer (halten)", "hold"], ["Lagehilfe", "sas"], ["Karte", "map"], ["Karte verschieben", "pan"], ["Zoom", "zoom"], ["Ziel wechseln", "target"], ["Satellit aussetzen", "payload"], ["Tastenhilfe zeigen", "help"], ["Flug beenden (halten)", "abort"]]],
	]
	_text(Vector2(x + 400, 104), "Spieler 1", 16, main.COLORS[0])
	_text(Vector2(x + 690, 104), "Spieler 2", 16, main.COLORS[1])
	var y := 104.0
	for p in parts:
		_text(Vector2(x, y), p[0], 17, GOLD)
		y += 23.0
		for l in p[1]:
			_text(Vector2(x, y), l[0], 15, DIM)
			_text(Vector2(x + 400, y), a[l[1]], 15, TEXT)
			_text(Vector2(x + 690, y), b[l[1]], 15, TEXT)
			y += 20.0
		y += 8.0
	_text(Vector2(x, y), "Menü", 17, GOLD)
	_text(Vector2(x + 400, y), a["menu"], 15, TEXT)
	_text(Vector2(x + 690, y), b["menu"], 15, TEXT)
	if Controls.has_pad():
		_text(Vector2(0, y + 27), "View ist die kleine Taste links vom Xbox-Logo, Menü die kleine Taste rechts davon (drei Striche).", 14, DIM, HORIZONTAL_ALIGNMENT_CENTER, size.x)
