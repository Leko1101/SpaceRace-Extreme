extends "res://tests/bots/helfer.gd"
## Vorlage für einen neuen Bot. Eine eigene Datei je Bereich anlegen, jede Funktion t_NAME ist ein Bot.
## Der Name darf in allen Dateien nur einmal vorkommen. Lauf: tests/bots.sh ORDNER NAME. GitHub findet ihn von selbst.

## camp ist eine frische Runde, make() baut eine Rakete, check() prüft, verdict() druckt das Ergebnis und muss am Ende stehen.
func t_beispiel() -> void:
	var a = make(["kapsel", "schirm", "tank_s", "funke"], {}); var s = a[0]
	s.next_stage()
	while s.bottom()["fuel"] > 0.0: burn(s, s.up_angle())
	off(s)
	check(s.max_alt > 500.0, "Die kleinste Rakete kommt nur %d m hoch" % s.max_alt)
	verdict("BEISPIEL")
