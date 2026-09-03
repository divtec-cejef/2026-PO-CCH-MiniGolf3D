# Envoie un ordre au club par le reseau, sans cable.
#   python outils/commande.py calib      recalibre (5 s de compte a rebours)
#   python outils/commande.py elev 22    elevation qui arme le coup, en degres
#   python outils/commande.py retour 12  elevation sous laquelle le coup s'annule
#   python outils/commande.py tir 350    vitesse au-dela de laquelle c'est une frappe
#   python outils/commande.py fin 150    vitesse sous laquelle le club est a l'arret
#   python outils/commande.py zone 3     zone morte de la visee, en deg/s
#   python outils/commande.py duree 2.5  secondes arme avant de rendre la visee
#   python outils/commande.py fraction 0.8  part du pic qui declenche le tir
#   python outils/commande.py axe perp   composante de frappe : perp ou vert

import socket
import sys

PORT = 4211

ordre = " ".join(sys.argv[1:])
if not ordre:
    print(__doc__)
    raise SystemExit(1)

# le PC a plusieurs cartes reseau (VMware) : sans choisir celle qui mene au
# reseau local, la diffusion part sur la mauvaise et le club ne voit rien
sonde = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
sonde.connect(("8.8.8.8", 1))
local = sonde.getsockname()[0]
sonde.close()

sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
sock.setsockopt(socket.SOL_SOCKET, socket.SO_BROADCAST, 1)
sock.bind((local, 0))
sock.sendto(ordre.encode(), (local.rsplit(".", 1)[0] + ".255", PORT))
print("envoye au club depuis %s : %s" % (local, ordre))
