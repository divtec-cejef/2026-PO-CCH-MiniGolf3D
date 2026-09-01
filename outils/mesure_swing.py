# Releve les vraies valeurs du club pour regler les seuils au lieu de les inventer.
#   python outils/mesure_swing.py
# Le jeu doit etre ferme : il occupe le meme port.

import socket
import time

PORT = 4210
PHASES = [
    ("Ne bouge pas, club tenu immobile", 10),
    ("Vise lentement, gauche-droite, sans frapper", 10),
    ("Trois swings francs", 15),
]

journal = []


def dire(txt):
    print(txt)
    journal.append(txt)


def capture(duree):
    fin = time.time() + duree
    vise = []
    swing = []
    while time.time() < fin:
        try:
            champs = sock.recv(128).decode().split(";")
        except socket.timeout:
            continue
        if len(champs) < 5:
            continue
        vise.append(abs(float(champs[3])))
        swing.append(float(champs[4]))
    return vise, swing


def resume(nom, valeurs):
    if not valeurs:
        return "%-6s aucune donnee" % nom
    v = sorted(valeurs)
    return "%-6s max=%7.1f  p95=%7.1f  median=%7.1f" % (
        nom, v[-1], v[int(len(v) * 0.95)], v[len(v) // 2]
    )


sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
sock.bind(("", PORT))
sock.settimeout(0.5)

resultats = []
for titre, duree in PHASES:
    dire("")
    dire(">>> " + titre)
    for i in (3, 2, 1):
        print("   %d..." % i)
        time.sleep(1)
    print("   GO (%d s)" % duree)
    vise, swing = capture(duree)
    dire("   " + resume("vise", vise))
    dire("   " + resume("swing", swing))
    resultats.append((vise, swing))

repos, visee, frappe = resultats
dire("")
dire("--- reglages deduits ---")
if repos[0]:
    dire("ZONE_MORTE   >= %.1f" % (sorted(repos[0])[-1] * 1.5))
if visee[1] and frappe[1]:
    haut_visee = sorted(visee[1])[-1]
    pic_frappe = sorted(frappe[1])[-1]
    dire("viser monte au plus a swing=%.0f" % haut_visee)
    dire("SEUIL_DEBUT  a placer entre %.0f et %.0f" % (haut_visee, pic_frappe))
    dire("PIC_MAX      ~ %.0f" % pic_frappe)

with open("outils/mesure.txt", "w") as f:
    f.write(chr(10).join(journal))
print("")
print("resultat aussi ecrit dans outils/mesure.txt")
