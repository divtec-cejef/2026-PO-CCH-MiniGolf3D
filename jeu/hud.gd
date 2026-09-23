class_name Hud
extends CanvasLayer

# la jauge est coupee en trois : faible, moyen, fort. Les memes bornes decoupent
# les trois zones colorees posees derriere elle dans hud.tscn.
const MOYEN := 1.0 / 3.0
const FORT := 2.0 / 3.0
const VERT := Color(0.35, 0.85, 0.4)
const JAUNE := Color(0.95, 0.82, 0.25)
const ROUGE := Color(0.9, 0.28, 0.22)

@onready var infos: Label = $Infos
@onready var jauge: ProgressBar = $Jauge
@onready var remplissage: StyleBoxFlat = jauge.get_theme_stylebox("fill")
@onready var message: Label = $Message


func maj(trou: int, nb_trous: int, coups: int, total: int) -> void:
	infos.text = "Trou %d/%d    Coups : %d    Total : %d" % [trou, nb_trous, coups, total]


func maj_jauge(ratio: float) -> void:
	jauge.value = ratio * 100.0
	if ratio < MOYEN:
		remplissage.bg_color = VERT
	elif ratio < FORT:
		remplissage.bg_color = JAUNE
	else:
		remplissage.bg_color = ROUGE


func afficher(txt: String) -> void:
	message.text = txt


func statut_club(txt: String) -> void:
	$Club.text = txt
