extends RefCounted
## Grundgerüst eines Reiters der Werkstatt. Die Reihenfolge und die Namen stehen in index.gd.
##
## Ein neuer Reiter überschreibt step(), draw(), help() und hint(). Reiterleiste, Kalender, Meldungen und Tastenhilfe zeichnet
## hangar.gd. Beim Zeichnen trägt jeder seine Klickflächen in hangar.hits ein: [Fläche, Aktion links, Aktion rechts].

const Parts = preload("res://scripts/parts.gd")
const Campaign = preload("res://scripts/campaign.gd")
const Market = preload("res://scripts/market.gd")
const Progress = preload("res://scripts/progress.gd")
const Goods = preload("res://scripts/goods.gd")
const Controls = preload("res://scripts/controls.gd")
const Art = preload("res://scripts/art.gd")
const Style = preload("res://scripts/style.gd")
const Widgets = preload("res://scripts/widgets.gd")
const Symbols = preload("res://scripts/symbols.gd")

const PANEL := Style.PANEL
const TEXT := Style.TEXT
const DIM := Style.DIM
const GOOD := Style.GOOD
const BAD := Style.BAD
const GOLD := Style.GOLD
const TOP := 144.0                  # hier beginnt der Inhalt
const M := 12.0                     # Rand links und rechts
const HELP := 60.0                  # Höhe der Tastenhilfe unten
const STRIP := 50.0                 # Streifen darüber für Meldung, Haltebalken oder Hinweis, er verdeckt nie Inhalte
## Kurze Namen für Kacheln und Stapel. Der volle Name steht in der Beschreibung.
const SHORT := {
	"kapsel_l": "Kapsel L", "kapsel_xl": "Reise", "seitentank": "Seite", "wespe": "Wespe", "funke": "Funke", "merkur": "Merkur", "luna": "Luna", "titan": "Titan", "testtriebwerk": "Nova",
	"trenner": "Trenner", "booster": "Booster", "beine": "Beine", "schirm": "Schirm", "duesen": "Düsen", "hitzeschild": "Schild", "greifarm": "Arm", "messgeraet": "Messen", "modul": "Modul",
}

var hangar: Control                 # hangar.gd (ohne genauen Typ wegen gegenseitigem Laden), darauf wird gezeichnet
var ci: Control:
	get: return hangar
var view:                           # player_view.gd
	get: return hangar.view


## Einmal beim Anlegen, bevor es ein Spiel gibt.
func attach(h: Control) -> void:
	hangar = h


## Neues Spiel: Zeiger wieder an den Anfang.
func reset() -> void:
	pass


## Ein anderer Reiter kommt nach vorn: Angefangenes loslassen.
func leave() -> void:
	pass


## Liest die Tasten, jedes Bild einmal, solange der Reiter vorn ist.
func step() -> void:
	pass


## Zeichnet den Inhalt zwischen top und bottom.
func draw(_top: float, _bottom: float) -> void:
	pass


## [Taste, Aktion] für die Tastenhilfe, l sind die Namen der Tasten.
func help(_l: Dictionary) -> Array:
	return []


## Ein Satz im Streifen über der Tastenhilfe, solange keine Meldung wartet.
func hint() -> String:
	return ""


## Unterkante des Inhalts, darunter liegen Streifen und Tastenhilfe.
func low() -> float:
	return ci.size.y - HELP - STRIP - 16.0


static func short_name(id: String) -> String:
	var base := Parts.base_of(id)
	if base == "modul" and Parts.special.has(id):
		return Parts.part(id)["name"]
	return SHORT.get(id, SHORT.get(base, Parts.PARTS[base]["name"]))


## Eigenschaften in einer Zeile. Passt sie nicht in lines Zeilen, werden die langen Erklärungen gekürzt, der Markt zeigt sie immer ganz.
static func trait_text(item: Dictionary, width: float, lines: int, lead := "") -> String:
	var s: String = lead + " · ".join(Market.trait_lines(item).map(func(t: Array) -> String: return t[0])).replace(" Bergungschance", "")
	if Widgets.para_lines(s, width) > lines:
		s = s.replace("Zweites Leben: übersteht einen Absturz auf der Erde", "Zweites Leben auf der Erde").replace("Glücksbringer: Auftragsgeld", "Auftragsgeld").replace("Belohnung: ", "").replace("Nachbrenner 10 s: Schub", "Nachbrenner")
	return s
