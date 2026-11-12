extends Area3D
## Mur rebondissant façon flipper (map 2) : quand la balle repart de la
## bande rouge, elle est relancée à une vitesse calibrée, et sa rotation est remise
## « en roulement » dans sa nouvelle direction (sinon elle glisse et
## freine). Permet de tenter le hole in one en tirant dans le mur.

## Vitesse de sortie = vitesse_base + part_entree × vitesse d'arrivée (m/s).
## Calibré pour qu'une balle relancée vers le trou arrive sur la motte
## avec la bonne vitesse : c'est surtout la visée qui compte.
@export var vitesse_base := 9.0
@export var part_entree := 0.25
## Direction qui sort du mur vers le parcours (réglée par le générateur).
@export var normale := Vector3.ZERO

const RAYON_BALLE := 0.2

var _en_contact: Array[RigidBody3D] = []


func _ready() -> void:
	body_entered.connect(_sur_entree)
	body_exited.connect(_sur_sortie)


func _sur_entree(corps: Node3D) -> void:
	if corps is RigidBody3D and not _en_contact.has(corps):
		_en_contact.append(corps)


func _sur_sortie(corps: Node3D) -> void:
	# retirer la map fait sortir aussi les murs et le sol, refuses par le tableau type
	if corps is RigidBody3D:
		_en_contact.erase(corps)


func _physics_process(_delta: float) -> void:
	for corps in _en_contact.duplicate():
		if not is_instance_valid(corps):
			_en_contact.erase(corps)
		elif corps.linear_velocity.dot(normale) > 0.3:
			# la balle vient de rebondir et repart : relance, une seule fois
			var v: Vector3 = corps.linear_velocity
			var plat := Vector3(v.x, 0.0, v.z)
			if plat.length() > 0.01:
				plat = plat.normalized() * (vitesse_base + part_entree * plat.length())
				corps.linear_velocity = Vector3(plat.x, v.y, plat.z)
				corps.angular_velocity = Vector3(plat.z, 0.0, -plat.x) / RAYON_BALLE
			_en_contact.erase(corps)
