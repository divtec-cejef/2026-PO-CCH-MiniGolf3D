extends Control

const OFFLINE_AFTER := 1.0
const DEBOUT := 0.7
const ETATS := ["Prêt à frapper", "Élan…", "Frappe !"]
const NB_COUPS := 5
const FENETRE := 10.0

const SEUIL_DEBUT_COUP := 40.0
const SEUIL_FIN_COUP := 20.0
const DELAI_FIN_COUP := 0.5
const PIC_MINI := 100.0
const NIVEAU_DOUX := 150.0
const NIVEAU_FORT := 300.0
const BARRE_MAX := 600.0

const C_PAGE := Color("#121211")
const C_FILET := Color("#2c2c2a")
const C_GRILLE := Color("#242422")
const C_ENCRE := Color("#f0efec")
const C_ENCRE2 := Color("#c3c2b7")
const C_ENCRE3 := Color("#8a897f")
const C_AXES := [Color("#3987e5"), Color("#d95926"), Color("#199e70")]
const C_NIVEAUX := [Color("#6b5a2a"), Color("#a57d17"), Color("#eda100")]
const C_OK := Color("#0ca30c")
const C_ATTENTE := Color("#e08a1e")

const AXES := [["Force de frappe", "gyro X"], ["Direction", "gyro Y"], ["Avant / arrière", "gyro Z"]]
const MOTS := ["Doux", "Moyen", "Fort"]

var ip_actif := ""
var coups: Array = []
var pic_l: Label
var titre: Label
var joues_l: Label
var record_l: Label

var _f: Font
var _f_gras: Font
var _f_num: Font

var _fiche: Control
var _attente: Label
var _ip_l: Label
var _etat_l: Label
var _jauge: JaugeBatterie
var _hz_l: Label
var _jeu_point: StyleBoxFlat
var _jeu_l: Label
var _quand_l: Label
var _niveaux: BarreNiveaux
var _graphs: Array[GyroGraph] = []
var _vals: Array[Label] = []
var _drapeaux: Control
var _marques: Array = []
var _lignes: Array = []

var _derniere := 0.0
var _compte := 0
var _hz := 0.0
var _t0 := 0.0
var _tour := 0.0
var _en_coup := false
var _pic_cours := 0.0
var _pic_inst := 0.0
var _dernier_fort := 0.0
var _pic_t := -1.0
var _joues := 0
var _record := 0.0
var _session := ""
var _seq := -1
var _acc := [0.0, 0.0, 0.0]
var _acc_n := 0
var _acc_t := 0.0


func _ready() -> void:
	_build_fonts()
	_build_ui()
	MonitorBus.mesure_club.connect(_on_mesure)


func _build_fonts() -> void:
	var ts := TextServerManager.get_primary_interface()
	var base := SystemFont.new()
	base.font_names = PackedStringArray(["Bahnschrift"])
	_f = base
	var gras := FontVariation.new()
	gras.base_font = base
	gras.variation_opentype = {ts.name_to_tag("wght"): 600}
	_f_gras = gras
	var num := FontVariation.new()
	num.base_font = base
	num.variation_opentype = {ts.name_to_tag("wght"): 600, ts.name_to_tag("wdth"): 85}
	num.opentype_features = {ts.name_to_tag("tnum"): 1}
	_f_num = num


func _label(texte: String, taille: int, couleur: Color, police: Font = null) -> Label:
	var l := Label.new()
	l.text = texte
	l.add_theme_font_override("font", police if police else _f)
	l.add_theme_font_size_override("font_size", taille)
	l.add_theme_color_override("font_color", couleur)
	return l


# Digits sit in a box of their own height: the font line box is taller than the glyphs.
func _cadre(l: Label, hauteur: float, decalage: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, hauteur)
	c.add_child(l)
	l.set_anchors_preset(Control.PRESET_TOP_WIDE)
	l.offset_top = decalage
	return c


func _filet(haut: bool, bas: bool, entre: bool = false) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color.TRANSPARENT
	s.border_color = C_GRILLE if entre else C_FILET
	s.border_width_top = 1 if haut else 0
	s.border_width_bottom = 1 if bas else 0
	return s


func _boite(vertical: bool, ecart: int) -> BoxContainer:
	var b: BoxContainer = VBoxContainer.new() if vertical else HBoxContainer.new()
	b.add_theme_constant_override("separation", ecart)
	return b


func _marge(enfant: Control, haut: int, bas: int = 0, gauche: int = 0) -> MarginContainer:
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_top", haut)
	m.add_theme_constant_override("margin_bottom", bas)
	m.add_theme_constant_override("margin_left", gauche)
	m.add_child(enfant)
	return m


func _espace(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	return c


func _niveau(pic: float) -> int:
	return 1 if pic < NIVEAU_DOUX else (2 if pic < NIVEAU_FORT else 3)


func _il_y_a(secondes: float) -> String:
	var s := int(secondes)
	if s < 2:
		return "à l'instant"
	if s < 60:
		return "il y a %d s" % s
	return "il y a %d min" % int(s / 60.0)


func _build_ui() -> void:
	var fond := ColorRect.new()
	fond.color = C_PAGE
	add_child(fond)
	fond.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_attente = _label("En attente d'un capteur…", 40, C_ENCRE3)
	_attente.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_attente.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_attente)
	_attente.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var cadre := MarginContainer.new()
	cadre.add_theme_constant_override("margin_left", 56)
	cadre.add_theme_constant_override("margin_right", 56)
	cadre.add_theme_constant_override("margin_top", 40)
	cadre.add_theme_constant_override("margin_bottom", 44)
	add_child(cadre)
	cadre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fiche = cadre
	_fiche.visible = false

	var root := _boite(true, 0)
	cadre.add_child(root)
	root.add_child(_build_header())
	root.add_child(_espace(36))

	var milieu := _boite(false, 64)
	milieu.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(milieu)
	var graph := _build_graph()
	graph.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	milieu.add_child(graph)
	var droite := _build_aside()
	droite.custom_minimum_size = Vector2(460, 0)
	milieu.add_child(droite)


func _build_header() -> Control:
	var h := PanelContainer.new()
	h.custom_minimum_size = Vector2(0, 92)
	h.add_theme_stylebox_override("panel", _filet(false, true))
	var ligne := _boite(false, 0)
	h.add_child(ligne)

	var qui := _boite(false, 22)
	qui.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	qui.alignment = BoxContainer.ALIGNMENT_BEGIN
	ligne.add_child(qui)
	titre = _label("", 46, C_ENCRE, _f_gras)
	titre.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	qui.add_child(titre)
	_ip_l = _label("", 20, C_ENCRE3)
	_ip_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	qui.add_child(_marge(_ip_l, int(_f_gras.get_descent(46) - _f.get_descent(20)) * 2 + 4))

	var statut := _boite(false, 44)
	statut.alignment = BoxContainer.ALIGNMENT_CENTER
	ligne.add_child(statut)
	_etat_l = _label("", 20, C_ENCRE, _f_gras)
	_etat_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	statut.add_child(_etat_l)
	_jauge = JaugeBatterie.new()
	_jauge.police = _f
	_jauge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	statut.add_child(_jauge)
	_hz_l = _label("", 20, C_ENCRE2)
	_hz_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	statut.add_child(_hz_l)

	var jeu := _boite(false, 10)
	jeu.alignment = BoxContainer.ALIGNMENT_CENTER
	statut.add_child(jeu)
	var point := Panel.new()
	point.custom_minimum_size = Vector2(10, 10)
	point.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_jeu_point = StyleBoxFlat.new()
	_jeu_point.set_corner_radius_all(5)
	point.add_theme_stylebox_override("panel", _jeu_point)
	jeu.add_child(point)
	_jeu_l = _label("", 20, C_ENCRE2)
	_jeu_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	jeu.add_child(_jeu_l)
	return h


# Row with the same fixed side columns as the lanes, so the middle part lines up with the plots.
func _colonnes(milieu: Control) -> Control:
	var r := _boite(false, 0)
	r.add_child(_espace_large(240))
	milieu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.add_child(milieu)
	r.add_child(_espace_large(130))
	return r


func _espace_large(w: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(w, 0)
	return c


func _build_graph() -> Control:
	var col := _boite(true, 0)

	var titres := _boite(false, 0)
	titres.custom_minimum_size = Vector2(0, 30)
	var t1 := _label("Mouvement du club", 22, C_ENCRE, _f_gras)
	t1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t1.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	titres.add_child(t1)
	var t2 := _label("vitesse de rotation, 10 dernières secondes", 20, C_ENCRE2)
	t2.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	titres.add_child(_marge(t2, int(_f_gras.get_ascent(22) - _f.get_ascent(20))))
	col.add_child(titres)

	_drapeaux = Control.new()
	_drapeaux.clip_contents = true
	var rang := _colonnes(_drapeaux)
	rang.custom_minimum_size = Vector2(0, 34)
	col.add_child(rang)

	var couloirs := _boite(true, 0)
	couloirs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(couloirs)
	for i in 3:
		couloirs.add_child(_build_couloir(i))

	var echelle := _boite(false, 0)
	echelle.size_flags_vertical = Control.SIZE_SHRINK_END
	echelle.add_child(_label("−10 s", 16, C_ENCRE3))
	for k in 2:
		var e := Control.new()
		e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		echelle.add_child(e)
		echelle.add_child(_label("−5 s" if k == 0 else "maintenant", 16, C_ENCRE3))
	var axe := _colonnes(echelle)
	axe.custom_minimum_size = Vector2(0, 30)
	col.add_child(axe)
	return col


func _build_couloir(i: int) -> Control:
	var p := PanelContainer.new()
	p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	p.add_theme_stylebox_override("panel", _filet(true, i == 2))
	var ligne := _boite(false, 0)
	p.add_child(ligne)

	var nom := _boite(true, 6)
	nom.custom_minimum_size = Vector2(240, 0)
	nom.alignment = BoxContainer.ALIGNMENT_CENTER
	var tete := _boite(false, 12)
	var tiret := Panel.new()
	tiret.custom_minimum_size = Vector2(22, 4)
	tiret.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var s := StyleBoxFlat.new()
	s.bg_color = C_AXES[i]
	s.set_corner_radius_all(2)
	tiret.add_theme_stylebox_override("panel", s)
	tete.add_child(tiret)
	tete.add_child(_label(AXES[i][0], 24, C_ENCRE))
	nom.add_child(tete)
	nom.add_child(_marge(_label(AXES[i][1], 16, C_ENCRE3), 0, 0, 34))
	ligne.add_child(nom)

	var g := GyroGraph.new()
	g.couleur = C_AXES[i]
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ligne.add_child(g)
	_graphs.append(g)

	var val := _boite(true, 4)
	val.custom_minimum_size = Vector2(130, 0)
	val.alignment = BoxContainer.ALIGNMENT_CENTER
	var v := _label("", 52, C_ENCRE, _f_num)
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_vals.append(v)
	val.add_child(_cadre(v, 52, -3))
	var u := _label("°/s", 16, C_ENCRE3)
	u.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val.add_child(u)
	ligne.add_child(val)
	return p


func _build_aside() -> Control:
	var a := _boite(true, 0)
	a.add_child(_label("Force du dernier coup", 20, C_ENCRE2))
	a.add_child(_espace(21))

	pic_l = _label("—", 236, C_ENCRE3, _f_num)
	a.add_child(_cadre(pic_l, 205, -15))

	var bas := _boite(false, 0)
	var u1 := _label("°/s au moment de l'impact", 20, C_ENCRE3)
	u1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bas.add_child(u1)
	_quand_l = _label("", 20, C_ENCRE3)
	bas.add_child(_quand_l)
	a.add_child(_marge(bas, 14))

	_niveaux = BarreNiveaux.new()
	_niveaux.police = _f
	_niveaux.police_gras = _f_gras
	_niveaux.seuil_doux = NIVEAU_DOUX
	_niveaux.seuil_fort = NIVEAU_FORT
	a.add_child(_marge(_niveaux, 34))

	joues_l = _label("0", 64, C_ENCRE, _f_num)
	record_l = _label("—", 64, C_ENCRE, _f_num)
	var stats := GridContainer.new()
	stats.columns = 2
	stats.add_theme_constant_override("h_separation", 0)
	for paire in [["Coups joués", joues_l], ["Record de la session", record_l]]:
		var c := _boite(true, 8)
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.add_child(_label(paire[0], 20, C_ENCRE2))
		c.add_child(_cadre(paire[1], 52, 2))
		stats.add_child(c)
	var stats_filet := PanelContainer.new()
	stats_filet.add_theme_stylebox_override("panel", _filet(true, false))
	stats_filet.add_child(_marge(stats, 22))
	a.add_child(_marge(stats_filet, 52))

	var vide := Control.new()
	vide.size_flags_vertical = Control.SIZE_EXPAND_FILL
	a.add_child(vide)

	var hl := _boite(true, 0)
	hl.add_child(_marge(_label("Derniers coups", 20, C_ENCRE2), 0, 8))
	for i in NB_COUPS:
		hl.add_child(_build_ligne(i))
	var hist := PanelContainer.new()
	hist.add_theme_stylebox_override("panel", _filet(true, false))
	hist.add_child(_marge(hl, 22))
	a.add_child(hist)
	return a


func _build_ligne(i: int) -> Control:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(0, 54)
	p.add_theme_stylebox_override("panel", _filet(false, i < NB_COUPS - 1, true))
	var r := _boite(false, 0)
	p.add_child(r)
	var heure := _label("", 18, C_ENCRE3)
	heure.custom_minimum_size = Vector2(96, 0)
	heure.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.add_child(heure)
	var force := _label("", 34, C_ENCRE, _f_num)
	var fc := _cadre(force, 40, 4)
	fc.custom_minimum_size = Vector2(92, 40)
	fc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.add_child(fc)
	var cellule := Control.new()
	cellule.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var barre := Panel.new()
	barre.anchor_top = 0.5
	barre.anchor_bottom = 0.5
	barre.offset_top = -4
	barre.offset_bottom = 4
	var s := StyleBoxFlat.new()
	s.corner_radius_top_right = 4
	s.corner_radius_bottom_right = 4
	barre.add_theme_stylebox_override("panel", s)
	cellule.add_child(barre)
	r.add_child(cellule)
	var mot := _label("", 18, C_ENCRE2)
	mot.custom_minimum_size = Vector2(80, 0)
	mot.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	mot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.add_child(mot)
	_lignes.append({"heure": heure, "force": force, "barre": barre, "style": s, "mot": mot})
	return p


func _changer_capteur(ip: String) -> void:
	ip_actif = ip
	_derniere = 0.0
	_compte = 0
	_hz = 0.0
	_t0 = Time.get_ticks_msec() / 1000.0
	_tour = 0.0
	_en_coup = false
	_pic_cours = 0.0
	_pic_inst = 0.0
	_dernier_fort = 0.0
	_pic_t = -1.0
	_joues = 0
	_record = 0.0
	_session = ""
	_seq = -1
	coups.clear()
	for m in _marques:
		m.label.queue_free()
	_marques.clear()
	for g in _graphs:
		g.vider()
	for v in _vals:
		v.text = ""
	_acc = [0.0, 0.0, 0.0]
	_acc_n = 0
	_jauge.maj(0)
	_hz_l.text = ""
	pic_l.text = "—"
	pic_l.add_theme_color_override("font_color", C_ENCRE3)
	_quand_l.text = ""
	_niveaux.maj(-1.0)
	joues_l.text = "0"
	record_l.text = "—"
	_etat_l.text = ""
	titre.text = "Capteur %s" % ip.get_slice(".", 3)
	_ip_l.text = ip
	_maj_coups()


func _maj_coups() -> void:
	for i in NB_COUPS:
		var l: Dictionary = _lignes[i]
		var vide := i >= coups.size()
		l.barre.visible = not vide
		l.heure.text = "" if vide else coups[i].heure
		l.force.text = "" if vide else "%d" % int(round(coups[i].pic))
		l.mot.text = "" if vide else MOTS[_niveau(coups[i].pic) - 1]
		if not vide:
			l.style.bg_color = C_NIVEAUX[_niveau(coups[i].pic) - 1]
			l.barre.anchor_right = clampf(coups[i].pic / BARRE_MAX, 0.0, 1.0)
			l.barre.offset_right = 0


func _maj_drapeaux(now: float) -> void:
	while not _marques.is_empty() and _marques[0].t < now - FENETRE:
		_marques.pop_front().label.queue_free()
	var larg := _graphs[0].size.x
	for m in _marques:
		var x: float = (m.t - (now - FENETRE)) / FENETRE * larg
		m.label.position = Vector2(x - m.label.size.x / 2.0, 34.0 - m.label.size.y - 6.0)


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	var jeu_ok: bool = now - MonitorBus.dernier_battement < 3.0

	_fiche.visible = ip_actif != ""
	_attente.visible = ip_actif == ""
	if ip_actif == "":
		_attente.text = "En attente d'un capteur…" if jeu_ok else "En attente du jeu…"
		return

	if jeu_ok:
		_jeu_point.bg_color = C_OK
		_jeu_l.text = "Jeu connecté"
	else:
		var reste := maxi(0, ceili(MonitorBus.prochaine_tentative - now))
		_jeu_point.bg_color = C_ATTENTE
		_jeu_l.text = "Jeu non connecté · nouvelle tentative dans %d s" % reste

	var online := now - _derniere < OFFLINE_AFTER
	_fiche.modulate.a = 1.0 if online else 0.5
	if not online:
		_etat_l.text = "Club hors ligne"
	if _pic_t >= 0.0:
		_quand_l.text = _il_y_a(now - _pic_t)
	if now - _t0 >= 1.0:
		_hz = float(_compte) if _hz == 0.0 else lerpf(_hz, float(_compte), 0.5)
		_compte = 0
		_t0 = now
		_hz_l.text = "%d mesures/s" % int(round(_hz))
	_maj_drapeaux(now)


func _on_mesure(ip: String, champs: PackedStringArray) -> void:
	if champs.size() < 17:
		return
	if ip != ip_actif:
		_changer_capteur(ip)

	var session := champs[16]
	var seq := int(champs[15])
	if session != _session:
		_session = session
		_seq = -1
	if seq <= _seq:
		return
	_seq = seq
	var now := Time.get_ticks_msec() / 1000.0
	_derniere = now
	_compte += 1

	var g := Vector3(float(champs[8]), float(champs[9]), float(champs[10]))
	var a := Vector3(float(champs[11]), float(champs[12]), float(champs[13]))
	var bat := clampi(int(champs[7]), 0, 100)
	var etat := clampi(int(champs[5]), 0, 2)
	var plan := Vector2(a.x, a.y)
	var sur_club := plan.length() > DEBOUT

	# at rest on the club, gravity direction gives the stick's quarter turn
	if etat == 0 and sur_club and g.length() < 5.0 and absf(a.length() - 1.0) < 0.1:
		_tour = snappedf(plan.angle_to(Vector2(0, -1)), PI / 2.0)
	var xy := Vector2(g.x, g.y).rotated(_tour)
	var mouvements := [xy.x, -xy.y, g.z]

	var v_bal := absf(mouvements[0])
	if not _en_coup:
		if v_bal > SEUIL_DEBUT_COUP:
			_en_coup = true
			_pic_cours = v_bal
			_pic_inst = now
			_dernier_fort = now
	else:
		if v_bal > _pic_cours:
			_pic_cours = v_bal
			_pic_inst = now
		if v_bal > SEUIL_FIN_COUP:
			_dernier_fort = now
		elif now - _dernier_fort > DELAI_FIN_COUP:
			_en_coup = false
			if _pic_cours >= PIC_MINI:
				_enregistrer_coup(_pic_cours, now)

	for i in 3:
		_graphs[i].push(mouvements[i], now)
		_acc[i] += mouvements[i]
	_acc_n += 1
	if now - _acc_t >= 0.25:
		for i in 3:
			var v := int(round(_acc[i] / _acc_n))
			_vals[i].text = ("+%d" % v) if v > 0 else str(v)
			_acc[i] = 0.0
		_acc_n = 0
		_acc_t = now
	_etat_l.text = ETATS[etat] if sur_club else "Club posé"
	_jauge.maj(bat)


func _enregistrer_coup(pic: float, now: float) -> void:
	_pic_t = now
	_joues += 1
	_record = maxf(_record, pic)
	coups.push_front({"pic": pic, "heure": Time.get_time_string_from_system()})
	if coups.size() > NB_COUPS:
		coups.pop_back()
	pic_l.text = "%d" % int(round(pic))
	pic_l.add_theme_color_override("font_color", C_ENCRE)
	joues_l.text = str(_joues)
	record_l.text = "%d" % int(round(_record))
	_niveaux.maj(pic)
	for g in _graphs:
		g.marquer(_pic_inst)
	var l := _label("%d" % int(round(pic)), 24, C_ENCRE, _f_num)
	_drapeaux.add_child(l)
	_marques.append({"t": _pic_inst, "label": l})
	_maj_coups()
