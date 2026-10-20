class_name Hud
extends CanvasLayer

signal changer_main

var main: Button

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


func _ready() -> void:
	main = preload("res://menu/choix_main.gd").bouton("", Vector2(210, 44), 18)
	main.name = "Main"
	main.focus_mode = Control.FOCUS_NONE
	add_child(main)
	main.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	main.offset_left = -228
	main.offset_right = -18
	main.offset_top = 14
	main.offset_bottom = 58
	main.pressed.connect(func(): changer_main.emit())
	maj_main(Partie.gaucher, true)


func maj_main(gauche: bool, disponible: bool) -> void:
	# FIXME: inverse comme dans menu/choix_main.gd
	main.text = ("Droitier" if gauche else "Gaucher") + " · changer"
	main.disabled = not disponible
	main.tooltip_text = "Changer de côté" if disponible else "Attends la fin du geste et l'arrêt de la balle"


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
