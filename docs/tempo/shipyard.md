# Tempo der Raumwerft

Ziel: Ein geübtes Team ist zwei bis drei Wochen nach dem Projekt davor fertig, und keine Richtung ist klar die beste. Dann passen etwa zwei der vier Zukunftsprojekte in einen Abend.

## Geändert

Nur die Ziele in `scripts/projects/shipyard.gd`. Preise, Einnahmen, Belohnungen, Asteroiden und das Fliegen sind wie vorher.

| Richtung | Vorher | Nachher | Module, mindestens etwa |
|---|---|---|---|
| Forschung | 40 Wissen, 2 Docks | 60 Wissen, 2 Docks | 4, jetzt 6 |
| Industrie | 450 €, 2 Docks | 650 €, 2 Docks | 4, jetzt 6 |
| Menschen | 8 Plätze, 200 € | 12 Plätze, 300 € | 4, jetzt 6 |

Wie beim Hotel bestimmt die Zahl der Module das Tempo, nicht ihr Preis.

## Gemessen

`tests/wirtschaft.gd`, je Zeile dieselben 40 Runden, alle mit der Raumwerft als erstem Zukunftsprojekt und derselben Richtung. Mitte und in Klammern die übliche Spanne. „Wert“ ist alles verdiente Geld der Runde und das Wissen zu 20 €.

Geübtes Team (`partie`):

| Richtung | Wochen nach der Mondbasis | Fertig in Woche | Wert der Runde |
|---|---|---|---|
| Forschung vorher | 2 (1 bis 2) | 9 (7 bis 10) | 86 000 € |
| Industrie vorher | 2 (1 bis 2) | 9 (7 bis 10) | 93 600 € |
| Menschen vorher | 2 (1 bis 2) | 9 (7 bis 10) | 85 300 € |
| Forschung nachher | 2 (2 bis 3) | 9 (8 bis 11) | 82 700 € |
| Industrie nachher | 2 (2 bis 3) | 10 (8 bis 11) | 85 400 € |
| Menschen nachher | 2 (2 bis 3) | 9 (8 bis 11) | 82 600 € |

Der Abstand zwischen der besten und der schwächsten Richtung sinkt von 8300 € auf 2700 €. Menschen bringt dazu noch jemanden für die Besatzung, Forschung das Triebwerk Nova. Beides steckt nicht im Wert.

| Spielstärke | Vorher | Nachher |
|---|---|---|
| `perfekt` | in allen Richtungen 1 Woche (1 bis 2) | in allen Richtungen 2 Wochen (2 bis 2) |
| `mensch` | 8 von 40 Runden beginnen die Werft, 4 bis 5 werden fertig | 8 von 40 beginnen sie, 2 werden fertig |

Bis zur Mondbasis ist jede Zahl gleich geblieben: `partie` Station Woche 3, Basislager Woche 5, Mondbasis fertig Woche 7. `mensch` 4, 9 und meistens nie. `perfekt` 2, 4 und 5.

Im normalen Lauf mit `partie` kommt erst das Hotel und dann die Werft. In 39 von 40 Runden beginnt das Team auch die Werft, in 32 wird sie fertig, meistens in Woche 11 oder 12. Zwei Zukunftsprojekte passen also gerade in einen Abend.

Mit demselben Maß gerechnet bringt das Hotel als erstes Projekt 90 600 € (Forschung), 94 700 € (Industrie) und 86 900 € (Menschen), also etwas mehr als die Werft. Der Vergleich aller Projekte gehört zu Issue 59.

## So rechnet die Simulation

`tests/wirtschaft/shipyard.gd` sucht einen Grundriss mit freiem Baudock und möglichst wenigen Modulen. Beide fliegen höchstens zwei Module je Woche, dazu kommen Bauteile und eine Frachtlinie. Steht eine Schmelze, holt das Team einen Asteroiden, wenn kein besserer Auftrag wartet.

- Einen Asteroiden zu holen gelingt etwas seltener als Andocken. Das ist geschätzt, kein Mensch hat es bisher in einer ganzen Runde geflogen.
- Der Start von der fertigen Werft zählt nicht mit. Er macht Aufträge für Höhe und Umlaufbahn leicht, die Werft ist also eher etwas mehr wert als hier.
- In der Richtung Industrie findet die Suche nur einen Plan mit 7 Modulen, es geht auch mit 6. Wer gut plant, ist etwas schneller.
