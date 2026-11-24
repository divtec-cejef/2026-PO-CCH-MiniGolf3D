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
# calibrer() consomme 200 lectures avant le premier paquet : c'est le decalage
# entre l'index d'un echantillon joue et celui du paquet correspondant
CALIB = 200


def pousser(samples, duree, gyro, incl_deg, presse=False):
    r = math.radians(incl_deg)
    # le boitier bascule autour de X : la gravite passe de (0,0,1) a (0,sin,cos)
    accel = (0.0, math.sin(r), math.cos(r))
    for _ in range(int(duree / PERIODE)):
        samples.append((gyro, accel, presse))


def coup(samples, vitesse, biais_axe=0.0, presse=False):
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
        pousser(samples, PERIODE, (-v * c, 0.0, -v * s), abs(theta), presse)


def swing(samples, presse):
    # le geste complet : recul, arret en haut du backswing, coup, retour a
    # l'adresse. Le biais d'axe fait fuir une part du geste dans la visee : c'est
    # ce qui trahit un verrou de visee qui laisse passer.
    for k in range(15):
        pousser(samples, PERIODE, (110.0, 0.0, 0.0), 2.0 + 33.0 * (k + 1) / 15.0, presse)
    pousser(samples, 0.15, (5.0, 0.0, 0.0), 35.0, presse)
    coup(samples, 900.0, biais_axe=20.0, presse=presse)
    for k in range(20):
        pousser(samples, PERIODE, (40.0, 0.0, 0.0), 30.0 * (1.0 - (k + 1) / 20.0), presse)


# la boucle demarre apres 5 s de compte a rebours et 1 s de calibration, sur
# l'horloge factice : c'est la date a laquelle placer un paquet recu
DEBUT = 6000
WIFI = (True, "192.168.1.77", "255.255.255.0")


def jouer(samples, gachette=True, recus=(), wifi=lambda ms: WIFI):
    envoyes = []
    destinations = []
    saluts = []
    titres = []
    luminosites = []
    attente = sorted(recus, key=lambda p: p[0])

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

    imu = FauxImu()

    class FauxBtn:
        def isPressed(self):
            # club.py lit le bouton avant le gyro : l'index de l'IMU designe
            # encore l'echantillon en cours
            return samples[min(imu.i, len(samples) - 1)][2]

        def wasClicked(self):
            return False

    class FauxLabel:
        # le premier construit est le titre : c'est lui qui dit a qui le club parle
        etiquettes = 0

        def __init__(self, *a):
            self.titre = FauxLabel.etiquettes == 0
            FauxLabel.etiquettes += 1

        def setText(self, t):
            if self.titre:
                titres.append(t)

    class FauxSocket:
        def __init__(self, *a):
            self.dest = None

        def connect(self, a):
            self.dest = a[0]

        def setsockopt(self, *a):
            pass

        def send(self, data):
            texte = data.decode()
            if texte.startswith("club "):
                saluts.append((horloge["ms"], self.dest, texte))
            else:
                envoyes.append(texte)
                destinations.append(self.dest)

        def bind(self, a):
            pass

        def setblocking(self, b):
            pass

        def recvfrom(self, n):
            if attente and attente[0][0] <= horloge["ms"]:
                _, expediteur, texte = attente.pop(0)
                return texte.encode(), (expediteur, 4210)
            raise OSError

        def close(self):
            pass

    class FauxWLAN:
        PM_NONE = 0

        def __init__(self, mode):
            pass

        def config(self, **kw):
            pass

        def isconnected(self):
            return wifi(horloge["ms"])[0]

        def ifconfig(self):
            return (wifi(horloge["ms"])[1], wifi(horloge["ms"])[2], "0.0.0.0", "0.0.0.0")

    faux_socket = types.ModuleType("socket")
    faux_socket.AF_INET = 0
    faux_socket.SOL_SOCKET = 0
    faux_socket.SO_BROADCAST = 0
    faux_socket.SOCK_DGRAM = 0
    faux_socket.socket = FauxSocket
    faux_socket.getaddrinfo = lambda h, p: [[0, 0, 0, 0, (h, p)]]

    faux_network = types.ModuleType("network")
    faux_network.STA_IF = 0
    faux_network.WLAN = FauxWLAN

    faux_m5 = types.ModuleType("M5")
    faux_m5.begin = lambda: None
    faux_m5.update = lambda: None
    faux_m5.Imu = imu
    faux_m5.Widgets = types.SimpleNamespace(
        fillScreen=lambda c: None,
        Label=FauxLabel,
        FONTS=types.SimpleNamespace(DejaVu18=0),
        setBrightness=luminosites.append,
    )
    faux_m5.BtnA = FauxBtn()
    faux_m5.Power = types.SimpleNamespace(getBatteryLevel=lambda: 73)

    sys.modules["time"] = faux_time
    sys.modules["socket"] = faux_socket
    sys.modules["network"] = faux_network
    sys.modules["M5"] = faux_m5
    source = SOURCE if gachette else SOURCE.replace("GACHETTE = True", "GACHETTE = False")
    try:
        exec(compile(source, "club.py", "exec"), {"__name__": "__main__"})
    except SystemExit:
        pass

    lignes = [l.splitlines()[-1].split(";") for l in envoyes]
    return {
        "champs": [len(c) for c in lignes],
        "yaw": [float(c[0]) for c in lignes],
        "pic": [float(c[1]) for c in lignes],
        "tir": [int(c[2]) for c in lignes],
        "incl": [float(c[4]) for c in lignes],
        "etat": [int(c[5]) for c in lignes],
        "perp": [float(c[6]) for c in lignes],
        "batterie": [int(c[7]) for c in lignes],
        "dest": destinations,
        "saluts": saluts,
        "titres": titres,
        "luminosites": luminosites,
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


# --- un putt normal, gachette tenue -------------------------------------------
s = []
pousser(s, 3.0, REPOS, 0.0)                   # calibration (200 lectures) + marge
pousser(s, 1.0, REPOS, 0.0)                   # immobile : la visee ne doit pas deriver
pousser(s, 2.0, (0.0, 0.0, 30.0), 0.0)        # visee : 30 deg/s autour de la verticale
i_appui = len(s) - CALIB
pousser(s, 0.2, (0.0, 0.0, 30.0), 0.0, True)  # gachette prise, le club tourne encore
swing(s, True)
pousser(s, 1.50, REPOS, 0.0)                  # gachette relachee

r = jouer(s)
i_tir = r["tir"].index(1)
i_pic = r["perp"].index(max(r["perp"]))
gele = max(abs(y - r["yaw"][i_appui]) for y in r["yaw"][i_appui:i_tir])

print("=== un putt normal, gachette tenue ===")
print("enchainement etats  : %s" % enchainement(r["etat"]))
print("tirs comptes        : %d" % r["tir"][-1])
print("pic du tir          : %.0f deg/s" % r["pic"][i_tir])
print("visee avant / apres : %.2f / %.2f deg" % (r["yaw"][i_appui - 1], r["yaw"][i_tir]))
print("derive sur 1 s immobile   : %.3f deg" % r["yaw"][95])
print("retard entre pic et tir   : %d ms" % ((i_tir - i_pic) * 10))
verifier("un seul tir pour un seul swing", r["tir"][-1] == 1)
verifier("appui -> recul -> descente -> attente -> visee",
         enchainement(r["etat"]) == [0, 1, 2, 3, 0])
verifier("pic proche des 850 deg/s vus par le club", 800.0 <= r["pic"][i_tir] <= 910.0)
verifier("tir dans les 100 ms qui suivent le pic", 0 < (i_tir - i_pic) * 10 <= 100)
verifier("la visee ne bouge plus des l'appui", gele < 0.01)
verifier("visee restauree apres le tir",
         abs(r["yaw"][i_tir] - r["yaw"][i_appui - 1]) < 0.01)
verifier("pas de derive de visee a l'arret", abs(r["yaw"][95]) < 0.01)
verifier("le paquet porte ses dix-sept champs", set(r["champs"]) == {17})
verifier("la batterie est dans le paquet", set(r["batterie"]) == {73})

# --- le meme swing, gachette relachee -----------------------------------------
# Le vrai gain de la gachette : sans elle rien ne peut partir. Marcher avec le
# club, viser vite, lever la tete pour regarder le trou ne tirent plus.
s = []
pousser(s, 3.0, REPOS, 0.0)
pousser(s, 1.0, (0.0, 0.0, 30.0), 0.0)
swing(s, False)
pousser(s, 1.0, REPOS, 0.0)

r = jouer(s)
print("")
print("=== le meme swing sans tenir la gachette ===")
print("etats vus : %s" % sorted(set(r["etat"])))
print("perp max  : %.0f deg/s" % max(r["perp"]))
verifier("aucun tir sans la gachette", r["tir"][-1] == 0)
verifier("le club ne s'arme jamais", set(r["etat"]) == {0})

# --- viser sans jamais frapper ------------------------------------------------
s = []
pousser(s, 3.0, REPOS, 0.0)
pousser(s, 3.0, (0.0, 0.0, 40.0), 0.0)        # rotation pure autour de la verticale
pousser(s, 0.5, REPOS, 0.0)

r = jouer(s)
print("")
print("=== viser sans frapper ===")
print("visee au bout : %.0f deg" % r["yaw"][-1])
verifier("viser n'arme jamais le club", set(r["etat"]) == {0})
verifier("la visee suit bien la rotation", 100.0 < r["yaw"][-1] < 130.0)

# --- gachette tenue longtemps avant de frapper --------------------------------
# Le joueur prend son temps : il arme, hesite trois secondes et demie, puis frappe.
# Le mode auto rendait la visee au bout de DUREE_MAX ; avec la gachette c'est le
# relachement qui annule, donc le coup doit encore partir.
s = []
pousser(s, 3.0, REPOS, 0.0)
pousser(s, 1.0, (0.0, 0.0, 30.0), 0.0)
i_appui = len(s) - CALIB
for k in range(15):
    pousser(s, PERIODE, (110.0, 0.0, 0.0), 2.0 + 33.0 * (k + 1) / 15.0, True)
pousser(s, 3.50, (5.0, 0.0, 30.0), 35.0, True)  # club en l'air, mais le joueur pivote
i_fin_attente = len(s) - CALIB
swing(s, True)
pousser(s, 1.0, REPOS, 0.0)

r = jouer(s)
derive = abs(r["yaw"][i_fin_attente] - r["yaw"][i_appui])
print("")
print("=== gachette tenue, hesitation de 3.5 s, puis swing ===")
print("enchainement etats : %s" % enchainement(r["etat"]))
print("ecart de visee pendant l'hesitation : %.2f deg" % derive)
verifier("le coup part quand meme apres l'hesitation", r["tir"][-1] == 1)
# le deuxieme recul culmine a 110 deg/s : si SEUIL_TIR descend sous lui, c'est le
# recul qui tire, a puissance minimale, et le vrai putt qui suit passe a la trappe
verifier("c'est le coup qui tire, pas le second recul",
         r["pic"][r["tir"].index(1)] > 800.0)
verifier("la visee reste gelee pendant l'hesitation", derive < 0.01)
verifier("le club ne rend jamais la visee tout seul",
         0 not in r["etat"][i_appui:i_fin_attente])

# --- gachette relachee en plein geste -----------------------------------------
s = []
pousser(s, 3.0, REPOS, 0.0)
pousser(s, 1.0, (0.0, 0.0, 30.0), 0.0)
i_appui = len(s) - CALIB
for k in range(15):
    pousser(s, PERIODE, (110.0, 0.0, 0.0), 2.0 + 33.0 * (k + 1) / 15.0, True)
pousser(s, 0.5, (5.0, 0.0, 0.0), 35.0)        # il relache sans frapper
pousser(s, 0.5, REPOS, 0.0)

r = jouer(s)
print("")
print("=== gachette relachee sans frapper ===")
print("enchainement etats  : %s" % enchainement(r["etat"]))
print("visee avant / apres : %.2f / %.2f deg" % (r["yaw"][i_appui - 1], r["yaw"][-1]))
verifier("relacher n'a pas tire", r["tir"][-1] == 0)
verifier("la visee est rendue au relachement", r["etat"][-1] == 0)
verifier("elle revient ou elle etait",
         abs(r["yaw"][-1] - r["yaw"][i_appui - 1]) < 0.01)

# --- un clic bref ne recalibre plus (#84) ------------------------------------
# Une calibration remettrait la visee a zero : c'est ce qui la rendrait visible.
s = []
pousser(s, 3.0, REPOS, 0.0)
pousser(s, 1.0, (0.0, 0.0, 30.0), 0.0)        # visee : yaw monte a 30
i_clic = len(s) - CALIB
pousser(s, 0.2, REPOS, 0.0, True)             # clic bref, club calme
pousser(s, 3.0, REPOS, 0.0)                   # de quoi rejouer les 200 lectures

r = jouer(s)
print("")
print("=== un clic bref, club calme ===")
print("visee avant le clic / apres : %.1f / %.1f deg" % (r["yaw"][i_clic - 1], r["yaw"][-1]))
verifier("le clic n'a pas recalibre (visee gardee)", 29.0 < r["yaw"][-1] < 31.0)
verifier("la visee valait bien 30 deg avant", 29.0 < r["yaw"][i_clic - 1] < 31.0)
verifier("le clic n'a pas tire", r["tir"][-1] == 0)

# --- filet de secours : le mode auto marche toujours --------------------------
# `commande.py gachette off` rend la decision au club, si le bouton lache le jour J.
s = []
pousser(s, 3.0, REPOS, 0.0)
pousser(s, 1.0, (0.0, 0.0, 30.0), 0.0)
swing(s, False)
pousser(s, 1.50, REPOS, 0.0)

r = jouer(s, gachette=False)
print("")
print("=== mode auto (gachette off) ===")
print("enchainement etats : %s" % enchainement(r["etat"]))
print("tirs comptes       : %d" % r["tir"][-1])
verifier("le club tranche encore seul sans la gachette", r["tir"][-1] == 1)

# --- a qui le club parle -------------------------------------------------------
# Un putt joue avec le jeu d'un autre PC ne doit pas faire changer de PC au club :
# seul celui qu'il suit le garde, sauf ordre « prends » ou silence de plus de 6 s.
def a(ms, ip, texte):
    return (DEBUT + ms, ip, texte)


s = []
pousser(s, 3.0, REPOS, 0.0)
pousser(s, 14.0, REPOS, 0.0)
r = jouer(s, recus=[
    a(1000, "10.0.0.5", "pc"),        # premier pc apres le boot : capture tout de suite
    a(3000, "10.0.0.5", "pc"),        # la cible parle encore
    a(4000, "10.0.0.6", "pc"),        # un autre PC alors que la cible vient de parler
    a(5000, "10.0.0.8", "ecran 55"),  # un ordre d'un inconnu s'execute, sans basculer
    a(6000, "10.0.0.6", "pc"),        # encore 3 s depuis la cible : ignore
    a(10000, "10.0.0.6", "pc"),       # la cible est muette depuis 7 s : bascule
    a(11000, "10.0.0.7", "prends"),   # « prends » bascule meme si .6 vient de parler
])
dest = r["dest"]
# un paquet de mesures par tour de 10 ms, a partir de DEBUT
par_date = lambda ms: dest[ms // 10]
print("")
print("=== a qui le club envoie ===")
print("destinations vues : %s" % enchainement(dest))
verifier("avant tout pc : adresse par defaut", dest[0] == "192.168.1.150")
verifier("le premier pc capture le club",
         enchainement(dest)[:2] == ["192.168.1.150", "10.0.0.5"])
verifier("un autre pc ne vole pas la cible qui parle", par_date(5500) == "10.0.0.5")
verifier("un ordre d'un autre pc s'execute", 55 in r["luminosites"])
verifier("... sans faire basculer", par_date(5500) == "10.0.0.5" and par_date(6500) == "10.0.0.5")
verifier("cible muette plus de 6 s : le pc suivant la remplace", par_date(10500) == "10.0.0.6")
verifier("prends bascule tout de suite", par_date(11500) == "10.0.0.7")
verifier("ordre de bascule : suite complete",
         enchainement(dest) == ["192.168.1.150", "10.0.0.5", "10.0.0.6", "10.0.0.7"])

# --- l'annonce du club ---------------------------------------------------------
saluts = r["saluts"]
ecarts = [saluts[k + 1][0] - saluts[k][0] for k in range(len(saluts) - 1)]
print("annonces : %d, ecarts %s ms" % (len(saluts), sorted(set(ecarts))))
verifier("le club s'annonce regulierement", len(saluts) >= 6 and set(ecarts) == {2000})
verifier("l'annonce part en diffusion sur le reseau du club",
         {x[1] for x in saluts} == {"192.168.1.255"})
verifier("l'annonce donne la cible et la batterie",
         saluts[0][2] == "club 10.0.0.5 73" and saluts[-1][2] == "club 10.0.0.7 73")
verifier("le titre n'est ecrit que s'il change",
         all(r["titres"][k] != r["titres"][k + 1] for k in range(len(r["titres"]) - 1)))
verifier("le titre montre la cible", r["titres"][-1] == "10.0.0.7")

r = jouer(s, wifi=lambda ms: (True, "10.1.5.9", "255.255.0.0"))
verifier("diffusion calculee depuis le masque", {x[1] for x in r["saluts"]} == {"10.1.255.255"})

# --- le WiFi tombe puis revient ------------------------------------------------
r = jouer(s, wifi=lambda ms: (ms >= DEBUT + 5000, "192.168.1.77", "255.255.255.0"))
print("titres : %s" % r["titres"][-3:])
verifier("sans wifi : pas d'annonce", all(x[0] >= DEBUT + 5000 for x in r["saluts"]))
verifier("sans wifi : titre pas de wifi", "pas de wifi" in r["titres"])
verifier("wifi revenu : annonces et titre repartent",
         len(r["saluts"]) > 0 and r["titres"][-1] == "192.168.1.150")

sys.exit(0 if ok else 1)
