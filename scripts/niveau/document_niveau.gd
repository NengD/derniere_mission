class_name DocumentNiveau
extends StaticBody3D
## Document à ramasser (F) : bordereau, téléphone, lettre… Compté par Jeu.document_trouve, puis lu à
## l'écran (relisible avec Tab). Couche 5 (interactifs). Un modèle (gltf/glb) ou un maillage simple.

signal ramasse(doc: DocumentNiveau)

@export var id := "doc"
@export var cle_titre := ""
@export var cle_texte := ""
@export var cache := false
## "bordereau" (porte-bloc Poly Haven) ou "telephone" (pavé avec écran allumé)
@export var forme := "bordereau"

var trouve := false
var _ecran: StandardMaterial3D


func _ready() -> void:
	collision_layer = 16
	collision_mask = 0
	add_to_group("documents")
	var taille := Vector3(0.24, 0.03, 0.32)
	if forme == "telephone":
		taille = Vector3(0.075, 0.012, 0.155)
		var corps := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.072, 0.009, 0.152)
		corps.mesh = bm
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.02, 0.02, 0.022)
		m.roughness = 0.25
		corps.material_override = m
		corps.position.y = 0.0045
		add_child(corps)
		var ecran := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(0.064, 0.136)
		ecran.mesh = pm
		_ecran = StandardMaterial3D.new()
		_ecran.albedo_color = Color(0.05, 0.08, 0.1)
		_ecran.emission_enabled = true
		_ecran.emission = Color(0.55, 0.75, 1.0)
		_ecran.emission_energy_multiplier = 1.6
		_ecran.roughness = 0.1
		ecran.material_override = _ecran
		ecran.position.y = 0.0095
		add_child(ecran)
		# lueur de l'écran (notification reçue) : guide l'œil dans le noir
		var l := OmniLight3D.new()
		l.light_color = Color(0.55, 0.75, 1.0)
		l.light_energy = 0.25
		l.omni_range = 0.9
		l.position.y = 0.08
		l.light_volumetric_fog_energy = 0.0
		add_child(l)
	else:
		var n: Node3D = (load("res://assets/decor/models/clipboard/clipboard.gltf") as PackedScene).instantiate()
		add_child(n)
		var boite := AABB()
		var premier := true
		for mi in n.find_children("*", "MeshInstance3D", true, false):
			var b: AABB = (mi as MeshInstance3D).transform * (mi as MeshInstance3D).get_aabb()
			boite = b if premier else boite.merge(b)
			premier = false
		if not premier:
			taille = boite.size.max(Vector3(0.05, 0.03, 0.05))
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = taille + Vector3(0.08, 0.06, 0.08)
	cs.shape = sh
	cs.position.y = taille.y / 2.0
	add_child(cs)


func texte_aide() -> String:
	return "" if trouve else tr("AIDE_TELEPHONE" if forme == "telephone" else "AIDE_DOCUMENT")


func interagir(_joueur: Node) -> void:
	if trouve:
		return
	trouve = true
	visible = false
	collision_layer = 0
	if has_node("/root/Jeu"):
		get_node("/root/Jeu").document_trouve(id, cache)
	ramasse.emit(self)


func reinitialiser(deja_trouve: bool) -> void:
	trouve = deja_trouve
	visible = not deja_trouve
	collision_layer = 0 if deja_trouve else 16
