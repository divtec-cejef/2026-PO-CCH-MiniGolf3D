# Sons et scores du minigolf

Sons **synthétisés maison** (libres de droits). Le module gère aussi
l'affichage du score en haut de l'écran.

## Installation (une seule étape manuelle)

1. Dossier `sons/` à la racine du projet.
2. Projet → Paramètres du projet → **Généraux → Chargement automatique**
   (Autoload) : chemin `res://sons/sons.gd`, nom de nœud **Sons**, Ajouter.
3. Rien d'autre à modifier. Le module se resynchronise en continu :
   il retrouve tout seul la balle et les zones à **chaque map**, quelle
   que soit la façon dont le jeu enchaîne les niveaux.

## Ce que fait le module

| Événement | Effet | Détection |
|---|---|---|
| Frappe | « toc » feutré (hauteur légèrement variée) | accélération soudaine de la balle |
| Eau | +1 coup, **sans bruit** | zone `eau` |
| Trou | « plop » doux dans le gobelet, puis jingle + **bannière à l'écran** | zone `trou` |

Scores (**par = 4**), jingle + bannière colorée en haut de l'écran :
1 coup = **HOLE IN ONE !** (doré) · 2 = **EAGLE !** · 3 = **BIRDIE !** ·
4 = **PAR** · 5 et plus = juste le bruit du trou, sans bannière.
Le compteur repart à zéro à chaque nouvelle map.

## API pour le code du jeu (optionnel)

```gdscript
Sons.auto_detection = false  # coupe détection de frappe + comptage auto
Sons.frappe()                # joue le toc et incrémente Sons.coups
Sons.score(n)                # jingle + bannière du score n (1 à 4)
Sons.reinitialiser()         # rejouer un trou sans changer de map
```

## Personnalisation

Volumes en tête de `sons.gd` (`_lecteur(...)`), taille/couleurs de la
bannière dans `_creer_etiquette()` et `_SCORES`. Pour remplacer un son,
écraser le `.wav` du même nom (44.1 kHz mono conseillé).
