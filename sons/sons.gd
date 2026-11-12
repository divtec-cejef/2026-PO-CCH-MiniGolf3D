extends Node
# ============================================================
#  Sons + affichage des scores du minigolf — module autonome.
#  Installation : Projet > Paramètres > Généraux > Autoload
#  -> ajouter res://sons/sons.gd sous le nom  Sons
#
#  Le module se resynchronise en continu : il retrouve la balle,
#  les zones (groupes "eau", "trou") ET le par de chaque map
#  (métadonnée "par" sur le nœud racine de la map).
# ============================================================

## false si le code du jeu appelle lui-même frappe() / score(n).
var auto_detection := true

## Coups sur le trou en cours (l'eau compte +1, sans bruit).
var coups := 0

## Par du trou en cours, lu dans la map (3 si la map n'en donne pas).
var par := 3
const PAR_DEFAUT := 3

var _balle: RigidBody3D = null
var _vitesse_prec := 0.0
var _fini := false
var _t_scan := 999.0

var _p_frappe: AudioStreamPlayer
var _p_event: AudioStreamPlayer
var _p_jingle: AudioStreamPlayer

var _s_frappe := preload("res://sons/frappe.wav")
var _s_trou := preload("res://sons/trou.wav")
var _s_jingles := {}

var _etiquette: Label
var _detail: Label
var _badge_par: Label
var _anim: Tween

## Nom du score selon l'écart au par (coups - par).
const _NOMS := {
	-3: ["ALBATROS !", Color(1.0, 0.55, 0.9), "eagle"],
	-2: ["EAGLE !", Color(0.55, 0.8, 1.0), "eagle"],
	-1: ["BIRDIE !", Color(0.45, 0.95, 0.5), "birdie"],
	0: ["PAR", Color(1, 1, 1), "par"],
	1: ["BOGEY", Color(1.0, 0.75, 0.45), ""],
	2: ["DOUBLE BOGEY", Color(1.0, 0.6, 0.4), ""],
}


func _ready() -> void:
	_p_frappe = _lecteur(-4.0)
	_p_event = _lecteur(-7.0)
	_p_jingle = _lecteur(-6.0)
	_s_jingles = {
		"holeinone": preload("res://sons/jingle_holeinone.wav"),
		"eagle": preload("res://sons/jingle_eagle.wav"),
		"birdie": preload("res://sons/jingle_birdie.wav"),
		"par": preload("res://sons/jingle_par.wav"),
	}
	_creer_affichage()


func _lecteur(volume_db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.volume_db = volume_db
	add_child(p)
	return p


func _creer_affichage() -> void:
	var calque := CanvasLayer.new()
	calque.layer = 50
	add_child(calque)
	# grande bannière du score
	_etiquette = Label.new()
	var grand := LabelSettings.new()
	grand.font_size = 54
	grand.outline_size = 12
	grand.outline_color = Color(0.08, 0.08, 0.1, 0.9)
	_etiquette.label_settings = grand
	_etiquette.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_etiquette.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_etiquette.offset_top = 30
	_etiquette.offset_bottom = 105
	_etiquette.modulate.a = 0.0
	calque.add_child(_etiquette)
	# sous-titre : "3 coups sur un par 4"
	_detail = Label.new()
	var petit := LabelSettings.new()
	petit.font_size = 22
	petit.outline_size = 8
	petit.outline_color = Color(0.08, 0.08, 0.1, 0.9)
	_detail.label_settings = petit
	_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_detail.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_detail.offset_top = 104
	_detail.offset_bottom = 136
	_detail.modulate.a = 0.0
	calque.add_child(_detail)
	# badge discret en haut au centre : "Par 3"
	_badge_par = Label.new()
	var badge := LabelSettings.new()
	badge.font_size = 24
	badge.font_color = Color(1, 0.92, 0.6)
	badge.outline_size = 8
	badge.outline_color = Color(0.05, 0.1, 0.07, 0.9)
	_badge_par.label_settings = badge
	_badge_par.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_badge_par.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	# sous la ligne « Trou / Coups / Total », au-dessus de la ligne d'état du club
	_badge_par.offset_top = 50
	_badge_par.offset_bottom = 82
	_badge_par.visible = false
	calque.add_child(_badge_par)


# ---------------- API publique ----------------

## Joue le toc de frappe et compte un coup.
func frappe() -> void:
	coups += 1
	_p_frappe.pitch_scale = randf_range(0.96, 1.04)
	_p_frappe.stream = _s_frappe
	_p_frappe.play()


## Nom du score pour nb_coups sur un trou de par donné ("" si au-delà
## du double bogey : on ne humilie personne).
func nom_score(nb_coups: int, par_trou: int) -> String:
	if nb_coups == 1:
		return "HOLE IN ONE !"
	var ecart := nb_coups - par_trou
	return _NOMS[ecart][0] if _NOMS.has(ecart) else ""


## Jingle + bannière du score. par_trou = -1 : par de la map en cours.
func score(nb_coups: int, par_trou: int = -1, prefixe := "") -> void:
	if par_trou < 0:
		par_trou = par
	var texte := nom_score(nb_coups, par_trou)
	var couleur := Color(1.0, 0.82, 0.15)  # or du hole in one
	var jingle := "holeinone"
	if nb_coups != 1:
		var ecart := nb_coups - par_trou
		if not _NOMS.has(ecart):
			return
		couleur = _NOMS[ecart][1]
		jingle = _NOMS[ecart][2]
	if jingle != "":
		_p_jingle.stream = _s_jingles[jingle]
		_p_jingle.play()
	_etiquette.text = prefixe + texte
	_etiquette.label_settings.font_color = couleur
	_detail.text = "%d coup%s sur un par %d" % [nb_coups, "" if nb_coups == 1 else "s", par_trou]
	if _anim != null:
		_anim.kill()
	# la bannière occupe la même zone que le badge : il s'efface le temps qu'elle passe
	_badge_par.visible = false
	_etiquette.modulate.a = 0.0
	_detail.modulate.a = 0.0
	_anim = create_tween()
	_anim.tween_property(_etiquette, "modulate:a", 1.0, 0.18)
	_anim.parallel().tween_property(_detail, "modulate:a", 1.0, 0.18)
	_anim.tween_interval(2.4)
	_anim.tween_property(_etiquette, "modulate:a", 0.0, 0.6)
	_anim.parallel().tween_property(_detail, "modulate:a", 0.0, 0.6)


## À appeler pour rejouer un trou sans changer de map.
func reinitialiser() -> void:
	coups = 0
	_fini = false
	_vitesse_prec = 0.0


# ---------------- Mécanique interne ----------------

func _physics_process(delta: float) -> void:
	_t_scan += delta
	if _t_scan > 0.5:
		_t_scan = 0.0
		_rescan()
	if _balle == null or not is_instance_valid(_balle):
		return
	var vitesse := _balle.linear_velocity.length()
	if auto_detection and not _fini \
			and vitesse - _vitesse_prec > 2.0 and _vitesse_prec < 1.0:
		frappe()
	_vitesse_prec = vitesse


func _rescan() -> void:
	# 1) retrouver la balle si besoin (nouvelle map, balle recréée...)
	if _balle != null and not is_instance_valid(_balle):
		_balle = null
	if _balle == null and get_tree().current_scene != null:
		_balle = _chercher_balle(get_tree().current_scene)
		if _balle != null:
			reinitialiser()
	# 2) se brancher sur les zones pas encore connectées + lire le par
	var nouveaux_trous := 0
	var trous := get_tree().get_nodes_in_group("trou")
	for zone in trous:
		if not zone.body_entered.is_connected(_zone_trou):
			zone.body_entered.connect(_zone_trou)
			nouveaux_trous += 1
	for zone in get_tree().get_nodes_in_group("eau"):
		if not zone.body_entered.is_connected(_zone_eau):
			zone.body_entered.connect(_zone_eau)
	par = _lire_par(trous)
	# 3) badge "Par N" seulement en partie (pas dans le menu, sans balle)
	var en_partie := _balle != null and not trous.is_empty()
	_badge_par.visible = en_partie and _etiquette.modulate.a < 0.05
	if en_partie:
		_badge_par.text = "Par %d" % par
	# 4) une nouvelle zone de trou = une nouvelle map : on repart de zéro
	if nouveaux_trous > 0 and (_fini or coups > 0):
		reinitialiser()


## Le par vit en métadonnée sur le nœud racine de la map, parent direct
## de la zone du trou.
func _lire_par(trous: Array) -> int:
	for zone in trous:
		if not is_instance_valid(zone) or not zone.is_inside_tree():
			continue
		var racine: Node = zone.get_parent()
		if racine != null and racine.has_meta("par"):
			return int(racine.get_meta("par"))
	return PAR_DEFAUT


func _chercher_balle(n: Node) -> RigidBody3D:
	if n is Balle:
		return n
	for enfant in n.get_children():
		var r := _chercher_balle(enfant)
		if r != null:
			return r
	return null


func _est_la_balle(corps: Node) -> bool:
	if corps == _balle:
		return true
	if corps is Balle:
		_balle = corps
		return true
	return false


func _zone_trou(corps: Node3D) -> void:
	if not _est_la_balle(corps) or _fini:
		return
	_fini = true
	_p_event.stream = _s_trou
	_p_event.play()
	if auto_detection:
		_jingle_differe(coups)


func _zone_eau(corps: Node3D) -> void:
	if not _est_la_balle(corps):
		return
	if auto_detection and not _fini:
		coups += 1  # règle du jeu : l'eau coûte un coup (en silence)


func _jingle_differe(nb: int) -> void:
	await get_tree().create_timer(0.5).timeout
	score(nb)
