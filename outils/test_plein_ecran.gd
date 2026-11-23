extends SceneTree

# a lancer avec fenetre (pas --headless) : le serveur d'affichage factice ignore les modes

var echecs := 0


func verifier(nom: String, condition: bool) -> void:
	print(("OK   " if condition else "ECHEC ") + nom)
	if not condition:
		echecs += 1


func _initialize() -> void:
	call_deferred("tester")


func f11() -> void:
	var e := InputEventKey.new()
	e.keycode = KEY_F11
	e.pressed = true
	Input.parse_input_event(e)
	Input.flush_buffered_events()
	for i in 20:
		await process_frame


func tester() -> void:
	for i in 10:
		await process_frame
	verifier("demarre en fenetre", DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_WINDOWED)
	await f11()
	verifier("F11 passe en plein ecran exclusif", DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
	verifier("la fenetre couvre l'ecran", DisplayServer.window_get_size() == DisplayServer.screen_get_size())
	await f11()
	verifier("2e F11 revient en fenetre", DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_WINDOWED)
	verifier("la fenetre retrouve sa bordure", not DisplayServer.window_get_flag(DisplayServer.WINDOW_FLAG_BORDERLESS))

	var vue := root
	verifier("3D upscalee en FSR", vue.scaling_3d_mode == Viewport.SCALING_3D_MODE_FSR)
	verifier("3D native en dessous de 1080p", is_equal_approx(vue.scaling_3d_scale, 1.0))
	verifier("HUD a taille normale en dessous de 1080p", is_equal_approx(vue.content_scale_factor, 1.0))
	# pas d'ecran 4K sur le poste de dev : une fenetre plus haute que l'ecran suffit
	DisplayServer.window_set_size(Vector2i(1280, 2160))
	for i in 10:
		await process_frame
	var h := float(vue.size.y)
	verifier("3D plafonnee a 1080 px de haut (fenetre %d px)" % h,
		h > 1080 and is_equal_approx(vue.scaling_3d_scale * h, 1080.0))
	verifier("HUD agrandi comme en 1080p", is_equal_approx(vue.get_visible_rect().size.y, 1080.0))
	quit(1 if echecs else 0)
