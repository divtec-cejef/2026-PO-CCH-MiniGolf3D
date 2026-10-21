extends SceneTree

# Verifie la reception du capteur sans lancer le jeu :
# godot --headless --path . --script res://outils/test_capteur.gd

var capteur: Node
var t := 0.0
var prochain := 0.0


func _initialize() -> void:
	# l'autoload tient deja le port 4210 : on ecoute avec son capteur
	capteur = root.get_node("Clubs").capteur
	capteur.frappe.connect(_sur_frappe)
	print("ecoute UDP sur le port 4210")


func _sur_frappe(puissance: float) -> void:
	print("FRAPPE  puissance=%.0f" % puissance)


func _process(delta: float) -> bool:
	t += delta
	if t > prochain:
		prochain += 1.0
		print("t=%.0f  yaw=%.1f  pic=%.0f" % [t, capteur.yaw, capteur.pic])
	return t > 12.0
