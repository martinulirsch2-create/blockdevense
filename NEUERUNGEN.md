# Neuerungen über Nacht

Jede Neuerung ist ein eigener Commit. Wenn dir etwas nicht gefällt, nimmst du genau diese eine
Neuerung wieder heraus (der Rest bleibt). Dafür im Projektordner in PowerShell:

    git revert <Kennung>

Die Kennung steht in der Liste vorne (z. B. `8c7d162`). Danach Godot neu starten (F5).

| Kennung | Was ist neu | Wo im Spiel |
|---|---|---|
| f00044d | **Dungeons**: Kultistentempel und Zwergenmine unter der Erde. Eine Treppe führt hinab, dahinter vier Räume mit drei verschlossenen Türen. Den Schlüssel für die nächste Tür hat ein Anführer (Torwächter, Ritualmeister, Vorarbeiter, Schmiedemeister) oder er liegt in einer Truhe. In der Mine gibt es einen Lavagraben mit schmaler Brücke und Erzadern zum Abbauen. Am Ende: Boss (Hohepriester bzw. Zwergenkönig) mit Schatztruhe und Ring. Geöffnete Türen und besiegte Bosse werden gespeichert und gelten für alle Mitspieler. Eingänge erscheinen auf der Karte, sobald man sie erkundet hat. | Tempel 125–185 m vom Lager, Mine 95–150 m |
| 8d09322 | **Mehr Zufriedenheit**: Arbeiter freuen sich über abwechslungsreiches Essen (+2 je Sorte, bis +6), warme Mahlzeiten (Brot, Ofenkartoffel, gebratener Fisch/Fleisch: +3), Fackeln im Lager (+1 je Fackel, bis +5), Gesellschaft (ab 3 Arbeitern +3, ab 6 +5), einen Wachturm (+4) und Feierabend bei schönem Wetter (+2). Steht im Tooltip der Arbeiterliste. | Arbeiterliste, Tooltip über „☺“ |
| 8c7d162 | **Nachthimmel**: funkelnde Sterne und eine leuchtende Mondscheibe. Bei Regen und unter der Erde ausgeblendet. | nachts nach oben schauen |
| 5518303 | **Tierleben**: bunte Schmetterlinge flattern tagsüber über die Wiesen, ab und zu zieht ein Vogelschwarm in V-Form hoch über das Land. | draußen bei gutem Wetter |
| dc46415 | **Springende Fische** in den Seen (mit Spritzern und Platschen), **schwebender Staub** im Fackellicht von Höhlen und Dungeons. | an Seen, unter der Erde |
| d57dba8 | **Erfolge**: 15 Ziele (Erster Baum, Holzfäller, Steinbrecher, Baumeister, Erste Verteidigung, Unbezwingbar, Hundert Feinde, Reich wie ein Fürst, Eine Woche, Dorfgemeinschaft, Wachsendes Dorf, Burgstürmer, Schlüsselmeister, Tempelreiniger, Königsmörder der Tiefe). Beim Freischalten kommt eine Meldung mit Pokal. Die Liste steht im Pausemenü unter „Erfolge“. Wird gespeichert. | Esc → Erfolge |
| d6f95e1 | **Kompass**: entdeckte, noch nicht bezwungene Dungeons erscheinen als farbige Raute mit Name und Entfernung, wenn man in ihre Richtung schaut. | Kompass oben |
| d4f732d | **Neue Arbeiterfiguren** aus deinen 5 Modellen: Holzfäller, Steinhauer, Koch, Angler und Ritter (für Krieger). Ich habe ihnen in Blender ein Skelett mit Stehen/Gehen gegeben, die eingebaute Angel des Fischers entfernt (er hält jetzt die Spiel-Angel nach vorn), das Schwert des Ritters fest an die Hand gebunden. Wechselt ein Arbeiter den Beruf, wechselt auch die Figur (andere Berufe bleiben der Junge mit Mütze). Der Ritter zeigt keine extra Rüstung/Schwert, die anderen tragen Helm und Brustpanzer wie bisher. Deine Originaldateien liegen unverändert in assets/models (nicht im Commit, zusammen ~100 MB). Werkzeug: tools/worker_rig.py | bei den Arbeitern |
| c3882cb | **Regenbogen**: hört es tagsüber auf zu regnen, steht knapp zwei Minuten ein Regenbogen gegenüber der Sonne (morgens/abends hoch, mittags flach), blendet sanft ein und aus. | nach dem Regen, Sonne im Rücken |
| 42d0771 | **Sternschnuppen**: in klaren Nächten alle 20–50 Sekunden eine. | nachts nach oben schauen |
| e7853e7 | **Morgenbericht**: um 6 Uhr steht unten, was die Arbeiter am Vortag ins Lager gebracht haben (z. B. „12 Holz, 3 Stein, 2 Rohe Fische“). Im Mehrspieler sehen es alle. | Meldung am Morgen |
| ee81f68 | **Pfützen**: bei Regen sammeln sich spiegelnde Pfützen auf ebenem Boden, nach dem Regen trocknen sie in ein paar Minuten. | draußen bei Regen |
| dc6cae3 | **Krieger mit Fackel**: nachts trägt jeder Krieger eine brennende Fackel in der linken Hand (mit Licht). | nachts bei den Kriegern |
| ad5da16 | **Statistik** im Pausemenü unter „Erfolge“: Tag, gefällte Bäume, abgebaute Steine, Gebautes, abgewehrte Wellen, besiegte Gegner. | Esc → Erfolge |
| fed0390 | **Morgennebel**: an etwa jedem zweiten Tag (ab Tag 2) liegt früh Dunst über dem Land, am dichtesten gegen 6 Uhr, bis 8:30 Uhr verflogen. Im Mehrspieler bei allen gleich. | frühmorgens |
| bba7da8 | **Winken**: kommt man nah an einem Arbeiter vorbei, winkt er mit der linken Hand (manchmal mit „Hallo!“, „Grüß dich!“ …), jeder höchstens alle 1½–2½ Minuten. | im Lager |
| 70d1ced | **Lagerfeuer lebendiger**: zusätzlich weiche, leuchtende Flammen, aufstiebende Funken (besonders nachts schön) und tagsüber eine dünne Rauchsäule. | am Lagerfeuer |
| e240c2a | **Nordlicht**: in etwa jeder dritten klaren Nacht wehen grün-violette Lichtvorhänge tief am Nordhimmel (langsam wandernde Strahlen). Im Mehrspieler bei allen in derselben Nacht. | nachts Richtung N schauen |
