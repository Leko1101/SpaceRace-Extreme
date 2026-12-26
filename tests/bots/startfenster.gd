extends "res://tests/bots/helfer.gd"
## Der letzte Start in Woche 12 gehört dem Sternenschiff, siehe Campaign.keeps_last(). Im Spiel will es ihn noch nicht haben,
## deshalb steht hier ein Schiff, das wants_last_flight() schon beantwortet.
const Projects = preload("res://scripts/projects/index.gd")
const Schiff = preload("res://scripts/projects/starship.gd")

class Geflogen extends "res://scripts/projects/starship.gd":
	func wants_last_flight(_c) -> bool: return departed.is_empty()

class Attrappe extends "res://scripts/projects/project.gd":
	func ship_part(_c) -> Dictionary: return {"antrieb": 3}

class Haelfte:
	var camp
	var mission
	var joint
	var player := 0
	var simulation := false

func copy(c: Campaign) -> Campaign:
	var e := Campaign.new(1); e.from_dict(JSON.parse_string(JSON.stringify(c.to_dict()))); return e

func ship(c: Campaign) -> Schiff: return c.team.projects["starship"]

## Woche 12 mit so vielen fertigen Zukunftsprojekten. kind leer heißt: Das Schiff hat nicht einmal eine Richtung.
func last_week(future := 0, kind := "forschung") -> Campaign:
	var c := with_base("ebene"); c.team.base.project = {}; c.week = Campaign.WEEKS; c.plan["stage"] = "fertig"; c.events = {}; ship(c).kind = kind
	for i in future: var p := Attrappe.new(); p.setup("z%d" % i, "Zukunft", "x"); p.finished = [["forschung", 8]]; c.team.projects["z%d" % i] = p
	return c

func start(c: Campaign, who: int) -> void: c.launch(who, []); c.land(who, 300.0)

## Fliegt den Start vom Dock bis zum Ende, ohne eine Taste zu drücken: Auch dann geht jede Phase vorbei.
func fly_last(c: Campaign, who: int) -> void:
	check(c.launch_last(who), "Der letzte Flug beginnt nicht"); check(not c.week_finished() and not c.last_ready() and not c.launch_last(1 - who), "Während des letzten Fluges")
	var s = Ship.new(["kapsel", "tank_m", "luna"], {"computer": 3}); s.epoch = c.aloft[who]["start"]
	var h := Haelfte.new(); h.camp = c; h.player = who; h.mission = Mission.new(c, who)
	for k in s.challenges.values(): k.begin(s, h)
	s.challenges["launch"].start(s, ship(c).status(c))
	while s.outcome == "" and s.t < 600.0: s.update(D)
	check(s.outcome == "away", "Das Schiff kommt nicht weg: %s" % s.outcome); s.challenges["launch"].result(s, h); c.land(who, s.t); ship(c).depart(c, who)

func t_startfenster() -> void:
	var plain = Projects.scripts["starship"]; var playable: Dictionary = Parts.playable.duplicate(); Parts.playable["starship"] = true
	# So ist es heute im Spiel: Das Schiff fragt nicht danach, alle sechs Starts gehören euch
	var e: Campaign; var c := last_week()
	for who in [0, 1, 0, 1, 0]: start(c, who)
	check(not c.keeps_last() and not c.last_ready() and not c.launch_last(0) and c.starts_left(1) == 1, "Ohne geflogenen Start fehlt einer"); start(c, 1)
	check(c.week_finished(), "Ohne geflogenen Start endet Woche 12 nicht"); c.next_week(); check(c.over and not ship(c).departed.is_empty(), "Das alte Ende fehlt")
	Projects.scripts["starship"] = Geflogen
	# Mit keinem, einem und zwei Zukunftsprojekten, auch ganz ohne Richtung
	for n in 4:
		var what := "%d Zukunftsprojekte" % n if n < 3 else "ohne Richtung"
		c = last_week(n if n < 3 else 0, "forschung" if n < 3 else ""); check(c.starts_left(0) == 3 and c.starts_left(1) == 3 and not c.last_ready(), "%s: Am Montag fehlt schon ein Start" % what)
		for who in [0, 0, 0, 1]: start(c, who)
		check(c.starts_left(0) == 0 and c.starts_left(1) == 1 and not c.last_ready(), "%s: Vor dem fünften Start: %d" % [what, c.starts_left(1)])
		c.launch(1, []); check(c.starts_left(1) == 0 and not c.last_ready() and not c.launch_last(0), "%s: Das Schiff startet, während noch jemand fliegt" % what); c.land(1, 300.0)
		check(c.last_ready() and not c.week_finished(), "%s: Das Startfenster ist nicht offen" % what)
		var today := c.day(); fly_last(c, n % 2); check(c.week_finished() and c.day() == today and c.starts_left(0) == 0 and c.starts_left(1) == 0, "%s: Nach dem letzten Flug: %s" % [what, c.used])
		check(ship(c).departed.get("week") == 12 and ship(c).bonus.values().any(func(b: int) -> bool: return b != 0), "%s: Der Flug zählt nicht: %s" % [what, ship(c).bonus])
		var end: Dictionary = ship(c).departed.duplicate(true); c.next_week(); check(c.over and not c.keeps_last() and ship(c).departed == end, "%s: Kein Ende" % what)
	# Beide haben noch einen Start: Wer zuerst fliegt, bekommt ihn
	c = last_week()
	for who in [0, 1, 0, 1]: start(c, who)
	check(c.starts_left(0) == 1 and c.starts_left(1) == 1, "Vor dem fünften Start"); c.launch(0, []); check(c.starts_left(1) == 0, "Der sechste Start ist nicht mehr frei"); c.land(0, 300.0); check(c.last_ready(), "Fenster nach zwei und drei Starts")
	# Früher fertig: Das Fenster bleibt offen, und wer es sich anders überlegt, darf wieder fliegen
	c = last_week(); start(c, 0); c.set_ready(0, true); check(not c.last_ready(), "Eine Person allein öffnet das Fenster")
	c.set_ready(1, true); check(c.last_ready() and not c.week_finished(), "Beide fertig, aber kein Fenster"); c.set_ready(1, false); check(c.starts_left(1) == 3 and not c.last_ready(), "Fertig lässt sich nicht zurücknehmen")
	c.set_ready(1, true); e = copy(c); e.launch_last(1); e.set_ready(0, false); check(e.starts_left(0) == 0, "Neben dem letzten Flug startet noch jemand")
	fly_last(c, 1); c.set_ready(0, false); c.set_ready(1, false); check(c.starts_left(0) == 0 and c.starts_left(1) == 0 and c.week_finished(), "Nach dem Abflug gibt es wieder Starts: %d, %d" % [c.starts_left(0), c.starts_left(1)])
	# Vor Woche 12 ist nichts aufgehoben
	c = last_week(); c.week = 11
	for who in [0, 1, 0, 1, 0]: start(c, who)
	check(c.starts_left(1) == 1 and not c.keeps_last(), "Schon Woche 11 hebt einen Start auf")
	# Speichern: vor dem Fenster, im offenen Fenster, mitten im letzten Flug und danach
	c = last_week()
	for who in [0, 1, 0, 1]: start(c, who)
	e = copy(c); check(e.starts_left(0) == 1 and e.starts_left(1) == 1 and e.keeps_last(), "Geladen vor dem fünften Start"); start(e, 1); check(e.last_ready(), "Geladen: kein Fenster")
	e = copy(e); check(e.last_ready() and e.used == [2, 3], "Geladen im offenen Fenster: %s" % [e.used])
	e.launch_last(0); e = copy(e); check(e.last_ready() and e.used == [2, 3] and e.aloft == [{}, {}], "Beendet im letzten Flug: %s" % [e.used])
	fly_last(e, 0); e = copy(e); check(e.week_finished() and e.last_flown and e.starts_left(0) == 0, "Geladen nach dem letzten Flug"); e.next_week(); check(e.over, "Geladen: kein Ende")
	# Ein Stand von früher: Der Wert fehlt, und in Woche 12 sind schon alle sechs Starts verbraucht. Das Schiff startet trotzdem.
	c = last_week(); for who in [0, 1, 0, 1, 0]: start(c, who)
	c.used[1] = 3; var old: Dictionary = JSON.parse_string(JSON.stringify(c.to_dict())); old.erase("last_flown"); e = Campaign.new(1); e.from_dict(old)
	check(not e.last_flown and e.starts_left(0) == 0 and e.starts_left(1) == 0 and e.last_ready(), "Alter Stand ohne freien Start"); fly_last(e, 1); check(e.week_finished(), "Alter Stand kommt nicht ans Ende")
	Projects.scripts["starship"] = plain; Parts.playable = playable
	verdict("STARTFENSTER")
