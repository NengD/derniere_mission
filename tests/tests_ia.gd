extends SceneTree
## Tests de l'IA des gardes : perception (cône, portée, lumière), transitions d'états, temps de réaction,
## dispersion, otages jamais visés, recherche à la dernière position, séquence réactive de l'arbre.
## godot --headless --path . -s tests/tests_ia.gd     (code de sortie 1 si un test échoue)

var echecs := 0
var total := 0
const P := EtatGarde.Phase


class FauxJoueur:
	extends CharacterBody3D
	signal tir_bruit(position: Vector3, portee: float)
	var accroupi_t := 0.0
	var est_mort := false
	var touches := 0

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

	func recevoir_tir(_d: float, _o, _p: Vector3, _n: Vector3, _dir: Vector3, _t: Node) -> void:
		touches += 1


func verifier(cond: bool, nom: String) -> void:
	total += 1
	if cond:
		print("  ok   ", nom)
	else:
		echecs += 1
		printerr("  ÉCHEC ", nom)


func _boite(taille: Vector3, pos: Vector3, couche := 1) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.collision_layer = couche
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = taille
	cs.shape = b
	sb.add_child(cs)
	sb.position = pos
	root.add_child(sb)
	return sb


func _attendre(s: float) -> void:
	for i in int(s * 60.0):
		await physics_frame


func _initialize() -> void:
	_tests_purs()
	await _tests_scene()
	print("\n%d / %d tests réussis" % [total - echecs, total])
	quit(1 if echecs > 0 else 0)


func _tests_purs() -> void:
	print("== Perception : cône de vue")
	var o := Vector3(0, 1.6, 0)
	var av := Vector3(0, 0, 1)
	verifier(EtatGarde.dans_cone(o, av, Vector3(0, 1.5, 8)), "cible droit devant : vue")
	verifier(EtatGarde.dans_cone(o, av, o + Vector3(sin(deg_to_rad(50)), 0, cos(deg_to_rad(50))) * 6), "à 50° (cône 110°) : vue")
	verifier(not EtatGarde.dans_cone(o, av, o + Vector3(sin(deg_to_rad(62)), 0, cos(deg_to_rad(62))) * 6), "à 62° : hors du cône")
	verifier(not EtatGarde.dans_cone(o, av, Vector3(0, 1.5, -5)), "derrière : hors du cône")
	verifier(EtatGarde.dans_cone(o, av, o + Vector3(sin(deg_to_rad(62)), 0, cos(deg_to_rad(62))) * 6, 154.0), "cône élargi en alerte : vue à 62°")
	verifier(not EtatGarde.dans_cone(o, av, Vector3(0, 12, 1)), "juste au-dessus (> 60° vertical) : non vue")

	print("== Perception : portée et gain")
	verifier(EtatGarde.portee_vue(0.1, false, 1.0) < EtatGarde.portee_vue(1.0, false, 1.0), "dans le noir on voit moins loin")
	verifier(EtatGarde.portee_vue(1.0, true, 1.0) < EtatGarde.portee_vue(1.0, false, 1.0), "accroupi : moins visible")
	verifier(EtatGarde.portee_vue(1.0, false, 5.0) > EtatGarde.portee_vue(1.0, false, 1.0), "qui court : plus visible")
	verifier(EtatGarde.portee_vue(1.0, false, 0.0) < EtatGarde.portee_vue(1.0, false, 1.0), "immobile : moins visible")
	verifier(EtatGarde.portee_vue(0.5, false, 1.0, true) > EtatGarde.portee_vue(0.5, false, 1.0), "garde vigilant : voit plus loin")
	verifier(EtatGarde.gain_vue(30.0, 20.0, true, true) == 0.0, "au-delà de la portée : rien")
	verifier(EtatGarde.gain_vue(5.0, 20.0, true, false) == 0.0, "sans ligne de vue : rien")
	verifier(EtatGarde.gain_vue(3.0, 20.0, true, true) > EtatGarde.gain_vue(12.0, 20.0, true, true), "plus près : détecté plus vite")
	verifier(EtatGarde.gain_vue(1.0, 20.0, false, true) > 0.0 and EtatGarde.gain_vue(5.0, 20.0, false, true) == 0.0, "hors du cône : senti seulement tout près")

	print("== Transitions d'états")
	var e := EtatGarde.new()
	verifier(e.phase == P.CALME, "départ : calme")
	e.percevoir(0.1, 0.5, Vector3(3, 0, 8))
	verifier(e.phase == P.CALME and e.suspicion > 0.0, "un coup d'œil bref : suspicion qui monte, encore calme")
	for i in 3:
		e.percevoir(0.1, 0.5, Vector3(3, 0, 8))
	verifier(e.phase == P.SUSPICION, "silhouette qui reste : suspicion")
	verifier(e.connait_pos and e.derniere_pos == Vector3(3, 0, 8), "position notée")
	for i in 20:
		e.percevoir(0.1, 0.5, Vector3(3, 0, 8))
	verifier(e.phase == P.COMBAT, "vue prolongée : combat")
	verifier(e.surpris, "venu du calme : surpris (réaction plus lente)")
	var e2 := EtatGarde.new()
	for i in 4:
		e2.percevoir(0.1, 0.5, Vector3.ZERO)
	for i in 60:
		e2.percevoir(0.1, 0.0, Vector3.ZERO)
	verifier(e2.phase == P.CALME, "suspicion sans suite : retour au calme")
	var e3 := EtatGarde.new()
	e3.entendre(Vector3(10, 0, 0), 1.0)
	verifier(e3.phase == P.ALERTE and e3.derniere_pos == Vector3(10, 0, 0), "coup de feu entendu : alerte vers le bruit")
	for i in int(EtatGarde.T_ALERTE * 10) + 2:
		e3.percevoir(0.1, 0.0, Vector3.ZERO)
	verifier(e3.phase == P.RECHERCHE, "alerte sans rien voir : recherche")
	e3.alerter(Vector3(1, 0, 1))
	verifier(e3.phase == P.RECHERCHE and e3.derniere_pos == Vector3(1, 0, 1), "en recherche, un appel met à jour la position sans repasser en alerte")
	e3.fin_recherche()
	verifier(e3.phase == P.RETOUR, "fouille finie : retour au poste")
	verifier(e3.vigilance > 0.0, "vigilance accrue après l'alerte")
	e3.arrive_au_poste()
	verifier(e3.phase == P.CALME, "au poste : calme")
	var e4 := EtatGarde.new()
	e4.entendre(Vector3(2, 0, 2), 0.5)
	verifier(e4.phase == P.SUSPICION, "pas de course entendus : suspicion")
	var e5 := EtatGarde.new()
	e5.alerter(Vector3(4, 0, 4))
	verifier(e5.phase == P.ALERTE and e5.derniere_pos == Vector3(4, 0, 4), "un voisin crie : alerte, position transmise")
	var e6 := EtatGarde.new()
	e6.touche(Vector3(7, 0, 7))
	verifier(e6.phase == P.COMBAT and e6.derniere_pos == Vector3(7, 0, 7), "touché : combat immédiat")
	e6.alerter(Vector3.ZERO)
	verifier(e6.phase == P.COMBAT, "en combat, un appel ne le fait pas redescendre")

	print("== Recherche à la dernière position connue")
	var e7 := EtatGarde.new()
	for i in 30:
		e7.percevoir(0.1, 0.8, Vector3(5, 0, 5))
	verifier(e7.phase == P.COMBAT, "combat")
	e7.percevoir(0.1, 0.8, Vector3(6, 0, 4))
	for i in int(EtatGarde.T_PERTE * 10) - 5:
		e7.percevoir(0.1, 0.0, Vector3(99, 0, 99))
	verifier(e7.phase == P.COMBAT, "cible perdue depuis peu : reste en combat")
	for i in 10:
		e7.percevoir(0.1, 0.0, Vector3(99, 0, 99))
	verifier(e7.phase == P.RECHERCHE, "cible perdue longtemps : recherche")
	verifier(e7.derniere_pos == Vector3(6, 0, 4), "recherche à la dernière position VUE")

	print("== Tir : réaction et précision")
	var ok_r := true
	for i in 11:
		var tr_ := EtatGarde.temps_reaction(i / 10.0)
		ok_r = ok_r and tr_ >= 0.4 - 0.001 and tr_ <= 0.8 + 0.001
	verifier(ok_r, "temps de réaction entre 0,4 et 0,8 s")
	verifier(EtatGarde.temps_reaction(0.5, true) > EtatGarde.temps_reaction(0.5, false), "surpris : réaction plus lente")
	verifier(EtatGarde.dispersion(0.0, false, false, false) > EtatGarde.dispersion(1.0, false, false, false), "la précision s'améliore en visant")
	verifier(EtatGarde.dispersion(1.0, false, false, false) > EtatGarde.dispersion(5.0, false, false, false), "… et encore après quelques secondes")
	verifier(EtatGarde.dispersion(100.0, false, false, false) >= EtatGarde.DISPERSION_MIN - 0.001, "dispersion minimale bornée")
	verifier(EtatGarde.dispersion(2.0, true, false, false) > EtatGarde.dispersion(2.0, false, false, false), "bras blessé : moins précis")
	verifier(EtatGarde.dispersion(2.0, false, true, false) > EtatGarde.dispersion(2.0, false, false, false), "à terre : moins précis")
	verifier(EtatGarde.dispersion(2.0, false, false, true) > EtatGarde.dispersion(2.0, false, false, false), "cible qui bouge : moins précis")

	print("== Otages")
	var otage := Node3D.new()
	otage.add_to_group("otages")
	var bras := Node3D.new()
	otage.add_child(bras)
	var autre := Node3D.new()
	verifier(EtatGarde.est_otage(otage) and EtatGarde.est_otage(bras), "otage (et ses parties) reconnu")
	verifier(not EtatGarde.est_otage(autre) and not EtatGarde.est_otage(null), "autre nœud : pas un otage")
	otage.free()
	autre.free()

	print("== Arbre : séquence réactive")
	var drapeau := [true]
	var compte := [0]
	var arbre := BT.sel("r", [
		BT.garde("a", [BT.si("c", func(_b): return drapeau[0]), BT.fais("x", func(_b, _d): compte[0] += 1; return BT.Etat.EN_COURS)]),
		BT.fais("y", func(_b, _d): return BT.Etat.EN_COURS)])
	var bb := {}
	arbre.tick(bb, 0.1)
	arbre.tick(bb, 0.1)
	drapeau[0] = false
	arbre.tick(bb, 0.1)
	verifier(compte[0] == 2 and bb.get("_chemin_r") == "y", "condition tombée : l'action en cours est interrompue")


func _tests_scene() -> void:
	print("== Garde en situation (physique)")
	_boite(Vector3(40, 0.2, 40), Vector3(0, -0.1, 0))
	var j := FauxJoueur.new()
	j.position = Vector3(0, 0, 6)
	root.add_child(j)
	var g := CorpsGarde.new()
	g.variante = "garde_1"
	g.graine = 77
	root.add_child(g)
	var ia := IaGarde.equiper(g, [])
	await _attendre(0.2)
	verifier(ia._pret and ia.etat.phase == P.CALME, "garde équipé, calme")
	# otage entre le garde et le joueur : le garde voit le joueur (par-dessus l'épaule) mais ne tire pas
	var otage := _boite(Vector3(0.6, 1.8, 0.4), Vector3(0, 0.9, 3.0), 4)
	otage.add_to_group("otages")
	await _attendre(3.0)
	verifier(ia.etat.phase == P.COMBAT, "joueur en vue à 6 m : combat")
	verifier(ia.tirs == 0 and j.touches == 0, "otage dans l'axe : aucun tir")
	otage.queue_free()
	await _attendre(2.0)
	verifier(ia.tirs > 0, "axe dégagé : le garde tire (%d balles)" % ia.tirs)
	verifier(j.touches > 0, "le joueur est touché (%d)" % j.touches)
	# le joueur disparaît (téléporté derrière un mur) : recherche à sa dernière position
	_boite(Vector3(6, 3, 0.4), Vector3(0, 1.5, 9.0))
	var vu := j.global_position
	j.global_position = Vector3(0, 0, 12)
	var t := 0.0
	while ia.etat.phase != P.RECHERCHE and t < EtatGarde.T_PERTE + 4.0:
		await physics_frame
		t += 1.0 / 60.0
	verifier(ia.etat.phase == P.RECHERCHE, "cible perdue : recherche (%.1f s)" % t)
	verifier(ia.etat.derniere_pos.distance_to(vu) < 0.5, "dernière position = là où il l'a vue")
	var d0 := g.global_position.distance_to(vu)
	await _attendre(2.0)
	verifier(g.global_position.distance_to(vu) < d0 - 1.0, "le garde va vers la dernière position (%.1f → %.1f m)" % [d0, g.global_position.distance_to(vu)])
	# balle dans la jambe : à terre, toujours vivant, et tire encore
	j.global_position = vu
	g.recevoir_tir(55.0, "thigh_l", g.global_position + Vector3.UP * 0.6, Vector3.BACK, Vector3.FORWARD, j)
	verifier(g.a_terre and g.vivant, "touché à la jambe : à terre, vivant")
	var avant := ia.tirs
	await _attendre(3.0)
	verifier(ia.tirs > avant, "tire depuis le sol (%d balles)" % (ia.tirs - avant))
