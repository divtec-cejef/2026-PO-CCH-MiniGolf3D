extends Node
## Autoload "MonitorBus" : relais entre Capteur (qui reçoit l'UDP) et le monitoring.
## Fait aussi suivre chaque mesure vers l'exe de monitoring, sur le même PC ou en LAN.

## ip : adresse du stick ; champs : la ligne de 17 champs déjà découpée sur ";"
## (8-10 = gyro, 11-13 = accel, 7 = batterie, 5 = état, 15 = séquence, 16 = session)
signal mesure_club(ip: String, champs: PackedStringArray)

const RELAIS_PORT := 4220
# vide = 127.0.0.1 + diffusion sur chaque réseau local ; une IP force un envoi direct
const RELAIS_IP := ""

# le monitoring se coupe lui-même : il ne doit pas se renvoyer ses propres mesures
var relais_actif := true

# horodatage (s) du dernier paquet du jeu, lu par l'écran de monitoring
var dernier_battement := -100.0
var prochaine_tentative := 0.0

var _prises: Array[PacketPeerUDP] = []
var _tic := 0


func _ready() -> void:
	var panel := OS.has_feature("panel") or "res://panel/panel.tscn" in OS.get_cmdline_args()
	var monitoring := OS.has_feature("monitoring") or "res://monitoring/monitoring_app.tscn" in OS.get_cmdline_args()
	if panel or monitoring:
		relais_actif = false
	mesure_club.connect(_faire_suivre)
	_ouvrir_prises()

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

	var local := PacketPeerUDP.new()
	local.set_dest_address("127.0.0.1", RELAIS_PORT)
	_prises.append(local)

	# une prise liée par interface : sans ça, la diffusion part par la mauvaise carte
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
			_ouvrir_prises()
		return
	_tic += 1
	# réseau changé ou veille : on reconstruit les prises toutes les 10 s
	if _prises.is_empty() or _tic % 10 == 0:
		_ouvrir_prises()
	_envoyer("#jeu".to_utf8_buffer())


func _faire_suivre(ip: String, champs: PackedStringArray) -> void:
	if not relais_actif:
		return
	_envoyer((ip + "|" + ";".join(champs)).to_utf8_buffer())
