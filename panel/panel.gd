extends Control

const PORT := 4212
const LIGNE := preload("res://panel/ligne.tscn")
# ms sans etat avant de declarer le jeu injoignable
const SILENCE := 2000
const LENT := 1000
const MUET := 5000
const CLES := ["ip", "batt", "age", "debout"]
const VERT := Color(0.4, 0.85, 0.5)
const ORANGE := Color(1, 0.65, 0.2)
const ROUGE := Color(0.95, 0.35, 0.35)
const FOND := Color(0.17, 0.18, 0.2)
const FOND_ACTIF := Color(0.14, 0.4, 0.22)
const GRIS := Color(0.6, 0.63, 0.68)

var _socket := PacketPeerUDP.new()
var _jeu_ip := ""
var _dernier := -100000
var _salut := 0.0
var _actif := ""
var _suivi := ""
var _scene := ""
var _perdu := true
var _gaucher := false
var _main_attente := ""
var _lignes := {}
var _muets := {}
# ip -> vrai si le club envoie a un autre PC : le clic sur sa ligne le recupere
var _ailleurs := {}
var _remplissages := {}
var _ping := 0.0
var _texture: ImageTexture
var _images := 0
var _chrono := 0.0

@onready var bandeau: Label = %Bandeau
@onready var liaison: Label = %Liaison
@onready var auto: CheckButton = %Auto
@onready var clubs: VBoxContainer = %Clubs
@onready var partie: Label = %Partie
@onready var aide_main: Label = %AideMain
@onready var journal: RichTextLabel = %Journal
@onready var vue: TextureRect = %Image
@onready var attente: Label = %Attente
@onready var debit: Label = %Debit
@onready var apercu: TextureRect = %Apercu


func _ready() -> void:
	# la fenetre par defaut du projet est trop basse pour 5 clubs et le journal
	get_window().mode = Window.MODE_MAXIMIZED
	if _socket.bind(0) != OK:
		push_error("panel : aucun port libre")
	_socket.set_broadcast_enabled(true)
	for b in get_tree().get_nodes_in_group("ordres"):
		b.pressed.connect(_ordre.bind(b.get_meta("ordre")))
	auto.toggled.connect(_auto_bascule)
	for seuil in [VERT, ORANGE, ROUGE]:
		var fond := StyleBoxFlat.new()
		fond.bg_color = seuil
		fond.set_corner_radius_all(3)
		_remplissages[seuil] = fond
	_maj_etat()


func _process(delta: float) -> void:
	var jpg := PackedByteArray()
	while _socket.get_available_packet_count() > 0:
		var paquet := _socket.get_packet()
		# FF D8 = debut d'un JPEG, le reste est l'etat en JSON
		if paquet.size() > 2 and paquet[0] == 0xFF and paquet[1] == 0xD8:
			jpg = paquet
		else:
			_lire(paquet.get_string_from_utf8(), _socket.get_packet_ip())
	# sur un PC lent, decoder chaque image ne laisse plus finir la frame : le panel se fige
	if not jpg.is_empty():
		_image(jpg)

	var perdu := Time.get_ticks_msec() - _dernier > SILENCE
	if perdu and not _jeu_ip.is_empty():
		_noter("Jeu injoignable")
		# une image figee ferait croire que le jeu tourne encore
		_vider()
		# s'il revient sur une autre adresse, on le recherche en broadcast
		_jeu_ip = ""
	bandeau.visible = perdu
	if perdu != _perdu:
		_perdu = perdu
		_maj_etat()

	# Admin oublie le panel quand le jeu redemarre : on se rappelle a lui
	_salut -= delta
	if _salut <= 0.0:
		_salut = 1.0 if _jeu_ip.is_empty() else 2.0
		_saluer()

	_ping -= delta
	if _ping <= 0.0:
		_ping = 1.0
		# l'apercu des Commandes est toujours visible : le live tourne tant que le jeu repond
		if not _jeu_ip.is_empty():
			_envoyer_a(_jeu_ip, "live on")
	_chrono += delta
	if _chrono >= 1.0:
		debit.text = "%d img/s" % roundi(_images / _chrono) if _images > 0 else ""
		_images = 0
		_chrono = 0.0


func _vider() -> void:
	_texture = null
	vue.texture = null
	apercu.texture = null
	attente.show()


func _image(jpg: PackedByteArray) -> void:
	var image := Image.new()
	image.load_jpg_from_buffer(jpg)
	if _texture == null:
		_texture = ImageTexture.create_from_image(image)
		vue.texture = _texture
		apercu.texture = _texture
		attente.hide()
	else:
		_texture.update(image)
	_images += 1


func _saluer() -> void:
	if not _jeu_ip.is_empty():
		_envoyer_a(_jeu_ip, "salut")
		return
	# 127.0.0.1 pour tester sur le meme PC que le jeu
	_envoyer_a("127.0.0.1", "salut")
	for ip in IP.get_local_addresses():
		if ip.count(".") != 3 or ip.begins_with("127.") or ip.begins_with("169.254."):
			continue
		_envoyer_a(ip.substr(0, ip.rfind(".")) + ".255", "salut")


func _envoyer_a(ip: String, texte: String) -> void:
	_socket.set_dest_address(ip, PORT)
	_socket.put_packet(texte.to_utf8_buffer())


func _ordre(texte: String) -> void:
	_noter("Ordre : " + texte)
	if not _jeu_ip.is_empty():
		_envoyer_a(_jeu_ip, texte)


func _auto_bascule(actif: bool) -> void:
	if actif:
		_ordre("club")
	elif _suivi.is_empty():
		# rien a imposer : on remet l'interrupteur sans relancer toggled
		auto.set_pressed_no_signal(true)
		_noter("Aucun capteur à imposer")
	else:
		_ordre("club " + _suivi)


func _maj_etat() -> void:
	liaison.text = "● Recherche du jeu…" if _perdu else "● Jeu connecté — " + _jeu_ip
	liaison.add_theme_color_override("font_color", ORANGE if _perdu else VERT)
	auto.disabled = _perdu
	if _perdu:
		for l in _lignes.values():
			l.disabled = true
	var en_jeu := not _perdu and _scene == "jeu"
	for b in get_tree().get_nodes_in_group("ordres"):
		var ordre: String = b.get_meta("ordre")
		if ordre == "calib":
			b.disabled = _perdu or _suivi.is_empty()
		elif ordre == "nouvelle" or ordre.begins_with("main "):
			b.disabled = _perdu
		else:
			b.disabled = not en_jeu


func _marquer_map(map: int) -> void:
	for b in get_tree().get_nodes_in_group("ordres"):
		var ordre: String = b.get_meta("ordre")
		if not ordre.begins_with("map "):
			continue
		if int(ordre.substr(4)) == map:
			b.add_theme_stylebox_override("normal", b.get_theme_stylebox("pressed"))
		else:
			b.remove_theme_stylebox_override("normal")


func _marquer_main() -> void:
	for b in get_tree().get_nodes_in_group("ordres"):
		var ordre: String = b.get_meta("ordre")
		if not ordre.begins_with("main "):
			continue
		if (ordre == "main gauche") == _gaucher:
			b.add_theme_stylebox_override("normal", b.get_theme_stylebox("pressed"))
		else:
			b.remove_theme_stylebox_override("normal")
	if _main_attente.is_empty():
		aide_main.text = "Le joueur peut aussi changer en jeu"
		aide_main.add_theme_color_override("font_color", GRIS)
	else:
		var main := "gaucher" if _main_attente == "gauche" else "droitier"
		aide_main.text = "Passe en %s dès que la balle s'arrête" % main
		aide_main.add_theme_color_override("font_color", ORANGE)


func _noter(texte: String) -> void:
	journal.append_text("%s  %s\n" % [Time.get_time_string_from_system(), texte])


func _lire(texte: String, ip: String) -> void:
	var etat = JSON.parse_string(texte)
	if not etat is Dictionary or not etat.get("clubs") is Array:
		return
	_dernier = Time.get_ticks_msec()
	if _jeu_ip.is_empty():
		_noter("Connecté au jeu " + ip)
	_jeu_ip = ip
	_perdu = false

	var choisi := str(etat.get("actif", ""))
	if choisi != _actif:
		_noter("Capteur actif : " + (choisi if not choisi.is_empty() else "auto"))
		_actif = choisi
	_suivi = str(etat.get("suivi", ""))
	var en_avant := choisi if not choisi.is_empty() else _suivi
	auto.set_pressed_no_signal(choisi.is_empty())

	_scene = str(etat.get("scene", ""))
	if _scene == "jeu" and etat.has_all(["map", "coups", "total"]):
		var coups := int(etat.coups)
		if int(etat.get("nb_joueurs", 1)) == 2:
			partie.text = "Map %d · J%d joue · %d coups sur ce trou · %d au total" % [etat.map, int(etat.get("joueur", 1)), coups, etat.total]
		else:
			partie.text = "Map %d · %d coup%s sur ce trou · %d au total" % [etat.map, coups, "s" if coups > 1 else "", etat.total]
		_marquer_map(int(etat.map))
	else:
		partie.text = "Au menu, pas de partie"
		_marquer_map(-1)

	var gaucher := bool(etat.get("gaucher", false))
	if gaucher != _gaucher:
		_noter("Main : " + ("gaucher" if gaucher else "droitier"))
		_gaucher = gaucher
	var attente := str(etat.get("main_attente", ""))
	if not attente.is_empty() and attente != _main_attente:
		_noter("Main %s en attente (balle en mouvement)" % attente)
	_main_attente = attente
	_marquer_main()

	var vus := {}
	for c in etat.clubs:
		if c is Dictionary and c.has_all(CLES):
			vus[str(c.ip)] = c
	var ips := vus.keys()
	ips.sort()
	for i in ips.size():
		var ip_club: String = ips[i]
		if not _lignes.has(ip_club):
			_lignes[ip_club] = _nouvelle_ligne(ip_club)
		clubs.move_child(_lignes[ip_club], i)
		_remplir(_lignes[ip_club], vus[ip_club], ip_club == en_avant, ip_club == choisi)
	for ip_club in _lignes.keys():
		if not vus.has(ip_club):
			_lignes[ip_club].queue_free()
			_lignes.erase(ip_club)
			_ailleurs.erase(ip_club)
	_maj_etat()


func _nouvelle_ligne(ip: String) -> Button:
	var ligne: Button = LIGNE.instantiate()
	clubs.add_child(ligne)
	ligne.get_node("%Nom").text = "Capteur " + ip.get_slice(".", 3)
	ligne.get_node("%Ip").text = ip
	# le bind serait fige a la creation, or le club peut changer de PC : on relit l'etat
	ligne.pressed.connect(_clic_ligne.bind(ip))
	return ligne


func _clic_ligne(ip: String) -> void:
	_ordre(("recuperer " if _ailleurs.get(ip, false) else "club ") + ip)


func _remplir(ligne: Button, c: Dictionary, en_avant: bool, choisi: bool) -> void:
	var ip := str(c.ip)
	var age := int(c.age)
	var batt: ProgressBar = ligne.get_node("%Batt")
	batt.value = float(c.batt)
	var seuil := ROUGE if batt.value < 20.0 else (ORANGE if batt.value <= 50.0 else VERT)
	batt.add_theme_stylebox_override("fill", _remplissages[seuil])

	var couleur := VERT
	var etat := "En ligne"
	if age >= MUET:
		couleur = ROUGE
		etat = "Muet"
	elif age >= LENT:
		couleur = ORANGE
		etat = "Lent"
	var ailleurs := bool(c.get("ailleurs", false)) and age < MUET
	_ailleurs[ip] = ailleurs
	if ailleurs:
		couleur = ORANGE
		etat = "Ailleurs"
	var lien: Label = ligne.get_node("%Liaison")
	lien.text = etat
	lien.add_theme_color_override("font_color", couleur)
	ligne.get_node("%Ip").text = "→ " + str(c.get("cible", "")) if ailleurs else ip

	if age >= MUET and not _muets.has(ip):
		_muets[ip] = true
		_noter("Capteur %s muet" % ip)
	elif age < MUET and _muets.has(ip):
		_muets.erase(ip)
		_noter("Capteur %s de retour" % ip)

	ligne.get_node("%Posture").text = "—" if age >= MUET else ("En main" if c.debout else "Posé")
	ligne.self_modulate = FOND_ACTIF if en_avant else FOND
	var marque: Label = ligne.get_node("%Marque")
	marque.text = "●" if en_avant else "○"
	marque.add_theme_color_override("font_color", VERT if en_avant else Color(0.5, 0.52, 0.56))
	var role := "Joue, imposé" if choisi else ("Joue" if en_avant else "")
	ligne.get_node("%Role").text = "Récupérer" if ailleurs else role
	ligne.disabled = choisi or age >= MUET
