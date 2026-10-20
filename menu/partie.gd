class_name Partie
extends RefCounted
## État partagé entre le menu et le jeu (variables statiques :
## rien à configurer, pas d'autoload nécessaire).

## -1 = Grand Prix (les 5 maps à la suite),
## sinon index (0 à 4) de la map jouée seule.
static var map_seule := -1

static var gaucher := false

## Dernier nom saisi dans le tableau des scores (pré-rempli ensuite).
static var dernier_nom := ""
