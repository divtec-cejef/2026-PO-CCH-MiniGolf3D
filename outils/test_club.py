# Fait tourner firmware/club.py sur le PC en remplacant le M5 par un faux capteur,
# et lui joue des gestes connus pour verifier la machine a etats sans materiel.
#   python outils/test_club.py

import math
import os
import sys
import types

RACINE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SOURCE = open(os.path.join(RACINE, "firmware", "club.py"), encoding="utf-8").read()

PERIODE = 0.010  # la boucle de club.py dort 10 ms
REPOS = (0.0, 0.0, 0.0)


def pousser(samples, duree, gyro, incl_deg):
    r = math.radians(incl_deg)
    # le boitier bascule autour de X : la gravite passe de (0,0,1) a (0,sin,cos)
    accel = (0.0, math.sin(r), math.cos(r))
    for _ in range(int(duree / PERIODE)):
        samples.append((gyro, accel))


def coup(samples, vitesse, biais_axe=0.0):
    # le coup d'un seul tenant : le manche passe de -35 deg (haut du backswing) a
    # +30 deg (follow-through), vitesse en cloche, maximale au passage par le bas.
    # biais_axe simule un club dont la bascule n'est pas parfaitement perpendicu-
    # laire a la verticale relevee : une part du geste fuit alors dans la visee.
    n = 34
    c = math.cos(math.radians(biais_axe))
    s = math.sin(math.radians(biais_axe))
    for k in range(n):
        u = (k + 1) / n
        v = vitesse * math.sin(math.pi * u)
        theta = -35.0 + 65.0 * (1.0 - math.cos(math.pi * u)) / 2.0
        pousser(samples, PERIODE, (-v * c, 0.0, -v * s), abs(theta))


def jouer(samples):
    envoyes = []

    horloge = {"ms": 0}

    def avancer(ms):
        horloge["ms"] += ms

    faux_time = types.ModuleType("time")
    faux_time.ticks_ms = lambda: horloge["ms"]
    faux_time.ticks_diff = lambda a, b: a - b
    faux_time.sleep_ms = avancer
    faux_time.sleep = lambda s: avancer(int(s * 1000))

    class FauxImu:
        def __init__(self):
            self.i = 0

        def getGyro(self):
            if self.i >= len(samples):
                raise SystemExit
            return samples[self.i][0]

        def getAccel(self):
            a = samples[self.i][1]
            self.i += 1
            return a

    class FauxLabel:
        def __init__(self, *a):
            pass

        def setText(self, t):
            pass

    class FauxSocket:
        def __init__(self, *a):
            pass

        def connect(self, a):
            pass

        def send(self, data):
            envoyes.append(data.decode())

        def bind(self, a):
            pass

        def setblocking(self, b):
            pass

        def recvfrom(self, n):
            raise OSError

        def close(self):
            pass

    class FauxWLAN:
        PM_NONE = 0

        def __init__(self, mode):
            pass

        def config(self, **kw):
            pass

    faux_socket = types.ModuleType("socket")
    faux_socket.AF_INET = 0
    faux_socket.SOCK_DGRAM = 0
    faux_socket.socket = FauxSocket
    faux_socket.getaddrinfo = lambda h, p: [[0, 0, 0, 0, (h, p)]]

    faux_network = types.ModuleType("network")
    faux_network.STA_IF = 0
    faux_network.WLAN = FauxWLAN

    faux_m5 = types.ModuleType("M5")
    faux_m5.begin = lambda: None
    faux_m5.update = lambda: None
    faux_m5.Imu = FauxImu()
    faux_m5.Widgets = types.SimpleNamespace(
        fillScreen=lambda c: None,
        Label=FauxLabel,
        FONTS=types.SimpleNamespace(DejaVu18=0),
    )
    faux_m5.BtnA = types.SimpleNamespace(wasClicked=lambda: False)

    sys.modules["time"] = faux_time
    sys.modules["socket"] = faux_socket
    sys.modules["network"] = faux_network
    sys.modules["M5"] = faux_m5
    try:
        exec(compile(SOURCE, "club.py", "exec"), {"__name__": "__main__"})
    except SystemExit:
        pass

    lignes = [l.split(";") for l in envoyes]
    return {
        "yaw": [float(c[0]) for c in lignes],
        "pic": [float(c[1]) for c in lignes],
        "tir": [int(c[2]) for c in lignes],
        "incl": [float(c[4]) for c in lignes],
        "etat": [int(c[5]) for c in lignes],
        "perp": [float(c[6]) for c in lignes],
    }


def enchainement(etats):
    suite = [etats[0]]
    for e in etats:
        if e != suite[-1]:
            suite.append(e)
    return suite


ok = True


def verifier(nom, condition):
    global ok
    ok = ok and condition
    print("  %-46s %s" % (nom, "OK" if condition else "ECHEC"))


# --- un putt normal -----------------------------------------------------------
s = []
pousser(s, 3.0, REPOS, 0.0)                 # calibration (200 lectures) + marge
pousser(s, 1.0, REPOS, 0.0)                 # immobile : la visee ne doit pas deriver
pousser(s, 2.0, (0.0, 0.0, 30.0), 0.0)      # visee : 30 deg/s autour de la verticale
for k in range(15):                         # recul rapide, le garde-fou du backswing sert
    pousser(s, PERIODE, (300.0, 0.0, 0.0), 2.0 + 33.0 * (k + 1) / 15.0)
pousser(s, 0.15, (5.0, 0.0, 0.0), 35.0)     # arret en haut du backswing
coup(s, 900.0)
for k in range(20):                         # retour a l'adresse, tranquillement
    pousser(s, PERIODE, (60.0, 0.0, 0.0), 30.0 * (1.0 - (k + 1) / 20.0))
pousser(s, 1.50, REPOS, 0.0)

r = jouer(s)
i_arme = r["etat"].index(1)
i_tir = r["tir"].index(1)
i_pic = r["perp"].index(max(r["perp"]))

print("=== un putt normal ===")
print("enchainement etats  : %s" % enchainement(r["etat"]))
print("tirs comptes        : %d" % r["tir"][-1])
print("pic du tir          : %.0f deg/s" % r["pic"][i_tir])
print("visee avant / apres : %.2f / %.2f deg" % (r["yaw"][i_arme - 1], r["yaw"][i_tir]))
print("derive sur 1 s immobile   : %.3f deg" % r["yaw"][95])
print("retard entre pic et tir   : %d ms" % ((i_tir - i_pic) * 10))
verifier("un seul tir pour un seul swing", r["tir"][-1] == 1)
verifier("enchainement vise -> recul -> descente -> vise",
         enchainement(r["etat"]) == [0, 1, 2, 0])
verifier("pic proche des 900 deg/s joues", 800.0 <= r["pic"][i_tir] <= 910.0)
verifier("tir dans les 100 ms qui suivent le pic", 0 < (i_tir - i_pic) * 10 <= 100)
verifier("visee restauree apres le tir",
         abs(r["yaw"][i_tir] - r["yaw"][i_arme - 1]) < 0.01)
verifier("pas de derive de visee a l'arret", abs(r["yaw"][95]) < 0.01)
verifier("le follow-through ne rearme pas", max(r["etat"][i_tir:]) == 0)

# --- le club reste arme trop longtemps ----------------------------------------
# Ce qui se passe au stand quand la frappe n'est pas reconnue : le timeout rend la
# visee, et le swing qui suit ne doit pas la deplacer pour autant. Le club est ici
# volontairement mal aligne (20 deg) pour qu'une part du geste puisse fuir dedans.
s = []
pousser(s, 3.0, REPOS, 0.0)
pousser(s, 1.0, (0.0, 0.0, 30.0), 0.0)
for k in range(15):
    pousser(s, PERIODE, (300.0, 0.0, 0.0), 2.0 + 33.0 * (k + 1) / 15.0)
pousser(s, 3.50, (5.0, 0.0, 0.0), 35.0)     # immobile en l'air, au-dela de DUREE_MAX
i_attente = len(s)
coup(s, 900.0, biais_axe=20.0)
for k in range(20):
    pousser(s, PERIODE, (60.0, 0.0, 0.0), 30.0 * (1.0 - (k + 1) / 20.0))
pousser(s, 1.50, REPOS, 0.0)

r = jouer(s)
# le paquet n'est emis qu'apres la calibration : 300 lectures de decalage
i_avant = i_attente - 300
apres = max(abs(v - r["yaw"][i_avant]) for v in r["yaw"][i_avant:])

print("")
print("=== club arme trop longtemps, puis swing ===")
print("enchainement etats  : %s" % enchainement(r["etat"]))
print("visee au timeout    : %.2f deg" % r["yaw"][i_avant])
print("ecart max apres     : %.2f deg" % apres)
verifier("le timeout rend la visee", 0 in r["etat"][i_avant - 10:i_avant])
verifier("aucun tir sur ce geste", r["tir"][-1] == 0)
verifier("le swing ne deplace pas la visee", apres < 0.5)

sys.exit(0 if ok else 1)
