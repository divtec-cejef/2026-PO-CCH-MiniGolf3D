extends Node3D
## Menu principal sur fond 3D animé : l'île finale (map 5) tourne
## lentement derrière les panneaux « verre fumé ».

const CENTRE_ILE := Vector3(0, 0, -11)
const RAYON_CAMERA := 17.0
const HAUTEUR_CAMERA := 8.0

var _angle := 0.0
var _filtres := {}

@onready var camera: Camera3D = $CameraMenu
@onready var titre: Label = $UI/Titre
@onready var panneau_principal: VBoxContainer = $UI/Centre/Carte/Panneaux/PanneauPrincipal
@onready var panneau_jouer: VBoxContainer = $UI/Centre/Carte/Panneaux/PanneauJouer
@onready var panneau_scores: VBoxContainer = $UI/Centre/Carte/Panneaux/PanneauScores
@onready var liste_scores: RichTextLabel = $UI/Centre/Carte/Panneaux/PanneauScores/ListeScores

var choix_main := preload("res://menu/choix_main.gd").new()
var parcours_choisi := -1
var joueur_main := 0


func _ready() -> void:
	if Clubs.panel:
		get_tree().change_scene_to_file.call_deferred("res://panel/panel.tscn")
		return
	if Clubs.monitoring:
		get_tree().change_scene_to_file.call_deferred("res://monitoring/monitoring_app.tscn")
		return
	# la map de fond amène sa caméra d'aperçu : on garde la nôtre
	var cam_map := $MapFond.get_node_or_null("CameraApercu")
	if cam_map != null:
		cam_map.queue_free()
	camera.current = true
	# meme raison que dans jeu.gd : l'SSAO coute ~20 ms par image sur GPU integre
	for e in $MapFond.find_children("*", "WorldEnvironment", true, false):
		e.environment.ssao_enabled = false
	Partie.gaucher = false
	Partie.joueurs = 1
	choix_main.visible = false
	$UI/Centre/Carte/Panneaux.add_child(choix_main)
	choix_main.choisi.connect(_choisir_main)
	choix_main.retour.connect(_retour_parcours)
	panneau_principal.get_node("BoutonJouer").pressed.connect(_sur_jouer)
	panneau_principal.get_node("BoutonDeuxJoueurs").pressed.connect(_sur_deux_joueurs)
	panneau_principal.get_node("BoutonScores").pressed.connect(_sur_scores)
	panneau_principal.get_node("BoutonQuitter").pressed.connect(_sur_quitter)
	panneau_jouer.get_node("BoutonGrandPrix").pressed.connect(_lancer.bind(-1))
	for i in range(5):
		panneau_jouer.get_node("BoutonParcours%d" % (i + 1)) \
			.pressed.connect(_lancer.bind(i))
	panneau_jouer.get_node("BoutonRetour").pressed.connect(_sur_retour)
	var filtres = panneau_scores.get_node("Filtres")
	_filtres["grand_prix"] = filtres.get_node("FiltreGP")
	for i in range(5):
		_filtres["map_%d" % (i + 1)] = filtres.get_node("Filtre%d" % (i + 1))
	for cle in _filtres:
		_filtres[cle].pressed.connect(_montrer.bind(cle))
	panneau_scores.get_node("BoutonRetourScores").pressed.connect(_sur_retour)
	panneau_principal.get_node("BoutonJouer").grab_focus()


func _process(delta: float) -> void:
	_angle += delta * 0.1
	camera.global_position = CENTRE_ILE \
		+ Vector3(sin(_angle) * RAYON_CAMERA, HAUTEUR_CAMERA, cos(_angle) * RAYON_CAMERA)
	camera.look_at(CENTRE_ILE + Vector3(0, 0.5, 0))


func _sur_jouer() -> void:
	Partie.joueurs = 1
	_ouvrir_parcours()


func _sur_deux_joueurs() -> void:
	Partie.joueurs = 2
	_ouvrir_parcours()


func _ouvrir_parcours() -> void:
	titre.visible = false
	panneau_principal.visible = false
	panneau_jouer.visible = true
	panneau_jouer.get_node("BoutonGrandPrix").grab_focus()


func _sur_scores() -> void:
	titre.visible = false
	panneau_principal.visible = false
	panneau_scores.visible = true
	_montrer("grand_prix")
	panneau_scores.get_node("BoutonRetourScores").grab_focus()


func _sur_retour() -> void:
	choix_main.visible = false
	titre.visible = true
	panneau_jouer.visible = false
	panneau_scores.visible = false
	panneau_principal.visible = true
	panneau_principal.get_node("BoutonJouer").grab_focus()


func _sur_quitter() -> void:
	get_tree().quit()


func _lancer(map: int) -> void:
	parcours_choisi = map
	joueur_main = 0
	panneau_jouer.visible = false
	choix_main.parcours.text = "Grand Prix · 5 parcours" if map == -1 else "Parcours %d" % (map + 1)
	choix_main.pour_joueur(-1 if Partie.joueurs == 1 else 0)
	choix_main.visible = true
	choix_main.droite.grab_focus()


func _choisir_main(gauche: bool) -> void:
	if Partie.joueurs == 2:
		Partie.gauchers[joueur_main] = gauche
		if joueur_main == 0:
			joueur_main = 1
			choix_main.pour_joueur(1)
			choix_main.droite.grab_focus()
			return
		Partie.gaucher = Partie.gauchers[0]
	else:
		Partie.gaucher = gauche
	Partie.map_seule = parcours_choisi
	get_tree().change_scene_to_file("res://jeu/jeu.tscn")


func _retour_parcours() -> void:
	if joueur_main == 1:
		joueur_main = 0
		choix_main.pour_joueur(0)
		choix_main.droite.grab_focus()
		return
	choix_main.visible = false
	panneau_jouer.visible = true
	var nom := "BoutonGrandPrix" if parcours_choisi == -1 else "BoutonParcours%d" % (parcours_choisi + 1)
	panneau_jouer.get_node(nom).grab_focus()


func _montrer(cle: String) -> void:
	for autre in _filtres:
		_filtres[autre].modulate = Color(1, 0.88, 0.5) if autre == cle else Color(1, 1, 1)
	var noms := {"grand_prix": "Grand Prix"}
	for i in range(5):
		noms["map_%d" % (i + 1)] = "Parcours %d" % (i + 1)
	var texte := "[center][color=#ffe9a8]%s[/color][/center]\n\n" % noms[cle]
	var liste := Scores.charger(cle)
	if liste.is_empty():
		texte += "[center][color=#d8e6da]Aucun score pour l'instant.\nÀ toi de jouer ![/color][/center]"
	else:
		var couleurs := ["#ffd75e", "#ccd6dd", "#e2a06a"]
		for i in range(liste.size()):
			var c: String = couleurs[i] if i < 3 else "#f2f5f2"
			texte += "[code][color=%s]%2d.  %-12s %3d coups[/color][/code]\n" % [c, i + 1, liste[i][0], liste[i][1]]
	liste_scores.text = texte


# lu par le panel (admin.gd) : l'etape se deduit des panneaux visibles
func etape() -> String:
	if choix_main.visible:
		return "main"
	if panneau_jouer.visible:
		return "parcours"
	if panneau_scores.visible:
		return "scores"
	return "accueil"


# meme chemin qu'Echap, pour le panel
func reculer() -> bool:
	if choix_main.visible:
		_retour_parcours()
		return true
	if panneau_jouer.visible or panneau_scores.visible:
		_sur_retour()
		return true
	return false


func _unhandled_input(evenement: InputEvent) -> void:
	if evenement.is_action_pressed("ui_cancel") and reculer():
		get_viewport().set_input_as_handled()
