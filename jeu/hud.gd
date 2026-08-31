class_name Hud
extends CanvasLayer

@onready var infos: Label = $Infos
@onready var jauge: ProgressBar = $Jauge
@onready var message: Label = $Message


func maj(trou: int, nb_trous: int, coups: int, total: int) -> void:
	infos.text = "Trou %d/%d    Coups : %d    Total : %d" % [trou, nb_trous, coups, total]


func maj_jauge(ratio: float) -> void:
	jauge.value = ratio * 100.0


func afficher(txt: String) -> void:
	message.text = txt
