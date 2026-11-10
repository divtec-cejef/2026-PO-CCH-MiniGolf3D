extends SceneTree

# Verifie que le panel parle au jeu par UDP, avec un faux jeu sur 4212 :
# godot --headless --path . --script res://outils/test_panel.gd

var jeu := PacketPeerUDP.new()
var panel: Control
var echecs := 0


func verifier(nom: String, condition: bool) -> void:
	print(("OK   " if condition else "ECHEC ") + nom)
	if not condition:
		echecs += 1


func _initialize() -> void:
	call_deferred("tester")


func ecouter(duree: float) -> Array:
	var recus := []
	var fin := Time.get_ticks_msec() + duree * 1000.0
	while Time.get_ticks_msec() < fin:
		await process_frame
		while jeu.get_available_packet_count() > 0:
			var texte := jeu.get_packet().get_string_from_utf8()
			recus.append({"texte": texte, "ip": jeu.get_packet_ip(), "port": jeu.get_packet_port()})
	return recus


func a_recu(recus: Array, texte: String) -> bool:
	return recus.any(func(r): return r.texte == texte)


func bouton(ordre: String) -> Button:
	for b in get_nodes_in_group("ordres"):
		if b.get_meta("ordre") == ordre:
			return b
	return null


func tester() -> void:
	# les autoloads tiennent 4210 et 4212 : en vrai, le panel tourne sans eux
	root.get_node("Clubs").capteur.free()
	root.get_node("Admin").free()
	verifier("faux jeu sur 4212", jeu.bind(4212) == OK)
	panel = load("res://panel/panel.tscn").instantiate()
	root.add_child(panel)

	var recus := await ecouter(0.5)
	verifier("salut recu au demarrage", a_recu(recus, "salut"))
	verifier("bandeau visible sans etat", panel.get_node("%Bandeau").visible)
	var adresse: Dictionary = recus[0] if not recus.is_empty() else {"ip": "127.0.0.1", "port": 0}

	var clubs := []
	for i in range(1, 6):
		clubs.append({"ip": "10.0.0.%d" % i, "batt": 90 - 15 * i, "age": 9000 if i == 5 else 100,
			"debout": i == 2, "etat": 0})
	var etat := JSON.stringify({"scene": "jeu", "map": 2, "coups": 1, "total": 4,
		"actif": "10.0.0.1", "suivi": "10.0.0.1", "clubs": clubs})
	jeu.set_dest_address(adresse.ip, adresse.port)
	jeu.put_packet(etat.to_utf8_buffer())
	await ecouter(0.3)
	var liste: Node = panel.get_node("%Clubs")
	verifier("5 lignes affichees", liste.get_child_count() == 5)
	verifier("bandeau cache avec un etat", not panel.get_node("%Bandeau").visible)
	verifier("club muet : liaison rouge", liste.get_child(4).get_node("%Liaison").text == "Muet")
	verifier("club en ligne", liste.get_child(0).get_node("%Liaison").text == "En ligne")

	liste.get_child(2).pressed.emit()
	recus = await ecouter(0.3)
	verifier("clic sur la 3e ligne : club 10.0.0.3", a_recu(recus, "club 10.0.0.3"))
	bouton("recentrer").pressed.emit()
	recus = await ecouter(0.3)
	verifier("recentrer envoye", a_recu(recus, "recentrer"))

	var auto: CheckButton = panel.get_node("%Auto")
	verifier("en jeu : recentrer actif", not bouton("recentrer").disabled)
	verifier("club impose : interrupteur auto coupe", not auto.button_pressed)
	var libre := JSON.stringify({"scene": "jeu", "map": 2, "coups": 1, "total": 4,
		"actif": "", "suivi": "10.0.0.1", "clubs": clubs})
	jeu.put_packet(libre.to_utf8_buffer())
	await ecouter(0.3)
	verifier("mode auto : interrupteur allume", auto.button_pressed)
	auto.button_pressed = false
	recus = await ecouter(0.3)
	verifier("interrupteur coupe : club 10.0.0.1 impose", a_recu(recus, "club 10.0.0.1"))
	auto.button_pressed = true
	recus = await ecouter(0.3)
	verifier("interrupteur auto : club vide recu", a_recu(recus, "club"))

	var ailleurs := clubs.duplicate(true)
	ailleurs[1].ailleurs = true
	ailleurs[1].cible = "10.0.0.50"
	var etat_ailleurs := JSON.stringify({"scene": "jeu", "map": 2, "coups": 1, "total": 4,
		"actif": "", "suivi": "10.0.0.1", "clubs": ailleurs})
	jeu.put_packet(etat_ailleurs.to_utf8_buffer())
	await ecouter(0.3)
	var ligne: Button = liste.get_child(1)
	verifier("club ailleurs : liaison Ailleurs", ligne.get_node("%Liaison").text == "Ailleurs")
	verifier("club ailleurs : ip montre la cible", ligne.get_node("%Ip").text == "→ 10.0.0.50")
	verifier("club ailleurs : role Récupérer", ligne.get_node("%Role").text == "Récupérer")
	verifier("club ailleurs : bouton actif", not ligne.disabled)
	verifier("club pas ailleurs : ip affichee", liste.get_child(0).get_node("%Ip").text == "10.0.0.1")
	ligne.pressed.emit()
	recus = await ecouter(0.3)
	verifier("clic sur un club ailleurs : recuperer envoye", a_recu(recus, "recuperer 10.0.0.2"))
	verifier("clic sur un club ailleurs : pas de club impose", not a_recu(recus, "club 10.0.0.2"))
	jeu.put_packet(libre.to_utf8_buffer())
	await ecouter(0.3)
	verifier("club revenu : ip reaffichee", ligne.get_node("%Ip").text == "10.0.0.2")
	ligne.pressed.emit()
	recus = await ecouter(0.3)
	verifier("club revenu : le clic impose le club", a_recu(recus, "club 10.0.0.2"))

	bouton("main gauche").pressed.emit()
	recus = await ecouter(0.3)
	verifier("clic Gaucher : ordre main gauche", a_recu(recus, "main gauche"))
	var gauche := JSON.stringify({"scene": "jeu", "map": 2, "coups": 1, "total": 4, "gaucher": true,
		"main_attente": "", "actif": "", "suivi": "10.0.0.1", "clubs": clubs})
	jeu.put_packet(gauche.to_utf8_buffer())
	await ecouter(0.3)
	verifier("gaucher : bouton Gaucher marque", bouton("main gauche").has_theme_stylebox_override("normal"))
	verifier("gaucher : bouton Droitier non marque", not bouton("main droite").has_theme_stylebox_override("normal"))
	var attente := JSON.stringify({"scene": "jeu", "map": 2, "coups": 1, "total": 4, "gaucher": false,
		"main_attente": "gauche", "actif": "", "suivi": "10.0.0.1", "clubs": clubs})
	jeu.put_packet(attente.to_utf8_buffer())
	await ecouter(0.3)
	verifier("main en attente : aide orange", panel.get_node("%AideMain").text.contains("dès que la balle"))
	verifier("retour droitier : Droitier marque", bouton("main droite").has_theme_stylebox_override("normal"))

	var menu := JSON.stringify({"scene": "menu", "actif": "", "suivi": "", "clubs": clubs})
	jeu.put_packet(menu.to_utf8_buffer())
	await ecouter(0.3)
	verifier("au menu : recentrer grise", bouton("recentrer").disabled)
	verifier("au menu : boutons de main actifs", not bouton("main gauche").disabled and not bouton("main droite").disabled)

	jeu.put_packet(menu.to_utf8_buffer())
	recus = await ecouter(1.2)
	verifier("onglet Commandes : live on pour l'apercu", a_recu(recus, "live on"))
	verifier("avant la 1re image : attente visible", panel.get_node("%Attente").visible)
	jeu.put_packet(menu.to_utf8_buffer())
	recus = await ecouter(1.2)
	verifier("live on relance chaque seconde", a_recu(recus, "live on"))
	var rouge := Image.create(854, 480, false, Image.FORMAT_RGB8)
	rouge.fill(Color.RED)
	jeu.put_packet(rouge.save_jpg_to_buffer(0.7))
	jeu.put_packet(menu.to_utf8_buffer())
	await ecouter(0.3)
	var vue: TextureRect = panel.get_node("%Image")
	var apercu: TextureRect = panel.get_node("%Apercu")
	verifier("image JPEG : texture 854x480", vue.texture != null and vue.texture.get_size() == Vector2(854, 480))
	verifier("image JPEG : meme image dans l'apercu", apercu.texture != null and apercu.texture == vue.texture)
	verifier("image JPEG : attente cachee", not panel.get_node("%Attente").visible)
	verifier("image JPEG : couleurs justes", vue.texture.get_image().get_pixel(400, 200).r > 0.9)
	verifier("image JPEG : etat intact", not panel.get_node("%Bandeau").visible)

	var bleue := Image.create(854, 480, false, Image.FORMAT_RGB8)
	bleue.fill(Color.BLUE)
	# sans rendu, update() ne change pas la texture : on repart de zero pour lire la derniere image
	panel._texture = null
	panel._chrono = 0.0
	panel._images = 0
	for i in 5:
		jeu.put_packet(rouge.save_jpg_to_buffer(0.7))
	jeu.put_packet(bleue.save_jpg_to_buffer(0.7))
	jeu.put_packet(menu.to_utf8_buffer())
	await process_frame
	await process_frame
	verifier("rafale d'images : un seul decodage par frame", panel._images == 1)
	verifier("rafale d'images : la plus recente affichee", vue.texture.get_image().get_pixel(400, 200).b > 0.9)
	panel.get_node("%Onglets").current_tab = 1
	jeu.put_packet(menu.to_utf8_buffer())
	recus = await ecouter(1.2)
	verifier("onglet Live : live on toujours envoye", a_recu(recus, "live on"))

	# plus d'etat : le bandeau revient, et le panel continue de saluer le jeu
	recus = await ecouter(2.6)
	verifier("bandeau visible apres 2 s de silence", panel.get_node("%Bandeau").visible)
	verifier("jeu injoignable : plus d'image figee", apercu.texture == null and panel.get_node("%Attente").visible)
	verifier("salut repete", a_recu(recus, "salut"))
	verifier("jeu injoignable : boutons de main grises", bouton("main gauche").disabled)
	quit(1 if echecs else 0)
