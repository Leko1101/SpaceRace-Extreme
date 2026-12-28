# Plan der Koop-Version

Die Aufgaben dazu stehen als Issues auf GitHub, die [Übersicht](https://github.com/Leko1101/SpaceRace-Extreme/issues/89) ist angeheftet. Diese Datei sagt, was entstehen soll und warum. Die Issues sagen, wer was in welcher Reihenfolge baut. Wie man eine Aufgabe nimmt, abgibt und durchsieht, steht in [CONTRIBUTING.md](../CONTRIBUTING.md).

## Die Idee

Zwei Personen leiten an einem geteilten Bildschirm zusammen eine Raumfahrtagentur. Sie haben einen Abend Zeit, von der ersten Station im Orbit bis zum Sternenschiff zu kommen. **Aufträge bringen Geld, Projekte bringen euch weiter.**

- **Ein Abend, zwölf Wochen:** je Woche drei Starts pro Person, rund 70 Flüge, gut drei Stunden. In Woche 12 öffnet sich das einzige Startfenster zu den Sternen.
- **Fester Anfang, freie Mitte:** Station und Mondbasis gibt es jedes Mal. Danach wählt ihr aus vier Zukunftsprojekten und schafft davon etwa zwei.
- **Kein Scheitern, aber ein Ergebnis:** Wie weit das Schiff kommt, hängt davon ab, was ihr gebaut habt.
- **Was ihr einmal könnt, läuft danach von allein:** Klappt eine Strecke zweimal von Hand, kann eine Frachtlinie sie übernehmen.

## Was immer gilt

- **Wie viel der Computer fliegt, wählt jede Person selbst** (Product Owner alex-heid, 28.12.2026): Autopilot, Navigator, Flugplan oder Klassisch, siehe [Spielhilfe](spielhilfe/bordcomputer.md). Nur der Autopilot landet und dockt selbst, und nur um Erde und Mond. Alles andere bleibt Handarbeit. Hart, aber fair. Tempo wird über Preise und Zugang eingestellt.
- **Höchstens fünf Vorräte:** Geld, Wissen, Treibstoff, Bauteile, Schmuck. Keine Fließbänder, keine Zwischenprodukte.
- **Jedes Projekt** hat die drei Richtungen Forschung, Industrie und Menschen, eine Leitung mit dem letzten Wort, die wechselt, und zur Hälfte eine Zwickmühle. Beide Antworten brauchen einen echten Vorteil.
- **Freies Bauen:** Das Projekt sagt nur, was es können muss. Drei Regeln geben der Form einen Sinn: Strom, Nachbarn, Gleichgewicht. Jedes neue Projekt tauscht höchstens eine davon aus.
- **Bleiben oder mischen:** Zweimal dieselbe Richtung macht euch zu Spezialisten mit einem besonderen Bauteil. Mischen ergibt Kombinationen.
- **Niemand stirbt.** Verletzte fallen eine Woche aus, gestrandete Kapseln werden gerettet.
- **Gemeinsame Zeit:** Normale Flüge laufen nebeneinander und verändern die Welt erst, wenn sie ankommen. Nur gemeinsame Manöver haben eine Uhr für beide.

## Die sieben Projekte

| Projekt | Neue Herausforderung | Forschung | Industrie | Menschen | Fürs Sternenschiff |
|---|---|---|---|---|---|
| Station | Bauteile von Hand andocken, Gleichgewicht | Labor | Tankstelle | Wohnstation | betankte Flüge zum Mond |
| Mondbasis | punktgenau neben der Basis landen | Sternwarte | Großes Bergwerk | Siedlung | eigene Produktion |
| Luxushotel | sanft fliegen, am drehenden Ring andocken | Kurklinik | Kreuzfahrthafen | Ferienort | Geld und Passagiere |
| Raumwerft | Asteroiden fangen und bremsen | Versuchswerft | Schmelze | Werft für Passagierschiffe | riesiger Rumpf |
| Marsstadt | Startfenster treffen, in dünner Luft bremsen | Leben unter dem Eis | Fabriken, die sich selbst erweitern | Kuppelstadt | Fusionsantrieb |
| Sonnenschwarm | dicht an die Sonne, ohne zu überhitzen | Riesenteleskop | Strom für die Erde | schwebende Städte | Energie für den Sprung |
| Sternenschiff | ein letzter großer Start | schnelle Sonde | Schiff, das Schiffe baut | Generationenschiff | euer Ende der Geschichte |

## Produktion

Drei Ketten mit je einem Schritt, abgerechnet einmal je Woche: Eis wird Treibstoff, Mondmetall wird Bauteile, Kristalle werden Schmuck. Jede Kette braucht eine Mine, eine Fabrik und jemanden, der dort arbeitet. Direkte Nachbarn schaffen mehr, Fabriken sind laut. Fertige Waren liegen auf dem Mond, bis sie jemand holt.

Zukunftsprojekte machen eine Kette moderner, ohne einen neuen Vorrat einzuführen: Sternenwein (Luxushotel), ganze Rümpfe (Raumwerft), Fusionstreibstoff (Marsstadt), eine Kette ganz ohne Leute (Sonnenschwarm).

## Etappen

Zuerst muss das Grundspiel ganz spielbar sein, von der ersten Woche bis zu einem richtigen Ende. Alles andere kommt danach dazu, ohne dieses Ende wieder zu öffnen.

| Reihenfolge | Inhalt | Stand |
|---|---|---|
| fertig | ein Team, gemeinsame Welt, Station, Mondbasis, Produktion, je Baustein eine eigene Datei | in `koop` |
| **1. Grundspiel spielbar** (26.12.2026) | Sternenschiff bauen und beladen, Countdown, Abschied, drei Enden, eine ganze Runde als Test. Das Schiff startet nach Woche 12 von selbst | Meilenstein „Today: Grundspiel spielbar“ |
| 2. Sternenschiff | der selbst geflogene Start mit zweiter Rolle, Zwickmühle, Rückblick, Tempo des ganzen Abends | als Issues |
| 3. Luxushotel | drehender Ring, Gäste, einschalten und einstellen | fast alles in `koop`, noch ausgeschaltet |
| 4. Gemeinsame Manöver | Greifarm, Landelichter, Rettungsflug | als Issues |
| 5. Zukunftsprojekte | Raumwerft, Marsstadt, Sonnenschwarm | als Issues |

Solange kein Zukunftsprojekt eingeschaltet ist, geht es nach der Mondbasis mit der Station und dem Sternenschiff weiter.

Jede Etappe wird erst gespielt und eingestellt, bevor die nächste fertig wird. Das Tempo wird immer nach den neuen Inhalten einer Etappe eingestellt, nie daneben.

## Etwas Neues bauen

Jede dieser Zutaten hat genau einen Ort. Der Bot `tabellen` prüft sie alle und nennt bei einer Lücke die Datei, den Eintrag und was fehlt: `tests/bots.sh $(mktemp -d) tabellen`.

### Ein Bauprojekt

Die Datei `scripts/projects/NAME.gd` gibt es für alle geplanten Projekte schon, sie ist nur noch leer. Muster ist `scripts/projects/station.gd`, das kleinste vollständige Beispiel mit Zwickmühle und eigenem Auftrag ist `tests/attrappen/leuchtturm.gd`.

1. Tabellen anlegen: `TYPES` (Module, das erste heißt `kern`), `ORDER`, `LOUD` und `PROJECTS` (die drei Richtungen mit Zielen und Lohn unter `pay`). In `_init()` an `setup()` übergeben.
2. In `start()` das erste Modul hinlegen. Die Funktion läuft, sobald ihr Projekt und Richtung gewählt habt.
3. Nur überschreiben, was anders ist als im Grundgerüst `scripts/projects/project.gd`:

| Frage | Funktion |
|---|---|
| Wo darf ein Modul stehen? | `place_problem()`, `core()`, Rastergröße `cols` und `rows` |
| Was leistet ein Grundriss? Höchstens eine Regel austauschen | `power()`, `yields()` oder `balance()` |
| Was wird montags gefragt? | `question()` und `answer()`, nur für eigene Schritte |
| Die Zwickmühle zur Hälfte | `dilemma` und `dilemma_news` setzen, Folgen in `solve()`, der Zeitpunkt in `half()` |
| Einnahmen und Ereignisse der Woche | `week()` |
| Eigene Aufträge | `offers()` |
| Belohnung am Ende | `pay` in `PROJECTS`, Besonderes in `finish()` |
| Beitrag zum Sternenschiff | `ship_part()` |
| Eigene Werte speichern | `to_dict()` und `from_dict()`, beim Laden immer mit Vorgabewert und `int()` |

4. Regeln mit einem Bot prüfen, erst danach `PLAYABLE` auf `true` stellen. Ab dann ist das Projekt nach der Mondbasis wählbar.

`campaign.gd`, `team.gd` und `index.gd` bleiben dabei unverändert. Fehlt dort etwas, gehört es als neue Frage ins Grundgerüst, nicht als Sonderfall in die Kampagne. Andere Projekte nie über ihre inneren Werte ansprechen, nur über die Funktionen aus der Tabelle. Ein Test schaltet ein Projekt mit `Parts.playable["NAME"] = true` ein.

### Einen Bauplatz im Editor

Bedienung, Knöpfe und Karten stehen in `scripts/yard.gd` und gelten für alle. Wie ein Ort aussieht, steht in `scripts/views/NAME.gd`: Hintergrund, Module, Zeichen darüber, welche Zahlen in der Tabelle stehen und wie die Dinge heißen. Ohne eigene Funktionen gilt `view.gd`, damit lässt sich schon bauen. Eigene Knöpfe zu einem Modul kommen aus `actions()`. Muster: `station.gd`.

### Eine Frage in der Besprechung

Das Projekt fragt in `question()` und wertet in `answer()` aus, gezeigt wird sie von `scripts/choices/`. Eine Zwickmühle mit der Tabelle `dilemma` (title, desc, gain, cost) hat damit schon fertige Karten. Wer mehr will, überschreibt in der eigenen Datei `title()`, `card()`, `picture()` oder `draw_card()`. Eine Frage, die es in `index.gd` nicht gibt, nennt ihre Datei selbst: `"file": "swarm_chain"` in `question()`. Einigkeit gilt sofort, sonst entscheidet, wer das Projekt leitet, das zählt `campaign.vote()`. Muster: `tests/ui/fragen.gd` und `tests/attrappen/frage.gd`.

### Einen Himmelskörper

Ein weiterer Eintrag am Ende von `LIST` in `scripts/bodies.gd` und eine Konstante mit seiner Nummer darüber. Die Reihenfolge bleibt, weil Spielstände die Nummern speichern. Farben kommen als neue Namen nach `scripts/style.gd`. Wer wissen will, ob ein Körper Luft hat oder fest ist, fragt die Tabelle und vergleicht nie die Nummer.

### Eine Flugherausforderung

Die Datei `scripts/challenges/NAME.gd` gibt es für alle geplanten Herausforderungen schon, sie ist nur noch leer. Muster sind `docking.gd` (übernimmt den ganzen Flug) und `moonbase.gd` (Gelände, Ansagen, Landung). `tests/attrappen/sturm.gd` benutzt jede Funktion einmal.

1. Nur die Funktionen aus `scripts/challenges/challenge.gd` überschreiben, die ihr braucht. Dort steht bei jeder, wann das Schiff sie fragt.
2. Das Schiff kommt immer als `s` und wird nie gespeichert.
3. Ein eigenes Anflugziel, etwa einen Ring in der Umlaufbahn, unter `GOALS` eintragen und in `begin()` freigeben. Zielwahl, Karte und Startfenster kennen es dann.
4. Mit einem Bot prüfen, erst danach `READY` auf `true` stellen. Ab dann hat jedes Schiff sie dabei: `s.challenges["NAME"]`.

`ship.gd`, `player_view.gd` und `mission.gd` bleiben dabei unverändert. Den schweren Teil fliegen immer die Spieler: hart, aber fair. Gerechnet wird nur in `step()`, `push()` und `check()`, weil die auch beim Vorspulen laufen.

### Einen Ort im Flug

Was eine Herausforderung zeigt, steht in `scripts/scenes/NAME.gd`: Boden, Bauwerke, Kamera, Instrumente, Tastenhilfe, eigene Tasten, Meldungen zu `ship.events`, Überschrift der Abrechnung und das Zeichen einer neuen Auftragsart. Nur überschreiben, was ihr braucht, bei jeder Funktion in `scene.gd` steht, wann sie dran ist. Gerechnet wird dort nichts, was den Flug entscheidet. Einen Auftrag, den man im All erfüllt, kennzeichnet `"space": true`. Muster: `station.gd` und `tests/attrappen/ort.gd`.

### Eine Ware oder eine Kette

Es bleibt bei drei Waren, mit Geld und Wissen sind das die fünf Vorräte. Ein Projekt macht eine Ware besser, statt eine neue einzuführen.

- Was ein Projekt an der Produktion ändert, steht in `scripts/production/PROJEKT.gd`. `change()` ändert Name, Preis, Menge, Rohstoff ohne Mine oder Arbeit ohne Leute, `week()` verbraucht nach der Abrechnung. Ein Beispiel ist `tests/attrappen/zauberkette.gd`.
- Die drei Ketten selbst stehen in `scripts/production/moon.gd`.
- Preise, Verkauf und Transport stehen in `scripts/goods.gd`.

### Einen Reiter der Werkstatt

Eine Datei in `scripts/tabs/` nach dem Muster von `market.gd` und eine Zeile in `scripts/tabs/index.gd`. Ein Reiter überschreibt nur `step()`, `draw()`, `help()` und `hint()`, alles Gemeinsame steht in `tab.gd`. Ein Bauplatz bekommt keinen eigenen Reiter: `sites.gd` zeigt jedes spielbare Projekt, bei dem schon etwas liegt, in der Leiste „Bauplätze“.

### Einen Test

| Was | Wo | Vorlage |
|---|---|---|
| Regeln und Flüge ohne Bildschirm | `tests/bots/BEREICH.gd`, jede Funktion `t_NAME` ist ein Test | `tests/bots/beispiel.gd` |
| Bildschirm und Tasten | `tests/ui/NAME.gd`, eine Datei je Test | `tests/ui/beispiel.gd` |
| Wie Teams ein Projekt nutzen, für das Tempo | `tests/wirtschaft/PROJEKT.gd` | `tests/wirtschaft/beispiel.gd` |
| Lücken in einer neuen Tabelle | eine Funktion in `tests/bots/tabellen.gd` | `bodies_problems()` dort |

Neue Dateien laufen lokal und auf GitHub von selbst mit. Einzeln starten: `tests/bots.sh ORDNER NAME` oder `tests/ci.sh ui NAME`.

### Zeilen im Wochenbericht und in der Bilanz

Der Bericht fragt jedes Projekt in `week()`: Geld kommt als `[Text, Betrag]` in `lines`, Waren und Ereignisse als `[Text, Text]` in `made`, das Wichtigste zuletzt, Wissen ist der Rückgabewert. Sind es zu viele Zeilen, fasst `scripts/report.gd` sie je Projekt zusammen. Für die Bilanz nach Woche 12 überschreibt ein Projekt `summary()`: seine Zahlen und der schönste Satz.
