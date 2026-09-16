extends Node
# ============================================================
#  Sons + affichage des scores du minigolf — module autonome.
#  Installation : Projet > Paramètres > Généraux > Autoload
#  -> ajouter res://sons/sons.gd sous le nom  Sons
#
#  Le module se resynchronise en continu : il retrouve la balle
#  et les zones (groupes "eau", "trou") à chaque map, quelle que
#  soit la façon dont le jeu enchaîne les niveaux.
# ============================================================

## false si le code du jeu appelle lui-même frappe() / score(n).
var auto_detection := true

## Coups sur le trou en cours (l'eau compte +1, sans bruit).
var coups := 0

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
var _anim: Tween

const _SCORES := {
    1: ["HOLE IN ONE !", Color(1.0, 0.82, 0.15)],
    2: ["EAGLE !", Color(0.55, 0.8, 1.0)],
    3: ["BIRDIE !", Color(0.45, 0.95, 0.5)],
    4: ["PAR", Color(1, 1, 1)],
}


func _ready() -> void:
    _p_frappe = _lecteur(-4.0)
    _p_event = _lecteur(-7.0)
    _p_jingle = _lecteur(-6.0)
    _s_jingles = {
        1: preload("res://sons/jingle_holeinone.wav"),
        2: preload("res://sons/jingle_eagle.wav"),
        3: preload("res://sons/jingle_birdie.wav"),
        4: preload("res://sons/jingle_par.wav"),
    }
    _creer_etiquette()


func _lecteur(volume_db: float) -> AudioStreamPlayer:
    var p := AudioStreamPlayer.new()
    p.volume_db = volume_db
    add_child(p)
    return p


func _creer_etiquette() -> void:
    var calque := CanvasLayer.new()
    calque.layer = 50
    add_child(calque)
    _etiquette = Label.new()
    var reglages := LabelSettings.new()
    reglages.font_size = 54
    reglages.outline_size = 12
    reglages.outline_color = Color(0.08, 0.08, 0.1, 0.9)
    _etiquette.label_settings = reglages
    _etiquette.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    _etiquette.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
    _etiquette.offset_top = 30
    _etiquette.offset_bottom = 130
    _etiquette.modulate.a = 0.0
    calque.add_child(_etiquette)


# ---------------- API publique ----------------

## Joue le toc de frappe et compte un coup.
func frappe() -> void:
    coups += 1
    _p_frappe.pitch_scale = randf_range(0.96, 1.04)
    _p_frappe.stream = _s_frappe
    _p_frappe.play()


## Jingle + bannière du score (1 à 4 ; rien au-delà).
func score(nb_coups: int) -> void:
    if _s_jingles.has(nb_coups):
        _p_jingle.stream = _s_jingles[nb_coups]
        _p_jingle.play()
    if _SCORES.has(nb_coups):
        _etiquette.text = _SCORES[nb_coups][0]
        _etiquette.label_settings.font_color = _SCORES[nb_coups][1]
        if _anim != null:
            _anim.kill()
        _etiquette.modulate.a = 0.0
        _anim = create_tween()
        _anim.tween_property(_etiquette, "modulate:a", 1.0, 0.18)
        _anim.tween_interval(2.2)
        _anim.tween_property(_etiquette, "modulate:a", 0.0, 0.6)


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
    # 2) se brancher sur les zones pas encore connectées
    var nouveaux_trous := 0
    for zone in get_tree().get_nodes_in_group("trou"):
        if not zone.body_entered.is_connected(_zone_trou):
            zone.body_entered.connect(_zone_trou)
            nouveaux_trous += 1
    for zone in get_tree().get_nodes_in_group("eau"):
        if not zone.body_entered.is_connected(_zone_eau):
            zone.body_entered.connect(_zone_eau)
    # 3) une nouvelle zone de trou = une nouvelle map : on repart de zéro
    if nouveaux_trous > 0 and (_fini or coups > 0):
        reinitialiser()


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
