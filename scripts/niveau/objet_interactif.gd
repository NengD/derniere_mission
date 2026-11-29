class_name ObjetInteractif
extends StaticBody3D
## Objet sur lequel on appuie sur F (voiture de fin, interrupteur…) : appelle `action` une fois
## (ou à chaque fois si `repetable`). Couche 1 (monde) + 5 (interactifs) : il bloque aussi le passage.

var cle_aide := "AIDE_INTERAGIR"
var action: Callable
var repetable := false
var actif := true


func _ready() -> void:
	collision_layer = 1 | 16
	collision_mask = 0


func texte_aide() -> String:
	return tr(cle_aide) if actif else ""


func interagir(joueur: Node) -> void:
	if not actif:
		return
	if not repetable:
		actif = false
	if action.is_valid():
		action.call(joueur)
