class_name BotMove
extends RefCounted
## Intenzione di movimento di un passo, nel mondo e non rispetto allo sguardo.

var dir := Vector3.ZERO ## Direzione orizzontale, lunghezza fino a 1.
var look := Vector3.ZERO ## Dove conviene guardare per muoversi così; zero = indifferente.
var sprint := false
var jump := false ## Tasto tenuto: chi decide controlla di averlo rilasciato prima.
var crouch := false
var locked := false ## Manovra che richiede sguardo e mani libere: niente mira né spari.


func _init(dir_ := Vector3.ZERO, sprint_ := false) -> void:
	dir = dir_
	look = dir_
	sprint = sprint_
