class_name Capteur
extends Node

signal frappe(puissance: float)

const PORT := 4210
const SILENCE_MAX := 500

var yaw := 0.0
var pic := 0.0
# 0 = le joueur vise, 1 = il arme, 2 = il frappe
var etat := 0

var _tir := -1
var _dernier := -SILENCE_MAX
var _socket := PacketPeerUDP.new()


func _ready() -> void:
	if _socket.bind(PORT) != OK:
		push_error("capteur : port %d deja pris" % PORT)


func actif() -> bool:
	return Time.get_ticks_msec() - _dernier < SILENCE_MAX


func _process(_delta: float) -> void:
	while _socket.get_available_packet_count() > 0:
		var champs := _socket.get_packet().get_string_from_utf8().split(";")
		# les champs au-dela du troisieme sont de la telemetrie, le jeu les ignore
		if champs.size() < 3:
			continue
		_dernier = Time.get_ticks_msec()
		yaw = float(champs[0])
		pic = float(champs[1])
		if champs.size() >= 6:
			etat = int(champs[5])
		var num := int(champs[2])
		# le club renvoie le meme numero en boucle : un paquet perdu ne coute rien
		if _tir == -1:
			_tir = num
		elif num != _tir:
			_tir = num
			frappe.emit(pic)
