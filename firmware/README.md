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

Installer M5Burner, chercher `StickS3`, télécharger la version **UIFlow2**.
Brancher le stick, **appui long sur le bouton latéral** jusqu'à ce que la LED verte
clignote (mode download), puis `Burn`. Le burner demande le SSID et le mot de passe
du WiFi : c'est là que le réseau se règle, pas dans le code.

## Jouer, une fois tout installé

1. Allumer le routeur `OpenWrt` — le PC et le club doivent être dessus.
2. **Un clic** sur le bouton latéral du club. Il démarre seul sur sa batterie,
   affiche un décompte de 5 s : le tenir **immobile, tête au sol**, c'est la
   calibration.
3. Lancer le jeu : `.\outils\jouer.ps1`

## Viser, puis frapper

Le stick se fixe **contre la main haute, bouton sous le pouce**.

- **Bouton relâché** : le club vise. Tourner le manche tourne la flèche à l'écran.
- **Bouton maintenu** : la visée se fige, le coup est armé. On peut swinguer.
- **Relâcher sans avoir frappé** : le coup s'annule, la visée revient où elle était.
- **Un clic** (appui bref, club immobile) : recalibration.

C'est le joueur qui dit quand il frappe, le club n'a plus à le deviner : marcher
avec le club en main ou viser vite ne peut plus déclencher un tir. Si le bouton
lâche le jour de la démo, `python outils/commande.py gachette off` rend la décision
au club — c'est alors la vitesse de bascule du manche qui tranche.

Aucun câble, aucun outil à lancer côté PC pour le club. Si la visée ne répond pas,
vérifier que l'adresse du PC est toujours celle inscrite dans `club.py` (`ipconfig`) :
c'est le seul point qui peut bouger, le routeur pouvant attribuer une autre adresse.
Le plus sûr est de réserver l'adresse du PC dans le DHCP du routeur.

## Changer de PC : rien à configurer

`outils/jouer.ps1` annonce la machine au club avant de démarrer le jeu, et le club
envoie ses mesures à qui vient de lui parler. Un coéquipier prend donc le stick
déjà flashé, lance `jouer.ps1`, et joue — aucune adresse à toucher nulle part.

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
redémarre le club.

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
une seconde. **Tenir le club immobile, dans la position où on va jouer**, pendant
tout ce temps.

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

- **Bouton `BtnA`** sur le club : un clic relance le compte à rebours et la mesure.
  Un clic seulement — le maintien, lui, arme le coup. Le club ignore le clic s'il
  est en train de bouger, pour qu'un swing ne déclenche pas 6 s de calibration.
- **Depuis le PC** : `python outils/commande.py calib`

À faire dès que la fixation du stick change sur le manche, ou si la visée dérive.

## Régler les seuils à distance

```
python outils/commande.py calib        recalibre, compte a rebours de 5 s
python outils/commande.py gachette on  maintenir BtnA pour armer ; off = le club tranche seul
python outils/commande.py tir 150      pic minimal d'une vraie frappe, en deg/s
python outils/commande.py calme 60     vitesse sous laquelle le club est au calme
python outils/commande.py ecran 80     retroeclairage 0-255, a regler sur le stand
python outils/commande.py zone 10      zone morte de la visee, en deg/s
python outils/commande.py duree 2.5    secondes arme avant de rendre la visee (mode auto)
python outils/commande.py fraction 0.8 part du pic qui declenche le tir
python outils/commande.py axe perp     composante de frappe : perp ou vert
```

Le club écoute le port 4211. Les valeurs reviennent à celles du fichier au
prochain redémarrage : une fois un réglage validé, le reporter dans `club.py`.

Piège : le PC a plusieurs cartes réseau (adaptateurs VMware). Une diffusion
envoyée sans préciser l'interface part sur la mauvaise et le club ne reçoit rien.
`commande.py` choisit explicitement celle qui mène au réseau local — ne pas
« simplifier » ça.

## Ce que le club envoie

Un paquet UDP toutes les ~15 ms sur le port **4210**, huit champs séparés par `;` :

```
yaw;pic;tir;vise;incl;etat;perp;bat
-12.4;0;3;1.8;2.3;0;9;73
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

Les trois premiers champs suffisent à jouer ; les quatre autres servent à régler les
seuils (`outils/mesure_swing.py`) et à rendre la visée fluide côté jeu : `vise` permet
à `jeu/capteur.gd` d'avancer la visée entre deux paquets au lieu de l'attendre.

Le numéro de tir est renvoyé en boucle, pas une seule fois : un paquet UDP perdu ne
fait donc pas rater une frappe. Côté jeu, `jeu/capteur.gd` déclenche un tir quand ce
numéro change.

## Travailler sans le capteur

Un seul stick pour trois personnes : le simulateur remplace le club.

```
python outils/faux_club.py
```

Il envoie les mêmes paquets sur `127.0.0.1` — visée qui balaie, un tir toutes les
3 secondes. Le jeu ne fait pas la différence.

Pour vérifier la réception sans lancer le jeu :

```
godot --headless --path . --script res://outils/test_capteur.gd
```

## Réglages

Dans `club.py` :

| Constante | Rôle |
|---|---|
| `GACHETTE` | `True` : c'est `BtnA` qui arme. `False` : le club tranche seul |
| `DUREE_CLIC` | en dessous l'appui est un clic (recalibration), au-dessus une gâchette |
| `LUMINOSITE` | rétroéclairage appliqué après la calibration, 0-255 |
| `SEUIL_TIR` | pic minimal d'une vraie frappe, en °/s |
| `SEUIL_CALME` | au-delà, le club n'est plus en train de viser |
| `ZONE_MORTE` | en dessous, la rotation est du bruit et la visée ne bouge pas |
| `FRACTION_PIC` | part du pic sous laquelle l'impact est considéré passé |
| `AXE_PERP` | la frappe se lit sur la bascule du manche, pas sur la visée |

Dans `jeu/jeu.gd` :

| Constante | Rôle |
|---|---|
| `PIC_MIN` / `PIC_MAX` | bornes du swing réel, converties en puissance de tir |
| `SENS_VISEE` | sens de rotation de la visée, à inverser si elle part à l'envers |

`PIC_MIN` et `PIC_MAX` doivent encore être mesurés : une dizaine de putts doux et
une dizaine de swings francs, en relevant les valeurs de `pic` affichées à l'écran
du stick.
