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

## Zweite Runde (deine Anmerkungen und neuen Modelle)

| Kennung | Was ist neu | Wo im Spiel |
|---|---|---|
| 25b24cd | **Erste Wellen gnädiger**, die **Munitionskiste kommt jetzt mit dem Bogenturm** (Bauplan zusammen), Baupläne werden sinnvoller verteilt: Grundlagen früh, starke Sachen später, jeder Spieler bekommt passende. | Wellen, Bauplan-Belohnungen |
| 1fd1260 | **Essen bei vollem Bauch**: statt dass scheinbar nichts passiert, steht jetzt „Du bist satt“ (Essen wird nicht verbraucht). Im Test verschwand gegrilltes Fleisch beim Essen richtig. | rechte Maustaste mit Essen |
| d98f0c4 | **Weniger Ruckeln**: Bauwerke und Feindlager werden als ein Mesh gezeichnet, Pflanzen teilen sich ein Mesh, ferne Tiere und Fallen ruhen. | überall, besonders bei großen Dörfern |
| ea575d7 | **Hauptmenü scrollbar**: bei kleinem Fenster mit dem Mausrad nach unten zu allen Gegner-Einstellungen (auch die Spielregeln). | Hauptmenü |
| 967e0fc | **Ausdauerring wird grün**, wenn er gut gefüllt ist (halb: Messing, fast leer: blinkt orange). | unten links |
| 2569afa | **Axt richtig herum**: Arbeiter und Mitspieler halten die Schneide in Schlagrichtung. **Spitzhacke** in der Ich-Ansicht weiter unten am Stiel gegriffen. | Arbeiter, eigene Hand |
| 2b9720e | **Abbau-Effekte je Material**: Holzspäne und Blätter beim Baum, Steinsplitter mit Staub (mit Eisenwerkzeug Funken), farbige Erzbrocken, Erdklumpen beim Graben. | beim Abbauen |
| 710b8c8 | **Palisaden und Mauern schräg ziehen**: Palisaden laufen diagonal Zelle an Zelle (mit Eckpfosten), Stein- und Wehrmauern als geschlossene Treppe. Gespeichert wie bisher. | Bauen, ziehen mit gedrückter Maus |
| 78e207b | **Feindliche Burgen mit schrägen Ecken**: achteckiger Mauerring, Ecktürme, Schützen und Geschütze auf den Schrägen. | gegnerische Burgen |
| 9b57663 | **Neue Modelle für Zwerg** (Axt, Speer) **und Skelettkrieger** (Schwert, Schild) aus deinen Dateien, mit Stehen, Gehen und Angriff. Skelette zerfallen weiter in Knochen. Werkzeug: tools/new_models_rig.py | Gegner |
| 79253d9 | **Neue Händler**: der Rohstoffhändler in befreiten Burgen hat dein Händlermodell, der Sklavenhändler (Schwarzmarkt) sitzt mit Hut und Tasche auf einem Hocker hinter der Theke. | Burgen, Schwarzmarkt |
| ba27fa6 | **Schafe und Hühner**: Schafe grasen (Beute: 2 Fleisch + 1 Fell), Hühner picken (1 Fleisch); beide fliehen vor dem Spieler. Deine Originaldateien bleiben unverändert und sind nicht im Commit. | Wiesen |
| 3b8984d | **Lagerfeuer-Fehler behoben**: kurz nach dem Laden stand eine schwarze Scheibe über dem Feuer (noch nicht gestartete Rauchteilchen). Jetzt startet der Rauch schon aufgestiegen. | am Lagerfeuer |
| 166fd31 | **Bessere Blockgrafik (PBR + Parallax)**: jede Blocktextur hat Höhe, Rauheit und Metall. Fugen und Risse liegen sichtbar tiefer, Erzbrocken stehen glänzend hervor, Licht und Himmel spiegeln sich je nach Pixel. Blockraster und Bauen bleiben gleich, die Bildrate auch (Test: ~35 FPS vorher wie nachher). Stärke einstellbar oben in shaders/block.gdshader (`depth`, `bump`). | alle Blöcke, am besten aus der Nähe |

## Dritte Runde (Ritter, Bugs, neue Modelle)

| Kennung | Was ist neu | Wo im Spiel |
|---|---|---|
| 1723f28 | **Pausemenü scrollbar**: nach Escape mit dem Mausrad zu allen Optionen, auch bei kleinem Fenster. | Escape |
| 70f02ec | **Fallgrube entfernt**: kein Bauplan mehr; alte Spielstände laden ohne sie. | Baumenü |
| 2fe1013 | **Bauplan in die Hotbar**: ein Klick auf einen Bauplan legt ihn sichtbar auf einen Hotbar-Platz und wählt ihn aus (nie mehr unsichtbar ausgerüstet). | Baumenü (F) |
| 6a79212 | **Gegner schießen nicht mehr in ihre eigenen Zinnen**: Geschosse von Burggeschützen und Schützen fliegen die ersten 3 m durch eigene Blöcke. | gegnerische Burgen |
| 9a194b6 | **Schwarzer Ritter ist ein Gegner-Boss** (1100 Leben, Lebensbalken oben): Burgherr der mittleren Burg und Anführer jeder 10. Welle („Ritterwelle“). Neu geriggt: die Beine laufen jetzt abwechselnd. Auch im Testmenü zum Herbeirufen. | Burgen, Welle 10, 20 … |
| 7eefb92 | **Neue Figuren**: deine Krieger-Figur für alle Krieger, die neue Spielerfigur für Mitspieler (mit Farbmütze), der Junge sitzt im Schneidersitz am Lagerfeuer. | Arbeiter, Mehrspieler, Lager |
| be0153f | **Kanone und Katapult aus deinen Modellen**: das Kanonenrohr kippt beim Zielen und ruckt beim Schuss zurück, der Wurfarm des Katapults schwingt beim Wurf hoch. Gilt auch für die Geschütze der feindlichen Burgen. Werkzeug: tools/props_rig.py | Bauen, Burgen |
| d088e33 | **Neuer Marktstand** beim Sklavenhändler (dein Modell mit Schild „Arbeiter zu verkaufen“). | Händler am Lager |
| 43bb863 | **Inventar beim Tod** (neue Spielregel „Beim Tod“): *Inventar fallen lassen* (Standard: alles liegt 5 Minuten an der Todesstelle), *Inventar verlieren* oder *Inventar behalten*. Angelegte Rüstung und Ringe bleiben immer. Einstellbar beim Spielstart und im Pausemenü (im Mehrspieler nur der Host). | Tod, Pausemenü, neues Spiel |
| f838a8a | **Echte Geräusche, Teil 1** (mit ElevenLabs erzeugt): Schafe blöken und Hühner gackern ab und zu, der Schwarze Ritter brüllt und seine Rüstung scheppert beim Gehen, beim Tod plumpst dein Inventarbeutel, die Kanone wird nach dem Schuss nachgekurbelt. Neu klingen auch Menü-Klick, Bogen, Schwertschwung und Treffer. | Tiere, Boss, Tod, Kampf, Menüs |
| af81904 | **Echte Geräusche, Teil 2**: Kanone, Katapult (mit Knarzen beim Zurückziehen des Arms), Balliste, Explosion, Rammbock, Pfeileinschlag, Schmerz- und Todeslaute sowie alle Gegnerstimmen (Ork, Troll, Wolf, Spinne, Ratte, Skelett, Geist) und Zauber. | Kampf, Belagerung, Gegner |
| 7468387 | **Erfolge dezent**: statt großem Banner nur noch eine kleine Meldung am Rand mit leisem Ton. | Erfolge |
| 0539f19 | **Neue Bewegungen** für Gegner, Tiere, Arbeiter und Mitspieler: richtiges Gehen und Laufen mit Armschwung, Ork und Co. holen beim Angriff aus und schlagen zu, Schafe und Hühner laufen gerade und lebendig. Der Ork-Bogenschütze geht beim Schießen seitlich hin und her (schwerer zu treffen). | Gegner, Tiere, Arbeiter |
| 7890ae3 | **Schatten**: die Sonne wandert flüssig statt in Sprüngen, keine Streifen mehr auf den Blättern bei tiefer Sonne. | Welt, Tag/Nacht |
| 7386edf | **Baumkronen schwanken** leicht im Wind (die Schatten schwanken mit). | Wald |
| 7e344c0 | **Abbau-Geräusch passt zum Werkzeug**: mit dem falschen Werkzeug (z. B. Axt auf Stein) klopft es nur dumpf, kein Abbau-Geräusch mehr. | Abbauen |
| f6198bb | **Katapult**: der Stein fliegt oben aus der Schale ab, wenn der Arm hochschnellt (auch bei den Burg-Katapulten). | Bauen, Burgen |
| e3efce0 | **Kanonenrauch**: beim Schuss quillt eine Rauchwolke vorne aus dem Rohr und steigt auf, danach kräuseln kleine Wölkchen nach. | Bauen, Burgen |
| 2391eeb | **Baumenü**: F drücken, Bauplan anklicken, Menü schließt sich und du baust sofort (Hotbar bleibt frei; 1–9 oder Mausrad legt ihn wieder weg). Weiterhin möglich: Bauplan in die Hotbar ziehen, Menü schließen, Ziffer drücken, bauen. | Bauen |
| 616c95f | **Schaf**: läuft wieder gerade, die Beine werden nicht mehr breit gezogen (Modell vor dem Riggen gerade gedreht); Kopf schaut nach vorn. | Tiere |
| 4b2ca86 | **Händlerstand**: der Händler sitzt hinter dem Tresen statt darin; Fass und Säcke neben dem Stand sind weg. | Händler |
| 03f030b | **Gegner flüssiger**: alle Gegner-Modelle haben nur noch 6.000–10.000 statt bis zu 40.000 Dreiecke, damit es in der Nähe vieler Gegner nicht mehr ruckelt. Aussehen und Bewegungen bleiben gleich. | Gegner |
| bfba2dc | **Lagerfeuer und alter Mann**: neues Lagerfeuer (Steinkreis mit Holzstapel) und neuer alter Mann, der auf einem Baumstumpf am Feuer sitzt. | Lager |
| 9b51241 | **Wachturm**: neues Holzturm-Modell. Seine Leiter kann man hochklettern (davor stellen, vorwärts oder Springen drücken) und oben auf die Plattform steigen; die Brüstung hält einen oben. Die Glocke hängt an einem kleinen Galgen. | Bauen |
| a155194 | **Leitern**: die Bau-Leiter und die Ork-Leitern sehen jetzt aus wie die Wachturmleiter. | Bauen, Gegner |
| 48211d8 | **Armbrust**: Armbruststation (auf Mauern) und Armbrustturm haben das neue Armbrust-Modell. | Bauen |
| 9b75164 | **Holzhütte, Ofen, Werkbank**: neue Modelle statt der Klötzchen (Tür und Ofenloch zeigen nach vorn). | Bauen |
| c2528a3 | **HUD wie im Bild**: Pergament oben links (Gold, Tag, Lager), Kompassleiste mit Sanduhr zum Lager, Trank (Hunger) und Wasserflasche (Durst) auf dem Regal mit echtem Füllstand, Lebenskugel mit Runenring (Ring wird dunkel, wenn die Ausdauer sinkt), Hotbar-Felder aus Eisen. Alles aus dem Bild des Spielers ausgeschnitten. | überall |
| 9bbab0e | **Ladebildschirm**: die Schriftrolle mit Karte erscheint beim Starten, Laden und Beitreten, auf den ganzen Bildschirm gestreckt; der goldene Balken füllt sich, danach blendet sie aus. | Start, Laden |
| 7037222 | **HUD aus dem sauberen Bild**: neues Pergament, Kompassleiste, Brotkorb (die Brote sinken in den Korb, wenn der Hunger steigt), blaue Wasserflasche (leert sich mit dem Durst), Lebenskugel mit blauem Runenring für die Ausdauer und größere Hotbar-Felder. | überall |
| 3843ba5 | **Krieger**: schlafen nicht mehr (auch tagsüber wach) und halten ein ausgerüstetes Schwert jetzt in der rechten Hand (dasselbe Schwert-Modell wie der Spieler); beim Hieb schwingt es. | Arbeiter |
| 389816c | **HUD kleiner**: Lebens-/Ausdauerkugel und der Zettel oben links sind etwa ein Viertel kleiner. | überall |
| c53e3b2 | **Lagerfeuer realistischer**: echte Flammenzungen statt eckiger Pixel-Flammen; Funken und Rauch sind weich statt pixelig. | Lager |
| c28046d | **Kanonenschuss**: keine Pixel-Funken mehr, nur noch (weicher) Rauch. | Verteidigung |
