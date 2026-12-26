extends RefCounted
## Grundgerüst eines Ortes im Flug: was dort zu sehen ist, was die Anzeige sagt und wie die Kamera steht.
## Das Gegenstück zu challenges/, dort stehen die Regeln. Ein Ort rechnet nichts aus, was den Flug entscheidet.
##
## Jede Bildschirmhälfte hat von jedem Ort ein eigenes Objekt. flight.gd und hud.gd fragen alle der Reihe nach und kennen keinen beim Namen.
## Gezeichnet wird auf flight, Anzeigen auf hud.ci. cam ist immer [Kamera x, y, oben x, oben y, Pixel je Meter, Bildmitte].
## at(cam, x, y) rechnet einen Ort in der Welt in einen Punkt auf dem Schirm um.
##
## Muster hängen an festen Feldern um den Himmelskörper, nie am Bild, an einer Zufallszahl oder am Zoom, und folgen einer Perspektive.
## Gewackelt wird nur flight. Was auf hud.ci liegt, bleibt ruhig.

const Ship = preload("res://scripts/ship.gd")
const Style = preload("res://scripts/style.gd")

var flight                          # flight.gd (ohne Typ wegen gegenseitigem Laden)
var view: get = _view               # die Bildschirmhälfte
var hud: get = _hud


func _view():
	return flight.view


func _hud():
	return flight.hud


static func at(cam: Array, x: float, y: float) -> Vector2:
	var dx: float = x - cam[0]
	var dy: float = y - cam[1]
	return cam[5] + Vector2(dx * cam[3] - dy * cam[2], -(dx * cam[2] + dy * cam[3])) * cam[4]


# --- Ablauf ------------------------------------------------------------------

## Ein Flug beginnt.
func begin() -> void:
	pass


## Jedes Bild, nur für die Optik.
func step(_ship: Ship, _delta: float) -> void:
	pass


## Eigene Tasten. true = die üblichen Tasten für Stufe, Lagehilfe, Ziel, Fracht, Vorspulen und Karte gelten gerade nicht.
func input(_ship: Ship) -> bool:
	return false


## Antwort auf einen Eintrag aus ship.events: Meldung, Geräusch, Rütteln, Buchung. true = erledigt.
func event(_ship: Ship, _what: String) -> bool:
	return false


# --- Bild --------------------------------------------------------------------

## Gehört das Bild gerade diesem Ort? Dann zeichnet er das Schiff und stellt die Kamera, und die Mitte der Anzeige bleibt frei.
func owns(_ship: Ship) -> bool:
	return false


## Mitte des Bildes in der Welt, [x, y]. Nur wenn das Bild ihm gehört.
func center(_ship: Ship) -> Array:
	return []


## Wohin die Kamera will: [Pixel je Meter, Bildhöhe der Mitte]. [] = wie sonst auch.
func aim(_ship: Ship) -> Array:
	return []


## Zeichnet das Schiff samt Hilfslinien. Nur wenn das Bild ihm gehört.
func draw_ship(_ship: Ship, _cam: Array) -> void:
	pass


## Hat der Boden hier in der Nähe Hügel, Gruben oder Schatten? Dann fragt die Welt nach height() und light().
func rough(_ship: Ship) -> bool:
	return false


## Höhe des Bodens in Metern über dem glatten Himmelskörper, off Meter rechts vom Schiff. Sie muss zu challenge.ground() passen.
func height(_ship: Ship, _off: float) -> float:
	return 0.0


## Wie hell der Boden dort ist, 0 bis 1.
func light(_ship: Ship, _off: float) -> float:
	return 1.0


## Vor dem Boden, hinter Rauch und Schiff.
func draw_back(_ship: Ship, _cam: Array) -> void:
	pass


## Vor dem Schiff.
func draw_front(_ship: Ship, _cam: Array) -> void:
	pass


## Halbe Größe eines Anflugziels in Metern, damit es ins Bild passt. 0 = nicht seins.
func size(_target: String) -> float:
	return 0.0


## Zeichnet ein Anflugziel. pos auf dem Schirm, k Pixel je Meter. true = gezeichnet.
func draw_target(_target: String, _pos: Vector2, _k: float) -> bool:
	return false


## Die Hälfte der Person, die bei einem gemeinsamen Manöver hilft: das Bild ihrer Rolle in area. ship fliegt die andere. true = gezeichnet.
func draw_role(_id: String, _ship: Ship, _ci: CanvasItem, _area: Rect2) -> bool:
	return false


## Wie ein Flug ausgeht, den jemand hier von Hand beendet, "" wenn er abgebrochen ist. Wer sicher steht, verliert nichts.
func leave(_ship: Ship) -> String:
	return ""


# --- Anzeige -----------------------------------------------------------------

## Name der Flugphase für die Tastenhilfe, "" wenn hier nichts Besonderes ist.
func phase(_ship: Ship) -> String:
	return ""


## Tasten je eigener Phase: Name -> [[Kurzname in Controls.SHORT, Text], …].
func help() -> Dictionary:
	return {}


## Was gerade zu tun ist: [Taste aus l oder "", Text], [] wenn nichts.
func hint(_ship: Ship, _l: Dictionary) -> Array:
	return []


## Eigene große Werte oben statt Höhe, Tempo und Treibstoff. x0 = linker Rand, col = Breite einer Spalte. true = gezeichnet.
func strip(_ship: Ship, _x0: float, _col: float) -> bool:
	return false


## Weitere Zeilen bei den Bahnwerten: [Name, Wert, Farbe].
func rows(_ship: Ship) -> Array:
	return []


## Felder am unteren Rand, mit hud._row(), hud._gauge() oder hud._prompt().
func bottom(_ship: Ship) -> void:
	pass


## Überschrift der Abrechnung: [Text, Farbe, "haken" | "kreuz" | "stopp"], [] für die übliche.
func title(_ship: Ship) -> Array:
	return []


## Bild für die linke Spalte der Abrechnung, wenn hier etwas anderes flog als die Rakete aus der Werkstatt.
func portrait(_ship: Ship, _ci: CanvasItem, _area: Rect2) -> void:
	pass


## Zeichen für eine Auftragsart, die symbols.gd nicht kennt. w = Strichstärke. true = gezeichnet.
static func sign(_ci: CanvasItem, _kind: String, _c: Vector2, _r: float, _col: Color, _w: float) -> bool:
	return false
