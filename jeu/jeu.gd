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
const AMORTI_SABLE := 6.0
const AMORTI_NORMAL := 0.6

@onready var conteneur: Node3D = $MapCourante
@onready var viseur: Node3D = $Viseur
@onready var fleche: MeshInstance3D = $Viseur/Fleche
@onready var camera: Camera3D = $Camera
@onready var hud: Hud = $Hud

var map: Node3D
var balle: Balle
var index := 0
var angle := 0.0
var puissance := 0.0
var charge := false
var coups := 0
var total := 0
var trou_fait := false
var depart := Vector3.ZERO
var dernier_coup := Vector3.ZERO
var zones_sable := 0


func _ready() -> void:
	charger(0)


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


func direction() -> Vector3:
	return Vector3(0, 0, -1).rotated(Vector3.UP, angle)


func _process(delta: float) -> void:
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

	if Input.is_action_pressed("ui_left"):
		angle += VITESSE_VISEE * delta
	if Input.is_action_pressed("ui_right"):
		angle -= VITESSE_VISEE * delta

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
	hud.afficher("Trou %d réussi en %d coups" % [index + 1, coups])
	maj_hud()

	await get_tree().create_timer(1.6).timeout
	if index + 1 < MAPS.size():
		charger(index + 1)
	else:
		hud.afficher("Parcours terminé — %d coups au total" % total)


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
