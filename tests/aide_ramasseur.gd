extends Node
## Faux joueur pour les tests : compte les cartouches ramassées.
var recu := 0


func ramasser_chargeur(nb: int) -> void:
	recu += nb
