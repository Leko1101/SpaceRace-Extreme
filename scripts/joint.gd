extends RefCounted
## Gemeinsames Manöver: Eine Person fliegt, die andere hilft von der Werkstatt aus. Beide leben in der Zeit dieses einen Fluges.
## Reine Logik ohne Knoten. main.gd besitzt das einzige Objekt, jede Bildschirmhälfte erreicht es als view.joint.
##
## Ablauf: offer() ruft, die andere Hälfte zeigt den Ruf in der Werkstatt, die Nutzlasttaste nimmt an. Ab da bekommt die
## Herausforderung in jedem Rechenschritt assist(). Steigt die helfende Person aus, steht der Flug, bis sie zurückkommt oder die
## fliegende allein weitermacht. Vorspulen und Zeitraffer gelten nur, wenn beide sie wollen. Niemand verliert dabei einen Start,
## und gespeichert wird nichts davon: Laden führt wie immer auf den Stand vor dem Start.
##
## Eine neue Rolle braucht nur zwei Dateien, hier das Beispiel Ring:
##
##   scripts/challenges/ring.gd
##     const ROLE := {"id": "ring", "name": "Ring bremsen", "text": "Halte den Ring an, damit Spieler 1 andocken kann.",
##         "keys": [["turn", "Ring bremsen"], ["payload", "Klammern zu"]]}     # Kurznamen aus Controls.SHORT, nie leer
##     var joint
##     var pilot := 0
##     func begin(_s, view) -> void:
##         joint = view.joint
##         pilot = view.player
##     func check(s, _dt: float) -> void:                # oder step(), solange sie den Flug übernimmt
##         if near(s): joint.offer(pilot, self, s, ROLE)   # darf in jedem Schritt kommen, gerufen wird einmal je Flug
##     func assist(_s, hand: Dictionary, dt: float) -> void:   # nur solange jemand hilft
##         spin -= hand["turn"] * 0.2 * dt
##         if absf(spin) < 0.01: joint.end("Der Ring steht still.")
##
##   scripts/scenes/hotel.gd, gefragt wird das Objekt der helfenden Hälfte
##     func draw_role(id: String, ship, ci: CanvasItem, area: Rect2) -> bool:   # true = gezeichnet, area bleibt frei von Anzeigen
##
## hand: "turn" und "thrust" von -1 bis 1, "strafe" solange die Haltetaste gedrückt ist, "payload" genau einen Schritt lang.
## Nennt keys die Haltetaste "hold", gehört sie der Rolle, dann gibt es nur Vorspulen und keinen Zeitraffer.
## Hilft niemand, geht der Flug normal weiter, helping(pilot) sagt es der Herausforderung. Am Boden rechnet das Schiff nur mit s.busy.

const ASK := 8.0                    # so lange gilt der Wunsch vorzuspulen, in Sekunden

var state := ""                     # "", ruf, laeuft, wartet
var pilot := -1                     # wer fliegt, die andere Person hilft
var role := {}
var ship = null                     # nur während des Manövers, end() lässt es los
var owner = null                    # die Herausforderung mit assist()
var hand := {}
var note := ""                      # was die helfende Person nach dem Ende liest
var asked := [0.0, 0.0]             # Wunsch vorzuspulen, Restzeit je Person
var holds := [false, false]         # hält die Zeitraffertaste
var go := false                     # in diesem Bild haben beide dem Vorspulen zugestimmt
var closed: Array = [[], []]        # Rollen, die im laufenden Flug dieser Person schon vorbei sind


func _init() -> void:
	_rest()


# --- Für die Herausforderung ---------------------------------------------------

## Ruft die andere Person. true, solange der Ruf oder das Manöver läuft. Gibt es schon ein anderes, später noch einmal fragen.
func offer(player: int, challenge, s, what: Dictionary) -> bool:
	assert(not what["keys"].is_empty(), "Jede Rolle braucht eine Zeile in der Tastenhilfe")
	if state != "":
		return pilot == player and role["id"] == what["id"]
	if what["id"] in closed[player] or s.outcome != "":
		return false
	state = "ruf"
	pilot = player
	owner = challenge
	ship = s
	role = what
	s.stop_skip()
	return true


## Hilft gerade jemand diesem Flug?
func helping(player: int) -> bool:
	return state == "laeuft" and pilot == player


## Beendet Ruf oder Manöver. Mit again = true darf dieselbe Rolle in diesem Flug noch einmal rufen.
func end(message := "Das Manöver ist vorbei.", again := false) -> void:
	if state == "":
		return
	if not again:
		closed[pilot].append(role["id"])
	note = message
	_rest()


# --- Für die Bildschirmhälften -------------------------------------------------

func calls(player: int) -> bool:
	return state in ["ruf", "wartet"] and pilot == 1 - player


func helps(player: int) -> bool:
	return state == "laeuft" and pilot == 1 - player


## Der Flug dieser Person steht, weil die andere ausgestiegen ist.
func waits(player: int) -> bool:
	return state == "wartet" and pilot == player


func accept(player: int) -> bool:
	if not calls(player):
		return false
	state = "laeuft"
	_calm()
	return true


## Die helfende Person geht. Beide pausieren, außer der Flug ist ohnehin entschieden.
func leave() -> void:
	if state != "laeuft":
		return
	if ship.outcome != "":
		end()
		return
	state = "wartet"
	_calm()


func alone() -> void:
	end("Spieler %d fliegt allein weiter." % (pilot + 1))


## Der Flug dieser Person ist vorbei.
func landed(player: int) -> void:
	if pilot == player:
		end("Der Flug von Spieler %d ist vorbei." % (player + 1))
	closed[player] = []


## Neue Runde oder geladener Stand.
func reset() -> void:
	_rest()
	closed = [[], []]


## Einmal je Bild, bevor die Hälften ihre Tasten melden.
func frame(delta: float) -> void:
	go = false
	for p in 2:
		asked[p] = maxf(0.0, asked[p] - delta) if can_skip() else 0.0
		holds[p] = false


## Eingaben der helfenden Person für die nächsten Schritte. Wer eingreift, hält das Vorspulen an.
func take(turn: float, thrust: float, hold: bool, payload: bool) -> void:
	hand["turn"] = turn
	hand["thrust"] = thrust
	hand["strafe"] = hold
	hand["payload"] = hand["payload"] or payload
	if absf(turn) > 0.3 or absf(thrust) > 0.3 or payload:
		ship.stop_skip()


## Nach jedem Rechenschritt des Schiffs, auch im Zeitraffer.
func step(s, dt: float) -> void:
	if state != "laeuft" or s != ship:
		return
	owner.assist(s, hand, dt)
	hand["payload"] = false


# --- Zeitraffer, nur gemeinsam ---------------------------------------------------

func can_skip() -> bool:
	return state == "laeuft" and not ship.finishing and (ship.hands_off() or ship.can_warp() and not ship.next_event().is_empty())


## Wunsch vorzuspulen, nochmal drücken nimmt ihn zurück. false = es geht gerade nicht.
func ask_skip(player: int) -> bool:
	if not can_skip():
		return false
	asked[player] = 0.0 if asked[player] > 0.0 else ASK
	if asked[0] > 0.0 and asked[1] > 0.0:
		asked = [0.0, 0.0]
		go = true
	return true


## Braucht die Rolle die Haltetaste selbst?
func own_hold() -> bool:
	return role["keys"].any(func(k: Array) -> bool: return k[0] == "hold")


func ask_hold(player: int, on: bool) -> void:
	holds[player] = on and state == "laeuft" and ship.can_warp() and (player == pilot or not own_hold())


func warping() -> bool:
	return holds[0] and holds[1]


## Eine Zeile für diese Person: [Kurzname der Taste oder "", Text].
func status(player: int) -> Array:
	var other := "Spieler %d" % (2 - player)
	if state == "ruf" and pilot == player:
		return ["", "%s ist gerufen: %s" % [other, role["name"]]]
	if state != "laeuft":
		return ["", ""]
	if ship.skip_left > 0.0 or ship.finishing:
		return ["", "Ihr spult beide vor"]
	if warping():
		return ["", "Zeitraffer für euch beide"]
	if asked[1 - player] > 0.0:
		return ["skip", "%s will vorspulen, stimmst du zu?" % other]
	if holds[1 - player] and (player == pilot or not own_hold()):
		return ["hold", "halten: %s will Zeitraffer" % other]
	if asked[player] > 0.0:
		return ["", "Vorspulen, sobald %s zustimmt" % other]
	if holds[player]:
		return ["", "Zeitraffer geht bei dieser Aufgabe nicht" if own_hold() else "Zeitraffer, sobald %s mithält" % other]
	return ["", "%s hilft: %s" % [other, role["name"]] if player == pilot else ""]


## Nichts läuft weiter, was jemand vorher gedrückt hat.
func _calm() -> void:
	hand = {"turn": 0.0, "thrust": 0.0, "strafe": false, "payload": false}
	asked = [0.0, 0.0]
	holds = [false, false]
	go = false
	if ship != null:
		ship.stop_skip()


func _rest() -> void:
	state = ""
	pilot = -1
	role = {}
	ship = null
	owner = null
	_calm()
