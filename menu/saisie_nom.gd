extends CanvasLayer
## Petite boîte "Top 5 ! Ton nom :" affichée en fin de partie.

signal valide(nom: String)

@onready var champ: LineEdit = $Panneau/Cadre/Boite/Champ


func _ready() -> void:
	champ.text = Partie.dernier_nom
	champ.grab_focus()
	champ.select_all()
	champ.text_submitted.connect(func(_t): _soumettre())
	$Panneau/Cadre/Boite/BoutonValider.pressed.connect(_soumettre)


func valider_avec(texte: String) -> void:
	champ.text = texte
	_soumettre()


func _soumettre() -> void:
	var nom := champ.text.strip_edges()
	if nom == "":
		nom = "Anonyme"
	Partie.dernier_nom = nom
	valide.emit(nom)
	queue_free()
