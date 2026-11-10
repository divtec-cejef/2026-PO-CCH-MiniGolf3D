extends SceneTree

# Verifie que deux clubs sont suivis et qu'un seul pilote :
# godot --headless --path . --script res://outils/test_multi_club.gd

const A := "10.0.0.1"
const B := "10.0.0.2"
var echecs := 0
var mesures := {}
var ruptures := 0


func verifier(nom: String, condition: bool) -> void:
	print(("OK   " if condition else "ECHEC ") + nom)
	if not condition:
		echecs += 1


func ligne(ms: int, seq: int, session: String, batterie: int) -> PackedStringArray:
	return ("0;0;0;0;0;1;0;%d;0;0;0;0;-1;0;%d;%d;%s" % [batterie, ms, seq, session]).split(";")


func envoyer(capteur: Node, ip: String, n: int, session: String, batterie: int) -> void:
	capteur.lire_mesure(ligne(n * 10, n, session, batterie), ip)


func _initialize() -> void:
	# charge a l'execution : typer Capteur ferait echouer la compilation (MonitorBus)
	var capteur: Node = load("res://jeu/capteur.gd").new()
	capteur.mesure.connect(func(_g, _a, _dt): mesures[capteur.club_choisi] = mesures.get(capteur.club_choisi, 0) + 1)
	capteur.rupture.connect(func(): ruptures += 1)
	var sa := "aaaaaaaaaaaaaaaa"
	var sb := "bbbbbbbbbbbbbbbb"

	for n in range(1, 4):
		envoyer(capteur, A, n, sa, 90)
		envoyer(capteur, B, n, sb, 80)
	verifier("deux fiches", capteur.fiches.size() == 2)
	verifier("batterie de chaque club", capteur.fiches[A].batt == 90 and capteur.fiches[B].batt == 80)

	capteur.club_choisi = A
	ruptures = 0
	mesures.clear()
	for n in range(4, 8):
		envoyer(capteur, A, n, sa, 89)
		envoyer(capteur, B, n, sb, 70)
	verifier("le club choisi emet", mesures.get(A, 0) > 0)
	verifier("les autres n'emettent pas", mesures.size() == 1)
	verifier("batterie de B suivie quand meme", capteur.fiches[B].batt == 70)
	verifier("batterie de A suivie", capteur.fiches[A].batt == 89)

	capteur.club_choisi = B
	verifier("changer de club interrompt le geste", ruptures == 1)
	mesures.clear()
	for n in range(8, 12):
		envoyer(capteur, A, n, sa, 88)
		envoyer(capteur, B, n, sb, 69)
	verifier("B pilote", mesures.get(B, 0) > 0 and mesures.size() == 1)

	capteur.club_choisi = A
	mesures.clear()
	for n in range(12, 16):
		envoyer(capteur, A, n, sa, 87)
	verifier("on peut revenir a A", mesures.get(A, 0) > 0)

	var c := "10.0.0.3"
	capteur.lire_salut("club 10.0.0.1 64", c)
	verifier("salut : fiche creee pour un club sans mesure", capteur.fiches.has(c) and capteur.fiches[c].batt == 64)
	verifier("salut : cible sur un autre PC = ailleurs", capteur.fiches[c].cible == "10.0.0.1" and capteur.fiches[c].ailleurs)
	verifier("salut : le club muet ne pilote pas", capteur.club_choisi == A and capteur._adresse == A)
	capteur.lire_salut("club 10.0.0.1 63", A)
	envoyer(capteur, A, 16, sa, 62)
	verifier("une mesure garde la cible de la fiche", capteur.fiches[A].cible == "10.0.0.1" and capteur.fiches[A].batt == 62)
	capteur.lire_salut("club", c)
	verifier("salut sans cible ignore", capteur.fiches[c].cible == "10.0.0.1")

	capteur.free()
	quit(1 if echecs else 0)
