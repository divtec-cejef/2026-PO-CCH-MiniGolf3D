import math
from collections import deque

def norme(v):
    return math.sqrt(sum(x*x for x in v))

def unitaire(v):
    n = norme(v)
    return [x/n for x in v]

class Gravite:
    def __init__(self):
        self.fenetre = deque()
        self.g = None
        self.biais = [0., 0., 0.]
        self.avant = None
        self.repos = 0.
        self.w_avant = None
        self.calme = False
        self.stable = deque()

    def corriger(self, t, acc, gyro):
        dt = 0 if self.avant is None else t-self.avant
        self.avant = t
        if dt < 0 or dt > .05:
            self.g = None
            self.fenetre.clear()
            self.repos = 0.
            self.stable.clear()
            self.calme = False
        if self.g is None:
            if norme(gyro) >= 5 or abs(norme(acc)-1) >= .08:
                self.fenetre.clear()
                return None
            self.fenetre.append((t, acc, gyro))
            while len(self.fenetre)>1 and t-self.fenetre[1][0]>=1:
                self.fenetre.popleft()
            if t-self.fenetre[0][0] < 1:
                return None
            n = len(self.fenetre)
            moyenne = [sum(r[1][i] for r in self.fenetre)/n for i in range(3)]
            variance = [sum((r[1][i]-moyenne[i])**2 for r in self.fenetre)/n for i in range(3)]
            if max(variance) >= .01**2:
                return None
            self.g = unitaire(moyenne)
            self.biais = [sum(r[2][i] for r in self.fenetre)/n for i in range(3)]
            self.w_avant = [gyro[i]-self.biais[i] for i in range(3)]
            self.stable.extend((r[0],list(r[1]),[r[2][i]-self.biais[i] for i in range(3)]) for r in self.fenetre if t-r[0]<=.36)
            self.fenetre.clear()
            self.calme = True
        else:
            w = [gyro[i]-self.biais[i] for i in range(3)]
            vitesse = [(w[i]+self.w_avant[i])/2 for i in range(3)]
            self.w_avant = w
            n = norme(vitesse)
            # La gravité vue du capteur tourne en sens inverse du boîtier.
            if n > 0:
                u = [x/n for x in vitesse]
                angle = -math.radians(n)*dt
                c, s = math.cos(angle), math.sin(angle)
                g = self.g
                croix = [u[1]*g[2]-u[2]*g[1], u[2]*g[0]-u[0]*g[2], u[0]*g[1]-u[1]*g[0]]
                p = sum(u[i]*g[i] for i in range(3))
                self.g = unitaire([g[i]*c+croix[i]*s+u[i]*p*(1-c) for i in range(3)])
            # Un signal calme ne veut dire « repos » que pour un geste tenu à la main.
            self.stable.append((t,list(acc),list(w)))
            while len(self.stable)>1 and t-self.stable[1][0]>=.35:
                self.stable.popleft()
            n = len(self.stable)
            moyenne = [sum(r[1][i] for r in self.stable)/n for i in range(3)]
            variance = max(sum((r[1][i]-moyenne[i])**2 for r in self.stable)/n for i in range(3))
            self.calme = (t-self.stable[0][0]>=.35 and variance<.006**2
                          and norme([acc[i]-self.g[i] for i in range(3)])<.06
                          and all(norme(r[2])<3 and abs(norme(r[1])-1)<.08 for r in self.stable))
            # La correction d'accélération reste indépendante de la détection de vitesse.
            calme = norme(w)<5 and abs(norme(acc)-1)<.08
            self.repos = self.repos+dt if calme else 0.
            if self.repos >= .3:
                poids = dt/(.5+dt)
                direction = unitaire(acc)
                self.g = unitaire([(1-poids)*self.g[i]+poids*direction[i] for i in range(3)])
        return [acc[i]-self.g[i] for i in range(3)]
