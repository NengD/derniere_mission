class_name PoseTirSol
extends SkeletonModifier3D
## Posture du garde blessé à la jambe qui continue de tirer : assis au sol, jambes devant (genou droit
## relevé), buste penché en arrière appuyé sur la main gauche, bras droit tendu vers la cible, arme
## dans l'axe (la bouche du canon, la flamme et la balle partent donc vers la cible).
## Pose décrite par des DIRECTIONS d'os (espace du squelette, le modèle regarde +Z, sa gauche est +X) :
## indépendante des axes locaux des os. Mélangée par-dessus l'animation (pose de chute figée) avec
## `poids` (0 → 1 en se redressant).
##   pose.poids_cible = 1.0 ; pose.cible = point visé (monde) ; pose.visee = 0 (arme basse) .. 1 (visée)

## mélange courant / visé (le garde se redresse en ~0,8 s)
var poids := 0.0
var poids_cible := 0.0
var visee := 0.0
var visee_cible := 0.0
var cible := Vector3.INF
## transform du pistolet relatif à la main (BoneAttachment3D) ; IDENTITY = pas d'arme
var arme_dans_main := Transform3D.IDENTITY
var a_une_arme := false

const HAUTEUR_BASSIN := 0.15
const PENCHE := 24.0              # degrés : buste penché en arrière
## directions (espace squelette) : os → direction vers son enfant
const DIRECTIONS := {
	"thigh_l": Vector3(0.18, -0.04, 1.0), "calf_l": Vector3(0.08, -0.1, 1.0), "foot_l": Vector3(0.05, 0.9, 0.45),
	"thigh_r": Vector3(-0.12, 0.55, 1.0), "calf_r": Vector3(-0.05, -0.95, 0.55), "foot_r": Vector3(-0.05, 0.35, 0.95),
	"upperarm_l": Vector3(0.45, -0.7, -0.55), "lowerarm_l": Vector3(0.12, -0.95, -0.05),
}
const ENFANTS := {
	"pelvis": "spine_01", "spine_01": "spine_02", "spine_02": "spine_03", "spine_03": "neck_01", "neck_01": "Head",
	"thigh_l": "calf_l", "calf_l": "foot_l", "foot_l": "ball_l", "thigh_r": "calf_r", "calf_r": "foot_r", "foot_r": "ball_r",
	"upperarm_l": "lowerarm_l", "lowerarm_l": "hand_l", "upperarm_r": "lowerarm_r", "lowerarm_r": "hand_r",
}
const ORDRE := ["pelvis", "spine_01", "spine_02", "spine_03", "clavicle_l", "clavicle_r", "neck_01", "Head",
		"thigh_l", "calf_l", "foot_l", "thigh_r", "calf_r", "foot_r", "upperarm_l", "lowerarm_l", "hand_l",
		"upperarm_r", "lowerarm_r", "hand_r"]

var _idx := {}


func _process(delta: float) -> void:
	poids = move_toward(poids, poids_cible, delta * 1.25)
	visee = move_toward(visee, visee_cible, delta * 1.6)


func _os(sk: Skeleton3D, nom: String) -> int:
	if not _idx.has(nom):
		_idx[nom] = sk.find_bone(nom)
	return _idx[nom]


## Rotation locale qui amène l'os `i` (dont l'enfant est `j`) à pointer vers `dir` (espace squelette).
func _rot_vers(sk: Skeleton3D, i: int, j: int, dir: Vector3) -> Quaternion:
	var parent := sk.get_bone_parent(i)
	var gp := sk.get_bone_global_pose(parent).basis.orthonormalized() if parent >= 0 else Basis.IDENTITY
	var local := sk.get_bone_pose_rotation(i)
	var gb := gp * Basis(local)
	var d := (gb * sk.get_bone_rest(j).origin).normalized()
	var voulu := dir.normalized()
	if d.length() < 0.5 or d.dot(voulu) > 0.99999:
		return local
	var axe := d.cross(voulu)
	if axe.length() < 1e-5:
		return local
	var q := Quaternion(axe.normalized(), d.angle_to(voulu))
	return (gp.inverse() * Basis(q) * gb).get_rotation_quaternion()


func _poser(sk: Skeleton3D, nom: String, q: Quaternion) -> void:
	var i := _os(sk, nom)
	if i < 0:
		return
	sk.set_bone_pose_rotation(i, sk.get_bone_pose_rotation(i).slerp(q, poids))


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null or poids <= 0.001:
		return
	var vers_sk := sk.global_transform.affine_inverse()
	var penche := deg_to_rad(PENCHE)
	var haut := Vector3(0.0, cos(penche), -sin(penche))
	# bassin : posé au sol, basculé en arrière
	var ip := _os(sk, "pelvis")
	if ip < 0:
		return
	var pos := sk.get_bone_pose_position(ip)
	var cible_pos := Vector3(0.0, HAUTEUR_BASSIN, -0.05)
	var parent_p := sk.get_bone_parent(ip)
	if parent_p >= 0:
		cible_pos = sk.get_bone_global_pose(parent_p).affine_inverse() * cible_pos
	sk.set_bone_pose_position(ip, pos.lerp(cible_pos, poids))
	var rest_p := sk.get_bone_rest(ip).basis.get_rotation_quaternion()
	_poser(sk, "pelvis", Quaternion(Vector3.RIGHT, -penche * 0.7) * rest_p)
	# cible en espace squelette (par défaut droit devant à hauteur de poitrine)
	var c := Vector3(0.0, 1.3, 6.0)
	if cible != Vector3.INF:
		c = vers_sk * cible
	for nom in ["spine_01", "spine_02", "spine_03"]:
		_poser(sk, nom, _rot_vers(sk, _os(sk, nom), _os(sk, ENFANTS[nom]), haut))
	for nom in ["clavicle_l", "clavicle_r"]:
		var i := _os(sk, nom)
		if i >= 0:
			_poser(sk, nom, sk.get_bone_rest(i).basis.get_rotation_quaternion())
	# cou et tête : regardent la cible
	var i_tete := _os(sk, "Head")
	if i_tete >= 0:
		var cou := sk.get_bone_global_pose(_os(sk, "neck_01")).origin
		var regard := (c - cou).normalized().lerp(haut, 0.35).normalized()
		_poser(sk, "neck_01", _rot_vers(sk, _os(sk, "neck_01"), i_tete, regard))
		_poser(sk, "Head", sk.get_bone_rest(i_tete).basis.get_rotation_quaternion())
	for nom in DIRECTIONS:
		_poser(sk, nom, _rot_vers(sk, _os(sk, nom), _os(sk, ENFANTS[nom]), DIRECTIONS[nom]))
	var ihl := _os(sk, "hand_l")
	if ihl >= 0:
		_poser(sk, "hand_l", sk.get_bone_rest(ihl).basis.get_rotation_quaternion())
	# bras droit : de l'épaule vers la cible (arme basse vers le sol devant tant qu'il ne vise pas)
	var iu := _os(sk, "upperarm_r")
	if iu < 0:
		return
	var epaule := sk.get_bone_global_pose(iu).origin
	var vers_cible := (c - epaule).normalized()
	var bas := Vector3(-0.15, -0.55, 1.0).normalized()
	var dir_bras := bas.slerp(vers_cible, visee) if vers_cible.dot(bas) > -0.9 else vers_cible
	# coude à peine fléchi : avant-bras dans l'axe, bras un peu plus bas
	_poser(sk, "upperarm_r", _rot_vers(sk, iu, _os(sk, "lowerarm_r"), (dir_bras + Vector3.DOWN * 0.08).normalized()))
	_poser(sk, "lowerarm_r", _rot_vers(sk, _os(sk, "lowerarm_r"), _os(sk, "hand_r"), dir_bras))
	# main : l'arme pointe sur la cible, à plat (dessus de la glissière vers le haut)
	var ih := _os(sk, "hand_r")
	if ih < 0 or not a_une_arme:
		return
	var main := sk.get_bone_global_pose(ih)
	var bouche := main * arme_dans_main
	var dir_arme := (c - bouche.origin).normalized().slerp(dir_bras, 1.0 - visee)
	var haut_arme := (Vector3.UP - dir_arme * dir_arme.dot(Vector3.UP)).normalized()
	if haut_arme.length() < 0.1:
		haut_arme = Vector3.BACK
	var b_arme := Basis.looking_at(dir_arme, haut_arme)
	var b_main := b_arme * arme_dans_main.basis.orthonormalized().inverse()
	var gp := sk.get_bone_global_pose(sk.get_bone_parent(ih)).basis.orthonormalized()
	_poser(sk, "hand_r", (gp.inverse() * b_main).get_rotation_quaternion())
