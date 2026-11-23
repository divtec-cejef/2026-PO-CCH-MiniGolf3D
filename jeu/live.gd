extends Node

const TAILLE := Vector2i(480, 270)
const PERIODE := 1.0 / 25.0
# le panel relance "live on" chaque seconde : au-dela, il est parti
const COUPURE := 2.0
const MAX_EN_VOL := 3
# une lecture GPU qui ne revient pas ne doit pas garder sa place
const PERDUE := 1000
# 1200 o au total : sous le MTU du Wi-Fi, donc jamais fragmente
const PAQUET := 1200
const ENTETE := 5

var envoyes := 0
var refus := 0

var _vue: SubViewport
var _rd: RenderingDevice
var _verrou := Mutex.new()
var _reste := 0.0
var _suivant := 0.0
var _dessin := 0.0
var _bilan := 0.0
var _vol := {}
var _serie := 0
var _tache := -1
var _actif := false
var _sortie: Array[PackedByteArray] = []
var _image := 0
var _encodees := 0


func _ready() -> void:
	set_process(false)
	# pas de RenderingDevice en --headless : le live ne fait rien
	_rd = RenderingServer.get_rendering_device()
	if _rd == null:
		return
	_vue = SubViewport.new()
	_vue.size = TAILLE
	_vue.disable_3d = true
	_vue.render_target_update_mode = SubViewport.UPDATE_DISABLED
	# la reduction se fait sur le GPU : lire 1920x1080 sur le CPU coute 25 ms
	var reduit := TextureRect.new()
	reduit.texture = get_tree().root.get_texture()
	reduit.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	reduit.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_vue.add_child(reduit)
	add_child(_vue)


func allumer() -> void:
	if _rd == null:
		return
	if not _actif:
		envoyes = 0
		refus = 0
		_encodees = 0
		_bilan = 5.0
	_reste = COUPURE
	_verrou.lock()
	_actif = true
	_verrou.unlock()
	_vue.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	set_process(true)


func eteindre() -> void:
	_verrou.lock()
	_actif = false
	var tache := _tache
	_tache = -1
	_sortie.clear()
	_vol.clear()
	_verrou.unlock()
	set_process(false)
	_attendre(tache)
	if _vue:
		_vue.render_target_update_mode = SubViewport.UPDATE_DISABLED


# Admin envoie : les paquets partent du meme socket que l'etat
func prendre() -> Array[PackedByteArray]:
	_verrou.lock()
	var paquets := _sortie
	_sortie = []
	_verrou.unlock()
	return paquets


func _process(delta: float) -> void:
	_reste -= delta
	if _reste <= 0.0:
		eteindre()
		return
	_bilan -= delta
	if _bilan <= 0.0:
		_bilan = 5.0
		print("live : %d images, %d paquets envoyes, %d refus" % [_encodees, envoyes, refus])
	# une fenetre reduite n'est plus dessinee : sans ca, plus aucune image et le rappel n'arrive pas
	_dessin -= delta
	if _dessin <= 0.0 and not DisplayServer.window_can_draw():
		_dessin = PERIODE / 2.0
		RenderingServer.force_draw(false)
	_suivant = maxf(_suivant - delta, -PERIODE)
	if _suivant > 0.0:
		return
	_suivant += PERIODE
	var maintenant := Time.get_ticks_msec()
	_verrou.lock()
	for k in _vol.keys():
		if maintenant - _vol[k] > PERDUE:
			_vol.erase(k)
	var plein := _vol.size() >= MAX_EN_VOL
	_serie += 1
	var id := _serie
	if not plein:
		_vol[id] = maintenant
	_verrou.unlock()
	if plein:
		return
	var rid := _vue.get_texture().get_rid()
	# texture_get_data_async echoue hors du fil de rendu
	# en cas d'echec le rappel ne vient jamais : on libere la place tout de suite
	RenderingServer.call_on_render_thread(func():
		if _rd.texture_get_data_async(RenderingServer.texture_get_rd_texture(rid), 0, _recu.bind(id)) != OK:
			_verrou.lock()
			_vol.erase(id)
			_verrou.unlock())


# une tache jamais attendue fait planter Godot a la fermeture
func _attendre(tache: int) -> void:
	if tache >= 0:
		WorkerThreadPool.wait_for_task_completion(tache)


func _recu(donnees: PackedByteArray, id: int) -> void:
	_verrou.lock()
	_vol.erase(id)
	# encodage deja en cours : cette image est perdue, la suivante sera plus fraiche
	if not _actif or (_tache >= 0 and not WorkerThreadPool.is_task_completed(_tache)):
		_verrou.unlock()
		return
	_attendre(_tache)
	_tache = WorkerThreadPool.add_task(_encoder.bind(donnees))
	_verrou.unlock()


func _encoder(donnees: PackedByteArray) -> void:
	var image := Image.create_from_data(TAILLE.x, TAILLE.y, false, Image.FORMAT_RGBA8, donnees)
	var jpg := image.save_jpg_to_buffer(0.7)
	var utile := PAQUET - ENTETE
	var total := ceili(jpg.size() / float(utile))
	_image = (_image + 1) & 0xFFFF
	var paquets: Array[PackedByteArray] = []
	for i in total:
		var paquet := PackedByteArray([0xFE, _image & 0xFF, _image >> 8, i, total])
		paquet.append_array(jpg.slice(i * utile, (i + 1) * utile))
		paquets.append(paquet)
	_verrou.lock()
	if _actif:
		_encodees += 1
		# la plus recente gagne : ce qui n'est pas encore parti est perime
		_sortie = paquets
	_verrou.unlock()


func _exit_tree() -> void:
	eteindre()
