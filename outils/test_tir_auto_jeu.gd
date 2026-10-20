extends SceneTree

var jeu: Node
var echecs := 0


func verifier(nom: String, condition: bool) -> void:
	print(("OK   " if condition else "ECHEC ") + nom)
	if not condition:
		echecs += 1


func _initialize() -> void:
	call_deferred("tester")


func tester() -> void:
	jeu = load("res://jeu/jeu.tscn").instantiate()
	root.add_child(jeu)
	for i in range(90):
		await physics_frame
	var d = jeu.geste
	for i in range(50):
		jeu._sur_mesure(Vector3.ZERO, Vector3(0, -1, 0), 0.01)
	jeu.angle = 0.2
	jeu.ancrer_visee()
	var direction: Vector3 = jeu.direction()
	jeu.suivre_camera(0.016)
	var depuis_camera: Vector3 = jeu.centre_camera - jeu.camera.global_position
	depuis_camera.y = 0
	verifier("camera suit la visee sans retard angulaire", depuis_camera.normalized().dot(direction) > 0.9999)
	var compte: int = jeu.coups
	for i in range(20):
		jeu._sur_mesure(Vector3(60, -8, 0), Vector3(0, -1, 0), 0.01)
	for i in range(30):
		jeu._sur_mesure(Vector3(-100, -8, 0), Vector3(0, -1, 0), 0.01)
	await physics_frame
	await physics_frame
	verifier("le geste declenche une vraie impulsion dans le jeu", jeu.coups == compte + 1 and jeu.balle.linear_velocity.length() > 0.2)
	verifier("direction du tir egale a la direction verrouillee", jeu.direction().distance_to(direction) < 0.0001)
	var v: Vector3 = jeu.balle.linear_velocity
	v.y = 0
	verifier("balle dans la direction choisie", v.normalized().dot(direction) > 0.98)
	for i in range(20):
		jeu._sur_mesure(Vector3(60, 0, 0), Vector3(0, -1, 0), 0.01)
	for i in range(30):
		jeu._sur_mesure(Vector3(-300, 0, 0), Vector3(0, -1, 0), 0.01)
	verifier("aucun nouveau tir pendant que la balle roule", jeu.coups == compte + 1)
	quit(1 if echecs else 0)
