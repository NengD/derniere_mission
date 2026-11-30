extends SceneTree
## Tests du niveau : points de contrôle (sauvegarde et rechargement), documents et otage comptés,
## échec si l'otage est tué, fin de niveau qui débloque le suivant ; contenu du niveau 1.
## godot --headless --path . -s tests/tests_niveau.gd     (code de sortie 1 si un test échoue)
## La sauvegarde du joueur (user://sauvegarde.json) n'est jamais touchée : Jeu.sans_disque = vrai.

var echecs := 0
var total := 0


func verifier(cond: bool, nom: String) -> void:
	total += 1
	if cond:
		print("  ok   ", nom)
	else:
		echecs += 1
		printerr("  ÉCHEC ", nom)


func _initialize() -> void:
	var jeu: Node = root.get_node_or_null("Jeu")
	verifier(jeu != null, "autoload Jeu présent")
	if jeu == null:
		quit(1)
		return
	jeu.sans_disque = true
	await process_frame          # les autoloads ont lu leurs données (_ready)
	var avant: Dictionary = jeu.donnees.duplicate(true)

	print("== Jeu : niveau, documents, otages, points de contrôle")
	jeu.commencer_niveau(1)
	verifier(jeu.score.otages_total == 1 and jeu.score.documents_total == 2, "niveau 1 : 1 otage et 2 documents attendus (data/niveaux.json)")
	verifier(str(jeu.point_controle.get("id")) == "debut", "départ = point « debut »")
	jeu.document_trouve("doc_a")
	jeu.document_trouve("doc_a")
	verifier(jeu.score.documents.size() == 1, "un document compté une seule fois")
	jeu.otage_libere("otage_a")
	jeu.otage_libere("otage_a")
	verifier(jeu.score.otages_liberes.size() == 1, "un otage compté une seule fois")
	jeu.score.tues = 3
	jeu.enregistrer_point("douane", {"pos": [1.0, 0.0, -2.0], "pv": 70.0}, {"tues": ["g1", "g2", "g3"], "points": ["douane"]})
	verifier(jeu.point_controle["id"] == "douane" and (jeu.point_controle["monde"]["tues"] as Array).size() == 3, "point de contrôle : monde enregistré")
	verifier(jeu.donnees["partie"]["point"]["joueur"]["pv"] == 70.0, "point de contrôle : joueur enregistré dans la partie")
	jeu.document_trouve("doc_b")
	jeu.score.tues = 5
	jeu.score.tirs = 12
	jeu.joueur_mort()
	verifier(jeu.score.documents.size() == 1 and jeu.score.tues == 3, "mort : score ramené au point de contrôle")
	verifier(jeu.score.morts_joueur == 1, "mort : compteur de morts gardé et incrémenté")
	jeu.document_trouve("doc_b")
	jeu.terminer_niveau()
	verifier((jeu.donnees["niveaux_debloques"] as Array).has(2), "fin : niveau 2 débloqué")
	verifier((jeu.donnees["partie"] as Dictionary).is_empty(), "fin : partie en cours effacée")
	verifier((jeu.donnees["campagne"]["documents"] as Array).has("doc_b"), "fin : documents cumulés dans la campagne")
	# aller-retour sur le disque dans un fichier de test (jamais la vraie sauvegarde)
	var f := "user://test_niveau.json"
	verifier(Sauvegarde.ecrire(f, jeu.donnees), "écriture d'une sauvegarde de test")
	var relu := Sauvegarde.lire(f)
	verifier((relu["niveaux_debloques"] as Array).has(2) and relu["niveaux_debloques"][0] is int, "relecture : niveaux débloqués en entiers")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(f))

	print("== Otage")
	var faux_joueur := Node3D.new()
	faux_joueur.add_to_group("joueur")
	root.add_child(faux_joueur)
	var o := Otage.new()
	o.id = "otage_test"
	root.add_child(o)
	await process_frame
	var lib := [0]
	var mort := [0]
	o.libere.connect(func(_x) -> void: lib[0] += 1)
	o.tue.connect(func(_x) -> void: mort[0] += 1)
	verifier(o.texte_aide() != "", "otage ligoté : aide affichée")
	o.interagir(faux_joueur)
	o.interagir(faux_joueur)
	verifier(lib[0] == 1 and o.est_libere, "libéré une seule fois")
	o.reinitialiser(false)
	verifier(not o.est_libere and o.visible, "point de contrôle : à nouveau ligoté")
	o.recevoir_tir(55.0, "Head", Vector3.ZERO, Vector3.ZERO, Vector3.FORWARD, null)
	verifier(mort[0] == 0, "tir sans tireur joueur : pas d'échec imputé au joueur")
	o.reinitialiser(false)
	o.recevoir_tir(55.0, "Head", Vector3.ZERO, Vector3.ZERO, Vector3.FORWARD, faux_joueur)
	verifier(mort[0] == 1 and o.est_mort, "tir du joueur sur l'otage : signal d'échec")
	o.queue_free()

	print("== Document")
	jeu.commencer_niveau(1)
	var d := DocumentNiveau.new()
	d.id = "doc_test"
	d.forme = "telephone"
	root.add_child(d)
	await process_frame
	d.interagir(faux_joueur)
	verifier(jeu.score.documents.has("doc_test") and not d.visible and d.collision_layer == 0, "document ramassé : compté et retiré")
	d.reinitialiser(false)
	verifier(d.visible and d.collision_layer == 16, "point de contrôle : document de retour")
	d.queue_free()
	faux_joueur.queue_free()

	print("== Radio")
	verifier(RadioFaucon.duree_pour("court") == 2.5, "réplique courte : 2,5 s au moins")
	verifier(is_equal_approx(RadioFaucon.duree_pour("x".repeat(100)), 8.0), "durée de lecture : 2 s + 0,06 s par caractère")

	print("== Niveau 1 (chargement complet, sans rendu)")
	NiveauBase.mode_force = "test"
	var niv: NiveauBase = (load("res://scenes/niveaux/niveau_1.tscn") as PackedScene).instantiate()
	root.add_child(niv)
	var carte := niv.get_world_3d().navigation_map
	for i in 60:
		await physics_frame
		if NavigationServer3D.map_get_iteration_id(carte) > 0 and i > 4:
			break
	var spawns := get_nodes_in_group("spawn_garde")
	verifier(spawns.size() >= 8 and spawns.size() <= 12, "8 à 12 points d'apparition de gardes (%d)" % spawns.size())
	var metas_ok := true
	for m in spawns:
		var v := int(m.get_meta("variante", 0))
		metas_ok = metas_ok and v >= 1 and v <= 4 and m.has_meta("animation") and m.get_meta("patrouille", null) is Array
	verifier(metas_ok, "métas variante (1-4), animation, patrouille sur chaque point")
	verifier(niv.gardes.size() == spawns.size(), "un garde par point d'apparition")
	verifier(get_nodes_in_group("couvert").size() >= 8, "couverts posés")
	verifier(niv.otages.size() == 1 and niv.documents.size() == 2, "un otage, deux documents")
	verifier(niv.gameplay.get_node_or_null("PC_douane") != null and niv.gameplay.get_node_or_null("PC_tri") != null, "deux points de contrôle (douane, zone de tri)")
	# le navmesh est cuit en tâche de fond : plus de décor = cuisson plus longue, on attend qu'il soit prêt
	var chemin := PackedVector3Array()
	for i in 600:
		chemin = NavigationServer3D.map_get_path(carte, Vector3(-8, 0, -9), Vector3(14, 0, -116), true)
		if chemin.size() > 2 and chemin[chemin.size() - 1].distance_to(Vector3(14, 0, -116)) < 2.0:
			break
		await physics_frame
	verifier(chemin.size() > 2, "navigation : chemin du hangar à la voiture")
	verifier(niv.est_pret, "niveau prêt après _ready (mode test synchrone)")
	var j: Joueur = niv.joueur

	print("== Sous-titres de la radio")
	var radio: RadioFaucon = niv.radio
	var cam: CameraPieton = j.effet
	radio.dire("RADIO_N1_02", ["accroupir"])
	var st1 := cam.sous_titre_affiche()
	verifier(st1.contains(tr("RADIO_N1_02").left(12)), "réplique affichée aussitôt")
	var d1 := radio.reste()
	verifier(d1 >= 2.5 and absf(d1 - RadioFaucon.duree_pour(tr("RADIO_N1_02") % [RadioFaucon.nom_touche("accroupir")])) < 0.01, "durée de la réplique = durée de lecture (%.1f s)" % d1)
	radio.dire("RADIO_N1_05")
	verifier(cam.sous_titre_affiche().contains(tr("RADIO_N1_05").left(12)) and not cam.sous_titre_affiche().contains(tr("RADIO_N1_02").left(12)), "une nouvelle réplique remplace l'ancienne")
	var d2 := radio.reste()
	# simulation pas à pas (la radio et la caméra comptent chacune le temps)
	var tt := 0.0
	while tt < d2 - 0.2:
		radio._process(0.1)
		cam._process(0.1)
		tt += 0.1
	verifier(cam.sous_titre_affiche() != "", "réplique encore lisible juste avant sa fin")
	for k in 5:
		radio._process(0.1)
		cam._process(0.1)
	verifier(cam.sous_titre_affiche() == "" and radio.en_cours() == "", "réplique effacée après sa durée de lecture")
	# en temps réel : une réplique courte disparaît d'elle-même (2,5 s)
	radio.dire("TEST_COURT")
	var debut := Time.get_ticks_msec()
	while Time.get_ticks_msec() - debut < 3200:
		await process_frame
	verifier(cam.sous_titre_affiche() == "", "en temps réel : réplique courte disparue après 2,5 s")
	# largeur : relative à l'écran (l'interface est mise à l'échelle depuis 1920 × 1080)
	var lab := cam.sous_titre_controle()
	verifier(lab.anchor_left > 0.0 and lab.anchor_right < 1.0 and lab.offset_left == 0.0 and lab.offset_right == 0.0, "sous-titre : largeur relative à l'écran")
	verifier(str(ProjectSettings.get_setting("display/window/stretch/mode")) == "canvas_items" and str(ProjectSettings.get_setting("display/window/stretch/aspect")) == "expand", "interface mise à l'échelle (canvas_items, expand)")
	verifier(NiveauBase._cadrage_libre("pos=1,2,3:regard=4,5,6:attente=2").get("regard") == Vector3(4, 5, 6), "cadrage libre en argument")

	var ids := spawns.map(func(m) -> String: return String(m.name))
	var a_id: String = ids[0]
	var b_id: String = ids[1]
	var ga: CorpsGarde = niv.gardes[a_id]
	ga.recevoir_tir(80.0, "Head", ga.global_position + Vector3(0, 1.6, 0), Vector3.ZERO, Vector3.FORWARD, j)
	await physics_frame
	verifier(niv.tues.has(a_id) and jeu.score.tues == 1, "garde tué par le joueur : noté et compté")
	# point de contrôle, puis après lui : un garde tué, l'otage libéré, un document ramassé, la mort
	j.global_position = Vector3(-2, 0.05, -45.8)
	niv.points_faits.append("douane")
	jeu.enregistrer_point("douane", j.vers_dict(), niv.etat_monde())
	var gb: CorpsGarde = niv.gardes[b_id]
	gb.recevoir_tir(80.0, "Head", gb.global_position + Vector3(0, 1.6, 0), Vector3.ZERO, Vector3.FORWARD, j)
	niv.otages[0].interagir(j)
	niv.documents[0].interagir(j)
	niv.ecrans.fermer_lecture()
	await physics_frame
	verifier(jeu.score.otages_liberes.size() == 1 and jeu.score.documents.size() == 1 and jeu.score.tues == 2, "après le point : otage, document et garde comptés")
	j.global_position = Vector3(5, 0.05, -80)
	niv._recharger_point()
	await physics_frame
	await physics_frame
	var gb2: CorpsGarde = niv.gardes[b_id]
	verifier(is_instance_valid(gb2) and gb2.vivant, "rechargement : le garde tué après le point est de retour")
	verifier(not niv.gardes.has(a_id) or not (niv.gardes[a_id] as CorpsGarde).vivant, "rechargement : le garde tué avant le point reste mort")
	verifier(not niv.otages[0].est_libere and niv.documents[0].visible, "rechargement : otage ligoté et document à sa place")
	verifier(jeu.score.otages_liberes.is_empty() and jeu.score.documents.is_empty() and jeu.score.tues == 1, "rechargement : score du point de contrôle")
	verifier(jeu.score.morts_joueur == 1, "rechargement : la mort est comptée")
	verifier(j.global_position.distance_to(Vector3(-2, 0.05, -45.8)) < 0.2 and not j.est_mort, "rechargement : joueur replacé au point de contrôle")
	# l'otage tué par le joueur : échec, puis reprise sans compter de mort
	niv.otages[0].recevoir_tir(55.0, "spine_03", Vector3.ZERO, Vector3.ZERO, Vector3.FORWARD, j)
	verifier(niv.echoue, "otage tué par le joueur : niveau échoué")
	niv._recharger_point()
	await physics_frame
	verifier(not niv.echoue and not niv.otages[0].est_mort and jeu.score.morts_joueur == 1, "échec : reprise au point sans compter de mort")
	# fin de niveau
	niv.otages[0].interagir(j)
	niv.documents[0].interagir(j)
	niv.ecrans.fermer_lecture()
	niv.documents[1].interagir(j)
	niv.ecrans.fermer_lecture()
	niv.voiture.interagir(j)
	verifier(niv.fini, "voiture : fin du niveau")
	verifier((jeu.donnees["niveaux_debloques"] as Array).has(2) and (jeu.donnees["campagne"]["otages"] as Array).has("otage_manutentionnaire"), "fin : niveau 2 débloqué, otage dans la campagne")
	verifier(NiveauBase.lignes_score(jeu.score).size() == 7, "écran de score : 7 lignes")
	niv.voiture.interagir(j)
	verifier(niv.fini, "voiture : une seule fin")

	print("%d tests, %d échec(s)" % [total, echecs])
	jeu.donnees = avant
	paused = false
	for n in root.find_children("*", "", true, false):
		if n is AudioStreamPlayer or n is AudioStreamPlayer3D:
			n.stop()
	niv.queue_free()
	NiveauBase.mode_force = ""
	await process_frame
	await process_frame
	quit(1 if echecs > 0 else 0)
