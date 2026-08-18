# Mini-golf 3D — projet portes ouvertes

Jeu de mini-golf interactif sous Godot 4.7. Le visiteur swingue avec un vrai club
(capteur M5StickC) devant une webcam, et son geste est rejoue dans le jeu.

Projet d'equipe (Kevin, Zakaria, Tao) — ESIG / Divtec.

## Lancer

Ouvrir le dossier dans Godot 4.7, puis F5.

## Structure

- `scenes/` — les scenes du jeu (`Main.tscn` = scene de depart)
- `scripts/` — les scripts GDScript
- `assets/` — modeles, textures, sons

## Travailler a plusieurs

- Une branche par tache : `git switch -c feat/<nom>`.
- On ne pousse pas directement sur `main` : on passe par une Pull Request.
- On n'edite pas la meme scene `.tscn` en meme temps (les fusions de scenes sont penibles).
- `git pull` avant de commencer, petites PR regulieres.
