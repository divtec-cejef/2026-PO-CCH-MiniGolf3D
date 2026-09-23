import math

class Vitesse:
    def __init__(self):
        self.rotation = [[1.,0.,0.], [0.,1.,0.], [0.,0.,1.]]
        self.v = [0.,0.,0.]
        self.avant = None
        self.acc_avant = None
        self.gyro_avant = None
        self.biais_acc = None
        self.duree = 0.

    def calculer(self, t, acc, gyro, calme=False):
        dt = 0 if self.avant is None else t-self.avant
        if dt < 0 or dt > .05:
            self.__init__()
            dt = 0
        if self.gyro_avant is not None:
            w = [math.radians((a+b)/2)*dt for a,b in zip(gyro,self.gyro_avant)]
            angle = math.sqrt(sum(x*x for x in w))
            if angle > 0:
                x,y,z = [a/angle for a in w]
                c,s = math.cos(angle),math.sin(angle)
                k = 1-c
                delta = [[c+x*x*k,x*y*k-z*s,x*z*k+y*s],
                         [y*x*k+z*s,c+y*y*k,y*z*k-x*s],
                         [z*x*k-y*s,z*y*k+x*s,c+z*z*k]]
                # Les vitesses du boîtier s'appliquent à droite de la rotation capteur → repère initial.
                self.rotation = [[sum(self.rotation[i][k]*delta[k][j] for k in range(3)) for j in range(3)] for i in range(3)]
        if calme:
            poids = dt/(.5+dt)
            self.biais_acc = list(acc) if self.biais_acc is None else [(1-poids)*a+poids*b for a,b in zip(self.biais_acc,acc)]
        corrigee = [a-b for a,b in zip(acc,self.biais_acc or [0.,0.,0.])]
        fixe = [9.81*sum(row[j]*corrigee[j] for j in range(3)) for row in self.rotation]
        if calme:
            self.v = [0.,0.,0.]
            self.duree = 0.
            fixe = [0.,0.,0.]
        elif self.acc_avant is not None:
            self.duree += dt
            self.v = [v+(a+b)/2*dt for v,a,b in zip(self.v,fixe,self.acc_avant)]
        self.avant,self.acc_avant,self.gyro_avant = t,fixe,list(gyro)
        return list(self.v)
