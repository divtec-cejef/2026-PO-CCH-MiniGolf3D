from collections import deque
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import json
import math
import subprocess
import sys
import threading
import time
import webbrowser
from gravite_live import Gravite
from vitesse_live import Vitesse
import serial
from serial.tools import list_ports

base = Path(__file__).parent
adresse = 'http://127.0.0.1:8767'
VID_CONNUS = {0x303A, 0x10C4, 0x1A86}  # Espressif, CP210x, CH9102
port_force = sys.argv[sys.argv.index('--port')+1] if '--port' in sys.argv else None
mesures = deque(maxlen=1600)
verrou = threading.Lock()
operation = threading.Lock()
processus = None
lecteur = None
etat = 'Arrêté'
total = 0
dernier = 0.
zero = False

def port_stick():
    if port_force:
        return port_force
    return next((p.device for p in list_ports.comports() if p.vid in VID_CONNUS), None)

def recevoir(proc):
    global etat, total, dernier, zero
    details = ''
    correction = Gravite()
    vitesse = Vitesse()
    lisse = None
    t_lisse = None
    for ligne in proc.stdout:
        ligne = ligne.strip()
        if ligne == 'READY':
            with verrou:
                etat = 'Calibration — garde le stick immobile 1 seconde'
        elif ligne and ligne[0].isdigit() and ligne.count(';') == 6:
            brut = list(map(int, ligne.split(';')))
            valeurs = [brut[0]/1000]+[x/4096 for x in brut[1:4]]+[x/16.384 for x in brut[4:7]]
            with verrou:
                if zero:
                    correction, vitesse = Gravite(), Vitesse()
                    zero = False
                acc = correction.corriger(valeurs[0], valeurs[1:4], valeurs[4:7])
                if acc is None:
                    lisse = None
                    t_lisse = None
                    vitesse = Vitesse()
                    mesures.clear()
                    etat = 'Calibration — garde le stick immobile 1 seconde'
                else:
                    gyro = [valeurs[i+4]-correction.biais[i] for i in range(3)]
                    vit = vitesse.calculer(valeurs[0], acc, gyro, correction.calme)
                    # Le lissage d'affichage ne doit jamais reboucler sur le calcul du mouvement.
                    affichage = acc+gyro
                    dt = 0 if t_lisse is None else valeurs[0]-t_lisse
                    poids = 1-math.exp(-dt/.025)
                    lisse = affichage[:] if lisse is None else [a+poids*(b-a) for a,b in zip(lisse,affichage)]
                    t_lisse = valeurs[0]
                    mesures.append([valeurs[0]]+lisse+vit+acc+valeurs[4:7])
                    etat = 'En direct — repos détecté, vitesse remise à zéro' if correction.calme else 'En direct — mouvement prolongé, dérive possible' if vitesse.duree>5 else 'En direct — mouvement'
                total += 1
                dernier = time.monotonic()
        elif ligne:
            details = ligne[-200:]
    with verrou:
        if etat != 'Arrêt en cours':
            etat = 'Connexion interrompue : '+(details or 'rebranche le stick puis clique Démarrer')

def demarrer():
    global processus, lecteur, etat, total, dernier
    with operation:
        if processus and processus.poll() is None:
            return
        with verrou:
            mesures.clear()
            total, dernier, etat = 0, 0., 'Connexion au stick…'
        # Un reset matériel fait brièvement disparaître le port USB sous Windows.
        limite = time.monotonic()+8
        while time.monotonic() < limite:
            port = port_stick()
            try:
                if port:
                    with serial.Serial(port, 115200, timeout=0):
                        break
            except serial.SerialException:
                pass
            time.sleep(.2)
        else:
            with verrou:
                etat = 'Stick indisponible — vérifie le câble, le port --port ou ferme les autres lecteurs USB'
            return
        commande = [sys.executable, '-m', 'mpremote', 'connect', port, 'resume']
        processus = subprocess.Popen(commande+['run', str(base/'lecteur.py')], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, encoding='utf-8', errors='replace', creationflags=subprocess.CREATE_NO_WINDOW)
        lecteur = threading.Thread(target=recevoir, args=(processus,), daemon=True)
        lecteur.start()

def arreter():
    global etat
    with operation:
        with verrou:
            etat = 'Arrêt en cours'
        if processus and processus.poll() is None:
            processus.terminate()
            processus.wait(timeout=5)
        if lecteur:
            lecteur.join(timeout=5)
        # Reset relance le firmware stocké ; le lecteur n'a tourné qu'en RAM.
        port = port_stick()
        message = 'Arrêté — débranche/rebranche le stick pour le relancer'
        if port:
            try:
                resultat = subprocess.run([sys.executable, '-m', 'mpremote', 'connect', port, 'reset'], capture_output=True, text=True, timeout=15, creationflags=subprocess.CREATE_NO_WINDOW)
                if resultat.returncode == 0:
                    message = 'Arrêté — programme du stick relancé'
            except subprocess.TimeoutExpired:
                pass
        with verrou:
            etat = message

class Page(BaseHTTPRequestHandler):
    def repondre(self, contenu, mime='application/json; charset=utf-8'):
        self.send_response(200)
        self.send_header('Content-Type', mime)
        self.send_header('Content-Length', str(len(contenu)))
        self.send_header('Cache-Control', 'no-store')
        self.end_headers()
        self.wfile.write(contenu)

    def do_GET(self):
        if self.headers.get('Host') != '127.0.0.1:8767':
            self.send_error(403)
        elif self.path == '/':
            self.repondre((base/'index.html').read_bytes(), 'text/html; charset=utf-8')
        elif self.path == '/data':
            with verrou:
                statut = 'Aucune donnée récente — vérifie le câble' if dernier and (etat.startswith('En direct') or etat.startswith('Calibration')) and time.monotonic()-dernier > 2 else etat
                paquet = {'etat': statut, 'total': total, 'rows': list(mesures)}
            self.repondre(json.dumps(paquet).encode())
        else:
            self.send_error(404)

    def do_POST(self):
        global zero, etat
        if self.headers.get('Origin') != adresse or self.headers.get('Host') != '127.0.0.1:8767':
            self.send_error(403)
            return
        if self.path == '/start':
            demarrer()
        elif self.path == '/stop':
            arreter()
        elif self.path == '/zero':
            with verrou:
                if not processus or processus.poll() is not None:
                    self.send_error(409, 'Start acquisition first')
                    return
                zero = True
                mesures.clear()
                etat = 'Calibration — garde le stick immobile 1 seconde'
        else:
            self.send_error(404)
            return
        self.repondre(b'{}')

    def log_message(self, *_):
        pass

if __name__ == '__main__':
    try:
        serveur = ThreadingHTTPServer(('127.0.0.1', 8767), Page)
    except OSError:
        webbrowser.open(adresse)
        raise SystemExit('Le port 8767 est déjà occupé : ouverture de la page existante.')
    demarrer()
    if '--open' in sys.argv:
        webbrowser.open(adresse)
    try:
        serveur.serve_forever()
    finally:
        arreter()
        serveur.server_close()
