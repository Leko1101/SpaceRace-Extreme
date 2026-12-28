extends Control
## Titel- und Pausenmenü: Speichern, Laden, Einstellungen, Steuerung, Beenden.
## Beide Spieler können es bedienen, Spieler 1 auch mit der Maus.

const Controls = preload("res://scripts/controls.gd")
const Style = preload("res://scripts/style.gd")
const Symbols = preload("res://scripts/symbols.gd")
const Parts = preload("res://scripts/parts.gd")
const Art = preload("res://scripts/art.gd")
const Tex = preload("res://scripts/textures.gd")
const Widgets = preload("res://scripts/widgets.gd")
const Lang = preload("res://scripts/lang.gd")
const Pilot = preload("res://scripts/pilot.gd")

const TEXT := Style.TEXT
const DIM := Style.DIM
const GOLD := Style.GOLD
const GOOD := Style.GOOD
const ROW := 52.0
const TITLE_TALL := 400.0           # so hoch sind alle Punkte auf dem Titelbild zusammen, mehr Punkte rücken enger
const NUDGE := 8.0                  # so weit muss die Maus wandern, bevor sie den gewählten Punkt verstellt
const GAP := 16.0                   # Abstand um den riskanten Punkt in der Pause
const LEFT := 80.0                  # linker Rand auf dem Titelbild
const COMPUTER_TALL := 206.0         # so viel Platz braucht die Erklärung der Stufen
const COMPUTERS := {
	Pilot.AUTO: ["Er fliegt das ganze Schiff, ihr wählt nur das Ziel.", "Sobald ihr selbst lenkt oder Schub gebt, habt ihr das Steuer."],
	Pilot.NAVI: ["Er plant den Weg, dreht die Nase und sagt jeden Schritt an.", "Schub und Stufen macht ihr."],
	Pilot.PLAN: ["Er rechnet nur den Flugplan: wann, wohin und wie viel m/s.", "Drehen, Schub und Stufen macht ihr."],
	Pilot.LEGACY: ["Der Bordcomputer von früher, unverändert.", "Er plant nicht voraus und sagt nur an, was gerade zu tun ist."],
}
const ROCKET := ["kapsel", "schirm", "tank_m", "merkur"]  # die beiden Raketen auf dem Titelbild

## Seite „Steuerung“: [Bereich, [[Text, Aktionen in Controls, Zusatz je Quelle], …]]. Die Tasten kommen aus der echten Belegung.
const CONTROLS := [
	[["Hangar", [
		["Auswählen", ["up", "left", "down", "right"], {"keys0": "Maus"}], ["Bestätigen, anbauen, kaufen", ["ok"], {}],
		["Rakete starten", ["start"], {"keys0": "oder STARTEN", "pad": "Knopf STARTEN", "keys1": "oder STARTEN"}], ["Teil entfernen", ["remove"], {}],
		["Verdoppeln, schmieden", ["dup"], {}], ["Reiter wechseln", ["tab_prev", "tab_next"], {}],
		["Bauplan wechseln", ["slot_prev", "slot_next"], {}], ["Für diese Woche fertig (halten)", ["abort"], {}]]],
	["Karte", [
		["Karte öffnen und schließen", ["map"], {}], ["Karte verschieben", ["pan_up", "pan_left", "pan_down", "pan_right"], {"keys0": "Maus ziehen"}],
		["Zoom rein, raus, auch im Flug", ["zoom_in", "zoom_out"], {"keys0": "Mausrad"}]]]],
	[["Flug", [
		["Schub mehr, weniger", ["thr_up", "thr_down"], {}], ["Drehen", ["left", "right"], {}], ["Zünden, nächste Stufe, Fallschirm", ["ok"], {}],
		["Vorspulen, Flug abschließen", ["skip"], {}], ["Halten: Zeitraffer, Andocken seitlich", ["hold"], {}], ["Lagehilfe", ["sas"], {}],
		["Ziel wechseln", ["target"], {}], ["Satellit aussetzen", ["payload"], {}], ["Tastenhilfe zeigen", ["help"], {}], ["Flug beenden (halten)", ["abort"], {}]]],
	["Überall", [["Menü und Pause", ["menu"], {}]]]],
]

var main                            # main.gd (ohne Typ wegen gegenseitigem Laden)
var page := ""                      # "" = geschlossen, titel, pause, speichern, laden, neu, ersetzen, steuerung, sprache
var home := "titel"                 # Seite, zu der „Zurück“ führt
var items: Array = []               # [Text, Callable, Zusatz, Callable für links/rechts]
var cursor := 0
var age := 0.0
var message := ""
var time := 0.0                     # läuft auf allen Seiten weiter, damit Sterne und Raketen nicht springen
var loss: Array = []                # Zeilen der Nachfrage: [Symbol, Was, Angaben, Folge, Farbe]
var after := Callable()             # was nach „Ja, ersetzen“ passiert
var from := ""                      # Seite, auf der die Frage nach dem Ersetzen aufkam
var mouse_way := 0.0                # Weg der Maus seit dem letzten Tastendruck
var seen := 0.0                     # so lange sind die gerechneten Bilder schon fertig


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func open(p: String, note := "") -> void:
	page = p
	if p in ["titel", "pause"]:
		home = p
	visible = p != ""
	cursor = 0
	age = 0.0
	mouse_way = 0.0
	message = note
	_build()
	if not items.is_empty() and risky(0):
		cursor = 1                  # Riskantes ist nie vorausgewählt
	queue_redraw()


func _build() -> void:
	items = []
	match page:
		"titel":
			if main.has_save:
				items.append(["Weiterspielen", main.continue_game, "eure Bilanz" if main.camp.over else ("mitten im Flug" if _aloft() else _week())])
			items.append(["Neues Spiel", _new])
			items.append(["Flugschule", main.start_school, "bricht euren laufenden Flug ab" if _aloft() else "bauen und fliegen lernen" if main.has_save else "neu hier? Hier lernt ihr bauen und fliegen"])
			items.append(["Spielstand laden", open.bind("laden")])
			items.append(["Steuerung", open.bind("steuerung")])
			items.append(["Lautstärke", _volume.bind(1), "‹ %d %% ›" % main.volume, _volume])
			items.append(["Vollbild", _fullscreen, "an" if _is_full() else "aus"])
			items.append(["Bordcomputer", open.bind("bordcomputer"), " · ".join(main.computer.map(func(how: String) -> String: return Pilot.NAMES[how]))])
			items.append(_language_row())
			items.append(["Beenden", main.quit_game])
		"pause":
			items.append(["Weiterspielen", main.resume])
			if not main.school:
				items.append(["Speichern", open.bind("speichern")])
				items.append(["Spielstand laden", open.bind("laden")])
			items.append(["Steuerung", open.bind("steuerung")])
			items.append(["Lautstärke", _volume.bind(1), "‹ %d %% ›" % main.volume, _volume])
			items.append(["Vollbild", _fullscreen, "an" if _is_full() else "aus"])
			items.append(["Bordcomputer", open.bind("bordcomputer"), " · ".join(main.computer.map(func(how: String) -> String: return Pilot.NAMES[how]))])
			items.append(_language_row())
			if main.school:
				items.append(["Flugschule beenden", main.leave_school])
			else:
				items.append(["Zum Titelbild", main.to_title, "speichert, dort ist auch die Flugschule"])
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
			if main.last_old() != "":
				items.append(["Vor dem Update", _load.bind(main.last_old()), main.save_info(main.last_old())])
			for i in main.SLOTS:
				if main.save_info(main.slot_path(i)) != "":
					items.append(["Platz %d" % (i + 1), _load.bind(main.slot_path(i)), main.save_info(main.slot_path(i))])
			if items.is_empty():
				message = "Noch kein Spielstand vorhanden"
			items.append(["Zurück", _back])
		"neu":
			loss = _losses()
			items.append(["Abbrechen", _back])
			items.append(["Ja, neu anfangen", main.start_new])
		"ersetzen":
			items.append(["Abbrechen", _back])
			items.append(["Ja, ersetzen", after])
		"steuerung":
			items.append(["Zurück", _back])
		"bordcomputer":
			for p in 2:
				items.append(["Spieler %d" % (p + 1), _computer.bind(1, p), "‹ %s ›" % Pilot.NAMES[main.computer[p]], _computer.bind(p)])
			items.append(["Zurück", _back])
		"sprache":
			for id: String in Lang.LANGS:
				items.append([Lang.LANGS[id], _speak.bind(id), "ausgewählt" if id == Lang.now else ""])
			items.append(["Zurück", _back])
	cursor = clampi(cursor, 0, maxi(0, items.size() - 1))


func _week() -> String:
	return "Woche %d von %d" % [main.camp.week, main.camp.WEEKS]


## Ist gerade jemand unterwegs? Auf dem Titelbild wartet der Flug, bis ihr weiterspielt oder etwas anderes anfangt.
func _aloft() -> bool:
	return main.views.any(func(v: Control) -> bool: return v.in_real_flight())


func _new() -> void:
	if home == "pause" or main.has_save or main.too_new:
		open("neu")
	else:
		main.start_new()


func _back() -> void:
	open(from if page == "ersetzen" else home)


## Fragt nach, bevor ein Stand mit anderen Regeln verschwindet.
func _ask(what: String, path: String, then: Callable) -> void:
	from = page
	after = then
	loss = [["warnung", what, main.save_info(path), "Er ist mit anderen Regeln gespeichert und geht für immer verloren.", Style.BAD]]
	open("ersetzen")


func _save(i: int) -> void:
	if main.is_foreign(main.slot_path(i)):
		_ask("Platz %d" % (i + 1), main.slot_path(i), func() -> void:
			open("speichern")
			cursor = i
			_write(i))
	else:
		_write(i)


func _write(i: int) -> void:
	message = "Gespeichert auf Platz %d" % (i + 1) if main.write_save(main.slot_path(i)) else "Speichern hat nicht geklappt!"
	_build()


func _load(path: String) -> void:
	if main.is_newer(path):
		message = "Dieser Stand ist aus einer neueren Version. Er bleibt unverändert, ladet ihn dort."
	elif path != main.BACKUP_PATH and main.is_foreign(main.BACKUP_PATH) and main.save_info(main.SAVE_PATH) != "":
		_ask("Bisheriger „Stand davor“", main.BACKUP_PATH, main.load_slot.bind(path))
	elif not main.load_slot(path):
		message = "Dieser Spielstand lässt sich nicht laden"


## Steht auf Deutsch auch englisch da, damit man die Seite findet, ohne Deutsch zu können.
func _language_row() -> Array:
	return ["Sprache / Language" if Lang.now == "de" else "Sprache", _languages, Lang.LANGS[Lang.now]]


func _languages() -> void:
	open("sprache")
	cursor = Lang.LANGS.keys().find(Lang.now)


func _speak(id: String) -> void:
	main.set_language(id)
	_build()


func _computer(dir: int, p: int) -> void:
	var at := Pilot.MODES.find(main.computer[p])
	main.set_computer(p, Pilot.MODES[posmod(at + dir, Pilot.MODES.size())])
	_build()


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
	time += delta
	if Tex.ready():
		seen += delta
	queue_redraw()
	if age < 0.15 or items.is_empty():
		return
	var dy := int(_any("down")) - int(_any("up"))
	if dy != 0:
		cursor = posmod(cursor + dy, items.size())
		mouse_way = 0.0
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


## Ersetzt dieser Punkt einen vorhandenen Stand? Ohne Spielstand auf dem Titelbild geht nichts verloren.
func risky(i: int) -> bool:
	return items[i][0].begins_with("Ja, ") or items[i][0] == "Neues Spiel" and (home == "pause" or main.has_save or main.too_new)


func _row_rect(i: int) -> Rect2:
	if page == "titel":
		var row := minf(ROW, TITLE_TALL / items.size())
		return Rect2(LEFT, 176.0 + i * row, 560.0, row - 8.0)
	var w := 740.0
	var x := (size.x - w) * 0.5
	var top := 190.0
	var row := ROW
	match page:
		"steuerung": return Rect2(size.x * 0.5 - 160.0, size.y - 58.0, 320.0, 44.0)
		"neu", "ersetzen": top = 190.0 + loss.size() * 80.0
		"pause":
			row = minf(ROW, (size.y - 36.0 - top - 2.0 * GAP) / items.size())      # das Feld endet kurz über dem Bildrand
			for k in i + 1:
				if risky(k):
					top += GAP * (1.0 if k == i else 2.0)
	return Rect2(x, top + i * row, w, row - 8.0)


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouse) or page == "":
		return
	# Auch eine ruhende Maus meldet sich, wenn ein Fenster auf- oder zugeht. Nur echte Bewegung oder ein Klick wählt.
	if event is InputEventMouseMotion:
		mouse_way += event.relative.length()
	var click: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	for i in items.size():
		if (click or mouse_way >= NUDGE) and _row_rect(i).has_point(event.position):
			cursor = i
			if click and age > 0.15:
				main.sfx.play("click")
				items[i][1].call()
			break
	accept_event()


func _text(pos: Vector2, s: String, px: int, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT, w := -1.0) -> void:
	Widgets.text(self, pos, s, px, col, align, w)


func _draw() -> void:
	if page == "":
		return
	draw_rect(Rect2(Vector2.ZERO, size), Style.BACK_MENU)
	_draw_stars()
	if page == "titel":
		_draw_title()
	elif page == "steuerung":
		_text(Vector2(0, 46), "STEUERUNG", 34, TEXT, HORIZONTAL_ALIGNMENT_CENTER, size.x)
		_draw_controls()
	else:
		_draw_page()
	for i in items.size():
		_draw_row(i)


func _draw_stars() -> void:
	if seen <= 0.0:
		return
	var a := smoothstep(0.0, 0.8, seen) * (0.6 if page == "titel" else 0.3)
	for m in main.views[0].flight.world.stars:
		draw_mesh(m, Tex.sheet(), Transform2D(0.0, size * 0.5), Color(1, 1, 1, a))


## Menüpunkt. Gewählt heißt heller Rand, Fläche und Pfeil, riskant heißt Warnzeichen, Text und roter Rand.
func _draw_row(i: int) -> void:
	var r := _row_rect(i)
	var chosen := i == cursor
	var risk := risky(i)
	draw_rect(r, Style.SELECTED if chosen else Style.PANEL)
	draw_rect(r.grow(-0.5), Style.BAD if risk else Style.DIVIDER, false, 1.0)
	if chosen:
		draw_rect(r.grow(2.0), Color.WHITE, false, 3.0)
		var tip := Vector2(r.position.x + 24.0, r.get_center().y)
		draw_colored_polygon(PackedVector2Array([tip + Vector2(-6, -8), tip + Vector2(8, 0), tip + Vector2(-6, 8)]), Color.WHITE)
	var x := r.position.x + 44.0
	var y := r.get_center().y + 8.0
	if risk:
		Symbols.draw(self, "warnung", Vector2(x + 9.0, r.get_center().y), 10.0, Style.BAD)
		x += 30.0
	_text(Vector2(x, y), items[i][0], 22, TEXT)
	var extra: String = items[i][2] if items[i].size() > 2 else ""
	if page == "speichern" and extra == "" and i < items.size() - 1:
		extra = "leer"
	elif risk and page not in ["neu", "ersetzen"]:
		extra = "ersetzt euren jetzigen Stand"
	_text(Vector2(r.position.x, y - 1.0), extra, Style.MEDIUM, TEXT if chosen else DIM, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 18.0)


## Pause, Speichern, Laden und die Nachfrage vor einem neuen Spiel: Überschrift und Punkte auf einem deckenden Feld.
func _draw_page() -> void:
	var center := HORIZONTAL_ALIGNMENT_CENTER
	var low := _row_rect(items.size() - 1).end.y + 28.0
	if page == "bordcomputer":
		low += COMPUTER_TALL
	var box := Rect2(size.x * 0.5 - 430.0, 28.0, 860.0, low - 28.0)
	draw_rect(box, Style.BACK)
	draw_rect(box.grow(-0.5), Style.DIVIDER, false, 1.0)
	var title: String = {"pause": "", "speichern": "SPEICHERN", "laden": "SPIELSTAND LADEN", "neu": "NEUES SPIEL?", "ersetzen": "STAND ERSETZEN?", "sprache": "SPRACHE", "bordcomputer": "BORDCOMPUTER"}[page]
	if page == "pause":
		_draw_pause(Rect2(box.position, Vector2(box.size.x, 72.0)))
	else:
		_text(Vector2(0, 84), title, 44, TEXT, center, size.x)
	var line: String = {
		"pause": "In der Flugschule wird nichts gespeichert, eure Runde bleibt unverändert" if main.school else "Das Spiel speichert auch automatisch: nach jedem Flug, Kauf und Tag und beim Beenden",
		"speichern": "Ein laufender Flug wird nicht mitgespeichert",
		"laden": "Der jetzige Stand bleibt als „Stand davor“ erhalten",
		"neu": "Damit fangt ihr beide wieder in Woche 1 an.",
		"ersetzen": "Dieser Stand stammt aus einer anderen Version des Spiels.",
		"sprache": "Gilt sofort und für beide",
		"bordcomputer": "Wie viel soll er euch beim Fliegen abnehmen? Jede Person wählt für sich, auch mitten im Flug.",
	}[page]
	_text(Vector2(0, 128 if page == "pause" else 122), line, Style.MEDIUM, DIM, center, size.x)
	if message != "":
		var good := message.begins_with("Gesp")
		var w := Widgets.text_width(message, Style.MEDIUM)
		Symbols.draw(self, "haken" if good else "hinweis", Vector2((size.x - w) * 0.5 - 16.0, 151.0), 8.0, GOOD if good else GOLD)
		_text(Vector2(0, 157), message, Style.MEDIUM, GOOD if good else GOLD, center, size.x)
	if page == "bordcomputer":
		_draw_computers(low - COMPUTER_TALL)
	if page in ["neu", "ersetzen"]:
		_draw_loss(Vector2(size.x * 0.5 - 370.0, 154.0))


## Was die Stufen des Bordcomputers können. Vor jeder steht, wer sie gewählt hat.
func _draw_computers(y: float) -> void:
	for how: String in Pilot.MODES:
		var at := Vector2(size.x * 0.5 - 326.0, y + 18.0)
		for p in 2:
			if main.computer[p] == how:
				Widgets.player_sign(self, at + Vector2(-32.0 + p * 18.0, -6.0), 7.0, p)
		_text(at, Pilot.NAMES[how], Style.MEDIUM, TEXT)
		_text(at + Vector2(130, 0), COMPUTERS[how][0], Style.MEDIUM, TEXT)
		_text(at + Vector2(130, 21), COMPUTERS[how][1], Style.SMALL, DIM)
		y += 50.0


## Ein goldener Balken mit Pausenzeichen und der wartenden Runde, damit niemand die Pause für das Titelbild hält.
func _draw_pause(r: Rect2) -> void:
	draw_rect(r, GOLD)
	for k in 2:
		draw_rect(Rect2(r.position + Vector2(28.0 + k * 20.0, 18.0), Vector2(12, 36)), Style.BACK)
	_text(r.position + Vector2(84, 52), "PAUSE", 44, Style.BACK)
	_text(r.position + Vector2(0, 45), "Flugschule" if main.school else _week(), 22, Style.BACK, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 28.0)


## Was mit den vorhandenen Ständen passiert, wenn jemand jetzt neu anfängt.
func _losses() -> Array:
	var now: String = main.save_info(main.SAVE_PATH)
	var old: String = main.save_info(main.BACKUP_PATH)
	var lines: Array = []
	if now != "":
		lines.append(["hinweis", "Euer jetziger Stand", now, "Er wird zu „Stand davor“" + (", laden kann ihn nur die neuere Version." if main.too_new else " und lässt sich dort noch laden."), GOLD])
	else:
		lines.append(["warnung", "Euer jetziger Stand", "Woche %d" % main.camp.week, "Er ist nicht gespeichert und geht verloren.", Style.BAD])
	if now != "" and old != "":
		lines.append(["warnung", "Bisheriger „Stand davor“", old, "Er geht für immer verloren.", Style.BAD])
	if _aloft():
		lines.append(["warnung", "Laufender Flug", "", "Er wird abgebrochen und nicht gespeichert.", Style.BAD])
	return lines


func _draw_loss(pos: Vector2) -> void:
	var h := 74.0
	for i in loss.size():
		var l: Array = loss[i]
		var at := Rect2(pos + Vector2(0, i * (h + 6.0)), Vector2(740.0, h))
		draw_rect(at, Style.PANEL)
		draw_rect(at.grow(-0.5), l[4], false, 1.0)
		Symbols.draw(self, l[0], at.position + Vector2(28, h * 0.5), 12.0, l[4])
		_text(at.position + Vector2(56, 31), l[1], Style.MEDIUM, TEXT)
		_text(at.position + Vector2(0, 31), l[2], Style.MEDIUM, TEXT, HORIZONTAL_ALIGNMENT_RIGHT, at.size.x - 16.0)
		_text(at.position + Vector2(56, 57), l[3], 17, l[4])


# --- Titelbild ----------------------------------------------------------------------------

func _draw_title() -> void:
	_draw_scene(Vector2(maxf(size.x - 292.0, 960.0), size.y * 0.5))
	_text(Vector2(LEFT, 96), "SPACERACE KOOP", 64, TEXT)
	_text(Vector2(LEFT, 138), "Ein Team, ein Konto, zwölf Wochen: Wie weit kommt ihr zusammen?", 20, DIM)
	var pad := "kein Controller gefunden, Ersatztasten rechts auf der Tastatur"
	if Controls.has_pad():
		pad = "Controller" + (" (%s)" % Controls.pad_name() if Controls.pad_name() != "" else "")
	var y := 176.0 + TITLE_TALL + 14.0
	for i in 2:
		Widgets.player_sign(self, Vector2(LEFT + 12.0, y + i * 32.0), 9.0, i)
		_text(Vector2(LEFT + 34.0, y + 7.0 + i * 32.0), Widgets.fit("Spieler %d: %s" % [i + 1, "Tastatur und Maus" if i == 0 else pad], Style.MEDIUM, 640.0), Style.MEDIUM, main.COLORS[i])
	if main.too_new:
		Symbols.draw(self, "hinweis", Vector2(LEFT + 12.0, y + 76.0), 9.0, GOLD)
		_text(Vector2(LEFT + 34.0, y + 74.0), "Euer Spielstand ist aus einer neueren Version. Er bleibt unverändert.", Style.MEDIUM, GOLD)
		_text(Vector2(LEFT + 34.0, y + 96.0), "Startet die neuere Version, um ihn weiterzuspielen.", Style.MEDIUM, GOLD)
	_text(Vector2(LEFT, size.y - 22.0), "Playtest-Daten werden nur auf diesem Rechner gespeichert", Style.SMALL, Style.FOOTNOTE)


## Zwei Raketen auf dem Weg zum Mond. Sie wechseln sich vorn ab, langsam und ohne Zufall.
func _draw_scene(c: Vector2) -> void:
	var shown := smoothstep(0.0, 0.8, seen)
	if shown > 0.0:
		var moon := c + Vector2(30, -150)
		var r := 158.0
		var pts := PackedVector2Array()
		var uvs := PackedVector2Array()
		for k in 96:
			var d := Vector2.from_angle(TAU * k / 96.0)
			pts.append(moon + d * r)
			uvs.append(d * 0.5 + Vector2(0.5, 0.5))
		draw_texture_rect_region(Tex.sheet(), Rect2(moon - Vector2.ONE * r * 1.6, Vector2.ONE * r * 3.2), Tex.DOT, Color(Style.MOON, 0.3 * shown))
		draw_colored_polygon(pts, Color(0.92, 0.92, 0.95, shown), uvs, Tex.moon())
	var segs := Parts.build_segments(ROCKET, {})
	var tall := Parts.total_height(segs)
	var s := 184.0 / tall
	for i in 2:
		var side := i * 2.0 - 1.0
		var rot := -0.2 * side
		var along := Vector2.UP.rotated(rot)
		var at := c + Vector2(118.0 * side, 146.0) + along * 16.0 * sin(time * TAU / 24.0 + PI * i)
		_draw_fire(at - along * tall * 0.5 * s, rot, s, i)
		Art.outline(self, at, rot, s, segs, 0.0, Style.BACK_MENU, 3.0)
		Art.rocket(self, at, rot, s, segs, 0.0, 0.0, Style.PLAYERS[i])
		Widgets.player_sign(self, at + Vector2(74.0 * side, 6.0), 14.0, i)


## Ruhige Flamme: atmet langsam, statt wie im Flug zu flackern.
func _draw_fire(at: Vector2, rot: float, s: float, i: int) -> void:
	var w := 0.95 * s
	var long := w * (3.0 + 0.15 * sin(time * TAU / 4.0 + i * 2.0))
	draw_set_transform(at, rot)
	for k in [[1.0, 1.0, Style.FLAME], [0.5, 0.6, Style.HEAT_HOT]]:
		draw_colored_polygon(PackedVector2Array([Vector2(-w * 0.45 * k[0], -2), Vector2(w * 0.45 * k[0], -2), Vector2(0, long * k[1])]), k[2])
	draw_set_transform(Vector2.ZERO)


# --- Steuerung ----------------------------------------------------------------------------

func _draw_controls() -> void:
	var wide := (size.x - 60.0) * 0.5
	for b in 2:
		var x := 20.0 + b * (wide + 20.0)
		var cols := [x + 168.0, x + 324.0, x + 482.0]
		var heads := [[0, "Spieler 1", "Tastatur, Maus"], [1, "Spieler 2", "Controller"], [1, "Spieler 2", "ohne Controller"]]
		for k in 3:
			Widgets.player_sign(self, Vector2(cols[k] + 7.0, 74.0), 6.0, heads[k][0])
			_text(Vector2(cols[k] + 20.0, 80), heads[k][1], 17, main.COLORS[heads[k][0]])
			var active: bool = k > 0 and (k == 1) == Controls.has_pad()
			_text(Vector2(cols[k], 100), heads[k][2], Style.SMALL, TEXT if active or k == 0 else DIM)
			if active:
				draw_rect(Rect2(cols[k], 105, Widgets.text_width(heads[k][2], Style.SMALL), 2), main.COLORS[1])
		var y := 112.0
		for part in CONTROLS[b]:
			_text(Vector2(x, y + 18.0), part[0], Style.MEDIUM, GOLD)
			y += 26.0
			for i in part[1].size():
				var line: Array = part[1][i]
				var two := Widgets.para_lines(line[0], 160.0) > 1
				var ways := Controls.pad_ways(line[1])
				var h := 44.0 if ways != "" else (40.0 if two else 34.0)
				if i % 2 == 0:
					draw_rect(Rect2(x - 6.0, y, wide + 6.0, h), Color(Style.PANEL, 0.85))
				Widgets.para(self, Vector2(x, y + (h - 40.0) * 0.5 if two else y + (h - 20.0) * 0.5), 160.0, line[0], TEXT)
				for k in 3:
					var source: String = ["keys0", "pad", "keys1"][k]
					var at: float = cols[k]
					for n in Controls.names(source, line[1]):
						at += Widgets.key(self, Vector2(at, y + (1.0 if k == 1 and ways != "" else (h - 22.0) * 0.5)), n, 1.0, k == 1) + 4.0
					if k == 1 and ways != "":
						_text(Vector2(cols[k], y + 38.0), ways, Style.SMALL, TEXT)
					if line[2].has(source):
						_text(Vector2(at, y + h * 0.5 + 5.0), line[2][source], Style.SMALL, DIM)
				y += h
			y += 6.0
	_text(Vector2(0, size.y - 76.0), "View-Taste: klein, links vom Xbox-Logo. Menü-Taste: klein, rechts davon. L3 und R3: Stick drücken. Die Tasten „ohne Controller“ gehen auch mit Controller.", Style.SMALL, DIM, HORIZONTAL_ALIGNMENT_CENTER, size.x)
