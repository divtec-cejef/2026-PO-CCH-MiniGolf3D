extends SceneTree

# godot --headless --path . --script res://outils/test_monitoring.gd

var moni: Control
var seq := 0
var echecs := 0


func verifier(nom: String, condition: bool) -> void:
	print(("OK   " if condition else "ECHEC ") + nom)
	if not condition:
		echecs += 1


func _initialize() -> void:
	call_deferred("tester")


func envoyer(ip: String, gx: float) -> void:
	seq += 1
	var champs := PackedStringArray()
	for i in 17:
		champs.append("0")
	champs[7] = "80"
	champs[8] = str(gx)
	champs[12] = "-1"
	champs[14] = str(seq * 10)
	champs[15] = str(seq)
	champs[16] = "abcdefghijklmnop"
	get_root().get_node("MonitorBus").mesure_club.emit(ip, champs)


func coup(ip: String, pic: float) -> void:
	for gx in [20.0, 60.0, pic, 60.0, 10.0]:
		envoyer(ip, gx)
	await create_timer(0.8).timeout
	envoyer(ip, 5.0)


func tester() -> void:
	# a real stick switched on nearby would feed this process through port 4210
	get_root().get_node("Clubs").capteur.set_process(false)
	moni =load("res://monitoring/monitoring.gd").new()
	root.add_child(moni)

	envoyer("192.168.1.142", 0.0)
	verifier("en-tete : Capteur 142", moni.titre.text == "Capteur 142")

	await coup("192.168.1.142", 320.0)
	verifier("coup : gros chiffre et historique", moni.pic_l.text == "320" and moni.coups.size() == 1 and moni.joues_l.text == "1")

	envoyer("192.168.1.7", 0.0)
	verifier("autre capteur : stats remises a zero", moni.titre.text == "Capteur 7" and moni.coups.is_empty() and moni.joues_l.text == "0")

	quit(1 if echecs > 0 else 0)
