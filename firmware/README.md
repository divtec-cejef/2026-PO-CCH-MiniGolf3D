# Le club — M5StickS3

Le capteur fixé sur le club envoie la direction de visée et la puissance du swing
au PC qui fait tourner le jeu. Liaison WiFi en UDP, sens unique, environ 50 Hz.

## Matériel

- M5StickS3 (ESP32-S3, IMU BMI270 6 axes)
- un câble USB-C **de données** (un câble de charge ne fait apparaître aucun port COM)
- un routeur ou un partage de connexion en **2.4 GHz** (l'ESP32 ne capte pas le 5 GHz)

Le stick et le PC doivent être sur le même réseau. Pas besoin d'internet : les
paquets ne sortent jamais du réseau local.

## Installation, une seule fois

M5Burner, UIFlow2 et Wi-Fi du stick : voir [docs/INSTALLATION.md](../docs/INSTALLATION.md#3-préparer-un-stick).

## Jouer, une fois tout installé

1. Allumer le routeur : le PC et le club doivent être dessus.
2. **Un clic** sur le bouton latéral du club. Il démarre seul sur sa batterie,
   affiche un décompte de 5 s : le tenir **immobile, dans la position de jeu**,
   c'est la calibration (voir plus bas).
3. Lancer le jeu : `MiniGolf3D.exe` des Releases, ou `.\outils\jouer.ps1` depuis les sources

## Viser, puis frapper sans bouton

Le jeu utilise directement les mesures du stick, sans série de coups à calibrer.
Le dos du stick se fixe contre le manche : à l'adresse, la gravité tombe dans le
plan de l'écran. Dans le montage de référence (gravité sur -Y), le recul donne une
rotation X positive et viser à gauche une rotation Y négative. Un stick tourné d'un
quart ou d'un demi-tour sur le manche (gravité sur X ou sur +Y) est reconnu dès que
le club est tenu immobile, et `jeu/tir_auto.gd` le ramène à ce repère.

Plusieurs sticks peuvent rester allumés : le jeu suit celui qui est monté debout sur
le club, et passe à un autre dès que le premier est posé à plat depuis 0,5 s.

Poser brièvement le club, viser, puis reculer et frapper. La direction se fige
dès qu'un recul dominant sur X est détecté. Le jeu attend ensuite l'inversion
et estime le retour près de la position de départ par intégration du gyroscope.
Les mouvements secondaires sur Y et Z sont comparés sur l'ensemble du geste.
Ce retour estimé n'est pas une mesure de la verticale ni d'un impact physique.

La puissance augmente avec la vitesse de rotation observée pendant le retour,
sans attendre un pic futur : 100 °/s correspond à 20 %, 300 °/s à 90 %, avec
une limite de 5 à 100 %. Ce sont des réglages initiaux, pas des références
personnalisées. Les essais réels restent nécessaires pour ajuster le ressenti.

Le zéro du gyroscope est mesuré une fois après une demi-seconde calme au départ,
puis conservé pour ne pas absorber les rotations lentes de visée.
**C** remet ce zéro à reprendre ; aucun menu de calibration ne s'ouvre.
Après un coup, un verrou de 0,4 s ignore la fin du geste. Une annulation rend
la visée immédiatement, sans demander de repos. Chaque paquet répète jusqu'aux
huit dernières mesures pour récupérer une rafale perdue. Un trou restant de plus
de 80 ms annule uniquement le geste incomplet ; il ne bloque pas la visée.
Le clavier ne déplace pas la visée pendant un swing.

Les graphes et leur vitesse linéaire en m/s ne participent pas au tir. Un geste
identique à un swing reste ambigu même sans intention de frapper : les essais
de visée rapide et de manipulation du club doivent compléter les tests.

## Changer de PC : rien à configurer

Le jeu annonce la machine au club dès son lancement, puis toutes les 2 s tant
que le club reste muet. Le club envoie ses mesures à qui vient de lui parler. Un
coéquipier prend donc le stick déjà flashé, lance le jeu, et joue — aucune
adresse à toucher nulle part.

L'adresse en haut de `club.py` n'est plus qu'un défaut, utilisé tant que personne
ne s'est annoncé :

```python
PC = "192.168.1.150"
```

**Ne pas y mettre une adresse de diffusion.** C'est tentant — ça éviterait cette
ligne de config — mais le point d'accès met le trafic broadcast en file d'attente
et ne le relâche que toutes les 200 ms. Mesuré : en broadcast l'écart entre deux
paquets monte à 202 ms au 95e centile contre 39 ms en unicast, et la visée saccade
visiblement. La ligne à configurer est le prix de la fluidité.

## Envoyer le firmware et le lancer

Stick branché en USB :

```
.\outils\flash_club.ps1
```

Pas d'argument. Le script installe `mpremote` s'il manque, trouve le port tout
seul, copie `club.py` et `main.py` sur le stick, règle l'option de démarrage puis
redémarre le club (prérequis et pièges : [INSTALLATION.md](../docs/INSTALLATION.md#3-préparer-un-stick)).

Après ça, **le câble ne sert plus**. Le club repart tout seul sur sa batterie à
chaque allumage : c'est indispensable, on ne swingue pas un club relié en USB.

Le réglage qui rend ça possible est `boot_option` dans la NVS du firmware UIFlow2 :

| Valeur | Effet |
|---|---|
| 0 | lance `main.py` directement |
| 1 | menu de démarrage — **`main.py` n'est jamais exécuté** (défaut sortie d'usine) |
| 2 | connecte le WiFi puis lance `main.py` — c'est ce qu'on met |

Pour revenir au menu UIFlow2 (mise à jour du firmware, débogage) : maintenir
**BtnA** pendant l'allumage.

Un seul piège : **fermer l'onglet UIFlow2 du navigateur avant**. Il garde le port
COM ouvert et le script répond `Stick introuvable ou port occupe`.

Détail pour qui irait lire le script : le `resume` des commandes mpremote est
obligatoire. Sans lui, mpremote fait un soft-reset, le programme de démarrage
UIFlow2 reprend la main et le REPL devient injoignable.

## Calibration

Au lancement, l'écran compte 5 secondes puis affiche `ne bouge pas` pendant environ
une seconde. **Tenir le club immobile, dans la position où on va jouer** (celle de l'adresse, sans bouger), pendant
tout ce temps. L'écran l'écrit : `position de jeu`.

Le stick mesure alors deux choses :

- le **biais du gyroscope** : à l'arrêt un gyro ne renvoie pas zéro mais environ
  1 °/s. Non corrigé, ce résidu s'intègre et la visée dérive toute seule.
- le **vecteur haut** : la direction de la gravité vue par le boîtier. C'est ce qui
  permet de distinguer « tourner à plat » du reste, quel que soit l'angle auquel le
  stick est fixé sur le manche.

L'écran affiche ensuite `norme 1.00`. Si la valeur s'éloigne de 1.00, le club a
bougé pendant la mesure : relancer.

### Recalibrer sans rien débrancher

Deux façons, aucune ne demande le câble :

- **Depuis le panel** : bouton « Recalibrer le capteur actif ».
- **Depuis le PC** : `python outils/commande.py calib`

Un clic sur `BtnA` ne recalibre pas : le bouton est sous le pouce, un joueur qui
reprenait sa prise lançait 6 s de calibration sans le vouloir, et le club ne
parlait plus au jeu pendant ce temps.

À faire dès que la fixation du stick change sur le manche, ou si la visée dérive.

## Commander le club à distance

```
python outils/commande.py calib        recalibre, compte a rebours de 5 s
python outils/commande.py ecran 80     retroeclairage 0-255, a regler sur le stand
```

Le club écoute le port 4211. Les valeurs reviennent à celles du fichier au
prochain redémarrage : une fois un réglage validé, le reporter dans `club.py`.
Les autres ordres (`gachette`, `tir`, `calme`, `zone`, `duree`, `fraction`,
`axe`) règlent l'ancien mode : voir « Héritage ».

Piège : le PC a plusieurs cartes réseau (adaptateurs VMware). Une diffusion
envoyée sans préciser l'interface part sur la mauvaise et le club ne reçoit rien.
`commande.py` choisit explicitement celle qui mène au réseau local — ne pas
« simplifier » ça.

## Ce que le club envoie

Un paquet UDP toutes les ~15 ms sur le port **4210** contient jusqu'à huit lignes,
de la plus ancienne à la plus récente, limitées à 1400 octets. Chaque ligne porte
dix-sept champs séparés par `;` :

```
yaw;pic;tir;vise;incl;etat;perp;bat;gx;gy;gz;ax;ay;az;ms;sequence;session
-12.4;0;3;1.8;2.3;0;9;73;0.1;0.2;-1.0;0;0;1;1200;80;0123456789abcdef
```

| Champ | Sens |
|---|---|
| `yaw` | angle de visée en degrés depuis la calibration |
| `pic` | vitesse maximale atteinte pendant la descente du dernier swing, en °/s |
| `tir` | numéro du dernier tir, incrémenté à chaque frappe reconnue |
| `vise` | vitesse de rotation autour de la verticale, signée, en °/s |
| `incl` | inclinaison du club par rapport à sa position de calibration, en degrés |
| `etat` | 0 le joueur vise, 1 il recule, 2 il descend, 3 le coup est parti |
| `perp` | vitesse de la bascule du manche, perpendiculaire à la verticale, en °/s |
| `bat` | niveau de batterie du club en %, relu deux fois par seconde |

Les champs 9 à 14 sont le gyroscope non corrigé en °/s et l'accéléromètre en g.
`ms` est le temps écoulé sur le stick, `sequence` augmente à chaque envoi,
`session` change à chaque démarrage. Godot ignore les doublons, les paquets anciens
et les anciennes sessions. Il calcule lui-même le biais et le geste signé.

## Travailler sans le capteur

`outils/test_club.py` fait tourner `club.py` sur le PC avec un faux M5 et lui
joue des gestes connus, sans matériel :

```
python outils/test_club.py
```

Pour le tir automatique du jeu (gestes synthétiques, pas des mesures réelles) :

```
godot --headless --path . --script res://outils/test_tir_auto.gd
godot --headless --path . --script res://outils/test_tir_auto_jeu.gd
```

Pour vérifier la réception sans lancer le jeu :

```
godot --headless --path . --script res://outils/test_capteur.gd
```

## Réglages

Dans `club.py` :

| Constante | Rôle |
|---|---|
| `PC` | adresse par défaut, tant que personne ne s'est annoncé |
| `LUMINOSITE` | rétroéclairage appliqué après la calibration, 0-255 |

Dans `jeu/tir_auto.gd`, les références `petit`, `grand`, `axe`, `seuil` et
`angle_min` sont apprises pendant la calibration. Les seuils de qualité et de
durée sont des garde-fous à valider club en main, pas des performances mesurées.

## Héritage : mode gâchette et déclenchement par le club

Avant le tir automatique, le club décidait seul du coup. Ce code est resté dans
`club.py` ; le jeu actuel n'en tient aucun compte (le signal `frappe` de
`jeu/capteur.gd` n'est connecté à rien dans le jeu). Ne pas s'y fier pour tirer.

- **Mode gâchette** : `GACHETTE = True` fait de `BtnA` (tenu) l'armement du coup ;
  `False`, le club tranche seul sur la vitesse. Ordre `commande.py gachette on|off`.
- **Seuils** réglables par `commande.py` : `SEUIL_TIR` (`tir`), `SEUIL_CALME`
  (`calme`), `ZONE_MORTE` (`zone`), `FRACTION_PIC` (`fraction`), `DUREE_MAX`
  (`duree`, en secondes), `AXE_PERP` (`axe perp|vert`).
- **Champs du paquet** `pic`, `tir`, `vise`, `incl`, `etat`, `perp` : toujours
  envoyés, utiles en télémétrie. Le jeu lit surtout `bat`, le gyroscope,
  l'accéléromètre, `ms`, `sequence` et `session`.
- **Paquets à moins de 17 champs** : `jeu/capteur.gd` les lit encore (les 3
  premiers champs au minimum) mais ne déclenche plus de tir avec.
- **`outils/faux_club.py`** : simulateur de l'ancien protocole (7 champs, un
  paquet par ligne). Il ne produit plus de frappe dans le jeu courant. Pour
  tester sans capteur, préférer `outils/test_club.py` et les tests `test_*.gd`.
