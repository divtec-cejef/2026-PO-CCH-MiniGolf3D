extends SceneTree

# Joue le jeu complet en headless pendant que faux_club.py envoie des swings :
# godot --headless --path . --script res://outils/test_jeu_capteur.gd

var jeu: Node
var t := 0.0
var prochain := 0.0


func _initialize() -> void:
	jeu = load("res://jeu/jeu.tscn").instantiate()
	root.add_child(jeu)


func _process(delta: float) -> bool:
	t += delta
	if t > prochain:
		prochain += 1.0
		print("t=%.0f  fps=%d  capteur=%s  angle=%.2f  coups=%d" % [t, Engine.get_frames_per_second(), jeu.capteur.actif(), jeu.angle, jeu.coups])
	return t > 14.0
