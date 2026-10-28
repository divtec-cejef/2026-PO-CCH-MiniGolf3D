class_name JaugeBatterie
extends Control
## Jauge ronde de batterie avec le pourcentage au centre.

const C_FOND := Color("#23262c")

var _valeur := 0
var _couleur := Color("#565a62")


func _ready() -> void:
	custom_minimum_size = Vector2(52, 52)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER


func maj(valeur: int, couleur: Color) -> void:
	_valeur = clampi(valeur, 0, 100)
	_couleur = couleur
	queue_redraw()


func _draw() -> void:
	var centre := size / 2.0
	var rayon := minf(size.x, size.y) / 2.0 - 4.0
	draw_arc(centre, rayon, 0.0, TAU, 48, C_FOND, 5.0, true)
	if _valeur > 0:
		draw_arc(centre, rayon, -PI / 2.0, -PI / 2.0 + TAU * _valeur / 100.0, 48, _couleur, 5.0, true)
	var f := ThemeDB.fallback_font
	var texte := "%d%%" % _valeur
	var largeur := f.get_string_size(texte, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	draw_string(f, Vector2(centre.x - largeur / 2.0, centre.y + 4.5), texte,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 12, _couleur)
