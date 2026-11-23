extends SceneTree

# Verifie le mode 2 joueurs dans la vraie scene de jeu, sur les vraies maps :
# godot --headless --path . --script res://outils/test_duel.gd

const SOL := 0.2

var jeu: Node
var echecs := 0


func verifier(nom: String, condition: bool) -> void:
	print(("OK   " if condition else "ECHEC ") + nom)
	if not condition:
		echecs += 1


func _initialize() -> void:
	call_deferred("tester")


func sons() -> Node:
	return root.get_node("Sons")


func admin() -> Node:
	return root.get_node("Admin")


func frames(n: int) -> void:
	for i in range(n):
		await physics_frame


func attendre(cond: Callable, secondes := 20.0) -> bool:
	var n := int(secondes * Engine.physics_ticks_per_second)
	while n > 0 and not cond.call():
		await physics_frame
		n -= 1
	return cond.call()


func pret() -> bool:
	return await attendre(func(): return jeu.peut_jouer(), 10.0)


func lancer(nb: int, carte := 0, gauchers := [false, false]) -> void:
	if jeu:
		jeu.queue_free()
		await process_frame
	Partie.joueurs = nb
	Partie.gauchers = gauchers
	Partie.gaucher = gauchers[0]
	Partie.map_seule = -1
	jeu = load("res://jeu/jeu.tscn").instantiate()
	root.add_child(jeu)
	current_scene = jeu
	# un club allume sur le reseau ecraserait la visee imposee par le test
	jeu.capteur.set_process(false)
	if carte > 0:
		jeu.charger(carte)
	await frames(60)


func poser(k: int, x: float, z: float, y := SOL) -> void:
	jeu.poser(jeu.joueurs[k], Vector3(x, y, z))


func tirer(puissance: float, angle := 0.0) -> void:
	jeu.angle = angle
	jeu.puissance = puissance
	jeu.tirer()
	jeu.puissance = 0.0


func plat(v: Vector3) -> float:
	return Vector2(v.x, v.z).length()


# Frappe J1 sur les balles deja posees et suit le choc jusqu'a la fin du tour.
func choc(impulsion: float) -> Dictionary:
	var a = jeu.joueurs[0]
	var b = jeu.joueurs[1]
	await pret()
	tirer(impulsion)
	var res := {"contact": -1, "va_avant": 0.0, "va": Vector3.ZERO, "vb": Vector3.ZERO, "dmin": 9.0}
	var f := 0
	while f < 2400 and jeu.tour == 0:
		await physics_frame
		f += 1
		var d: float = a.balle.global_position.distance_to(b.balle.global_position)
		res.dmin = minf(res.dmin, d)
		if res.contact < 0:
			if d < jeu.DISTANCE_CHOC:
				res.contact = f
			else:
				res.va_avant = a.balle.linear_velocity.length()
		elif f == res.contact + 8:
			res.va = a.balle.linear_velocity
			res.vb = b.balle.linear_velocity
	res.d_fin = a.balle.global_position.distance_to(b.balle.global_position)
	res.ya = a.balle.global_position.y
	res.yb = b.balle.global_position.y
	return res


func decrire(nom: String, r: Dictionary) -> void:
	print("     %s : A avant %.2f, A apres %.2f, B apres %.2f, dmin %.3f, distance au repos %.3f" % [
		nom, r.va_avant, r.va.length(), r.vb.length(), r.dmin, r.d_fin])


func t_depart() -> void:
	await lancer(2)
	var a = jeu.joueurs[0]
	var b = jeu.joueurs[1]
	var ecart: Vector3 = b.balle.global_position - a.balle.global_position
	verifier("depart : balles a 0,6 m, perpendiculaires a la visee", absf(ecart.length() - 0.6) < 0.02 and ecart.normalized().dot(jeu.perpendiculaire) > 0.99)
	var c0: Color = a.balle.get_node("Mesh").material_override.albedo_color
	var c1: Color = b.balle.get_node("Mesh").material_override.albedo_color
	verifier("depart : J1 rouge, J2 bleu", c0.is_equal_approx(Partie.COULEURS[0]) and c1.is_equal_approx(Partie.COULEURS[1]))
	verifier("depart : J1 commence, sans passage de club", jeu.tour == 0 and not jeu.en_passage)
	verifier("depart : detection auto des sons coupee", not sons().auto_detection)
	verifier("depart : hud duel visible, hud solo cache", jeu.hud.duel.visible and not jeu.hud.infos.visible)
	verifier("depart : collision exclue entre les deux balles", a.balle.get_collision_exceptions().has(b.balle) and b.balle.get_collision_exceptions().has(a.balle))


func t_alternance() -> void:
	await lancer(2)
	var a = jeu.joueurs[0]
	var b = jeu.joueurs[1]
	await pret()
	tirer(1.5, jeu.angle)
	verifier("tir : J1 compte son coup, la main reste", a.coups == 1 and jeu.tour == 0 and jeu.a_passer and not jeu.peut_jouer())
	verifier("hud : le total de J1 compte deja le coup", jeu.hud.duel.get_child(1).text.ends_with("(total 1)"))
	await frames(4)
	verifier("tir : la balle n'est pas prise pour arretee juste apres le coup", jeu.tour == 0 and jeu.a_passer)
	await attendre(func(): return jeu.tour == 1, 25.0)
	verifier("alternance : J2 une fois les deux balles arretees", jeu.tour == 1 and a.balle.arretee() and b.balle.arretee())
	verifier("alternance : un coup pour J1, zero pour J2", a.coups == 1 and b.coups == 0)
	verifier("hud : J2 mis en avant des que le tour passe", jeu.hud.duel.get_child(2).label_settings.font_size > jeu.hud.duel.get_child(1).label_settings.font_size)
	verifier("passage : pas jouable tout de suite", jeu.en_passage and not jeu.peut_jouer())
	var t0 := Time.get_ticks_msec()
	await pret()
	var dt := (Time.get_ticks_msec() - t0) / 1000.0
	print("     passage sans club : %.2f s" % dt)
	verifier("passage : 2,5 s sans club", dt >= 2.3 and dt <= 3.2)
	tirer(1.5, jeu.angle)
	await attendre(func(): return jeu.tour == 0, 25.0)
	verifier("alternance : retour a J1", jeu.tour == 0 and a.coups == 1 and b.coups == 1)
	await pret()
	tirer(1.5, jeu.angle)
	await attendre(func(): return jeu.tour == 1, 25.0)
	jeu.charger(1)
	await frames(30)
	var ecart: Vector3 = jeu.joueurs[1].balle.global_position - jeu.joueurs[0].balle.global_position
	verifier("nouveau trou : J1 recommence meme si J2 etait au tour", jeu.tour == 0 and jeu.index == 1 and a.coups == 0 and b.coups == 0)
	verifier("nouveau trou : balles de nouveau de part et d'autre du depart", absf(ecart.length() - 0.6) < 0.05 and jeu.joueurs[0].balle.global_position.distance_to(jeu.depart_de(0)) < 0.1)


func t_choc(impulsion: float) -> void:
	await lancer(2)
	var b = jeu.joueurs[1]
	poser(0, 0.0, -2.0)
	poser(1, 0.0, -3.6)
	await frames(60)
	var r: Dictionary = await choc(impulsion)
	decrire("choc de face, impulsion %.1f" % impulsion, r)
	verifier("choc %.1f : il y a eu contact" % impulsion, r.contact > 0)
	verifier("choc %.1f : B repart plus vite que A" % impulsion, r.vb.length() > r.va.length())
	verifier("choc %.1f : B recoit plus de la moitie de la vitesse de A" % impulsion, r.vb.length() > 0.5 * r.va_avant)
	verifier("choc %.1f : B est parti vers l'avant" % impulsion, r.vb.z < 0.0)
	verifier("choc %.1f : aucun passage a travers" % impulsion, r.dmin > 0.25)
	verifier("choc %.1f : les deux balles au sol apres l'arret" % impulsion, absf(r.ya - SOL) < 0.06 and absf(r.yb - SOL) < 0.06)
	verifier("choc %.1f : le tour passe a J2" % impulsion, jeu.tour == 1 and b.coups == 0)


func t_choc_decale() -> void:
	await lancer(2)
	poser(0, 0.0, -2.0)
	poser(1, 0.2, -3.6)
	await frames(60)
	var r: Dictionary = await choc(2.0)
	decrire("choc decale de 0,2", r)
	verifier("choc decale : contact", r.contact > 0)
	verifier("choc decale : les balles partent de part et d'autre", r.vb.x > 0.1 and r.va.x < -0.1)
	verifier("choc decale : aucun passage a travers", r.dmin > 0.25)


func t_choc_deja_en_mouvement() -> void:
	await lancer(2)
	var a = jeu.joueurs[0]
	var b = jeu.joueurs[1]
	poser(0, 0.0, -2.0)
	poser(1, 0.0, -3.8)
	await frames(60)
	await pret()
	tirer(2.0)
	await frames(3)
	b.balle.linear_velocity = Vector3(0, 0, -0.5)
	var avant := 0.0
	var apres := 0.0
	var contact := -1
	var dmin := 9.0
	var f := 0
	while f < 2400 and jeu.tour == 0:
		await physics_frame
		f += 1
		var d: float = a.balle.global_position.distance_to(b.balle.global_position)
		dmin = minf(dmin, d)
		if contact < 0:
			if d < jeu.DISTANCE_CHOC:
				contact = f
			else:
				avant = b.balle.linear_velocity.length()
		elif f == contact + 8:
			apres = b.balle.linear_velocity.length()
	print("     B deja en mouvement : B avant %.2f, B apres %.2f, dmin %.3f" % [avant, apres, dmin])
	verifier("choc sur une balle deja en mouvement : elle accelere", contact > 0 and apres > avant + 0.3)
	verifier("choc sur une balle deja en mouvement : aucun passage a travers", dmin > 0.25)


# cratere de la map 1 (centre x 0,44, z -17,21, creux de 0,26 m) : le seul vrai relief du jeu
func t_choc_en_pente() -> void:
	await lancer(2)
	poser(1, 0.44, -17.21, 0.0)
	poser(0, 0.44, -14.6)
	await frames(120)
	var fond: float = jeu.joueurs[1].balle.global_position.y
	verifier("pente : B repose au fond du cratere", fond < 0.0 and jeu.joueurs[1].balle.arretee())
	var r: Dictionary = await choc(2.0)
	decrire("choc dans le cratere", r)
	verifier("pente : contact", r.contact > 0)
	verifier("pente : B recoit de la vitesse", r.vb.length() > 0.3)
	verifier("pente : aucun passage a travers", r.dmin > 0.25)
	verifier("pente : au repos les balles ne se chevauchent pas", r.d_fin > 0.38)
	verifier("pente : le tour passe malgre le cratere", jeu.tour == 1)


# les deux balles lachees de part et d'autre du cratere se rejoignent au fond : rien d'autre que l'arbitre ne les separe
func t_cratere_deux_balles() -> void:
	await lancer(2)
	var a = jeu.joueurs[0]
	var b = jeu.joueurs[1]
	poser(0, 0.44, -16.45, 0.15)
	poser(1, 0.44, -17.95, 0.15)
	var dmin := 9.0
	for i in range(1200):
		await physics_frame
		dmin = minf(dmin, a.balle.global_position.distance_to(b.balle.global_position))
	var d: float = a.balle.global_position.distance_to(b.balle.global_position)
	print("     deux balles lachees sur les bords du cratere : dmin %.3f, distance apres 10 s %.3f, vitesses %.3f %.3f" % [dmin, d, a.balle.linear_velocity.length(), b.balle.linear_velocity.length()])
	verifier("cratere a deux balles : jamais enfoncees l'une dans l'autre", dmin > 0.3)
	verifier("cratere a deux balles : au repos sans chevauchement", d > 0.38 and a.balle.arretee() and b.balle.arretee())


func t_eau_propre() -> void:
	await lancer(2, 2)
	var a = jeu.joueurs[0]
	poser(0, -0.45, -6.5)
	poser(1, 1.5, -6.5)
	await frames(60)
	await pret()
	var avant: Vector3 = a.balle.global_position
	tirer(2.0)
	await attendre(func(): return a.coups == 2, 10.0)
	verifier("eau de sa propre balle : +1 coup (le tir et la penalite)", a.coups == 2)
	verifier("eau de sa propre balle : message de penalite", jeu.hud.message.text.begins_with("Eau") and jeu.hud.message.text.contains("1 coup"))
	await frames(60)
	verifier("eau de sa propre balle : retour au dernier coup", plat(a.balle.global_position - avant) < 0.1)
	await attendre(func(): return jeu.tour == 1, 25.0)
	verifier("eau de sa propre balle : le tour passe ensuite a J2", jeu.tour == 1 and a.coups == 2 and a.total == 0)


func t_eau_poussee() -> void:
	await lancer(2, 2)
	var a = jeu.joueurs[0]
	var b = jeu.joueurs[1]
	poser(0, -0.45, -6.9)
	poser(1, -0.45, -8.3)
	# le dernier coup de J2 est ailleurs : le retour doit viser le repos, pas lui
	jeu.joueurs[1].dernier_coup = Vector3(1.5, SOL, -2.0)
	await frames(60)
	await pret()
	var repos: Vector3 = b.balle.global_position
	tirer(1.6)
	var tombee := await attendre(func(): return jeu.hud.message.text.begins_with("Eau"), 10.0)
	verifier("eau poussee : la balle poussee tombe a l'eau", tombee)
	verifier("eau poussee : message sans penalite", jeu.hud.message.text.contains("sans pénalité"))
	verifier("eau poussee : aucun coup pour J2", b.coups == 0 and b.total == 0)
	verifier("eau poussee : J1 garde son seul coup", a.coups == 1)
	await attendre(func(): return jeu.tour == 1, 25.0)
	var ecart: float = plat(b.balle.global_position - repos)
	var d_ab: float = plat(a.balle.global_position - b.balle.global_position)
	print("     balle poussee revenue a %.2f m de son repos, a %.2f m de l'autre balle" % [ecart, d_ab])
	verifier("eau poussee : retour pres de son repos, pas de son dernier coup", ecart < 1.0 and plat(b.balle.global_position - b.dernier_coup) > 2.0)
	verifier("eau poussee : pas posee sur l'autre balle", d_ab > 0.4)
	verifier("eau poussee : au sol", absf(b.balle.global_position.y - SOL) < 0.06)
	verifier("eau poussee : J2 n'a toujours aucun coup", b.coups == 0)


func t_respawn_sur_autre_balle() -> void:
	await lancer(2, 2)
	var a = jeu.joueurs[0]
	var b = jeu.joueurs[1]
	poser(0, -0.45, -6.5)
	poser(1, 1.5, -6.5)
	await frames(60)
	await pret()
	var depart_tir: Vector3 = a.balle.global_position
	tirer(2.0)
	await frames(20)
	poser(1, depart_tir.x, depart_tir.z)
	await frames(3)
	var pb: Vector3 = b.balle.global_position
	await attendre(func(): return a.coups == 2, 10.0)
	await frames(90)
	var d: float = plat(a.balle.global_position - b.balle.global_position)
	print("     respawn d'eau avec l'autre balle sur le dernier coup : a %.3f m" % d)
	verifier("respawn : l'eau ramene la balle pres du dernier coup, sans se poser sur l'autre", d >= 0.41 and d < 0.6)
	verifier("respawn : l'autre balle n'est pas ejectee", b.balle.global_position.distance_to(pb) < 0.1)
	verifier("respawn : au sol", absf(a.balle.global_position.y - SOL) < 0.06)

	await attendre(func(): return jeu.tour == 1, 25.0)
	await pret()
	var autre: Vector3 = a.balle.global_position
	jeu.poser_balle(autre + Vector3(0.1, 0.0, 0.05))
	await frames(90)
	var d2: float = plat(jeu.balle.global_position - autre)
	verifier("poser_balle sur l'autre balle : decalee d'au moins 0,41 m", d2 >= 0.41 and d2 < 0.6)
	verifier("poser_balle sur l'autre balle : l'autre n'est pas ejectee", plat(a.balle.global_position - autre) < 0.03)
	verifier("poser_balle sur l'autre balle : au sol et arretee", absf(jeu.balle.global_position.y - SOL) < 0.06 and jeu.balle.arretee())
	var libre := Vector3(0.0, SOL, -3.0)
	jeu.poser_balle(libre)
	await frames(60)
	verifier("poser_balle loin de l'autre : exactement au point demande", plat(jeu.balle.global_position - libre) < 0.05)
	jeu.poser_balle(jeu.depart)
	await frames(60)
	verifier("ordre depart : retour au depart de son joueur, pas au marqueur", plat(jeu.balle.global_position - jeu.depart_de(1)) < 0.05)


func t_trou_pousse() -> void:
	await lancer(2)
	# le vent de face de la map 1 renvoie ces putts courts : on teste le score du duel, pas le vent
	jeu.find_child("Vent", true, false).gravity_space_override = Area3D.SPACE_OVERRIDE_DISABLED
	var a = jeu.joueurs[0]
	var b = jeu.joueurs[1]
	poser(0, 0.0, -18.3)
	poser(1, 0.0, -18.9)
	await frames(60)
	await pret()
	tirer(1.0)
	var dedans := await attendre(func(): return b.fini, 10.0)
	verifier("trou pousse : la balle poussee est validee pour J2", dedans)
	verifier("trou pousse : comptee un coup alors qu'il n'en a joue aucun", b.coups == 1 and b.total == 1)
	verifier("trou pousse : balle rangee (gelee, cachee)", b.balle.freeze and not b.balle.visible)
	verifier("trou pousse : J1 n'a pas fini et le trou n'est pas termine", not a.fini and not jeu.trou_fait and a.coups == 1)
	await attendre(func(): return not jeu.a_passer, 25.0)
	verifier("trou pousse : J1 continue seul, sans passage de club", jeu.tour == 0 and not jeu.en_passage)
	await pret()
	verifier("trou pousse : J1 peut rejouer", jeu.peut_jouer())
	poser(0, 0.0, -18.7)
	await frames(60)
	await pret()
	tirer(0.9)
	await attendre(func(): return a.fini, 10.0)
	verifier("trou : J1 entre aussi, 2 coups", a.fini and a.coups == 2 and a.total == 2)
	verifier("trou : trou termine quand les deux ont fini", jeu.trou_fait)
	verifier("trou : bandeau avec les deux scores", jeu.hud.annonce.text == "J1 2 — J2 1")
	await create_timer(2.2).timeout
	var c: Vector3 = jeu.joueurs[1].balle.global_position - jeu.joueurs[0].balle.global_position
	verifier("trou suivant : map 2, J1 commence, totaux gardes", jeu.index == 1 and jeu.tour == 0 and a.total == 2 and b.total == 1 and a.coups == 0 and b.coups == 0 and not a.fini and not b.fini)
	verifier("trou suivant : balles de nouveau jouables", a.balle.visible and b.balle.visible and not a.balle.freeze and not b.balle.freeze and absf(c.length() - 0.6) < 0.05)


func t_plafond() -> void:
	await lancer(2)
	var a = jeu.joueurs[0]
	var b = jeu.joueurs[1]
	await pret()
	a.coups = 5
	tirer(0.9)
	await attendre(func(): return a.fini, 25.0)
	verifier("plafond : balle arretee au 6e coup, ramassee", a.fini and a.coups == 6 and a.total == 6)
	verifier("plafond : balle rangee (gelee, cachee)", a.balle.freeze and not a.balle.visible)
	verifier("plafond : bandeau Ramassee", jeu.hud.annonce.text.begins_with("Ramassée"))
	verifier("plafond : J2 prend la main, pas fini", jeu.tour == 1 and not b.fini)
	await pret()
	var pa: Vector3 = a.balle.global_position
	poser(1, pa.x, pa.z + 1.2)
	await frames(60)
	await pret()
	tirer(1.2)
	var passe := await attendre(func(): return b.balle.global_position.z < pa.z - 0.5, 8.0)
	verifier("plafond : la balle ramassee ne gene pas l'autre", passe)
	await attendre(func(): return not jeu.a_passer, 25.0)
	verifier("plafond : J2 reste seul au tour, sans passage de club", jeu.tour == 1 and not jeu.en_passage)

	await lancer(2)
	a = jeu.joueurs[0]
	await pret()
	a.coups = 6
	tirer(0.9)
	await attendre(func(): return a.fini, 25.0)
	verifier("plafond : au 7e coup, compte 6 quand meme", a.fini and a.coups == 6 and a.total == 6)

	await lancer(2)
	a = jeu.joueurs[0]
	await pret()
	a.coups = 4
	tirer(0.9)
	await attendre(func(): return jeu.tour == 1, 25.0)
	verifier("plafond : pas de ramassage avant 6 coups", not a.fini and a.coups == 5 and a.balle.visible)


func t_tour_bloque() -> void:
	await lancer(2)
	var a = jeu.joueurs[0]
	var b = jeu.joueurs[1]
	await pret()
	tirer(0.8)
	verifier("tour bloque : compteur arme a 12 s", is_equal_approx(jeu.compte_tour, jeu.DELAI_TOUR))
	var f := 0
	var passe := -1
	while f < 1700:
		await physics_frame
		f += 1
		if jeu.tour == 1:
			passe = f
			break
		if jeu.compte_tour > 0.0:
			b.balle.linear_velocity = Vector3(cos(f * 0.03), 0.0, sin(f * 0.03)) * 0.5
		if f == 1000:
			verifier("tour bloque : a 8 s la balle lente retient encore le tour", jeu.tour == 0 and not b.balle.arretee())
	print("     tour force apres %.2f s" % (passe / float(Engine.physics_ticks_per_second)))
	verifier("tour bloque : le tour passe a 12 s malgre la balle lente", passe >= 1430 and passe <= 1500)
	verifier("tour bloque : balle lente arretee net", b.balle.arretee() and a.balle.arretee())


func t_mains() -> void:
	await lancer(2, 0, [true, false])
	var a = jeu.joueurs[0]
	var b = jeu.joueurs[1]
	verifier("mains : J1 gaucher des le depart", Partie.gaucher and jeu.geste.gaucher and a.gaucher and not b.gaucher)
	await pret()
	admin()._main_voulue = "droite"
	tirer(1.0, jeu.angle)
	await attendre(func(): return jeu.tour == 1, 25.0)
	verifier("mains : le tour de J2 passe a droitier", not Partie.gaucher and not jeu.geste.gaucher)
	verifier("mains : un ordre de main du panel ne saute pas sur le joueur suivant", admin()._main_voulue == "")
	await pret()
	jeu.hud.main.pressed.emit()
	verifier("mains : J2 change de main, J1 garde la sienne", Partie.gaucher and jeu.geste.gaucher and b.gaucher and a.gaucher)
	jeu.hud.main.pressed.emit()
	verifier("mains : J2 de nouveau droitier, J1 garde la sienne", not Partie.gaucher and not b.gaucher and a.gaucher)
	jeu.hud.main.pressed.emit()
	tirer(1.0, jeu.angle)
	await attendre(func(): return jeu.tour == 0, 25.0)
	verifier("mains : retour a J1, sa main (gaucher) revient", Partie.gaucher and jeu.geste.gaucher and a.gaucher and b.gaucher)
	verifier("mains : Partie.gauchers du menu n'est pas modifie en jeu", Partie.gauchers == [true, false])


func t_solo() -> void:
	await lancer(1, 0, [true, false])
	var a = jeu.joueurs[0]
	verifier("solo : un seul joueur, main du menu", jeu.joueurs.size() == 1 and a.gaucher and Partie.gaucher)
	verifier("solo : aucune exception de collision", a.balle.get_collision_exceptions().is_empty())
	verifier("solo : balle blanche d'origine", a.balle.get_node("Mesh").material_override == null)
	verifier("solo : detection auto des sons gardee", sons().auto_detection)
	verifier("solo : hud solo, pas de hud duel", jeu.hud.infos.visible and not jeu.hud.duel.visible)
	await pret()
	a.coups = 8
	tirer(0.9)
	verifier("solo : le tir ne declenche pas de passage de tour", not jeu.a_passer and jeu.ticks_tir == 0)
	await frames(60)
	await attendre(func(): return a.balle.arretee(), 25.0)
	await frames(30)
	verifier("solo : aucun plafond a 9 coups", not a.fini and a.coups == 9 and a.balle.visible and not a.balle.freeze)
	verifier("solo : pas de passage de club", not jeu.en_passage and jeu.tour == 0)
	await pret()
	verifier("solo : rejouable aussitot", jeu.peut_jouer())
	await lancer(2)
	await lancer(1)
	verifier("retour solo : detection auto remise apres un duel", sons().auto_detection)


func tester() -> void:
	await t_depart()
	await t_alternance()
	await t_choc(1.1)
	await t_choc(2.0)
	await t_choc(4.5)
	await t_choc_decale()
	await t_choc_deja_en_mouvement()
	await t_choc_en_pente()
	await t_cratere_deux_balles()
	await t_eau_propre()
	await t_eau_poussee()
	await t_respawn_sur_autre_balle()
	await t_trou_pousse()
	await t_plafond()
	await t_tour_bloque()
	await t_mains()
	await t_solo()
	jeu.queue_free()
	await process_frame
	verifier("sortie de jeu : detection auto des sons rendue", sons().auto_detection)
	quit(1 if echecs else 0)
