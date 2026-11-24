class_name Hud
extends CanvasLayer

signal changer_main
signal _resultat_clos

var main: Button
var duel: HBoxContainer
var annonce: Label
var annonce_anim: Tween
var fond: ColorRect

# la jauge est coupee en trois : faible, moyen, fort. Les memes bornes decoupent
# les trois zones colorees posees derriere elle dans hud.tscn.
const MOYEN := 1.0 / 3.0
const FORT := 2.0 / 3.0
const VERT := Color(0.35, 0.85, 0.4)
const JAUNE := Color(0.95, 0.82, 0.25)
const ROUGE := Color(0.9, 0.28, 0.22)
const DROITIER := preload("res://menu/main_droitier.png")
const GAUCHER := preload("res://menu/main_gaucher.png")

@onready var infos: Label = $Infos
@onready var jauge: ProgressBar = $Jauge
@onready var remplissage: StyleBoxFlat = jauge.get_theme_stylebox("fill")
@onready var message: Label = $Message


func _ready() -> void:
	main = preload("res://menu/choix_main.gd").bouton("", Vector2(104, 100), 15)
	main.name = "Main"
	main.focus_mode = Control.FOCUS_NONE
	main.expand_icon = true
	main.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	main.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	for etat in ["normal", "hover", "pressed", "focus", "disabled"]:
		var style: StyleBoxFlat = main.get_theme_stylebox(etat)
		style.content_margin_left = 8
		style.content_margin_right = 8
		style.content_margin_top = 6
		style.content_margin_bottom = 4
	add_child(main)
	main.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	main.offset_left = -122
	main.offset_right = -18
	main.offset_top = 14
	main.offset_bottom = 114
	main.pressed.connect(func(): changer_main.emit())
	# masqué en partie : le côté se choisit avant de jouer (et depuis le panel)
	main.visible = false
	maj_main(Partie.gaucher, true)
	duel = HBoxContainer.new()
	duel.visible = false
	duel.offset_left = 18
	duel.offset_top = 14
	duel.add_theme_constant_override("separation", 28)
	add_child(duel)
	annonce = Label.new()
	annonce.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	annonce.anchor_left = 0.0
	annonce.anchor_right = 1.0
	annonce.offset_left = 0
	annonce.offset_right = 0
	annonce.offset_top = 230
	annonce.offset_bottom = 330
	annonce.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	annonce.label_settings = _reglages(64, Color.WHITE)
	annonce.modulate.a = 0.0
	annonce.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(annonce)


func maj_main(gauche: bool, disponible: bool) -> void:
	main.text = "Gaucher" if gauche else "Droitier"
	main.icon = GAUCHER if gauche else DROITIER
	main.disabled = not disponible
	main.tooltip_text = "Changer de côté" if disponible else "Attends la fin du geste et l'arrêt de la balle"


func maj(trou: int, nb_trous: int, coups: int, total: int) -> void:
	infos.text = "Trou %d/%d    Coups : %d    Total : %d" % [trou, nb_trous, coups, total]


func _reglages(taille: int, couleur: Color) -> LabelSettings:
	var r := LabelSettings.new()
	r.font_size = taille
	r.font_color = couleur
	r.outline_size = 10
	r.outline_color = Color(0, 0, 0, 0.85)
	r.shadow_color = Color(0, 0, 0, 0.65)
	r.shadow_offset = Vector2(2, 2)
	return r


func maj_duel(trou: int, nb_trous: int, coups: Array, totaux: Array, tour: int) -> void:
	infos.visible = false
	duel.visible = true
	if duel.get_child_count() == 0:
		for i in range(coups.size() + 1):
			duel.add_child(Label.new())
	var tete: Label = duel.get_child(0)
	tete.label_settings = _reglages(22, Color.WHITE)
	tete.text = "Trou %d/%d" % [trou, nb_trous]
	for i in coups.size():
		var l: Label = duel.get_child(i + 1)
		var actif := i == tour
		l.label_settings = _reglages(26 if actif else 20, Partie.COULEURS[i])
		l.modulate.a = 1.0 if actif else 0.7
		l.text = "J%d  %d coups  (total %d)" % [i + 1, coups[i], totaux[i]]


func bandeau(txt: String, couleur: Color) -> void:
	if annonce_anim != null:
		annonce_anim.kill()
	annonce.text = txt
	annonce.label_settings.font_color = couleur
	annonce.modulate.a = 0.0
	annonce_anim = create_tween()
	annonce_anim.tween_property(annonce, "modulate:a", 1.0, 0.15)
	annonce_anim.tween_interval(1.0)
	annonce_anim.tween_property(annonce, "modulate:a", 0.0, 0.45)


func resultat(titre: String, detail: String) -> void:
	if fond != null:
		_resultat_clos.emit()
	var ecran := ColorRect.new()
	fond = ecran
	ecran.color = Color(0.05, 0.07, 0.06)
	ecran.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var colonne := VBoxContainer.new()
	colonne.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	colonne.alignment = BoxContainer.ALIGNMENT_CENTER
	colonne.add_theme_constant_override("separation", 24)
	ecran.add_child(colonne)
	for t in [[titre, 72, Color(1, 0.94, 0.55)], [detail, 32, Color.WHITE]]:
		var l := Label.new()
		l.text = t[0]
		l.label_settings = _reglages(t[1], t[2])
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		colonne.add_child(l)
	var minuteur := Timer.new()
	minuteur.one_shot = true
	minuteur.wait_time = 8.0
	minuteur.timeout.connect(_resultat_clos.emit)
	ecran.add_child(minuteur)
	add_child(ecran)
	minuteur.start()
	await _resultat_clos
	ecran.queue_free()
	if fond == ecran:
		fond = null


func clore_resultat() -> void:
	if fond != null:
		_resultat_clos.emit()


func _input(event: InputEvent) -> void:
	if fond == null or not event.is_pressed() or event.is_echo():
		return
	if event is InputEventKey or event is InputEventMouseButton:
		_resultat_clos.emit()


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
