extends RefCounted
## Fusionstreibstoff aus der Marsstadt: Fördert ein Bohrer Eis, steht ein Fusionswerk daneben im Strom und arbeitet an einem von
## beiden jemand, kommt jedes Wochenende welcher an. Er ist eine bessere Fassung von Treibstoff, kein eigener Vorrat.
##
## Die neuen Stücke liegen mit im Lager für Treibstoff, projects/mars.gd merkt sich nur, wie viele davon besser sind (fusion).
## Die alten bleiben, wie sie sind. Raketen tanken die besseren zuerst, FUSION_VALUE mal so viel Bonus. Verkauft und
## verladen werden die besseren zuletzt, denn dort zählen alle gleich viel.
##
## An den Ketten auf dem Mond ändert die Marsstadt nichts. Wer Treibstoff aus dem Lager nimmt, ruft danach trim() auf.

const ICE_PER_PIECE := 2.0          # so viel Eis steckt in einem Stück


static func change(_c, _chains: Dictionary) -> void:
	pass


## Das Fusionswerk liefert. In made steht nur, was auf dem Mond entstand.
static func week(c, _made: Dictionary) -> void:
	var n := pieces(c)
	if n == 0:
		return
	trim(c.team)
	c.team.goods["treibstoff"] += n
	c.team.projects["mars"].fusion += n
	c.news.append([-1, "%d Fusionstreibstoff vom Mars, liegt schon im Lager" % n])
	c.log_events.append(["fusion", -1, {"count": n, "week": c.week}])


## So viele Stücke kommen an diesem Wochenende an, wenn alle bleiben, wo sie sind.
static func pieces(c) -> int:
	return ceili(c.team.projects["mars"].fusion_rate(c) / ICE_PER_PIECE)


## So viele Stücke Treibstoff im Lager sind Fusionstreibstoff.
static func left(team) -> int:
	return mini(team.projects["mars"].fusion, team.goods["treibstoff"])


## Es wurde etwas verkauft oder verladen: Mehr bessere Stücke, als überhaupt da sind, gibt es nicht.
static func trim(team) -> void:
	team.projects["mars"].fusion = left(team)


## Eine Rakete tankt ein Stück aus dem Lager, das beste zuerst.
static func tank(team) -> void:
	var fusion: int = team.projects["mars"].fusion
	team.goods["treibstoff"] -= 1
	team.projects["mars"].fusion = maxi(0, fusion - 1)
	trim(team)
