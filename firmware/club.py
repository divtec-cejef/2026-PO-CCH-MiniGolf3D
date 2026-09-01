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

# Viser et frapper sont la meme rotation autour de la verticale : aucun reglage
# de vitesse ne les separe proprement. Ce qui les separe vraiment, c'est que
# preparer un coup **leve la tete du club** : le boitier bascule par rapport a la
# verticale. Cette inclinaison se lit sur l'accelerometre, elle est absolue et ne
# derive pas, et elle est independante de la rotation qui sert a viser.
SEUIL_ELEVATION = 22.0   # degres de bascule a partir desquels le joueur arme
RETOUR_ELEVATION = 12.0  # degres sous lesquels il a repose le club : annulation
SEUIL_TIR = 350.0        # deg/s : au-dela, le geste est une vraie frappe
SEUIL_FIN = 150.0        # deg/s : en dessous, le geste est termine
LISSAGE = 0.25           # part de la nouvelle mesure dans l'inclinaison lissee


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
ARME = 1

yaw = 0.0
yaw_avant = 0.0
pic = 0.0
tir = 0
etat = VISE
incl = 0.0
lisse = [0.0, 0.0, 1.0]
affiche = 0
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

    # inclinaison du club par rapport a sa posture de calibration, lue sur la
    # gravite : aucune derive, contrairement a tout ce qui vient du gyro
    a = Imu.getAccel()
    for k in range(3):
        lisse[k] += (a[k] - lisse[k]) * LISSAGE
    na = math.sqrt(lisse[0] ** 2 + lisse[1] ** 2 + lisse[2] ** 2)
    cos = (lisse[0] * haut[0] + lisse[1] * haut[1] + lisse[2] * haut[2]) / na
    incl = math.degrees(math.acos(max(-1.0, min(1.0, cos))))

    if etat == VISE:
        yaw += vise * dt
        if incl > SEUIL_ELEVATION:
            # le joueur a leve la tete du club : il prepare son coup
            etat = ARME
            yaw_avant = yaw
            pic = 0.0
    else:
        # visee gelee : le geste de frappe ne deplace plus la direction choisie
        if abs(vise) > pic:
            pic = abs(vise)
        if pic > SEUIL_TIR and abs(vise) < SEUIL_FIN:
            etat = VISE
            yaw = yaw_avant
            tir += 1
        elif pic < SEUIL_TIR and incl < RETOUR_ELEVATION:
            # club repose sans avoir frappe : le joueur annule
            etat = VISE
            yaw = yaw_avant
            pic = 0.0

    try:
        sock.send(("%.1f;%.0f;%d;%.1f;%.1f;%d" % (yaw, pic, tir, vise, incl, etat)).encode())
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

    time.sleep_ms(PERIODE)
