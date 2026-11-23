extends Node

# autoload : F11 doit marcher au menu comme en partie, sans dupliquer le code par scene

# HUD et menus sont dessines pour cette hauteur ; au-dela, le GPU integre du NUC
# ne tient plus 60 fps en 3D (4K = 4x plus de pixels)
const HAUTEUR_BASE := 1080.0


func _ready() -> void:
	get_viewport().scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR
	get_viewport().size_changed.connect(ajuster_rendu)
	ajuster_rendu()


# 3D sous-echantillonnee, 2D agrandie : le HUD garde la taille qu'il a en 1080p, net en natif
func ajuster_rendu() -> void:
	var fenetre := get_window()
	# pas get_visible_rect() : il est deja divise par le facteur 2D
	var h := float(fenetre.size.y)
	fenetre.content_scale_factor = maxf(1.0, h / HAUTEUR_BASE)
	fenetre.scaling_3d_scale = minf(1.0, HAUTEUR_BASE / h)


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F11:
		basculer()
		get_viewport().set_input_as_handled()


func basculer() -> void:
	if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		# le plein ecran force le drapeau borderless, il ne se remet pas seul
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
