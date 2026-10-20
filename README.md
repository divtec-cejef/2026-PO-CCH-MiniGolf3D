# PO_minigolf3D_KZT
Membre du groupe : Tao, Zakaria &amp; Kévin
## Powerpoint de présentation du projet



## But du projet
Ce projet a pour but de créer un jeu de mini-golf 3D contrôlé par les mouvements réels du joueur. Grâce à un capteur M5Stick fixé sur un véritable club de golf, les gestes effectués dans la réalité sont captés puis retranscrits dans le jeu : l'orientation et la puissance du swing déterminent la trajectoire et la vitesse de la balle virtuelle. L'objectif est d'offrir une expérience immersive, à mi-chemin entre le jeu vidéo et la pratique sportive. Ce projet mélange aussi parfaitement infrastructure et développement car il y a le développement du jeu et de Mediapipe(webcam) et il y a aussi le fait de gérer les capteurs qui est la partie infrastructure

## Jouer (version beta)
1. Télécharger `MiniGolf3D.exe` dans la dernière [Release](../../releases/latest). Chaque merge sur `main` en publie une nouvelle.
2. Mettre le PC et le club sur le même WiFi, puis allumer le club (voir [firmware](firmware/README.md)).
3. Lancer l'exe. Le jeu trouve le club tout seul.

Ensuite, plus besoin de retélécharger : au lancement, s'il a internet, l'exe se met tout seul à la dernière version de `main` puis redémarre. Sans internet, il démarre avec la version qu'il a.

Au premier lancement, Windows pose deux questions :
- SmartScreen : « Informations complémentaires » puis « Exécuter quand même » (l'exe n'est pas signé).
- Pare-feu : autoriser sur les réseaux **privés**. Si on refuse, le jeu ne reçoit rien du club. Pour corriger, aller dans Pare-feu Windows → Autoriser une application.

## Table des matières

## Outils
- [Graphes du stick](outils/graphes_stick/README.md) — courbes en direct du M5Stick (accélération, rotation, vitesse) et export CSV.
