class_name ArmeGarde
extends RigidBody3D
## Pistolet lâché par un garde mort : tombe, roule, et on y prend les munitions avec F
## (chargeur de l'arme + parfois un chargeur de rechange). Une zone de 35 cm (couche 5 : interactifs)
## autour de l'arme la rend facile à viser au sol.

const COUCHE_INTERACTIF := 16

var cartouches := 15                 ## dans le chargeur de l'arme
var rechange := 0                    ## chargeur de rechange plein (0 ou capacité)
var _zone: Area3D


func _init() -> void:
	name = "ArmeTombee"
	collision_layer = 0
	collision_mask = 1
	mass = 0.9
	continuous_cd = true
	var pm := PhysicsMaterial.new()
	pm.friction = 0.8
	pm.bounce = 0.1
	physics_material_override = pm
	_zone = Area3D.new()
	_zone.name = "ZoneRamassage"
	_zone.collision_layer = COUCHE_INTERACTIF
	_zone.collision_mask = 0
	_zone.monitoring = false
	var cs := CollisionShape3D.new()
	var s := SphereShape3D.new()
	s.radius = 0.35
	cs.shape = s
	_zone.add_child(cs)
	add_child(_zone)


func a_des_munitions() -> bool:
	return cartouches > 0 or rechange > 0


func texte_aide() -> String:
	return tr("AIDE_ARME_GARDE") % (cartouches + rechange)


func interagir(joueur: Node) -> void:
	if not a_des_munitions() or not joueur.has_method("ramasser_chargeur"):
		return
	if cartouches > 0:
		joueur.ramasser_chargeur(cartouches)
	if rechange > 0:
		joueur.ramasser_chargeur(rechange)
	cartouches = 0
	rechange = 0
	# vide : l'arme reste au sol mais n'est plus proposée
	_zone.queue_free()
