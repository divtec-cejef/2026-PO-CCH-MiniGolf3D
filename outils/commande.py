# Envoie un ordre au club par le reseau, sans cable.
#   python outils/commande.py calib        recalibre (5 s de compte a rebours)
#   python outils/commande.py seuil 1000   change le seuil de detection du swing
#   python outils/commande.py fin 400      change le seuil de fin de swing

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
