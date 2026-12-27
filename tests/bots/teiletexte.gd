extends "res://tests/bots/helfer.gd"
## Die Beschreibungen aller Teile passen in der Werkstatt über die Zeile mit dem Δv, in jeder Sprache und auch mit Mondbasis.
const Lang = preload("res://scripts/lang.gd")
const W = preload("res://scripts/widgets.gd")
const WIDE := 356.0      # so breit ist die Beschreibung in einer Bildschirmhälfte
const LINES := 2         # in der dritten Zeile steht schon das Δv

func t_teiletexte() -> void:
	var before := Lang.now
	for lang: String in Lang.LANGS:
		Lang.choose(lang)
		for table in [Parts.INFO, Parts.MOON_INFO]: for id in table:
			var n := W.para_lines(table[id], WIDE); check(n <= LINES, "%s, %s: %d Zeilen: %s" % [lang, id, n, Lang.t(table[id])])
	Lang.choose(before); verdict("TEILETEXTE")
