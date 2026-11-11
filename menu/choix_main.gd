extends VBoxContainer

signal choisi(gauche: bool)
signal retour

var gauche: Button
var droite: Button
var revenir: Button
var parcours: Label
var titre: Label
var consigne: Label


func _init() -> void:
	name = "ChoixMain"
	add_theme_constant_override("separation", 20)
	parcours = texte("", 18, Color(0.72, 0.83, 0.74))
	titre = texte("À toi de jouer !", 44, Color(1, 0.92, 0.55))
	consigne = texte("Choisis ton côté pour commencer.", 22, Color.WHITE)
	var choix := HBoxContainer.new()
	choix.add_theme_constant_override("separation", 20)
	add_child(choix)
	gauche = bouton("Gaucher", Vector2(250, 112), 32)
	droite = bouton("Droitier", Vector2(250, 112), 32)
	choix.add_child(gauche)
	choix.add_child(droite)
	gauche.pressed.connect(func(): choisi.emit(true))
	droite.pressed.connect(func(): choisi.emit(false))
	texte("Vise avec le club, puis frappe. À toi de doser !", 18, Color(0.72, 0.83, 0.74))
	revenir = bouton("Retour aux parcours", Vector2(240, 48), 19)
	revenir.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	add_child(revenir)
	revenir.pressed.connect(func(): retour.emit())


func pour_joueur(i: int) -> void:
	titre.text = "À toi de jouer !" if i == -1 else "Joueur %d" % (i + 1)
	titre.add_theme_color_override("font_color", Color(1, 0.92, 0.55) if i == -1 else Partie.COULEURS[i])
	revenir.text = "Retour au joueur 1" if i == 1 else "Retour aux parcours"


func texte(contenu: String, taille: int, couleur: Color) -> Label:
	var label := Label.new()
	label.text = contenu
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", taille)
	label.add_theme_color_override("font_color", couleur)
	add_child(label)
	return label


static func bouton(contenu: String, taille: Vector2, police: int) -> Button:
	var b := Button.new()
	b.text = contenu
	b.custom_minimum_size = taille
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size", police)
	b.add_theme_color_override("font_color", Color.WHITE)
	for etat in ["normal", "hover", "pressed", "focus", "disabled"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.13, 0.36, 0.19)
		style.set_corner_radius_all(10)
		style.content_margin_left = 20
		style.content_margin_right = 20
		style.content_margin_top = 10
		style.content_margin_bottom = 10
		if etat == "hover" or etat == "focus":
			style.bg_color = Color(0.19, 0.48, 0.26)
			style.set_border_width_all(2)
			style.border_color = Color(1, 0.84, 0.3)
		elif etat == "pressed":
			style.bg_color = Color(0.09, 0.26, 0.13)
		elif etat == "disabled":
			style.bg_color = Color(0.12, 0.2, 0.14, 0.8)
		b.add_theme_stylebox_override(etat, style)
	return b
