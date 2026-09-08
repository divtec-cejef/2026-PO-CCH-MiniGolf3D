# Releve les vraies valeurs du club pour regler les seuils au lieu de les inventer.
#   python outils/mesure_swing.py
# Le jeu doit etre ferme : il occupe le meme port.

import socket
import time

PORT = 4210
PHASES = [
    ("Ne bouge pas, club tenu immobile", 8),
    ("Vise lentement, gauche-droite, sans frapper", 10),
    ("Marche avec le club en main, sans viser ni frapper", 10),
    ("Putt doux, une dizaine de coups legers", 15),
    ("Putt franc, une dizaine de coups puissants", 15),
]

journal = []


def dire(txt):
    print(txt)
    journal.append(txt)


def capture(duree):
    fin = time.time() + duree
    vise = []
    incl = []
    perp = []
    reste = 0
    while time.time() < fin:
        # le club est trop long pour lire l'ecran du stick en jouant : le temps
        # restant s'affiche ici, sinon on ne sait pas quand la phase se termine
        r = int(fin - time.time()) + 1
        if r != reste:
            reste = r
            print("   %2d s..." % r, end="\r", flush=True)
        try:
            champs = sock.recv(128).decode().split(";")
        except socket.timeout:
            continue
        if len(champs) < 7:
            continue
        vise.append(abs(float(champs[3])))
        incl.append(float(champs[4]))
        perp.append(float(champs[6]))
    print("   STOP     ")
    return vise, incl, perp


def resume(nom, valeurs):
    if not valeurs:
        return "%-6s aucune donnee" % nom
    v = sorted(valeurs)
    return "%-6s max=%7.1f  p95=%7.1f  median=%7.1f" % (
        nom, v[-1], v[int(len(v) * 0.95)], v[len(v) // 2]
    )


def pic(valeurs):
    return sorted(valeurs)[-1] if valeurs else 0.0


sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
sock.bind(("", PORT))
sock.settimeout(0.5)

print("Club en main, position d'adresse.")
input("Appuie sur Entree quand tu es pret : ")

resultats = []
for titre, duree in PHASES:
    dire("")
    dire(">>> " + titre)
    for i in (3, 2, 1):
        print("   %d..." % i)
        time.sleep(1)
    print("   GO (%d s)" % duree)
    vise, incl, perp = capture(duree)
    dire("   " + resume("vise", vise))
    dire("   " + resume("incl", incl))
    dire("   " + resume("perp", perp))
    resultats.append((vise, incl, perp))

immobile, viser, marcher, doux, franc = resultats

# la vraie question : laquelle des deux rotations (autour de la verticale, ou
# perpendiculaire) separe le mieux "je vise" de "je frappe"
dire("")
dire("--- quel axe separe viser de frapper ---")
candidats = [("vise", "vert", 0), ("perp", "perp", 2)]
meilleur = None
for nom, arg, i in candidats:
    sans_frappe = immobile[i] + viser[i] + marcher[i]
    avec_frappe = doux[i] + franc[i]
    haut_sans = pic(sans_frappe)
    pic_frappe = pic(avec_frappe)
    ecart = pic_frappe - haut_sans
    dire("%-4s : max sans frappe=%7.1f   pic putt=%7.1f   ecart=%7.1f" % (
        nom, haut_sans, pic_frappe, ecart
    ))
    if meilleur is None or ecart > meilleur[3]:
        meilleur = (nom, arg, i, ecart, haut_sans, pic_frappe)

if meilleur:
    nom, arg, i, ecart, haut_sans, pic_frappe = meilleur
    dire("")
    dire("%s separe le mieux (ecart %.1f)" % (nom, ecart))
    dire("SEUIL_TIR    entre %.0f et %.0f" % (haut_sans, pic_frappe))
    dire("PIC_MIN      ~ %.0f (putt doux)" % pic(doux[i]))
    dire("PIC_MAX      ~ %.0f (putt franc)" % pic(franc[i]))
    dire("ZONE_MORTE   >= %.1f (bruit residuel a l'arret)" % (pic(immobile[0]) * 1.5))
    dire("")
    dire("pour appliquer : python outils/commande.py axe %s" % arg)

with open("outils/mesure.txt", "w") as f:
    f.write(chr(10).join(journal))
print("")
print("resultat aussi ecrit dans outils/mesure.txt")
