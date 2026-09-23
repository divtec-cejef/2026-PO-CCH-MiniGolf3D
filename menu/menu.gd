extends Control
## Menu principal : Jouer (Grand Prix ou un parcours seul) / Quitter.

@onready var panneau_principal: VBoxContainer = $Centre/Panneaux/PanneauPrincipal
@onready var panneau_jouer: VBoxContainer = $Centre/Panneaux/PanneauJouer
@onready var titre: Label = $Titre
@onready var panneau_scores: VBoxContainer = $Centre/Panneaux/PanneauScores
@onready var liste_scores: Label = $Centre/Panneaux/PanneauScores/ListeScores


func _ready() -> void:
    panneau_principal.get_node("BoutonJouer").pressed.connect(_sur_jouer)
    panneau_principal.get_node("BoutonScores").pressed.connect(_sur_scores)
    panneau_principal.get_node("BoutonQuitter").pressed.connect(_sur_quitter)
    panneau_jouer.get_node("BoutonGrandPrix").pressed.connect(_lancer.bind(-1))
    for i in range(5):
        panneau_jouer.get_node("BoutonParcours%d" % (i + 1)) \
            .pressed.connect(_lancer.bind(i))
    panneau_jouer.get_node("BoutonRetour").pressed.connect(_sur_retour)
    var filtres = panneau_scores.get_node("Filtres")
    filtres.get_node("FiltreGP").pressed.connect(_montrer.bind("grand_prix"))
    for i in range(5):
        filtres.get_node("Filtre%d" % (i + 1)).pressed.connect(_montrer.bind("map_%d" % (i + 1)))
    panneau_scores.get_node("BoutonRetourScores").pressed.connect(_sur_retour)
    panneau_principal.get_node("BoutonJouer").grab_focus()


func _sur_jouer() -> void:
    titre.visible = false
    panneau_principal.visible = false
    panneau_jouer.visible = true
    panneau_jouer.get_node("BoutonGrandPrix").grab_focus()


func _sur_retour() -> void:
    titre.visible = true
    panneau_jouer.visible = false
    panneau_scores.visible = false
    panneau_principal.visible = true
    panneau_principal.get_node("BoutonJouer").grab_focus()


func _sur_scores() -> void:
    titre.visible = false
    panneau_principal.visible = false
    panneau_scores.visible = true
    _montrer("grand_prix")
    panneau_scores.get_node("BoutonRetourScores").grab_focus()


func _montrer(cle: String) -> void:
    var noms := {"grand_prix": "Grand Prix"}
    for i in range(5):
        noms["map_%d" % (i + 1)] = "Parcours %d" % (i + 1)
    var lignes := ["— %s —" % noms[cle], ""]
    var liste := Scores.charger(cle)
    if liste.is_empty():
        lignes.append("Aucun score pour l'instant.")
        lignes.append("À toi de jouer !")
    else:
        for i in range(liste.size()):
            lignes.append("%2d.  %-12s %3d coups" % [i + 1, liste[i][0], liste[i][1]])
    liste_scores.text = "\n".join(lignes)


func _sur_quitter() -> void:
    get_tree().quit()


func _lancer(map: int) -> void:
    Partie.map_seule = map
    get_tree().change_scene_to_file("res://jeu/jeu.tscn")


func _unhandled_input(evenement: InputEvent) -> void:
    if evenement.is_action_pressed("ui_cancel") \
            and (panneau_jouer.visible or panneau_scores.visible):
        _sur_retour()
