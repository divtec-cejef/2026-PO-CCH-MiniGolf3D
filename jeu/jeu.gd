extends Node3D

const MAPS := [
	"res://maps/map_1.tscn",
	"res://maps/map_2.tscn",
	"res://maps/map_3.tscn",
	"res://maps/map_4.tscn",
	"res://maps/map_5.tscn",
]

const BALLE := preload("res://balle/balle.tscn")

const PUISSANCE_MAX := 9.0
const VITESSE_CHARGE := 7.0
const PUISSANCE_MIN := 0.6
const VITESSE_VISEE := 1.6
const AMORTI_SABLE := 3.0
const AMORTI_NORMAL := 0.6
const SENS_VISEE := 1.0
# la camera suit la direction visee : trop lente, elle donne une visee molle
const SUIVI_CAMERA := 12.0
# jusqu'ou la camera cherche un point du chemin a regarder, devant la balle
const VUE_CHEMIN := 5.0
const VUE_MIN := 1.5
# pres du trou, l'axe de l'allee peut tourner le dos au trou (balle a son niveau) :
# la visee reste a cet angle (25 deg) du trou au plus
const PROCHE_TROU := 3.0
const ECART_TROU := 0.436
# recentrage de la visee a l'arret de la balle ; le club ne reprend la main qu'apres
const DUREE_RECADRAGE := 0.7
# le joueur doit avoir le temps de se remettre en position avec le club avant le coup suivant
const ATTENTE_REJOUER := 1.0
# duel : une balle qui n'est pas au trou au 6e coup est ramassee
const PLAFOND := 6
# duel : un tour dont une balle roule encore apres ce delai est force a l'arret
const DELAI_TOUR := 12.0
# duel : rebond entre les deux balles, arbitre ici parce que Jolt etale le contact sur
# plusieurs ticks et melange les vitesses lues dans body_entered
const RESTITUTION := 0.85
const DISTANCE_CHOC := 0.4
const CHOC_FRANC := 0.3
# les balles ne se touchent plus pour Jolt : sans ce rappel, un creux les fait se superposer
const RAPPEL := 12.0
const ECART_BALLES := 0.42
const DECALAGE_DEPART := 0.3
# passage du club : 2,5 s au minimum, puis club calme 0,4 s, sinon 6 s au plus
const PASSAGE_MIN := 2.5
const PASSAGE_MAX := 6.0
const PASSAGE_CALME := 0.4


class Joueur:
	var balle: Balle
	var coups := 0
	var total := 0
	var gaucher := false
	var dernier_coup := Vector3.ZERO
	var repos := Vector3.ZERO
	var zones_sable := 0
	var fini := false


@onready var conteneur: Node3D = $MapCourante
@onready var viseur: Node3D = $Viseur
@onready var fleche: MeshInstance3D = $Viseur/Fleche
@onready var camera: Camera3D = $Camera
@onready var hud: Hud = $Hud

var map: Node3D
var joueurs: Array[Joueur] = []
var tour := 0
var balle: Balle:
	get:
		return joueurs[tour].balle
var coups: int:
	get:
		return joueurs[tour].coups
var total: int:
	get:
		return joueurs[tour].total
var dernier_coup: Vector3:
	get:
		return joueurs[tour].dernier_coup
var trou_fait: bool:
	get:
		for j in joueurs:
			if not j.fini:
				return false
		return true
var index := 0
var angle := 0.0
var angle_ref := 0.0
var yaw_ref := 0.0
var puissance := 0.0
var charge := false
var depart := Vector3.ZERO
var perpendiculaire := Vector3.RIGHT
var centre_camera := Vector3.ZERO
var capteur_vu := false
var jouable_avant := false
var ecart_recadrage := 0.0
var recadrage := DUREE_RECADRAGE
var attente := 0.0
var capteur := Clubs.capteur
var geste := TirAuto.new()
var attendre_espace := false
var a_passer := false
var compte_tour := 0.0
var ticks_tir := 0
var en_passage := false
var passage := 0.0
var fin_en_cours := false
var generation := 0
# bloque() lance jusqu'a 25 rayons par visee : relire l'arbre de la map a chacun coutait 2 a 5 ms
var trous: Array[Area3D] = []
var angle_passage := 0.0
# boite « Top 5 » ouverte, lue par le panel
var boite_nom: Node


func _ready() -> void:
	for i in Partie.joueurs:
		var j := Joueur.new()
		j.gaucher = Partie.gauchers[i] if Partie.joueurs == 2 else Partie.gaucher
		joueurs.append(j)
	if joueurs.size() == 2:
		Partie.gaucher = joueurs[0].gaucher
		teinter_fleche(Partie.COULEURS[0])
	Sons.auto_detection = joueurs.size() == 1
	geste.gaucher = Partie.gaucher
	attendre_espace = Input.is_action_pressed("ui_accept")
	hud.changer_main.connect(_changer_main)
	capteur.mesure.connect(_sur_mesure)
	capteur.rupture.connect(geste.interrompre)
	capteur.pause_mesures.connect(geste.suspendre)
	geste.frappe.connect(_sur_geste)
	# -1 = Grand Prix ; sinon index de la map choisie seule dans le menu
	charger(Partie.map_seule if Partie.map_seule >= 0 else 0)


func _exit_tree() -> void:
	Sons.auto_detection = true


func charger(i: int) -> void:
	if map:
		# retire de l'arbre tout de suite : queue_free est differe et la vieille
		# map repondrait encore aux recherches de zones
		conteneur.remove_child(map)
		map.queue_free()

	generation += 1
	index = i
	for j in joueurs:
		j.coups = 0
		j.fini = false
		j.zones_sable = 0
	a_passer = false
	en_passage = false
	fin_en_cours = false

	map = load(MAPS[i]).instantiate()
	conteneur.add_child(map)

	# chaque map embarque une camera d'apercu qui prendrait la main sur celle du jeu
	var apercu := map.get_node_or_null("CameraApercu") as Camera3D
	if apercu:
		apercu.current = false
	camera.make_current()
	# l'SSAO des maps coute ~20 ms par image sur un GPU integre, pour une difference
	# a peine visible : coupe ici plutot que dans chaque .tscn
	for e in map.find_children("*", "WorldEnvironment", true, false):
		e.environment.ssao_enabled = false

	trous = zones("trou")
	brancher_zones()
	depart =(map.get_node("Depart") as Marker3D).global_position
	angle = angle_parcours(depart)
	recadrage = DUREE_RECADRAGE
	perpendiculaire = Vector3.RIGHT.rotated(Vector3.UP, angle)
	for k in joueurs.size():
		poser(joueurs[k], depart_de(k))
	remettre_visee()
	hud.afficher("")
	if joueurs.size() > 1:
		donner_tour(0)
	maj_hud()


func zones(groupe: String) -> Array[Area3D]:
	var res: Array[Area3D] = []
	for n in map.find_children("*", "Area3D", true, false):
		if n.is_in_group(groupe):
			res.append(n as Area3D)
	return res


func brancher_zones() -> void:
	for z in trous:
		z.body_entered.connect(_sur_trou)
	for z in zones("eau"):
		z.body_entered.connect(_sur_eau)
	for z in zones("sable"):
		z.body_entered.connect(_sur_entree_sable)
		z.body_exited.connect(_sur_sortie_sable)


func angle_vers_trou(depuis: Vector3) -> float:
	if trous.is_empty():
		return 0.0
	var v: Vector3 = trous[0].global_position - depuis
	# la fleche pointe vers -Z dans l'espace local du viseur
	return atan2(-v.x, -v.z)


# Les Chemin* (Path3D) suivent le trajet conseille. La camera regarde le point du
# trajet le plus loin visible depuis la balle : jamais un mur, l'eau ou le sable, et
# pas le trou non plus, le joueur garde la visee fine. Sans Chemin, on vise le trou.
func angle_parcours(depuis: Vector3) -> float:
	var axe := angle_axe(depuis)
	var trou := angle_vers_trou(depuis)
	var v := trous[0].global_position - depuis
	if Vector2(v.x, v.z).length() > PROCHE_TROU:
		return axe
	return trou + clampf(wrapf(axe - trou, -PI, PI), -ECART_TROU, ECART_TROU)


func angle_axe(depuis: Vector3) -> float:
	var trou := angle_vers_trou(depuis)
	var chemin := chemin_proche(depuis)
	if chemin == null:
		return trou
	var courbe := chemin.curve
	var d := courbe.get_closest_offset(chemin.to_local(depuis))
	# les Chemin depassent le trou de plusieurs metres : au-dela, on regarderait le mur du fond
	var d_trou := courbe.get_closest_offset(chemin.to_local(trous[0].global_position))
	# balle derriere le trou : on regarde l'allee a l'envers, le trou reste dans le champ
	var t := v_allee(chemin, d_trou)
	if d > d_trou - 0.3:
		return atan2(t.x, t.z)
	var fin := minf(d + VUE_CHEMIN, d_trou)
	# au ras du sol (y = 0) : les zones d'eau ne le depassent que de 5 cm
	var sol := Vector3(depuis.x, 0.03, depuis.z)
	var vu := vu_jusqu_a(chemin, sol, d, fin)
	# collee au mur, la balle bute sur le coin du mur ou le sable a 50 cm et la visee
	# partait en travers de l'allee : on regarde alors depuis le milieu de l'allee
	if vu < d + VUE_MIN:
		var milieu := chemin.to_global(courbe.sample_baked(d))
		sol = Vector3(milieu.x, 0.03, milieu.z)
		vu = vu_jusqu_a(chemin, sol, d, fin)
	if vu < 0.0:
		return trou
	if vu >= fin and fin >= d_trou:
		return atan2(-t.x, -t.z)
	var v := chemin.to_global(courbe.sample_baked(vu)) - sol
	v.y = 0.0
	if v.length() < 0.1:
		return trou
	return atan2(-v.x, -v.z)


# offset du trajet le plus loin visible depuis de, -1 si rien
func vu_jusqu_a(chemin: Path3D, de: Vector3, d: float, fin: float) -> float:
	var vu := -1.0
	while true:
		var p := chemin.to_global(chemin.curve.sample_baked(minf(d, fin)))
		p.y = de.y
		if bloque(de, p):
			return vu
		vu = minf(d, fin)
		if d >= fin:
			return vu
		d += 0.25
	return vu


# sens de l'allee au niveau du trou, vers l'avant
func v_allee(chemin: Path3D, d_trou: float) -> Vector3:
	var courbe := chemin.curve
	return chemin.to_global(courbe.sample_baked(d_trou + 0.3)) - chemin.to_global(courbe.sample_baked(d_trou - 0.3))


# la map 5 a un trajet de chaque cote de l'ile : on suit celui de la balle
func chemin_proche(depuis: Vector3) -> Path3D:
	var res: Path3D = null
	var ecart := INF
	for c in map.get_children():
		if c is Path3D and c.name.begins_with("Chemin"):
			var e: float = c.to_global(c.curve.get_closest_point(c.to_local(depuis))).distance_to(depuis)
			if e < ecart:
				ecart = e
				res = c
	return res


# murs, eau ou sable entre deux points
func bloque(de: Vector3, a: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(de, a)
	q.collide_with_areas = true
	var sauf: Array[RID] = []
	# au premier chargement, la visee est calculee avant que les balles existent
	for j in joueurs:
		if j.balle:
			sauf.append(j.balle.get_rid())
	for z in trous:
		sauf.append(z.get_rid())
	q.exclude = sauf
	return not get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func depart_de(k: int) -> Vector3:
	if joueurs.size() == 1:
		return depart
	return depart + perpendiculaire * (-DECALAGE_DEPART if k == 0 else DECALAGE_DEPART)


# l'ordre "depart" du panel passe le marqueur nu : le joueur garde son decalage
func poser_balle(p: Vector3) -> void:
	var j := joueurs[tour]
	if joueurs.size() > 1 and p == depart:
		p = depart_de(tour)
	poser(j, place_libre(p, j))
	remettre_visee()


func poser(j: Joueur, p: Vector3) -> void:
	var pos := p + Vector3.UP * 0.05
	if j.balle == null:
		j.balle = BALLE.instantiate()
		j.balle.position = pos
		add_child(j.balle)
		for autre in joueurs:
			if autre != j and autre.balle:
				j.balle.add_collision_exception_with(autre.balle)
				autre.balle.add_collision_exception_with(j.balle)
		if joueurs.size() > 1:
			j.balle.teinter(Partie.COULEURS[joueurs.find(j)])
	else:
		j.balle.replacer(pos)
	j.balle.freeze = false
	j.balle.visible = true
	j.balle.linear_damp = AMORTI_NORMAL
	j.dernier_coup = pos
	j.repos = pos


func remettre_visee() -> void:
	attente = 0.0
	centre_camera = balle.global_position
	puissance = 0.0
	charge = false
	ancrer_visee()


# l'exception de collision supprime l'ejection : sans elle, un respawn sur l'autre
# balle la projetterait. On decale donc sur un des 8 points a ECART_BALLES de elle.
func place_libre(p: Vector3, j: Joueur) -> Vector3:
	for autre in joueurs:
		if autre == j or autre.fini or autre.balle == null:
			continue
		var c := autre.balle.global_position
		if Vector2(p.x - c.x, p.z - c.z).length() >= ECART_BALLES:
			continue
		var sol := Vector3(c.x, c.y - 0.17, c.z)
		for k in 8:
			var q := sol + Vector3.RIGHT.rotated(Vector3.UP, k * PI / 4.0) * ECART_BALLES
			if bloque(sol, q):
				continue
			var r := PhysicsRayQueryParameters3D.create(q + Vector3.UP * 0.5, q + Vector3.DOWN)
			r.exclude = [joueurs[0].balle.get_rid(), joueurs[1].balle.get_rid()]
			var touche := get_world_3d().direct_space_state.intersect_ray(r)
			if not touche.is_empty():
				return touche.position + Vector3.UP * 0.2
	return p


func teinter_fleche(c: Color) -> void:
	var m: StandardMaterial3D = fleche.mesh.material.duplicate()
	m.albedo_color = c
	m.emission = c
	fleche.material_override = m


func donner_tour(i: int, note := "") -> void:
	var change := i != tour
	tour = i
	a_passer = false
	attente = 0.0
	if not change:
		return
	Partie.gaucher = joueurs[i].gaucher
	geste.choisir_main(Partie.gaucher)
	if not capteur.actif() or not capteur.brut_disponible:
		geste.annuler()
	geste.calme_passage = 0.0
	Admin.annuler_main()
	teinter_fleche(Partie.COULEURS[i])
	maj_hud()
	hud.bandeau(note + "JOUEUR %d" % (i + 1), Partie.COULEURS[i])
	hud.afficher("Passe le club au joueur %d, puis tiens-le immobile" % (i + 1))
	charge = false
	puissance = 0.0
	attendre_espace = Input.is_action_pressed("ui_accept")
	en_passage = true
	passage = 0.0
	# les balles sont arretees pendant le passage : la cible ne bouge pas
	angle_passage = angle_parcours(balle.global_position)


# la visee du club est relative : on retient ou pointait le club quand la balle
# a ete posee, et l'angle du jeu suit les ecarts a partir de la
func ancrer_visee() -> void:
	angle_ref = angle
	yaw_ref = geste.yaw


func recentrer() -> void:
	ancrer_visee()
	ecart_recadrage = wrapf(angle_parcours(balle.global_position) - angle, -PI, PI)
	recadrage = 0.0


func arretees() -> bool:
	for j in joueurs:
		if not j.fini and not j.balle.arretee():
			return false
	return true


func peut_jouer() -> bool:
	return not trou_fait and not a_passer and not en_passage and arretees() and attente <= 0.0


func direction() -> Vector3:
	return Vector3(0, 0, -1).rotated(Vector3.UP, angle)


func _process(delta: float) -> void:
	if Input.is_action_just_pressed("ui_cancel"):
		get_tree().change_scene_to_file("res://menu/menu.tscn")
		return

	# le club se tait pendant sa calibration et en revient avec une visee remise a
	# zero : sans reancrer, l'angle du jeu sauterait d'un ecart arbitraire
	var vu := capteur.actif() and capteur.brut_disponible
	if vu and not capteur_vu:
		ancrer_visee()
	capteur_vu = vu

	viseur.global_position = balle.global_position

	var tombee := false
	for j in joueurs:
		if not j.fini and j.balle.global_position.y < -12.0:
			penalite(j)
			tombee = tombee or j == joueurs[tour]
	if tombee:
		return

	if en_passage:
		passage += delta
		var calme := not vu or geste.calme_passage >= PASSAGE_CALME
		if (passage >= PASSAGE_MIN and calme) or passage >= PASSAGE_MAX:
			en_passage = false
			hud.afficher("")

	if attente > 0.0:
		attente = attente - delta if balle.arretee() else ATTENTE_REJOUER
	var jouable := peut_jouer()
	hud.maj_main(Partie.gaucher, jouable and not geste.verrouille())
	if attendre_espace and not Input.is_action_pressed("ui_accept"):
		attendre_espace = false
	var nouveau_coup := jouable and not jouable_avant
	jouable_avant = jouable
	viseur.visible = jouable
	if not jouable:
		if en_passage:
			angle = lerp_angle(angle, angle_passage, minf(delta * 4.0, 1.0))
		suivre_camera(delta)
		return

	# la visee suit le club 1:1 : sans ce recentrage, suivre un parcours qui tourne
	# obligerait le joueur a tourner avec lui, jusqu'a finir dos a l'ecran
	if nouveau_coup:
		recentrer()

	var verrou := vu and geste.verrouille()
	if not verrou:
		# c'est la reference qui tourne : fleche et camera bougent ensemble et le club
		# vise par-dessus. Avance ici plutot qu'en Tween, pour rester fige pendant un
		# swing : le tir part de angle_ref, il doit valoir ce qui etait affiche
		if recadrage < DUREE_RECADRAGE:
			var fait := smoothstep(0.0, DUREE_RECADRAGE, recadrage)
			recadrage = minf(recadrage + delta, DUREE_RECADRAGE)
			angle_ref += ecart_recadrage * (smoothstep(0.0, DUREE_RECADRAGE, recadrage) - fait)
			# un club qui bouge pendant le recadrage le decalait : son zero suit le
			# joueur jusqu'au bout, il repart de sa position du moment
			yaw_ref = geste.yaw
		angle = angle_ref
		if vu:
			angle += deg_to_rad(geste.yaw - yaw_ref) * SENS_VISEE
	viseur.rotation.y = angle
	# la camera tourne seule pendant le recadrage : la fleche n'apparait qu'une fois en place
	viseur.visible = recadrage >= DUREE_RECADRAGE
	suivre_camera(delta)
	# Le clavier ne doit pas contourner le verrou pendant un swing ou la remise au repos.
	if verrou:
		hud.maj_jauge(geste.force)
		return

	# les fleches restent actives meme avec le club : de quoi rattraper une
	# visee qui a derive sans avoir a recalibrer en pleine partie. Bloquees pendant le
	# recadrage : une fleche tenue au moment ou la balle s'arrete l'annulait d'office
	var libre := recadrage >= DUREE_RECADRAGE
	if libre and Input.is_action_pressed("ui_left"):
		angle += VITESSE_VISEE * delta
		yaw_ref = geste.yaw
		angle_ref = angle
	if libre and Input.is_action_pressed("ui_right"):
		angle -= VITESSE_VISEE * delta
		yaw_ref = geste.yaw
		angle_ref = angle

	if Input.is_action_pressed("ui_accept") and not attendre_espace:
		charge = true
		puissance = min(puissance + VITESSE_CHARGE * delta, PUISSANCE_MAX)
	elif charge:
		charge = false
		# un simple tap ne doit pas gaspiller un coup
		if puissance >= PUISSANCE_MIN:
			tirer()
		puissance = 0.0

	var ratio := puissance / PUISSANCE_MAX
	fleche.scale.z = 1.6 + ratio * 2.4
	incliner_fleche()
	fleche.position.z = -(0.35 + fleche.scale.z * 0.5)

	# la jauge suit la puissance estimee avec la vitesse de rotation
	if vu and not charge:
		ratio = geste.force
	hud.maj_jauge(ratio)


# La fleche est une planche droite posee au ras du sol : sur une motte, elle passait
# sous le relief. On la releve (en pivotant autour de son debut) juste assez pour
# passer au-dessus. Seules les mottes declarees par la map comptent : dans un
# creux, elle reste cachee, c'est voulu (difficulte).
func incliner_fleche() -> void:
	var longueur := fleche.scale.z
	var debut := 0.35
	var base := viseur.global_position.y - 0.17
	var pente := 0.0
	var d := debut + 0.1
	while d <= debut + longueur:
		var p := viseur.global_position + direction() * d
		var sol := hauteur_relief(p)
		if sol > 0.0:
			# la fleche pivote autour de son debut, pas autour de la balle
			pente = maxf(pente, atan2(sol + 0.06 - base, d - debut))
		d += 0.1
	fleche.rotation.x = pente
	fleche.position = Vector3(0, -0.17 + sin(pente) * longueur * 0.5,
		-(debut + cos(pente) * longueur * 0.5))


# Hauteur du relief sous p, pour les mottes declarees dans la metadonnee "mottes"
# de la map : x, z, rayon, hauteur (calotte spherique), a la suite.
func hauteur_relief(p: Vector3) -> float:
	var mottes: PackedFloat32Array = map.get_meta("mottes", PackedFloat32Array())
	var haut := 0.0
	for i in range(0, mottes.size() - 3, 4):
		var rayon := mottes[i + 2]
		var h := mottes[i + 3]
		var r := Vector2(p.x - mottes[i], p.z - mottes[i + 1]).length()
		if r < rayon:
			var grand := (rayon * rayon + h * h) / (2.0 * h)
			haut = maxf(haut, sqrt(grand * grand - r * r) - (grand - h))
	return haut


func tirer() -> void:
	var j := joueurs[tour]
	j.dernier_coup = j.balle.global_position
	if joueurs.size() > 1:
		for o in joueurs:
			if not o.fini:
				o.repos = o.balle.global_position
		a_passer = true
		compte_tour = DELAI_TOUR
		ticks_tir = 2
		Sons.frappe()
	j.balle.apply_central_impulse(direction() * puissance)
	attente = ATTENTE_REJOUER
	j.coups += 1
	hud.afficher("")
	maj_hud()


func _physics_process(delta: float) -> void:
	if joueurs.size() < 2:
		return
	arbitrer()
	if not a_passer:
		return
	compte_tour -= delta
	if compte_tour <= 0.0:
		for j in joueurs:
			if not j.fini and j.balle.linear_velocity.length() < 1.0:
				j.balle.replacer(j.balle.global_position)
	# l'impulsion n'est appliquee qu'au pas physique suivant : la balle semble encore arretee
	if ticks_tir > 0:
		ticks_tir -= 1
		return
	if arretees():
		conclure_tour()


func arbitrer() -> void:
	var a := joueurs[0]
	var b := joueurs[1]
	if a.fini or b.fini:
		return
	var d := b.balle.global_position - a.balle.global_position
	if d.length() >= DISTANCE_CHOC:
		return
	var n := d.normalized()
	var rel := (a.balle.linear_velocity - b.balle.linear_velocity).dot(n)
	var rebond := RESTITUTION if rel > CHOC_FRANC else 0.0
	var dv := maxf((1.0 + rebond) * rel, (DISTANCE_CHOC - d.length()) * RAPPEL + rel)
	if dv <= 0.0:
		return
	var impulsion := n * dv * 0.5 * a.balle.mass
	a.balle.apply_central_impulse(-impulsion)
	b.balle.apply_central_impulse(impulsion)
	if rel > CHOC_FRANC:
		Sons.frappe()


func conclure_tour() -> void:
	a_passer = false
	var note := ""
	for j in joueurs:
		if not j.fini and j.coups >= PLAFOND:
			ramasser(j)
			note = "Ramassée — "
	if trou_fait:
		fin_trou(note)
		return
	var autre := 1 - tour
	donner_tour(tour if joueurs[autre].fini else autre, note)


func ramasser(j: Joueur) -> void:
	j.fini = true
	j.coups = PLAFOND
	j.total += j.coups
	j.balle.freeze = true
	j.balle.visible = false
	maj_hud()


func _changer_main() -> void:
	if not peut_jouer() or geste.verrouille():
		return
	Partie.gaucher = not Partie.gaucher
	joueurs[tour].gaucher = Partie.gaucher
	geste.choisir_main(Partie.gaucher)
	if not capteur.actif() or not capteur.brut_disponible:
		geste.annuler()
	charge = false
	puissance = 0.0
	attendre_espace = Input.is_action_pressed("ui_accept")
	ancrer_visee()
	hud.maj_main(Partie.gaucher, not geste.verrouille())


func suivre_camera(delta: float) -> void:
	var cible := balle.global_position
	# Lisser le suivi de la balle, pas la rotation demandee par le joueur.
	centre_camera = centre_camera.lerp(cible, min(delta * SUIVI_CAMERA, 1.0))
	camera.global_position = centre_camera - direction() * 3.8 + Vector3.UP * 3.0
	camera.look_at(centre_camera + Vector3.UP * 0.35, Vector3.UP)


# la balle du joueur qui frappe paie un coup ; une balle poussee revient a son repos
func penalite(j: Joueur) -> void:
	j.zones_sable = 0
	j.balle.linear_damp = AMORTI_NORMAL
	if j == joueurs[tour]:
		j.coups += 1
		j.balle.replacer(place_libre(j.dernier_coup, j))
		hud.afficher("Eau — 1 coup de pénalité")
	else:
		j.balle.replacer(place_libre(j.repos, j))
		hud.afficher("Eau — balle replacée, sans pénalité")
	maj_hud()


func maj_hud() -> void:
	if joueurs.size() == 1:
		hud.maj(index + 1, MAPS.size(), coups, total)
		return
	var par_joueur := []
	var totaux := []
	for j in joueurs:
		par_joueur.append(j.coups)
		# le total suit les coups du trou en cours au lieu d'attendre qu'il soit fini
		totaux.append(j.total if j.fini else j.total + j.coups)
	hud.maj_duel(index + 1, MAPS.size(), par_joueur, totaux, tour)


func joueur_de(corps: Node3D) -> Joueur:
	for j in joueurs:
		if j.balle == corps:
			return j
	return null


func _sur_trou(corps: Node3D) -> void:
	var j := joueur_de(corps)
	if j == null or j.fini:
		return
	var duel := joueurs.size() > 1
	j.fini = true
	if duel:
		j.coups = maxi(j.coups, 1)
	j.total += j.coups
	j.balle.freeze = true
	if duel:
		j.balle.visible = false
	viseur.visible = false
	hud.afficher("")  # la bannière du module Sons annonce le score
	maj_hud()
	if duel:
		Sons.score(j.coups, -1, "J%d — " % (joueurs.find(j) + 1))
		Sons.reinitialiser()
	if trou_fait:
		await fin_trou()


# un seul passage par trou, meme si les deux balles finissent presque ensemble
func fin_trou(note := "") -> void:
	if fin_en_cours:
		return
	fin_en_cours = true
	a_passer = false
	var duel := joueurs.size() > 1
	var g := generation
	if duel:
		var lignes: Array[String] = []
		for k in joueurs.size():
			lignes.append("J%d %d" % [k + 1, joueurs[k].coups])
		hud.bandeau(note + " — ".join(lignes), Color.WHITE)
	await get_tree().create_timer(1.6).timeout
	# une autre map chargee pendant l'attente a deja remis le trou a zero
	if g != generation:
		return
	if Partie.map_seule >= 0:
		if duel:
			await resultat_duel()
		else:
			await _enregistrer_score("map_%d" % (Partie.map_seule + 1), coups)
		get_tree().change_scene_to_file("res://menu/menu.tscn")
	elif index + 1 < MAPS.size():
		charger(index + 1)
	else:
		if duel:
			await resultat_duel()
		else:
			hud.afficher("Parcours terminé — %d coups au total" % total)
			await get_tree().create_timer(1.5).timeout
			await _enregistrer_score("grand_prix", total)
		get_tree().change_scene_to_file("res://menu/menu.tscn")


func resultat_duel() -> void:
	var t1 := joueurs[0].total
	var t2 := joueurs[1].total
	var titre := "Égalité" if t1 == t2 else "Joueur %d gagne" % (1 if t1 < t2 else 2)
	await hud.resultat(titre, "Joueur 1 : %d coups      Joueur 2 : %d coups" % [t1, t2])


func _sur_eau(corps: Node3D) -> void:
	var j := joueur_de(corps)
	if j == null or j.fini:
		return
	penalite(j)


func _sur_entree_sable(corps: Node3D) -> void:
	var j := joueur_de(corps)
	if j == null:
		return
	j.zones_sable += 1
	j.balle.linear_damp = AMORTI_SABLE


func _sur_sortie_sable(corps: Node3D) -> void:
	var j := joueur_de(corps)
	if j == null:
		return
	j.zones_sable = max(j.zones_sable - 1, 0)
	if j.zones_sable == 0:
		j.balle.linear_damp = AMORTI_NORMAL


## Si le score entre au top 10, demande le nom du joueur et l'enregistre.
func _enregistrer_score(cle: String, valeur: int) -> void:
	if not Scores.qualifie(cle, valeur):
		return
	boite_nom = preload("res://menu/saisie_nom.tscn").instantiate()
	add_child(boite_nom)
	var nom: String = await boite_nom.valide
	boite_nom = null
	Scores.ajouter(cle, nom, valeur)


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_C:
		if capteur.actif() and capteur.brut_disponible and peut_jouer():
			geste.commencer()
			charge = false
			puissance = 0.0
			ancrer_visee()


func _sur_mesure(gyro: Vector3, accel: Vector3, dt: float) -> void:
	geste.mesurer(gyro, accel, dt, peut_jouer())


func _sur_geste(ratio: float, yaw_verrouille: float) -> void:
	if not peut_jouer():
		return
	# On utilise explicitement la direction verrouillee, meme entre deux images.
	angle = angle_ref + deg_to_rad(yaw_verrouille - yaw_ref) * SENS_VISEE
	puissance = lerpf(PUISSANCE_MIN, PUISSANCE_MAX, ratio)
	tirer()
	puissance = 0.0
