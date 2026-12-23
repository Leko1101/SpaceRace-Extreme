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

# Schriftstufen (die nächste nach LARGE ist 48) und Abstände. Bisher nur im Flug, die übrigen Ansichten haben noch eigene Größen.
const SMALL := 14
const MEDIUM := 18
const LARGE := 26
const GAP := 8.0
const FIELD := Color(BACK, 0.88)    # so deckend, dass auch gedämpfter Text vor weißen Wolken 4,5 Kontrast hat
