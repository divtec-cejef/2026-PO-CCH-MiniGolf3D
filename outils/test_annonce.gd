extends SceneTree

# Verifie que le jeu s'annonce seul au club, sans outils/jouer.ps1 :
# godot --headless --path . --script res://outils/test_annonce.gd

var echecs := 0


func verifier(nom: String, condition: bool) -> void:
	print(("OK   " if condition else "ECHEC ") + nom)
	if not condition:
		echecs += 1


func actif_vu(fiche: Dictionary) -> bool:
	return fiche.vu > -100000


func _initialize() -> void:
	call_deferred("tester")


func tester() -> void:
	var club := PacketPeerUDP.new()
	# charge a l'execution : typer Capteur ici ferait echouer la compilation (MonitorBus)
	var classe: GDScript = load("res://jeu/capteur.gd")
	verifier("ecoute du port du club", club.bind(classe.PORT_CLUB) == OK)
	# l'autoload tient deja le port 4210 : on le libere pour tester un capteur neuf
	root.get_node("Clubs").capteur.free()
	var capteur: Node = classe.new()
	root.add_child(capteur)
	var recus: Array[String] = []
	for i in range(30):
		await process_frame
		while club.get_available_packet_count() > 0:
			var paquet := club.get_packet().get_string_from_utf8()
			verifier("annonce \"pc\" depuis %s" % club.get_packet_ip(), paquet == "pc")
			recus.append(club.get_packet_ip())
	verifier("annonce recue au lancement", not recus.is_empty())
	verifier("annonce depuis une adresse locale", recus.all(func(ip): return ip in IP.get_local_addresses()))

	# le club s'annonce : le jeu repond tout de suite, en unicast, sans attendre son rappel
	var locale: String = IP.get_local_addresses()[0]
	club.set_dest_address("127.0.0.1", classe.PORT)
	club.put_packet(("club %s 55" % locale).to_utf8_buffer())
	var reponse := false
	for i in range(30):
		await process_frame
		while club.get_available_packet_count() > 0:
			var paquet := club.get_packet().get_string_from_utf8()
			reponse = reponse or (paquet == "pc" and club.get_packet_ip() == "127.0.0.1")
	verifier("salut du club : reponse pc en unicast", reponse)
	var fiche: Dictionary = capteur.fiches.get("127.0.0.1", {})
	verifier("salut du club : fiche creee sans mesure", fiche.get("batt") == 55 and not actif_vu(fiche))
	verifier("salut du club : cible notee", fiche.get("cible") == locale)
	verifier("cible sur ce PC : pas ailleurs", fiche.get("ailleurs") == false)
	club.put_packet("club 10.9.9.9".to_utf8_buffer())
	for i in range(10):
		await process_frame
	verifier("cible sur un autre PC : ailleurs", capteur.fiches["127.0.0.1"].ailleurs == true)
	quit(1 if echecs else 0)
