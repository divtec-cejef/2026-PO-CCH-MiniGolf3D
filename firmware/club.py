# Capteur de swing du club de mini-golf.
# Envoie en UDP au PC : angle de visee ; pic du dernier swing ; numero de tir.
# Ecoute en retour les ordres de reglage, pour se passer du cable.

import math
import os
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
# Mesure club en main : la rotation verticale monte a 365 deg/s en tenant le club
# immobile, pour 229 seulement en puttant — inutilisable. La bascule fait 40 au
# repos contre 392 en frappant. C'est donc elle. Reste commutable (commande.py axe).
AXE_PERP = True

# Le capteur se fixe contre la main haute, bouton sous le pouce, la ou une prise
# de putting appuie deja : c'est le joueur qui dit quand il frappe, plus le club
# qui le devine. Tenir la gachette gele la visee et arme le coup, relacher rend la
# visee, un clic recalibre. La vitesse de rotation etant la meme en tout point
# d'un corps rigide, deplacer le stick du manche vers la poignee ne change aucun
# des seuils ci-dessous — seul le vecteur `haut` est a relever dans le nouveau
# montage, ce que la calibration fait deja.
# Le mode d'avant, ou le club tranchait seul sur la vitesse, reste joignable par
# `commande.py gachette off` : filet de secours si le bouton lache le jour J.
GACHETTE = True

# Tous les seuils sortent de mesures faites club en main (cf PLAN_M5) : au repos
# la bascule plafonne a 40 deg/s, en visant a 31, en marchant a 28 ; un backswing
# monte a 126 et une frappe a 183 (douce) ou 367 (franche).
# L'inclinaison, elle, ne decide de rien : elle vient de l'accelerometre, qui lit
# la gravite **plus** l'acceleration du club. Des que le club bouge, la deuxieme
# domine et l'inclinaison saute de 15 degres en 15 ms. Mesure a l'appui. Elle
# reste envoyee au PC comme telemetrie, mais aucune decision ne s'appuie dessus.
SEUIL_CALME = 60.0       # deg/s : au-dela, le club n'est plus en train de viser
# la gachette supprime le faux armement, pas un faux pic une fois le geste
# commence : sous 150, un deuxieme recul (126 mesure) passerait pour la frappe et
# la balle partirait a puissance minimale
SEUIL_TIR = 150.0        # deg/s : pic minimal d'une vraie frappe
LISSAGE = 0.25           # part de la nouvelle mesure dans l'inclinaison lissee
ZONE_MORTE = 10.0        # deg/s : sous ce bruit residuel, la visee n'integre pas
FRACTION_PIC = 0.8       # part du pic sous laquelle l'impact est considere passe
DUREE_CALME = 600        # ms de calme dans un geste sans frappe : le joueur renonce
DUREE_MAX = 2500         # ms arme sans frappe reconnue avant de rendre la visee
DUREE_CLIC = 400         # ms : au-dela, l'appui est une gachette, pas un clic
# l'ecran ne sert qu'a la calibration et a lire le dernier coup : il reste lisible
# bien avant le maximum, et le retroeclairage est le gros poste de consommation
# apres la radio. Reglable a chaud (commande.py ecran) : « lisible » depend de la
# lumiere du stand, ca ne se decide pas depuis un bureau.
LUMINOSITE = 80          # 0-255, applique apres la calibration
PERIODE_BATTERIE = 200   # tours de boucle entre deux lectures, soit ~2 s
# le club dit a tout le reseau a qui il envoie : c'est ce qui permet au panel de
# voir un club qui joue pour un autre PC, au lieu de le croire eteint
PERIODE_SALUT = 200      # tours de boucle entre deux annonces, soit ~2 s
PERIODE_WIFI = 100       # tours de boucle entre deux controles du WiFi, soit ~1 s
# un PC ne prend la main que si celui qu'on suit s'est tu depuis ce delai ; sinon
# deux jeux lances sur le meme WiFi se voleraient le club a chaque annonce
SILENCE_CIBLE = 6000     # ms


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
# baisse seulement maintenant : le compte a rebours de calibration, lui, doit se
# lire a bout de bras
Widgets.setBrightness(LUMINOSITE)

# sans ca l'ESP32 met sa radio en veille entre deux balises et expedie les
# paquets par salves de 200 ms : la visee avancerait par a-coups
wlan = network.WLAN(network.STA_IF)
wlan.config(pm=network.WLAN.PM_NONE)

def viser(adresse):
    # socket connecte : sendto() vers une IP tierce fuit de la memoire lwIP sur
    # ESP32 et lache un ENOMEM au bout de quelques paquets (micropython#12842)
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    s.connect(socket.getaddrinfo(adresse, PORT)[0][-1])
    return s


def adresse_diffusion(ip, masque):
    a = ip.split(".")
    m = masque.split(".")
    return ".".join(str(int(a[k]) | (~int(m[k]) & 255)) for k in range(4))


def annoncer(adresse):
    # connecte lui aussi, pour la meme raison que viser()
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    try:
        s.setsockopt(socket.SOL_SOCKET, socket.SO_BROADCAST, 1)
    except (OSError, AttributeError):
        # selon le port, l'option n'existe pas ou n'est pas necessaire
        pass
    s.connect(socket.getaddrinfo(adresse, PORT)[0][-1])
    return s


cible = PC
sock = viser(cible)
diffusion = None
ip_locale = None
texte_titre = None
# tres ancien : le premier PC qui parle prend le club tout de suite
entendu = time.ticks_ms() - 100000

ordres = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
ordres.bind(("", PORT_ORDRES))
ordres.setblocking(False)

VISE = 0
RECUL = 1
DESCENTE = 2
ATTENTE = 3

yaw = 0.0
yaw_avant = 0.0
pic = 0.0
tir = 0
etat = VISE
incl = 0.0
lisse = [0.0, 0.0, 1.0]
affiche = 0
retombe = 0
batterie = 0
tenu_avant = False
appuye = 0
tir_avant = 0
# un nouveau geste ne peut commencer qu'apres un retour au calme : sinon la fin
# d'une frappe, encore rapide, rearme et repart pour un deuxieme tir
pret = True
calme = time.ticks_ms()
depuis = time.ticks_ms()
n = 0
sequence = 0
historique = []
ecoule = 0
session = os.urandom(8).hex()
t = time.ticks_ms()

while True:
    M5.update()
    maintenant = time.ticks_ms()
    pas = time.ticks_diff(maintenant, t)
    ecoule += pas
    dt = pas / 1000.0
    t = maintenant
    tenu = BtnA.isPressed()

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

    # ce qui autorise un nouveau geste, et ce qui dit qu'il commence : la gachette
    # quand elle est branchee, la vitesse de bascule du manche sinon
    repos = (not tenu) if GACHETTE else (frappe < SEUIL_CALME)
    debut = tenu if GACHETTE else (frappe > SEUIL_CALME)

    if etat == VISE:
        if repos:
            pret = True
        # on ne vise pas pendant que la gachette est tenue : c'est justement le
        # moment ou la direction doit rester figee. Et sans zone morte le bruit
        # residuel du gyro s'integre en continu : la visee derive alors toute seule
        if pret and not debut and abs(vise) > ZONE_MORTE:
            yaw += vise * dt
        if pret and debut:
            # le joueur arme : on gele la direction tout de suite, quitte a la
            # rendre si le geste n'aboutit pas
            etat = RECUL
            yaw_avant = yaw
            pic = 0.0
            pret = False
            depuis = maintenant
            calme = maintenant

    elif etat == ATTENTE:
        # le coup est parti : la visee reste gelee jusqu'au retour au repos. Sans
        # cette etape le club repasse a VISE en plein follow-through, et le jeu,
        # qui avance la visee des qu'il lit VISE, la fait tourner a l'ecran
        if repos:
            etat = VISE

    elif GACHETTE and not tenu:
        # gachette relachee avant que la frappe soit reconnue : le joueur renonce
        # et retrouve sa visee. S'il a lache pile a l'impact, le pic deja mesure
        # vaut quand meme un tir.
        if etat == DESCENTE and pic > SEUIL_TIR:
            tir += 1
            etat = ATTENTE
        else:
            pic = 0.0
            etat = VISE
        yaw = yaw_avant

    elif not GACHETTE and time.ticks_diff(maintenant, depuis) > DUREE_MAX:
        # la frappe n'a pas ete reconnue : sans cette sortie la visee resterait
        # gelee indefiniment. En mode gachette, c'est le relachement qui sort.
        etat = VISE
        yaw = yaw_avant
        pic = 0.0

    elif etat == RECUL:
        # on attend le haut du backswing, sinon le recul passe pour la frappe et
        # donne sa propre vitesse comme puissance. Deux facons de le reconnaitre :
        # le club s'arrete, ou il a deja commence a ralentir apres son pic. La
        # deuxieme couvre le joueur qui enchaine sans marquer d'arret.
        if frappe > pic:
            pic = frappe
        # le pic doit d'abord monter : sinon l'appui sur la gachette, club encore
        # immobile, traverse le recul d'un trait et c'est le backswing qui tire
        if pic > SEUIL_CALME and (frappe < SEUIL_CALME or frappe < pic * FRACTION_PIC):
            etat = DESCENTE
            pic = 0.0
            retombe = 0
            calme = maintenant

    else:
        if frappe > pic:
            pic = frappe
        if frappe > SEUIL_CALME:
            calme = maintenant
        if pic > SEUIL_TIR and frappe < pic * FRACTION_PIC:
            # le pic est passe : c'est l'instant de l'impact, pas la fin du
            # geste. Deux mesures de suite, pour qu'un creux isole ne tire pas.
            retombe += 1
            if retombe >= 2:
                etat = ATTENTE
                yaw = yaw_avant
                tir += 1
        else:
            retombe = 0
        if not GACHETTE and time.ticks_diff(maintenant, calme) > DUREE_CALME:
            # le club s'est immobilise sans frapper : le joueur a renonce
            etat = VISE
            yaw = yaw_avant
            pic = 0.0

    # lire la batterie coute une conversion analogique : deux fois par seconde
    # suffit pour une pile qui se vide en une heure
    if n % PERIODE_BATTERIE == 0:
        batterie = Power.getBatteryLevel()

    ligne = ("%.1f;%.0f;%d;%.1f;%.1f;%d;%.0f;%d;%.3f;%.3f;%.3f;%.4f;%.4f;%.4f;%d;%d;%s"
                   % (yaw, pic, tir, vise, incl, etat, perp, batterie,
                      g[0], g[1], g[2], a[0], a[1], a[2], ecoule, sequence, session))
    historique.append(ligne)
    # Recuperer une courte rafale perdue sans attendre une retransmission.
    if len(historique) > 8:
        historique.pop(0)
    paquet = "\n".join(historique).encode()
    while len(paquet) > 1400:
        historique.pop(0)
        paquet = "\n".join(historique).encode()
    sequence += 1
    try:
        sock.send(paquet)
    except OSError:
        # un paquet perdu n'est pas grave, le club ne doit pas mourir pour ca
        pass

    # ecrire a l'ecran bloque la boucle assez longtemps pour se voir en jeu :
    # on ne le fait qu'apres un tir, quand la balle roule et que la visee ne
    # sert plus a rien
    if tir != affiche:
        affiche = tir
        mesure.setText("%.0f #%d" % (pic, tir))

    # on mesure la duree d'appui au lieu de s'en remettre a wasClicked() : sur
    # l'appareil, un appui bref de 200 ms ne le declenchait pas. Un clic ne
    # recalibre que si le club est calme et n'a pas tire pendant l'appui, sinon un
    # swing rapide relancerait six secondes de compte a rebours en pleine partie.
    if tenu and not tenu_avant:
        appuye = maintenant
        tir_avant = tir
    if (not tenu and tenu_avant
            and time.ticks_diff(maintenant, appuye) < DUREE_CLIC
            and tir == tir_avant and frappe < SEUIL_CALME):
        biais, haut = preparer()
        yaw = 0.0
        etat = VISE
        pret = True
        t = time.ticks_ms()
    tenu_avant = tenu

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
            # la machine qui fait tourner le jeu recoit les mesures, ce qui evite
            # d'avoir une adresse a configurer. Mais un deuxieme PC ne vole pas le
            # club tant que le premier lui parle : seul "prends" (le bouton
            # Recuperer du panel) force le changement.
            if expediteur[0] == cible:
                entendu = maintenant
            elif mots[0] == "prends" or time.ticks_diff(maintenant, entendu) > SILENCE_CIBLE:
                cible = expediteur[0]
                entendu = maintenant
                sock.close()
                sock = viser(cible)
            if mots[0] == "calib":
                biais, haut = preparer()
                yaw = 0.0
                etat = VISE
                pret = True
                t = time.ticks_ms()
            elif mots[0] == "calme":
                SEUIL_CALME = float(mots[1])
                titre.setText("calme %.0f" % SEUIL_CALME)
            elif mots[0] == "tir":
                SEUIL_TIR = float(mots[1])
                titre.setText("tir %.0f" % SEUIL_TIR)
            elif mots[0] == "fraction":
                FRACTION_PIC = float(mots[1])
                titre.setText("fraction %.2f" % FRACTION_PIC)
            elif mots[0] == "axe":
                AXE_PERP = mots[1] == "perp"
                titre.setText("axe %s" % mots[1])
            elif mots[0] == "ecran":
                LUMINOSITE = int(mots[1])
                Widgets.setBrightness(LUMINOSITE)
                titre.setText("ecran %d" % LUMINOSITE)
            elif mots[0] == "zone":
                ZONE_MORTE = float(mots[1])
                titre.setText("zone %.1f" % ZONE_MORTE)
            elif mots[0] == "gachette":
                GACHETTE = mots[1] == "on"
                titre.setText("gachette %s" % mots[1])
            elif mots[0] == "duree":
                DUREE_MAX = int(float(mots[1]) * 1000)
                titre.setText("duree %.1f" % (DUREE_MAX / 1000.0))

    if n % PERIODE_WIFI == 0:
        if wlan.isconnected():
            reseau = wlan.ifconfig()
            if reseau[0] != ip_locale:
                ip_locale = reseau[0]
                if diffusion:
                    diffusion.close()
                try:
                    diffusion = annoncer(adresse_diffusion(reseau[0], reseau[1]))
                except OSError:
                    diffusion = None
                    ip_locale = None
            texte = cible
        else:
            if diffusion:
                diffusion.close()
            diffusion = None
            ip_locale = None
            texte = "pas de wifi"
        # ecrire a l'ecran bloque la boucle : seulement si le texte change
        if texte != texte_titre:
            texte_titre = texte
            titre.setText(texte)
    if diffusion and n % PERIODE_SALUT == 0:
        try:
            diffusion.send(("club %s %d" % (cible, batterie)).encode())
        except OSError:
            pass

    time.sleep_ms(PERIODE)
