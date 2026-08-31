# Maps MiniGolf 3D — mode d'emploi

5 parcours prêts à l'emploi : `map_1.tscn` à `map_5.tscn` (Godot 4).
Chaque map se lance seule (ouvrir la scène puis **F6**) : elle contient son
éclairage, son ciel et une caméra d'aperçu.

## Les 5 parcours

| Map | Description | Obstacles |
|-----|-------------|-----------|
| 1 | La ligne droite | — |
| 2 | Le virage au sable (coude à gauche) | Sable |
| 3 | Le pont (rivière à traverser par un pont étroit) | Eau |
| 4 | Le zigzag (couloir en S) | Sable + poche d'eau piège |
| 5 | L'île finale (grand bassin central à contourner) | Eau + sable des deux côtés |

## Conventions (pour brancher la balle)

- **`Depart`** (Marker3D) : position où faire apparaître la balle au début
  du trou et après une pénalité si aucun coup n'a encore été joué.
- **Area3D dans le groupe `"trou"`** : zone au fond de la cavité du trou.
  Quand la balle y entre → trou réussi, passer à la map suivante.
- **Area3D dans le groupe `"sable"`** : la balle doit être **ralentie**
  tant qu'elle est dedans (ex. : augmenter `linear_damp` de la balle à
  l'entrée, le remettre à la normale à la sortie).
- **Area3D dans le groupe `"eau"`** : la balle est tombée à l'eau →
  **+1 coup de pénalité** et replacer la balle **à l'endroit de son
  dernier coup** (mémoriser la position de la balle à chaque frappe).

Exemple de branchement côté balle (à adapter) :

```gdscript
# Sur chaque Area3D des maps, ou depuis un script global :
func _ready():
    for zone in get_tree().get_nodes_in_group("eau"):
        zone.body_entered.connect(_sur_entree_eau)
    for zone in get_tree().get_nodes_in_group("sable"):
        zone.body_entered.connect(_sur_entree_sable)
        zone.body_exited.connect(_sur_sortie_sable)
    for zone in get_tree().get_nodes_in_group("trou"):
        zone.body_entered.connect(_sur_balle_dans_trou)
```

## Détails techniques

- Le dessus du sol est à **y = 0**. Les murs montent à y = 0.4.
- Toute la géométrie est en **CSG avec `use_collision`** : une balle
  RigidBody3D roulera dessus sans rien ajouter.
- Le trou est une vraie cavité (rayon 0.42, profondeur 0.35) : prévoir
  une balle de **rayon ≈ 0.2** pour qu'elle puisse tomber dedans.
- L'eau est un bassin en contrebas (la balle y tombe et y reste jusqu'à
  ce que le script la replace). La surface bleue est purement visuelle.
- **`CameraApercu`** : caméra fixe temporaire (`current = true`) pour voir
  la map au lancement. À supprimer ou désactiver quand la caméra de jeu
  existera.
- La scène principale du projet est `map_1.tscn` (modifiable dans
  Projet → Paramètres du projet → Application → Run → Main Scene).
