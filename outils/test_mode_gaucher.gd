extends SceneTree

var echecs := 0


func verifier(nom: String, condition: bool) -> void:
	print(("OK   " if condition else "ECHEC ") + nom)
	if not condition:
		echecs += 1


func _initialize() -> void:
	call_deferred("tester")


func tester() -> void:
	var resultats: Array[Vector2] = []
	for gauche in [false, true]:
		for vitesse in [100.0, 300.0]:
			var d := TirAuto.new()
			d.gaucher = gauche
			d.frappe.connect(func(force, yaw): resultats.append(Vector2(force, yaw)))
			for i in range(50):
				d.mesurer(Vector3.ZERO, Vector3(0, -1, 0), 0.01, true)
			for i in range(30):
				d.mesurer(Vector3(0, -40, 0), Vector3(0, -1, 0), 0.01, true)
			verifier("visee identique, gaucher=%s" % gauche, is_equal_approx(d.yaw, 12.0))
			var signe := -1.0 if gauche else 1.0
			for i in range(20):
				d.mesurer(Vector3(60 * signe, -8, 0), Vector3(0, -1, 0), 0.01, true)
			for i in range(30):
				d.mesurer(Vector3(-vitesse * signe, -8, 0), Vector3(0, -1, 0), 0.01, true)
			verifier("direction verrouillee, gaucher=%s" % gauche, is_equal_approx(d.yaw, 12.0))
	verifier("un tir par geste dans les deux modes", resultats.size() == 4)
	if resultats.size() == 4:
		verifier("memes puissances pour gestes symetriques", resultats[0].is_equal_approx(resultats[2]) and resultats[1].is_equal_approx(resultats[3]) and resultats[1].x > resultats[0].x)
	var d := TirAuto.new()
	d.biais = Vector3(1, 2, 0)
	d.yaw = 25.0
	d.choisir_main(true)
	verifier("changement conserve zero et direction, annule le geste", d.biais == Vector3(1, 2, 0) and d.yaw == 25.0 and d.etat == TirAuto.ATTENTE)
	var tirs: Array[int] = []
	d.frappe.connect(func(_f, _y): tirs.append(1))
	for i in range(30):
		d.mesurer(Vector3(-60, 0, 0), Vector3(0, -1, 0), 0.01, true)
	verifier("aucun recul arme juste apres changement", d.etat == TirAuto.ATTENTE and tirs.is_empty())
	for rotation in [PI / 2, PI]:
		var monte := TirAuto.new()
		monte.gaucher = true
		var coups: Array[int] = []
		monte.frappe.connect(func(_f, _y): coups.append(1))
		var a := Vector3(0, -1, 0).rotated(Vector3.FORWARD, rotation)
		for i in range(50):
			monte.mesurer(Vector3.ZERO, a, 0.01, true)
		for i in range(20):
			monte.mesurer(Vector3(-60, 0, 0).rotated(Vector3.FORWARD, rotation), a, 0.01, true)
		for i in range(30):
			monte.mesurer(Vector3(100, 0, 0).rotated(Vector3.FORWARD, rotation), a, 0.01, true)
		verifier("gaucher avec montage tourne de %s" % rotation, coups.size() == 1)
	change_scene_to_file("res://menu/menu.tscn")
	await process_frame
	await process_frame
	var menu = current_scene
	menu.panneau_principal.get_node("BoutonJouer").pressed.emit()
	menu.panneau_jouer.get_node("BoutonParcours1").pressed.emit()
	verifier("choix avant depart", menu.choix_main.visible and not menu.panneau_jouer.visible)
	menu.choix_main.revenir.pressed.emit()
	verifier("retour retrouve les parcours", menu.panneau_jouer.visible and not menu.choix_main.visible)
	menu.panneau_jouer.get_node("BoutonParcours1").pressed.emit()
	menu.choix_main.gauche.pressed.emit()
	await process_frame
	await process_frame
	var jeu = current_scene
	jeu.capteur.set_process(false)
	verifier("bouton Gaucher lance la partie choisie", Partie.gaucher and jeu.geste.gaucher and jeu.index == 0)
	for i in range(90):
		await physics_frame
	for i in range(20):
		jeu._sur_mesure(Vector3(-60, -8, 0), Vector3(0, -1, 0), 0.01)
	for i in range(30):
		jeu._sur_mesure(Vector3(100, -8, 0), Vector3(0, -1, 0), 0.01)
	await physics_frame
	await physics_frame
	verifier("tir gaucher donne une impulsion reelle", jeu.coups == 1 and jeu.balle.linear_velocity.length() > 0.2)
	jeu.geste.annuler()
	jeu.poser_balle(jeu.depart)
	for i in range(90):
		await physics_frame
	jeu.hud.main.pressed.emit()
	verifier("correction du cote en jeu sans coup", not Partie.gaucher and not jeu.geste.gaucher and jeu.coups == 1)
	jeu.hud.main.pressed.emit()
	verifier("correction disponible sans capteur", Partie.gaucher)
	jeu.hud.main.pressed.emit()
	jeu.geste.annuler()
	jeu.balle.linear_velocity = Vector3(2, 0, 0)
	jeu._changer_main()
	verifier("changement refuse balle en mouvement", not Partie.gaucher)
	Partie.gaucher = true
	change_scene_to_file("res://menu/menu.tscn")
	await process_frame
	await process_frame
	verifier("nouveau visiteur sans choix herite", not Partie.gaucher and current_scene.panneau_principal.visible and not current_scene.choix_main.visible)
	menu = current_scene
	menu._sur_jouer()
	menu._lancer(-1)
	Input.action_press("ui_accept")
	menu.choix_main.droite.pressed.emit()
	await process_frame
	await process_frame
	jeu = current_scene
	jeu.capteur.set_process(false)
	for i in range(90):
		await physics_frame
	verifier("validation clavier ne charge pas le premier tir", not jeu.charge and is_zero_approx(jeu.puissance))
	Input.action_release("ui_accept")
	await process_frame
	await process_frame
	verifier("relacher la validation ne tire pas", jeu.coups == 0 and not jeu.attendre_espace)
	quit(1 if echecs else 0)
