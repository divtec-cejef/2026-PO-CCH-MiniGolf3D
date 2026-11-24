extends SceneTree

# Verifie que le panel pilote la partie par UDP :
# godot --headless --path . --script res://outils/test_admin.gd

var jeu: Node
var panel := PacketPeerUDP.new()
var echecs := 0


func verifier(nom: String, condition: bool) -> void:
	print(("OK   " if condition else "ECHEC ") + nom)
	if not condition:
		echecs += 1


func _initialize() -> void:
	call_deferred("tester")


func dire(ordre: String) -> void:
	panel.put_packet(ordre.to_utf8_buffer())


func lire_etat() -> Variant:
	var etat = null
	while panel.get_available_packet_count() > 0:
		etat = JSON.parse_string(panel.get_packet().get_string_from_utf8())
	return etat


func tester() -> void:
	jeu = load("res://jeu/jeu.tscn").instantiate()
	root.add_child(jeu)
	current_scene = jeu
	# un club allume sur le reseau ecraserait la visee imposee par le test
	jeu.capteur.set_process(false)
	panel.bind(0)
	panel.set_dest_address("127.0.0.1", 4212)
	for i in range(90):
		await physics_frame
	verifier("balle arretee", jeu.balle.arretee())

	# le recadrage d'arrivee de la balle doit etre fini avant de decaler la visee
	await create_timer(1.0).timeout
	jeu.angle_ref += 1.0
	await process_frame
	await process_frame
	var cible: float = jeu.angle_parcours(jeu.balle.global_position)
	verifier("visee decalee a la main", absf(wrapf(jeu.angle - cible, -PI, PI)) > 0.5)
	dire("recentrer")
	await create_timer(1.2).timeout
	verifier("recentrer : visee sur le parcours", absf(wrapf(jeu.angle - cible, -PI, PI)) < 0.01)

	# club present qui tourne pendant tout le recadrage : il ne doit pas le devier
	jeu.capteur.brut_disponible = true
	jeu.capteur._dernier = Time.get_ticks_msec()
	await process_frame
	jeu.angle_ref += 1.0
	await process_frame
	dire("recentrer")
	var parti := false
	while not parti or jeu.recadrage < jeu.DUREE_RECADRAGE:
		parti = parti or jeu.recadrage < jeu.DUREE_RECADRAGE
		jeu.capteur._dernier = Time.get_ticks_msec()
		jeu.geste.yaw += 1.0
		await process_frame
	verifier("club qui bouge : recadrage mene au bout", absf(wrapf(jeu.angle - cible, -PI, PI)) < 0.01)
	jeu.geste.yaw += 10.0
	await process_frame
	verifier("club repris apres le recadrage", absf(wrapf(jeu.angle - cible - deg_to_rad(10.0), -PI, PI)) < 0.01)
	jeu.capteur.brut_disponible = false

	var etat = lire_etat()
	verifier("etat recu", etat is Dictionary)
	if etat is Dictionary:
		var cles := ["scene", "map", "coups", "total", "actif", "suivi", "clubs"]
		var manque := cles.filter(func(c): return not etat.has(c))
		verifier("etat : toutes les cles", manque.is_empty())
		verifier("etat : scene jeu, map 1", etat.scene == "jeu" and int(etat.map) == 1)

	dire("club 10.0.0.9")
	await create_timer(0.2).timeout
	verifier("club : choisi", jeu.capteur.club_choisi == "10.0.0.9")
	dire("club")
	await create_timer(0.2).timeout
	verifier("club sans ip : retour a l'automatique", jeu.capteur.club_choisi == "")
	dire("club n'importe quoi")
	dire("zzz")
	dire("map 99")
	await create_timer(0.2).timeout
	verifier("ordres malformes ignores", jeu.capteur.club_choisi == "" and jeu.index == 0)

	Partie.gaucher = false
	jeu.puissance = 3.0
	jeu.tirer()
	await create_timer(0.15).timeout
	verifier("balle en mouvement", not jeu.balle.arretee())
	dire("main gauche")
	await create_timer(0.1).timeout
	lire_etat()
	dire("salut")
	await create_timer(0.6).timeout
	etat = lire_etat()
	verifier("main gauche en attente : pas encore changee", not Partie.gaucher and etat is Dictionary and etat.main_attente == "gauche")
	while not jeu.balle.arretee():
		await physics_frame
	etat = null
	for i in range(30):
		# un vrai panel ouvert sur le PC vole l'adresse de reponse : on la reprend
		dire("salut")
		await create_timer(0.1).timeout
		var recu = lire_etat()
		if recu is Dictionary:
			etat = recu
			if etat.main_attente == "":
				break
	verifier("balle arretee : main gauche appliquee", Partie.gaucher and etat is Dictionary and etat.gaucher == true and etat.main_attente == "")
	dire("main droite")
	await create_timer(0.3).timeout
	verifier("main droite : retour droitier", not Partie.gaucher)
	dire("main")
	dire("main n'importe quoi")
	await create_timer(0.2).timeout
	verifier("ordres main malformes ignores", not Partie.gaucher)

	# un club qui s'annonce pour un autre PC apparait dans l'etat, et « recuperer » lui envoie « prends »
	var club := PacketPeerUDP.new()
	club.bind(4211)
	jeu.capteur.lire_salut("club 10.9.9.9 40", "127.0.0.1")
	lire_etat()
	dire("salut")
	await create_timer(0.6).timeout
	etat = lire_etat()
	var vu: Variant = null
	if etat is Dictionary:
		for c in etat.clubs:
			if c.ip == "127.0.0.1":
				vu = c
	verifier("etat : club annonce sans mesure present", vu != null and int(vu.batt) == 40)
	verifier("etat : cible et ailleurs", vu != null and vu.cible == "10.9.9.9" and vu.ailleurs == true)
	verifier("etat : age de la liaison = age du salut", vu != null and vu.age < 2000)
	while club.get_available_packet_count() > 0:
		club.get_packet()
	dire("recuperer zzz")
	dire("recuperer")
	await create_timer(0.2).timeout
	verifier("recuperer malforme : rien envoye", club.get_available_packet_count() == 0)
	dire("recuperer 127.0.0.1")
	await create_timer(0.3).timeout
	verifier("recuperer : prends envoye au club",
		club.get_available_packet_count() > 0 and club.get_packet().get_string_from_utf8() == "prends")
	club.close()

	dire("map 2")
	await create_timer(0.2).timeout
	verifier("map 2 : index 1", jeu.index == 1)

	dire("menu")
	await create_timer(2.0).timeout
	dire("joueurs 2")
	await create_timer(0.2).timeout
	dire("parcours 3")
	await create_timer(0.2).timeout
	var menu := current_scene
	verifier("parcours 3 : etape main, joueur 1", menu.etape() == "main" and menu.joueur_main == 0)
	dire("main gauche")
	await create_timer(0.2).timeout
	verifier("main gauche : joueur 2", menu.etape() == "main" and menu.joueur_main == 1)
	dire("main droite")
	await create_timer(2.0).timeout
	verifier("duel lance : mains et parcours", current_scene.scene_file_path == "res://jeu/jeu.tscn"
		and Partie.gauchers == [true, false] and Partie.map_seule == 2)
	dire("menu")
	await create_timer(2.0).timeout
	verifier("menu : accueil", current_scene.etape() == "accueil")
	quit(1 if echecs else 0)
