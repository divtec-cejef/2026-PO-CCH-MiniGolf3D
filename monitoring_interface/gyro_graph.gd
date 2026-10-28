class_name GyroGraph
extends Control
## Graphe temps réel du gyro 3 axes (X rouge, Y vert, Z bleu), échelle automatique, fond sombre.

@export var history_size: int = 300

const COULEURS := [Color("#ff6b6b"), Color("#5be584"), Color("#6ea8ff")]
const C_FOND := Color("#0c0d0f")
const C_AXE := Color("#2a2d34")
const C_GRILLE := Color("#17191d")
const C_TEXTE := Color("#565a62")

var _data: Array = [[], [], []]
var _echelle := 1.0
var _fond := StyleBoxFlat.new()


func _ready() -> void:
	custom_minimum_size = Vector2(0, 136)
	_fond.bg_color = C_FOND
	_fond.set_corner_radius_all(8)


func push(x: float, y: float, z: float) -> void:
	var vals := [x, y, z]
	var m := 1.0
	for i in 3:
		_data[i].append(vals[i])
		if _data[i].size() > history_size:
			_data[i].pop_front()
		for v in _data[i]:
			m = maxf(m, absf(v))
	_echelle = lerpf(_echelle, m * 1.1, 0.1)
	queue_redraw()


func _draw() -> void:
	var s := size
	draw_style_box(_fond, Rect2(Vector2.ZERO, s))
	draw_line(Vector2(0, s.y * 0.25), Vector2(s.x, s.y * 0.25), C_GRILLE, 1.0)
	draw_line(Vector2(0, s.y * 0.75), Vector2(s.x, s.y * 0.75), C_GRILLE, 1.0)
	draw_line(Vector2(0, s.y * 0.5), Vector2(s.x, s.y * 0.5), C_AXE, 1.0)
	for axe in 3:
		var arr: Array = _data[axe]
		if arr.size() < 2:
			continue
		var pts := PackedVector2Array()
		for i in arr.size():
			var px := float(i) / float(history_size - 1) * s.x
			var v := clampf(arr[i] / _echelle, -1.0, 1.0)
			pts.append(Vector2(px, s.y * 0.5 - v * (s.y * 0.5 - 8.0)))
		draw_polyline(pts, COULEURS[axe], 1.7, true)
	var f := ThemeDB.fallback_font
	draw_string(f, Vector2(8, 14), "Gyroscope", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, C_TEXTE)
	draw_string(f, Vector2(0, 14), "±%.0f" % _echelle, HORIZONTAL_ALIGNMENT_RIGHT, s.x - 8, 10, C_TEXTE)
