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


func bouton(ordre: String, dans: Node = null) -> Button:
	for b in get_nodes_in_group("ordres"):
		if b.get_meta("ordre") == ordre and (dans == null or dans.is_ancestor_of(b)):
			return b
	return null


func etat_etape(etape: String, extra := {}) -> PackedByteArray:
	var d := {"scene": "jeu" if etape == "jeu" else "menu", "etape": etape, "actif": "", "suivi": "", "clubs": []}
	d.merge(extra, true)
	return JSON.stringify(d).to_utf8_buffer()


func rangee(etape: String) -> Control:
	return panel.get_node("%Rangee" + etape.capitalize())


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
	var trou: Node = panel.get_node("%BlocTrou")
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

	bouton("main gauche", trou).pressed.emit()
	recus = await ecouter(0.3)
	verifier("clic Gaucher : ordre main gauche", a_recu(recus, "main gauche"))
	var gauche := JSON.stringify({"scene": "jeu", "map": 2, "coups": 1, "total": 4, "gaucher": true,
		"main_attente": "", "actif": "", "suivi": "10.0.0.1", "clubs": clubs})
	jeu.put_packet(gauche.to_utf8_buffer())
	await ecouter(0.3)
	verifier("gaucher : bouton Gaucher marque", bouton("main gauche", trou).has_theme_stylebox_override("normal"))
	verifier("gaucher : bouton Droitier non marque", not bouton("main droite", trou).has_theme_stylebox_override("normal"))
	var attente := JSON.stringify({"scene": "jeu", "map": 2, "coups": 1, "total": 4, "gaucher": false,
		"main_attente": "gauche", "actif": "", "suivi": "10.0.0.1", "clubs": clubs})
	jeu.put_packet(attente.to_utf8_buffer())
	await ecouter(0.3)
	verifier("main en attente : aide orange", panel.get_node("%AideMain").text.contains("dès que la balle"))
	verifier("retour droitier : Droitier marque", bouton("main droite", trou).has_theme_stylebox_override("normal"))

	var menu := JSON.stringify({"scene": "menu", "actif": "", "suivi": "", "clubs": clubs})
	jeu.put_packet(menu.to_utf8_buffer())
	await ecouter(0.3)
	verifier("au menu : recentrer grise", bouton("recentrer").disabled)
	verifier("au menu : boutons de main actifs", not bouton("main gauche", trou).disabled and not bouton("main droite", trou).disabled)

	jeu.put_packet(etat_etape("main", {"main_joueur": 2}))
	await ecouter(0.3)
	verifier("etape main : seule la rangee main est visible", rangee("main").visible and not rangee("accueil").visible and not rangee("jeu").visible)
	bouton("main gauche", rangee("main")).pressed.emit()
	recus = await ecouter(0.2)
	verifier("etape main : clic Gaucher envoie main gauche", a_recu(recus, "main gauche"))

	var nom: LineEdit = panel.get_node("%NomSaisie")
	jeu.put_packet(etat_etape("nom", {"nom_defaut": "ZAK"}))
	await ecouter(0.3)
	nom.text = "Bob"
	jeu.put_packet(etat_etape("nom", {"nom_defaut": "ZAK"}))
	await ecouter(0.3)
	verifier("nom : un 2e paquet d'etat n'ecrase pas la saisie", nom.text == "Bob")

	# plus d'etat : le bandeau revient, et le panel continue de saluer le jeu
	recus = await ecouter(2.6)
	verifier("bandeau visible apres 2 s de silence", panel.get_node("%Bandeau").visible)
	verifier("salut repete", a_recu(recus, "salut"))
	verifier("live demande au jeu tant qu'il est connu", a_recu(recus, "live on"))
	verifier("jeu injoignable : boutons de main grises", bouton("main gauche", trou).disabled)
	quit(1 if echecs else 0)
