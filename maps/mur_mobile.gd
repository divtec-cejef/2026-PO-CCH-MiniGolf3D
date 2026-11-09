extends AnimatableBody3D
## Mur mobile (map 3) : il sort du sol, reste levé, puis rentre dans sa
## fente pour laisser passer la balle, en boucle. AnimatableBody3D : le
## moteur physique le déplace proprement et il pousse la balle s'il le faut.

## Durée pendant laquelle le mur reste levé (s).
@export var temps_haut := 1.5
## Durée pendant laquelle le passage est libre (s).
@export var temps_bas := 2.0
## Durée de la montée et de la descente (s).
@export var temps_mouvement := 0.35
## Distance parcourue entre levé et rentré (m).
@export var course := 0.452

var _y_haut := 0.0
var _t := 0.0


func _ready() -> void:
	_y_haut = position.y


func _physics_process(delta: float) -> void:
	_t += delta
	var periode := temps_haut + temps_bas + 2.0 * temps_mouvement
	var p := fmod(_t, periode)
	var k := 0.0  # 0 = levé, 1 = rentré dans le sol
	if p < temps_haut:
		k = 0.0
	elif p < temps_haut + temps_mouvement:
		k = smoothstep(0.0, 1.0, (p - temps_haut) / temps_mouvement)
	elif p < temps_haut + temps_mouvement + temps_bas:
		k = 1.0
	else:
		k = 1.0 - smoothstep(0.0, 1.0, (p - temps_haut - temps_mouvement - temps_bas) / temps_mouvement)
	position.y = _y_haut - course * k
