extends Node3D

# Scene de depart. On oriente juste la camera et la lumiere au lancement ;
# les mecaniques du jeu (balle, trou, controle) viendront par-dessus.
func _ready() -> void:
	$Camera3D.look_at(Vector3.ZERO)
	$Sun.rotation_degrees = Vector3(-55, -40, 0)
