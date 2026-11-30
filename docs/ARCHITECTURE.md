# Architecture

Pour qui reprend le code. L'installation du stand (routeur, flash du stick, exe) est
dans [INSTALLATION.md](INSTALLATION.md). Moteur : Godot 4.7.1, Jolt Physics.

## Vue d'ensemble

Trois programmes Godot, tous exportés depuis **le même projet** (`export_presets.cfg`),
plus le firmware MicroPython du capteur.

| Programme | Rôle | Où |
|---|---|---|
| Jeu (`MiniGolf3D.exe`) | menu, parcours, physique, scores | `menu/`, `jeu/`, `balle/`, `maps/` |
| Panel (`Panel.exe`) | pilote la partie à distance, aperçu live | `panel/` |
| Monitoring (`Monitoring.exe`) | état des clubs : batterie, gyro, niveaux | `monitoring/` |
| Firmware du club | lit l'IMU, envoie les mesures au PC | `firmware/` |

Le panel et le monitoring sont le même projet lancé avec une autre scène : `Clubs.panel`
et `Clubs.monitoring` (`jeu/clubs.gd`) le détectent (feature d'export `panel` /
`monitoring`, ou la scène passée en ligne de commande) et coupent ce qui ne les
concerne pas (le capteur, l'annonce aux clubs).

```
   Club (M5StickS3, firmware/club.py)
     |  ^
     |  | 4211 : "pc" (annonce du jeu) et ordres (outils/commande.py)
     |  |
     v  | 4210 : mesures, ~50 Hz
   +---------------------------+   4212 : ordres        +--------+
   |  JEU (MiniGolf3D.exe)     | <--------------------- | PANEL  |
   |  jeu/capteur.gd           | ---------------------> |        |
   |  jeu/admin.gd, live.gd    |   état + image live    +--------+
   +---------------------------+
              |
              | 4220 : relais des mesures (monitor_bus.gd)
              v
        +--------------+
        |  MONITORING  |
        +--------------+
```

## Ports UDP

Vérifiés dans le code.

| Port | Sens | Défini dans |
|---|---|---|
| 4210 | clubs vers jeu : les mesures | `jeu/capteur.gd` (`PORT`), `firmware/club.py` (`PORT`) |
| 4211 | jeu vers clubs : annonce `pc` et ordres | `jeu/capteur.gd` (`PORT_CLUB`), `firmware/club.py` (`PORT_ORDRES`), `outils/commande.py` |
| 4212 | panel vers jeu : ordres. Le jeu répond à l'adresse et au port source du panel (état, image live) | `jeu/admin.gd`, `panel/panel.gd` |
| 4220 | jeu vers monitoring : copie des mesures, sur 127.0.0.1 et en diffusion sur chaque réseau local | `monitoring/monitor_bus.gd` (`RELAIS_PORT`), `monitoring/monitor_recepteur.gd` |

Le panel lui-même écoute sur un port libre choisi par le système (`bind(0, ...)`), pas
sur 4212. Le format des mesures (une ligne de 17 champs séparés par `;`) est décrit
dans `firmware/README.md` et dans l'en-tête de `monitoring/monitor_bus.gd`.

## Arborescence

| Dossier | Contenu |
|---|---|
| `balle/` | la balle (RigidBody3D) et son replacement |
| `jeu/` | scène d'une partie (`jeu.gd`), HUD, réception du capteur (`capteur.gd`), détection du tir (`tir_auto.gd`), ordres du panel (`admin.gd`), image live (`live.gd`), plein écran, liste des clubs (`clubs.gd`) |
| `maps/` | `map_1.tscn` à `map_5.tscn` et leurs scripts (mur mobile, rebond, indications). Voir `README_MAPS.md` |
| `menu/` | menu d'accueil, choix de la main, saisie des noms, scores, état de la partie (`partie.gd`) |
| `panel/` | l'interface du panel (`panel.tscn`, `panel.gd`, `ligne.tscn` pour une ligne de club) |
| `monitoring/` | l'interface de monitoring et le relais des mesures |
| `sons/` | sons synthétisés et affichage des scores. Voir `README_SONS.md` |
| `firmware/` | `club.py` (tourne sur le stick) et `main.py`. Voir `firmware/README.md` |
| `outils/` | tests headless, scripts Python, scripts PowerShell, graphes du stick |
| `docs/` | cette documentation |

Le dossier `outputs/` n'est pas la source : sauvegardes de firmware, exclues des exports.

## Démarrage du projet

- Scène principale : `res://menu/menu.tscn` (`project.godot`). Elle ouvre ensuite
  `jeu/jeu.tscn`, qui charge les maps de la liste `MAPS` en tête de `jeu/jeu.gd`.
  Pour le panel et le monitoring, `menu.gd` bascule vers `res://panel/panel.tscn` ou
  `res://monitoring/monitoring_app.tscn`.
- Autoloads : `Sons` (`sons/sons.gd`), `Clubs` (`jeu/clubs.gd`, tient le `Capteur`),
  `Admin` (`jeu/admin.gd`, ordres du panel, crée `live.gd`), `MonitorBus`
  (`monitoring/monitor_bus.gd`), `PleinEcran` (`jeu/plein_ecran.gd`).
- Physique : 120 ticks par seconde (`physics_ticks_per_second=120`), moteur Jolt.
  Les constantes de la balle et du tir sont réglées pour ça.

## Tests

Pas de framework : chaque script de `outils/` est un `SceneTree` qui affiche `OK` ou
`ECHEC` par vérification. Commande :

```
godot --headless --path . --script res://outils/<test>.gd
```

| Test | Vérifie |
|---|---|
| `test_admin.gd` | le panel pilote la partie par UDP |
| `test_annonce.gd` | le jeu s'annonce seul au club |
| `test_capteur.gd` | la réception du capteur, sans le jeu |
| `test_duel.gd` | le mode 2 joueurs sur les vraies maps |
| `test_jeu_capteur.gd` | une partie complète pendant que `faux_club.py` envoie des swings |
| `test_live.gd` | l'image live vers le panel (paquets <= 1200 o). **Sans** `--headless` : il faut un vrai rendu |
| `test_mode_gaucher.gd` | le mode gaucher |
| `test_monitoring.gd` | le monitoring et son relais |
| `test_multi_club.gd` | deux clubs suivis, un seul pilote |
| `test_panel.gd` | le panel parle à un faux jeu sur 4212 |
| `test_plein_ecran.gd` | le plein écran. **Sans** `--headless` |
| `test_tir_auto.gd` | la détection du tir (`jeu/tir_auto.gd`) |
| `test_tir_auto_jeu.gd` | le tir automatique dans la vraie scène de jeu |
| `test_visee_auto.gd` | la visée automatique dans la vraie scène de jeu |

Relancés le 30 novembre 2026 avec Godot 4.7.1, jeu fermé : les 11 tests headless
passent sans `ECHEC`. Pas relancés : `test_live.gd` et `test_plein_ecran.gd` (rendu
réel), `test_jeu_capteur.gd` (demande `faux_club.py` en parallèle). Fermer le jeu
avant de lancer un test : plusieurs écoutent 4210 ou 4212.

Scripts d'outils :

| Script | Rôle |
|---|---|
| `outils/commande.py` | envoie un ordre au club par le réseau (`calib`, `tir 150`, `ecran 80`...) |
| `outils/faux_club.py` | simule un club (putt en pendule) avec l'ancien paquet à 7 champs, que le tir automatique n'utilise pas (il lit les paquets à 17 champs) |
| `outils/mesure_swing.py` | relève les vraies valeurs du club pour régler les seuils. Jeu fermé |
| `outils/test_club.py` | fait tourner `firmware/club.py` sur le PC avec un faux IMU |
| `outils/jouer.ps1` | lance le jeu depuis les sources et signale au club le bon PC |
| `outils/flash_club.ps1` | installe le firmware sur le stick (voir INSTALLATION.md) |

## CI

`.github/workflows/beta.yml`, Godot 4.7.1 sur ubuntu :

- Pull request vers `main` : import, export des 3 exe, vérifie qu'ils ne sont pas
  vides, les dépose en artefact (7 jours) sur la page du run pour les tester avant de merger.
- Push sur `main` : même export, puis release `beta-N` (N = numéro du run) avec
  `MiniGolf3D.exe`, `Panel.exe` et `Monitoring.exe`.
- Les exports sont les presets de `export_presets.cfg` : `Windows Desktop`, `Panel`
  (feature `panel`) et `Monitoring` (feature `monitoring`). `outils/*` et `outputs/*`
  en sont exclus. Un nouveau programme = un nouveau preset **et** une ligne dans le workflow.

## Je veux...

**Ajouter ou modifier une map.** Conventions dans `maps/README_MAPS.md` : point
`Depart`, zones `Area3D` des groupes `trou`, `sable`, `eau`. Le par est la métadonnée
`par` du nœud racine (`map.get_meta("par", 3)`). Les parcours sont générés depuis un
chemin de points : ne pas retoucher la géométrie à la main, la retouche serait perdue
à la régénération. Une nouvelle map s'ajoute à la liste `MAPS` de `jeu/jeu.gd`. Chaque
map se teste seule (ouvrir la scène, F6).

**Régler la puissance du tir.** `puissance()` dans `jeu/tir_auto.gd` convertit la
vitesse du club (deg/s) en force entre 0,05 et 1, avec `petit` et `grand` comme bornes.
`jeu/jeu.gd` la transforme en vitesse de balle (`PUISSANCE_MAX`, `PUISSANCE_MIN`).
Après un changement : `test_tir_auto.gd`, puis essai avec un vrai club.

**Changer la détection du coup.** C'est le jeu qui décide, pas le club : tout est
dans `jeu/tir_auto.gd`. Les seuils de `firmware/club.py` (`SEUIL_TIR`, `SEUIL_CALME`,
`ZONE_MORTE`...) pilotent l'ancien déclenchement par le club, que le jeu ignore (voir
« Héritage » dans `firmware/README.md`). Côté club, seuls `PC` et `LUMINOSITE` comptent
encore ; `python outils/commande.py ecran 80` règle la luminosité sans reflasher.

**Ajouter un bouton au panel.** Dans `panel/panel.tscn`, ajouter un `Button` au groupe
`ordres` avec la métadonnée `ordre` (par exemple `"joueurs 2"`). `panel.gd` le branche
seul et envoie le texte au jeu. Côté jeu, ajouter le mot dans le `match` de `obeir()`
dans `jeu/admin.gd`. Compléter `outils/test_admin.gd`.

## Pièges connus

- **Area3D** : elles reçoivent aussi le corps `Terrain` au chargement. Toujours
  filtrer (`if corps != balle: return`).
- **Rebond** : il vient des murs, la balle garde `bounce = 0.0` (Godot additionne
  les `bounce` des deux corps).
- **Broadcast du club** : ne pas mettre une adresse de diffusion dans `PC` de
  `club.py`. Le point d'accès retient le broadcast et le relâche toutes les 200 ms,
  la visée saccade (mesure dans `firmware/README.md`).
- **Plusieurs cartes réseau** : une diffusion sans interface précisée part par la
  mauvaise carte (adaptateurs VMware). `capteur.gd`, `monitor_bus.gd` et `commande.py`
  choisissent l'interface explicitement : ne pas « simplifier ».
- **Un seul jeu sur le réseau** : le jeu s'annonce aux clubs (`pc`) et tient le port 4210.
- **Panel et monitoring** : ne doivent ni s'annoncer ni prendre le port 4210, d'où
  `Clubs.panel` et `Clubs.monitoring`. Un nouvel autoload qui ouvre un port doit les respecter.
