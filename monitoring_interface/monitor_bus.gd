extends Node
## Autoload "MonitorBus" : relais entre Capteur (qui reçoit l'UDP) et le monitoring.
## Même fichier dans le projet du JEU et dans le projet du MONITORING.
##  - côté jeu : fait suivre chaque mesure + un signal de vie par seconde
##  - côté monitoring : garde l'état de la liaison avec le jeu (rempli par monitor_recepteur.gd)

## ip : adresse du stick ; champs : la ligne de 17 champs déjà découpée sur ";"
## (8-10 = gyro, 11-13 = accel, 7 = batterie, 5 = état, 15 = séquence, 16 = session)
signal mesure_club(ip: String, champs: PackedStringArray)

# --- Relais vers le monitoring (côté jeu) ---
const RELAIS_PORT := 4220
# "" = diffusion sur chaque réseau local du PC (aucune IP à régler, comme l'annonce "pc"
#      du capteur : le monitoring reçoit tant qu'il est sur le même réseau)
# "192.168.1.30" = envoi direct à un PC précis (si le monitoring est dans un autre sous-réseau)
const RELAIS_IP := ""

# false = ne rien envoyer (le monitoring et le panel l'éteignent)
var relais_actif := true

# --- Côté monitoring : état de la liaison avec le jeu ---
var dernier_battement := -100.0   # dernier moment où le jeu s'est manifesté (en secondes)
var prochaine_tentative := 0.0    # prochaine ré-écoute prévue (en secondes)

var _prises: Array[PacketPeerUDP] = []
var _tic := 0


func _ready() -> void:
	# l'exe du panel embarque cet autoload : il ne doit pas faire croire que le jeu tourne
	if OS.has_feature("panel") or "res://panel/panel.tscn" in OS.get_cmdline_args():
		relais_actif = false
	mesure_club.connect(_faire_suivre)
	_ouvrir_prises()
	# un petit signal par seconde pour dire "le jeu tourne", même sans capteur allumé
	var t := Timer.new()
	t.wait_time = 1.0
	t.autostart = true
	t.timeout.connect(_battement)
	add_child(t)


func _ouvrir_prises() -> void:
	for p in _prises:
		p.close()
	_prises.clear()
	if not relais_actif:
		return
	if not RELAIS_IP.is_empty():
		var direct := PacketPeerUDP.new()
		direct.set_dest_address(RELAIS_IP, RELAIS_PORT)
		_prises.append(direct)
		return
	# même PC que le monitoring
	var local := PacketPeerUDP.new()
	local.set_dest_address("127.0.0.1", RELAIS_PORT)
	_prises.append(local)
	# diffusion sur chaque réseau du PC (WiFi, Ethernet...) : un monitoring sur le même
	# réseau reçoit sans qu'on connaisse son IP. Même méthode que Capteur.annoncer()
	for ip in IP.get_local_addresses():
		if ip.count(".") != 3 or ip.begins_with("127.") or ip.begins_with("169.254."):
			continue
		var diffusion := PacketPeerUDP.new()
		if diffusion.bind(0, ip) != OK:
			continue
		diffusion.set_broadcast_enabled(true)
		diffusion.set_dest_address(ip.substr(0, ip.rfind(".")) + ".255", RELAIS_PORT)
		_prises.append(diffusion)


func _envoyer(donnees: PackedByteArray) -> void:
	for p in _prises:
		p.put_packet(donnees)


func _battement() -> void:
	if not relais_actif:
		if not _prises.is_empty():
			_ouvrir_prises()   # referme tout
		return
	_tic += 1
	# on relit les réseaux du PC de temps en temps (câble branché, WiFi qui revient...)
	if _prises.is_empty() or _tic % 10 == 0:
		_ouvrir_prises()
	_envoyer("#jeu".to_utf8_buffer())


func _faire_suivre(ip: String, champs: PackedStringArray) -> void:
	if not relais_actif:
		return
	_envoyer((ip + "|" + ";".join(champs)).to_utf8_buffer())
