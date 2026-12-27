# Tempo des Luxushotels

Ziel: Ein geübtes Team ist zwei bis drei Wochen nach der Mondbasis fertig, und keine Richtung ist klar die beste. Dann passen etwa zwei der vier Zukunftsprojekte in einen Abend.

## Geändert

Nur die Ziele in `scripts/projects/hotel.gd`. Preise, Einnahmen, Belohnungen und das Fliegen sind wie vorher.

| Richtung | Vorher | Nachher | Module, mindestens etwa |
|---|---|---|---|
| Forschung | 6 Plätze, 30 Wissen, 3 Sterne | 8 Plätze, 60 Wissen, 3,5 Sterne | 4, jetzt 6 |
| Industrie | 2 Docks, 700 €, 3 Sterne | 3 Docks, 1100 €, 3,5 Sterne | 4, jetzt 6 |
| Menschen | 10 Plätze, 3,5 Sterne | 14 Plätze, 3,5 Sterne | 5, jetzt 6 bis 7 |

Die Zahl der Module bestimmt das Tempo, nicht ihr Preis: Nach der Mondbasis ist genug Geld da, aber jeder fliegt nur dreimal je Woche.

## Gemessen

`tests/wirtschaft.gd`, je Zeile dieselben 40 Runden, alle mit derselben Richtung. Mitte und in Klammern die übliche Spanne. „Wert“ ist alles verdiente Geld der Runde und das Wissen zu 20 €, so wie die Simulation Aufträge vergleicht.

Geübtes Team (`partie`):

| Richtung | Wochen nach der Mondbasis | Fertig in Woche | Wert der Runde |
|---|---|---|---|
| Forschung vorher | 1 (1 bis 2) | 9 (7 bis 10) | 102 200 € |
| Industrie vorher | 2 (1 bis 2) | 9 (7 bis 10) | 105 700 € |
| Menschen vorher | 2 (1 bis 2) | 9 (7 bis 10) | 97 800 € |
| Forschung nachher | 2 (2 bis 3) | 9 (8 bis 11) | 101 600 € |
| Industrie nachher | 2 (2 bis 3) | 9 (8 bis 11) | 104 000 € |
| Menschen nachher | 2 (2 bis 3) | 9 (8 bis 11) | 95 800 € |

Menschen bringt am wenigsten Geld, dafür hat das Team am Ende sechs statt vier Leute. Industrie bringt am meisten Geld, Forschung am meisten Wissen.

| Spielstärke | Vorher | Nachher |
|---|---|---|
| `perfekt` | in allen Richtungen 1 Woche (1 bis 2) | in allen Richtungen 2 Wochen (1 bis 2) |
| `mensch` | 8 von 40 Runden beginnen das Hotel, 2 bis 4 werden fertig | 8 von 40 beginnen es, 2 werden fertig |

Bis zur Mondbasis ist jede Zahl gleich geblieben: `partie` Station Woche 3, Basislager Woche 5, Mondbasis fertig Woche 7. `mensch` 4, 9 und meistens nie. `perfekt` 2, 4 und 5.

## So rechnet die Simulation

`tests/wirtschaft/hotel.gd` sucht einen Grundriss mit möglichst wenigen Modulen und plant den halben Stern ein, den der berühmte Gast kosten kann. Beide fliegen höchstens zwei Module je Woche, dazu kommen Bauteile vom Mond und eine Frachtlinie. Gästeflüge und Sternenwein zählen mit.

- Das Team vermietet immer an den Star. Die Stammgäste zu behalten ist für die Ziele leichter.
- Andocken am drehenden Ring gelingt so oft wie an der Station. Kein Mensch hat es bisher in einer ganzen Runde geflogen.
- Forschungszweige kauft die Simulation nicht, also auch nicht Serienbau.

Im normalen Lauf wechselt die Richtung von Runde zu Runde. Die Ausgabe zeigt am Ende je Zukunftsprojekt und Richtung, wie lange es dauert.
