extends CanvasLayer

# Au lancement du .exe, rattrape la derniere Beta publiee par la CI. Le depot est
# prive : la CI glisse dans l'exe un jeton en lecture seule (maj/jeton), absent
# en local et sur les .exe de test des PR, qui ne se mettent donc jamais a jour.

const ASSET := "MiniGolf3D.exe"

var depot := "https://api.github.com/repos/divtec-cejef/2026-PO-CCH-MiniGolf3D"
var jeton: String = ProjectSettings.get_setting("maj/jeton", "")
var version: String = ProjectSettings.get_setting("application/config/version", "")
var en_cours := false

var _http := HTTPRequest.new()


func _ready() -> void:
	layer = 100
	add_child(_http)
	if OS.has_feature("editor") or jeton.is_empty():
		return
	var exe := OS.get_executable_path()
	if FileAccess.file_exists(exe + ".old"):
		DirAccess.remove_absolute(exe + ".old")
	var nouveau := await telecharger(exe + ".new")
	if not nouveau.is_empty():
		remplacer(exe, nouveau)


static func a_jour(tag: String, actuelle: String) -> bool:
	return tag == actuelle


static func asset(release: Dictionary) -> int:
	for a in release.get("assets", []):
		if a.get("name") == ASSET:
			return int(a.get("id"))
	return -1


func entetes(accept: String) -> PackedStringArray:
	return ["Authorization: Bearer " + jeton, "Accept: " + accept,
		"X-GitHub-Api-Version: 2022-11-28"]


# Rend le chemin du nouvel exe, ou "" si on joue la version locale.
func telecharger(destination: String) -> String:
	# sans internet (routeur du stand seul), on ne fait pas attendre le joueur
	_http.timeout = 5.0
	_http.request(depot + "/releases/latest", entetes("application/vnd.github+json"))
	var r: Array = await _http.request_completed
	if r[0] != HTTPRequest.RESULT_SUCCESS or r[1] != 200:
		print("mise a jour : GitHub injoignable (%d, %d)" % [r[0], r[1]])
		return ""
	var release = JSON.parse_string(r[3].get_string_from_utf8())
	if not release is Dictionary or a_jour(release.get("tag_name", ""), version):
		return ""
	var id := asset(release)
	if id < 0:
		return ""

	en_cours = true
	afficher("Mise à jour vers la %s…" % release.get("name", "derniere version"))
	# GitHub renvoie l'exe vers une adresse signee : on suit la redirection a la
	# main pour ne pas lui transmettre le jeton
	_http.max_redirects = 0
	_http.request(depot + "/releases/assets/%d" % id, entetes("application/octet-stream"))
	r = await _http.request_completed
	_http.max_redirects = 8
	_http.timeout = 0.0
	_http.download_file = destination
	if r[1] == 302:
		_http.request(lien(r[2]))
	else:
		_http.request(depot + "/releases/assets/%d" % id, entetes("application/octet-stream"))
	r = await _http.request_completed
	_http.download_file = ""
	if r[0] != HTTPRequest.RESULT_SUCCESS or r[1] != 200:
		print("mise a jour : telechargement rate (%d, %d)" % [r[0], r[1]])
		DirAccess.remove_absolute(destination)
		fin()
		return ""
	return destination


static func lien(entetes_recus: PackedStringArray) -> String:
	for e in entetes_recus:
		if e.to_lower().begins_with("location:"):
			return e.substr(9).strip_edges()
	return ""


# Windows refuse d'ecraser un exe qui tourne mais accepte de le renommer : l'ancien
# devient .old, efface au lancement suivant.
func remplacer(exe: String, nouveau: String) -> void:
	if DirAccess.rename_absolute(exe, exe + ".old") != OK:
		fin()
		return
	if DirAccess.rename_absolute(nouveau, exe) != OK:
		DirAccess.rename_absolute(exe + ".old", exe)
		fin()
		return
	OS.create_process(exe, [])
	get_tree().quit()


func afficher(texte: String) -> void:
	var fond := ColorRect.new()
	fond.name = "Fond"
	fond.color = Color(0.04, 0.1, 0.06, 0.92)
	fond.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(fond)
	var label := Label.new()
	label.text = texte
	label.set_anchors_preset(Control.PRESET_FULL_RECT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 32)
	fond.add_child(label)


func fin() -> void:
	en_cours = false
	if has_node("Fond"):
		$Fond.queue_free()


func _input(_evenement: InputEvent) -> void:
	# le clavier passerait sous le voile et lancerait une partie en plein telechargement
	if en_cours:
		get_viewport().set_input_as_handled()
