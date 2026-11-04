extends SceneTree

# Verifie que le jeu envoie sa vue au panel tant qu'on le demande, et s'arrete seul.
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


func images(duree: float, relancer: bool) -> Array:
	var recus := []
	var fin := Time.get_ticks_msec() + duree * 1000.0
	var ping := 0.0
	while Time.get_ticks_msec() < fin:
		await process_frame
		if relancer and Time.get_ticks_msec() >= ping:
			ping = Time.get_ticks_msec() + 1000.0
			panel.put_packet("live on".to_utf8_buffer())
		while panel.get_available_packet_count() > 0:
			var paquet := panel.get_packet()
			if paquet[0] == 0xFF and paquet[1] == 0xD8:
				recus.append(paquet)
	return recus


func tester() -> void:
	jeu = load("res://jeu/jeu.tscn").instantiate()
	root.add_child(jeu)
	current_scene = jeu
	jeu.capteur.set_process(false)
	panel.bind(0)
	panel.set_dest_address("127.0.0.1", 4212)
	verifier("rendu present", RenderingServer.get_rendering_device() != null)

	var recus := await images(1.0, false)
	verifier("sans live on : aucune image", recus.is_empty())

	recus = await images(3.0, true)
	verifier("live on : des images arrivent", recus.size() > 0)
	verifier("debit tenu (10 a 93 images en 3 s, 30 img/s max)", recus.size() >= 10 and recus.size() <= 93)
	var image := Image.new()
	verifier("JPEG valide", image.load_jpg_from_buffer(recus[recus.size() - 1]) == OK)
	verifier("image 854x480", image.get_size() == Vector2i(854, 480))
	verifier("image pas vide", image.get_pixel(427, 240) != image.get_pixel(0, 0) or image.get_pixel(100, 100) != image.get_pixel(700, 400))

	recus = await images(2.5, false)
	recus = await images(1.0, false)
	verifier("2,5 s sans live on : plus d'image", recus.is_empty())

	await images(1.0, true)
	panel.put_packet("live off".to_utf8_buffer())
	await images(0.3, false)
	recus = await images(1.0, false)
	verifier("live off : plus d'image", recus.is_empty())

	recus = await images(1.5, true)
	verifier("live on apres un arret : les images reviennent", recus.size() > 0)

	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MINIMIZED)
	await create_timer(0.5).timeout
	await images(0.5, true)
	var avant := await images(1.5, true)
	verifier("fenetre reduite : les images continuent", avant.size() >= 10)
	jeu.charger(2)
	await images(1.0, true)
	var apres := await images(1.5, true)
	verifier("fenetre reduite : l'image suit le jeu", apres.size() > 0 and avant.size() > 0 and apres[apres.size() - 1] != avant[avant.size() - 1])
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	await create_timer(0.5).timeout
	recus = await images(1.0, true)
	verifier("fenetre restauree : les images continuent", recus.size() > 0)
	quit(1 if echecs else 0)
