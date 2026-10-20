extends SceneTree

const MiseAJour := preload("res://menu/mise_a_jour.gd")

var echecs := 0


func verifier(nom: String, condition: bool) -> void:
	print(("OK   " if condition else "ECHEC ") + nom)
	if not condition:
		echecs += 1


func _initialize() -> void:
	call_deferred("tester")


func tester() -> void:
	verifier("meme tag : rien a faire", MiseAJour.a_jour("beta-7", "beta-7"))
	verifier("tag plus recent : mise a jour", not MiseAJour.a_jour("beta-8", "beta-7"))
	verifier("exe local sans version : mise a jour", not MiseAJour.a_jour("beta-8", ""))

	var release := {"tag_name": "beta-8", "assets": [
		{"name": "notes.txt", "id": 11}, {"name": "MiniGolf3D.exe", "id": 42}]}
	verifier("choisit l'asset de l'exe", MiseAJour.asset(release) == 42)
	verifier("release sans exe", MiseAJour.asset({"assets": []}) == -1)
	verifier("JSON sans assets", MiseAJour.asset({}) == -1)

	var entetes := PackedStringArray(["Content-Type: text/html",
		"location: https://release-assets.githubusercontent.com/x?sig=1"])
	verifier("lit la redirection", MiseAJour.lien(entetes) == "https://release-assets.githubusercontent.com/x?sig=1")
	verifier("sans redirection", MiseAJour.lien(PackedStringArray()) == "")

	# depuis l'editeur, meme avec un jeton, on ne remplace jamais le binaire de Godot
	var maj := MiseAJour.new()
	maj.jeton = "faux"
	root.add_child(maj)
	await process_frame
	verifier("aucune requete depuis l'editeur", maj._http.get_http_client_status() == HTTPClient.STATUS_DISCONNECTED)
	quit(1 if echecs else 0)
