extends SceneTree

const DETECTEUR = preload("res://jeu/tir_auto.gd")
const RECEPTEUR = preload("res://jeu/capteur.gd")
var echecs := 0
var tirs: Array[Vector2] = []


func verifier(nom: String, condition: bool) -> void:
	print(("OK   " if condition else "ECHEC ") + nom)
	if not condition:
		echecs += 1


func repos(d, secondes := 0.5) -> void:
	for i in range(roundi(secondes * 100)):
		d.mesurer(Vector3.ZERO, Vector3(0, 0, 1), 0.01, true)


func creer():
	var d = DETECTEUR.new()
	d.frappe.connect(func(force, yaw): tirs.append(Vector2(force, yaw)))
	repos(d)
	return d


func swing(d, vitesse: float, fuite := 0.0) -> void:
	for i in range(20):
		d.mesurer(Vector3(-60, fuite, 0), Vector3(0, 0, 1), 0.01, true)
	for i in range(30):
		d.mesurer(Vector3(vitesse, fuite, 0), Vector3(0, 0, 1), 0.01, true)


func _initialize() -> void:
	var lent = creer()
	var fixe := true
	for vitesse in [4.0, 6.0, 8.0, 10.0]:
		lent.mesurer(Vector3(-vitesse, 3, 0), Vector3(0, 0, 1), 0.015, true)
		fixe = fixe and is_zero_approx(lent.yaw)
	verifier("petit recul sous le seuil ne deplace pas la visee", fixe and tirs.is_empty() and lent.etat == DETECTEUR.VISE)
	lent.mesurer(Vector3(-4, 40, 0), Vector3(0, 0, 1), 0.01, true)
	verifier("ecart lateral bref ne libere pas la visee", is_zero_approx(lent.yaw))
	for i in range(4):
		lent.mesurer(Vector3(-4, 40, 0), Vector3(0, 0, 1), 0.01, true)
	verifier("visee dominante confirmee libere le gel", lent.yaw > 0 and not lent.verrouille())
	var parasite = creer()
	for g in [Vector3(-26, -15, 0), Vector3(-32, -3, 0), Vector3(-39, -19, 0), Vector3(-48, -69, 0), Vector3(-51, -79, 0), Vector3(-64, -64, 0), Vector3(-70, -38, 0)]:
		parasite.mesurer(g, Vector3(0, 0, 1), 0.015, true)
	verifier("rotation parasite du relevé ne deplace pas la visee", is_zero_approx(parasite.yaw))
	var tolerant = creer()
	for i in range(5):
		tolerant.mesurer(Vector3(-60, 0, 0), Vector3(0, 0, 1), 0.01, true)
	for i in range(15):
		tolerant.mesurer(Vector3(-60, 90, 0), Vector3(0, 0, 1), 0.01, true)
	for i in range(20):
		tolerant.mesurer(Vector3(100, 110, 0), Vector3(0, 0, 1), 0.01, true)
	verifier("coup imparfait tolere sans devier la direction", tirs.size() == 1 and is_zero_approx(tirs[0].y))
	tirs.clear()
	var debut = creer()
	var immobile := true
	for i in range(20):
		debut.mesurer(Vector3(-60, 10, 0), Vector3(0, 0, 1), 0.01, true)
		immobile = immobile and is_zero_approx(debut.yaw) and debut.verrouille()
	verifier("visee figee des le premier echantillon du recul", immobile)
	var d = creer()
	for i in range(100):
		d.mesurer(Vector3(0, 40, 0), Vector3(0, 0, 1), 0.01, true)
	verifier("visee seule sans tir", tirs.is_empty() and is_equal_approx(d.yaw, 40.0))
	var avant: float = d.yaw
	swing(d, 100, 10)
	verifier("un petit coup sans bouton", tirs.size() == 1)
	verifier("direction figee pendant recul, retour et fin", is_equal_approx(d.yaw, avant) and is_equal_approx(tirs[0].y, avant))
	var petit: float = tirs[0].x
	repos(d)
	swing(d, 300)
	verifier("grand coup plus puissant, pas de double tir", tirs.size() == 2 and tirs[1].x > petit)
	tirs.clear()
	d = creer()
	for i in range(20):
		d.mesurer(Vector3(-60, 0, 0), Vector3(0, 0, 1), 0.01, true)
	repos(d, 3)
	verifier("recul seul annule", tirs.is_empty() and d.etat == DETECTEUR.VISE)
	d = creer()
	for i in range(20):
		d.mesurer(Vector3(-60, 0, 0), Vector3(0, 0, 1), 0.01, true)
	for i in range(100):
		d.mesurer(Vector3(0, 200, 0), Vector3(0, 0, 1), 0.01, true)
	for i in range(30):
		d.mesurer(Vector3(300, 0, 0), Vector3(0, 0, 1), 0.01, true)
	verifier("geste hors axe et rebond ignores", tirs.is_empty())
	d = creer()
	for i in range(20):
		d.mesurer(Vector3(-60, 0, 0), Vector3(0, 0, 1), 0.01, true)
	d.mesurer(Vector3(300, 0, 0), Vector3(0, 0, 1), 0.2, true)
	verifier("trou annule le geste sans procedure a refaire", d.etat == DETECTEUR.VISE and tirs.is_empty())
	d = creer()
	d.mesurer(Vector3.ZERO, Vector3(0, 0, 1), 0.01, false)
	swing(d, 300)
	verifier("geste suivant disponible sans repos force", tirs.size() == 1)
	tirs.clear()

	d = creer()
	for i in range(100):
		d.mesurer(Vector3(0, 1, 0), Vector3(0, 0, 1), 0.01, true)
	verifier("visee lente sans zone morte ni recalibration", absf(d.yaw - 1.0) < 0.001 and d.biais.length() < 0.001)
	d.suspendre()
	var reprise: float = d.yaw
	for i in range(20):
		d.mesurer(Vector3(0, 40, 0), Vector3(0, 0, 1), 0.01, true)
	verifier("visee immediate apres perte reseau", d.yaw > reprise + 7.9)
	d = creer()
	d.mesurer(Vector3(-100, 0, 0), Vector3(0, 0, 1), 0.01, true)
	d.mesurer(Vector3(0, 40, 0), Vector3(0, 0, 1), 0.01, true)
	verifier("pointe isolee ne bloque pas la visee", not d.verrouille() and d.yaw > 0)
	var automatique = DETECTEUR.new()
	for i in range(100):
		automatique.mesurer(Vector3(-0.3, 0.2, 1.0), Vector3(0, 0, 1), 0.01, true)
	verifier("zero automatique sans etapes", automatique.etat == DETECTEUR.VISE and automatique.biais.distance_to(Vector3(-0.3, 0.2, 1.0)) < 0.001)
	automatique.commencer()
	repos(automatique)
	verifier("C ne lance aucune procedure guidee", automatique.etat == DETECTEUR.VISE)
	var c = RECEPTEUR.new()
	var liaison = DETECTEUR.new()
	liaison.biais = Vector3(0, 0, 1)
	c.rupture.connect(liaison.interrompre)
	c.pause_mesures.connect(liaison.suspendre)
	var lectures: Array[float] = []
	c.mesure.connect(func(_g, _a, dt): lectures.append(dt))
	var paquet := "0;0;0;0;0;0;0;90;0;0;0;0;0;1;1000;0;1234567890abcdef".split(";")
	c.lire_mesure(paquet, "127.0.0.1")
	paquet[14] = "1010"
	paquet[15] = "1"
	c.lire_mesure(paquet, "127.0.0.1")
	c.lire_mesure(paquet, "127.0.0.1")
	paquet[15] = "0"
	c.lire_mesure(paquet, "127.0.0.1")
	verifier("doublon et paquet ancien ignores", lectures.size() == 1)
	paquet[15] = "2"
	paquet[14] = "1020"
	paquet[8] = "nan"
	c.lire_mesure(paquet, "127.0.0.1")
	verifier("valeur non finie ignoree", lectures.size() == 1)
	paquet[8] = "0"
	paquet[14] = "1200"
	paquet[15] = "3"
	c.lire_mesure(paquet, "127.0.0.1")
	verifier("trou reseau non integre", lectures.size() == 1)
	verifier("trou reseau conserve le zero", liaison.biais == Vector3(0, 0, 1) and liaison.etat == DETECTEUR.VISE)
	paquet[16] = "fedcba0987654321"
	paquet[14] = "0"
	paquet[15] = "0"
	c.lire_mesure(paquet, "127.0.0.1")
	verifier("redemarrage remet le zero automatiquement", liaison.biais == Vector3.ZERO and liaison.etat == DETECTEUR.VISE)
	paquet[16] = "1234567890abcdef"
	paquet[14] = "1300"
	paquet[15] = "4"
	c.lire_mesure(paquet, "127.0.0.1")
	verifier("ancien demarrage ignore", lectures.size() == 1)
	c.free()
	c = RECEPTEUR.new()
	var mesures: Array[float] = []
	var pauses: Array[int] = []
	c.mesure.connect(func(_g, _a, dt): mesures.append(dt))
	c.pause_mesures.connect(func(): pauses.append(1))
	var lignes := PackedStringArray()
	for i in range(12):
		lignes.append("0;0;0;0;0;0;0;90;0;0;0;0;0;1;%d;%d;1234567890abcdef" % [1000 + i * 15, i])
	c.lire_paquet(lignes[0], "127.0.0.1")
	c.lire_paquet("\n".join(lignes.slice(0, 8)), "127.0.0.1")
	c.lire_paquet("\n".join(lignes.slice(4, 12)), "127.0.0.1")
	verifier("rafale perdue recuperee sans trou ni doublon", mesures.size() == 11 and pauses.size() == 1)
	c.free()
	c = RECEPTEUR.new()
	var anciennes: Array[float] = []
	c.mesure.connect(func(_g, _a, dt): anciennes.append(dt))
	c.lire_paquet("\n".join(lignes.slice(0, 8)), "127.0.0.1")
	verifier("connexion ignore les gestes de l'historique", anciennes.is_empty() and c._sequence == 7)
	c.free()
	quit(1 if echecs else 0)
