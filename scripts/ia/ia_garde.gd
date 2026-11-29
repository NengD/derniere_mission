class_name IaGarde
extends Node
## IA d'un garde du cartel, en arbre de comportement (BT), enfant d'un CorpsGarde.
##
## ---------------------------------------------------------------- interface avec le niveau
##   var g := CorpsGarde.new(); g.variante = "garde_2"; g.animation = "Cmu_Attente"
##   niveau.add_child(g); g.global_position = marqueur.global_position; g.rotation.y = marqueur.rotation.y
##   var ia := IaGarde.equiper(g, marqueur.get_meta("patrouille", []))   # Array de Vector3 (monde)
##   (equiper peut aussi être appelé AVANT add_child : l'IA attend que le corps soit prêt.)
## Marqueurs du niveau : Marker3D du groupe « spawn_garde » (métas « variante », « animation »,
## « patrouille » = Array de Vector3, vide ou absente = garde posté, regard = rotation du marqueur) ;
## Marker3D du groupe « couvert » : points de couvert (sinon cherchés par rayons autour du garde).
## Navigation : NavigationRegion3D cuit par le niveau (sinon déplacement en ligne droite).
## Cible : le nœud du groupe « joueur » (signal tir_bruit(position, portee), recevoir_tir(...)).
## Otages et civils : groupes « otages » / « civils » (corps sur la couche 3 = valeur 4, ou hitboxes
## couche 4 = valeur 8), jamais visés : le tir est annulé s'ils sont dans l'axe.
## Bruits du niveau (impacts, objet qui tombe…) : IaGarde.bruit(get_tree(), position, portee, force).
## Signaux : phase_changee(ancienne, nouvelle) (EtatGarde.Phase), a_tire(depart, arrivee).
## Difficulté : constantes ci-dessous et dans EtatGarde (réaction, dispersion, portée de vue).
##
## Couches : monde 1, joueur 2, corps ennemis 3 (valeur 4), hitboxes 4 (valeur 8).

signal phase_changee(ancienne: int, nouvelle: int)
signal a_tire(depart: Vector3, arrivee: Vector3)

const COUCHE_MONDE := 1
const COUCHE_JOUEUR := 2
const COUCHE_CORPS := 4
const COUCHE_HITBOX := 8
const DEGATS := 35.0
const CHARGEUR := 15
const T_RECHARGE := 2.2
const CADENCE := 0.24              # s entre deux balles d'une rafale
const RAFALE_MIN := 2
const RAFALE_MAX := 3
const PAUSE_RAFALE := Vector2(0.55, 1.1)
const PORTEE_TIR := 60.0
const PORTEE_BRUIT_TIR := 40.0
const RAYON_COMM := 18.0           # m : les gardes proches se préviennent
const PERIODE_PERCEPTION := 0.1
const RAYON_COUVERT := 10.0
const V_COURSE := 3.0
const V_MARCHE := 1.23
const V_PRUDENT := 0.95
const V_RAMPER := 0.35
const ARRIVEE := 0.45

static var _couverts_pris := {}    # Vector3i → IaGarde
static var _lumieres: Array = []
static var _t_lumieres := -10000
static var _douilles: Array = []
static var _mesh_douille: CylinderMesh
static var _forme_douille: CylinderShape3D
static var _mats_flash: Array = []

@export var patrouille: Array[Vector3] = []
## affiche le chemin de l'arbre dans `chemin` (mise au point)
var chemin := ""
var corps: CorpsGarde
var etat := EtatGarde.new()
var agent: NavigationAgent3D
var cible: Node3D
var munitions := CHARGEUR
var tirs := 0
var arbre: BT.Noeud
var bb := {}

var _pret := false
var _rng := RandomNumberGenerator.new()
var _t_perception := 0.0
var _phase_prec := -1
var _poste_pos := Vector3.ZERO
var _poste_rot := 0.0
var _i_patrouille := 0
var _attente := 0.0
var _t_anim_poste := 0.0
var _anim_poste := "Cmu_Attente"
var _t_reaction := 0.0
var _t_visee := 0.0
var _voyait := false
var _t_perdu := 0.0
var _rafale := 0
var _t_tir := 0.0
var _rech_t := -1.0
var _rech_sons := []
var _t_sonne := 0.0
var _couvert := Vector3.INF        # point de couvert choisi
var _au_couvert := false
var _cache_t := 0.0                # > 0 : accroupi derrière le couvert
var _sorti_t := 0.0                # temps passé debout à découvert depuis le couvert
var _t_cherche_couvert := 0.0
var _t_comm := 0.0
var _fouille_points: Array = []
var _fouille_arrive := false
var _fouille_t := 0.0
var _couvert_sol := Vector3.INF
var _sol_cherche := false
var _t_ramper := 0.0
var _flash: OmniLight3D
var _flamme: MeshInstance3D
var _flash_images := 0


## Raccourci pour le niveau : ajoute l'IA au garde et lui donne sa patrouille (vide = posté).
static func equiper(garde: CorpsGarde, ronde: Array = []) -> IaGarde:
	var ia := IaGarde.new()
	ia.name = "Ia"
	for p in ronde:
		if p is Vector3:
			ia.patrouille.append(p)
	garde.add_child(ia)
	return ia


## Un bruit du monde (impact, chute, objet) : prévient les gardes à portée. `force` comme EtatGarde.entendre.
static func bruit(arbre_scene: SceneTree, pos: Vector3, portee: float, force: float, source: Node = null) -> void:
	if arbre_scene == null:
		return
	for n in arbre_scene.get_nodes_in_group("ia_gardes"):
		var ia := n as IaGarde
		if ia == null or ia == source or not ia._pret or not ia.corps.vivant:
			continue
		if ia.corps.global_position.distance_to(pos) <= portee:
			ia.etat.entendre(pos, force)


func _ready() -> void:
	add_to_group("ia_gardes")
	corps = get_parent() as CorpsGarde
	if corps == null:
		push_error("IaGarde doit être enfant d'un CorpsGarde")
		return
	_rng.seed = hash(corps.name) ^ int(Time.get_ticks_usec())
	if not corps.is_node_ready():
		await corps.ready
	if corps.modele == null:
		return
	_poste_pos = corps.global_position
	_poste_rot = corps.rotation.y
	_t_perception = _rng.randf() * PERIODE_PERCEPTION   # perceptions décalées d'un garde à l'autre
	_t_anim_poste = _rng.randf_range(3.0, 8.0)
	agent = NavigationAgent3D.new()
	agent.name = "Navigation"
	agent.radius = 0.35
	agent.height = 1.75
	agent.path_desired_distance = 0.5
	agent.target_desired_distance = ARRIVEE
	agent.avoidance_enabled = false
	corps.add_child(agent)
	corps.touche.connect(_sur_touche)
	corps.mort.connect(_sur_mort)
	if not patrouille.is_empty():
		corps.jouer("Cmu_Marche_Lente")
	elif corps.animation == "Pistol_Idle":
		corps.jouer("Cmu_Attente")
	arbre = _construire_arbre()
	_prechauffer()
	_pret = true


## Effets du tir affichés une fois sous le sol (compilation des matériaux avant le premier vrai tir).
func _prechauffer() -> void:
	_preparer_fx()
	var sous := corps.global_position + Vector3.DOWN * 30.0
	_flash.global_position = sous
	_flamme.global_position = sous
	_flash.visible = true
	_flamme.material_override = _mats_flash[0]
	_flamme.visible = true
	_flash_images = 3
	_douille(Transform3D(Basis(), sous))
	for n in ["tir_garde_1", "tir_garde_2", "tir_garde_loin_1", "tir_garde_loin_2", "impact_beton_1", "impact_beton_2", "impact_beton_3", "chargeur_sortie", "chargeur_entree", "culasse"]:
		_flux(n)


# ---------------------------------------------------------------- arbre

func _construire_arbre() -> BT.Noeud:
	return BT.sel("racine", [
		BT.garde("hors_jeu", [BT.si("mort", func(_b): return not corps.vivant), BT.fais("rien", func(_b, _d): return BT.Etat.EN_COURS)]),
		BT.garde("sonne", [BT.si("vient_d_etre_touche", func(_b): return _t_sonne > 0.0 and not corps.a_terre), BT.fais("encaisser", _a_encaisser)]),
		BT.garde("au_sol", [BT.si("a_terre", func(_b): return corps.a_terre), BT.sel("sol", [
			BT.garde("recharge_sol", [BT.si("vide", _c_doit_recharger), BT.fais("recharger", _a_recharger)]),
			BT.garde("tir_sol", [BT.si("voit", _c_peut_tirer), BT.fais("tirer", _a_tirer)]),
			BT.garde("se_retourner", [BT.si("dos_a_la_menace", _c_dos_menace), BT.fais("se_retourner", _a_guetter_sol)]),
			BT.garde("ramper", [BT.si("couvert_proche", _c_couvert_sol), BT.fais("ramper", _a_ramper)]),
			BT.fais("guetter_sol", _a_guetter_sol)])]),
		BT.garde("recharge", [BT.si("vide", _c_doit_recharger), BT.fais("recharger", _a_recharger)]),
		BT.garde("combat", [BT.si("en_combat", func(_b): return etat.phase == EtatGarde.Phase.COMBAT), BT.sel("tactique", [
			BT.garde("couvrir", [BT.si("doit_se_couvrir", _c_doit_se_couvrir), BT.fais("aller_couvert", _a_aller_couvert)]),
			BT.garde("feu", [BT.si("voit", _c_peut_tirer), BT.fais("tirer", _a_tirer)]),
			BT.garde("a_couvert", [BT.si("au_couvert", func(_b): return _au_couvert), BT.fais("se_cacher", _a_cacher)]),
			BT.fais("approcher", _a_approcher)])]),
		BT.garde("alerte", [BT.si("alerte", func(_b): return etat.phase == EtatGarde.Phase.ALERTE), BT.fais("se_tourner", _a_alerte)]),
		BT.garde("recherche", [BT.si("recherche", func(_b): return etat.phase == EtatGarde.Phase.RECHERCHE), BT.fais("fouiller", _a_fouiller, _fin_fouille)]),
		BT.garde("suspicion", [BT.si("suspicion", func(_b): return etat.phase == EtatGarde.Phase.SUSPICION), BT.fais("observer", _a_observer)]),
		BT.garde("retour", [BT.si("retour", func(_b): return etat.phase == EtatGarde.Phase.RETOUR), BT.fais("rentrer", _a_rentrer)]),
		BT.garde("ronde", [BT.si("a_patrouille", func(_b): return not patrouille.is_empty()), BT.fais("patrouiller", _a_patrouiller)]),
		BT.fais("poste", _a_poste),
	])


func _physics_process(delta: float) -> void:
	if not _pret or not is_instance_valid(corps):
		return
	if _flash_images > 0 and _flash != null:
		_flash_images -= 1
		if _flash_images == 0:
			_flash.visible = false
			_flamme.visible = false
	if not corps.vivant:
		return
	_t_sonne = max(0.0, _t_sonne - delta)
	_t_tir = max(0.0, _t_tir - delta)
	_t_comm = max(0.0, _t_comm - delta)
	_t_cherche_couvert = max(0.0, _t_cherche_couvert - delta)
	_t_perception -= delta
	if _t_perception <= 0.0:
		_percevoir(PERIODE_PERCEPTION - _t_perception)
		_t_perception += PERIODE_PERCEPTION
	if _rech_t >= 0.0:
		_avancer_recharge(delta)
	if etat.voit:
		_t_visee += delta
	arbre.tick(bb, delta)
	var racine: String = bb.get("_chemin_racine", "")
	chemin = racine + ("/" + str(bb.get("_chemin_tactique", "")) if racine == "combat" else "/" + str(bb.get("_chemin_sol", "")) if racine == "au_sol" else "")
	if etat.phase != _phase_prec:
		var ancienne := _phase_prec
		_phase_prec = etat.phase
		_sur_changement_phase(ancienne, etat.phase)
		phase_changee.emit(ancienne, etat.phase)


func _sur_changement_phase(ancienne: int, nouvelle: int) -> void:
	if nouvelle == EtatGarde.Phase.COMBAT:
		# alerte des voisins (pas de voix inventée : le cri reste silencieux pour l'instant)
		if ancienne != EtatGarde.Phase.COMBAT:
			_prevenir_voisins()
		_t_reaction = EtatGarde.temps_reaction(_rng.randf(), etat.surpris)
		_t_visee = 0.0
		_t_cherche_couvert = 0.0
	elif nouvelle == EtatGarde.Phase.RECHERCHE:
		_fouille_points.clear()
		_fouille_arrive = false
		_fouille_t = 0.0
		_liberer_couvert()
	elif nouvelle == EtatGarde.Phase.RETOUR or nouvelle == EtatGarde.Phase.CALME:
		_liberer_couvert()


# ---------------------------------------------------------------- perception

func _trouver_cible() -> void:
	if cible != null and is_instance_valid(cible) and cible.is_inside_tree():
		return
	cible = get_tree().get_first_node_in_group("joueur") as Node3D
	if cible != null and cible.has_signal("tir_bruit") and not cible.is_connected("tir_bruit", _sur_tir_joueur):
		cible.connect("tir_bruit", _sur_tir_joueur)


## Point visé sur la cible : la poitrine (plus bas si elle est accroupie).
func point_cible() -> Vector3:
	var acc := float(cible.get("accroupi_t")) if cible.get("accroupi_t") != null else 0.0
	return cible.global_position + Vector3.UP * lerp(1.35, 0.85, acc)


func _cible_morte() -> bool:
	if cible == null or not is_instance_valid(cible):
		return true
	var m = cible.get("est_mort")
	return m != null and bool(m)


func _percevoir(dt: float) -> void:
	_trouver_cible()
	var gain := 0.0
	var pos := Vector3.ZERO
	if cible != null and not _cible_morte():
		pos = cible.global_position
		var yeux := corps.yeux()
		var vise := point_cible()
		var dist := yeux.distance_to(vise)
		var vit := 0.0
		if cible is CharacterBody3D:
			vit = Vector2((cible as CharacterBody3D).velocity.x, (cible as CharacterBody3D).velocity.z).length()
		var accroupi := cible.get("accroupi_t") != null and float(cible.get("accroupi_t")) > 0.5
		var portee := EtatGarde.portee_vue(_lumiere(vise), accroupi, vit, etat.vigilance > 0.0 or etat.en_alerte())
		var cone := EtatGarde.dans_cone(yeux, corps.avant(), vise, EtatGarde.ANGLE_VUE * (1.4 if etat.en_alerte() else 1.0))
		if dist < portee or dist < EtatGarde.PORTEE_PROCHE:
			if cone or dist < EtatGarde.PORTEE_PROCHE:
				var vue := _ligne_libre(yeux, vise) or _ligne_libre(yeux, vise + Vector3.UP * 0.3)
				gain = EtatGarde.gain_vue(dist, portee, cone, vue)
		# ouïe : pas qui courent (14 m), pas qui marchent tout près (4 m)
		if gain <= 0.0 and not etat.en_alerte() and corps.global_position.distance_to(pos) < (14.0 if vit > 3.5 else 4.0 if vit > 1.5 and not accroupi else 0.0):
			etat.entendre(pos, 0.5 if vit > 3.5 else 0.3)
	var voyait := etat.voit
	etat.percevoir(dt, gain, pos)
	if etat.voit and not voyait:
		# la cible réapparaît : nouveau temps de réaction ; la visée repart de zéro si elle était perdue longtemps
		_t_reaction = max(_t_reaction, EtatGarde.temps_reaction(_rng.randf(), false) * (0.6 if _t_perdu < 1.5 else 1.0))
		if _t_perdu > 1.5:
			_t_visee = 0.0
		_t_perdu = 0.0
	elif not etat.voit:
		_t_perdu += dt
	if etat.voit and etat.phase == EtatGarde.Phase.COMBAT and _t_comm <= 0.0:
		_prevenir_voisins()


func _ligne_libre(a: Vector3, b: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(a, b, COUCHE_MONDE)
	return corps.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## Lumière (0..1) au point : ambiance de la scène (méta « lumiere_ambiante », 0,25 par défaut) + lampes.
func _lumiere(p: Vector3) -> float:
	var maintenant := Time.get_ticks_msec()
	if maintenant - _t_lumieres > 3000:
		_t_lumieres = maintenant
		_lumieres = get_tree().root.find_children("*", "Light3D", true, false)
	var scene := get_tree().current_scene
	var l := float(scene.get_meta("lumiere_ambiante", 0.25)) if scene != null else 0.25
	for n in _lumieres:
		var lum := n as Light3D
		if lum == null or not is_instance_valid(lum) or not lum.is_visible_in_tree() or not lum.is_inside_tree():
			continue
		if lum is DirectionalLight3D:
			l += 0.5 * lum.light_energy
		elif lum is OmniLight3D or lum is SpotLight3D:
			var portee := float(lum.get("omni_range") if lum is OmniLight3D else lum.get("spot_range"))
			var d := lum.global_position.distance_to(p)
			if d >= portee:
				continue
			if lum is SpotLight3D:
				var ang := rad_to_deg((-lum.global_basis.z).angle_to(p - lum.global_position))
				if ang > (lum as SpotLight3D).spot_angle:
					continue
			var k := 1.0 - d / portee
			l += lum.light_energy * k * k * 0.8
		if l >= 1.0:
			return 1.0
	return clamp(l, 0.0, 1.0)


func _sur_tir_joueur(pos: Vector3, portee: float) -> void:
	if _pret and corps.vivant and corps.global_position.distance_to(pos) <= portee:
		etat.entendre(pos, 1.0)


func _sur_touche(_g: CorpsGarde, _zone: int, _degats: float, reaction: int) -> void:
	if reaction != Degats.Reaction.CHUTE:
		_t_sonne = 0.4
	_trouver_cible()
	if cible != null:
		etat.touche(cible.global_position)
	if corps.a_terre:
		_liberer_couvert()
		_au_couvert = false
	_prevenir_voisins()


func _sur_mort(_g: CorpsGarde) -> void:
	_liberer_couvert()
	# la chute du corps s'entend tout près (les voisins viennent voir)
	IaGarde.bruit(get_tree(), corps.global_position, 12.0, 0.9, self)


## Prévient les gardes proches (portée de voix) de la position de la menace.
func _prevenir_voisins() -> void:
	_t_comm = 3.0
	if not etat.connait_pos:
		return
	var pos := etat.derniere_pos
	for n in get_tree().get_nodes_in_group("ia_gardes"):
		var ia := n as IaGarde
		if ia == null or ia == self or not ia._pret or not ia.corps.vivant:
			continue
		if ia.corps.global_position.distance_to(corps.global_position) <= RAYON_COMM:
			# un léger délai : le temps de crier et de comprendre
			get_tree().create_timer(_rng.randf_range(0.3, 0.8), false).timeout.connect(func() -> void:
				if is_instance_valid(ia) and ia._pret:
					ia.etat.alerter(pos))


# ---------------------------------------------------------------- conditions

func _c_peut_tirer(_b) -> bool:
	return etat.voit and cible != null and not _cible_morte() and _cache_t <= 0.0 and _rech_t < 0.0


func _c_doit_recharger(_b) -> bool:
	return _rech_t >= 0.0 or (munitions <= 0) or (munitions < 5 and not etat.voit and etat.phase != EtatGarde.Phase.CALME)


func _c_doit_se_couvrir(_b) -> bool:
	if _au_couvert:
		# couvert contourné par la cible : on en cherche un autre
		if cible != null and etat.voit and _cache_t <= 0.0 and _t_cherche_couvert <= 0.0 and _sorti_t > 0.2:
			var bas := _couvert + Vector3.UP * 0.8
			if _ligne_libre(bas, point_cible()):
				_au_couvert = false
				_liberer_couvert()
		if _au_couvert:
			return false
	if _couvert != Vector3.INF:
		return true
	if _t_cherche_couvert > 0.0:
		return false
	_t_cherche_couvert = 2.5
	_couvert = chercher_couvert(etat.derniere_pos)
	return _couvert != Vector3.INF


func _c_dos_menace(_b) -> bool:
	if not etat.connait_pos:
		return false
	var d := etat.derniere_pos - corps.global_position
	return rad_to_deg(absf(Vector2(corps.avant().x, corps.avant().z).angle_to(Vector2(d.x, d.z)))) > 25.0


func _c_couvert_sol(_b) -> bool:
	if not _sol_cherche:
		_sol_cherche = true
		var c := chercher_couvert(etat.derniere_pos if etat.connait_pos else corps.global_position + corps.avant() * 5.0, 3.5)
		_couvert_sol = c
	return _couvert_sol != Vector3.INF


# ---------------------------------------------------------------- actions

func _a_encaisser(_b, delta: float) -> int:
	corps.vitesse_marche = Vector3.ZERO
	if etat.connait_pos:
		corps.tourner_vers(etat.derniere_pos, delta, 200.0)
	return BT.Etat.EN_COURS


func _a_poste(_b, delta: float) -> int:
	if corps.global_position.distance_to(_poste_pos) > 0.8:
		_aller(_poste_pos, V_MARCHE, "Cmu_Marche", delta)
		return BT.Etat.EN_COURS
	corps.piloter(Vector3.ZERO, _anim_poste)
	var regard := _poste_pos + Vector3(sin(_poste_rot), 0, cos(_poste_rot)) * 4.0
	corps.tourner_vers(regard, delta, 90.0)
	_t_anim_poste -= delta
	if _t_anim_poste <= 0.0:
		_t_anim_poste = _rng.randf_range(5.0, 10.0)
		_anim_poste = "Cmu_Regard" if _anim_poste == "Cmu_Attente" else "Cmu_Attente"
	return BT.Etat.EN_COURS


func _a_patrouiller(_b, delta: float) -> int:
	var but: Vector3 = patrouille[_i_patrouille % patrouille.size()]
	if _attente > 0.0:
		_attente -= delta
		corps.piloter(Vector3.ZERO, "Cmu_Regard")
		if _attente <= 0.0:
			_i_patrouille = (_i_patrouille + 1) % patrouille.size()
		return BT.Etat.EN_COURS
	if _aller(but, V_PRUDENT, "Cmu_Marche_Lente", delta):
		_attente = _rng.randf_range(1.5, 3.5)
	return BT.Etat.EN_COURS


func _a_observer(_b, delta: float) -> int:
	# bruit ou silhouette : il s'arrête, regarde ; si ça persiste, il s'approche prudemment
	if etat.suspicion > 0.55 and etat.t_phase > 1.5 and corps.global_position.distance_to(etat.derniere_pos) > 3.0:
		_aller(etat.derniere_pos, V_PRUDENT, "Cmu_Marche_Prudente", delta)
	else:
		corps.piloter(Vector3.ZERO, "Pistolet_Attente_Vivante")
		corps.tourner_vers(etat.derniere_pos, delta, 160.0)
	return BT.Etat.EN_COURS


func _a_alerte(_b, delta: float) -> int:
	corps.piloter(Vector3.ZERO, "Visee_Vivante")
	corps.tourner_vers(etat.derniere_pos, delta, 300.0)
	return BT.Etat.EN_COURS


func _a_fouiller(_b, delta: float) -> int:
	_fouille_t += delta
	if not _fouille_arrive:
		if _aller(etat.derniere_pos, V_PRUDENT, "Visee_Marche", delta, Vector3.INF, 1.5) or _fouille_t > 20.0:
			_fouille_arrive = true
			_fouille_t = 0.0
			for i in 2:
				var a := _rng.randf() * TAU
				_fouille_points.append(etat.derniere_pos + Vector3(cos(a), 0, sin(a)) * _rng.randf_range(2.5, 5.0))
		return BT.Etat.EN_COURS
	if _fouille_t > EtatGarde.T_RECHERCHE:
		etat.fin_recherche()
		return BT.Etat.SUCCES
	if not _fouille_points.is_empty():
		if _aller(_fouille_points[0], V_PRUDENT, "Visee_Marche", delta) or _fouille_t > 4.0 * (3 - _fouille_points.size()):
			_fouille_points.pop_front()
	else:
		corps.piloter(Vector3.ZERO, "Cmu_Regard")
	return BT.Etat.EN_COURS


func _fin_fouille() -> void:
	pass


func _a_rentrer(_b, delta: float) -> int:
	var but := _poste_pos if patrouille.is_empty() else patrouille[_i_patrouille % patrouille.size()]
	if _aller(but, V_PRUDENT, "Cmu_Marche_Lente", delta):
		etat.arrive_au_poste()
	return BT.Etat.EN_COURS


func _a_aller_couvert(_b, delta: float) -> int:
	# course vers le couvert ; tir possible si la cible est en vue et le couvert encore loin
	if _aller(_couvert, V_COURSE, "Cmu_Course", delta, Vector3.INF, 0.35):
		_au_couvert = true
		_cache_t = _rng.randf_range(0.5, 1.0)
		return BT.Etat.SUCCES
	return BT.Etat.EN_COURS


func _a_cacher(_b, delta: float) -> int:
	corps.vitesse_marche = Vector3.ZERO
	corps.tourner_vers(etat.derniere_pos, delta, 200.0)
	if _cache_t > 0.0:
		_cache_t -= delta
		corps.piloter(Vector3.ZERO, "Crouch_Idle")
		_sorti_t = 0.0
		return BT.Etat.EN_COURS
	# se relève pour jeter un œil (s'il voit la cible, la branche « feu » prend la main)
	corps.piloter(Vector3.ZERO, "Visee_Vivante")
	_sorti_t += delta
	if _sorti_t > 1.4:
		_cache_t = _rng.randf_range(1.0, 2.2)
	return BT.Etat.EN_COURS


func _a_approcher(_b, delta: float) -> int:
	# ni couvert ni cible en vue : avance prudemment vers la dernière position connue
	if corps.global_position.distance_to(etat.derniere_pos) > 4.0:
		_aller(etat.derniere_pos, V_PRUDENT, "Visee_Marche", delta)
	else:
		corps.piloter(Vector3.ZERO, "Visee_Vivante")
		corps.tourner_vers(etat.derniere_pos, delta, 200.0)
	return BT.Etat.EN_COURS


func _a_tirer(_b, delta: float) -> int:
	var vise := point_cible()
	if not corps.a_terre:
		corps.piloter(Vector3.ZERO, "Visee_Vivante")
	var face := corps.tourner_vers(vise, delta, 260.0 if not corps.a_terre else 90.0)
	if _au_couvert:
		_sorti_t += delta
	if _t_reaction > 0.0:
		_t_reaction -= delta
		return BT.Etat.EN_COURS
	if not face or _t_tir > 0.0:
		return BT.Etat.EN_COURS
	if _rafale <= 0:
		_rafale = _rng.randi_range(RAFALE_MIN, RAFALE_MAX)
	if munitions <= 0:
		_rafale = 0
		return BT.Etat.SUCCES
	tirer(vise)
	_rafale -= 1
	if _rafale > 0:
		_t_tir = CADENCE * _rng.randf_range(0.85, 1.2)
		return BT.Etat.EN_COURS
	_t_tir = _rng.randf_range(PAUSE_RAFALE.x, PAUSE_RAFALE.y)
	# après une rafale depuis un couvert : on se rebaisse
	if _au_couvert and _rng.randf() < 0.6:
		_cache_t = _rng.randf_range(0.9, 2.0)
	return BT.Etat.SUCCES


func _a_recharger(_b, _d) -> int:
	if _rech_t < 0.0:
		_rech_t = 0.0
		_rech_sons = [[0.25, "chargeur_sortie"], [1.3, "chargeur_entree"], [1.85, "culasse"]]
		if not corps.a_terre:
			corps.piloter(Vector3.ZERO, "Pistol_Reload", 1.67 / T_RECHARGE)
	corps.vitesse_marche = Vector3.ZERO
	return BT.Etat.EN_COURS


func _avancer_recharge(delta: float) -> void:
	_rech_t += delta
	while not _rech_sons.is_empty() and _rech_t >= _rech_sons[0][0]:
		_son(_rech_sons.pop_front()[1], corps.global_position + Vector3.UP * 1.1, -10.0)
	if _rech_t >= T_RECHARGE:
		_rech_t = -1.0
		munitions = CHARGEUR


func _a_ramper(_b, delta: float) -> int:
	_t_ramper += delta
	var d := _couvert_sol - corps.global_position
	d.y = 0.0
	if d.length() < 0.4 or _t_ramper > 8.0:
		corps.ramper(Vector3.ZERO)
		_couvert_sol = Vector3.INF
		return BT.Etat.SUCCES
	if _nav_ok():
		if agent.target_position.distance_to(_couvert_sol) > 0.3:
			agent.target_position = _couvert_sol
		var p := agent.get_next_path_position()
		if not agent.get_current_navigation_path().is_empty():
			var dn := p - corps.global_position
			dn.y = 0.0
			if dn.length() > 0.05:
				d = dn
	corps.ramper(d.normalized() * V_RAMPER)
	return BT.Etat.EN_COURS


func _a_guetter_sol(_b, delta: float) -> int:
	corps.ramper(Vector3.ZERO)
	if etat.connait_pos:
		corps.tourner_vers(etat.derniere_pos, delta, 110.0)
	return BT.Etat.EN_COURS


# ---------------------------------------------------------------- déplacement

func _nav_ok() -> bool:
	var carte := agent.get_navigation_map()
	return carte.is_valid() and NavigationServer3D.map_get_iteration_id(carte) > 0 and not NavigationServer3D.map_get_regions(carte).is_empty()


## Va vers `pos` (navmesh si présent, sinon ligne droite). Renvoie vrai une fois arrivé.
func _aller(pos: Vector3, vitesse: float, nom_anim: String, delta: float, regard := Vector3.INF, arrivee := ARRIVEE) -> bool:
	var ici := corps.global_position
	var reste := pos - ici
	reste.y = 0.0
	if reste.length() < arrivee:
		corps.piloter(Vector3.ZERO, "Visee_Vivante" if nom_anim == "Visee_Marche" else "Cmu_Attente")
		return true
	var prochain := pos
	if _nav_ok():
		if agent.target_position.distance_to(pos) > 0.3:
			agent.target_position = pos
		var p := agent.get_next_path_position()
		if not agent.get_current_navigation_path().is_empty():
			prochain = p
	var d := prochain - ici
	d.y = 0.0
	if d.length() < 0.05:
		d = reste
	var v := d.normalized() * vitesse
	var ref := {"Cmu_Course": 3.04, "Cmu_Marche": 1.23, "Cmu_Marche_Lente": 0.95, "Cmu_Marche_Prudente": 0.95, "Visee_Marche": 0.95}
	corps.piloter(v, nom_anim, vitesse / float(ref.get(nom_anim, vitesse)))
	corps.tourner_vers(regard if regard != Vector3.INF else ici + v, delta, 360.0)
	return false


# ---------------------------------------------------------------- couverts

static func _cle(p: Vector3) -> Vector3i:
	return Vector3i(roundi(p.x * 2.0), roundi(p.y * 2.0), roundi(p.z * 2.0))


func _liberer_couvert() -> void:
	if _couvert != Vector3.INF and _couverts_pris.get(_cle(_couvert)) == self:
		_couverts_pris.erase(_cle(_couvert))
	_couvert = Vector3.INF
	_au_couvert = false
	_cache_t = 0.0


## Cherche un point de couvert face à la menace : Marker3D du groupe « couvert », sinon points
## autour du garde. Valide si un obstacle cache le garde accroupi (rayon à 0,8 m bloqué).
func chercher_couvert(menace: Vector3, rayon := RAYON_COUVERT) -> Vector3:
	var ici := corps.global_position
	var oeil_menace := menace + Vector3.UP * 1.4
	var candidats: Array = []
	for m in get_tree().get_nodes_in_group("couvert"):
		if m is Node3D and (m as Node3D).global_position.distance_to(ici) <= rayon:
			candidats.append((m as Node3D).global_position)
	if candidats.size() < 2:
		for r in [2.0, 3.5, 5.5, 8.0]:
			if r > rayon:
				break
			for i in 12:
				var a := TAU * i / 12.0
				candidats.append(ici + Vector3(cos(a), 0.0, sin(a)) * r)
	var meilleur := Vector3.INF
	var score_min := INF
	var espace := corps.get_world_3d().direct_space_state
	var carte := agent.get_navigation_map() if agent != null else RID()
	var nav := agent != null and _nav_ok()
	for c in candidats:
		var p: Vector3 = c
		if nav:
			var proche := NavigationServer3D.map_get_closest_point(carte, p)
			if proche.distance_to(p) > 0.6:
				continue
			p = proche
		if _couverts_pris.has(_cle(p)) and _couverts_pris[_cle(p)] != self:
			continue
		var dm := Vector2(p.x - menace.x, p.z - menace.z).length()
		if dm < 3.0:
			continue
		# obstacle entre le garde accroupi et la menace, à moins de 2 m du point
		var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.8, oeil_menace, COUCHE_MONDE)
		var r := espace.intersect_ray(q)
		if r.is_empty() or (r["position"] as Vector3).distance_to(p + Vector3.UP * 0.8) > 2.0:
			continue
		# le point lui-même ne doit pas être dans un mur
		var q2 := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.7, p + Vector3.UP * 0.3, COUCHE_MONDE)
		if not espace.intersect_ray(q2).is_empty():
			continue
		var q3 := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.55, oeil_menace, COUCHE_MONDE)
		var on_voit_debout := espace.intersect_ray(q3).is_empty()
		var s := ici.distance_to(p) + maxf(0.0, 7.0 - dm) * 2.0 - (2.5 if on_voit_debout else 0.0)
		if s < score_min:
			score_min = s
			meilleur = p
	if meilleur != Vector3.INF:
		_liberer_couvert()
		_couverts_pris[_cle(meilleur)] = self
	return meilleur


# ---------------------------------------------------------------- tir

## Une balle vers `vise` (hitscan, dispersion selon la visée, les blessures et le mouvement de la cible).
## Annulée si un otage ou un autre garde est dans l'axe. Renvoie vrai si la balle est partie.
func tirer(vise: Vector3) -> bool:
	var bouche := corps.bouche_canon()
	var depart := bouche.origin
	var axe := (vise - depart).normalized()
	var espace := corps.get_world_3d().direct_space_state
	var exclus := corps.rids_hitboxes()
	# corps des ennemis et des otages (couche 3, valeur 4) compris : on ne tire pas à travers eux
	var masque := COUCHE_MONDE | COUCHE_JOUEUR | COUCHE_CORPS | COUCHE_HITBOX
	# ligne de tir libre d'amis et d'otages ?
	var q0 := PhysicsRayQueryParameters3D.create(depart, vise + axe * 0.5, masque, exclus)
	q0.collide_with_areas = true
	var r0 := espace.intersect_ray(q0)
	if not r0.is_empty() and (EtatGarde.est_otage(r0["collider"]) or _est_garde(r0["collider"])):
		return false
	var bouge := cible is CharacterBody3D and (cible as CharacterBody3D).velocity.length() > 1.0
	var ang := EtatGarde.dispersion(_t_visee, corps.bras_blesse["l"] or corps.bras_blesse["r"], corps.a_terre, bouge)
	var base := Basis.looking_at(axe, Vector3.UP if abs(axe.y) < 0.98 else Vector3.RIGHT)
	var dir := Dispersion.direction(base, ang, _rng.randf(), _rng.randf())
	var q := PhysicsRayQueryParameters3D.create(depart, depart + dir * PORTEE_TIR, masque, exclus)
	q.collide_with_areas = true
	var r := espace.intersect_ray(q)
	if not r.is_empty() and EtatGarde.est_otage(r["collider"]):
		return false
	munitions -= 1
	tirs += 1
	var arrivee := depart + dir * PORTEE_TIR
	if not r.is_empty():
		arrivee = r["position"]
		var col: Object = r["collider"]
		var receveur := _receveur(col)
		var degats := DEGATS * Degats.attenuation(depart.distance_to(arrivee))
		if receveur != null:
			var os_ou_zone = (col as Node).get_meta("os", (col as Node).get_meta("zone", "")) if col is Node else ""
			receveur.call("recevoir_tir", degats, os_ou_zone, arrivee, r["normal"], dir, corps)
		else:
			_son("impact_beton_%d" % _rng.randi_range(1, 3), arrivee, -6.0)
	_effets_tir(bouche, dir)
	IaGarde.bruit(get_tree(), depart, PORTEE_BRUIT_TIR, 1.0, self)
	a_tire.emit(depart, arrivee)
	return true


func _est_garde(col: Object) -> bool:
	var n := col as Node
	var i := 0
	while n != null and i < 5:
		if n is CorpsGarde:
			return n != corps and (n as CorpsGarde).vivant
		n = n.get_parent()
		i += 1
	return false


func _receveur(col: Object) -> Object:
	var n := col as Node
	var i := 0
	while n != null and i < 5:
		if n.has_method("recevoir_tir"):
			return n
		n = n.get_parent()
		i += 1
	return null


func _effets_tir(bouche: Transform3D, dir: Vector3) -> void:
	corps.recul_tir()
	var ecoute := corps.get_viewport().get_camera_3d()
	var loin := ecoute != null and ecoute.global_position.distance_to(bouche.origin) > 25.0
	if loin:
		_son("tir_garde_loin_%d" % _rng.randi_range(1, 2), bouche.origin, 0.0, _rng.randf_range(0.96, 1.04))
	else:
		_son("tir_garde_%d" % _rng.randi_range(1, 2), bouche.origin, 0.0, _rng.randf_range(0.96, 1.04))
	_preparer_fx()
	_flash.global_position = bouche.origin + dir * 0.05
	_flash.visible = true
	_flamme.global_position = bouche.origin + dir * 0.06
	_flamme.material_override = _mats_flash[_rng.randi() % _mats_flash.size()]
	_flamme.visible = true
	_flash_images = 2
	_douille(bouche)


func _preparer_fx() -> void:
	if _flash != null:
		return
	_flash = OmniLight3D.new()
	_flash.light_color = Color(1.0, 0.78, 0.5)
	_flash.light_energy = 5.0
	_flash.omni_range = 5.0
	_flash.shadow_enabled = false
	_flash.visible = false
	corps.get_parent().add_child(_flash)
	if _mats_flash.is_empty():
		var tex := load("res://assets/fx/flash_canon.png") as Texture2D
		for i in 4:
			var m := StandardMaterial3D.new()
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
			m.albedo_texture = tex
			m.albedo_color = Color(1.0, 0.85, 0.6)
			m.uv1_scale = Vector3(0.5, 0.5, 1.0)
			m.uv1_offset = Vector3(0.5 * (i % 2), 0.5 * (i / 2), 0.0)
			m.no_depth_test = false
			_mats_flash.append(m)
	_flamme = MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(0.22, 0.22)
	_flamme.mesh = quad
	_flamme.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flamme.visible = false
	corps.get_parent().add_child(_flamme)


func _douille(bouche: Transform3D) -> void:
	if _mesh_douille == null:
		_mesh_douille = CylinderMesh.new()
		_mesh_douille.top_radius = 0.0046
		_mesh_douille.bottom_radius = 0.0046
		_mesh_douille.height = 0.019
		_mesh_douille.radial_segments = 8
		_mesh_douille.rings = 1
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.72, 0.55, 0.28)
		m.metallic = 1.0
		m.roughness = 0.35
		_mesh_douille.material = m
		_forme_douille = CylinderShape3D.new()
		_forme_douille.radius = 0.005
		_forme_douille.height = 0.02
	var rb := RigidBody3D.new()
	rb.collision_layer = 0
	rb.collision_mask = COUCHE_MONDE
	rb.mass = 0.012
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh_douille
	rb.add_child(mi)
	var cs := CollisionShape3D.new()
	cs.shape = _forme_douille
	rb.add_child(cs)
	corps.get_parent().add_child(rb)
	var b := bouche.basis
	rb.global_transform = Transform3D(b * Basis(Vector3.RIGHT, PI / 2), bouche.origin - b.z * -0.12 + b.y * 0.01)
	rb.linear_velocity = b.x * _rng.randf_range(1.8, 2.8) + b.y * _rng.randf_range(1.2, 2.0)
	rb.angular_velocity = Vector3(_rng.randf_range(-25, 25), _rng.randf_range(-25, 25), _rng.randf_range(-25, 25))
	_douilles.append(rb)
	get_tree().create_timer(20.0, false).timeout.connect(func() -> void:
		if is_instance_valid(rb):
			rb.queue_free())
	while _douilles.size() > 40:
		var v = _douilles.pop_front()
		if is_instance_valid(v):
			v.queue_free()


static var _sons := {}


static func _flux(nom: String) -> AudioStream:
	if not _sons.has(nom):
		_sons[nom] = load("res://assets/sons/" + nom + ".wav") as AudioStream
	return _sons[nom]


func _son(nom: String, pos: Vector3, volume := 0.0, hauteur := 1.0) -> void:
	var flux := _flux(nom)
	if flux != null and has_node("/root/Audio"):
		get_node("/root/Audio").son_3d(flux, pos, corps.get_parent(), volume, hauteur, "Effets", 70.0)


func _exit_tree() -> void:
	if _flash != null and is_instance_valid(_flash):
		_flash.queue_free()
	if _flamme != null and is_instance_valid(_flamme):
		_flamme.queue_free()
	for k in _couverts_pris.keys():
		if _couverts_pris[k] == self:
			_couverts_pris.erase(k)
