extends Node
## Autoload "MonitorBus" : relais entre Capteur (qui reçoit l'UDP) et le monitoring.
## Peut aussi faire suivre chaque mesure vers un autre exe (monitoring séparé).

## ip : adresse du stick ; champs : la ligne de 17 champs déjà découpée sur ";"
## (8-10 = gyro, 11-13 = accel, 7 = batterie, 5 = état, 15 = séquence, 16 = session)
signal mesure_club(ip: String, champs: PackedStringArray)

# --- Relais vers un monitoring dans un autre exe ---
# IP du PC qui affiche le monitoring : "127.0.0.1" = le même PC que le jeu
const RELAIS_IP := "127.0.0.1"
const RELAIS_PORT := 4220

# Mettre false pour couper le relais (le second exe le coupe lui-même)
var relais_actif := true
var _relais := PacketPeerUDP.new()


func _ready() -> void:
	_relais.set_dest_address(RELAIS_IP, RELAIS_PORT)
	mesure_club.connect(_faire_suivre)


func _faire_suivre(ip: String, champs: PackedStringArray) -> void:
	if not relais_actif:
		return
	_relais.put_packet((ip + "|" + ";".join(champs)).to_utf8_buffer())
