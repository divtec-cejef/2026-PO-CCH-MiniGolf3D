# MiniGolf 3D

Équipe : Tao, Zakaria & Kévin.

## But du projet

Un mini-golf 3D qu'on joue avec un vrai club. Un capteur M5StickS3 est fixé sur le
manche : il mesure le geste et l'envoie au PC en WiFi. Le jeu en tire la direction
de visée et la puissance, et la balle virtuelle part en conséquence. Le projet mêle
développement (le jeu Godot, le firmware du capteur) et infrastructure (réseau du
stand, capteurs, poste d'animation).

## Matériel

- un PC Windows pour le jeu, avec écran ou projecteur
- un ou plusieurs M5StickS3 fixés sur un club (voir [firmware](firmware/README.md))
- un routeur WiFi 2.4 GHz sur lequel se branchent le PC et les capteurs (aucun internet requis)
- un 2e PC pour le panel d'animation et le monitoring (facultatif, le jeu marche sans)

## Démarrage rapide

1. Télécharger `MiniGolf3D.exe`, `Panel.exe` et `Monitoring.exe` dans la dernière
   [Release](../../releases/latest). Chaque merge sur `main` en publie une nouvelle.
2. Au premier lancement, Windows pose deux questions :
   - SmartScreen : « Informations complémentaires » puis « Exécuter quand même » (les exe ne sont pas signés).
   - Pare-feu : autoriser sur les réseaux **privés**. Si on refuse, le jeu ne reçoit rien du club.
     Pour corriger : Pare-feu Windows, Autoriser une application.
3. **Un seul jeu sur le réseau.** Les clubs suivent le jeu qui s'annonce : deux jeux
   en même temps, et ils se disputent les clubs.
4. Ordre de lancement : le **jeu** d'abord, puis le **panel** et le **monitoring**
   (le panel trouve le jeu sur le réseau), puis on allume les **capteurs**.

Installation complète du stand (routeur, flash d'un stick, poste de dev) :
[docs/INSTALLATION.md](docs/INSTALLATION.md).

## Documentation

| Document | Contenu |
|---|---|
| [docs/INSTALLATION.md](docs/INSTALLATION.md) | monter le stand de zéro |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | comment le code est fait, qui parle à qui, tests, CI |
| [docs/Fiche_demarrage_Minigolf_v3.docx](docs/Fiche_demarrage_Minigolf_v3.docx) | fiche de l'animateur du stand |
| [firmware/README.md](firmware/README.md) | le capteur : réglages, flash, protocole |
| [maps/README_MAPS.md](maps/README_MAPS.md) | les 5 parcours et leurs conventions |
| [sons/README_SONS.md](sons/README_SONS.md) | sons et affichage des scores |
| [outils/graphes_stick/README.md](outils/graphes_stick/README.md) | courbes en direct du stick, export CSV |

## Lancer depuis les sources

Godot 4.7.1.

```
godot --path .                                       # le jeu (menu)
godot --path . res://panel/panel.tscn                # le panel
godot --path . res://monitoring/monitoring_app.tscn  # le monitoring
```
