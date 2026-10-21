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

var _socket := PacketPeerUDP.new()
var _jeu_ip := ""
var _dernier := -100000
var _salut := 0.0
var _actif := ""
var _lignes := {}
var _muets := {}

@onready var bandeau: Label = %Bandeau
@onready var liaison: Label = %Liaison
@onready var clubs: VBoxContainer = %Clubs
@onready var partie: Label = %Partie
@onready var journal: RichTextLabel = %Journal


func _ready() -> void:
	# la fenetre par defaut du projet est trop basse pour 5 clubs et le journal
	get_window().mode = Window.MODE_MAXIMIZED
	if _socket.bind(0) != OK:
		push_error("panel : aucun port libre")
	_socket.set_broadcast_enabled(true)
	for b in get_tree().get_nodes_in_group("ordres"):
		b.pressed.connect(_ordre.bind(b.get_meta("ordre")))


func _process(delta: float) -> void:
	while _socket.get_available_packet_count() > 0:
		var texte := _socket.get_packet().get_string_from_utf8()
		_lire(texte, _socket.get_packet_ip())

	var perdu := Time.get_ticks_msec() - _dernier > SILENCE
	if perdu and not _jeu_ip.is_empty():
		_noter("Jeu injoignable")
		# s'il revient sur une autre adresse, on le recherche en broadcast
		_jeu_ip = ""
	bandeau.visible = perdu

	# Admin oublie le panel quand le jeu redemarre : on se rappelle a lui
	_salut -= delta
	if _salut <= 0.0:
		_salut = 1.0 if _jeu_ip.is_empty() else 2.0
		_saluer()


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
	liaison.text = "Jeu connecté : %s:%d" % [ip, PORT]

	var choisi := str(etat.get("actif", ""))
	if choisi != _actif:
		_noter("Club actif : " + (choisi if not choisi.is_empty() else "auto"))
		_actif = choisi
	var en_avant := choisi if not choisi.is_empty() else str(etat.get("suivi", ""))

	if etat.get("scene") == "jeu" and etat.has_all(["map", "coups", "total"]):
		partie.text = "Map %d · %d coups · total %d" % [etat.map, etat.coups, etat.total]
	else:
		partie.text = "Pas de partie (menu)"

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


func _nouvelle_ligne(ip: String) -> Control:
	var ligne := LIGNE.instantiate()
	clubs.add_child(ligne)
	ligne.get_node("%Ip").text = ip
	ligne.get_node("%Activer").pressed.connect(_ordre.bind("club " + ip))
	return ligne


func _remplir(ligne: Control, c: Dictionary, en_avant: bool, choisi: bool) -> void:
	var ip := str(c.ip)
	var age := int(c.age)
	var batt: ProgressBar = ligne.get_node("%Batt")
	batt.value = float(c.batt)
	batt.modulate = ORANGE if batt.value < 20.0 else Color.WHITE

	var couleur := VERT
	var etat := "En ligne"
	if age >= MUET:
		couleur = ROUGE
		etat = "Muet"
	elif age >= LENT:
		couleur = ORANGE
		etat = "Lent"
	var lien: Label = ligne.get_node("%Liaison")
	lien.text = etat
	lien.add_theme_color_override("font_color", couleur)

	if age >= MUET and not _muets.has(ip):
		_muets[ip] = true
		_noter("Club %s muet" % ip)
	elif age < MUET and _muets.has(ip):
		_muets.erase(ip)
		_noter("Club %s de retour" % ip)

	ligne.get_node("%Posture").text = "—" if age >= MUET else ("En main" if c.debout else "Posé")
	ligne.self_modulate = FOND_ACTIF if en_avant else FOND
	ligne.get_node("%Activer").disabled = choisi
