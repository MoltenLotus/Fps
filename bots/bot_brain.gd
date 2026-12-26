class_name BotBrain
extends RefCounted
## Cervello di un bot. Il server gli chiede un comando a ogni passo e lo esegue con la stessa
## simulazione dei giocatori. Conosce il mondo SOLO attraverso la BotView che riceve.
## Segnaposto: questo sta fermo.

enum Difficulty { EASY, NORMAL, HARD }

var difficulty := Difficulty.NORMAL
var rng := RandomNumberGenerator.new() ## Unica fonte di caso ammessa: rende la partita ripetibile.


## Punto unico in cui il server crea i cervelli.
static func create(difficulty_: Difficulty, seed_: int) -> BotBrain:
	var b := BotBrain.new()
	b.difficulty = difficulty_
	b.rng.seed = seed_
	return b


## Chiamato una volta per passo, anche da morti o a partita finita (il comando allora non conta).
## `seq` e `shown` del comando li riempie il server.
func think(_view: BotView) -> PlayerCmd:
	return PlayerCmd.new()
