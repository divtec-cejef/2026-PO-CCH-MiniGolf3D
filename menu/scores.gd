class_name Scores
extends RefCounted
## Meilleurs scores, sauvés dans user://scores.cfg (fichier texte lisible).
## Clés : "grand_prix" ou "map_1" .. "map_5". Moins de coups = mieux.

const FICHIER := "user://scores.cfg"
const TAILLE := 5


static func charger(cle: String) -> Array:
	var cfg := ConfigFile.new()
	cfg.load(FICHIER)  # silencieux si le fichier n'existe pas encore
	return cfg.get_value(cle, "scores", [])


static func qualifie(cle: String, coups: int) -> bool:
	var liste := charger(cle)
	return liste.size() < TAILLE or coups < liste[-1][1]


static func ajouter(cle: String, nom: String, coups: int) -> void:
	var liste := charger(cle)
	liste.append([nom, coups])
	liste.sort_custom(func(a, b): return a[1] < b[1])
	if liste.size() > TAILLE:
		liste.resize(TAILLE)
	var cfg := ConfigFile.new()
	cfg.load(FICHIER)
	cfg.set_value(cle, "scores", liste)
	cfg.save(FICHIER)
