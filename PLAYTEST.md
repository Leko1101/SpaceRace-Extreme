# Playtest-Spickzettel: SpaceRace Koop

**Worum es geht:** Ihr seid ein Team mit einem Konto. Eine Runde dauert zwölf Wochen, jeder hat drei Starts je Woche. Wie weit kommt ihr zusammen? Geplant ist ein Abend von etwa drei Stunden, ihr könnt jederzeit aufhören und später weiterspielen.

**Starten:** `./playtest.sh` in diesem Ordner. Auf einem Mac geht es auch ohne diesen Ordner, der Befehl im Terminal holt Godot und das Spiel und startet es: `curl -fsSL https://raw.githubusercontent.com/Leko1101/SpaceRace-Extreme/koop/tools/playtest_mac.sh | bash`

**Menü:** Dort könnt ihr pausieren, speichern, laden, Lautstärke und Vollbild einstellen, die Steuerung ansehen und beenden. Das Spiel speichert auch von selbst, nur ein laufender Flug geht beim Beenden verloren. **Neues Spiel** fragt vorher nach: Euer jetziger Stand wird dann zu „Stand davor“ und lässt sich noch laden, der bisherige „Stand davor“ ist weg. Die drei Speicherplätze bleiben.

**Zum ersten Mal dabei?** Auf dem Titelbild steht die **Flugschule**: In etwa 15 Minuten baut, startet und landet ihr eure ersten Raketen, jeder in seinem Tempo. Euer Spielstand bleibt dabei unverändert.

**Mehr zu einzelnen Themen:**

- [Die Flugschule](docs/spielhilfe/flugschule.md): was ihr dort lernt
- [Die Mondbasis](docs/spielhilfe/mondbasis.md): Ort, Richtung, Bauen, Produktion, das Signal
- [Landen an der Mondbasis](docs/spielhilfe/mondlandung.md): Anflug, Anzeigen, Waren holen

## Steuerung

Spieler 1 spielt mit der Tastatur, Spieler 2 mit dem Controller. Ohne Controller hat Spieler 2 eigene Tasten rechts auf der Tastatur. Im Hangar steht unten, welche Tasten gerade gelten, im Flug blendet ihr diese Hilfe ein und aus.

| Hangar | Spieler 1 | Spieler 2 | Spieler 2 ohne Controller |
|---|---|---|---|
| Auswählen | WASD oder Maus | Stick oder Steuerkreuz | Pfeile |
| Bestätigen, anbauen, kaufen | Leertaste | A | Enter |
| Entfernen, zurück | X | X | L |
| Teil verdoppeln, schmieden | F | Y | K |
| Reiter wechseln | Q / E | LB / RB | I / O |
| Bauplan wechseln, auf dem Bauplatz zwischen Station und Mondbasis | 1 / 2 | LT / RT | 9 / 0 |
| Rakete starten | T | ganz nach unten zum Knopf STARTEN, dann A | U |
| Mondtreibstoff an oder aus, auf dem Knopf STARTEN | F | Y | K |
| Für diese Woche fertig (halten, nochmal halten nimmt es zurück) | R | View-Taste | P |
| Menü und Pause, auch im Flug | Esc | Menü-Taste | Rücktaste |

| Flug | Spieler 1 | Spieler 2 | Spieler 2 ohne Controller |
|---|---|---|---|
| Schub mehr / weniger | W / S | RT / LT | Hoch / Runter |
| Drehen | A / D | Stick oder Steuerkreuz | Links / Rechts |
| Zünden, nächste Stufe, Fallschirm | Leertaste | A | Enter |
| Lagehilfe, Autopilot an und aus | Q | X | I |
| Vorspulen, Flug abschließen | E | RB | O |
| Zeitraffer (halten) | C | LB | L |
| Karte | F | Y | K |
| Zoom raus / rein | 1 / 2 oder Mausrad | Steuerkreuz runter / hoch | 9 / 0 |
| Karte verschieben | Maus ziehen, mit Controller im Spiel auch Pfeile | rechter Stick | Ziffernblock |
| Ziel wechseln | Tab | R3 | N |
| Satellit aussetzen | V | B | J |
| Tastenhilfe zeigen oder ausblenden | H | L3 | M |
| Flug beenden (halten) | R | View-Taste | P |

| An Station und Mondbasis | Spieler 1 | Spieler 2 | Spieler 2 ohne Controller |
|---|---|---|---|
| Modul andocken: vor / zurück | W / S | RT / LT | Hoch / Runter |
| Modul andocken: seitlich schieben | C halten und A / D | LB halten und Stick | L halten und Links / Rechts |
| Modul andocken: mit der Station mitdrehen (ab Flugcomputer 2) | Q | X | I |
| Mondbasis: Waren laden und tanken | V | B | J |
| Mondbasis: wieder starten | W | RT | Hoch |
| Mondbasis: dableiben (halten) | R | View-Taste | P |

View-Taste und Menü-Taste sind die kleinen Tasten links und rechts vom Xbox-Logo. L3 und R3 heißt: den linken oder rechten Stick drücken. Nach einem Flug bringt euch „Bestätigen“ in den Hangar, „Entfernen“ startet dieselbe Rakete gleich noch einmal.

## Zeichen im Hangar

- Münze: Geld. Kolben: Wissen. Gewicht: Masse. Doppelpfeil: Schub, in der Zeile „Stufen“ Schub im Verhältnis zum Gewicht. Tropfen: gefüllt Treibstoff, leer Effizienz. Mutter: Bauteile. Edelstein: Schmuck.
- Schloss: erst im Labor erforschen. Haken: schon eingebaut oder erledigt.
- Aufträge: Raute heißt Spezialteil (Farbe zeigt die Seltenheit), Nadel heißt im Flug angezeigt.
- Dreieck ist Spieler 1, Kreis ist Spieler 2. Die Kästchen daneben unter dem Kalender zeigen, wie viele Starts jeder noch hat.

## Regeln in Kürze

### Team und Woche

- **Ein Team:** Geld, Wissen, Forschung, Spezialteile, Satelliten, Station und Mondbasis gehören euch beiden. Baupläne und angeheftete Aufträge hat jeder für sich.
- **Besprechung am Montag:** Beide sehen dieselbe Tafel und nehmen gleichzeitig Aufträge an, höchstens vier. Es geht los, wenn beide einverstanden sind. Jeder kann jeden Auftrag fliegen, wer ihn zuerst schafft, bringt das Geld heim. Liegen gebliebene Aufträge kosten nichts.
- **Gemeinsame Fragen:** Manchmal fragt die Besprechung erst nach einem Bauprojekt. Seid ihr uneins, entscheidet, wer das Projekt leitet, das wechselt mit jedem fertigen Projekt.
- **Kalender:** Jeder Start, egal von wem, rückt den gemeinsamen Kalender einen Tag weiter. Die Woche endet, wenn beide keine Starts mehr haben oder sich fertig melden. Wer keine Starts mehr hat, kann üben, das zählt nicht.
- **Ereignisse** gelten für den Starttag: Messe (+50 % Geld aus Aufträgen), Forschung (doppelt Wissen aus Aufträgen), Rabatt (Labor 25 % günstiger), Sturm (der Tag fällt aus).
- **Meilensteine** wie der erste Orbit stehen offen, sobald ihre Vorstufe geschafft ist, und zählen einmal fürs Team. Die **Mondlandung** braucht vorher die Landeprobe (eine Sonde reicht) und einen eigenen Flug mit Kapsel. Danach geht das Spiel weiter.
- **Markt:** feste Preise, was ihr kauft, haben beide. Ein Spezialteil gibt es nur einmal: Fliegt es gerade mit einem, muss der andere warten. In der **Schmiede** werden drei gleich seltene Teile zu einem besseren.
- **Nach Woche 12** zeigt die Bilanz, was ihr geschafft habt und was offen blieb.

### Fliegen

- **Eine Welt:** Mond, Station, Wrack und eure Satelliten ziehen nach einer gemeinsamen Weltuhr ihre Bahn. Ein Flug beginnt dort, wo die Welt gerade steht. Ausgesetzte Satelliten bleiben auf ihrer Bahn, in der Farbe dessen, der sie ausgesetzt hat.
- **Beide gleichzeitig unterwegs:** Jeder fliegt in seiner eigenen Zeit, Vorspulen stört den anderen nicht. Was einmalig ist, etwa der Gestrandete im All, bekommt, wer zuerst da ist. Stürzt er ab, ist es wieder frei.
- **Bordcomputer:** Im Menü wählt jede Person, wie viel er abnimmt: Autopilot, Navigator, Flugplan oder Klassisch. Die Zieltaste wählt das Ziel, der Probeflug sagt auf der Rampe, ob der Treibstoff reicht. Alles dazu steht in `docs/spielhilfe/bordcomputer.md`.
- **Flugcomputer im Labor:** Ohne ihn kennt der Bordcomputer nur Umlaufbahn und Heimweg. Stufe 1 bringt die übrigen Lagehilfen, Stufe 2 die Flüge zu Mond und Station, Stufe 3 Mondlandung und Andocken. In der Einstellung „Klassisch“ gilt wie früher: Stufe 2 sagt, wann und wie viel ihr zünden müsst, Stufe 3 hilft beim Annähern mit der Lagehilfe „Docken“.
- **Abstürze** kosten vor allem Zeit. Spezialteile und Module an Bord können dabei verloren gehen, und wer aus der Besatzung mitflog, fällt aus.
- **Hitze:** Vom Mond zurück nur mit Hitzeschild. Beim Eintritt nicht lenken, dann dreht sich die Rakete von selbst richtig.
- **Orbit verfehlt?** Die Abrechnung zeigt, wie viel m/s zum ersten Orbit gefehlt haben.

### Station

- **Bauprojekt:** Nach dem ersten Orbit wählt ihr in der Besprechung eine Richtung: Forschung, Industrie oder Menschen. Das Projekt sagt nur, was die Station können muss. Wie sie aussieht, entscheidet ihr im Reiter **Station**. Sobald es die Mondbasis gibt, heißt er **Bauplätze**.
- **Einzeichnen** kostet nichts und lässt sich ändern. „Bauen“ kostet Geld, braucht die Forschung **Fracht** und macht aus dem Plan ein Teil für die Rakete. Die Spalte „geplant“ zeigt jede Wirkung, bevor ihr bestätigt. Name und Aussehen sind reine Zierde.
- **Strom:** Fast alles braucht welchen, Solar liefert nur mit freiem Platz daneben.
- **Nachbarn:** Dock, Werk und Raffinerie stören Labor, Sternwarte und Wohnen. Grüne Haken zeigen gute Nachbarn.
- **Gleichgewicht:** Bleibt der Punkt im Kreis um den Kern, dreht sich nichts. Sonst dreht sich die Station langsam, und das Andocken wird schwerer.
- **Andocken:** Fliegt mit dem Modul bis auf 2 km und unter 15 m/s an die Station, dann beginnt der Anflug von Hand. Das Modul muss in den Rahmen: höchstens 1 m/s und 10° schief. Leichte Stöße prallen ab, über 4 m/s ist es ein Absturz. Ist das Schubgas leer, drücken die Düsen nur noch schwach. Flugcomputer 3 oder Bo an Bord zeigen eine Linie, steuern müsst ihr immer selbst.
- **Frachtlinien:** Nach zwei Modulen von Hand könnt ihr am Kern eine Linie einrichten, jede braucht ein eigenes Dock. Sie bringt zum Wochenende das nächste Modul für 250 € plus Modulpreis.
- **Ohne Flug bauen:** Normale Fracht zur Station bringt 2 Bauteile, aus genug davon entstehen Module sofort.
- **Verloren?** Geht ein Modul bei einem Absturz verloren, kostet der Ersatz nur die Hälfte.
- **Der alte Satellit:** Ist die Station halb fertig, treibt ein Satellit auf sie zu. Weicht ihr aus, dreht sich die Station, bis zwei neue Module dran sind. Fangt ihr ihn ein, muss noch diese Woche eine Fracht zur Station, sonst reißt er ein Modul ab.

### Mondbasis

Ist das erste Stationsprojekt fertig, fragt die Besprechung nach Richtung und Ort der Basis. Das Basislager muss als Erstes landen, ihr landet immer von Hand. Danach stellt die Basis Waren her, die ihr verkauft, verbaut oder tankt. Alles Weitere steht in der [Hilfe zur Mondbasis](docs/spielhilfe/mondbasis.md) und unter [Landen an der Mondbasis](docs/spielhilfe/mondlandung.md).

### Besatzung

- Am Anfang sucht ihr abwechselnd vier von acht Leuten aus. Im Reiter **Besatzung** teilt ihr jeden ein: bei einem von euch mitfliegen oder in einem Modul arbeiten.
- Ohne jemanden darin bringt ein Modul der Station nur 40 %. Wer geflogen ist, zählt erst ab der nächsten Woche im Modul.
- Wer oft dasselbe macht, lernt dazu, ihr wählt eine von zwei Verbesserungen.
- Nach einem Absturz fällt die Person bis zum Ende der nächsten Woche aus. Gerettete bleiben bei euch, solange noch jemand von den acht fehlt.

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
