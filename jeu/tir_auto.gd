class_name TirAuto
extends RefCounted

signal frappe(force: float, direction: float)

enum { VISE, RECUL, RETOUR, ATTENTE }

const MARGE_LATERALE := 1.25
const CALME_PASSAGE := 20.0

var etat := VISE
var message := "Pose le club, puis vise et frappe"
var yaw := 0.0
var force := 0.0
var biais := Vector3.ZERO
var seuil := 12.0
var zone := 3.0
var petit := 100.0
var grand := 300.0
var angle_min := 3.0
var gaucher := false
# Rotation autour de Z (l'axe de l'ecran) qui ramene ce stick au montage de
# reference, gravite sur -Y a l'adresse : 0 pour lui, PI retourne, -PI/2 pour un
# stick tourne d'un quart avec la gravite sur +X (releves du 29.09)
var tour := 0.0
var calme_passage := 0.0
var _zero := false
var _candidat := 0.0
var _yaw_debut := 0.0
var _delai := 0.0
var _fin := false
var _gel_visee := false
var _relache_visee := 0.0
var _biais_temps := 0.0
var _biais_somme := Vector3.ZERO
var _rotation := Vector2.ZERO

var _repos := 0.0
var _duree := 0.0
var _angle := 0.0
var _maximum := 0.0
var _v_avant := 0.0
var _pic := 0.0


func commencer() -> void:
	biais = Vector3.ZERO
	_zero = false
	_biais_temps = 0.0
	_biais_somme = Vector3.ZERO
	annuler()
	message = "Pose le club pour remettre le zéro"


func interrompre() -> void:
	commencer()


func choisir_main(gauche: bool) -> void:
	gaucher = gauche
	annuler()
	# Le clic ne doit pas transformer la fin d'un geste en nouveau recul.
	etat = ATTENTE
	_delai = 0.4
	_fin = true


func suspendre() -> void:
	annuler()
	message = "Visée disponible — geste interrompu par le réseau"


func annuler() -> void:
	etat = VISE
	_candidat = 0.0
	_rotation = Vector2.ZERO
	_delai = 0.0
	_fin = false
	_gel_visee = false
	_relache_visee = 0.0
	force = 0.0
	_repos = 0.0
	_angle = 0.0
	_v_avant = 0.0
	_biais_temps = 0.0
	_biais_somme = Vector3.ZERO


func verrouille() -> bool:
	return _gel_visee or _candidat > 0.0 or etat == RECUL or etat == RETOUR or _fin


func mesurer(g: Vector3, a: Vector3, dt: float, jouable: bool) -> void:
	if dt <= 0.0 or dt > 0.08:
		suspendre()
		return
	if g.abs()[g.abs().max_axis_index()] >= 1990.0:
		interrompre()
		message = "Rotation hors plage — repose le club"
		return
	# Sur le manche, la gravite tombe dans le plan de l'ecran. Un stick monte tourne
	# la lit sur un autre axe, et son gyro tourne de la meme facon : chaque stick est
	# ramene au montage de reference des qu'il est tenu immobile, sans reglage.
	var plan := Vector2(a.x, a.y)
	if etat == VISE and plan.length() > 0.7 and g.length() < 5.0 and absf(a.length() - 1.0) < 0.1:
		tour = snappedf(plan.angle_to(Vector2(0, -1)), PI / 2)
	var w := g - biais
	var xy := Vector2(w.x, w.y).rotated(tour)
	w = Vector3(xy.x, xy.y, w.z)
	var v := -w.x if gaucher else w.x
	var tourne := -w.y
	var calme := w.length() < zone
	_repos = _repos + dt if calme else 0.0
	calme_passage = calme_passage + dt if w.length() < CALME_PASSAGE else 0.0
	if not _zero and etat == VISE:
		# Une moyenne au repos corrige le zero sans apprendre un mouvement de visee.
		if g.length() < 5.0 and absf(a.length() - 1.0) < 0.1:
			_biais_temps += dt
			_biais_somme += g * dt
			if _biais_temps >= 0.5:
				biais = _biais_somme / _biais_temps
				_zero = true
		else:
			_biais_temps = 0.0
			_biais_somme = Vector3.ZERO
	_delai = maxf(0.0, _delai - dt)
	if etat == ATTENTE:
		if _delai > 0.0:
			return
		annuler()
	if not jouable:
		annuler()
		message = "Balle en mouvement"
		return
	if etat == VISE:
		var lateral := Vector2(w.y, w.z).length()
		# Une breve torsion de la main ne doit pas liberer la direction du coup.
		if v > zone and v * MARGE_LATERALE > absf(tourne):
			_gel_visee = true
			_relache_visee = 0.0
		elif _gel_visee:
			_relache_visee += dt
			if v <= zone or _relache_visee >= 0.04:
				_gel_visee = false
		if v > seuil and v > lateral and _delai <= 0.0:
			if _candidat == 0.0:
				_yaw_debut = yaw
			_candidat += dt
			_angle += v * dt
			_rotation += Vector2(v, lateral) * dt
			if _candidat >= 0.04 and _angle >= angle_min:
				etat = RECUL
				yaw = _yaw_debut
				_maximum = _angle
				_v_avant = v
				_duree = 0.0
				_pic = 0.0
				force = 0.0
				message = "Direction verrouillée — recul"
			# La confirmation ne doit pas laisser fuiter le recul dans la visee.
			return
		else:
			_candidat = 0.0
			_angle = 0.0
			_rotation = Vector2.ZERO
		if _gel_visee:
			return
		# La visee reste disponible, meme apres un geste abandonne.
		yaw += tourne * dt
		message = "Vise et frappe — C : remettre le zéro"
		return
	_duree += dt
	# Les autres axes bougent aussi pendant un swing : comparer tout le geste.
	_rotation += Vector2(absf(v), Vector2(w.y, w.z).length()) * dt
	if _duree > 2.5 or _repos > 0.3 or _rotation.y > _rotation.x * MARGE_LATERALE:
		annuler()
		message = "Visée disponible — geste annulé"
		return
	_angle += (_v_avant + v) * dt * 0.5
	_v_avant = v
	_maximum = maxf(_maximum, _angle)
	if etat == RECUL and v < -seuil:
		if _maximum < angle_min:
			annuler()
			return
		etat = RETOUR
		message = "Direction verrouillée — frappe"
	if etat == RETOUR:
		if v > seuil:
			annuler()
			return
		_pic = maxf(_pic, -v)
		force = puissance(_pic)
		# Passage estime juste avant l'adresse, sans attendre un pic futur.
		if _angle <= minf(1.0, _maximum * 0.08):
			if -v >= seuil and _pic >= petit * 0.35 and _rotation.y <= _rotation.x * MARGE_LATERALE:
				frappe.emit(force, yaw)
				etat = ATTENTE
				_fin = true
				_delai = 0.4
				message = "Coup joué"
			else:
				annuler()
				message = "Visée disponible — geste annulé"


func puissance(v: float) -> float:
	# Bornes initiales pour ce montage ; ce ne sont pas des references personnelles.
	return clampf(0.2 + (v - petit) / (grand - petit) * 0.7, 0.05, 1.0)
