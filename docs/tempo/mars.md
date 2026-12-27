# Tempo der Marsstadt

Ziel: Ein geübtes Team ist zwei bis drei Wochen nach dem Projekt davor fertig, und keine Richtung ist klar die beste. Dann passen etwa zwei der vier Zukunftsprojekte in einen Abend.

## Geändert

Nur Zahlen in `scripts/projects/mars.gd`. Preise, Einnahmen, Startfenster, Sturm, Fusionstreibstoff und das Fliegen sind wie vorher.

| Was | Vorher | Nachher | Warum |
|---|---|---|---|
| Ziel der Forschung | 45 Wissen, 4 Plätze | 30 Wissen, 4 Plätze | Sie brauchte 5 Module, die anderen Richtungen 4 |
| Suche nach Leben | 2 volle Arbeitswochen | 1 volle Arbeitswoche | In 40 Runden wurde es kein einziges Mal gefunden |
| Belohnung der Industrie | 3000 € | 2500 € | Sie war am meisten wert, und Hotel und Werft geben auch 2500 € |

Das Tempo bestimmen die Startfenster: Module fliegen nur jede zweite Woche. Wer alles in einem Fenster schafft, ist nach einer Woche fertig, sonst nach drei. Die Landestation und vier Module sind in einem Fenster gerade möglich, wenn nichts schiefgeht.

## Gemessen

`tests/wirtschaft.gd`, je Zeile dieselben 40 Runden, alle mit der Marsstadt als einzigem Zukunftsprojekt und derselben Richtung. Mitte und in Klammern die übliche Spanne. „Wert“ ist alles verdiente Geld der Runde und das Wissen zu 20 €.

Geübtes Team (`partie`):

| Richtung | Wochen nach der Mondbasis | Fertig in Woche | Fertig in | Wert der Runde |
|---|---|---|---|---|
| Forschung vorher | 3 (3 bis 5) | 10 (9 bis 12) | 37 von 40 | 86 700 € |
| Industrie vorher | 3 (3 bis 3) | 10 (9 bis 12) | 38 von 40 | 90 000 € |
| Menschen vorher | 3 (3 bis 3) | 10 (9 bis 12) | 38 von 40 | 87 800 € |
| Forschung nachher | 3 (3 bis 3) | 10 (8 bis 12) | 38 von 40 | 87 100 € |
| Industrie nachher | 3 (3 bis 3) | 10 (9 bis 12) | 38 von 40 | 89 500 € |
| Menschen nachher | 3 (3 bis 3) | 10 (9 bis 12) | 38 von 40 | 87 800 € |

Der Abstand zwischen der besten und der schwächsten Richtung sinkt von 3300 € auf 2400 €. Forschung bringt dazu eine geschenkte Teileforschung, Menschen noch jemanden für die Besatzung. Beides steckt nicht im Wert. Leben unter dem Eis findet das Team jetzt in 12 von 40 Runden, vorher in keiner.

| Spielstärke | Vorher | Nachher |
|---|---|---|
| `perfekt` | in allen Richtungen 3 Wochen (Forschung 3 bis 3, sonst 1 bis 3) | in allen Richtungen 3 Wochen (1 bis 3) |
| `mensch` | nicht gemessen | 8 von 40 Runden beginnen die Stadt, keine wird fertig |

Die Zahlen vor der Mondbasis hängen nicht an diesen Werten: `partie` Station Woche 3, Basislager Woche 5, Mondbasis fertig Woche 7, vorher wie nachher.

Zwei Projekte an einem Abend, mit `partie` und wechselnden Richtungen:

| Reihenfolge | Beide begonnen | Beide fertig, vorher | Beide fertig, nachher |
|---|---|---|---|
| Hotel, dann Marsstadt | 39 von 40 | 24 | 27 |
| Raumwerft, dann Marsstadt | 39 von 40 | 22 | 25 |
| Marsstadt, dann Hotel | 33 von 40, vorher 32 | 25 | 27 |

## So rechnet die Simulation

`tests/wirtschaft/mars.gd` sucht einen Grundriss mit möglichst wenigen Modulen. Beide fliegen in einer Woche mit Startfenster höchstens zwei Module, dazu kommen Bauteile und eine Frachtlinie. Danach baut nur noch die Baufabrik weiter.

- Eine Landung auf dem Mars gelingt etwas seltener als am Mond (mal 0,85). Das ist geschätzt, kein Mensch hat sie bisher in einer ganzen Runde geflogen.
- Geflogen wird ohne Rückweg. Wer heimfliegt, spart nichts und braucht eine schwerere Rakete.
- Im Staubsturm schaltet das Team immer ab. Fusionstreibstoff stellt es nicht her, die Stadt ist also eher etwas mehr wert als hier.
