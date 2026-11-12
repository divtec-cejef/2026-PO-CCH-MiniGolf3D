extends Node3D
## Indication flottante (texte + flèche « ▼ ») au-dessus d'un obstacle peu évident
## (mur rebondissant, creux). Contextuelle : elle apparaît quand la balle est
## arrêtée près de l'obstacle (le joueur prépare son coup) et s'efface dès
## que la balle roule ou qu'elle est loin. Vue de trop loin, elle tomberait en
## haut de l'écran, sur l'affichage du jeu.

## Distance balle-obstacle sous laquelle l'indication s'affiche (m).
@export var distance_max := 9.0
## Amplitude du flottement (m).
@export var amplitude := 0.07

var _t := 0.0
var _y0 := 0.0
var _alpha := 0.0
var _balle: RigidBody3D = null

@onready var _texte: Label3D = $Texte


func _ready() -> void:
	_y0 = position.y
	_opacite(0.0)


func _process(delta: float) -> void:
	_t += delta
	position.y = _y0 + sin(_t * 2.5) * amplitude
	if _balle == null or not is_instance_valid(_balle):
		_balle = _chercher_balle(get_tree().current_scene)
	var voulu := 0.0
	if _balle != null:
		var ecart := Vector2(_balle.global_position.x - global_position.x,
			_balle.global_position.z - global_position.z).length()
		if ecart < distance_max and _balle.linear_velocity.length() < 0.3:
			voulu = 1.0
	_alpha = move_toward(_alpha, voulu, delta * 2.5)
	_opacite(_alpha)


func _opacite(a: float) -> void:
	visible = a > 0.01
	_texte.modulate.a = a
	_texte.outline_modulate.a = a * 0.85


func _chercher_balle(n: Node) -> RigidBody3D:
	if n == null:
		return null
	if n is Balle:
		return n
	for enfant in n.get_children():
		var r := _chercher_balle(enfant)
		if r != null:
			return r
	return null
