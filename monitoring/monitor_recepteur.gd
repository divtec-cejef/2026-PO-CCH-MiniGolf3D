extends Node
## Racine de monitoring_app.tscn (2e exe, exporté depuis ce projet).
## Reçoit les mesures relayées par le jeu et les réinjecte dans MonitorBus.

const PORT := 4220  # doit rester égal à MonitorBus.RELAIS_PORT
const INTERVALLE_TENTATIVE := 5.0  # s entre deux ré-écoutes tant que le jeu ne répond pas
const DELAI_JEU_PERDU := 3.0  # s sans nouvelles du jeu => "non connecté"

const PLEIN_ECRAN_AU_DEMARRAGE := false
const TAILLE_FENETRE := Vector2i(1280, 720)
const ECRAN_FENETRE := 0
const ECRAN_PLEIN_ECRAN := 1  # le 2e écran (la TV) quand il existe

# Taille "virtuelle" de l'interface, étirée sur la résolution de l'écran :
# plus elle est petite, plus tout est gros. Sur une TV 4K (3840x2160) :
# (1920, 1080) = x2, (1280, 720) = x3, (960, 540) = x4
const TAILLE_INTERFACE := Vector2i(1920, 1080)
const ZOOM_DEPART := 1.0
# Touches : + et - changent le zoom, F11 bascule plein écran / fenêtre

var _udp := PacketPeerUDP.new()
var _zoom := ZOOM_DEPART
var _prochaine := 0.0


func _ready() -> void:
	MonitorBus.relais_actif = false
	_regler_fenetre()
	if _udp.bind(PORT) != OK:
		push_error("monitoring : port %d deja pris" % PORT)
	_prochaine = Time.get_ticks_msec() / 1000.0 + INTERVALLE_TENTATIVE
	MonitorBus.prochaine_tentative = _prochaine

	# preload relatif : marche quel que soit le dossier où sont rangés les fichiers
	var monitoring := Control.new()
	monitoring.set_script(preload("monitoring.gd"))
	add_child(monitoring)
	monitoring.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0

	while _udp.get_available_packet_count() > 0:
		var texte := _udp.get_packet().get_string_from_utf8()
		MonitorBus.dernier_battement = now  # tout paquet prouve que le jeu tourne
		if texte.begins_with("#"):
			continue
		var coupe := texte.find("|")
		if coupe < 0:
			continue
		var champs := texte.substr(coupe + 1).split(";")
		if champs.size() >= 17:
			MonitorBus.mesure_club.emit(texte.substr(0, coupe), champs)

	# jeu muet : on referme et on rouvre l'écoute (veille, changement de réseau)
	if now >= _prochaine:
		_prochaine = now + INTERVALLE_TENTATIVE
		MonitorBus.prochaine_tentative = _prochaine
		if now - MonitorBus.dernier_battement > DELAI_JEU_PERDU or not _udp.is_bound():
			_udp.close()
			if _udp.bind(PORT) != OK:
				push_error("monitoring : impossible d'écouter sur le port %d" % PORT)


func _ecran_valide(numero: int) -> int:
	return numero if numero < DisplayServer.get_screen_count() else 0


func _regler_fenetre() -> void:
	var fen := get_window()
	fen.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	fen.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	fen.content_scale_size = TAILLE_INTERFACE
	fen.content_scale_factor = _zoom
	print("Monitoring : %d écran(s), interface %s, zoom %.1f" % [
		DisplayServer.get_screen_count(), TAILLE_INTERFACE, _zoom])
	if PLEIN_ECRAN_AU_DEMARRAGE:
		_mettre_plein_ecran()
	else:
		_mettre_fenetre()


func _mettre_fenetre() -> void:
	var fen := get_window()
	var ecran := _ecran_valide(ECRAN_FENETRE)
	var origine := DisplayServer.screen_get_position(ecran)
	var dimension := DisplayServer.screen_get_size(ecran)
	var taille := TAILLE_FENETRE.min(dimension)
	fen.mode = Window.MODE_WINDOWED
	fen.size = taille
	fen.position = origine + (dimension - taille) / 2


func _mettre_plein_ecran() -> void:
	var fen := get_window()
	var ecran := _ecran_valide(ECRAN_PLEIN_ECRAN)
	# on pose d'abord la fenêtre sur le bon écran : le plein écran s'applique à l'écran courant
	fen.mode = Window.MODE_WINDOWED
	fen.position = DisplayServer.screen_get_position(ecran) + Vector2i(60, 60)
	fen.current_screen = ecran
	await get_tree().process_frame
	fen.mode = Window.MODE_FULLSCREEN


func _est_plein_ecran() -> bool:
	var m := get_window().mode
	return m == Window.MODE_FULLSCREEN or m == Window.MODE_EXCLUSIVE_FULLSCREEN


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var fen := get_window()
	match event.keycode:
		KEY_EQUAL, KEY_PLUS, KEY_KP_ADD:
			_zoom = clampf(_zoom + 0.1, 0.5, 4.0)
			fen.content_scale_factor = _zoom
		KEY_MINUS, KEY_KP_SUBTRACT:
			_zoom = clampf(_zoom - 0.1, 0.5, 4.0)
			fen.content_scale_factor = _zoom
		KEY_F11:
			if _est_plein_ecran():
				_mettre_fenetre()
			else:
				_mettre_plein_ecran()
