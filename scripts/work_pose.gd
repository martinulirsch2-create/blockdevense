extends SkeletonModifier3D
## Arbeitsbewegung der Arbeiter (das Modell hat nur Stehen und Gehen). Läuft nach der Animation.
## Zwei Arten:
##  - act/phase: ganze Bewegungen aus Schlüsselbildern (Axtschlag, Spitzhacke, Hacken, Sägen ...).
##    Die Füße bleiben stehen, Knie und Arme werden auf ihre Ziele gerechnet, beide Hände am Stiel.
##    phase läuft 0..1; bei 0 ist gerade der Treffer.
##  - swing/aim/wave: einfache Armbewegungen (Kampfhieb, Schießen, Winken). swing: 0 = Ruhe,
##    1 = ausgeholt, negativ = durchgeschlagen.

var swing := 0.0
var bend := 0.0   # Oberkörper nach vorn beugen (Hacken, Ernten)
var aim := 0.0    # Schütze: beide Arme nach vorn (Bogen halten / Geschütz greifen)
var draw := 0.0   # Schütze: rechte Hand zieht die Sehne zurück bzw. kurbelt
var wave := 0.0   # Winken: linker Arm hoch, Unterarm schwingt (0 = aus, 1 = voll)
var look := 0.0    # Blick nach oben (+) oder unten (-), Bogenmaß: der Kopf geht mit
var upper := false # nur Oberkörper: die Beine laufen weiter
var fade := 4.0    # so schnell blendet die Arbeitshaltung ein (je Sekunde)
var act := ""        # Name der Arbeit aus ACTS, "" = keine
var phase := 0.0
var tool: Node3D     # Werkzeughalter an der rechten Hand (wird während der Arbeit in den Griff gedreht)
var bow: Node3D      # Bogen an der linken Hand (steht beim Schießen senkrecht, Pfeil nach vorn)
var _bow_rest := Transform3D()
var _ids := {}
var _w := 0.0        # wie weit die Arbeitshaltung eingeblendet ist
var _cur := ""       # zuletzt gezeigte Arbeit (beim Ausblenden weiter gebraucht)
var _r := {}         # Ruhehaltung des Skeletts
var _tool_rest := Transform3D()

## Schlüsselbilder: [Phase, {...}], Phase 1 = wieder Bild 0. Alles im Modellraum (vorn +Z, oben +Y, links +X).
##  hip: Becken verschieben (Beinlängen), hips/chest/head: Drehung in Grad [vor, nach links, zur Seite]
##  rh: rechte Faust ab Schultermitte (Armlängen)
##  tool: Stielrichtung [nach rechts geschwenkt, nach oben, Drehung um den Stiel] in Grad;
##        Drehung 0 = Schneide zeigt waagerecht in Schlagrichtung, -90 = nach unten/vorn
##  lh: linke Faust ab Schultermitte; fehlt sie, greift die linke Hand den Stiel bei "grip" (Meter ab der rechten)
##  ease: Art des Übergangs zum nächsten Bild: "in" = beschleunigt (Schlag), "out" = bremst, sonst weich
## feet: Füße [links, rechts] nach vorn (Beinlängen), wide: breiter Stand
const ACTS := {
	# (Drehung 180: im Axtmodell liegt die Schneide auf der anderen Seite als bei Hacke und Pickel)
	# Holzfäller: Axt steckt, kurz herausziehen, in die Knie, waagerecht weit nach hinten ausholen, zuschlagen
	"chop": {"feet": [0.16, -0.14], "wide": 0.09, "grip": -0.2, "slide": 0.2, "keys": [
		[0.0, {"hip": Vector3(0.02, -0.1, 0.12), "hips": [3, 10, 0], "chest": [9, 18, 0], "head": [2, -14, 0], "rh": Vector3(-0.12, -0.5, 0.9), "tool": [8, -2, 180], "ease": "out"}],
		[0.1, {"hip": Vector3(0.02, -0.11, 0.12), "hips": [3, 11, 0], "chest": [10, 20, 0], "head": [2, -14, 0], "rh": Vector3(-0.12, -0.5, 0.9), "tool": [8, -2, 180]}],
		[0.16, {"hip": Vector3(0.0, -0.08, 0.0), "hips": [1, 6, 0], "chest": [4, 10, 0], "head": [4, -10, 0], "rh": Vector3(-0.16, -0.46, 0.74), "tool": [10, 7, 180]}],
		[0.24, {"hip": Vector3(-0.02, -0.07, -0.05), "hips": [-1, 0, 0], "chest": [0, 0, 0], "head": [4, 0, 0], "rh": Vector3(-0.26, -0.5, 0.56), "tool": [22, 0, 180]}],
		[0.46, {"hip": Vector3(-0.07, -0.2, -0.07), "hips": [3, -18, 0], "chest": [6, -30, 0], "head": [0, 42, 0], "rh": Vector3(-0.78, -0.46, 0.12), "tool": [112, 0, 180]}],
		[0.66, {"hip": Vector3(-0.08, -0.24, -0.09), "hips": [4, -24, 0], "chest": [7, -42, 0], "head": [0, 58, 0], "rh": Vector3(-0.9, -0.42, -0.1), "tool": [142, 3, 180]}],
		[0.76, {"hip": Vector3(-0.08, -0.25, -0.09), "hips": [4, -25, 0], "chest": [7, -44, 0], "head": [0, 60, 0], "rh": Vector3(-0.9, -0.42, -0.14), "tool": [148, 3, 180], "ease": "in"}],
		[0.9, {"hip": Vector3(0.0, -0.17, 0.0), "hips": [4, -2, 0], "chest": [8, -8, 0], "head": [1, 8, 0], "rh": Vector3(-0.62, -0.47, 0.6), "tool": [72, 0, 180], "ease": "lin"}]]},
	# Steinhauer: Spitzhacke über die Schulter heben, strecken, von oben in den Stein
	"mine": {"feet": [0.14, -0.14], "wide": 0.09, "grip": -0.2, "slide": 0.18, "keys": [
		[0.0, {"hip": Vector3(0, -0.2, 0.1), "hips": [14, 0, 0], "chest": [24, 0, 0], "head": [-14, 0, 0], "rh": Vector3(-0.1, -0.56, 0.82), "tool": [0, -20, -90], "ease": "out"}],
		[0.1, {"hip": Vector3(0, -0.21, 0.1), "hips": [15, 0, 0], "chest": [25, 0, 0], "head": [-14, 0, 0], "rh": Vector3(-0.1, -0.57, 0.82), "tool": [0, -22, -90]}],
		[0.2, {"hip": Vector3(0, -0.15, -0.06), "hips": [9, -3, 0], "chest": [14, -4, 0], "head": [-8, 3, 0], "rh": Vector3(-0.16, -0.5, 0.62), "tool": [4, 0, -90]}],
		[0.45, {"hip": Vector3(-0.02, -0.05, -0.05), "hips": [0, -10, 0], "chest": [-2, -16, 0], "head": [0, 20, 0], "rh": Vector3(-0.4, 0.14, 0.5), "tool": [14, 80, -90]}],
		[0.64, {"hip": Vector3(-0.02, -0.02, -0.04), "hips": [-5, -12, 0], "chest": [-12, -20, 0], "head": [10, 26, 0], "rh": Vector3(-0.42, 0.62, 0.14), "tool": [14, 132, -90]}],
		[0.76, {"hip": Vector3(-0.02, -0.02, -0.04), "hips": [-6, -12, 0], "chest": [-14, -20, 0], "head": [12, 26, 0], "rh": Vector3(-0.42, 0.64, 0.1), "tool": [14, 138, -90], "ease": "in"}],
		[0.9, {"hip": Vector3(0, -0.1, 0.0), "hips": [6, -4, 0], "chest": [8, -6, 0], "head": [-4, 8, 0], "rh": Vector3(-0.22, 0.2, 0.72), "tool": [4, 48, -90], "ease": "lin"}]]},
	# Bauer mit der Hacke: anheben, einschlagen, Erde heranziehen
	"hoe": {"feet": [0.18, -0.12], "wide": 0.06, "grip": -0.26, "slide": 0.06, "keys": [
		[0.0, {"hip": Vector3(0, -0.12, 0.0), "hips": [12, 4, 0], "chest": [22, 6, 0], "head": [-6, -6, 0], "rh": Vector3(-0.1, -0.72, 0.7), "tool": [0, -48, -90]}],
		[0.3, {"hip": Vector3(0, -0.16, -0.08), "hips": [14, -4, 0], "chest": [24, -8, 0], "head": [-6, 6, 0], "rh": Vector3(-0.16, -0.76, 0.42), "tool": [0, -54, -90]}],
		[0.62, {"hip": Vector3(0, -0.05, -0.03), "hips": [4, -8, 0], "chest": [4, -12, 0], "head": [2, 14, 0], "rh": Vector3(-0.3, -0.12, 0.6), "tool": [8, 50, -90]}],
		[0.74, {"hip": Vector3(0, -0.05, -0.03), "hips": [4, -8, 0], "chest": [3, -12, 0], "head": [2, 14, 0], "rh": Vector3(-0.3, -0.08, 0.58), "tool": [8, 56, -90], "ease": "in"}]]},
	# Ernten: tief in die Knie, mit links greifen und pflücken
	"pick": {"feet": [0.2, -0.16], "wide": 0.06, "keys": [
		[0.0, {"hip": Vector3(0, -0.4, -0.06), "hips": [26, 6, 0], "chest": [30, -8, 0], "head": [-22, 4, 0], "rh": Vector3(-0.42, -0.8, 0.3), "lh": Vector3(0.1, -0.86, 0.62), "tool": [60, -30, 0]}],
		[0.2, {"hip": Vector3(0, -0.4, -0.06), "hips": [26, 6, 0], "chest": [32, -10, 0], "head": [-22, 4, 0], "rh": Vector3(-0.42, -0.8, 0.3), "lh": Vector3(0.06, -0.92, 0.6), "tool": [60, -30, 0]}],
		[0.5, {"hip": Vector3(0, -0.36, -0.08), "hips": [20, 0, 0], "chest": [18, 12, 0], "head": [-14, 4, 0], "rh": Vector3(-0.42, -0.78, 0.3), "lh": Vector3(0.46, -0.62, 0.34), "tool": [60, -26, 0]}],
		[0.72, {"hip": Vector3(0, -0.38, -0.07), "hips": [22, 2, 0], "chest": [22, 4, 0], "head": [-16, 2, 0], "rh": Vector3(-0.42, -0.8, 0.3), "lh": Vector3(0.36, -0.6, 0.56), "tool": [60, -28, 0]}]]},
	# Säen: Samen im Bogen auswerfen
	"sow": {"feet": [0.14, -0.1], "wide": 0.04, "keys": [
		[0.0, {"hip": Vector3(0, -0.06, 0.02), "hips": [4, 4, 0], "chest": [12, 22, 0], "head": [8, -10, 0], "rh": Vector3(-0.36, -0.78, 0.2), "lh": Vector3(0.62, -0.46, 0.62), "tool": [50, -40, 0]}],
		[0.4, {"hip": Vector3(0, -0.04, 0), "hips": [2, -2, 0], "chest": [8, -8, 0], "head": [10, 6, 0], "rh": Vector3(-0.36, -0.78, 0.2), "lh": Vector3(0.14, -0.66, 0.3), "tool": [50, -40, 0]}],
		[0.65, {"hip": Vector3(0, -0.04, 0), "hips": [2, -4, 0], "chest": [8, -14, 0], "head": [10, 8, 0], "rh": Vector3(-0.36, -0.78, 0.2), "lh": Vector3(0.04, -0.56, 0.36), "tool": [50, -40, 0], "ease": "in"}]]},
	# Angler: Rute mit beiden Händen, leichtes Wippen, zum Schluss ein Ruck
	"angle": {"feet": [0.12, -0.12], "wide": 0.06, "grip": -0.2, "keys": [
		[0.0, {"hip": Vector3(0, -0.06, -0.05), "hips": [-3, 0, 0], "chest": [-8, 0, 0], "head": [10, 0, 0], "rh": Vector3(-0.14, -0.42, 0.5), "tool": [0, 92, -90]}],
		[0.1, {"hip": Vector3(0, -0.04, 0), "hips": [2, 0, 0], "chest": [6, 0, 0], "head": [8, 0, 0], "rh": Vector3(-0.14, -0.56, 0.6), "tool": [0, 60, -90]}],
		[0.35, {"hip": Vector3(0, -0.04, 0), "hips": [2, 0, 0], "chest": [7, 2, 0], "head": [8, -2, 0], "rh": Vector3(-0.14, -0.58, 0.6), "tool": [2, 63, -90]}],
		[0.6, {"hip": Vector3(0, -0.04, 0), "hips": [2, 0, 0], "chest": [6, -2, 0], "head": [8, 2, 0], "rh": Vector3(-0.14, -0.57, 0.6), "tool": [-2, 59, -90]}],
		[0.9, {"hip": Vector3(0, -0.05, 0.02), "hips": [3, 0, 0], "chest": [9, 0, 0], "head": [8, 0, 0], "rh": Vector3(-0.14, -0.6, 0.62), "tool": [0, 56, -90], "ease": "in"}]]},
	# Koch: im Topf rühren
	"stir": {"feet": [0.08, -0.08], "wide": 0.05, "keys": [
		[0.0, {"hip": Vector3(0, -0.03, 0), "hips": [3, 2, 0], "chest": [12, 4, 0], "head": [10, -2, 0], "rh": Vector3(-0.1, -0.36, 0.72), "lh": Vector3(0.4, -0.5, 0.56), "tool": [0, -62, -90]}],
		[0.25, {"hip": Vector3(0, -0.03, 0.01), "hips": [4, 0, 0], "chest": [14, 0, 0], "head": [10, 0, 0], "rh": Vector3(-0.24, -0.38, 0.84), "lh": Vector3(0.4, -0.5, 0.56), "tool": [0, -70, -90]}],
		[0.5, {"hip": Vector3(0, -0.03, 0), "hips": [3, -2, 0], "chest": [12, -5, 0], "head": [10, 3, 0], "rh": Vector3(-0.36, -0.36, 0.7), "lh": Vector3(0.4, -0.5, 0.56), "tool": [0, -62, -90]}],
		[0.75, {"hip": Vector3(0, -0.03, -0.01), "hips": [2, 0, 0], "chest": [10, 0, 0], "head": [10, 0, 0], "rh": Vector3(-0.22, -0.34, 0.56), "lh": Vector3(0.4, -0.5, 0.56), "tool": [0, -54, -90]}]]},
	# Pechsammler: Eimer tief eintauchen und hochheben
	"scoop": {"feet": [0.2, -0.14], "wide": 0.08, "keys": [
		[0.0, {"hip": Vector3(0, -0.08, -0.04), "hips": [2, 0, 0], "chest": [4, 0, 0], "head": [10, 0, 0], "rh": Vector3(-0.14, -0.6, 0.46), "lh": Vector3(0.14, -0.6, 0.46), "tool": [0, 90, -90]}],
		[0.45, {"hip": Vector3(0, -0.38, -0.08), "hips": [26, 0, 0], "chest": [30, 0, 0], "head": [-18, 0, 0], "rh": Vector3(-0.12, -0.84, 0.66), "lh": Vector3(0.2, -0.7, 0.4), "tool": [0, 40, -90]}],
		[0.65, {"hip": Vector3(0, -0.38, -0.08), "hips": [26, 0, 0], "chest": [32, 0, 0], "head": [-18, 0, 0], "rh": Vector3(-0.12, -0.88, 0.6), "lh": Vector3(0.2, -0.7, 0.4), "tool": [0, 80, -90]}]]},
	# Hämmern am Werkstück (Steinmetz, Gießer)
	"hammer": {"feet": [0.12, -0.1], "wide": 0.06, "keys": [
		[0.0, {"hip": Vector3(0, -0.05, 0.02), "hips": [4, 4, 0], "chest": [16, 10, 0], "head": [8, -8, 0], "rh": Vector3(-0.12, -0.44, 0.66), "lh": Vector3(0.22, -0.5, 0.62), "tool": [-20, -8, -90], "ease": "out"}],
		[0.2, {"hip": Vector3(0, -0.05, 0.02), "hips": [4, 3, 0], "chest": [15, 8, 0], "head": [8, -6, 0], "rh": Vector3(-0.14, -0.38, 0.64), "lh": Vector3(0.22, -0.5, 0.62), "tool": [-16, 4, -90]}],
		[0.6, {"hip": Vector3(0, -0.03, 0), "hips": [2, -4, 0], "chest": [8, -10, 0], "head": [12, 10, 0], "rh": Vector3(-0.42, 0.06, 0.48), "lh": Vector3(0.22, -0.5, 0.62), "tool": [4, 84, -90]}],
		[0.72, {"hip": Vector3(0, -0.03, 0), "hips": [2, -4, 0], "chest": [7, -11, 0], "head": [12, 10, 0], "rh": Vector3(-0.42, 0.1, 0.46), "lh": Vector3(0.22, -0.5, 0.62), "tool": [4, 92, -90], "ease": "in"}]]},
	# Sägen: Säge vor und zurück, linke Hand hält das Holz
	"saw": {"feet": [0.2, -0.16], "wide": 0.06, "keys": [
		[0.0, {"hip": Vector3(0, -0.08, 0.05), "hips": [6, 6, 0], "chest": [24, 14, 0], "head": [2, -14, 0], "rh": Vector3(-0.22, -0.46, 0.84), "lh": Vector3(0.26, -0.5, 0.62), "tool": [0, -14, -90]}],
		[0.5, {"hip": Vector3(0, -0.06, -0.04), "hips": [4, -6, 0], "chest": [18, -12, 0], "head": [6, 12, 0], "rh": Vector3(-0.34, -0.42, 0.3), "lh": Vector3(0.26, -0.5, 0.62), "tool": [0, -10, -90]}]]},
	# Bogen: seitlich stehen, linker Arm gestreckt, rechte Hand zieht die Sehne (Phase = wie weit gespannt)
	"shoot": {"feet": [0.2, -0.16], "wide": 0.08, "keys": [
		[0.0, {"hip": Vector3(0, -0.04, 0), "hips": [0, -22, 0], "chest": [0, -24, 0], "head": [2, 44, 0], "rh": Vector3(0.0, -0.03, 0.78), "lh": Vector3(0.0, 0.0, 0.9), "tool": [0, 0, 0], "ease": "lin"}],
		[1.0, {"hip": Vector3(0, -0.05, -0.02), "hips": [0, -26, 0], "chest": [-2, -30, 0], "head": [2, 54, 0], "rh": Vector3(0.0, 0.0, 0.36), "lh": Vector3(0.0, 0.0, 0.9), "tool": [0, 0, 0]}]]},
	# Geschütz: beide Hände an den Griffen, die rechte kurbelt
	"crank": {"feet": [0.14, -0.14], "wide": 0.08, "keys": [
		[0.0, {"hip": Vector3(0, -0.05, 0.02), "hips": [4, 0, 0], "chest": [10, 4, 0], "head": [-4, -2, 0], "rh": Vector3(-0.2, -0.3, 0.82), "lh": Vector3(0.24, -0.34, 0.76), "tool": [0, 0, 0]}],
		[1.0, {"hip": Vector3(0, -0.07, 0.0), "hips": [4, 0, 0], "chest": [14, -6, 0], "head": [-6, 4, 0], "rh": Vector3(-0.24, -0.5, 0.56), "lh": Vector3(0.24, -0.34, 0.76), "tool": [0, 0, 0]}]]},
	# Schnitzen (Pfeilmacher): kleine Züge mit dem Messer vor dem Bauch
	"carve": {"feet": [0.08, -0.08], "wide": 0.05, "keys": [
		[0.0, {"hip": Vector3(0, -0.03, 0), "hips": [2, 0, 0], "chest": [12, 4, 0], "head": [16, -2, 0], "rh": Vector3(0.0, -0.44, 0.66), "lh": Vector3(0.12, -0.52, 0.46), "tool": [-60, 10, -90]}],
		[0.55, {"hip": Vector3(0, -0.03, 0), "hips": [2, 0, 0], "chest": [11, -4, 0], "head": [16, 2, 0], "rh": Vector3(-0.12, -0.46, 0.46), "lh": Vector3(0.12, -0.52, 0.5), "tool": [-60, 10, -90]}]]},
	# Faustkeil: ein Arm holt über die Schulter aus und schlägt die Spitze von oben in den Stein
	"stone": {"feet": [0.14, -0.12], "wide": 0.05, "keys": [
		[0.0, {"hip": Vector3(0, -0.1, 0.06), "hips": [8, 6, 0], "chest": [18, 14, 0], "head": [-8, -12, 0], "rh": Vector3(-0.08, -0.3, 0.84), "lh": Vector3(0.36, -0.72, 0.25), "tool": [0, -25, -90], "ease": "out"}],
		[0.12, {"hip": Vector3(0, -0.1, 0.06), "hips": [8, 6, 0], "chest": [19, 15, 0], "head": [-8, -12, 0], "rh": Vector3(-0.08, -0.33, 0.84), "lh": Vector3(0.36, -0.72, 0.25), "tool": [0, -30, -90]}],
		[0.6, {"hip": Vector3(0, -0.03, -0.03), "hips": [-2, -8, 0], "chest": [-6, -20, 0], "head": [4, 20, 0], "rh": Vector3(-0.4, 0.42, 0.3), "lh": Vector3(0.3, -0.5, 0.4), "tool": [0, 95, -90]}],
		[0.72, {"hip": Vector3(0, -0.03, -0.03), "hips": [-2, -8, 0], "chest": [-7, -21, 0], "head": [4, 20, 0], "rh": Vector3(-0.4, 0.44, 0.26), "lh": Vector3(0.3, -0.5, 0.4), "tool": [0, 100, -90], "ease": "in"}]]},
	# leere Faust stößt vor
	"punch": {"feet": [0.14, -0.12], "wide": 0.05, "keys": [
		[0.0, {"hip": Vector3(0, -0.05, 0.05), "hips": [2, 10, 0], "chest": [6, 24, 0], "head": [0, -26, 0], "rh": Vector3(-0.05, -0.08, 0.96), "lh": Vector3(0.28, -0.3, 0.4), "tool": [0, 0, 0], "ease": "out"}],
		[0.5, {"hip": Vector3(0, -0.04, 0), "hips": [0, -4, 0], "chest": [2, -10, 0], "head": [0, 12, 0], "rh": Vector3(-0.34, -0.34, 0.25), "lh": Vector3(0.2, -0.24, 0.5), "tool": [0, 0, 0]}],
		[0.7, {"hip": Vector3(0, -0.04, 0), "hips": [0, -4, 0], "chest": [2, -12, 0], "head": [0, 14, 0], "rh": Vector3(-0.34, -0.32, 0.2), "lh": Vector3(0.2, -0.24, 0.5), "tool": [0, 0, 0], "ease": "in"}]]},
	# Zauberstab oder Angel: über die Schulter heben, nach vorn stoßen
	# Heilerin: Stab aufrecht vor sich gehoben, freie Hand ausgestreckt, ruhiges Wiegen
	"heal": {"feet": [0.12, -0.1], "wide": 0.05, "keys": [
		[0.0, {"hip": Vector3(0, -0.03, 0.0), "hips": [2, -4, 0], "chest": [4, -8, 0], "head": [2, 8, 0], "rh": Vector3(-0.3, -0.16, 0.62), "lh": Vector3(0.2, -0.24, 0.72), "tool": [0, 74, -90]}],
		[0.5, {"hip": Vector3(0, -0.02, 0.02), "hips": [2, -2, 0], "chest": [2, -4, 0], "head": [2, 6, 0], "rh": Vector3(-0.28, -0.04, 0.66), "lh": Vector3(0.18, -0.12, 0.76), "tool": [0, 68, -90]}]]},
	"cast": {"feet": [0.14, -0.12], "wide": 0.05, "keys": [
		[0.0, {"hip": Vector3(0, -0.06, 0.06), "hips": [4, 8, 0], "chest": [10, 16, 0], "head": [-4, -18, 0], "rh": Vector3(-0.12, -0.02, 0.9), "lh": Vector3(0.42, -0.4, 0.3), "tool": [0, 30, -90], "ease": "out"}],
		[0.5, {"hip": Vector3(0, -0.03, -0.03), "hips": [-2, -6, 0], "chest": [-6, -14, 0], "head": [4, 16, 0], "rh": Vector3(-0.4, 0.22, 0.36), "lh": Vector3(0.34, -0.2, 0.6), "tool": [0, 100, -90]}],
		[0.7, {"hip": Vector3(0, -0.03, -0.03), "hips": [-2, -6, 0], "chest": [-7, -15, 0], "head": [4, 16, 0], "rh": Vector3(-0.4, 0.25, 0.3), "lh": Vector3(0.34, -0.2, 0.6), "tool": [0, 110, -90], "ease": "in"}]]},
	# Stein werfen: weit hinter die Schulter, dann durchziehen
	"throw": {"feet": [0.14, -0.12], "wide": 0.05, "keys": [
		[0.0, {"hip": Vector3(0, -0.08, 0.08), "hips": [6, 12, 0], "chest": [14, 26, 0], "head": [-6, -28, 0], "rh": Vector3(-0.1, 0.16, 0.9), "lh": Vector3(0.4, -0.6, 0.1), "tool": [0, 40, -90], "ease": "out"}],
		[0.25, {"hip": Vector3(0, -0.08, 0.08), "hips": [8, 14, 0], "chest": [20, 30, 0], "head": [-8, -28, 0], "rh": Vector3(0.06, -0.5, 0.7), "lh": Vector3(0.42, -0.62, 0.0), "tool": [0, -30, -90]}],
		[0.6, {"hip": Vector3(0, -0.05, -0.06), "hips": [-4, -14, 0], "chest": [-10, -34, 0], "head": [4, 44, 0], "rh": Vector3(-0.66, 0.34, -0.1), "lh": Vector3(0.2, 0.0, 0.8), "tool": [0, 120, -90]}],
		[0.72, {"hip": Vector3(0, -0.05, -0.06), "hips": [-4, -15, 0], "chest": [-11, -36, 0], "head": [4, 46, 0], "rh": Vector3(-0.66, 0.36, -0.16), "lh": Vector3(0.2, 0.0, 0.8), "tool": [0, 125, -90], "ease": "in"}]]},
	# etwas mit beiden Händen absetzen
	"place": {"feet": [0.14, -0.12], "wide": 0.05, "keys": [
		[0.0, {"hip": Vector3(0, -0.16, 0.05), "hips": [10, 0, 0], "chest": [20, 0, 0], "head": [-8, 0, 0], "rh": Vector3(-0.16, -0.48, 0.78), "lh": Vector3(0.16, -0.48, 0.78), "tool": [0, 0, 0]}],
		[0.5, {"hip": Vector3(0, -0.03, 0), "hips": [0, 0, 0], "chest": [2, 0, 0], "head": [4, 0, 0], "rh": Vector3(-0.18, -0.42, 0.42), "lh": Vector3(0.18, -0.42, 0.42), "tool": [0, 40, 0]}]]},
	# etwas vor der Brust tragen
	"hold": {"feet": [0.12, -0.1], "wide": 0.05, "keys": [
		[0.0, {"hip": Vector3(0, -0.02, 0), "hips": [0, 0, 0], "chest": [-4, 0, 0], "head": [6, 0, 0], "rh": Vector3(-0.3, -0.62, 0.62), "lh": Vector3(0.3, -0.62, 0.62), "tool": [0, 0, 0]}],
		[0.5, {"hip": Vector3(0, -0.02, 0), "hips": [0, 0, 0], "chest": [-4, 0, 0], "head": [6, 0, 0], "rh": Vector3(-0.3, -0.62, 0.62), "lh": Vector3(0.3, -0.62, 0.62), "tool": [0, 0, 0]}]]},
	# Hand zum Mund
	"eat": {"feet": [0.14, -0.12], "wide": 0.05, "keys": [
		[0.0, {"hip": Vector3(0, -0.02, 0), "hips": [0, 0, 0], "chest": [0, 0, 0], "head": [-8, 0, 0], "rh": Vector3(-0.05, 0.16, 0.36), "lh": Vector3(0.36, -0.72, 0.25), "tool": [60, 40, 0]}],
		[0.5, {"hip": Vector3(0, -0.02, 0), "hips": [0, 0, 0], "chest": [4, 0, 0], "head": [8, 0, 0], "rh": Vector3(-0.24, -0.4, 0.45), "lh": Vector3(0.36, -0.72, 0.25), "tool": [40, 10, 0]}]]},
	# Trinken: tief hinunterbeugen, mit beiden Händen Wasser schöpfen, zum Mund führen
	"drink": {"feet": [0.2, -0.16], "wide": 0.08, "keys": [
		[0.0, {"hip": Vector3(0, -0.42, -0.1), "hips": [28, 0, 0], "chest": [34, 0, 0], "head": [-16, 0, 0], "rh": Vector3(-0.07, -0.9, 0.62), "lh": Vector3(0.07, -0.9, 0.62), "tool": [30, 10, 0]}],
		[0.15, {"hip": Vector3(0, -0.43, -0.1), "hips": [28, 0, 0], "chest": [35, 0, 0], "head": [-16, 0, 0], "rh": Vector3(-0.05, -0.9, 0.68), "lh": Vector3(0.05, -0.9, 0.68), "tool": [30, 20, 0]}],
		[0.45, {"hip": Vector3(0, -0.36, -0.08), "hips": [20, 0, 0], "chest": [20, 0, 0], "head": [8, 0, 0], "rh": Vector3(-0.07, 0.08, 0.42), "lh": Vector3(0.07, 0.08, 0.42), "tool": [30, 45, 0]}],
		[0.7, {"hip": Vector3(0, -0.34, -0.08), "hips": [18, 0, 0], "chest": [14, 0, 0], "head": [-16, 0, 0], "rh": Vector3(-0.07, 0.14, 0.38), "lh": Vector3(0.07, 0.14, 0.38), "tool": [30, 60, 0]}]]},
	# Eimer eintauchen und hochheben
	"dip": {"feet": [0.14, -0.12], "wide": 0.05, "keys": [
		[0.0, {"hip": Vector3(0, -0.34, -0.06), "hips": [24, 0, 0], "chest": [30, 6, 0], "head": [-18, 0, 0], "rh": Vector3(-0.14, -0.72, 0.66), "lh": Vector3(0.3, -0.6, 0.4), "tool": [-90, 0, 180]}],
		[0.5, {"hip": Vector3(0, -0.05, 0), "hips": [2, 0, 0], "chest": [4, 0, 0], "head": [6, 0, 0], "rh": Vector3(-0.3, -0.6, 0.4), "lh": Vector3(0.36, -0.72, 0.25), "tool": [-90, 0, 180]}]]},
	# Eimer anheben und nach vorn auskippen, die linke Hand hilft am Boden
	"pour": {"feet": [0.14, -0.12], "wide": 0.05, "keys": [
		[0.0, {"hip": Vector3(0, -0.06, 0.04), "hips": [4, 0, 0], "chest": [12, 0, 0], "head": [6, 0, 0], "rh": Vector3(-0.12, -0.42, 0.72), "lh": Vector3(0.1, -0.5, 0.45), "tool": [-90, 0, 180]}],
		[0.5, {"hip": Vector3(0, -0.05, 0), "hips": [2, 0, 0], "chest": [4, 0, 0], "head": [6, 0, 0], "rh": Vector3(-0.3, -0.6, 0.4), "lh": Vector3(0.36, -0.72, 0.25), "tool": [-90, 0, 180]}]]},
	# Blocken: Klinge schräg vor dem Körper
	"guard": {"feet": [0.14, -0.12], "wide": 0.05, "keys": [
		[0.0, {"hip": Vector3(0, -0.1, -0.04), "hips": [2, -8, 0], "chest": [6, -10, 0], "head": [-2, 16, 0], "rh": Vector3(-0.24, -0.34, 0.6), "lh": Vector3(0.18, -0.2, 0.55), "tool": [-86, 48, 0]}],
		[0.5, {"hip": Vector3(0, -0.1, -0.04), "hips": [2, -8, 0], "chest": [6, -10, 0], "head": [-2, 16, 0], "rh": Vector3(-0.24, -0.34, 0.6), "lh": Vector3(0.18, -0.2, 0.55), "tool": [-86, 48, 0]}]]},
	# Schaufeln (Köhler): einstechen, heben, nach links werfen
	"shovel": {"feet": [0.18, -0.14], "wide": 0.08, "grip": 0.34, "keys": [
		[0.0, {"hip": Vector3(0, -0.2, 0.04), "hips": [16, -2, 0], "chest": [22, -6, 0], "head": [-8, 4, 0], "rh": Vector3(-0.26, -0.5, 0.36), "tool": [-8, -38, 90], "ease": "out"}],
		[0.18, {"hip": Vector3(0, -0.22, 0.05), "hips": [17, -2, 0], "chest": [23, -6, 0], "head": [-8, 4, 0], "rh": Vector3(-0.26, -0.52, 0.4), "tool": [-8, -34, 90]}],
		[0.42, {"hip": Vector3(0, -0.08, -0.02), "hips": [4, 4, 0], "chest": [8, 8, 0], "head": [2, -6, 0], "rh": Vector3(-0.2, -0.5, 0.3), "tool": [-12, -4, 90]}],
		[0.58, {"hip": Vector3(0, -0.06, 0.0), "hips": [4, 14, 0], "chest": [10, 26, 0], "head": [2, -22, 0], "rh": Vector3(-0.02, -0.44, 0.4), "tool": [-46, 12, 40]}],
		[0.78, {"hip": Vector3(0, -0.1, 0.0), "hips": [8, 0, 0], "chest": [14, 0, 0], "head": [0, 0, 0], "rh": Vector3(-0.24, -0.44, 0.22), "tool": [-8, -20, 90], "ease": "in"}]]},
}


var ride := false      # sitzt im Sattel: Beine gespreizt und angewinkelt, was die Arme auch tun


func _process_modification_with_delta(delta: float) -> void:
	_work(delta)
	var sk := get_skeleton()
	if not ride or sk == null:
		return
	if _r.is_empty():
		_rest_data(sk)
	var b: Dictionary = _r.b
	var g: Dictionary = _r.g
	for sd in ["L", "R"]:
		var sx := 1.0 if sd == "L" else -1.0
		var root: Vector3 = sk.get_bone_global_pose(b["th." + sd]).origin
		var l := _limb("th." + sd, "sh." + sd, "fo." + sd, root, root + Vector3(0.42 * sx, -0.62, 0.2) * _r.leg, Vector3(0.75 * sx, 0.1, 1), false)
		var th: Basis = l[0] * g["th." + sd].basis
		var knee: Vector3 = root + l[0] * (g["sh." + sd].origin - g["th." + sd].origin)
		sk.set_bone_global_pose(b["th." + sd], Transform3D(th, root))
		sk.set_bone_global_pose(b["sh." + sd], Transform3D(l[1] * g["sh." + sd].basis, knee))
		sk.set_bone_global_pose(b["fo." + sd], Transform3D(Basis(Vector3.UP, 0.3 * sx) * g["fo." + sd].basis, l[2]))


func _work(delta: float) -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	var todo := act
	if todo == "" and aim > 0.3:   # Schütze: Bogen oder Geschütz
		todo = "shoot" if bow and bow.visible else "crank"
	var on := todo != "" and ACTS.has(todo)
	if on and todo != _cur and _w > 0.0:   # andere Arbeit: erst die alte ausblenden
		on = false
	elif on:
		_cur = todo
	_w = move_toward(_w, 1.0 if on else 0.0, delta * fade)
	if _w > 0.0:
		_act_pose(sk, ACTS[_cur], smoothstep(0.0, 1.0, _w))
	elif _cur != "":
		_cur = ""
		if tool and is_instance_valid(tool):
			tool.transform = _tool_rest
		if bow:
			bow.transform = _bow_rest
			_flex(0.0)
	if absf(look) > 0.02:
		if not _ids.has("head"):
			_ids["head"] = sk.find_bone("head")
			_ids["neck"] = sk.find_bone("neck")
		_turn(sk, "neck", Vector3.RIGHT, -look * 0.35)
		_turn(sk, "head", Vector3.RIGHT, -look * 0.35)
	if _w > 0.5 or (absf(swing) < 0.01 and bend < 0.01 and wave < 0.01):
		return
	if not _ids.has("spine03"):
		for b in ["upperarm01.R", "lowerarm01.R", "spine03", "upperarm01.L", "lowerarm01.L"]:
			_ids[b] = sk.find_bone(b)
	if wave > 0.01:
		var t := Time.get_ticks_msec() / 1000.0
		_turn(sk, "upperarm01.L", Vector3.RIGHT, wave * 2.6)
		_turn(sk, "upperarm01.L", Vector3.FORWARD, wave * (0.25 + 0.3 * sin(t * 9.0)))
		_turn(sk, "lowerarm01.L", Vector3.RIGHT, wave * 0.5)
	_turn(sk, "upperarm01.R", Vector3.RIGHT, swing * 2.3)
	_turn(sk, "lowerarm01.R", Vector3.RIGHT, maxf(swing, 0.0) * 0.9)
	_turn(sk, "upperarm01.L", Vector3.RIGHT, swing * 0.6)
	_turn(sk, "spine03", Vector3.RIGHT, bend * 0.5 - swing * 0.12)


func _turn(sk: Skeleton3D, bone: String, axis: Vector3, angle: float) -> void:
	var i: int = _ids.get(bone, -1)
	if i < 0:
		return
	sk.set_bone_pose_rotation(i, sk.get_bone_pose_rotation(i) * Quaternion(axis, angle))


# ------------------------------------------------------------------ Ganze Arbeitsbewegungen
const BONES := {"hips": ["hips", "root", "mixamorig_Hips"], "b1": ["back01"], "b2": ["back02"], "chest": ["spine03"], "neck": ["neck"], "head": ["head"],
	"cl.L": ["clavicle.L"], "cl.R": ["clavicle.R"], "up.L": ["upperarm01.L"], "lo.L": ["lowerarm01.L"], "ha.L": ["wrist.L"],
	"up.R": ["upperarm01.R"], "lo.R": ["lowerarm01.R"], "ha.R": ["wrist.R"], "th.L": ["upperleg01.L", "thigh.L", "mixamorig_LeftUpLeg"], "sh.L": ["lowerleg01.L", "shin.L", "mixamorig_LeftLeg"], "fo.L": ["foot.L", "mixamorig_LeftFoot"],
	"th.R": ["upperleg01.R", "thigh.R", "mixamorig_RightUpLeg"], "sh.R": ["lowerleg01.R", "shin.R", "mixamorig_RightLeg"], "fo.R": ["foot.R", "mixamorig_RightFoot"]}
const PALM := 0.08   # Griffstelle vor dem Handgelenk


func _rest_data(sk: Skeleton3D) -> void:
	var b := {}
	for k in BONES:
		for n in BONES[k]:
			var i := sk.find_bone(n)
			if i >= 0:
				b[k] = i
				break
	_r = {"b": b, "g": {}}
	for k in b:
		_r.g[k] = sk.get_bone_global_rest(b[k])
	if b.has("fo.R"):   # auch Orks und Skelette (nur zum Reiten): deren Arme bleiben bei ihrer Bewegung
		_r["leg"] = _r.g["th.R"].origin.distance_to(_r.g["sh.R"].origin) + _r.g["sh.R"].origin.distance_to(_r.g["fo.R"].origin)
	if not b.has("ha.R") or not b.has("fo.R"):
		return
	_r["arm"] = _r.g["up.R"].origin.distance_to(_r.g["lo.R"].origin) + _r.g["lo.R"].origin.distance_to(_r.g["ha.R"].origin) + PALM
	if tool:
		_tool_rest = tool.transform
	if bow:
		_bow_rest = bow.transform


## Biegt den Bogen in der Hand (die Armbrust bleibt gespannt).
var _flex_mi: MeshInstance3D
func _flex(k: float) -> void:
	if not is_instance_valid(_flex_mi) or _flex_mi.is_queued_for_deletion():
		var mi := bow.find_children("*", "MeshInstance3D", true, false).filter(func(m): return m.get_blend_shape_count() > 0)
		_flex_mi = mi[0] if mi else null
	if _flex_mi:
		_flex_mi.set_blend_shape_value(0, k)


static func _eul(a: Array) -> Basis:
	return Basis.from_euler(Vector3(deg_to_rad(a[0]), deg_to_rad(a[1]), deg_to_rad(a[2])), EULER_ORDER_YXZ)


## Bild zur Phase (zwischen den Schlüsselbildern gemischt).
static func _sample(a: Dictionary, ph: float) -> Dictionary:
	var ks: Array = a.keys
	var i := ks.size() - 1
	while i > 0 and ph < ks[i][0]:
		i -= 1
	var k0: Dictionary = ks[i][1]
	var k1: Dictionary = ks[(i + 1) % ks.size()][1]
	var t1: float = ks[i + 1][0] if i + 1 < ks.size() else 1.0
	var t := clampf((ph - ks[i][0]) / maxf(t1 - ks[i][0], 0.001), 0.0, 1.0)
	match k0.get("ease", ""):
		"in": t = t * t
		"out": t = 1.0 - (1.0 - t) * (1.0 - t)
		"lin": pass
		_: t = t * t * (3.0 - 2.0 * t)
	var out := {}
	for k in k0:
		if k == "ease":
			continue
		if k0[k] is Vector3:
			out[k] = k0[k].lerp(k1[k], t)
		else:
			out[k] = [lerpf(k0[k][0], k1[k][0], t), lerpf(k0[k][1], k1[k][1], t), lerpf(k0[k][2], k1[k][2], t)]
	return out


## Werkzeug-Ausrichtung: Y = Stiel zum Kopf hin, Z = Schneide.
static func _tool_basis(a: Array) -> Basis:
	var d := Basis(Vector3.UP, deg_to_rad(-a[0])) * Basis(Vector3.RIGHT, deg_to_rad(-a[1]))
	var dir := d * Vector3.BACK
	var edge := Basis(dir, deg_to_rad(a[2])) * (d * Vector3.RIGHT)
	return Basis(dir.cross(edge), dir, edge)


static func _frame(d: Vector3, h: Vector3) -> Basis:
	var y := d.normalized()
	var z := h.cross(y).normalized()
	return Basis(y.cross(z), y, z)


## Zwei Knochen (Arm oder Bein) auf ein Ziel rechnen. Gibt die beiden Gesamtdrehungen und das Ende zurück.
func _limb(up: String, lo: String, en: String, root: Vector3, goal: Vector3, pole: Vector3, arm: bool) -> Array:
	var g: Dictionary = _r.g
	var r1: Vector3 = g[lo].origin - g[up].origin
	var r2: Vector3 = g[en].origin - g[lo].origin
	var l1 := r1.length()
	var l2 := r2.length()
	var to := goal - root
	var d := clampf(to.length(), absf(l1 - l2) + 0.02, (l1 + l2) * 0.995)
	var dir := to.normalized()
	var side := (pole - dir * pole.dot(dir)).normalized()
	var ca := clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0)
	var mid := root + dir * l1 * ca + side * l1 * sqrt(1.0 - ca * ca)
	var end := root + dir * d
	var d1 := (mid - root).normalized()
	var d2 := (end - mid).normalized()
	var h := dir.cross(side).normalized() * (1.0 if arm else -1.0)   # Scharnier: bei hängendem Arm und Bein zeigt es nach +X
	# Ruhehaltung: Scharnier des hängenden Gliedes auf die Ruherichtung zurückgedreht
	var hang := Basis(Quaternion(r1.normalized(), Vector3(0, -1, 0)))
	var h0 := hang.inverse() * Vector3.RIGHT
	var b1 := _frame(d1, h) * _frame(r1, h0).inverse()
	var b2 := _frame(d2, h) * _frame(r2, h0).inverse()
	return [b1, b2, end]


func _act_pose(sk: Skeleton3D, a: Dictionary, w: float) -> void:
	if _r.is_empty():
		_rest_data(sk)
	if not _r.has("arm"):
		return
	var p := _sample(a, fposmod(phase, 1.0) if act == _cur else clampf(draw, 0.0, 0.999))
	var g: Dictionary = _r.g
	var b: Dictionary = _r.b
	var tot := {}   # Gesamtdrehung je Knochen (gegen die Ruhe, im Modellraum)
	var pos := {}   # Gelenkpunkt
	tot.hips = _eul(p.hips)
	pos.hips = g.hips.origin + p.hip * _r.leg
	var prev := "hips"
	var bend := {"b1": 0.3, "b2": 0.65, "chest": 1.0}
	for k in ["b1", "b2", "chest"]:   # Rumpf biegt sich über alle Wirbel
		if b.has(k):
			tot[k] = tot.hips * Basis.IDENTITY.slerp(_eul(p.chest), bend[k])
			pos[k] = pos[prev] + tot[prev] * (g[k].origin - g[prev].origin)
			prev = k
	var hd: Basis = tot.chest * _eul(p.head)
	prev = "chest"
	if b.has("neck"):
		tot.neck = tot.chest.slerp(hd, 0.45)
		pos.neck = pos.chest + tot.chest * (g.neck.origin - g.chest.origin)
		prev = "neck"
	tot.head = hd
	pos.head = pos[prev] + tot[prev] * (g.head.origin - g[prev].origin)
	for sd in ["L", "R"]:
		if b.has("cl." + sd):
			tot["cl." + sd] = tot.chest
		pos["up." + sd] = pos.chest + tot.chest * (g["up." + sd].origin - g.chest.origin)
		pos["th." + sd] = pos.hips + tot.hips * (g["th." + sd].origin - g.hips.origin)
	# Beine: Füße stehen fest
	for i in 2:
		var sd: String = ["L", "R"][i]
		var sx := 1.0 if i == 0 else -1.0
		var foot: Vector3 = g["fo." + sd].origin + Vector3(sx * a.wide, 0, a.feet[i]) * _r.leg
		var l := _limb("th." + sd, "sh." + sd, "fo." + sd, pos["th." + sd], foot, Vector3(0.25 * sx, 0, 1), false)
		tot["th." + sd] = l[0]
		tot["sh." + sd] = l[1]
		tot["fo." + sd] = Basis(Vector3.UP, deg_to_rad(12.0 * sx))
	# Rechte Hand mit Werkzeug, linke am Stiel oder frei
	var ctr: Vector3 = (pos["up.L"] + pos["up.R"]) * 0.5
	var tb := _tool_basis(p.tool)
	var fist: Vector3 = ctr + p.rh * _r.arm
	var hr := _hand("R", pos["up.R"], fist, tot)
	var lgoal: Vector3 = ctr + p.lh * _r.arm if p.has("lh") else hr + tb.y * a.get("grip", -0.2)
	_hand("L", pos["up.L"], lgoal, tot)
	# in Knochendrehungen umrechnen und einblenden
	for k in tot:
		if upper and k.left(2) in ["th", "sh", "fo"]:
			continue
		var i: int = b[k]
		var par := sk.get_bone_parent(i)
		var pk := ""
		while par >= 0 and pk == "":   # nächster Elternknochen mit eigener Drehung
			for q in b:
				if b[q] == par and tot.has(q):
					pk = q
					break
			if pk == "":
				par = sk.get_bone_parent(par)
		var gb: Basis = g[k].basis.orthonormalized()
		var rel: Basis = (tot[pk] if pk != "" else Basis.IDENTITY).inverse() * tot[k]
		var rest_q := sk.get_bone_rest(i).basis.orthonormalized().get_rotation_quaternion()
		var q1 := (rest_q * Quaternion((gb.inverse() * rel * gb).orthonormalized())).normalized()
		sk.set_bone_pose_rotation(i, sk.get_bone_pose_rotation(i).slerp(q1, w))
	var off: Vector3 = p.hip * _r.leg * (0.2 if upper else 1.0)
	var hp := sk.get_bone_parent(b.hips)
	if hp >= 0:
		off = sk.get_bone_global_rest(hp).basis.orthonormalized().inverse() * off
	sk.set_bone_pose_position(b.hips, sk.get_bone_pose_position(b.hips).lerp(sk.get_bone_rest(b.hips).origin + off, w))
	if tool and is_instance_valid(tool):   # Stiel liegt quer in der Faust; die linke Hand greift weiter unten
		var hand_b: Basis = (tot["ha.R"] * g["ha.R"].basis).orthonormalized()
		var want := (hand_b.inverse() * tb).orthonormalized()
		if _cur == "shoot" and bow:
			var hl: Basis = (tot["ha.L"] * g["ha.L"].basis).orthonormalized()
			bow.transform = Transform3D(hl.inverse().orthonormalized(), Vector3(0, PALM, 0.02))
			_flex(draw * 0.7 * w)   # so weit zieht die rechte Hand die Sehne
		var slide: float = a.get("slide", 0.0)
		var at := Vector3(0, PALM, 0.02) - want.y * slide
		tool.transform = Transform3D(_tool_rest.basis.orthonormalized().slerp(want, w), _tool_rest.origin.lerp(at, w))


## Hand auf das Ziel setzen (Faust, nicht Handgelenk); gibt zurück, wo die Faust wirklich ist.
func _hand(sd: String, root: Vector3, goal: Vector3, tot: Dictionary) -> Vector3:
	var g: Dictionary = _r.g
	var sx := 1.0 if sd == "L" else -1.0
	var hd: Vector3 = (tot.chest * g["ha." + sd].basis.y).normalized()
	var wrist := goal
	var l := []
	for n in 3:   # Handgelenk liegt um die Handlänge davor
		l = _limb("up." + sd, "lo." + sd, "ha." + sd, root, wrist, tot.chest * Vector3(0.55 * sx, -1.0, -0.35), true)
		hd = (l[1] * g["ha." + sd].basis.y).normalized()
		wrist = goal - hd * PALM
	tot["up." + sd] = l[0]
	tot["lo." + sd] = l[1]
	tot["ha." + sd] = l[1]
	return l[2] + hd * PALM
