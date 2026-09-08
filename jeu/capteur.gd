class_name Capteur
extends Node

signal frappe(puissance: float)

const PORT := 4210
const SILENCE_MAX := 500
# le club mesure plus vite que le jeu n'affiche, mais le WiFi livre par a-coups :
# attendre le paquet suivant coute une image entiere de retard. On avance donc la
# visee a la derniere vitesse annoncee par le club, et cette constante dit a quelle
# vitesse on rattrape l'ecart quand la mesure suivante arrive.
const RATTRAPAGE := 12.0
# passe cet age, la derniere vitesse recue n'est plus une information : le club
# s'est tu, et continuer a avancer ferait partir la visee toute seule
const EXTRAPOLE_MAX := 0.1

var yaw := 0.0
var pic := 0.0
# 0 = le joueur vise, 1 = il arme, 2 = il frappe
var etat := 0

var _yaw_recu := 0.0
var _vitesse := 0.0
var _tir := -1
var _dernier := -SILENCE_MAX
var _socket := PacketPeerUDP.new()


func _ready() -> void:
	if _socket.bind(PORT) != OK:
		push_error("capteur : port %d deja pris" % PORT)


func actif() -> bool:
	return Time.get_ticks_msec() - _dernier < SILENCE_MAX


func _process(delta: float) -> void:
	# vrai quand la visee a saute pour une raison connue du club : la suivre en
	# douceur la ferait glisser a l'ecran au lieu de se replacer
	var saut := false

	while _socket.get_available_packet_count() > 0:
		var champs := _socket.get_packet().get_string_from_utf8().split(";")
		# les champs au-dela du troisieme sont de la telemetrie, le jeu ne lit que
		# ce dont il a besoin
		if champs.size() < 3:
			continue
		if not actif():
			saut = true
		_dernier = Time.get_ticks_msec()
		_yaw_recu = float(champs[0])
		pic = float(champs[1])
		if champs.size() >= 4:
			_vitesse = float(champs[3])
		if champs.size() >= 6:
			var recu := int(champs[5])
			if recu != etat:
				saut = true
			etat = recu
		var num := int(champs[2])
		# le club renvoie le meme numero en boucle : un paquet perdu ne coute rien
		if _tir == -1:
			_tir = num
		elif num != _tir:
			_tir = num
			# le club vient de rendre la visee d'avant le swing
			saut = true
			frappe.emit(pic)

	if not actif():
		return
	if saut:
		yaw = _yaw_recu
		return

	var age := (Time.get_ticks_msec() - _dernier) / 1000.0
	var vitesse := 0.0
	# la visee est gelee des que le joueur arme : le jeu ne doit pas l'avancer non
	# plus, sinon le geste de frappe deplacerait la direction choisie
	if etat == 0 and age < EXTRAPOLE_MAX:
		vitesse = _vitesse
	yaw += vitesse * delta
	# la mesure recue a deja l'age du dernier paquet : viser sa valeur brute
	# reviendrait a jouer avec un paquet de retard en permanence
	var cible := _yaw_recu + vitesse * age
	yaw += (cible - yaw) * minf(delta * RATTRAPAGE, 1.0)
