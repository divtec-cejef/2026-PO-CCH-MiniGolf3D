# Graphes du stick

- mpremote (connect / resume / run / reset) : https://github.com/micropython/micropython/blob/master/docs/reference/mpremote.rst

## Tir automatique et calibration dans Godot (22 septembre 2026)
- https://docs.godotengine.org/en/4.6/classes/class_packetpeerudp.html
- https://docs.godotengine.org/en/4.6/classes/class_inputeventkey.html
- https://docs.micropython.org/en/latest/library/os.html#os.urandom
Les références gyro viennent des gestes de calibration, pas de la vitesse intégrée en m/s.

## Recherche contrôles fluides — 22 septembre 2026
- Jibb Smart, The Absolute Basics of Good Gyro Controls : https://www.gamedeveloper.com/design/the-absolute-basics-of-good-gyro-controls — visée relative directe, éviter zone morte forcée, risque de recalibration automatique pendant une rotation lente.
- Jibb Smart, Player Space Gyro : https://gyrowiki.jibbsmart.com/blog:player-space-gyro-and-alternatives-explained — adaptation des axes selon la posture ; pas une solution de détection de coup de golf.
- Glenn Fiedler, State Synchronization : https://gafferongames.com/post/state_synchronization/ — séquences et répétition des entrées récentes pour tolérer les pertes, séparation des corrections visuelles et de l'état logique. Adaptation proposée à nos échantillons gyro ; pas de copie de sa simulation réseau.
