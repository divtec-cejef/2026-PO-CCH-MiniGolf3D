# Maps MiniGolf 3D — mode d'emploi

5 parcours **aux formes arrondies** : `map_1.tscn` à `map_5.tscn` (Godot 4).
Chaque map se lance seule (ouvrir la scène puis **F6**) : elle contient son
éclairage, son ciel et une caméra d'aperçu.

## Les 5 parcours

| Map | Description | Obstacles | Par |
|-----|-------------|-----------|-----|
| 1 | Le serpent (S paresseux à deux courbes) | Sable + cratère | 3 |
| 2 | Le virage au sable (grand coude arrondi à gauche) | Sable + trou perché sur une motte | 3 |
| 3 | Le pont (pont en bois surélevé sur la rivière, passage sec barré par un mur mobile) | Eau + mur mobile + cratère | 3 |
| 4 | Le zigzag doux (S large en diagonale) | Sable + poche d'eau piège | 4 |
| 5 | L'île finale (lac ovale, tremplin pour le sauter) | Eau + tremplin + sable des deux côtés | 4 |

**Par total du Grand Prix : 17.**

## Le par et les noms de score

Le **par** est le nombre de coups qu'un bon joueur doit mettre sur le
trou. Il dépend du trou (longueur, virages, obstacles) : c'est pour ça
qu'il varie d'une map à l'autre. Le nom du score se lit **par rapport
au par** :

| Écart au par | Nom |
|---|---|
| 1 seul coup (quel que soit le par) | Hole in one |
| -3 | Albatros |
| -2 | Eagle |
| -1 | Birdie |
| 0 | Par |
| +1 | Bogey |
| +2 | Double bogey |

Le par est stocké en **métadonnée `par`** sur le nœud racine de chaque
map (Inspecteur → Metadata), avec son nom (`nom`). Le module `Sons` le
lit tout seul ; le code du jeu peut le lire aussi avec
`map.get_meta("par", 3)`.

## Conventions (pour brancher la balle)

- **`Depart`** (Marker3D) : position où faire apparaître la balle.
- **`Chemin`** (Path3D, enfant direct de la racine) : trajet conseillé, au
  sol (y = 0), du départ jusqu'au mur du fond — **pas jusqu'au trou**. Il
  serpente avec les nouveaux parcours : par le pont, à côté du sable,
  au milieu des allées. Quand plusieurs trajets existent (l'île de la
  map 5), un Path3D par trajet dont le nom commence par `Chemin`
  (`Chemin`, `CheminDroite`) : le jeu suit le plus proche de la balle.
  À chaque coup, la caméra se tourne vers le point du trajet le plus
  loin qu'elle voit sans mur, eau ni sable devant ; sans `Chemin`,
  elle vise le trou.
- **Area3D groupe `"trou"`** : fond de la cavité → trou réussi.
- **Area3D groupe `"sable"`** : ralentir la balle tant qu'elle est dedans.
- **Area3D groupe `"eau"`** : balle à l'eau → +1 coup de pénalité, replacer
  au dernier coup. La zone est volontairement basse et rentrée : une balle
  qui longe le bord d'un bassin sans tomber ne la déclenche pas.
- **Cratères** (maps 1 et 3) : simple creux sphérique dans le `Terrain`,
  **sans zone ni pénalité ni branchement** — la balle peut y tomber et on
  en ressort en frappant normalement. Une frappe très violente depuis le
  fond peut faire tremplin par-dessus un mur : la balle quitte alors le
  terrain et la règle hors-limites du jeu s'applique d'elle-même
  (y < -12 → pénalité + replacement), comme pour l'eau.
- **Motte** (map 2) : le trou est perché au sommet d'une bosse de 30 cm
  (vert plus clair). Trop doux, la balle redescend ; trop fort, elle passe
  par-dessus : il faut doser. `ZoneTrou` et le drapeau sont surélevés.
- **Pont** (map 3, nœud `Pont`) : surélevé de 35 cm au-dessus des 3
  flaques, **sans bords**, avec montée et descente en courbe douce (pente
  nulle au départ et à l'arrivée). Collision = chaîne de BoxShape3D qui
  suit la courbe (une surface en triangles faisait sautiller la balle) ;
  visuel = profil courbe (CSGPolygon3D). Un tir en biais tombe à l'eau.
- **Mur mobile** (map 3, nœud `MurMobile`, script **`maps/mur_mobile.gd`**,
  à garder avec les maps) : AnimatableBody3D qui sort du sol et y rentre
  dans sa fente, en boucle : 1,5 s levé, 0,35 s de descente, 2 s rentré,
  0,35 s de montée (réglable dans l'Inspecteur). Mesuré depuis le départ :
  la balle met 1,8 s (puissance 6) à 0,75 s (puissance 9) pour l'atteindre
  — en tirant dès que le mur descend, toute frappe ≥ 6 passe.
- **Tremplin** (map 5) : nœud `Tremplin` (StaticBody3D) à collision
  **BoxShape3D** — une rampe courbe en CSG faisait sautiller la balle et
  lui volait 37 % de sa vitesse. Son bord arrive au bord du lac : il faut
  ≈ 83 % de la puissance max (7,5 / 9) pour franchir, en dessous la
  balle tombe à l'eau ; trop lente, elle redescend la rampe.
- ⚠️ Les Area3D reçoivent aussi le corps `Terrain` au chargement :
  toujours filtrer (`if corps != balle: return`).

## Détails techniques

- Parcours générés depuis un CHEMIN de points : couloirs à bouts ronds,
  virages circulaires, murs en arcs de petits pans — ne pas éditer la
  géométrie à la main, demander une régénération (toute retouche manuelle
  serait perdue).
- Le dessus du sol est à **y = 0**, murs jusqu'à y = 0.4. Sable surélevé
  de 2 mm (voulu, évite les artefacts CSG).
- Tout le sol d'une map est **fusionné dans l'unique nœud `Terrain`**
  (CSGCombiner3D, `use_collision`) : aucune couture, la balle ne sautille
  pas. Les bassins sont creusés dedans (cylindres soustraits).
- Les **murs** = `StaticBody3D` `Murs`, PhysicsMaterial **friction 0,
  bounce 0.6** (+ visuels CSG sans collision). ⚠️ **Contrat : le rebond
  vient des murs, la balle garde `bounce = 0.0`** (Godot additionne les
  bounce des deux corps).
- Angles intérieurs des virages : les murs de collision s'arrêtent pile au
  coin du green (vérifié : 0 cm de mur invisible, enceinte étanche).
- Réglage projet requis : **Physics Ticks Per Second = 120**.
- Trou : cavité rayon 0.42, profondeur 0.35, balle de rayon ≈ 0.2.
- Creux : surface en terre sombre + **occlusion ambiante (SSAO)** activée
  dans l'`Environment` de chaque map (rendu Forward+) : ombres douces au
  fond des creux, des trous et au pied des murs. Soleil un peu plus
  rasant pour mieux modeler les reliefs.
- **`Prairie`** et **`Decor`** : purement visuels, ne jamais leur ajouter
  de collision.
- **`CameraApercu`** : caméra fixe d'aperçu (`current = true`), ignorée
  par le jeu et par le menu.
