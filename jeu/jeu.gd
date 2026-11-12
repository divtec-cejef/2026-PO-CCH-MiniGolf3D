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
const VUE_CHEMIN := 6.0
# recentrage de la visee a l'arret de la balle ; le club ne reprend la main qu'apres
const DUREE_RECADRAGE := 0.7
# le joueur doit avoir le temps de se remettre en position avec le club avant le coup suivant
const ATTENTE_REJOUER := 1.0

@onready var conteneur: Node3D = $MapCourante
@onready var viseur: Node3D = $Viseur
@onready var fleche: MeshInstance3D = $Viseur/Fleche
@onready var camera: Camera3D = $Camera
@onready var hud: Hud = $Hud

var map: Node3D
var balle: Balle
var index := 0
var angle := 0.0
var angle_ref := 0.0
var yaw_ref := 0.0
var puissance := 0.0
var charge := false
var coups := 0
var total := 0
var trou_fait := false
var depart := Vector3.ZERO
var dernier_coup := Vector3.ZERO
var centre_camera := Vector3.ZERO
var zones_sable := 0
var capteur_vu := false
var jouable_avant := false
var ecart_recadrage := 0.0
var recadrage := DUREE_RECADRAGE
var attente := 0.0
var capteur := Clubs.capteur
var geste := TirAuto.new()
var attendre_espace := false


func _ready() -> void:
	geste.gaucher = Partie.gaucher
	attendre_espace = Input.is_action_pressed("ui_accept")
	hud.changer_main.connect(_changer_main)
	capteur.mesure.connect(_sur_mesure)
	capteur.rupture.connect(geste.interrompre)
	capteur.pause_mesures.connect(geste.suspendre)
	geste.frappe.connect(_sur_geste)
	# -1 = Grand Prix ; sinon index de la map choisie seule dans le menu
	charger(Partie.map_seule if Partie.map_seule >= 0 else 0)


func charger(i: int) -> void:
	if map:
		# retire de l'arbre tout de suite : queue_free est differe et la vieille
		# map repondrait encore aux recherches de zones
		conteneur.remove_child(map)
		map.queue_free()

	index = i
	coups = 0
	trou_fait = false
	zones_sable = 0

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

	brancher_zones()
	depart = (map.get_node("Depart") as Marker3D).global_position
	angle = angle_parcours(depart)
	recadrage = DUREE_RECADRAGE
	poser_balle(depart)
	hud.afficher("")
	maj_hud()


func zones(groupe: String) -> Array[Area3D]:
	var res: Array[Area3D] = []
	for n in map.find_children("*", "Area3D", true, false):
		if n.is_in_group(groupe):
			res.append(n as Area3D)
	return res


func brancher_zones() -> void:
	for z in zones("trou"):
		z.body_entered.connect(_sur_trou)
	for z in zones("eau"):
		z.body_entered.connect(_sur_eau)
	for z in zones("sable"):
		z.body_entered.connect(_sur_entree_sable)
		z.body_exited.connect(_sur_sortie_sable)


func angle_vers_trou(depuis: Vector3) -> float:
	var t := zones("trou")
	if t.is_empty():
		return 0.0
	var v: Vector3 = t[0].global_position - depuis
	# la fleche pointe vers -Z dans l'espace local du viseur
	return atan2(-v.x, -v.z)


# Les Chemin* (Path3D) suivent le trajet conseille. La camera regarde le point du
# trajet le plus loin visible depuis la balle : jamais un mur, l'eau ou le sable, et
# pas le trou non plus, le joueur garde la visee fine. Sans Chemin, on vise le trou.
func angle_parcours(depuis: Vector3) -> float:
	var trou := angle_vers_trou(depuis)
	var chemin := chemin_proche(depuis)
	if chemin == null:
		return trou
	var courbe := chemin.curve
	var d := courbe.get_closest_offset(chemin.to_local(depuis))
	var fin := minf(d + VUE_CHEMIN, courbe.get_baked_length())
	# au ras du sol (y = 0) : les zones d'eau ne le depassent que de 5 cm
	var sol := Vector3(depuis.x, 0.03, depuis.z)
	var cible := sol
	while d <= fin:
		var p := chemin.to_global(courbe.sample_baked(d))
		p.y = sol.y
		if bloque(sol, p):
			break
		cible = p
		d += 0.25
	var v := cible - sol
	# rien de visible, ou balle qui a depasse le trou : le mur du fond n'est pas une
	# direction de jeu
	if v.length() < 0.1 or v.dot(Vector3(0, 0, -1).rotated(Vector3.UP, trou)) < 0.0:
		return trou
	return atan2(-v.x, -v.z)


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
	# au premier chargement, la visee est calculee avant que la balle existe
	if balle:
		sauf.append(balle.get_rid())
	for z in zones("trou"):
		sauf.append(z.get_rid())
	q.exclude = sauf
	return not get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func poser_balle(p: Vector3) -> void:
	var pos := p + Vector3.UP * 0.05
	if balle == null:
		balle = BALLE.instantiate()
		balle.position = pos
		add_child(balle)
	else:
		balle.replacer(pos)
	balle.freeze = false
	balle.linear_damp = AMORTI_NORMAL
	dernier_coup = pos
	attente = 0.0
	centre_camera = balle.global_position
	puissance = 0.0
	charge = false
	ancrer_visee()


# la visee du club est relative : on retient ou pointait le club quand la balle
# a ete posee, et l'angle du jeu suit les ecarts a partir de la
func ancrer_visee() -> void:
	angle_ref = angle
	yaw_ref = geste.yaw


func recentrer() -> void:
	ancrer_visee()
	ecart_recadrage = wrapf(angle_parcours(balle.global_position) - angle, -PI, PI)
	recadrage = 0.0


func peut_jouer() -> bool:
	return not trou_fait and balle.arretee() and attente <= 0.0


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
	hud.statut_club(geste.message if vu else "Club absent ou firmware ancien — clavier disponible")

	viseur.global_position = balle.global_position

	if balle.global_position.y < -12.0:
		penalite()
		return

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
	dernier_coup = balle.global_position
	balle.apply_central_impulse(direction() * puissance)
	attente = ATTENTE_REJOUER
	coups += 1
	hud.afficher("")
	maj_hud()


func _changer_main() -> void:
	if not peut_jouer() or geste.verrouille():
		return
	Partie.gaucher = not Partie.gaucher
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


func penalite() -> void:
	coups += 1
	zones_sable = 0
	balle.linear_damp = AMORTI_NORMAL
	balle.replacer(dernier_coup)
	hud.afficher("Eau — 1 coup de pénalité")
	maj_hud()


func maj_hud() -> void:
	hud.maj(index + 1, MAPS.size(), coups, total)


func _sur_trou(corps: Node3D) -> void:
	if corps != balle or trou_fait:
		return
	trou_fait = true
	total += coups
	balle.freeze = true
	viseur.visible = false
	hud.afficher("")  # la bannière du module Sons annonce le score
	maj_hud()

	await get_tree().create_timer(1.6).timeout
	if Partie.map_seule >= 0:
		await _enregistrer_score("map_%d" % (Partie.map_seule + 1), coups)
		get_tree().change_scene_to_file("res://menu/menu.tscn")
	elif index + 1 < MAPS.size():
		charger(index + 1)
	else:
		hud.afficher("Parcours terminé — %d coups au total" % total)
		await get_tree().create_timer(1.5).timeout
		await _enregistrer_score("grand_prix", total)
		get_tree().change_scene_to_file("res://menu/menu.tscn")


func _sur_eau(corps: Node3D) -> void:
	if corps != balle or trou_fait:
		return
	penalite()


func _sur_entree_sable(corps: Node3D) -> void:
	if corps != balle:
		return
	zones_sable += 1
	balle.linear_damp = AMORTI_SABLE


func _sur_sortie_sable(corps: Node3D) -> void:
	if corps != balle:
		return
	zones_sable = max(zones_sable - 1, 0)
	if zones_sable == 0:
		balle.linear_damp = AMORTI_NORMAL


## Si le score entre au top 10, demande le nom du joueur et l'enregistre.
func _enregistrer_score(cle: String, valeur: int) -> void:
	if not Scores.qualifie(cle, valeur):
		return
	var boite := preload("res://menu/saisie_nom.tscn").instantiate()
	add_child(boite)
	var nom: String = await boite.valide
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
