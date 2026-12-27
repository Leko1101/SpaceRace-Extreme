extends RefCounted
## Gemeinsame Farben, Schriftstufen und Abstände. Nur Daten, damit auch die Spiellogik sie laden kann.

# Bedeutung: Orange gehört nur Spieler 1, Blau nur Spieler 2, Gold heißt Belohnung.
# Handlungshinweise stehen im Flug in hellem Text, Orange kommt sonst nur in Flammen vor.
const PLAYERS: Array[Color] = [Color("ff8a3d"), Color("3dbbff")]
const TEXT := Color("e8edf5")
const DIM := Color("8b97ab")
const FOOTNOTE := Color("7a88a0")
const GOOD := Color("7be08a")
const BAD := Color("ff6b6b")
const GOLD := Color("ffd866")
const WISSEN := Color("4fd6d6")
const TARGET := Color("c58bff")     # angepeiltes Ziel im Flug
const DUEL := Color("c9b5ff")
const DUEL_BACK := Color("2a2140")
const DUEL_EDGE := Color("8f6bff")

# Flächen
const BACK := Color("0c111b")       # Hangar, Abrechnung und Felder im Flug
const BACK_MENU := Color("0a0e17")  # Titel und Auftragsvergabe
const PANEL := Color("151b28")
const SELECTED := Color("26334d")
const DIVIDER := Color("2b3447")
const VEIL := Color(0.03, 0.05, 0.09)       # Schleier über dem Spiel, Deckkraft je Aufruf
const EVENTS := {"sturm": Color("5a2b35"), "messe": Color("4a431f"), "rabatt": Color("1f4a35"), "forschung": Color("223d63")}

## Seltenheit: normal, Selten, Episch, Legendär, Einzelstück
const TIERS: Array[Color] = [DIM, Color("4d9bff"), Color("b56cff"), Color("ffc53d"), Color("ff6fae")]

# Welt, soweit mehrere Skripte dieselbe Farbe brauchen
const SPACE := Color("05070d")
const SKY := Color("5da9e8")
const MOON := Color("b5b5bd")
const CRATER := Color("93939c")
const METAL := Color("c9ced8")
const SCRAP := Color("7d6a5a")
const SCRAP_DARK := Color("5a5f6b")
const FLAME := Color("ff9a3d")
const CHAR := Color("75675f")               # dunkelt verkohlte Teile ab

# Boden der Erde, im Flug und auf der Karte gleich
const GRASS := Color("4c8a45")
const FOREST := Color("3c7044")
const STEPPE := Color("85864c")
const DESERT := Color("ae9560")
const TUNDRA := Color("748674")
const SNOW := Color("c3ced6")
const SEA := Color("2f6da3")
const SEA_DEEP := Color("235482")
const MARE := Color("7f7f8a")       # dunkle Ebenen auf dem Mond
const MOON_GROUND := Color("9a9aa2")
const MARS_GROUND := Color("b5674a")
const MARS_FAR := Color("94513b")
const MARS_GLOW := Color("e0a383")
const ROCK := Color("77706a")       # Asteroid
const ROCK_FAR := Color("5c5651")
const SUN := Color("ffd98a")
const SUN_GLOW := Color("ffb04d")
const PAD := Color("8a8f99")
const TOWER := Color("b04a3a")
const TOWER_DARK := Color("8f3a2d")

# Himmel nach Höhe: [Meter, ganz oben, über dem Horizont]
const SKIES := [
	[0.0, Color("4793d6"), Color("a5d1ee")], [3000.0, Color("2f73b8"), Color("86bce4")], [7000.0, Color("163c6e"), Color("4a86bd")],
	[12000.0, Color("0a1a36"), Color("25517f")], [20000.0, SPACE, Color("0a1a30")], [30000.0, SPACE, SPACE],
]
# Der Mars: gelber Staub in dünner Luft, schnell dunkel nach oben. Wo die Sonne tief steht, wird der Rand blau.
const MARS_SKIES := [
	[0.0, Color("a87256"), Color("dcae88")], [2000.0, Color("7d4f3f"), Color("cb9473")], [5000.0, Color("3a2526"), Color("93604c")],
	[8000.0, Color("120e16"), Color("4c3230")], [12000.0, SPACE, Color("1c1315")], [18000.0, SPACE, SPACE],
]
const MARS_DUSK := Color("7fa3c4")
const STORM_HIGH := Color("333b48")
const STORM_LOW := Color("6d7784")
const AIR_GLOW := Color("7cc4ff")
const SHADE_WOOD := Color("6b4a2f")
const HEAT_HOT := Color("fff0c0")
const RAIN := Color("a9c1dd")
const HEAT_DANGER := Color("ff2a1a")
const HEAT_COOL := Color("e0401a")

# Schriftstufen (die nächste nach LARGE ist 48) und Abstände. Titel, Auftragsvergabe und Abrechnung haben noch eigene Größen.
const SMALL := 14
const MEDIUM := 18
const LARGE := 26
const GAP := 8.0
const FIELD := Color(BACK, 0.88)    # so deckend, dass auch gedämpfter Text vor weißen Wolken 4,5 Kontrast hat
