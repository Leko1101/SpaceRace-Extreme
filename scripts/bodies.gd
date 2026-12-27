extends RefCounted
## Alle Himmelskörper in einer Tabelle. Ein neuer ist ein weiterer Eintrag, die Reihenfolge bleibt wegen der Spielstände.
## Flugphysik, Vorhersage und Aufträge lesen alles von hier. Ganz oben steht die Sonne, um sie kreisen Erde, Mars und Asteroid,
## um die Erde der Mond. Schiffe rechnen immer vom nächsten Körper aus, siehe body_at() in ship.gd.
##
## Der Maßstab ist fürs Spiel gemacht: Die Erde hat 100 km Radius, der Mond ist 1200 km weg, ein Jahr dauert 84 Tage.
## Von der Erde zum Mars sind es 59 Tage, zum Asteroiden 50, alle 181 und 280 Tage öffnet sich ein Fenster. Im Spiel vergeht das beim
## Vorspulen: Ein Flug dorthin kostet wie jeder andere einen Start. Aus einer niedrigen Bahn braucht er rund 350 m/s, weniger als der Mond
## samt Landung. SUN_PASS ist so gewählt, dass zwei Runden um die Sonne genau ein Jahr dauern: Dann steht die Erde wieder da.

const Style = preload("res://scripts/style.gd")

const ERDE := 0
const MOND := 1
const MARS := 2
const ASTEROID := 3
const SONNE := 4

const SUN_PASS := 1.5595e7           # tiefster Punkt einer Bahn, die in einem halben Jahr um die Sonne führt, vom Mittelpunkt aus

## radius, dist, soi (Einflussbereich) und atmo (Höhe der Luft, 0 = keine) in Metern, mu = Schwerkraft mal Radius².
## scale_height: in dieser Höhe hat die Luft noch 37 % ihrer Dichte am Boden, density: diese Dichte, Erde = 1.
## heat: so viel mal stärker heizt die Luft als auf der Erde. Zum Mars kommt man langsam, sonst könnte man dort nicht verglühen.
## parent: Körper, um den er kreist, -1 = keiner. omega in rad/s, negativ = im Uhrzeigersinn, start = Winkel am Anfang.
## Aussehen: ground = Boden, far = Boden bis zum Horizont, glow = Schein am Rand. solid: Man kann darauf landen.
## sky: Farben des Himmels nach Höhe, ohne Angabe die der Erde. nights: Auf der Seite ohne Sonne ist es dunkel.
## biome: Wetter, Wälder und Felder nach Ort, craters: Krater, home: Startrampe, Station und Landeorte der Aufträge.
const LIST: Array[Dictionary] = [
	{"name": "Erde", "radius": 100000.0, "mu": 9.81e10, "soi": 3900000.0, "atmo": 20000.0, "scale_height": 3500.0, "density": 1.0,
		"parent": SONNE, "dist": 6.0e7, "omega": -2.0777e-5, "start": 0.0,
		"ground": Style.GRASS, "far": Style.GRASS, "glow": Style.AIR_GLOW, "solid": true, "biome": true, "craters": false, "home": true},
	{"name": "Mond", "radius": 25000.0, "mu": 1.0125e9, "soi": 193000.0, "atmo": 0.0, "scale_height": 0.0, "density": 0.0,
		"parent": ERDE, "dist": 1200000.0, "omega": -2.3827e-4, "start": -3.3,
		"ground": Style.MOON_GROUND, "far": Style.MARE, "glow": Style.MOON, "solid": true, "biome": false, "craters": true, "home": false},
	{"name": "Mars", "radius": 53000.0, "mu": 1.0421e10, "soi": 2400000.0, "atmo": 10000.0, "scale_height": 2500.0, "density": 0.05, "heat": 11.0,
		"parent": SONNE, "dist": 9.1e7, "omega": -1.1124e-5, "start": -1.2,
		"ground": Style.MARS_GROUND, "far": Style.MARS_FAR, "glow": Style.MARS_GLOW, "sky": Style.MARS_SKIES, "nights": true, "solid": true, "biome": false, "craters": true, "home": false},
	{"name": "Asteroid", "radius": 800.0, "mu": 6400.0, "soi": 6500.0, "atmo": 0.0, "scale_height": 0.0, "density": 0.0,
		"parent": SONNE, "dist": 7.6e7, "omega": -1.4575e-5, "start": 0.8,
		"ground": Style.ROCK, "far": Style.ROCK_FAR, "glow": Style.ROCK, "solid": true, "biome": false, "craters": true, "home": false},
	{"name": "Sonne", "radius": 4000000.0, "mu": 9.3252e13, "soi": INF, "atmo": 0.0, "scale_height": 0.0, "density": 0.0,
		"parent": -1, "dist": 0.0, "omega": 0.0, "start": 0.0,
		"ground": Style.SUN, "far": Style.SUN, "glow": Style.SUN_GLOW, "solid": false, "biome": false, "craters": false, "home": false},
]


static func radius(body: int) -> float:
	return LIST[body]["radius"]


static func mu(body: int) -> float:
	return LIST[body]["mu"]


## Höhe der Lufthülle in Metern, 0 ohne Luft.
static func atmo(body: int) -> float:
	return LIST[body]["atmo"]


static func has_air(body: int) -> bool:
	return LIST[body]["atmo"] > 0.0


static func is_home(body: int) -> bool:
	return LIST[body]["home"]


static func dist(body: int) -> float:
	return LIST[body]["dist"]


## Wie hoch die Sonne über einem Ort steht: 1 = genau darüber, 0 = am Horizont, -1 = gegenüber. up = Richtung nach oben dort.
static func sun_height(body: int, up: float, time: float) -> float:
	return -cos(up - LIST[body]["start"] - LIST[body]["omega"] * time)


static func soi(body: int) -> float:
	return LIST[body]["soi"]
