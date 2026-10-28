class_name BarresSignal
extends Control
## 4 petites barres de signal (0 à 4).

const C_ON := Color("#4ade80")
const C_OFF := Color("#2a2d34")

var _niveau := 0


func _ready() -> void:
	custom_minimum_size = Vector2(24, 16)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER


func maj(niveau: int) -> void:
	_niveau = clampi(niveau, 0, 4)
	queue_redraw()


func _draw() -> void:
	for i in 4:
		var h := 5.0 + i * 3.0
		draw_rect(Rect2(i * 6.0, size.y - h, 4.0, h), C_ON if i < _niveau else C_OFF)
