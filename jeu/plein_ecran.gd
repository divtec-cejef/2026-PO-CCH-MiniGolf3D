extends Node

# autoload : F11 doit marcher au menu comme en partie, sans dupliquer le code par scene

# HUD et menus sont dessines pour cette hauteur ; au-dela, le GPU integre du NUC
# ne tient plus 60 fps en 3D (4K = 4x plus de pixels)
const HAUTEUR_BASE := 1080.0

var _mesures: Label
var _bilan := 0.0


func _ready() -> void:
	get_viewport().scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR
	get_viewport().size_changed.connect(ajuster_rendu)
	ajuster_rendu()
	var couche := CanvasLayer.new()
	couche.layer = 100
	add_child(couche)
	_mesures = Label.new()
	_mesures.position = Vector2(12, 120)
	_mesures.add_theme_font_size_override("font_size", 18)
	_mesures.add_theme_color_override("font_outline_color", Color.BLACK)
	_mesures.add_theme_constant_override("outline_size", 6)
	_mesures.visible = false
	couche.add_child(_mesures)


# 3D sous-echantillonnee, 2D agrandie : le HUD garde la taille qu'il a en 1080p, net en natif
func ajuster_rendu() -> void:
	var fenetre := get_window()
	# pas get_visible_rect() : il est deja divise par le facteur 2D
	var h := float(fenetre.size.y)
	fenetre.content_scale_factor = maxf(1.0, h / HAUTEUR_BASE)
	fenetre.scaling_3d_scale = minf(1.0, HAUTEUR_BASE / h)


func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode == KEY_F11:
		basculer()
		get_viewport().set_input_as_handled()
	elif event.keycode == KEY_F3:
		_mesures.visible = not _mesures.visible
		RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), _mesures.visible)
		get_viewport().set_input_as_handled()


func basculer() -> void:
	var mode := DisplayServer.window_get_mode()
	if mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		# le plein ecran force le drapeau borderless, il ne se remet pas seul
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
	else:
		# le plein ecran simple laisse une ligne d'1 px : Windows recompose alors chaque image en 4K
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)


# F3 : de quoi dire sur le NUC si c'est le GPU, le CPU ou l'affichage qui limite
func _process(delta: float) -> void:
	if not _mesures.visible:
		return
	_bilan -= delta
	if _bilan > 0.0:
		return
	_bilan = 0.5
	var vue := get_viewport()
	var rid := vue.get_viewport_rid()
	var fenetre := get_window()
	var modes := {DisplayServer.WINDOW_MODE_WINDOWED: "fenetre", DisplayServer.WINDOW_MODE_MAXIMIZED: "maximisee",
		DisplayServer.WINDOW_MODE_FULLSCREEN: "plein ecran", DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN: "exclusif"}
	var live: Node = Admin.get("_live")
	_mesures.text = "%d fps   GPU %.1f ms   CPU rendu %.1f ms   image %.1f ms\nfenetre %dx%d (%s)   3D %dx%d   2D x%.2f   live %s" % [
		Engine.get_frames_per_second(),
		RenderingServer.viewport_get_measured_render_time_gpu(rid),
		RenderingServer.viewport_get_measured_render_time_cpu(rid),
		Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		fenetre.size.x, fenetre.size.y, modes.get(DisplayServer.window_get_mode(), "?"),
		roundi(fenetre.size.x * vue.scaling_3d_scale), roundi(fenetre.size.y * vue.scaling_3d_scale),
		fenetre.content_scale_factor,
		"on" if live != null and live.get("_actif") else "off"]
