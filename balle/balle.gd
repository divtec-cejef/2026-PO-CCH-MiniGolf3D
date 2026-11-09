class_name Balle
extends RigidBody3D

# Assigner global_position sur un RigidBody3D est ecrase par le moteur physique :
# le replacement doit passer par l'etat fourni dans _integrate_forces.
var _cible := Vector3.ZERO
var _a_replacer := false


func replacer(p: Vector3) -> void:
	_cible = p
	_a_replacer = true
	sleeping = false


func teinter(c: Color) -> void:
	var m: StandardMaterial3D = $Mesh.mesh.material.duplicate()
	m.albedo_color = c
	$Mesh.material_override = m


func arretee() -> bool:
	return linear_velocity.length() < 0.25 and angular_velocity.length() < 0.8


func _integrate_forces(etat: PhysicsDirectBodyState3D) -> void:
	if not _a_replacer:
		return
	_a_replacer = false
	etat.linear_velocity = Vector3.ZERO
	etat.angular_velocity = Vector3.ZERO
	var t := etat.transform
	t.origin = _cible
	etat.transform = t
