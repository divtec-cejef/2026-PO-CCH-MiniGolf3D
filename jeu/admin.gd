extends Node

const PORT := 4212
const JEU := "res://jeu/jeu.tscn"
const PERIODE := 0.5

var _socket := PacketPeerUDP.new()
var _panel_ip := ""
var _panel_port := 0
var _envoi := 0.0
var _main_voulue := ""
var _live: Node


func _ready() -> void:
	if Clubs.panel or Clubs.monitoring:
		set_process(false)
		return
	_live = preload("res://jeu/live.gd").new()
	add_child(_live)
	if _socket.bind(PORT) != OK:
		push_error("admin : port %d deja pris" % PORT)


func _process(delta: float) -> void:
	while _socket.get_available_packet_count() > 0:
		var ordre := _socket.get_packet().get_string_from_utf8()
		_panel_ip = _socket.get_packet_ip()
		_panel_port = _socket.get_packet_port()
		obeir(ordre)

	_appliquer_main()
	_envoyer_live()
	_envoi -= delta
	if _envoi > 0.0 or _panel_ip.is_empty():
		return
	_envoi = PERIODE
	_socket.set_dest_address(_panel_ip, _panel_port)
	_socket.put_packet(JSON.stringify(etat()).to_utf8_buffer())


# meme socket que l'etat : c'est le chemin que le panel connait deja
func _envoyer_live() -> void:
	var paquets: Array[PackedByteArray] = _live.prendre()
	if paquets.is_empty() or _panel_ip.is_empty():
		return
	_socket.set_dest_address(_panel_ip, _panel_port)
	for p in paquets:
		if _socket.put_packet(p) == OK:
			_live.envoyes += 1
		else:
			_live.refus += 1


# la scene courante peut etre liberee entre deux paquets : on la relit a chaque fois
func jeu_courant() -> Node:
	var s := get_tree().current_scene
	if s != null and s.scene_file_path == JEU:
		return s
	return null


# l'ordre attend que la balle soit arretee : _changer_main refuse tant qu'elle roule.
func _appliquer_main() -> void:
	if _main_voulue.is_empty():
		return
	var gaucher := _main_voulue == "gauche"
	var jeu := jeu_courant()
	if jeu == null:
		Partie.gaucher = gaucher
	elif Partie.gaucher != gaucher:
		jeu._changer_main()
	if Partie.gaucher == gaucher:
		_main_voulue = ""


func annuler_main() -> void:
	_main_voulue = ""


func etat() -> Dictionary:
	var capteur := Clubs.capteur
	var maintenant := Time.get_ticks_msec()
	var clubs := []
	for ip in capteur.fiches:
		var f: Dictionary = capteur.fiches[ip]
		# un club qui n'envoie plus de mesures ici mais s'annonce est encore la
		var age: int = maintenant - f.vu
		if f.has("salut"):
			age = mini(age, maintenant - f.salut)
		clubs.append({"ip": ip, "batt": f.batt, "age": age,
			"debout": f.debout, "etat": f.etat,
			"cible": f.get("cible", ""), "ailleurs": f.get("ailleurs", false)})
	var res := {"scene": "menu", "actif": capteur.club_choisi,
		"suivi": capteur._adresse, "clubs": clubs,
		"gaucher": Partie.gaucher, "main_attente": _main_voulue}
	var jeu := jeu_courant()
	if jeu:
		res.scene = "jeu"
		res.map = jeu.index + 1
		res.coups = jeu.coups
		res.total = jeu.total
		res.joueur = jeu.tour + 1
		res.nb_joueurs = jeu.joueurs.size()
	return res


func obeir(texte: String) -> void:
	var mots := texte.strip_edges().split(" ", false)
	if mots.is_empty():
		return
	var capteur := Clubs.capteur
	var jeu := jeu_courant()
	match mots[0]:
		"club":
			if mots.size() == 1:
				capteur.club_choisi = ""
			elif mots[1].is_valid_ip_address():
				capteur.club_choisi = mots[1]
		"recuperer":
			if mots.size() > 1 and mots[1].is_valid_ip_address():
				capteur.envoyer(mots[1], "prends")
		"calib":
			if not capteur._adresse.is_empty():
				capteur.envoyer(capteur._adresse, "calib")
		"nouvelle":
			Partie.map_seule = -1
			get_tree().change_scene_to_file(JEU)
		"recentrer":
			# un swing verrouille garde sa direction : le club n'est pas recentre
			if jeu and jeu.peut_jouer() and not jeu.geste.verrouille():
				jeu.recentrer()
		"map":
			if jeu and mots.size() > 1 and mots[1].is_valid_int():
				var n := int(mots[1])
				if n >= 1 and n <= jeu.MAPS.size():
					jeu.charger(n - 1)
		"main":
			if mots.size() > 1 and mots[1] in ["gauche", "droite"]:
				_main_voulue = mots[1]
		"depart":
			# le trou fini attend deja son timer pour passer a la suite
			if jeu and not jeu.trou_fait:
				jeu.poser_balle(jeu.depart)
		"live":
			if mots.size() > 1 and mots[1] == "on":
				_live.allumer()
			elif mots.size() > 1 and mots[1] == "off":
				_live.eteindre()
