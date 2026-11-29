class_name FantomeIa
extends CharacterBody3D
## « Joueur fantôme » de l'arène d'IA : même interface que le joueur pour les gardes (groupe « joueur »,
## signal tir_bruit, recevoir_tir, accroupi_t, est_mort), piloté par script, sans lire les entrées.

signal tir_bruit(position: Vector3, portee: float)
signal a_tire(depart: Vector3, arrivee: Vector3, couleur: Color)

const VITESSE := 2.6
var accroupi_t := 0.0
var est_mort := false
var touches := 0
var cible := Vector3.INF
var _mat: StandardMaterial3D
var _rouge := 0.0


func _ready() -> void:
	add_to_group("joueur")
	collision_layer = 2
	collision_mask = 1
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.8
	cs.shape = cap
	cs.position.y = 0.9
	add_child(cs)
	var mi := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = 0.3
	cm.height = 1.8
	mi.mesh = cm
	mi.position.y = 0.9
	_mat = StandardMaterial3D.new()
	_mat.albedo_color = Color(0.25, 0.5, 1.0)
	_mat.emission_enabled = true
	_mat.emission = Color(0.1, 0.25, 0.6)
	mi.material_override = _mat
	add_child(mi)


func aller(p: Vector3) -> void:
	cible = p


func _physics_process(delta: float) -> void:
	var v := Vector3.ZERO
	if cible != Vector3.INF:
		var d := cible - global_position
		d.y = 0.0
		if d.length() > 0.1:
			v = d.normalized() * min(VITESSE, d.length() / delta)
	velocity = Vector3(v.x, -1.0, v.z)
	move_and_slide()
	_rouge = max(0.0, _rouge - delta * 4.0)
	_mat.albedo_color = Color(0.25, 0.5, 1.0).lerp(Color(1, 0.1, 0.1), _rouge)


## Tire sur un garde : os donné = touché à cet os ; os vide = balle ratée (passe à côté).
func tirer_sur(g: CorpsGarde, os: String) -> void:
	if g == null:
		return
	var depart := global_position + Vector3.UP * 1.45
	var vise := g.global_position + Vector3.UP * 1.1
	if os.begins_with("thigh") or os.begins_with("calf"):
		vise = g.global_position + Vector3.UP * 0.6 + g.global_basis.x * 0.1
	elif os == "":
		vise += g.global_basis.x * 0.9 + Vector3.UP * 0.4
	var dir := (vise - depart).normalized()
	tir_bruit.emit(global_position, 45.0)
	if os != "":
		g.recevoir_tir(55.0, os, vise, -dir, dir, self)
	a_tire.emit(depart, vise if os != "" else depart + dir * 25.0, Color(0.4, 0.7, 1.0))
	if has_node("/root/Audio"):
		get_node("/root/Audio").son_3d(load("res://assets/sons/tir_pistolet_1.wav"), depart, get_parent(), -2.0)


func recevoir_tir(_degats: float, _os, _point: Vector3, _n: Vector3, _dir: Vector3, _tireur: Node) -> void:
	touches += 1
	_rouge = 1.0
	print_verbose("fantôme touché ", touches)
