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
# bornes du pic de swing, a regler avec le club en main (etape 5 du PLAN_M5)
const PIC_MIN := 500.0
const PIC_MAX := 900.0
const SENS_VISEE := -1.0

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
var zones_sable := 0
var capteur := Capteur.new()


func _ready() -> void:
	add_child(capteur)
	capteur.frappe.connect(_sur_frappe)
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

	brancher_zones()
	depart = (map.get_node("Depart") as Marker3D).global_position
	angle = angle_vers_trou()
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


func angle_vers_trou() -> float:
	var t := zones("trou")
	if t.is_empty():
		return 0.0
	var v: Vector3 = t[0].global_position - depart
	# la fleche pointe vers -Z dans l'espace local du viseur
	return atan2(-v.x, -v.z)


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
	puissance = 0.0
	charge = false
	ancrer_visee()


# la visee du club est relative : on retient ou pointait le club quand la balle
# a ete posee, et l'angle du jeu suit les ecarts a partir de la
func ancrer_visee() -> void:
	angle_ref = angle
	yaw_ref = capteur.yaw


func direction() -> Vector3:
	return Vector3(0, 0, -1).rotated(Vector3.UP, angle)


func _process(delta: float) -> void:
	if Input.is_action_just_pressed("ui_cancel"):
		get_tree().change_scene_to_file("res://menu/menu.tscn")
		return

	viseur.global_position = balle.global_position
	viseur.rotation.y = angle
	suivre_camera(delta)

	if balle.global_position.y < -12.0:
		penalite()
		return

	var jouable := not trou_fait and balle.arretee()
	viseur.visible = jouable
	if not jouable:
		return

	if capteur.actif():
		# le club passe a 1 des que le joueur leve la tete du club : la visee se
		# fige la, et il peut encore annuler en reposant le club
		if capteur.etat == 0:
			var vise := angle_ref + deg_to_rad(capteur.yaw - yaw_ref) * SENS_VISEE
			# le club envoie regulierement mais le WiFi livre par a-coups de 40 a
			# 60 ms : on glisse vers la valeur recue au lieu d'y sauter
			angle = lerp_angle(angle, vise, minf(delta * 20.0, 1.0))

	# les fleches restent actives meme avec le club : de quoi rattraper une
	# visee qui a derive sans avoir a recalibrer en pleine partie
	if Input.is_action_pressed("ui_left"):
		angle += VITESSE_VISEE * delta
		yaw_ref = capteur.yaw
		angle_ref = angle
	if Input.is_action_pressed("ui_right"):
		angle -= VITESSE_VISEE * delta
		yaw_ref = capteur.yaw
		angle_ref = angle

	if Input.is_action_pressed("ui_accept"):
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
	fleche.position.z = -(0.35 + fleche.scale.z * 0.5)
	hud.maj_jauge(ratio)


func tirer() -> void:
	dernier_coup = balle.global_position
	balle.apply_central_impulse(direction() * puissance)
	coups += 1
	hud.afficher("")
	maj_hud()


func _sur_frappe(pic_swing: float) -> void:
	if trou_fait or not balle.arretee():
		return
	var borne := clampf(pic_swing, PIC_MIN, PIC_MAX)
	var ratio := (borne - PIC_MIN) / (PIC_MAX - PIC_MIN)
	puissance = PUISSANCE_MIN + ratio * (PUISSANCE_MAX - PUISSANCE_MIN)
	tirer()
	puissance = 0.0


func suivre_camera(delta: float) -> void:
	var cible := balle.global_position
	var voulue := cible - direction() * 3.8 + Vector3.UP * 3.0
	camera.global_position = camera.global_position.lerp(voulue, min(delta * 8.0, 1.0))
	camera.look_at(cible + Vector3.UP * 0.35, Vector3.UP)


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
