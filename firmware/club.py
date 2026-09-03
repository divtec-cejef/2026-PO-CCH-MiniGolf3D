# Capteur de swing du club de mini-golf.
# Envoie en UDP au PC : angle de visee ; pic du dernier swing ; numero de tir.
# Ecoute en retour les ordres de reglage, pour se passer du cable.

import math
import network
import socket
import time
import M5
from M5 import *

# adresse du PC par defaut, utilisee tant que personne ne s'est annonce. Le club
# se recale tout seul sur la machine qui lui parle (voir plus bas), donc changer
# d'ordinateur ne demande aucune modification ici.
# Surtout pas une adresse de diffusion : le point d'acces met le trafic broadcast
# en file d'attente et ne le relache que toutes les 200 ms, ce qui fait saccader
# la visee (mesure a l'appui).
PC = "192.168.1.150"
PORT = 4210
PORT_ORDRES = 4211
PERIODE = 10

# Sur un vrai club, viser et frapper ne sont plus la meme rotation : viser fait
# pivoter le manche autour de la verticale, putter le fait basculer comme un
# pendule, donc autour d'un axe horizontal. On mesure les deux separement et la
# frappe se lit sur la composante perpendiculaire a la verticale.
# Ce choix vient d'un raisonnement, pas encore d'une mesure : tant que la seance
# de mesure n'a pas eu lieu, il reste commutable a distance (commande.py axe).
AXE_PERP = True

# L'armement, lui, ne se lit pas sur le gyro : preparer un coup leve la tete du
# club, et cette inclinaison se lit sur l'accelerometre. Elle est absolue et ne
# derive pas, contrairement a tout ce qui vient d'une integration.
SEUIL_ELEVATION = 22.0   # degres de bascule a partir desquels le joueur arme
RETOUR_ELEVATION = 12.0  # degres sous lesquels il a repose le club : annulation
SEUIL_TIR = 350.0        # deg/s : au-dela, le geste est une vraie frappe
SEUIL_FIN = 150.0        # deg/s : en dessous, le club est a l'arret
LISSAGE = 0.25           # part de la nouvelle mesure dans l'inclinaison lissee
ZONE_MORTE = 3.0         # deg/s : sous ce bruit residuel, la visee n'integre pas
FRACTION_PIC = 0.8       # part du pic sous laquelle l'impact est considere passe
DUREE_MAX = 2500         # ms arme sans frappe reconnue avant de rendre la visee


def calibrer(n=200):
    sg = [0.0, 0.0, 0.0]
    sa = [0.0, 0.0, 0.0]
    for _ in range(n):
        g = Imu.getGyro()
        a = Imu.getAccel()
        for k in range(3):
            sg[k] += g[k]
            sa[k] += a[k]
        time.sleep_ms(5)
    biais = [v / n for v in sg]
    moy = [v / n for v in sa]
    # la norme doit valoir 1 g : si elle s'en ecarte, le club a bouge
    norme = math.sqrt(moy[0] ** 2 + moy[1] ** 2 + moy[2] ** 2)
    return biais, [v / norme for v in moy], norme


def preparer():
    for i in range(5, 0, -1):
        titre.setText("calibration %d" % i)
        mesure.setText("position de jeu")
        time.sleep(1)
    titre.setText("calibration")
    mesure.setText("ne bouge pas")
    b, h, nrm = calibrer()
    titre.setText("norme %.2f" % nrm)
    mesure.setText("pret")
    print("biais", b, "haut", h, "norme", nrm)
    return b, h


M5.begin()
Widgets.fillScreen(0x000000)
titre = Widgets.Label("", 5, 10, 1.0, 0xFFFFFF, 0x000000, Widgets.FONTS.DejaVu18)
mesure = Widgets.Label("", 5, 45, 1.0, 0x00FF00, 0x000000, Widgets.FONTS.DejaVu18)

biais, haut = preparer()

# sans ca l'ESP32 met sa radio en veille entre deux balises et expedie les
# paquets par salves de 200 ms : la visee avancerait par a-coups
network.WLAN(network.STA_IF).config(pm=network.WLAN.PM_NONE)

def viser(adresse):
    # socket connecte : sendto() vers une IP tierce fuit de la memoire lwIP sur
    # ESP32 et lache un ENOMEM au bout de quelques paquets (micropython#12842)
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    s.connect(socket.getaddrinfo(adresse, PORT)[0][-1])
    return s


cible = PC
sock = viser(cible)

ordres = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
ordres.bind(("", PORT_ORDRES))
ordres.setblocking(False)

VISE = 0
RECUL = 1
DESCENTE = 2

yaw = 0.0
yaw_avant = 0.0
pic = 0.0
tir = 0
etat = VISE
incl = 0.0
lisse = [0.0, 0.0, 1.0]
affiche = 0
retombe = 0
# le club doit etre redescendu avant de pouvoir armer a nouveau : sinon le
# follow-through, qui laisse la tete en l'air, rearme aussitot apres le tir
repose = True
depuis = time.ticks_ms()
n = 0
t = time.ticks_ms()

while True:
    M5.update()
    maintenant = time.ticks_ms()
    dt = time.ticks_diff(maintenant, t) / 1000.0
    t = maintenant

    g = Imu.getGyro()
    gx = g[0] - biais[0]
    gy = g[1] - biais[1]
    gz = g[2] - biais[2]

    # part de la rotation qui se fait autour de la verticale mesuree
    vise = gx * haut[0] + gy * haut[1] + gz * haut[2]

    # ce qui reste une fois cette part retiree : la bascule du manche, celle que
    # decrit un putt
    px = gx - vise * haut[0]
    py = gy - vise * haut[1]
    pz = gz - vise * haut[2]
    perp = math.sqrt(px * px + py * py + pz * pz)
    frappe = perp if AXE_PERP else abs(vise)

    # inclinaison du club par rapport a sa posture de calibration, lue sur la
    # gravite : aucune derive, contrairement a tout ce qui vient du gyro
    a = Imu.getAccel()
    for k in range(3):
        lisse[k] += (a[k] - lisse[k]) * LISSAGE
    na = math.sqrt(lisse[0] ** 2 + lisse[1] ** 2 + lisse[2] ** 2)
    cos = (lisse[0] * haut[0] + lisse[1] * haut[1] + lisse[2] * haut[2]) / na
    incl = math.degrees(math.acos(max(-1.0, min(1.0, cos))))

    if etat == VISE:
        # repose = en bas **et** a l'arret : le follow-through passe par le bas a
        # pleine vitesse, et le prendre pour un club repose rearmerait aussitot
        if incl < RETOUR_ELEVATION and frappe < SEUIL_FIN:
            repose = True
        # on ne vise qu'avec le club repose. Apres un timeout, une annulation ou
        # un follow-through, la tete est encore en l'air : ce qui la ramene au sol
        # n'est pas une visee et ne doit pas deplacer la direction.
        # Et sans zone morte, le bruit residuel du gyro s'integre en continu et la
        # visee derive toute seule.
        if repose and abs(vise) > ZONE_MORTE:
            yaw += vise * dt
        if repose and incl > SEUIL_ELEVATION:
            # le joueur a leve la tete du club : il prepare son coup
            etat = RECUL
            yaw_avant = yaw
            pic = 0.0
            repose = False
            depuis = maintenant

    elif time.ticks_diff(maintenant, depuis) > DUREE_MAX:
        # la frappe n'a pas ete reconnue : sans cette sortie la visee resterait
        # gelee jusqu'a ce que le joueur pense a reposer le club
        etat = VISE
        yaw = yaw_avant
        pic = 0.0

    elif etat == RECUL:
        # le recul est rapide lui aussi : on attend qu'il s'arrete en haut, sinon
        # il passe pour la frappe et donne sa propre vitesse comme puissance
        if frappe < SEUIL_FIN:
            etat = DESCENTE
            pic = 0.0
            retombe = 0
        elif incl < RETOUR_ELEVATION:
            etat = VISE
            yaw = yaw_avant

    else:
        if frappe > pic:
            pic = frappe
        if pic > SEUIL_TIR and frappe < pic * FRACTION_PIC:
            # le pic est passe : c'est l'instant de l'impact, pas la fin du
            # geste. Deux mesures de suite, pour qu'un creux isole ne tire pas.
            retombe += 1
            if retombe >= 2:
                etat = VISE
                yaw = yaw_avant
                tir += 1
        else:
            retombe = 0
        if pic < SEUIL_TIR and frappe < SEUIL_FIN and incl < RETOUR_ELEVATION:
            # club repose sans avoir frappe : le joueur annule
            etat = VISE
            yaw = yaw_avant
            pic = 0.0

    try:
        sock.send(("%.1f;%.0f;%d;%.1f;%.1f;%d;%.0f"
                   % (yaw, pic, tir, vise, incl, etat, perp)).encode())
    except OSError:
        # un paquet perdu n'est pas grave, le club ne doit pas mourir pour ca
        pass

    # ecrire a l'ecran bloque la boucle assez longtemps pour se voir en jeu :
    # on ne le fait qu'apres un tir, quand la balle roule et que la visee ne
    # sert plus a rien
    if tir != affiche:
        affiche = tir
        mesure.setText("%.0f #%d" % (pic, tir))

    if BtnA.wasClicked():
        biais, haut = preparer()
        yaw = 0.0
        etat = VISE
        repose = True
        t = time.ticks_ms()

    # les ordres sont rares : les guetter cinq fois par seconde suffit, et ca
    # evite de lever une exception a chaque tour de boucle
    n += 1
    if n % 20 == 0:
        try:
            paquet, expediteur = ordres.recvfrom(64)
            mots = paquet.decode().split()
        except OSError:
            mots = []
        if mots:
            # celui qui parle au club, c'est la machine qui fait tourner le jeu :
            # on lui envoie les mesures desormais. Changer de PC ne demande donc
            # aucune adresse a configurer nulle part.
            if expediteur[0] != cible:
                cible = expediteur[0]
                sock.close()
                sock = viser(cible)
                titre.setText(cible)
            if mots[0] == "calib":
                biais, haut = preparer()
                yaw = 0.0
                etat = VISE
                repose = True
                t = time.ticks_ms()
            elif mots[0] == "elev":
                SEUIL_ELEVATION = float(mots[1])
                titre.setText("elev %.0f" % SEUIL_ELEVATION)
            elif mots[0] == "retour":
                RETOUR_ELEVATION = float(mots[1])
                titre.setText("retour %.0f" % RETOUR_ELEVATION)
            elif mots[0] == "tir":
                SEUIL_TIR = float(mots[1])
                titre.setText("tir %.0f" % SEUIL_TIR)
            elif mots[0] == "fin":
                SEUIL_FIN = float(mots[1])
                titre.setText("fin %.0f" % SEUIL_FIN)
            elif mots[0] == "fraction":
                FRACTION_PIC = float(mots[1])
                titre.setText("fraction %.2f" % FRACTION_PIC)
            elif mots[0] == "axe":
                AXE_PERP = mots[1] == "perp"
                titre.setText("axe %s" % mots[1])
            elif mots[0] == "zone":
                ZONE_MORTE = float(mots[1])
                titre.setText("zone %.1f" % ZONE_MORTE)
            elif mots[0] == "duree":
                DUREE_MAX = int(float(mots[1]) * 1000)
                titre.setText("duree %.1f" % (DUREE_MAX / 1000.0))

    time.sleep_ms(PERIODE)
