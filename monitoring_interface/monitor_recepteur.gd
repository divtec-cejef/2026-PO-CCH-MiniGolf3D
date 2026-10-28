extends Node
## À mettre sur le nœud racine de la scène principale du PROJET DE MONITORING (2e exe).
## Reçoit les mesures relayées par le jeu et les réinjecte dans MonitorBus.

const PORT := 4220

var _udp := PacketPeerUDP.new()


func _ready() -> void:
	# ce exe ne doit pas renvoyer les mesures en boucle vers lui-même
	MonitorBus.relais_actif = false
	if _udp.bind(PORT) != OK:
		push_error("monitoring : port %d deja pris" % PORT)

	var monitoring: Control = load("res://monitoring/monitoring.tscn").instantiate()
	add_child(monitoring)
	monitoring.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _process(_delta: float) -> void:
	while _udp.get_available_packet_count() > 0:
		var texte := _udp.get_packet().get_string_from_utf8()
		var coupe := texte.find("|")
		if coupe < 0:
			continue
		var champs := texte.substr(coupe + 1).split(";")
		if champs.size() >= 17:
			MonitorBus.mesure_club.emit(texte.substr(0, coupe), champs)
