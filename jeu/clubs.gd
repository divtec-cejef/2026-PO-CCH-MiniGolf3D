extends Node

# le capteur vit ici pour que les clubs restent connectes au menu
var capteur := Capteur.new()


func _ready() -> void:
	# le jeu lit la visee dans son _process : le capteur doit passer avant lui,
	# sinon le jeu jouerait toujours avec l'image precedente
	capteur.process_priority = -1
	add_child(capteur)
