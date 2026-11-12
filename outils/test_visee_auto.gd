extends SceneTree

var jeu: Node
var echecs := 0


func verifier(nom: String, condition: bool) -> void:
	print(("OK   " if condition else "ECHEC ") + nom)
	if not condition:
		echecs += 1


func _initialize() -> void:
	call_deferred("tester")


func dir(angle: float) -> Vector3:
	return Vector3(0, 0, -1).rotated(Vector3.UP, angle)


# direction recentree pour une balle posee en (x, z) dans la map courante
func recentre(x: float, z: float) -> Vector3:
	return dir(jeu.angle_parcours(jeu.map.to_global(Vector3(x, 0.2, z))))


func vers_trou(x: float, z: float) -> Vector3:
	return dir(jeu.angle_vers_trou(jeu.map.to_global(Vector3(x, 0.2, z))))


# rayon propre au test : passer par jeu.bloque ferait valider le jeu par lui-meme
func touche(de: Vector3, a: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(de, a)
	q.collide_with_areas = true
	var sauf: Array[RID] = [jeu.balle.get_rid()]
	for z in jeu.zones("trou"):
		sauf.append(z.get_rid())
	q.exclude = sauf
	return not jeu.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


# ni mur, ni eau, ni sable sur `longueur` metres devant la camera recentree
func libre(x: float, z: float, longueur: float) -> bool:
	var sol: Vector3 = jeu.map.to_global(Vector3(x, 0.03, z))
	return not touche(sol, sol + recentre(x, z) * longueur)


func regard_camera() -> Vector3:
	var v: Vector3 = jeu.centre_camera - jeu.camera.global_position
	v.y = 0
	return v.normalized()


func charger(i: int) -> void:
	jeu.charger(i)
	for k in range(5):
		await physics_frame


func tester() -> void:
	jeu = load("res://jeu/jeu.tscn").instantiate()
	root.add_child(jeu)
	# un club allume sur le reseau ecraserait la visee imposee par le test
	jeu.capteur.set_process(false)
	for i in range(90):
		await physics_frame
	# un coup joue dos au trou : sans recentrage, la visee resterait dos au trou
	jeu.angle += PI
	jeu.ancrer_visee()
	jeu.puissance = 3.0
	jeu.tirer()
	for i in range(600):
		await physics_frame
		if i > 10 and jeu.balle.arretee():
			break
	# process_frame part avant les _process du jeu : il faut une image de plus
	await process_frame
	await process_frame
	verifier("balle arretee", jeu.balle.arretee())
	verifier("pas jouable juste apres l'arret", not jeu.peut_jouer() and not jeu.viseur.visible)
	var attente_vue := 0
	while not jeu.jouable_avant and attente_vue < 300:
		await process_frame
		attente_vue += 1
	verifier("jouable apres l'attente", jeu.peut_jouer())
	verifier("fleche cachee pendant le recadrage", not jeu.viseur.visible)
	var cible := dir(jeu.angle_parcours(jeu.balle.global_position))
	verifier("pas de saut de la fleche a l'arret", dir(jeu.angle).dot(cible) < 0.99)
	# une fleche tenue pendant le recadrage ne doit pas l'interrompre
	Input.action_press("ui_left")
	var ensemble := true
	for i in range(30):
		await process_frame
		ensemble = ensemble and regard_camera().dot(dir(jeu.angle)) > 0.9999
	Input.action_release("ui_left")
	verifier("fleche et camera tournent ensemble", ensemble)
	await create_timer(1.0).timeout
	verifier("fleche visible apres le recadrage", jeu.viseur.visible)
	verifier("visee recentree apres le recadrage", dir(jeu.angle).dot(cible) > 0.9999)
	verifier("zero du club repris sur la nouvelle visee", jeu.angle_ref == jeu.angle)
	verifier("camera alignee sur la visee apres le recadrage", regard_camera().dot(dir(jeu.angle)) > 0.9999)

	# depuis chaque point de chaque Chemin, la camera recentree ne regarde pas un mur.
	# La fin de ligne regarde forcement le mur du fond, derriere le trou : exclue.
	for i in range(5):
		await charger(i)
		var chemins: Array[Path3D] = []
		for c in jeu.map.get_children():
			if c is Path3D and c.name.begins_with("Chemin"):
				chemins.append(c)
		verifier("map %d : Chemin present" % (i + 1), not chemins.is_empty())
		var espace: PhysicsDirectSpaceState3D = jeu.get_world_3d().direct_space_state
		# les obstacles mobiles (mur escamotable de la map 3) sont voulus sur l'allee
		var exclus := [jeu.balle.get_rid()]
		for o in jeu.map.find_children("*", "AnimatableBody3D", true, false):
			exclus.append(o.get_rid())
		var murs := 0
		for chemin in chemins:
			var d := 0.0
			while d < chemin.curve.get_baked_length() - 3.5:
				var p: Vector3 = chemin.to_global(chemin.curve.sample_baked(d)) + Vector3.UP * 0.2
				# la motte autour du trou n'est pas un mur : le rayon s'arrete avant
				var portee := minf(2.5, p.distance_to(jeu.trous[0].global_position) - 1.2)
				if portee <= 0.0:
					d += 0.5
					continue
				var rayon := PhysicsRayQueryParameters3D.create(p, p + dir(jeu.angle_parcours(p)) * portee)
				rayon.exclude = exclus
				if not espace.intersect_ray(rayon).is_empty():
					murs += 1
					print("   mur vu depuis ", p)
				d += 0.5
		verifier("map %d : aucun mur face a la camera le long des chemins" % (i + 1), murs == 0)

	await charger(0)
	verifier("balle decalee : ne vise pas le trou a la place du joueur", recentre(1.5, -14).dot(vers_trou(1.5, -14)) < 0.996)
	# derriere le trou, la visee suit l'axe de l'allee a l'envers : le trou reste dans le champ
	verifier("balle derriere le trou : trou a moins de 35 deg de la visee", recentre(0.5, -19).dot(vers_trou(0.5, -19)) > cos(deg_to_rad(35.0)))
	verifier("balle derriere le trou : visee pas pile sur le trou", recentre(0.5, -19).dot(vers_trou(0.5, -19)) < 0.9999)
	await charger(1)
	verifier("le rayon du test voit le sable", touche(Vector3(0, 0.03, -12), Vector3(0, 0.03, -15)))
	verifier("virage : ni mur ni sable devant", libre(0, -10, 4.5))
	verifier("au coin : tourne vers l'allee de gauche", recentre(0, -12).dot(Vector3(-1, 0, 0)) > 0.7)
	await charger(2)
	verifier("le rayon du test voit l'eau", touche(Vector3(-1, 0.03, -7), Vector3(-1, 0.03, -12)))
	verifier("riviere : regarde le pont, pas l'eau", libre(0, -7, 3.0))
	await charger(3)
	verifier("dans le sable : regarde la suite de l'allee", recentre(3, -10).dot(Vector3(1, 0, 0)) > 0.7)
	await charger(4)
	verifier("ile : regarde un couloir, pas l'eau", libre(0, -6, 4.0))
	verifier("couloir droit de l'ile : suit ce couloir",
		recentre(2.75, -12).dot(Vector3(0, 0, -1)) > 0.95 and libre(2.75, -12, 3.0))

	# pres du trou, la visee suit l'axe de l'allee sans s'ecarter du trou
	for i in range(5):
		await charger(i)
		var trou: Vector3 = jeu.trous[0].global_position
		for cote in [-1.0, 1.0]:
			var p := trou + Vector3(cote, 0.2, 0)
			var a := dir(jeu.angle_parcours(p))
			var v := dir(jeu.angle_vers_trou(p))
			verifier("map %d : a 1 m du trou (x %+d), visee a moins de 30 deg du trou" % [i + 1, cote], a.dot(v) > cos(deg_to_rad(30.0)))

	await charger(0)
	while not jeu.peut_jouer():
		await process_frame
	await create_timer(1.0).timeout

	# l'ordre "recentrer" du panel : camera et fleche sur l'axe a la fin du recadrage
	jeu.recentrer()
	await create_timer(jeu.DUREE_RECADRAGE + 0.3).timeout
	var axe := dir(jeu.angle_parcours(jeu.balle.global_position))
	verifier("recentrer : fleche sur l'axe", dir(jeu.angle).dot(axe) > 0.9999)
	verifier("recentrer : camera sur l'axe", regard_camera().dot(axe) > 0.9999)
	quit(1 if echecs else 0)
