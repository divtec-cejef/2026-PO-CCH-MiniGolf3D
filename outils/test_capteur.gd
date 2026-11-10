extends SceneTree

# Verifie la reception du capteur sans lancer le jeu :
# godot --headless --path . --script res://outils/test_capteur.gd

var capteur: Node
var t := 0.0
var prochain := 0.0
var envoye := false
var club := PacketPeerUDP.new()


func _initialize() -> void:
	# l'autoload tient deja le port 4210 : on ecoute avec son capteur
	capteur = root.get_node("Clubs").capteur
	capteur.frappe.connect(_sur_frappe)
	print("ecoute UDP sur le port 4210")


func _sur_frappe(puissance: float) -> void:
	print("FRAPPE  puissance=%.0f" % puissance)


func _process(delta: float) -> bool:
	t += delta
	if not envoye and t > 0.5:
		envoye = true
		club.set_dest_address("127.0.0.1", 4210)
		club.put_packet("club 10.9.9.9 40".to_utf8_buffer())
	if t > prochain:
		prochain += 1.0
		print("t=%.0f  yaw=%.1f  pic=%.0f" % [t, capteur.yaw, capteur.pic])
	if t > 12.0:
		var f: Dictionary = capteur.fiches.get("127.0.0.1", {})
		var ok: bool = f.get("cible") == "10.9.9.9" and f.get("batt") == 40 and f.get("ailleurs") == true
		print(("OK   " if ok else "ECHEC ") + "salut du club recu : fiche avec cible ailleurs")
		quit(0 if ok else 1)
		return true
	return false
