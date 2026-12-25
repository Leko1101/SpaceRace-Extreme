extends RefCounted
## Sternenwein aus dem Luxushotel: Arbeitet am Wochenende jemand in einem fertigen Garten, gibt es ihn die ganze Woche darauf.
## Er ist eine bessere Fassung von Schmuck, keine eigene Ware. Dreierlei passiert:
##
## Eure Kristalle vom Mond werden zu Flaschen für den Wein: Aller Schmuck heißt Sternenwein und bringt mehr Geld.
## Eine Flasche je Woche füllt das Hotel selbst, auch ohne Kristalle. Es kreist um die Erde, also liegt sie gleich in eurem Lager.
## Die Gäste trinken mit: ein halber Stern, siehe serve() in projects/hotel.gd.
##
## Ob es Wein gibt, steht allein in hotel.treats["wein"] und wird dort gespeichert. Es zählt das letzte Wochenende und nicht, wer
## gerade eingeteilt ist. Sonst könnte jemand kurz in den Garten gehen, alles teuer verkaufen und wieder weggehen.

const Moon = preload("res://scripts/production/moon.gd")

const NAME := "Sternenwein"
const PRICE := 1.5                  # so viel mehr als Schmuck bringt er beim Verkauf
const BOTTLES := 1                  # Flaschen je Woche aus dem Hotel, egal wie viele Gärten es hat
const ICE_BOTTLES := 1              # so viele mehr, wenn die Kurklinik Eis vom Mond bekommt
const LASTS := 2                    # Wochen für serve(): Das Hotel rechnet erst nach dem Mond ab und zieht dabei gleich eine ab


## Aus Schmuck wird Sternenwein, solange welcher da ist.
static func change(c, chains: Dictionary) -> void:
	if c.team.projects["hotel"].treats["wein"] > 0:
		chains["schmuck"]["name"] = NAME
		chains["schmuck"]["price"] *= PRICE


## Der Garten liefert. Die Flaschen fehlen in made, denn dort steht nur, was auf dem Mond entstand.
static func week(c, _made: Dictionary) -> void:
	var n := bottles(c)
	if n == 0:
		return
	c.team.projects["hotel"].serve("wein", LASTS)
	c.team.goods["schmuck"] += n
	c.news.append([-1, "%d %s aus eurem Hotelgarten, liegt schon im Lager" % [n, NAME]])
	c.log_events.append(["wine", -1, {"count": n, "week": c.week}])


## So viele Flaschen füllt das Hotel an diesem Wochenende, wenn alle bleiben, wo sie sind. 0 ohne Arbeit im Garten.
static func bottles(c) -> int:
	if not tended(c):
		return 0
	return BOTTLES + (ICE_BOTTLES if spa(c) and ice(c) else 0)


## Arbeitet diese Woche jemand in einem fertigen Garten des Hotels?
static func tended(c) -> bool:
	var staff: Dictionary = c.team.crew.staff(c.week)
	return c.team.projects["hotel"].built().any(func(m: Dictionary) -> bool: return m["type"] == "garten" and staff.has(m["uid"]))


## Ist die Kurklinik fertig? Sie taut Mondeis auf, mit dem Wasser tragen die Reben doppelt.
static func spa(c) -> bool:
	return c.team.projects["hotel"].finished.any(func(f: Array) -> bool: return f[0] == "forschung")


## Fördert auf dem Mond gerade jemand Eis? Eine Raffinerie braucht es dafür nicht, und dem Treibstoff fehlt nichts.
static func ice(c) -> bool:
	var base = c.team.base
	if not base.open():
		return false
	var staff: Dictionary = base.here(c.team.crew.staff(c.week))
	var list: Array = base.built()
	var dark: Array = base.measure(list, staff, c.team.crew)["dark"]
	return list.any(func(m: Dictionary) -> bool: return m["type"] in Moon.MINES and staff.has(m["uid"]) and not m["uid"] in dark and not base.ore(m["x"]).is_empty() and base.ore(m["x"])[0] == "eis")
