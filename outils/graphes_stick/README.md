# Graphes du stick

Affiche en direct l'accélération, la vitesse de rotation et la vitesse estimée
du M5Stick dans le navigateur, pour observer un geste.

Prérequis : Python 3 dans le PATH, `pip install pyserial mpremote` ; le driver
USB du stick est déjà présent si le firmware a été flashé une fois.

Ferme le jeu et tout moniteur série, puis double-clique sur `Lancer les graphes.cmd`.
Page sur http://127.0.0.1:8767. « Arrêter » relance le firmware du club ; plusieurs
cartes branchées : `python serveur.py --port COM7`.
