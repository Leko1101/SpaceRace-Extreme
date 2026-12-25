# Playtest-Spickzettel: SpaceRace Koop

**Worum es geht:** Ihr seid ein Team mit einem Konto. Eine Runde dauert zwölf Wochen, jeder hat drei Starts je Woche. Wie weit kommt ihr zusammen? Geplant ist ein Abend von etwa drei Stunden, ihr könnt jederzeit aufhören und später weiterspielen.

**Starten:** `./playtest.sh` in diesem Ordner. **Menü:** Esc oder die Menü-Taste am Controller (kleine Taste rechts vom Xbox-Logo). Dort könnt ihr pausieren, speichern, laden, die Steuerung ansehen und beenden. Das Spiel speichert auch automatisch, nur ein laufender Flug geht beim Beenden verloren. **Neues Spiel** fragt vorher nach: Euer jetziger Stand wird dann zu „Stand davor“ und lässt sich noch laden, der bisherige „Stand davor“ ist weg. Die drei Speicherplätze bleiben.

## Steuerung

| Hangar | Spieler 1 | Spieler 2 |
|---|---|---|
| Auswählen | WASD | Stick |
| Anbauen, kaufen | Leertaste | A |
| Entfernen | X | X |
| Verdoppeln, schmieden | F | Y |
| Station: einzeichnen, Menü zum Modul | Leertaste, zurück mit X | A, zurück mit X |
| Reiter wechseln | Q / E | LB / RB |
| Bauplätze: zwischen Station und Mondbasis wechseln | 1 / 2 | LT / RT |
| Mondtreibstoff an oder aus (Werkstatt, auf dem Knopf STARTEN) | F | Y |
| Bauplan wechseln | 1 / 2 | LT / RT |
| **Rakete starten** | **Knopf STARTEN mit Leertaste, oder T** | **Knopf STARTEN mit A** (ganz nach unten gehen) |
| Für diese Woche fertig (halten, nochmal halten nimmt es zurück) | R halten | View-Taste halten (klein, links vom Xbox-Logo) |

| Flug | Spieler 1 | Spieler 2 |
|---|---|---|
| Schub | W / S | RT / LT |
| Drehen | A / D | Stick |
| Nächste Stufe, Fallschirm | Leertaste | A |
| Lagehilfe (nach Forschung) | Q | X |
| Vorspulen, Flug abschließen | E | RB |
| Zeitraffer halten | C | LB |
| Karte | F | Y |
| Zoom | 1 / 2 oder Mausrad | Steuerkreuz |
| Karte verschieben | Maus ziehen, mit Controller für Spieler 2 auch Pfeile | rechter Stick |
| Ziel wechseln | Tab | R3 |
| Satellit aussetzen | V | B |
| An der Mondbasis: Waren laden und tanken | V | B |
| An der Mondbasis: wieder starten, oder dableiben | W, oder R halten | RT, oder View-Taste halten |
| **Modul andocken:** vor und zurück | W / S | RT / LT |
| Modul andocken: seitlich schieben | C halten und A / D | LB halten und Stick |
| Modul andocken: mit der Station mitdrehen (Flugcomputer 2) | Q | X |
| Tastenhilfe zeigen oder ausblenden | H | L3 (linken Stick drücken) |
| Flug beenden | R halten | View-Taste halten |

## Zeichen im Hangar

- Münze: Geld. Kolben: Wissen. Gewicht: Masse. Doppelpfeil: Schub, in der Zeile „Stufen“ Schub im Verhältnis zum Gewicht. Tropfen: gefüllt Treibstoff, leer Effizienz.
- Schloss: erst im Labor erforschen. Haken: schon eingebaut oder erledigt.
- Aufträge: Raute heißt Spezialteil (Farbe zeigt die Seltenheit), Nadel heißt im Flug angezeigt.
- Dreieck ist Spieler 1, Kreis ist Spieler 2. Die Kästchen daneben unter dem Kalender zeigen, wie viele Starts jeder noch hat.

## Regeln in Kürze

- **Ein Team:** Geld, Wissen, Forschung, Spezialteile, Satelliten und Station gehören euch beiden. Baupläne und angeheftete Aufträge hat jeder für sich.
- **Besprechung am Montag:** Beide sehen dieselbe Tafel und nehmen gleichzeitig Aufträge an, höchstens vier. Es geht los, wenn beide einverstanden sind. Jeder kann jeden Auftrag fliegen, wer ihn zuerst schafft, bringt das Geld heim. Liegen gebliebene Aufträge kosten nichts.
- **Kalender:** Jeder Start, egal von wem, rückt den gemeinsamen Kalender einen Tag weiter. Die Woche endet, wenn beide keine Starts mehr haben oder sich fertig melden. Danach könnt ihr üben, das zählt nicht.
- **Eine Welt:** Mond, Station, Wrack und eure Satelliten ziehen nach einer gemeinsamen Weltuhr ihre Bahn. Ein Flug beginnt dort, wo die Welt gerade steht. Ausgesetzte Satelliten bleiben an ihrem Ort, in der Farbe dessen, der sie ausgesetzt hat, und ihr seht sie beide auf der Karte und aus der Nähe.
- **Beide gleichzeitig unterwegs:** Jeder fliegt in seiner eigenen Zeit, Vorspulen stört den anderen nicht. Was einmalig ist, etwa der Gestrandete im All, bekommt, wer zuerst da ist. Stürzt er ab, ist es wieder frei.
- **Station:** Nach dem ersten Orbit wählt ihr in der Besprechung ein Bauprojekt: Forschung, Industrie oder Menschen. Seid ihr uneins, entscheidet, wer das Projekt leitet, das wechselt jedes Mal. Das Projekt sagt nur, was die Station können muss, wie sie aussieht, entscheidet ihr im Reiter **Station**.
  - Einzeichnen kostet nichts und lässt sich jederzeit ändern. „Bauen“ kostet Geld und macht aus dem Plan ein Teil für die Rakete.
  - **Strom:** Fast alles braucht welchen, Solar liefert nur mit freiem Platz daneben. **Nachbarn:** Dock, Werk und Raffinerie stören Labor, Sternwarte und Wohnen, grüne Haken zeigen gute Nachbarn. **Gleichgewicht:** Bleibt der Punkt im Kreis um den Kern, dreht sich nichts. Sonst dreht sich die Station langsam, und das Andocken wird schwerer.
  - Die Spalte „geplant“ zeigt jede Wirkung, bevor ihr bestätigt.
- **Andocken:** Fliegt mit dem Modul bis auf 2 km und unter 15 m/s an die Station, dann beginnt der Anflug von Hand. Das Modul muss in den Rahmen: höchstens 1 m/s und 10° schief. Leichte Stöße prallen ab, über 4 m/s ist es ein Absturz. Ist das Schubgas leer, drücken die Düsen nur noch schwach. Flugcomputer 3 oder Bo an Bord zeigen eine Linie, steuern müsst ihr immer selbst. Wer keine Starts mehr hat, kann mit einem gebauten Modul üben.
- **Frachtlinien:** Nach zwei Modulen von Hand könnt ihr am Kern eine Linie einrichten. Sie bringt zum Wochenende das nächste Modul für 250 € plus Modulpreis. Normale Fracht zur Station bringt 2 Bauteile, aus genug davon entstehen Module ohne Flug. Ein verlorenes Modul kostet im Ersatz auch nur die Hälfte.
- **Der alte Satellit:** Ist die Station halb fertig, treibt ein Satellit auf sie zu. Weicht ihr aus, dreht sich die Station, bis zwei neue Module dran sind. Fangt ihr ihn ein, muss noch diese Woche eine Fracht zur Station, sonst reißt er ein Modul ab.
- **Mondbasis:** Ist das erste Stationsprojekt fertig, entscheidet ihr in der Besprechung über Richtung und Ort der Basis: Südpol, Ebene oder Lavahöhle. Das Basislager liegt dann in der Werkstatt, und die Landebeine bekommt ihr geschenkt, falls ihr sie noch nicht habt.
  - Das Basislager landet als Erstes, danach alles andere. Ihr landet immer von Hand, siehe [Landen an der Mondbasis](docs/spielhilfe/mondlandung.md).
  - Eine **Kette** ist eine Mine über einem Vorkommen und die passende Fabrik. Arbeitet dort jemand, entstehen jede Woche Waren: Treibstoff, Bauteile oder Schmuck. Die ersten zwei Ladungen holt ihr selbst, danach fliegt die Mondfähre. Mehr dazu in der [Hilfe zur Mondbasis](docs/spielhilfe/mondbasis.md).
  - Waren verkauft ihr im Reiter **Aufträge**, jede Woche ist eine besonders gefragt. Aus Bauteilen entstehen Module ohne Flug, Treibstoff vom Mond macht eine Rakete stärker.
  - **Das Signal:** Ist die Basis halb fertig, funkt etwas von der Rückseite des Mondes. Ihr entscheidet zusammen, ob ihr hinfliegt oder weiterbaut.
  - **Bleiben oder mischen:** Zweimal dieselbe Richtung bringt ein Einzelstück, verschiedene Richtungen bringen der Produktion für immer eine Kleinigkeit.
- **Besatzung:** Am Anfang sucht ihr abwechselnd vier von acht Leuten aus. Im Reiter **Besatzung** teilt ihr jeden ein: bei einem von euch mitfliegen oder in einem Modul arbeiten. Ohne jemanden darin bringt ein Modul nur 40 %. Wer geflogen ist, zählt erst ab der nächsten Woche im Modul. Wer oft dasselbe macht, lernt dazu, ihr wählt eine von zwei Verbesserungen. Nach einem Absturz fällt die Person bis zum Ende der nächsten Woche aus. Gerettete bleiben bei euch.
- **Ereignisse** gelten für den Starttag: Messe (+50 % Geld aus Aufträgen), Forschung (doppelt Wissen aus Aufträgen), Rabatt (Labor 25 % günstiger), Sturm (der Tag fällt aus).
- **Meilensteine** wie der erste Orbit stehen immer offen und zählen einmal fürs Team. Die **Mondlandung** braucht vorher die Landeprobe (eine Sonde reicht) und einen eigenen Flug mit Kapsel. Danach geht das Spiel weiter.
- **Markt:** feste Preise, was ihr kauft, haben beide. Ein Spezialteil gibt es nur einmal: Fliegt es gerade mit einem, muss der andere warten.
- **Nach Woche 12** zeigt die Bilanz, was ihr geschafft habt und was offen blieb.
- **Orbit verfehlt?** Die Abrechnung zeigt, wie viel m/s zum ersten Orbit gefehlt haben.
- **Flugcomputer:** Stufe 2 sagt, wann und wie viel ihr zu Mond und Station zünden müsst. Stufe 3 hilft beim Docken: Lagehilfe auf „Docken“ stellen und den Ansagen folgen.
- **Abstürze** kosten nur Zeit. Spezialteile können dabei verloren gehen.
- **Hitze:** Vom Mond zurück nur mit Hitzeschild. Beim Eintritt nicht lenken, dann dreht sich die Rakete von selbst richtig.

## Für den Anfang

1. Bauplan 1 ist eine zweistufige Rakete, die in den Orbit reicht. Vollgas, ab etwa 1 km langsam zur Seite neigen, oben noch einmal quer zünden. Rechnet mit ein paar Versuchen.
2. Bauplan 2 ist ein kleiner Hüpfer für Wetterdaten, „Heil zurück“ und einfache Wochenaufträge.
3. Teilt euch auf: Einer verdient mit sicheren Aufträgen, der andere versucht den nächsten Meilenstein.

## Darauf achten

Was gekauft, geflogen und verdient wurde, zeichnet das Spiel selbst auf. Notiert deshalb nur, was es nicht sehen kann, am besten mit Uhrzeit:

- Wo wusstet ihr nicht weiter?
- Wann war es langweilig, wann richtig spannend?
- Fühlt sich das Lenken mit dem Controller genau genug an?
- Habt ihr euch in der Besprechung wirklich abgesprochen oder hat einer entschieden?
- Hatte immer jeder etwas zu tun, auch wenn der andere länger flog?
- Wie lange hat eine Woche gedauert? Reichen zwölf Wochen für einen Abend, oder sind es zu viele?
- War immer klar, welcher Tag ist und wie viele Starts noch gehen?
- Hat die Mondlandung gefeiert gewirkt, obwohl das Spiel danach weitergeht?
- Hat der Flugcomputer beim Transfer und beim Docken geholfen?
- War das Andocken schwer, aber fair? Wie viele Anläufe hat das erste Modul gebraucht?
- Habt ihr über den Grundriss geredet oder hat einer allein gebaut?
- Ist euch jemand aus der Besatzung ans Herz gewachsen, war jemand nutzlos?
- Reichen die Wochen für Station und Mond, oder kommt eins zu kurz? In welcher Woche war die Station fertig, in welcher die Mondbasis?
- Kam die erste Mondlandung zu früh?
- War das Landen an der Basis schwer, aber fair? Haben die Anzeigen dabei geholfen?
- Waren beim Signal und beim Satelliten beide Antworten verlockend?
- Haben sich die Waren gelohnt, oder waren sie nur Arbeit?
- Welches Teil oder welcher Auftrag war unfair oder nutzlos?
