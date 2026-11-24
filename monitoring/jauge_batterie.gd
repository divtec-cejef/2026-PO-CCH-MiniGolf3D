class_name JaugeBatterie
extends Control

const C_ICONE := Color("#c3c2b7")
const C_BAS := Color("#ef5350")
const TAILLE_TEXTE := 20
const LARGEUR_ICONE := 34.0
const HAUTEUR_ICONE := 16.0
const ECART := 10.0

var police: Font
var _valeur := 0
var _contour := StyleBoxFlat.new()
var _remplissage := StyleBoxFlat.new()


func _ready() -> void:
	custom_minimum_size = Vector2(0, 24.0)
	_contour.bg_color = Color.TRANSPARENT
	_contour.set_border_width_all(2)
	_contour.set_corner_radius_all(3)
	_remplissage.set_corner_radius_all(1)


func maj(valeur: int) -> void:
	_valeur = clampi(valeur, 0, 100)
	custom_minimum_size.x = LARGEUR_ICONE + 4.0 + ECART + police.get_string_size(_texte(), HORIZONTAL_ALIGNMENT_LEFT, -1, TAILLE_TEXTE).x
	queue_redraw()


func _draw() -> void:
	var c := C_BAS if _valeur <= 20 else C_ICONE
	var y := (size.y - HAUTEUR_ICONE) / 2.0
	_contour.border_color = c
	draw_style_box(_contour, Rect2(0, y, LARGEUR_ICONE, HAUTEUR_ICONE))
	_remplissage.bg_color = c
	draw_style_box(_remplissage, Rect2(4, y + 4, 26.0 * _valeur / 100.0, HAUTEUR_ICONE - 8.0))
	draw_rect(Rect2(LARGEUR_ICONE + 1.0, y + 5.0, 3, 6), c)
	var base := size.y / 2.0 + (police.get_ascent(TAILLE_TEXTE) - police.get_descent(TAILLE_TEXTE)) / 2.0
	draw_string(police, Vector2(LARGEUR_ICONE + 4.0 + ECART, base), _texte(), HORIZONTAL_ALIGNMENT_LEFT, -1, TAILLE_TEXTE, c)


func _texte() -> String:
	return "%d %%" % _valeur
