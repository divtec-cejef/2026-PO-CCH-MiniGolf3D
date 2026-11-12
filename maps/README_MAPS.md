# Maps MiniGolf 3D — mode d'emploi

5 parcours **aux formes arrondies** : `map_1.tscn` à `map_5.tscn` (Godot 4).
Chaque map se lance seule (ouvrir la scène puis **F6**) : elle contient son
éclairage, son ciel et une caméra d'aperçu.

## Les 5 parcours

| Map | Description | Obstacles | Par |
|-----|-------------|-----------|-----|
| 1 | Le serpent (S paresseux à deux courbes) | Sable + cratère + vent de face au trou | 3 |
| 2 | Le virage au sable (grand coude arrondi à gauche) | Sable + mur rebondissant + trou perché sur une motte | 3 |
| 3 | Le pont (pont en bois surélevé sur la rivière, passage sec barré par un mur mobile) | Eau + mur mobile + cratère | 3 |
| 4 | Le zigzag doux (S large en diagonale) | Sable + poche d'eau piège à berges glissantes | 3 |
| 5 | L'île finale (lac ovale, tremplin pour le sauter) | Eau + tremplin + sable des deux côtés | 2 |

**Par total du Grand Prix : 14.**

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

Les **mottes** sont déclarées en métadonnée `mottes` sur le nœud racine
(map 2 : `PackedFloat32Array(x, z, rayon, hauteur)`, à la suite s'il y en a
plusieurs). `jeu.gd` s'en sert pour relever la flèche de visée par-dessus
le relief (`incliner_fleche`). Les creux ne sont volontairement pas
déclarés : la flèche y reste cachée, ça fait partie de la difficulté.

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
  en boucle : 1,5 s levé, 0,35 s de descente, 2 s rentré, 0,35 s de
  montée (réglable dans l'Inspecteur). Rentré, il est caché 5 cm sous un
  green **plein et continu** (plus de fente) : la balle passe sans le
  moindre saut. Une bande sombre peinte au sol (`Marquage1`) montre où il
  sort. Depuis le départ, la balle met 1,8 s (puissance 6) à 0,75 s
  (puissance 9) pour l'atteindre.
- **Trou de la map 3** rapproché en (0,15 ; -19,0) : hole in one possible
  (puissance 8,5 à 9, léger angle à droite, au moment où le mur descend).
- **Vent** (map 1, nœud `Vent`) : Area3D en mode gravité « Combine » qui
  ajoute une poussée de 1,5 m/s² vers le départ, de la fin du parcours
  jusqu'un peu avant le trou. Aucun script. Les rafales blanches
  (GPUParticles3D) le rendent visible. Effet mesuré : il faut une approche
  à force 2,2 au lieu de 1,4, et une balle arrêtée près du trou est
  soufflée en arrière.
- **Berges glissantes** (map 4) : sur une bande de 30 cm autour de la
  flaque, le sol descend doucement vers l'eau (5-6 cm de dénivelé) : une
  balle lente qui passe trop près glisse dedans, une balle rapide s'en
  sort. Les deux couloirs le long de la flaque restent praticables.
- **Mur rebondissant** (map 2, nœud `MurRebondissant` + zone `Relance1`,
  script **`maps/rebond.gd`**) : bande rouge sur le mur extérieur du
  virage, rebond parfait (bounce 1). Façon flipper, la balle qui en
  repart est relancée à `vitesse_base` + `part_entree` × sa vitesse
  d'arrivée (9 m/s + 25 %, réglables dans l'Inspecteur de `Relance1`) et
  sa rotation est remise en roulement — sans ça, un hole in one par la
  bande était impossible (départ → bande → trou dépasse la portée max).
  Mesuré : 9 tirs sur 35 testés font hole in one (puissance 7 à 9, angle
  bien choisi) — c'est surtout la visée qui compte.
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
- **Indications** (maps 1, 2, 3 ; nœuds `Indication1`, script
  **`maps/indication.gd`**) : texte flottant terminé par une flèche « ▼ »
  au-dessus des obstacles peu évidents — « Mur rebondissant » (map 2) et
  « Creux » (maps 1 et 3). Taille fixe à l'écran (lisible de près comme de
  loin). Contextuelles : elles apparaissent en fondu quand la balle est
  **arrêtée** près de l'obstacle et s'effacent dès qu'elle roule. Creux :
  à moins de 9 m (vus de plus loin, ils tomberaient sur le badge du par).
  Mur rebondissant : à moins de 15 m, donc **dès le départ** (c'est de là
  qu'on tente le coup par la bande) ; son texte est posé au pied de la
  bande avec une flèche « ▲ » vers elle, pour rester sous le badge du par.
  Distance réglable (`distance_max`) dans l'Inspecteur.
- **Décor coloré** : arbres aux feuillages variés (vert, orange, rouge,
  rose, jaune), parterres de fleurs (`Fleurs`, MeshInstance3D légers),
  champignons, rochers et buissons de plusieurs teintes, nuances dans la
  prairie.
- Le décor est tiré au hasard mais **toujours hors du parcours et des murs**
  (vérifié à chaque génération), et les taches de prairie ne se chevauchent
  jamais (sinon elles scintillent : z-fighting).
- **`Prairie`**, **`Decor`** et **`Fleurs`** : purement visuels, ne jamais leur ajouter
  de collision.
- **`CameraApercu`** : caméra fixe d'aperçu (`current = true`), ignorée
  par le jeu et par le menu.
