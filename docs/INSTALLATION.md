# Installation

Remonter le stand de zéro : matériel, réseau, stick, programmes, validation. La dernière partie sert à ceux qui continuent le code.

Pour comprendre comment les pièces communiquent, voir [ARCHITECTURE.md](ARCHITECTURE.md). Pour le détail du firmware, voir [firmware/README.md](../firmware/README.md).

## 1. Matériel

| Pièce | Rôle |
|---|---|
| PC du jeu (tour) + grande TV | fait tourner `MiniGolf3D.exe` |
| NUC animateur + 2e TV | fait tourner `Panel.exe` (pilotage) et `Monitoring.exe` (état du capteur) |
| M5StickS3 + fixations | le capteur, monté sur le club |
| Câble USB-C **de données** | flasher le stick (un câble de charge ne fait apparaître aucun port COM) |
| Routeur OpenWrt fourni | réseau local du stand |
| Chargeurs | PC, NUC, TV, stick |

Le stick a une batterie : une fois flashé, il tourne sans câble.

## 2. Réseau

Le routeur est fourni tel quel. Le brancher, puis connecter le PC du jeu et le NUC dessus (câble ou Wi-Fi). Le stick se connecte au Wi-Fi du routeur tout seul à l'allumage. Pas besoin d'internet pendant le jeu : les paquets ne sortent jamais du réseau local.

Le SSID et le mot de passe Wi-Fi sont notés sur la fiche imprimée. Ils ne vont **jamais** dans git.

### Si le routeur a été remis à zéro ou remplacé

Nous ne connaissons ni le modèle ni la configuration exacte du routeur fourni. Voici ce que le réseau doit offrir, quel que soit le matériel :

- Wi-Fi en **2.4 GHz** actif. L'ESP32 du stick ne capte pas le 5 GHz.
- **Isolation des clients** (client isolation / AP isolation) **désactivée**. Sinon le stick et le PC ne se voient pas, même connectés au même Wi-Fi.
- PC du jeu, NUC et stick sur le **même sous-réseau**.
- Pas d'internet requis.

Pour retrouver le modèle : lire l'étiquette sous le routeur. Chercher ensuite ce modèle dans la [Table of Hardware OpenWrt](https://openwrt.org/toh/start). Un OpenWrt fraîchement installé s'administre par LuCI sur http://192.168.1.1. La configuration du Wi-Fi est décrite dans la [doc OpenWrt](https://openwrt.org/docs/guide-user/network/wifi/basic).

Si le SSID ou le mot de passe change, **re-flasher le Wi-Fi des sticks** (section 3, étape M5Burner), puis mettre la fiche imprimée à jour.

## 3. Préparer un stick

Une seule fois par stick, ou quand le Wi-Fi change.

### Étape 1 : firmware UIFlow2 et Wi-Fi

1. Installer M5Burner, chercher `StickS3`, télécharger la version **UIFlow2**.
2. Brancher le stick avec le câble de données.
3. Appui long sur le bouton latéral jusqu'à ce que la LED verte clignote (mode download).
4. Cliquer `Burn`. Le burner demande le SSID et le mot de passe du Wi-Fi : c'est ici que le réseau se règle, pas dans le code.

### Étape 2 : programme du club

Prérequis : Windows, Python 3 dans le `PATH`, le dépôt cloné (ou téléchargé), stick branché en USB. **Fermer l'onglet UIFlow2 du navigateur** : il garde le port COM ouvert et le script répond `Stick introuvable ou port occupe`.

```
.\outils\flash_club.ps1
```

Le script installe `mpremote` s'il manque (`pip`), trouve le port seul, copie `club.py` et `main.py` sur le stick, passe l'option de démarrage `boot_option` à 2 (Wi-Fi puis `main.py`) et redémarre le stick. Ensuite le câble ne sert plus : le stick repart seul sur batterie à chaque allumage.

### Pièges

- Aucun port COM : c'est un câble de charge, pas de données.
- Le stick s'allume sur le menu UIFlow2 au lieu de lancer le club : `boot_option` n'est pas à 2, relancer `flash_club.ps1`.
- Pour revenir volontairement au menu UIFlow2 (mise à jour du firmware, débogage) : maintenir **BtnA** pendant l'allumage.
- Le stick affiche `pas de wifi` : mauvais SSID ou mot de passe flashé, ou routeur éteint.

## 4. Installer les programmes

Le dépôt GitHub est privé : il faut avoir été ajouté au dépôt pour accéder aux Releases.

1. Ouvrir la dernière Release du dépôt (page Releases).
2. Télécharger les 3 exe :
   - `MiniGolf3D.exe` : sur le PC du jeu.
   - `Panel.exe` : sur le NUC.
   - `Monitoring.exe` : sur le NUC (2e TV).
3. Les exe ne sont pas signés. À l'ouverture, SmartScreen affiche « Windows a protégé votre ordinateur » : cliquer `Informations complémentaires` puis `Exécuter quand même`.
4. Au premier lancement, le pare-feu Windows demande l'autorisation : cocher les réseaux **privés**. Si on a refusé, le jeu ne reçoit rien du stick. Correction : Pare-feu Windows, `Autoriser une application`, ajouter l'exe et cocher « Privé ». Si le réseau du routeur est classé « Public » par Windows, le passer en « Privé » (non vérifié sur le poste du stand).

### Où sont les données

Les scores sont dans `scores.cfg`, fichier texte lisible, dans le dossier utilisateur du jeu : `%appdata%\Godot\app_userdata\MiniGolf3D`. Le supprimer remet les scores à zéro.

## 5. Premier démarrage et validation

L'ordre compte : jeu, puis panel et monitoring, puis capteur.

1. **Réseau** : routeur allumé, PC du jeu et NUC connectés.
2. **PC du jeu** : lancer `MiniGolf3D.exe`. **Un seul jeu à la fois sur le réseau** : le stick suit un seul PC, deux jeux se le disputeraient.
3. **NUC** : lancer `Panel.exe` et `Monitoring.exe`. Le panel doit afficher « Jeu connecté » (sinon « Recherche du jeu… »). Le monitoring affiche « Jeu connecté », ou « Jeu non connecté » avec le délai de la nouvelle tentative.
4. **Stick** : un clic sur le bouton latéral. Il affiche un décompte de 5 s puis `ne bouge pas` : **tenir le club immobile, dans la position où on va jouer**, jusqu'à l'affichage de `pret`. L'écran donne aussi `norme 1.00` ; si la valeur s'en éloigne nettement, le club a bougé, recalibrer.
5. **Vérifier** :
   - Le capteur apparaît dans le panel avec l'état « En ligne » (« Lent » ou « Muet » = paquets en retard ou absents, « Ailleurs » = le stick parle à un autre PC ; le bouton « Récupérer » le reprend).
   - Le monitoring affiche le capteur actif (« En attente d'un capteur… » tant qu'aucun n'est reçu).
   - Un coup est détecté : viser, reculer, frapper. La balle part.
6. Si la visée dérive ou si on change la fixation du stick : bouton « Recalibrer le capteur actif » du panel, ou `python outils/commande.py calib`. Le clic sur BtnA ne recalibre plus.

Si rien n'arrive : voir les pièges des sections 2 à 4 (Wi-Fi 2.4 GHz, isolation client, pare-feu privé, un seul jeu).

## 6. Poste de développement

1. Installer **Godot 4.7.1** (version exacte, dans l'[archive](https://godotengine.org/download/archive)).
2. Cloner le dépôt et ouvrir `project.godot` dans Godot. Le premier import prend un moment.
3. Lancer depuis les sources :

   ```
   godot --path .                                        # le jeu (menu/menu.tscn)
   godot --path . res://panel/panel.tscn                 # le panel
   godot --path . res://monitoring/monitoring_app.tscn   # le monitoring
   ```

   Le panel et le monitoring se reconnaissent à la scène passée en argument. Depuis l'éditeur, le jeu se lance avec F5.
4. Python 3 pour les outils et le flash du stick :

   ```
   pip install pyserial mpremote
   ```

5. `.\outils\jouer.ps1` prévient le stick de l'adresse du PC puis lance Godot sur le projet. Il cherche Godot dans les dossiers habituels (Téléchargements, Bureau, etc.) ; sinon lui passer le chemin (`.\outils\jouer.ps1 C:\chemin\Godot.exe`) ou définir la variable `GODOT`.
6. Sans capteur : les tests headless de `outils/test_*.gd` et `python outils/test_club.py` tournent sans matériel (voir [firmware/README.md](../firmware/README.md)).

### Publier une version

Chaque merge sur `main` publie une Release avec les 3 exe (CI `.github/workflows/beta.yml`). Une PR vérifie seulement que l'export passe et garde les exe 7 jours en artefact. Détail dans [ARCHITECTURE.md](ARCHITECTURE.md).
