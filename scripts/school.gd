extends RefCounted
## Flugschule: vier Lektionen für alle, die das Spiel noch nie gespielt haben. Jede Hälfte hat ihr eigenes Objekt und ihr eigenes Tempo.
##
## Die Schule steuert nie. Sie sagt den nächsten Handgriff an und geht weiter, sobald er getan ist. Endet ein Flug anders als gedacht,
## geht es zurück vor den Start. Geübt wird in einer eigenen Runde, die nie gespeichert wird, siehe main.start_school().
##
## step() liest den Stand der Ansicht und füllt text, keys, mark und aim. draw_bar(), draw_field() und draw_card() zeigen das an.

const Parts = preload("res://scripts/parts.gd")
const Ship = preload("res://scripts/ship.gd")
const Bodies = preload("res://scripts/bodies.gd")
const Campaign = preload("res://scripts/campaign.gd")
const Progress = preload("res://scripts/progress.gd")
const Controls = preload("res://scripts/controls.gd")
const Telemetry = preload("res://scripts/telemetry.gd")
const Style = preload("res://scripts/style.gd")
const W = preload("res://scripts/widgets.gd")

const LESSONS: Array[String] = ["Der erste Hüpfer", "Geld und Forschung", "In den Orbit", "Eine Woche im Team"]
## [Schritt, Lektion]. Die Schritte aus FLYING gelten nur im Flug.
const STEPS := [
	["bauen", 0], ["start", 0], ["zuenden", 0], ["steigen", 0], ["neigen", 0], ["schub", 0], ["schirm", 0], ["landen", 0], ["abrechnung", 0],
	["labor", 1], ["forschen", 1], ["tafel", 1], ["anheften", 1],
	["bauplan", 2], ["start", 2], ["zuenden", 2], ["kurve", 2], ["schub_aus", 2], ["karte", 2], ["scheitel", 2], ["quer", 2], ["orbit", 2], ["bremsen", 2],
	["schirm", 2], ["landen", 2], ["abrechnung", 2],
	["montag", 3], ["kalender", 3], ["ziel", 3], ["ende", 3],
]
const FLYING := ["zuenden", "steigen", "neigen", "schub", "schirm", "landen", "kurve", "schub_aus", "karte", "scheitel", "quer", "orbit", "bremsen"]
const HOP := ["kapsel", "schirm", "tank_m"]       # dem ersten Hüpfer fehlt noch das Triebwerk
const MONEY := 500
const HIGH := 30000.0               # so hoch soll die Bahn reichen, bevor der Schub aus darf
const CARDS := {
	"montag": ["Montag: die Besprechung", "Jede Woche beginnt mit einer Besprechung. Ihr sucht zusammen bis zu vier Aufträge aus und bestätigt beide. Fliegen darf sie jeder von euch, das Geld landet auf eurem gemeinsamen Konto. Beim ersten Mal wählt ihr auch vier Leute für eure Besatzung."],
	"kalender": ["Drei Starts je Person und Woche", "Oben steht der Kalender. Jeder Start rückt ihn einen Tag weiter, egal wer fliegt. Sind alle Starts verbraucht, endet die Woche und ihr bekommt neues Geld. Wer früher fertig ist, hält die Taste für „fertig“, sie steht unten in der Hilfe."],
	"ziel": ["Wie es weitergeht", "Nach eurem ersten Orbit baut ihr eine eigene Raumstation, danach eine Basis auf dem Mond. Teilt euch auf: Einer verdient mit leichten Aufträgen Geld, der andere wagt sich an den nächsten Meilenstein. Nach zwölf Wochen zeigt die Bilanz, wie weit ihr gekommen seid."],
	"ende": ["Geschafft!", "Du kannst bauen, fliegen und landen. Abstürze gehören dazu und kosten vor allem Zeit. Im Flug blendest du mit der Taste „Hilfe“ alle Tasten ein, die ganze Steuerung steht im Menü."],
}

var view                            # player_view.gd (ohne Typ wegen gegenseitigem Laden)
var at := 0
var text := ""                      # was jetzt zu tun ist
var keys: Array = []                # [Kurzname in Controls.SHORT, Wirkung]
var mark := ""                      # was in der Werkstatt einen goldenen Rahmen bekommt: Teil, Forschung, "start", "bauplan" oder "tab_NAME"
var aim := NAN                      # so weit soll die Rakete geneigt sein, in Grad nach rechts. NAN = egal
var note := ""                      # ein Satz zum letzten Flug, steht vor der nächsten Aufgabe
var touched := false                # hat hier schon jemand mitgemacht?
var closed := false                 # die letzte Karte ist bestätigt
var levels := {}                    # Forschung, als der Schritt begann


func _init(v) -> void:
	view = v
	_enter()


## Eine Übungsrunde, in der die Woche schon läuft.
static func campaign() -> Campaign:
	var c := Campaign.new(7)
	c.decide()
	for i in 2:
		c.agree(i)
	c.team.money = MONEY
	return c


func id() -> String:
	return STEPS[at][0]


func lesson() -> int:
	return STEPS[at][1]


func may_launch() -> bool:
	return id() == "start"


## Liegt gerade eine Karte über der Werkstatt? Dann gehört ihr die Bestätigen-Taste.
func card() -> bool:
	return CARDS.has(id())


func marks(what: String) -> bool:
	return mark == what and view.mode == "hangar"


# --- Ablauf ----------------------------------------------------------------------------------

func step() -> void:
	if view.active and Controls.SHORT.values().any(func(all: Array) -> bool: return all.any(func(a: String) -> bool: return view.held(a))):
		touched = true
	if can_skip() and view.pressed("payload"):
		_go(_first(lesson() + 1))
	_back_to_ground()
	for k in STEPS.size():              # mehrere Schritte können schon erledigt sein
		if not _done():
			break
		_go(at + 1)
	_say()


## Ganze Lektionen lassen sich überspringen, aber nur am Boden und nie mitten in den Karten.
func can_skip() -> bool:
	return view.mode == "hangar" and not card()


func _first(l: int) -> int:
	for i in STEPS.size():
		if STEPS[i][1] == l:
			return i
	return STEPS.size() - 1


func _go(to: int) -> void:
	at = mini(to, STEPS.size() - 1)
	Telemetry.note("school", view.player, {"step": id(), "lesson": lesson() + 1})
	_enter()


func _enter() -> void:
	levels = view.prog.levels.duplicate()
	levels.erase("montag")
	match id():
		"bauen":
			view.prog.blueprints[0] = HOP.duplicate()
			view.prog.blueprints[1] = Progress.ORBITER.duplicate()
			view.prog.slot = 0
		"labor", "bauplan": note = ""


## Der Flug ist vorbei, obwohl die Lektion noch in der Luft ist: Entweder reicht es so, oder es geht zurück vor den Start.
func _back_to_ground() -> void:
	if not id() in FLYING or view.mode == "flug":
		return
	var ship: Ship = view.ship
	var safe: bool = ship != null and ship.outcome == "recovered"
	var there: bool = ship != null and (lesson() == 0 or ship.flags.has("orbit"))
	if there and (safe or lesson() == 2):
		note = "" if safe else "Der Orbit war gut, nur die Landung noch nicht."
		_go(_find("abrechnung", lesson()))
	else:
		note = "Heil gelandet, aber der Orbit fehlt noch." if safe else "Macht nichts, das passiert allen."
		_go(_find("start", lesson()))


func _find(what: String, l: int) -> int:
	return STEPS.find([what, l])


func _done() -> bool:
	var ship: Ship = view.ship
	var hangar = view.hangar
	match id():
		"bauen": return view.mode == "hangar" and _missing() == "" and view.camp.launch_problem(view.player) == ""
		"start":
			if view.mode == "hangar" and (_missing() != "" or lesson() == 2 and view.prog.slot != 1):
				at = _find("bauen" if lesson() == 0 else "bauplan", lesson())     # umgebaut: noch einmal nachsehen, ohne etwas zurückzusetzen
				return false
			return view.mode == "flug"
		"abrechnung": return view.mode == "hangar"
		"labor": return hangar.front() == hangar.tabs["lab"]
		"forschen":
			view.camp.team.money = maxi(view.camp.team.money, MONEY)     # wer das Übungsgeld schon ausgegeben hat, soll hier nicht festsitzen
			var now: Dictionary = view.prog.levels.duplicate()
			now.erase("montag")
			return now != levels
		"tafel": return hangar.front() == hangar.tabs["board"]
		"anheften": return not view.prog.pins.is_empty()
		"bauplan":
			if view.prog.slot == 1 and _missing() != "":
				view.prog.blueprints[1] = Progress.ORBITER.duplicate()
			return hangar.front() == hangar.tabs["build"] and view.prog.slot == 1
		"montag", "kalender", "ziel": return view.pressed("ok") and _next_card()
		"ende":
			if view.pressed("ok"):
				closed = true
			return false
	if ship == null or view.mode != "flug":
		return false
	var high := ship.orbit()[0] as float
	var low := ship.orbit()[1] as float
	var spent: bool = ship.delta_v() < 1.0
	match id():
		"zuenden": return ship.ignited
		"steigen": return ship.clearance() > 1000.0 or spent or ship.chute_armed
		"neigen": return absf(tilt()) > 8.0 or spent or ship.chute_armed
		"schub": return ship.ignited and (ship.throttle <= 0.01 or spent) and ship.clearance() > 2500.0 or ship.chute_armed
		"schirm": return ship.chute_armed
		"kurve": return high > HIGH
		"schub_aus": return ship.thrust_now <= 0.0
		"karte": return view.flight.show_map or low > Bodies.atmo(Bodies.ERDE)
		"scheitel": return _to_top() < 10.0 or low > Bodies.atmo(Bodies.ERDE)
		"quer": return low > Bodies.atmo(Bodies.ERDE) + 1000.0
		"orbit":
			if ship.flags.has("orbit"):
				view.toast("ORBIT! Du fliegst um die Erde.", 7.0)
				view.sound("buy")
				return true
			return false
		"bremsen": return low < 5000.0
	return false                        # landen: weiter geht es in _back_to_ground()


## Derselbe Druck soll nur eine Karte weiterblättern.
func _next_card() -> bool:
	view.last_ok_frame = Engine.get_process_frames()
	return true


## Sekunden bis zum höchsten Punkt der Bahn, 0 wenn er vorbei ist.
func _to_top() -> float:
	if view.ship.vertical_speed() <= 0.0:
		return 0.0
	for e in view.ship.event_list:
		if e[0] == "Apoapsis":
			return e[1] - view.ship.t
	return INF


## Das erste Teil, das der Rakete dieser Lektion fehlt, oder "".
func _missing() -> String:
	var have: Array = view.prog.stack.duplicate()
	for p in (HOP + ["funke"] if lesson() == 0 else Progress.ORBITER):
		if not p in have:
			return p
		have.erase(p)
	return ""


## Neigung nach rechts in Grad, 0 = senkrecht nach oben.
func tilt() -> float:
	return rad_to_deg(wrapf(view.ship.up_angle() - view.ship.ang, -PI, PI))


## Neigung für den Weg in den Orbit: erst senkrecht, dann immer flacher.
static func climb(altitude: float) -> float:
	return pow(clampf((altitude - 400.0) / 13000.0, 0.0, 1.0), 0.6) * 85.0


# --- Ansagen ---------------------------------------------------------------------------------

func _say() -> void:
	keys = []
	mark = ""
	aim = NAN
	var ship: Ship = view.ship
	var hangar = view.hangar
	match id():
		"bauen":
			var gone := _missing()
			var problem: String = view.camp.launch_problem(view.player)
			if hangar.front() != hangar.tabs["build"]:
				_to_tab("build", "Geh zurück in die Werkstatt.")
			elif view.prog.slot != 0:
				text = "Hier geht es um Bauplan 1. Blättere zurück."
				keys = [["slot", "Bauplan"]]
				mark = "bauplan"
			elif gone != "":
				text = "Links steht deine Rakete, rechts liegen die Teile. Es fehlt noch: %s. Wähle das Teil aus und baue es an." % Parts.part(gone)["name"]
				keys = [["move", "wählen"], ["ok", "anbauen"]]
				mark = gone
			else:
				text = "%s. Entferne, was zu viel ist." % problem
				keys = [["remove", "entfernen"]]
		"start":
			text = "Die Rakete ist bereit. Auf zur Startrampe!"
			if hangar.front() != hangar.tabs["build"]:
				_to_tab("build", "Geh zurück in die Werkstatt.")
			elif view.labels()["start"] != "":
				keys = [["start", "starten"]]
				mark = "start"
			else:
				keys = [["move", "ganz nach unten"], ["ok", "starten"]]
				mark = "start"
		"abrechnung":
			text = "Hier steht nach jedem Flug, was er gebracht hat."
			keys = [["ok", "zum Hangar"]]
		"labor":
			_to_tab("lab", "Richtige Flüge bringen Geld und Wissen, zum Üben hast du %d €. Damit kaufst du im Labor bessere Technik." % MONEY)
		"forschen":
			text = "Rechts in jeder Zeile steht der Preis. „Schub“ macht jedes Triebwerk stärker und kostet nur 150 €. Wähle es aus und kaufe es."
			keys = [["move", "wählen"], ["ok", "kaufen"]]
			mark = "schub"
			if hangar.front() != hangar.tabs["lab"]:
				_to_tab("lab", "Geh zurück ins Labor.")
		"tafel":
			_to_tab("board", "Gut! Womit ihr Geld verdient, steht bei den Aufträgen. Sieh sie dir an.")
		"anheften":
			text = "Oben stehen die Aufträge der Woche, darunter Meilensteine wie der erste Orbit. Wähle einen aus und hefte ihn an, dann siehst du ihn im Flug."
			keys = [["move", "wählen"], ["ok", "anheften"]]
			if hangar.front() != hangar.tabs["board"]:
				_to_tab("board", "Geh zurück zu den Aufträgen.")
		"bauplan":
			text = "Für den Orbit brauchst du zwei Stufen. Sie stehen schon in Bauplan 2: Der goldene Strich ist der Trenner, alles darunter fällt ab, wenn es leer ist."
			keys = [["slot", "Bauplan"]]
			mark = "bauplan"
			if hangar.front() != hangar.tabs["build"]:
				_to_tab("build", "Jetzt wird es ernst: Geh zurück in die Werkstatt.")
	if card():
		text = CARDS[id()][1]
		keys = [["ok", "weiter" if id() != "ende" else "Flugschule beenden"]]
	if id() in FLYING and ship != null:
		_say_flight(ship)
	if note != "" and id() in ["start", "abrechnung"]:
		text = note + " " + text


func _to_tab(name: String, why: String) -> void:
	text = why
	keys = [["tabs", "Reiter wechseln"]]
	mark = "tab_" + name


func _say_flight(ship: Ship) -> void:
	if ship.outcome != "":
		text = "Das war's für diesen Flug."
		return
	# Eine leere untere Stufe geht allem anderen vor
	if ship.ignited and ship.segs.size() > 1 and Parts.seg_fuel(ship.bottom()) <= 0.0:
		text = "Die untere Stufe ist leer. Wirf sie ab, dann zündet die nächste."
		keys = [["ok", "Stufe trennen"]]
		return
	if ship.delta_v() < 1.0 and id() in ["kurve", "schub_aus", "karte", "scheitel", "quer"]:
		text = "Der Treibstoff ist alle, für den Orbit reicht es diesmal nicht. Schließe den Flug ab und versuche es noch einmal."
		keys = [["ok", "Fallschirm"], ["skip", "abschließen"]]
		return
	match id():
		"zuenden":
			text = "Du stehst auf der Rampe. Zünde das Triebwerk, es läuft gleich mit Vollgas."
			keys = [["ok", "zünden"]]
		"steigen": text = "Du fliegst! Oben siehst du Höhe, Tempo und Treibstoff. Bleib gerade, bis du 1 km hoch bist."
		"neigen":
			text = "Neige die Rakete ein wenig nach rechts und lass wieder los. Sie behält die Richtung."
			keys = [["turn", "drehen"]]
			aim = 12.0
		"schub":
			if ship.clearance() > 2500.0:
				text = "Nimm den Schub ganz weg. Der Balken unter „Tempo“ zeigt ihn an."
				keys = [["thr", "mehr, weniger"]]
			else:
				text = "Gut! Steig noch weiter bis 2,5 km."
		"schirm":
			if lesson() == 2:
				text = "Gleich fällst du zurück zur Erde. Mach den Fallschirm bereit, er öffnet sich unten von selbst."
			else:
				text = "Ohne Schub fliegt die Rakete noch ein Stück hoch und fällt dann. Mach den Fallschirm bereit, er öffnet sich von selbst."
			keys = [["ok", "Fallschirm"]]
		"landen":
			text = "Jetzt ist nichts mehr zu tun. Schau zu oder spule bis zur Landung vor."
			keys = [["skip", "Flug abschließen"]]
		"kurve":
			aim = climb(ship.altitude())
			if ship.throttle < 0.9:
				text = "Gib Vollgas, sonst reicht es nicht bis in den Orbit."
				keys = [["thr", "mehr, weniger"]]
			else:
				text = "In den Orbit geht es zur Seite, nicht nur nach oben. Neige dich langsam nach rechts und folge dem goldenen Zeiger."
				keys = [["turn", "drehen"]]
		"schub_aus":
			text = "Die Bahn reicht jetzt hoch genug. Nimm den Schub ganz weg."
			keys = [["thr", "mehr, weniger"]]
		"karte":
			text = "Du steigst ohne Schub weiter. Öffne die Karte, dort siehst du deine Bahn."
			keys = [["map", "Karte"]]
		"scheitel":
			if ship.can_warp():
				text = "Die Linie ist dein Weg, der höchste Punkt heißt Apoapsis. Spule bis dorthin vor."
				keys = [["skip", "vorspulen"]]
			else:
				text = "Die Linie ist dein Weg, der höchste Punkt heißt Apoapsis. Warte noch, vorspulen geht erst über 20 km."
		"quer":
			aim = 90.0
			if absf(tilt() - aim) > 15.0 and ship.thrust_now <= 0.0:
				text = "Du bist oben. Dreh die Rakete waagerecht nach rechts, noch ohne Schub."
				keys = [["turn", "drehen"]]
			else:
				text = "Jetzt Vollgas, bis der tiefste Punkt der Bahn über 20 km liegt. Periapsis: %s" % view.dist(ship.orbit()[1])
				keys = [["thr", "mehr, weniger"], ["turn", "drehen"]]
		"orbit":
			text = "Geschafft! Schub ganz weg."
			keys = [["thr", "mehr, weniger"]]
		"bremsen":
			aim = -90.0
			if ship.delta_v() < 1.0:
				text = "Du bist im Orbit, aber zum Bremsen fehlt der Treibstoff. Beende den Flug, der Orbit zählt trotzdem."
				keys = [["abort", "halten: Flug beenden"]]
				aim = NAN
			elif absf(tilt() - aim) > 15.0 and ship.thrust_now <= 0.0:
				text = "Du bist im Orbit und fällst um die Erde herum, ganz ohne Schub. Nach Hause geht es rückwärts: Dreh die Rakete nach links."
				keys = [["turn", "drehen"]]
			else:
				text = "Gib Schub und bremse, bis die Periapsis unter 5 km liegt. Jetzt: %s" % view.dist(ship.orbit()[1])
				keys = [["thr", "mehr, weniger"], ["turn", "drehen"]]


## Kurzer Rat zur Neigung, passend zum Zeiger.
func turn_text() -> String:
	var off := aim - tilt()
	if absf(off) < 6.0:
		return "Gut so, halten"
	return "Weiter nach rechts" if off > 0.0 else "Weiter nach links"


# --- Zeichnen --------------------------------------------------------------------------------

func _key_row(ci: CanvasItem, pos: Vector2, width: float) -> float:
	if keys.is_empty():
		return 0.0
	var l: Dictionary = view.labels()
	var entries := keys.map(func(k: Array) -> Array: return [l[k[0]], k[1]])
	var layout := W.keys_layout(entries, width)
	W.keys(ci, pos, entries, layout, 1.0, Controls.on_pad(view.player))
	return layout[-1] * 28.0


func _title() -> String:
	return "Lektion %d von %d: %s" % [lesson() + 1, LESSONS.size(), LESSONS[lesson()]]


## In der Werkstatt steht die Ansage dort, wo sonst der Kalender ist.
func draw_bar(ci: CanvasItem, r: Rect2) -> void:
	ci.draw_rect(r, Style.PANEL)
	ci.draw_rect(r.grow(-0.5), Style.GOLD, false, 1.0)
	W.text(ci, r.position + Vector2(8, 17), _title(), Style.SMALL, Style.GOLD)
	var l: Dictionary = view.labels()
	var skip := [[l["payload"], "Lektion überspringen"]]
	var wide := W.key_width(skip[0][0]) + 6.0 + W.text_width(skip[0][1], Style.SMALL)
	if can_skip():
		W.text(ci, Vector2(r.end.x - wide - 6.0 + W.key_width(skip[0][0]) + 6.0, r.position.y + 17.0), skip[0][1], Style.SMALL, Style.DIM)
		W.key(ci, Vector2(r.end.x - wide - 6.0, r.position.y + 1.0), skip[0][0], 1.0, Controls.on_pad(view.player))
	W.para(ci, r.position + Vector2(8, 23), r.size.x - 16.0, text)


## Tasten zur Ansage, im Streifen über der Tastenhilfe.
func draw_keys(ci: CanvasItem, r: Rect2) -> void:
	ci.draw_rect(r, Style.PANEL)
	ci.draw_rect(r.grow(-0.5), Style.GOLD, false, 1.0)
	W.text(ci, r.position + Vector2(12, 31), "Jetzt:", Style.MEDIUM, Style.GOLD)
	var x := maxf(72.0, 12.0 + W.text_width("Jetzt:", Style.MEDIUM) + 10.0)
	_key_row(ci, r.position + Vector2(x, 14), r.size.x - x - 8.0)


## Goldener Rahmen um das, worum es gerade geht.
func draw_mark(ci: CanvasItem, r: Rect2) -> void:
	ci.draw_rect(r.grow(1.0), Color(Style.GOLD, 0.7 + 0.3 * sin(Time.get_ticks_msec() / 250.0)), false, 3.0)


## Im Flug links oben, wo sonst die Aufträge stehen. Gibt die Unterkante zurück.
func draw_field(ci: CanvasItem, pos: Vector2, width: float) -> float:
	var dial := 0.0 if is_nan(aim) else 72.0
	var lines := W.para_lines(text, width - 16.0 - dial) * ThemeDB.fallback_font.get_height(Style.SMALL)
	var l: Dictionary = view.labels()
	var rows: int = 0 if keys.is_empty() else W.keys_layout(keys.map(func(k: Array) -> Array: return [l[k[0]], k[1]]), width - 16.0)[-1]
	var body := lines if dial == 0.0 else maxf(lines + (20.0 if lines > 64.0 else 0.0), 84.0)     # unter dem Zeiger steht noch der Rat dazu
	var r := Rect2(pos, Vector2(width, 14.0 + body + rows * 28.0))
	W.field(ci, r, Style.GOLD)
	W.para(ci, pos + Vector2(8, 6), width - 16.0 - dial, text)
	if dial > 0.0:
		_draw_dial(ci, Vector2(r.end.x - 40.0, pos.y + 36.0), 28.0)
		W.text(ci, Vector2(pos.x + 8.0, pos.y + 6.0 + body), turn_text(), Style.SMALL, Style.GOOD if absf(aim - tilt()) < 6.0 else Style.GOLD, HORIZONTAL_ALIGNMENT_RIGHT, width - 16.0)
	_key_row(ci, pos + Vector2(8, 12.0 + body), width - 16.0)
	return r.end.y


## Zeigt nach oben, wenn die Rakete senkrecht steht. Gold ist das Ziel, weiß die Rakete.
func _draw_dial(ci: CanvasItem, c: Vector2, r: float) -> void:
	ci.draw_circle(c, r, Style.BACK)
	ci.draw_arc(c, r, 0.0, TAU, 40, Style.DIM, 1.0)
	var goal := Vector2.UP.rotated(deg_to_rad(aim))
	ci.draw_line(c, c + goal * r, Style.GOLD, 5.0)
	var now := Vector2.UP.rotated(deg_to_rad(tilt()))
	ci.draw_line(c - now * r * 0.35, c + now * r * 0.85, Color.WHITE, 2.0)
	ci.draw_colored_polygon(PackedVector2Array([c + now * r, c + now * r * 0.6 + now.orthogonal() * 5.0, c + now * r * 0.6 - now.orthogonal() * 5.0]), Color.WHITE)


## Karte über der Werkstatt, für alles, was man nur lesen muss.
func draw_card(ci: CanvasItem, r: Rect2) -> void:
	ci.draw_rect(r, Color(Style.BACK, 0.8))
	var width := r.size.x - 80.0
	var h := W.para_lines(text, width - 48.0) * ThemeDB.fallback_font.get_height(Style.SMALL)
	var box := Rect2(r.position.x + 40.0, r.position.y + 60.0, width, h + 128.0)
	W.card(ci, box, false, Style.PANEL, Style.GOLD)
	W.text(ci, box.position + Vector2(24, 26), _title(), Style.SMALL, Style.GOLD)
	W.text(ci, box.position + Vector2(24, 58), CARDS[id()][0], Style.LARGE)
	W.para(ci, box.position + Vector2(24, 76), width - 48.0, text)
	if closed:
		W.text(ci, Vector2(box.position.x + 24.0, box.end.y - 18.0), "Warte, bis Spieler %d fertig ist, oder beende die Flugschule im Menü." % (2 - view.player), Style.SMALL, Style.DIM)
	else:
		_key_row(ci, Vector2(box.position.x + 24.0, box.end.y - 36.0), width - 48.0)
