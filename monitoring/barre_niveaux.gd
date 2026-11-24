class_name BarreNiveaux
extends Control

const C_VIDE := Color("#242422")
const C_NIVEAUX := [Color("#6b5a2a"), Color("#a57d17"), Color("#eda100")]
const C_TEXTE := Color("#f0efec")
const C_MUET := Color("#8a897f")
const NOMS := ["Doux", "Moyen", "Fort"]
const HAUTEUR := 14.0
const TAILLE_TEXTE := 18

var seuil_doux := 150.0
var seuil_fort := 300.0
var police: Font
var police_gras: Font
var niveau := 0
var _cran := StyleBoxFlat.new()


func _ready() -> void:
	custom_minimum_size = Vector2(0, HAUTEUR + 10.0 + 24.0)
	_cran.set_corner_radius_all(2)


func maj(pic: float) -> void:
	if pic < 0.0:
		niveau = 0
	else:
		niveau = 1 if pic < seuil_doux else (2 if pic < seuil_fort else 3)
	queue_redraw()


func _draw() -> void:
	var l := (size.x - 8.0) / 3.0
	for i in 3:
		_cran.bg_color = C_NIVEAUX[i] if i < niveau else C_VIDE
		draw_style_box(_cran, Rect2(i * (l + 4.0), 0.0, l, HAUTEUR))

	var y := HAUTEUR + 10.0 + police.get_ascent(TAILLE_TEXTE)
	var tiers := size.x / 3.0
	for i in 3:
		var actif := niveau == i + 1
		var f := police_gras if actif else police
		var w := f.get_string_size(NOMS[i], HORIZONTAL_ALIGNMENT_LEFT, -1, TAILLE_TEXTE).x
		var x := 0.0 if i == 0 else (tiers + (tiers - w) / 2.0 if i == 1 else size.x - w)
		draw_string(f, Vector2(x, y), NOMS[i], HORIZONTAL_ALIGNMENT_LEFT, -1, TAILLE_TEXTE, C_TEXTE if actif else C_MUET)
