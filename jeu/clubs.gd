extends Node

# le capteur vit ici pour que les clubs restent connectes au menu
var capteur := Capteur.new()
# le panel embarque cet autoload : s'annoncer aux clubs les ferait quitter le jeu
var panel := OS.has_feature("panel") or "res://panel/panel.tscn" in OS.get_cmdline_args()
# idem pour le monitoring : il ne doit ni s'annoncer ni prendre le port 4210 du jeu
var monitoring := OS.has_feature("monitoring") or "res://monitoring/monitoring_app.tscn" in OS.get_cmdline_args()


func _ready() -> void:
	if panel or monitoring:
		capteur.free()
		return
	# le jeu lit la visee dans son _process : le capteur doit passer avant lui,
	# sinon le jeu jouerait toujours avec l'image precedente
	capteur.process_priority = -1
	add_child(capteur)
