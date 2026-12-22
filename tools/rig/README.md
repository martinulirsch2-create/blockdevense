# Gewichte der Figuren neu rechnen

1. Arbeitsordner W anlegen: diese Skripte, `old/` mit den Ausgangsmodellen, leere Ordner `try0/` und `try/`.
2. `tests/shot_rigs.tscn` mit `SHOT_DIR=W BD_TAG=_x BD_FIGS="wolf:animal,…"` starten: Bilder und Knochenstellungen (`rigs_x.json`).
3. `python add_bones.py W` (Pfoten für Wolf, Schaf, Hirsch; Füße für den Ork-Schützen) schreibt nach `try0/`.
4. `python rew.py W _x wolf,sheep` schreibt nach `try/`; das Bild `w_NAME.png` zeigt Gewichte und Dehnung.

`spec.py` legt je Figur fest, was starr bleibt (Waffen, Schilde), was getrennt und was neu verteilt wird.
Ausgangsmodelle: Stand vor diesem Umbau in git (62c78bb). worker_lumber, worker_stone und orc bleiben, wie sie sind.
