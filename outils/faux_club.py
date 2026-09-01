# Simule le club pour developper le jeu sans le capteur branche.
#   python outils/faux_club.py [ip]

import math
import socket
import sys
import time

PC = sys.argv[1] if len(sys.argv) > 1 else "127.0.0.1"
PORT = 4210
PICS = [180.0, 420.0, 760.0]

sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
yaw = 0.0
pic = 0.0
tir = 0
n = 0

print("faux club -> %s:%d" % (PC, PORT))
while True:
    t = n * 0.02
    yaw = 40.0 * math.sin(t / 3.0)
    # un tir toutes les 3 s, de puissance croissante
    if n > 0 and n % 150 == 0:
        tir += 1
        pic = PICS[tir % len(PICS)]
    sock.sendto(("%.1f;%.0f;%d" % (yaw, pic, tir)).encode(), (PC, PORT))
    time.sleep(0.02)
    n += 1
