extends Control
## Menu principal : Jouer (Grand Prix ou un parcours seul) / Quitter.

@onready var panneau_principal: VBoxContainer = $Centre/Panneaux/PanneauPrincipal
@onready var panneau_jouer: VBoxContainer = $Centre/Panneaux/PanneauJouer
@onready var titre: Label = $Titre


func _ready() -> void:
    panneau_principal.get_node("BoutonJouer").pressed.connect(_sur_jouer)
    panneau_principal.get_node("BoutonQuitter").pressed.connect(_sur_quitter)
    panneau_jouer.get_node("BoutonGrandPrix").pressed.connect(_lancer.bind(-1))
    for i in range(5):
        panneau_jouer.get_node("BoutonParcours%d" % (i + 1)) \
            .pressed.connect(_lancer.bind(i))
    panneau_jouer.get_node("BoutonRetour").pressed.connect(_sur_retour)
    panneau_principal.get_node("BoutonJouer").grab_focus()


func _sur_jouer() -> void:
    titre.visible = false
    panneau_principal.visible = false
    panneau_jouer.visible = true
    panneau_jouer.get_node("BoutonGrandPrix").grab_focus()


func _sur_retour() -> void:
    titre.visible = true
    panneau_jouer.visible = false
    panneau_principal.visible = true
    panneau_principal.get_node("BoutonJouer").grab_focus()


func _sur_quitter() -> void:
    get_tree().quit()


func _lancer(map: int) -> void:
    Partie.map_seule = map
    get_tree().change_scene_to_file("res://jeu/jeu.tscn")


func _unhandled_input(evenement: InputEvent) -> void:
    if evenement.is_action_pressed("ui_cancel") and panneau_jouer.visible:
        _sur_retour()
