class_name StillBot
extends BotBrain
## Bot fermo, qualunque sia il cervello del gioco: per le prove dell'interfaccia.


func think(_view: BotView) -> PlayerCmd:
	return PlayerCmd.new()
