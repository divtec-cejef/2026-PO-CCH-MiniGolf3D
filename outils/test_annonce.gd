extends SceneTree

# Verifie que le jeu s'annonce seul au club, sans outils/jouer.ps1 :
# godot --headless --path . --script res://outils/test_annonce.gd

var echecs := 0


func verifier(nom: String, condition: bool) -> void:
	print(("OK   " if condition else "ECHEC ") + nom)
	if not condition:
		echecs += 1


func _initialize() -> void:
	call_deferred("tester")


func tester() -> void:
	var club := PacketPeerUDP.new()
	verifier("ecoute du port du club", club.bind(Capteur.PORT_CLUB) == OK)
	# l'autoload tient deja le port 4210 : on le libere pour tester un capteur neuf
	root.get_node("Clubs").capteur.free()
	var capteur := Capteur.new()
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
	quit(1 if echecs else 0)
