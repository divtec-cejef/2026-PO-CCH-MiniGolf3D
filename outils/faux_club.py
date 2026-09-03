# Simule le club pour developper le jeu sans le capteur branche.
# Simule un vrai putt en pendule (cf PLAN_M5.md) : viser, reculer, descendre et
# frapper, puis revenir viser avec le yaw d'avant le recul.
#   python outils/faux_club.py [ip]

import math
import random
import socket
import sys
import time

PC = sys.argv[1] if len(sys.argv) > 1 else "127.0.0.1"
PORT = 4210
PERIODE = 0.015

DUREE_VISE = 2.5
DUREE_RECUL = 0.35
DUREE_DESCENTE = 0.25

INCL_VISE = 2.0
INCL_RECUL = 35.0
FRACTION_PIC = 0.70

# pics croissants pour traverser les trois zones de la jauge du HUD
# (jeu/jeu.gd remappe entre PIC_MIN=500 et PIC_MAX=900)
PICS = [560.0, 700.0, 900.0]

VISE, RECUL, DESCENTE = range(3)

sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)

etat = VISE
t_etat = 0.0
t_vise = 0.0
w_vise = 2.0 * math.pi / 6.0
ampl_vise = 40.0

yaw = 0.0
yaw_avant = 0.0
vise = 0.0
incl = INCL_VISE
perp = 0.0
pic = 0.0
pic_actuel = 0.0
n_pic = 0
pic_cible = PICS[0]
tir = 0

print("faux club -> %s:%d" % (PC, PORT))
while True:
    t_etat += PERIODE

    if etat == VISE:
        t_vise += PERIODE
        yaw = ampl_vise * math.sin(w_vise * t_vise)
        # derivee analytique du meme sinus : le jeu extrapole avec ce champ,
        # s'il ne colle pas exactement a yaw le test ne prouve rien
        vise = ampl_vise * w_vise * math.cos(w_vise * t_vise)
        incl = INCL_VISE + random.uniform(-0.3, 0.3)
        perp = random.uniform(0.0, 15.0)
        if t_etat >= DUREE_VISE:
            etat = RECUL
            t_etat = 0.0
            yaw_avant = yaw

    elif etat == RECUL:
        yaw = yaw_avant
        vise = 0.0
        frac = min(t_etat / DUREE_RECUL, 1.0)
        incl = INCL_VISE + (INCL_RECUL - INCL_VISE) * frac
        perp = 220.0 * math.sin(math.pi * frac)
        if t_etat >= DUREE_RECUL:
            etat = DESCENTE
            t_etat = 0.0
            pic_actuel = 0.0

    else:
        yaw = yaw_avant
        vise = 0.0
        frac = min(t_etat / DUREE_DESCENTE, 1.0)
        incl = INCL_RECUL + (INCL_VISE - INCL_RECUL) * frac
        perp = pic_cible * math.sin(math.pi * frac)
        if perp > pic_actuel:
            pic_actuel = perp
        # tir sur le front descendant, une fois passe le pic : pas d'attente
        # de la fin du geste, comme club.py
        fini = pic_actuel > 0.0 and perp < FRACTION_PIC * pic_actuel
        if fini or t_etat >= DUREE_DESCENTE:
            tir += 1
            pic = pic_actuel
            n_pic += 1
            pic_cible = PICS[n_pic % len(PICS)]
            etat = VISE
            t_etat = 0.0
            incl = INCL_VISE

    paquet = "%.1f;%.0f;%d;%.1f;%.1f;%d;%.1f" % (yaw, pic, tir, vise, incl, etat, perp)
    sock.sendto(paquet.encode(), (PC, PORT))
    time.sleep(PERIODE)
