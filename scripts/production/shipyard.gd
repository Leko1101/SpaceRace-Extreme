extends RefCounted
## Erz aus der Raumwerft: Hängt ein gefangener Asteroid an der Werft und arbeitet jemand an Schmelze oder Gießerei, entstehen
## jedes Wochenende Bauteile, bis das Erz aufgebraucht ist. Das geht auch ohne Metall vom Mond.
##
## Ist im Baudock Platz für einen Rumpf, werden daraus ganze Rumpfstücke. Ein Rumpfstück ist keine eigene Ware: Es zählt so viel
## wie HULL_VALUE Bauteile und liegt auch so im Lager. Ist das Dock verstellt, bleibt es bei einzelnen Bauteilen.
## Die Werft kreist um die Erde, also liegt alles gleich in eurem Lager, und die Ketten auf dem Mond bleiben, wie sie sind.
##
## Wie viel Erz noch da ist, steht allein in projects/shipyard.gd und wird dort gespeichert.

const Shipyard = preload("res://scripts/projects/shipyard.gd")

const ORE_PER_PIECE := 2            # so viel Erz steckt in einem Stück


## An den Ketten auf dem Mond ändert die Werft nichts.
static func change(_c, _chains: Dictionary) -> void:
	pass


## Die Schmelzen verbrauchen Erz und füllen das Lager. In made steht nur, was auf dem Mond entstand.
static func week(c, _made: Dictionary) -> void:
	var yard = c.team.projects["shipyard"]
	var n := pieces(c)
	if n == 0:
		return
	var parts := n * worth(yard)
	yard.use_ore(yard.ore_rate(c))
	c.team.goods["bauteile"] += parts
	if worth(yard) > 1:
		c.news.append([-1, "Aus Asteroidenerz: %s, so viel wert wie %d Bauteile, liegt im Lager" % ["1 Rumpfstück" if n == 1 else "%d Rumpfstücke" % n, parts]])
	else:
		c.news.append([-1, "Aus Asteroidenerz: %s. Mit freiem Baudock wären es ganze Rumpfstücke" % ("1 Bauteil" if parts == 1 else "%d Bauteile" % parts)])
	if yard.ore_left() == 0:
		c.news.append([-1, "Das Erz an der Werft ist aufgebraucht. Fangt den nächsten Asteroiden"])
	c.log_events.append(["ore_used", -1, {"pieces": n, "parts": parts, "left": yard.ore_left(), "week": c.week}])


## So viele Stücke entstehen an diesem Wochenende, wenn alle bleiben, wo sie sind. Ein Rest Erz reicht noch für ein ganzes.
static func pieces(c) -> int:
	return ceili(c.team.projects["shipyard"].ore_rate(c) / float(ORE_PER_PIECE))


## So viele Bauteile ist jedes Stück wert.
static func worth(yard) -> int:
	return Shipyard.HULL_VALUE if yard.hull_fits(yard.built()) else 1
