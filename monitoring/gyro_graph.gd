class_name GyroGraph
extends Control

const FENETRE := 10.0
const ECHELLE := 450.0
const MARGE := 10.0
const C_ZERO := Color("#2c2c2a")
const C_GRILLE := Color("#242422")
const C_REPERE := Color("#8a897f")

var couleur := Color.WHITE
var _pts: Array[Vector2] = []
var _reperes: Array[float] = []


func _ready() -> void:
	clip_contents = true


func vider() -> void:
	_pts.clear()
	_reperes.clear()


func push(v: float, t: float) -> void:
	_pts.append(Vector2(t, v))


func marquer(t: float) -> void:
	_reperes.append(t)


func _process(_delta: float) -> void:
	queue_redraw()


func _y(v: float) -> float:
	return size.y / 2.0 - clampf(v / ECHELLE, -1.05, 1.05) * (size.y / 2.0 - MARGE)


func _draw() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	var t0 := now - FENETRE
	while not _pts.is_empty() and _pts[0].x < t0 - 0.2:
		_pts.pop_front()
	while not _reperes.is_empty() and _reperes[0] < t0:
		_reperes.pop_front()

	for g in [-250.0, 250.0]:
		draw_line(Vector2(0, _y(g)), Vector2(size.x, _y(g)), C_GRILLE)
	draw_line(Vector2(0, size.y / 2.0), Vector2(size.x, size.y / 2.0), C_ZERO)

	for t in _reperes:
		var x := (t - t0) / FENETRE * size.x
		var y := 0.0
		while y < size.y:
			draw_line(Vector2(x, y), Vector2(x, minf(y + 3.0, size.y)), C_REPERE)
			y += 8.0

	if _pts.size() < 2:
		return
	var ligne := PackedVector2Array()
	for p in _pts:
		ligne.append(Vector2((p.x - t0) / FENETRE * size.x, _y(p.y)))
	draw_polyline(ligne, couleur, 2.5, true)
