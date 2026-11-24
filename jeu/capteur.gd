class_name Capteur
extends Node

signal frappe(puissance: float)
signal mesure(gyro: Vector3, accel: Vector3, dt: float)
signal rupture
signal pause_mesures

const PORT := 4210
const PORT_CLUB := 4211
# le club ne guette ses ordres que cinq fois par seconde et un paquet peut se
# perdre : on se rannonce en continu, meme quand un club joue, pour qu'un autre
# club allume apres le jeu (ou redemarre) nous retrouve aussi
const RAPPEL := 2.0
const SILENCE_MAX := 500
# le club mesure plus vite que le jeu n'affiche, mais le WiFi livre par a-coups :
# attendre le paquet suivant coute une image entiere de retard. On avance donc la
# visee a la derniere vitesse annoncee par le club, et cette constante dit a quelle
# vitesse on rattrape l'ecart quand la mesure suivante arrive.
const RATTRAPAGE := 12.0
# passe cet age, la derniere vitesse recue n'est plus une information : le club
# s'est tu, et continuer a avancer ferait partir la visee toute seule
const EXTRAPOLE_MAX := 0.1
# a plat sur une table, la gravite tombe sur Z ; monte sur le club, elle tombe dans
# le plan de l'ecran (Y ou X selon le stick) a plus de 0.9 g, a l'adresse comme
# pendant un putt (releves du 29.09)
const DEBOUT := 0.7
# ms qu'un stick doit passer couche avant qu'un stick debout lui prenne la main
const COUCHE_MIN := 500

var yaw := 0.0
var pic := 0.0
# 0 = le joueur vise, 1 = il arme, 2 = il frappe
var etat := 0

var brut_disponible := false
var _session := ""
var _sequence := -1
var _instant := -1
var _adresse := ""
var _sessions_finies: Array[String] = []
var _debout := -1
# ip -> {batt, vu, debout, etat, cible, ailleurs, salut}, tenue a jour pour tous les
# clubs entendus. cible/ailleurs/salut viennent de l'annonce du club : un club qui
# envoie a un autre PC n'a pas de mesures ici, mais il est bien la
var fiches := {}
# vide = le jeu suit celui qui joue ; sinon, seul ce club pilote
var club_choisi := "":
	set(ip):
		if ip == club_choisi:
			return
		club_choisi = ip
		# la session de l'ancien club n'est pas enterree : on doit pouvoir y revenir
		_session = ""
		_adresse = ""
		_dernier = -SILENCE_MAX
		rupture.emit()

var _yaw_recu := 0.0
var _vitesse := 0.0
var _tir := -1
var _dernier := -SILENCE_MAX
var _socket := PacketPeerUDP.new()
var _rappel := 0.0


func _ready() -> void:
	if _socket.bind(PORT) != OK:
		push_error("capteur : port %d deja pris" % PORT)


func actif() -> bool:
	return Time.get_ticks_msec() - _dernier < SILENCE_MAX


func _process(delta: float) -> void:
	_rappel -= delta
	if _rappel <= 0.0:
		_rappel = RAPPEL
		annoncer()

	# vrai quand la visee a saute pour une raison connue du club : la suivre en
	# douceur la ferait glisser a l'ecran au lieu de se replacer
	var saut := false

	while _socket.get_available_packet_count() > 0:
		var paquet := _socket.get_packet().get_string_from_utf8()
		if paquet.begins_with("club "):
			lire_salut(paquet, _socket.get_packet_ip())
			continue
		if "\n" in paquet:
			lire_paquet(paquet, _socket.get_packet_ip())
			continue
		var ip := _socket.get_packet_ip()
		var champs := paquet.split(";")
		# le premier paquet d'un club n'a qu'une ligne : il doit remplir sa fiche aussi
		if champs.size() == 17:
			lire_mesure(champs, ip)
			continue
		if not club_choisi.is_empty() and ip != club_choisi:
			continue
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
		if brut_disponible:
			brut_disponible = false
			pause_mesures.emit()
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


# Le club envoie ses mesures a la derniere machine qui lui a parle. On lui dit
# "pc" sur chaque reseau du PC : il peut y en avoir plusieurs (WiFi, Ethernet,
# adaptateurs VMware) et seul celui du club l'atteindra.
func annoncer() -> void:
	for ip in IP.get_local_addresses():
		if ip.count(".") != 3 or ip.begins_with("127.") or ip.begins_with("169.254."):
			continue
		var udp := PacketPeerUDP.new()
		if udp.bind(0, ip) != OK:
			continue
		udp.set_broadcast_enabled(true)
		udp.set_dest_address(ip.substr(0, ip.rfind(".")) + ".255", PORT_CLUB)
		udp.put_packet("pc".to_utf8_buffer())
		udp.close()


func envoyer(ip: String, ordre: String) -> void:
	var udp := PacketPeerUDP.new()
	udp.set_dest_address(ip, PORT_CLUB)
	udp.put_packet(ordre.to_utf8_buffer())
	udp.close()


func lire_salut(paquet: String, adresse: String) -> void:
	var mots := paquet.split(" ", false)
	if mots.size() < 2:
		return
	var f: Dictionary = fiches.get(adresse, {"batt": 0, "vu": -100000, "debout": false, "etat": 0})
	f.cible = mots[1]
	f.ailleurs = not mots[1] in IP.get_local_addresses()
	f.salut = Time.get_ticks_msec()
	if mots.size() > 2 and mots[2].is_valid_int():
		f.batt = int(mots[2])
	fiches[adresse] = f
	# le club suit ce "pc" tout de suite, sans attendre notre prochain rappel
	envoyer(adresse, "pc")


func lire_paquet(paquet: String, adresse: String) -> void:
	# Les anciennes mesures repetees recuperent les pertes ; la sequence dedoublonne.
	var lignes := paquet.split("\n", false)
	if lignes.is_empty():
		return
	var derniere := lignes[-1].split(";")
	if derniere.size() != 17:
		return
	# A la connexion, ne pas rejouer un geste fait avant l'arrivee du joueur.
	if not actif() or not brut_disponible or derniere[16] != _session:
		lire_mesure(derniere, adresse)
		return
	for ligne in lignes:
		lire_mesure(ligne.split(";"), adresse)


func lire_mesure(champs: PackedStringArray, adresse: String) -> void:
	if champs.size() != 17:
		return
	for i in range(8, 14):
		if not champs[i].is_valid_float() or not is_finite(float(champs[i])):
			return
	if not champs[14].is_valid_int() or not champs[15].is_valid_int():
		return
	var session := champs[16]
	var sequence := int(champs[15])
	var instant := int(champs[14])
	if instant < 0 or sequence < 0 or session.length() != 16:
		return
	var debout := Vector2(float(champs[11]), float(champs[12])).length() > DEBOUT
	var fiche: Dictionary = fiches.get(adresse, {})
	fiche.batt = int(champs[7])
	fiche.vu = Time.get_ticks_msec()
	fiche.debout = debout
	fiche.etat = int(champs[5])
	fiches[adresse] = fiche
	if not club_choisi.is_empty():
		if adresse != club_choisi:
			return
	# Un stick debranche du cable reste allume sur sa batterie et continue d'emettre :
	# le stick monte sur le club prend la main, jamais un stick pose.
	elif not _adresse.is_empty() and adresse != _adresse and actif():
		if not debout or (_debout >= 0 and _instant - _debout < COUCHE_MIN):
			return
	if session in _sessions_finies:
		return
	if session != _session:
		if not _session.is_empty():
			# seul un redemarrage enterre une session : un stick qu'on a seulement
			# pose doit pouvoir reprendre la main
			if adresse == _adresse:
				_sessions_finies.append(_session)
			rupture.emit()
		_session = session
		_sequence = -1
		_instant = -1
		_debout = -1
	if sequence <= _sequence or instant <= _instant:
		return
	var dt := (instant - _instant) / 1000.0 if _instant >= 0 else 0.0
	var continu := actif() and brut_disponible
	# le monitoring ne montre que le club suivi : les sticks poses ou ignores n'y vont pas
	MonitorBus.mesure_club.emit(adresse, champs)
	_adresse = adresse
	_sequence = sequence
	_instant = instant
	if debout:
		_debout = instant
	_dernier = Time.get_ticks_msec()
	brut_disponible = true
	if not continu or dt <= 0.0 or dt > 0.08:
		pause_mesures.emit()
		return
	mesure.emit(Vector3(float(champs[8]), float(champs[9]), float(champs[10])),
		Vector3(float(champs[11]), float(champs[12]), float(champs[13])), dt)
