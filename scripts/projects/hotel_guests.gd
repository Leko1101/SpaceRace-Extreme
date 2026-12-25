extends RefCounted
## Die Aufträge der Hotelgäste: jede Woche ein Gästeflug, mit einem Anleger dazu eine Kreuzfahrt um den Mond. hotel.gd fragt sie montags.
## c ist die Kampagne, hotel das Projekt aus hotel.gd. Beide kommen ohne Typ, weil sich die Skripte sonst im Kreis laden.
##
## Gäste wollen sanft fliegen: "g" ist ihre Grenze, darüber sinkt der Lohn, siehe comfort() in mission.gd. Als Ziel steht "hotel" für
## einmal andocken und "kreuzfahrt" für andocken, um den Mond, wieder andocken. Das Andocken selbst meldet der Flug.
##
## Es gibt höchstens einen Auftrag mit dem Ziel "hotel" je Woche, sonst würde ein Flug zweimal bezahlt.

const GENTLE_G := 4.0               # so viel vertragen gewöhnliche Gäste, wie Touristen
const HEALTH_G := 3.0               # und so viel Kurgäste
const HEALTH_PAY := 1.25            # so viel mehr zahlen sie dafür

## Grundlohn ohne Sterne, dann je Stern. Wie bei allen Wochenaufträgen kommen WEEKLY_PAY und der Zuschlag je Woche dazu.
const FLIGHT_PAY := 700
const CRUISE_PAY := 1700
const STAR_BONUS := 160
const FLIGHT_SCIENCE := 5
const CRUISE_SCIENCE := 15

## Wer kommt, ab so vielen Sternen. Der letzte passende Eintrag gilt.
const GUESTS := [[0.0, "Urlauber fürs Hotel"], [3.0, "Reiche Gäste fürs Hotel"], [4.5, "Milliardäre fürs Hotel"]]

## Was ein Flug verlangt, wie Advisor.need(): Δv, Schwierigkeit, Flugtage, nötiges Teil. Die Kreuzfahrt braucht zum Mond und
## zurück je rund 260 m/s mehr, dazu etwas für den zweiten Anflug.
const FLIGHT_NEED := [1980.0, 2, 0.4, ""]
const CRUISE_NEED := [2600.0, 4, 3.8, ""]


## Die Aufträge dieser Woche, Einträge wie in offers() von project.gd.
static func offers(c, hotel) -> Array:
	if not open(hotel):
		return []
	var stars: float = hotel.measure(hotel.built())["sterne"]
	var out: Array = [health_flight(c, stars) if has(hotel, "kurbad") else guest_flight(c, stars)]
	if harbour(hotel):
		out.append(cruise(c, stars))
	return out


## Kommen gerade Gäste? Sie brauchen ein Bett und ein freies Dock. Hat der Star das Haus oder wartet er auf eure Antwort, bucht niemand:
## Die Aufträge stehen schon fest, bevor ihr am Montag darüber abstimmt.
static func open(hotel) -> bool:
	if hotel.closed > 0 or hotel.dilemma_state == "wartet" or hotel.docks().is_empty():
		return false
	return hotel.measure(hotel.built())["gaeste"] > 0


static func has(hotel, type: String) -> bool:
	return hotel.built().any(func(m: Dictionary) -> bool: return m["type"] == type)


## Kreuzfahrten legen am Anleger ab, und der braucht freien Weg nach außen.
static func harbour(hotel) -> bool:
	return hotel.docks().any(func(d: Dictionary) -> bool: return hotel.find(d["uid"])["type"] == "anleger")


static func guest_flight(c, stars: float) -> Dictionary:
	var who: String = GUESTS.filter(func(g: Array) -> bool: return stars >= g[0])[-1][1]
	return _flight(who, "Gäste", GENTLE_G, pay(c, FLIGHT_PAY, stars))


static func health_flight(c, stars: float) -> Dictionary:
	return _flight("Kurgäste fürs Hotel", "Kurgäste", HEALTH_G, pay(c, FLIGHT_PAY, stars, HEALTH_PAY))


static func _flight(title: String, who: String, g: float, money: int) -> Dictionary:
	return {"type": "dock", "target": "hotel", "g": g, "name": title, "money": money, "wissen": FLIGHT_SCIENCE, "need": FLIGHT_NEED.duplicate(),
		"text": "%s in einer Kapsel zum Luxushotel bringen und dort andocken. Über %d g gibt es weniger Geld" % [who, int(g)]}


static func cruise(c, stars: float) -> Dictionary:
	return {"type": "dock", "target": "kreuzfahrt", "g": GENTLE_G, "name": "Mondkreuzfahrt", "money": pay(c, CRUISE_PAY, stars), "wissen": CRUISE_SCIENCE, "need": CRUISE_NEED.duplicate(),
		"text": "Mit einer Kapsel am Luxushotel andocken, um den Mond fliegen, wieder andocken. Über %d g gibt es weniger Geld" % int(GENTLE_G)}


## Endbetrag, denn die Kampagne ändert ihn nicht mehr.
static func pay(c, base: int, stars: float, factor := 1.0) -> int:
	return int((base + STAR_BONUS * stars) * factor * c.WEEKLY_PAY * (1.0 + 0.08 * (c.week - 1)) / 10.0) * 10
