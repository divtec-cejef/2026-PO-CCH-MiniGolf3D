extends Node

# autoload : F11 doit marcher au menu comme en partie, sans dupliquer le code par scene

# au-dela, le GPU integre du NUC ne tient plus 60 fps (4K = 4x plus de pixels)
const HAUTEUR_3D_MAX := 1080.0


func _ready() -> void:
	get_viewport().scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR
	get_viewport().size_changed.connect(ajuster_rendu)
	ajuster_rendu()


# seule la 3D est sous-echantillonnee : le HUD et les menus restent nets en natif
func ajuster_rendu() -> void:
	var vue := get_viewport()
	vue.scaling_3d_scale = minf(1.0, HAUTEUR_3D_MAX / vue.get_visible_rect().size.y)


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
