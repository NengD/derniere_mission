class_name Otage
extends Node3D
## Otage civil (jamais gore) : agenouillé, poignets liés ; F pour le libérer, il se relève puis s'enfuit
## par le chemin `fuite`. Un tir sur lui le tue (sans sang ni ragdoll) et fait échouer le niveau.
## Interface : interagir(joueur), texte_aide(), recevoir_tir(...) ; signaux libere(otage), tue(otage) ;
## reinitialiser(deja_libere) au rechargement d'un point de contrôle.

signal libere(otage: Otage)
signal tue(otage: Otage)

const COUCHE_HITBOX := 8
const COUCHE_INTERACTIF := 16

@export var id := "otage_1"
## modèle MPFB des gardes, sans masque ni arme (le manutentionnaire : garde 3, 48 ans, chemise)
@export var variante := "garde_3"
@export var retirer := PackedStringArray(["Cache_cou"])
@export var teinte_chemise := Color(0.95, 0.55, 0.2)
## points (monde) par lesquels il s'enfuit une fois libéré, puis disparaît
var fuite: Array[Vector3] = []

var est_libere := false
var est_mort := false
var modele: Node3D
var anim: AnimationPlayer
var _zone: Area3D
var _liens: Array[Node3D] = []
var _depart := Transform3D.IDENTITY
var _tw: Tween


func _ready() -> void:
	_depart = global_transform
	var scene := load("res://assets/characters/gardes/%s.glb" % variante) as PackedScene
	if scene == null:
		push_error("Otage : modèle introuvable " + variante)
		return
	modele = scene.instantiate()
	modele.name = "Modele"
	add_child(modele)
	for mi in modele.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if String(m.name) in retirer:
			m.visible = false
		elif String(m.name).contains("shirt"):
			# chemise passée à l'orange délavé des manutentionnaires
			for s in m.mesh.get_surface_count():
				var mat := m.mesh.surface_get_material(s)
				if mat is BaseMaterial3D:
					var c := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
					c.albedo_color = c.albedo_color * teinte_chemise
					m.set_surface_override_material(s, c)
	anim = modele.find_children("*", "AnimationPlayer", true, false)[0]
	for n in ["Crouch_Idle", "Idle", "Cmu_Marche", "Cmu_Course"]:
		if anim.has_animation(n):
			anim.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	var sk: Skeleton3D = modele.find_children("*", "Skeleton3D", true, false)[0]
	var fc := FingerCurl.new()
	fc.axis = Vector3(0, 0, 1)
	fc.sides = PackedStringArray(["r", "l"])
	sk.add_child(fc)
	# liens de serrage aux poignets (deux colliers noirs)
	for cote in ["l", "r"]:
		var ba := BoneAttachment3D.new()
		ba.bone_name = "hand_" + cote
		sk.add_child(ba)
		var mi := MeshInstance3D.new()
		var tore := TorusMesh.new()
		tore.inner_radius = 0.035
		tore.outer_radius = 0.045
		mi.mesh = tore
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.03, 0.03, 0.03)
		mat.roughness = 0.5
		mi.material_override = mat
		mi.rotation_degrees = Vector3(0, 0, 90)
		mi.position = Vector3(0, -0.02, 0)
		ba.add_child(mi)
		_liens.append(ba)
	# zone de tir (couche 4 : hitboxes) et d'interaction (couche 5)
	_zone = Area3D.new()
	_zone.name = "Zone"
	_zone.collision_layer = COUCHE_HITBOX | COUCHE_INTERACTIF
	_zone.collision_mask = 0
	_zone.monitoring = false
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.25
	cs.shape = cap
	cs.position = Vector3(0, 0.62, 0)
	_zone.add_child(cs)
	add_child(_zone)
	_poser_agenouille()


func _poser_agenouille() -> void:
	anim.play("Crouch_Idle", 0.0)
	anim.speed_scale = 0.6
	(_zone.get_child(0) as CollisionShape3D).position.y = 0.62
	((_zone.get_child(0) as CollisionShape3D).shape as CapsuleShape3D).height = 1.25


func texte_aide() -> String:
	return "" if est_libere or est_mort else tr("AIDE_LIBERER")


func interagir(_joueur: Node) -> void:
	if est_libere or est_mort:
		return
	est_libere = true
	_zone.collision_layer = COUCHE_HITBOX
	for l in _liens:
		l.visible = false
	anim.speed_scale = 1.0
	anim.play("Idle", 0.5)
	((_zone.get_child(0) as CollisionShape3D).shape as CapsuleShape3D).height = 1.75
	(_zone.get_child(0) as CollisionShape3D).position.y = 0.88
	libere.emit(self)
	_fuir()


## Il se relève, attend une seconde, puis part en courant par le chemin de fuite.
func _fuir() -> void:
	if _tw:
		_tw.kill()
	_tw = create_tween()
	_tw.tween_interval(1.4)
	var prec := global_position
	for p in fuite:
		var d := prec.distance_to(p)
		var cible := p
		_tw.tween_callback(func() -> void:
			if est_mort:
				return
			anim.play("Cmu_Course", 0.3)
			var dir := cible - global_position
			dir.y = 0
			if dir.length() > 0.05:
				look_at(global_position - dir, Vector3.UP))   # le modèle regarde +Z
		_tw.tween_property(self, "global_position", p, d / 3.0)
		prec = p
	_tw.tween_callback(func() -> void:
		if not est_mort:
			visible = false
			_zone.collision_layer = 0)


func recevoir_tir(_degats: float, _os, _point: Vector3, _normale: Vector3, _direction: Vector3, tireur: Node) -> void:
	if est_mort:
		return
	est_mort = true
	if _tw:
		_tw.kill()
	_zone.collision_layer = 0
	# chute simple, sans sang ni démembrement (les civils ne sont jamais un spectacle)
	anim.speed_scale = 1.0
	anim.play("Death01", 0.15)
	if tireur != null and tireur.is_in_group("joueur"):
		tue.emit(self)


## Rechargement d'un point de contrôle : à nouveau ligoté à sa place, ou déjà parti.
func reinitialiser(deja_libere: bool) -> void:
	if _tw:
		_tw.kill()
	est_mort = false
	est_libere = deja_libere
	global_transform = _depart
	visible = not deja_libere
	_zone.collision_layer = 0 if deja_libere else (COUCHE_HITBOX | COUCHE_INTERACTIF)
	for l in _liens:
		l.visible = true
	if not deja_libere:
		_poser_agenouille()
