extends Control
## Monitoring de tous les sticks : gyro X/Y/Z, batterie, actif/inactif, position,
## et (si transmis par les sticks) température et signal Wi-Fi.
## Style sombre. Alimenté par l'autoload MonitorBus.

const OFFLINE_AFTER := 1.0       # s sans mesure => hors ligne
# Le stick est "actif" si la norme du gyro dépasse ce seuil (même unité que le gyro reçu).
# Augmente-le si un stick posé passe à "Actif" tout seul, baisse-le si les petits mouvements
# ne sont pas détectés.
const SEUIL_MOUVEMENT := 5.0
const MAINTIEN := 0.8            # s pendant lesquelles le stick reste "actif" après un mouvement
const DEBOUT := 0.7              # même règle que capteur.gd : gravité sur X/Y => sur le club
const ETATS := ["Vise", "Arme", "Frappe"]
const LARGEUR_CARTE := 440.0     # largeur visée par carte (détermine le nombre de colonnes)

# Index, dans le paquet, des données optionnelles envoyées par les sticks.
# -1 = pas transmis : la case correspondante n'est pas affichée.
# (les 17 premiers champs sont ceux du jeu ; les nouveaux champs se placent après : 17, 18...)
const CHAMP_TEMPERATURE := -1    # température en °C
const CHAMP_SIGNAL := -1         # signal Wi-Fi en dBm (valeur négative, ex. -52)

# Noms affichés aux visiteurs : "Capteur 1", "Capteur 2"...
# Par défaut la numérotation est automatique : chaque nouveau stick prend le plus petit
# numéro libre, et ce choix est mémorisé dans FICHIER_NOMS (il survit aux redémarrages).
# Pour forcer un stick précis, indique son IP : {"192.168.1.42": 1, "192.168.1.57": 2}
const NUMEROS_FIXES := {}
const FICHIER_NOMS := "user://capteurs_noms.cfg"

const C_FOND := Color("#0a0a0b")
const C_CARTE := Color("#131417")
const C_TUILE := Color("#0e0f12")
const C_BORD := Color("#23262c")
const C_TEXTE := Color("#e8e8ea")
const C_MUTED := Color("#6f737b")
const C_INFO := Color("#7b7f87")
const C_VERT := Color("#4ade80")
const C_ORANGE := Color("#f5a623")
const C_ROUGE := Color("#ef5350")
const C_AMBRE := Color("#f5b94a")
const C_GRIS := Color("#8a8e96")

var _devices: Dictionary = {}
var _grid: GridContainer
var _vide: Label
var _resume: Label
var _numeros: Dictionary = {}    # ip -> numéro de capteur


func _ready() -> void:
	_charger_numeros()
	_build_ui()
	MonitorBus.mesure_club.connect(_on_mesure)


# ---------- Numérotation des capteurs ----------

func _charger_numeros() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(FICHIER_NOMS) != OK:
		return
	for cle in cfg.get_section_keys("capteurs"):
		_numeros[str(cfg.get_value("capteurs", cle))] = int(cle)


func _sauver_numeros() -> void:
	var cfg := ConfigFile.new()
	for ip in _numeros:
		cfg.set_value("capteurs", str(_numeros[ip]), ip)
	cfg.save(FICHIER_NOMS)


func _numero(ip: String) -> int:
	if NUMEROS_FIXES.has(ip):
		return int(NUMEROS_FIXES[ip])
	if _numeros.has(ip):
		return _numeros[ip]
	var pris: Array = _numeros.values()
	for fixe in NUMEROS_FIXES.values():
		pris.append(int(fixe))
	var n := 1
	while n in pris:
		n += 1
	_numeros[ip] = n
	_sauver_numeros()
	return n


func _trier() -> void:
	var items: Array = _devices.values()
	items.sort_custom(func(a, b): return a.numero < b.numero)
	for i in items.size():
		_grid.move_child(items[i].card, i)


# ---------- Outils d'interface ----------

func _label(texte: String, taille: int, couleur: Color) -> Label:
	var l := Label.new()
	l.text = texte
	l.add_theme_font_size_override("font_size", taille)
	l.add_theme_color_override("font_color", couleur)
	return l


func _box(fond: Color, bord: Color, rayon: int, epaisseur: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fond
	sb.border_color = bord
	sb.set_border_width_all(epaisseur)
	sb.set_corner_radius_all(rayon)
	return sb


func _tuile(contenu: Control) -> PanelContainer:
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := _box(C_TUILE, C_BORD, 6, 1)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	p.add_theme_stylebox_override("panel", sb)
	p.add_child(contenu)
	return p


# ---------- Interface principale ----------

func _build_ui() -> void:
	var fond := ColorRect.new()
	fond.color = C_FOND
	add_child(fond)
	fond.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var marge := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		marge.add_theme_constant_override("margin_" + side, 18)
	add_child(marge)
	marge.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 12)
	marge.add_child(root)

	# Titre discret, sans fond + résumé à droite
	var haut := HBoxContainer.new()
	root.add_child(haut)
	var titre := _label("Monitoring des clubs", 14, C_MUTED)
	titre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	haut.add_child(titre)
	_resume = _label("", 12, C_MUTED)
	haut.add_child(_resume)

	_vide = _label("En attente de données des capteurs…", 13, C_MUTED)
	root.add_child(_vide)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	_grid = GridContainer.new()
	_grid.columns = 2
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 12)
	_grid.add_theme_constant_override("v_separation", 12)
	scroll.add_child(_grid)

	# Légende des axes
	var legende := HBoxContainer.new()
	legende.add_theme_constant_override("separation", 16)
	root.add_child(legende)
	var noms := ["Gyro X", "Gyro Y", "Gyro Z"]
	for i in 3:
		var item := HBoxContainer.new()
		item.add_theme_constant_override("separation", 5)
		var trait_c := ColorRect.new()
		trait_c.color = GyroGraph.COULEURS[i]
		trait_c.custom_minimum_size = Vector2(10, 3)
		trait_c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		item.add_child(trait_c)
		item.add_child(_label(noms[i], 11, C_MUTED))
		legende.add_child(item)


func _create_card(ip: String) -> void:
	_vide.visible = false
	var numero := _numero(ip)

	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := _box(C_CARTE, C_BORD, 12, 1)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 14
	sb.content_margin_bottom = 14
	card.add_theme_stylebox_override("panel", sb)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	card.add_child(vb)

	# En-tête : jauge batterie, nom + sous-titre, badge actif/inactif/hors ligne
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	vb.add_child(head)
	var jauge := JaugeBatterie.new()
	head.add_child(jauge)
	var noms := VBoxContainer.new()
	noms.add_theme_constant_override("separation", 2)
	noms.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	noms.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	noms.add_child(_label("Capteur %d" % numero, 16, C_TEXTE))
	var sous := _label("", 12, C_INFO)
	noms.add_child(sous)
	head.add_child(noms)
	var badge := PanelContainer.new()
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var badge_sb := _box(Color(C_GRIS, 0.12), Color(0, 0, 0, 0), 14, 0)
	badge_sb.content_margin_left = 12
	badge_sb.content_margin_right = 12
	badge_sb.content_margin_top = 4
	badge_sb.content_margin_bottom = 4
	badge.add_theme_stylebox_override("panel", badge_sb)
	var badge_l := _label("● Hors ligne", 12, C_ROUGE)
	badge.add_child(badge_l)
	head.add_child(badge)

	# Graphe gyro
	var graph := GyroGraph.new()
	graph.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_child(graph)

	# Valeurs gyro X / Y / Z
	var axes := GridContainer.new()
	axes.columns = 3
	axes.add_theme_constant_override("h_separation", 8)
	vb.add_child(axes)
	var val_labels: Array = []
	var noms_axes := ["X", "Y", "Z"]
	for i in 3:
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 0)
		var tete := HBoxContainer.new()
		tete.add_theme_constant_override("separation", 4)
		tete.add_child(_label("●", 9, GyroGraph.COULEURS[i]))
		tete.add_child(_label("Gyro " + noms_axes[i], 10, C_INFO))
		col.add_child(tete)
		var v := _label("—", 16, C_TEXTE)
		col.add_child(v)
		val_labels.append(v)
		axes.add_child(_tuile(col))

	# Infos matériel optionnelles : température et signal Wi-Fi
	var temp_l: Label = null
	var sig_l: Label = null
	var barres: BarresSignal = null
	if CHAMP_TEMPERATURE >= 0 or CHAMP_SIGNAL >= 0:
		var materiel := GridContainer.new()
		materiel.columns = 2
		materiel.add_theme_constant_override("h_separation", 8)
		vb.add_child(materiel)
		if CHAMP_TEMPERATURE >= 0:
			var h := HBoxContainer.new()
			var t := _label("Température", 10, C_INFO)
			t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			h.add_child(t)
			temp_l = _label("—", 15, C_TEXTE)
			h.add_child(temp_l)
			materiel.add_child(_tuile(h))
		if CHAMP_SIGNAL >= 0:
			var h2 := HBoxContainer.new()
			h2.add_theme_constant_override("separation", 8)
			var t2 := _label("Puissance", 10, C_INFO)
			t2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			h2.add_child(t2)
			barres = BarresSignal.new()
			h2.add_child(barres)
			sig_l = _label("—", 13, C_TEXTE)
			h2.add_child(sig_l)
			materiel.add_child(_tuile(h2))

	_grid.add_child(card)
	_devices[ip] = {"numero": numero, "card": card, "graph": graph, "jauge": jauge,
		"sous": sous, "badge_sb": badge_sb, "badge_l": badge_l, "vals": val_labels,
		"temp_l": temp_l, "sig_l": sig_l, "barres": barres,
		"last": 0.0, "mouv": -100.0, "count": 0, "hz": 0, "bat": 0,
		"session": "", "seq": -1, "t0": Time.get_ticks_msec() / 1000.0}
	_trier()


# ---------- Mise à jour ----------

func _process(_delta: float) -> void:
	_grid.columns = clampi(int(size.x / LARGEUR_CARTE), 1, 4)

	var now := Time.get_ticks_msec() / 1000.0
	var connectes := 0
	var actifs := 0
	for ip in _devices:
		var d: Dictionary = _devices[ip]
		var online: bool = (now - d.last) < OFFLINE_AFTER
		d.card.modulate.a = 1.0 if online else 0.5

		var texte := "● Hors ligne"
		var couleur := C_ROUGE
		if online:
			connectes += 1
			var bouge: bool = (now - d.mouv) < MAINTIEN
			if bouge:
				actifs += 1
			texte = "● Actif" if bouge else "● Inactif"
			couleur = C_AMBRE if bouge else C_GRIS
		d.badge_l.text = texte
		d.badge_l.add_theme_color_override("font_color", couleur)
		d.badge_sb.bg_color = Color(couleur, 0.12)
		if not online:
			d.jauge.maj(d.bat, C_MUTED)

		if now - d.t0 >= 1.0:
			d.hz = d.count
			d.count = 0
			d.t0 = now

	if not _devices.is_empty():
		var n := _devices.size()
		_resume.text = "%d capteur%s · %d en ligne · %d actif%s" % [
			n, "s" if n > 1 else "", connectes, actifs, "s" if actifs > 1 else ""]


func _on_mesure(ip: String, champs: PackedStringArray) -> void:
	if champs.size() < 17:
		return
	if not _devices.has(ip):
		_create_card(ip)
	var d: Dictionary = _devices[ip]

	# Le jeu renvoie les anciennes mesures pour récupérer les pertes : on dédoublonne
	var session := champs[16]
	var seq := int(champs[15])
	if session != d.session:
		d.session = session
		d.seq = -1
	if seq <= d.seq:
		return
	d.seq = seq
	var now := Time.get_ticks_msec() / 1000.0
	d.last = now
	d.count += 1

	var gx := float(champs[8])
	var gy := float(champs[9])
	var gz := float(champs[10])
	var ax := float(champs[11])
	var ay := float(champs[12])
	var bat := clampi(int(champs[7]), 0, 100)
	var etat := clampi(int(champs[5]), 0, 2)

	if Vector3(gx, gy, gz).length() > SEUIL_MOUVEMENT:
		d.mouv = now
	var sur_club := Vector2(ax, ay).length() > DEBOUT

	d.graph.push(gx, gy, gz)
	d.vals[0].text = "%.1f" % gx
	d.vals[1].text = "%.1f" % gy
	d.vals[2].text = "%.1f" % gz
	d.sous.text = "%s · %s" % ["Sur le club" if sur_club else "À plat", ETATS[etat]]

	d.bat = bat
	var col := C_VERT if bat > 50 else (C_ORANGE if bat > 20 else C_ROUGE)
	d.jauge.maj(bat, col)

	# Données optionnelles (seulement si les sticks les envoient)
	if d.temp_l != null and champs.size() > CHAMP_TEMPERATURE and champs[CHAMP_TEMPERATURE].is_valid_float():
		d.temp_l.text = "%.0f °C" % float(champs[CHAMP_TEMPERATURE])
	if d.sig_l != null and champs.size() > CHAMP_SIGNAL and champs[CHAMP_SIGNAL].is_valid_float():
		var dbm := int(float(champs[CHAMP_SIGNAL]))
		d.sig_l.text = "%d dBm" % dbm
		var niveau := 4 if dbm > -55 else (3 if dbm > -65 else (2 if dbm > -75 else 1))
		d.barres.maj(niveau)
