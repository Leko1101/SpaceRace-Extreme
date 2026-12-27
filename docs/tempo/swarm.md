# Tempo des Sonnenschwarms

Ziel: Ein geübtes Team ist zwei bis drei Wochen nach dem Projekt davor fertig, und keine Richtung ist klar die beste. Dann passen etwa zwei der vier Zukunftsprojekte in einen Abend.

## Geändert

Nur die Ziele in `scripts/projects/swarm.gd`. Preise, Einnahmen, Belohnungen, Spiegel, Schatten und das Fliegen sind wie vorher.

| Richtung | Vorher | Nachher | Module, wenn die Spiegel halb nah an der Sonne schweben |
|---|---|---|---|
| Forschung | 80 Wissen | 120 Wissen | 4, jetzt 6 |
| Industrie | 850 € | 1200 € | 5, jetzt 6 |
| Menschen | 14 Plätze | 18 Plätze | 5, jetzt 6 |

Wer die Spiegel sehr nah aussetzt, brauchte vorher in jeder Richtung nur 4 Module, jetzt 6. Wer sie weit draußen aussetzt, braucht 7 bis 9. Gut zu fliegen lohnt sich also weiter.

## Gemessen

`tests/wirtschaft.gd`, je Zeile dieselben 40 Runden, alle mit dem Sonnenschwarm als erstem Zukunftsprojekt und derselben Richtung. Mitte und in Klammern die übliche Spanne. „Wert“ ist alles verdiente Geld der Runde und das Wissen zu 20 €.

Geübtes Team (`partie`):

| Richtung | Wochen nach der Mondbasis | Fertig in Woche | Module | Verdientes Geld | Wert der Runde |
|---|---|---|---|---|---|
| Forschung vorher | 2 (1 bis 2) | 9 (7 bis 10) | 4 | 58 800 € | 91 100 € |
| Industrie vorher | 2 (2 bis 2) | 9 (8 bis 11) | 5 | 63 000 € | 86 400 € |
| Menschen vorher | 2 (2 bis 2) | 9 (8 bis 11) | 5 | 60 400 € | 83 800 € |
| Forschung nachher | 2 (2 bis 3) | 9 (8 bis 11) | 6 | 58 600 € | 88 900 € |
| Industrie nachher | 2 (2 bis 3) | 9 (8 bis 11) | 6 | 63 100 € | 86 400 € |
| Menschen nachher | 2 (2 bis 3) | 9 (8 bis 11) | 6 | 60 300 € | 83 500 € |

Der Abstand zwischen der besten und der schwächsten Richtung sinkt von 7300 € auf 5400 €. Ein Unterschied von 5400 € ist klein neben der Spanne von etwa 16 000 € innerhalb einer Richtung. Forschung liegt nur beim Wissen vorn, beim Geld ist sie die schwächste. Wissen aus den letzten Wochen ist weniger wert als 20 €, weil das Geld für die Technik knapper ist. Menschen bringt dazu noch jemanden für die Besatzung, Forschung eine geschenkte Teileforschung. Beides steckt nicht im Wert.

| Spielstärke | Vorher | Nachher |
|---|---|---|
| `perfekt` | Forschung 1 Woche (1 bis 2), die anderen 2 (1 bis 2) | in allen Richtungen 2 Wochen (2 bis 2) |
| `mensch` | 8 von 40 Runden beginnen den Schwarm, 4 werden fertig | 8 von 40 beginnen ihn, 2 werden fertig |

Bis zur Mondbasis ist jede Zahl gleich geblieben: `partie` Station Woche 3, Basislager Woche 5, Mondbasis fertig Woche 7. `mensch` 4, 9 und meistens nie. `perfekt` 2, 4 und 5.

Fängt das Team mit dem Schwarm an, beginnt es danach in fast jeder Runde das Hotel. In 97 von 120 Runden wird auch das fertig, meistens in Woche 11 oder 12. Zwei Zukunftsprojekte passen also in einen Abend, ein drittes nur selten.

Mit demselben Maß gerechnet bringt die Raumwerft als erstes Projekt 82 700 € (Forschung), 85 400 € (Industrie) und 82 600 € (Menschen), siehe `shipyard.md`. Der Schwarm liegt etwas darüber. Der Vergleich aller Projekte gehört zu Issue 59.

## So rechnet die Simulation

`tests/wirtschaft/swarm.gd` sucht den Grundriss mit den wenigsten Modulen, mit Spiegeln in der obersten Reihe. Beide fliegen höchstens zwei Module je Woche, dazu kommen Bauteile und eine Frachtlinie. Nach dem Projekt läuft die Schmuckkette ohne Leute.

- Ein Modul an der Sonne auszusetzen gelingt so oft wie Andocken. Das ist geschätzt, kein Mensch hat es bisher in einer ganzen Runde geflogen. Vor allem der Heimweg kann schwerer sein.
- Geübte setzen im Schnitt bei 13 000 km vom Mittelpunkt der Sonne aus, der Flugcomputer führt auf etwa 11 000 km. Auch das ist geschätzt.
- Der Winter auf der Erde ist immer mit „Der Erde den Strom geben“ gerechnet.
