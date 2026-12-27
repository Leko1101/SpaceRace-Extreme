extends "res://tests/bots/swarm_regeln.gd"
## Geschenkte Module: Jedes Geschenk macht genau ein Modul umsonst, egal ob ihr es baut oder eine Frachtlinie es bringt.

## Zwei Geschenke, fünf eingezeichnete Labore, hands davon baut ihr zuerst selbst. Zurück kommt der Preis je Modul ohne die Fracht.
func costs(hands: int, ready := false) -> Array:
	var c := round_with_swarm("industrie"); var y: Swarm = c.team.projects["swarm"]; for l in PLANS["industrie"]["mit Sender"]: put(y, l)
	y.dilemma_state = "behalten"; put(y, ["dock", 0, 3]); y.lines = 1; y.gifts = 2; var out := []; c.team.money = 9000
	if ready: put(y, ["labor", 6, 3], "bereit")
	for x in 5: put(y, ["labor", x + 1 if x < 2 else x + 2, 3] if x < 4 else ["labor", 6, 2], "plan")
	for i in hands:
		var uid: String = y.modules.filter(func(m: Dictionary) -> bool: return m["state"] == "plan")[0]["uid"]; var money: int = c.team.money; check(c.build_module(0, uid) == "", "Bauen geht nicht: %s" % c.build_problem(uid)); out.append(money - c.team.money); y.release(c, 0, uid, FAR)
	while y.next_for_line() != "" and out.size() < 9:
		var lines: Array = []; y.freight(c, lines); check(lines.size() == 1 and "bringt" in lines[0][0], "Fracht: %s" % [lines]); out.append(-lines[0][1] - y.LINE_COST)
		if "bringt" not in lines[0][0]: break
	check(y.gifts == 0, "%d Geschenke übrig" % y.gifts); return out

func t_geschenke() -> void:
	var full: int = Swarm.TYPES["labor"]["cost"]
	for hands in 4: var got := costs(hands); check(got == [0, 0, full, full, full], "%d von Hand: %s" % [hands, got])
	# Was schon gebaut in der Werkstatt liegt, ist bezahlt und verbraucht kein Geschenk
	var got := costs(0, true); check(got == [0, 0, 0, full, full, full], "Mit fertigem Modul: %s" % [got])
	verdict("GESCHENKE")
