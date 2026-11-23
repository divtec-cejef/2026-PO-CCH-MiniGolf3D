extends SceneTree

# Verifie que le jeu envoie sa vue au panel en paquets <= 1200 o tant qu'on le demande, et s'arrete seul.
# Il faut un vrai rendu, donc PAS --headless :
# godot --path . --script res://outils/test_live.gd

var jeu: Node
var panel := PacketPeerUDP.new()
var echecs := 0


func verifier(nom: String, condition: bool) -> void:
	print(("OK   " if condition else "ECHEC ") + nom)
	if not condition:
		echecs += 1


func _initialize() -> void:
	call_deferred("tester")


func ecouter(duree: float, relancer: bool) -> Array:
	var recus := []
	var fin := Time.get_ticks_msec() + duree * 1000.0
	var ping := 0.0
	while Time.get_ticks_msec() < fin:
		await process_frame
		if relancer and Time.get_ticks_msec() >= ping:
			ping = Time.get_ticks_msec() + 1000.0
			panel.put_packet("live on".to_utf8_buffer())
		while panel.get_available_packet_count() > 0:
			var p := panel.get_packet()
			if p.size() > 5 and p[0] == 0xFE:
				recus.append({"id": p[1] | (p[2] << 8), "i": p[3], "n": p[4],
					"taille": p.size(), "port": panel.get_packet_port(), "octets": p.slice(5)})
	return recus


func completes(recus: Array) -> Array:
	var images := {}
	for p in recus:
		if not images.has(p.id):
			images[p.id] = {}
		images[p.id][p.i] = p
	var res := []
	for id in images:
		var morceaux: Dictionary = images[id]
		var n: int = morceaux.values()[0].n
		if morceaux.size() == n:
			var jpg := PackedByteArray()
			for i in n:
				jpg.append_array(morceaux[i].octets)
			res.append(jpg)
	return res


func tester() -> void:
	jeu = load("res://jeu/jeu.tscn").instantiate()
	root.add_child(jeu)
	current_scene = jeu
	jeu.capteur.set_process(false)
	panel.bind(0)
	panel.set_dest_address("127.0.0.1", 4212)
	verifier("rendu present", RenderingServer.get_rendering_device() != null)

	var recus := await ecouter(1.0, false)
	verifier("sans live on : aucun paquet d'image", recus.is_empty())

	recus = await ecouter(3.0, true)
	var images := completes(recus)
	print("images completes en 3 s : %d" % images.size())
	verifier("live on : au moins 20 images completes par seconde", images.size() >= 60)
	verifier("paquets <= 1200 o", recus.all(func(p): return p.taille <= 1200))
	verifier("paquets envoyes depuis le port 4212", recus.all(func(p): return p.port == 4212))
	var image := Image.new()
	verifier("JPEG 480x270 valide", not images.is_empty() and image.load_jpg_from_buffer(images[images.size() - 1]) == OK and image.get_size() == Vector2i(480, 270))

	await ecouter(2.5, false)
	recus = await ecouter(1.0, false)
	verifier("2,5 s sans live on : plus de paquet", recus.is_empty())
	quit(1 if echecs else 0)
