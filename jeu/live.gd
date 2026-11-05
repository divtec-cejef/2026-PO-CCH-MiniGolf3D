extends Node

const TAILLE := Vector2i(854, 480)
const PERIODE := 1.0 / 30.0
# le panel relance "live on" chaque seconde : au-dela, il est parti
const COUPURE := 2.0

var _vue: SubViewport
var _rd: RenderingDevice
var _socket := PacketPeerUDP.new()
var _verrou := Mutex.new()
var _reste := 0.0
var _suivant := 0.0
var _dessin := 0.0
var _en_vol := false
var _tache := -1
var _actif := false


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


func allumer(ip: String, port: int) -> void:
	if _rd == null:
		return
	_reste = COUPURE
	_actif = true
	_verrou.lock()
	_socket.set_dest_address(ip, port)
	_verrou.unlock()
	_vue.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	set_process(true)


func eteindre() -> void:
	_actif = false
	set_process(false)
	_attendre()
	if _vue:
		_vue.render_target_update_mode = SubViewport.UPDATE_DISABLED


func _process(delta: float) -> void:
	_reste -= delta
	if _reste <= 0.0:
		eteindre()
		return
	# une fenetre reduite n'est plus dessinee : sans ca, plus aucune image et le rappel n'arrive pas
	_dessin -= delta
	if _dessin <= 0.0 and not DisplayServer.window_can_draw():
		_dessin = PERIODE / 2.0
		RenderingServer.force_draw(false)
	_suivant -= delta
	if _en_vol or _suivant > 0.0:
		return
	if _tache >= 0 and not WorkerThreadPool.is_task_completed(_tache):
		return
	_attendre()
	_suivant = PERIODE
	_en_vol = true
	var rid := _vue.get_texture().get_rid()
	# texture_get_data_async echoue hors du fil de rendu
	# en cas d'echec le rappel ne vient jamais : sans ca le live resterait fige
	RenderingServer.call_on_render_thread(func():
		if _rd.texture_get_data_async(RenderingServer.texture_get_rd_texture(rid), 0, _recu) != OK:
			_en_vol = false)


# une tache jamais attendue fait planter Godot a la fermeture
func _attendre() -> void:
	if _tache >= 0:
		WorkerThreadPool.wait_for_task_completion(_tache)
		_tache = -1


func _recu(donnees: PackedByteArray) -> void:
	if not _actif:
		_en_vol = false
		return
	_tache = WorkerThreadPool.add_task(func():
		var image := Image.create_from_data(TAILLE.x, TAILLE.y, false, Image.FORMAT_RGBA8, donnees)
		var jpg := image.save_jpg_to_buffer(0.7)
		_verrou.lock()
		_socket.put_packet(jpg)
		_verrou.unlock())
	_en_vol = false


func _exit_tree() -> void:
	eteindre()
