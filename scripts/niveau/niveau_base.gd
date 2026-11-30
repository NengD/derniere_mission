class_name NiveauBase
extends Node3D
## Base réutilisable des niveaux : construction en code (pièces en blocs avec ouvertures, conteneurs,
## modèles Poly Haven, lampes, habillage KitDecor), éclairage global (plusieurs VoxelGI cuits au
## chargement), navigation cuite à l'exécution, gardes (Marker3D du groupe « spawn_garde » + IA si
## scripts/ia/ia_garde.gd existe), otages, documents, radio de Faucon, points de contrôle (sauvegarde
## et rechargement à la mort), zones de réverbération et d'ambiance, fin de niveau et score.
##
## Le niveau concret (ex. niveau_1.gd) remplit : numero, construire(), cadrages(), etapes_parcours(),
## lignes_intro(), et appelle les fonctions de construction ci-dessous.
##
## Arguments (après « -- ») :
##   (aucun)                    jeu réel (souris capturée seulement en jeu)
##   photo <png> <cadrage>      capture d'un cadrage (voir cadrages()), sans entrée réelle
##   parcours [journal]         traversée automatique (gardes neutralisés d'entrée), points de contrôle,
##                              mort et rechargement, fin ; résultat dans logs/parcours_niveau<N>.txt
##   perf [0|1|2]               même traversée en temps réel, vsync coupée, i/s par zone dans logs/
##   video                      extraits scriptés (avec --write-movie … --fixed-fps 30)

const COUCHE_MONDE := 1
const COUCHE_JOUEUR := 2
const EP := 0.1                    ## épaisseur d'un mur (à l'extérieur de la pièce)
const IA := "res://scripts/ia/ia_garde.gd"

## Mode imposé par les tests (« test » : ni carton, ni IA, ni écriture sur le disque, ni souris).
static var mode_force := ""

## Version des données cuites en cache (à augmenter si la cuisson VoxelGI change).
const VERSION_GI := 2
const CACHE := "user://cache/"
## Objets exclus de la voxélisation : plus grande dimension sous TAILLE_GI_MIN, ou deux plus petites
## dimensions sous EPAISSEUR_GI_MIN (câbles, tuyaux fins, bouteilles…). Ils reçoivent l'éclairage
## global sans être voxélisés (GI_MODE_DISABLED) : la cuisson reste rapide même avec beaucoup de décor.
const TAILLE_GI_MIN := 0.7
const EPAISSEUR_GI_MIN := 0.12

signal pret                        ## niveau chargé (le jeu commence)
var est_pret := false
var chargement: EcranChargement
var _synchrone := false
var _precharges: Array[Resource] = []
var _info_gi := ""

var numero := 1
var mode := "jeu"
var sortie := ""
var vue := ""
var joueur: Joueur
var rendu: RenduNiveau
var structure: Node3D              ## géométrie qui compte pour la navigation (murs, sols, meubles)
var decor: Node3D                  ## habillage (KitDecor) : ne compte pas pour la navigation
var lumieres: Node3D
var gameplay: Node3D
var gardes_noeud: Node3D
var nav: NavigationRegion3D
var ecrans: EcransNiveau
var radio: RadioFaucon
var kit_portes: KitDecor
var zones_gi: Array[AABB] = []
var zone_rendu := AABB(Vector3(-10, 0, -10), Vector3(20, 4, 20))
var depart := Transform3D.IDENTITY

var gardes := {}                   ## nom du point d'apparition → CorpsGarde
var tues: Array[String] = []
var points_faits: Array[String] = []
var zones_faites: Array[String] = []
var otages: Array[Otage] = []
var documents: Array[DocumentNiveau] = []
var zone_actuelle := ""
var fini := false
var echoue := false
var temps_chargement := 0.0
var t := 0.0

## zones de sol à laisser libres pour l'habillage (monde) : meubles, objets, passages
var occupe: Array[AABB] = []
var occupe_murs: Array[AABB] = []
var _mats := {}
var _gi: Array[VoxelGI] = []
var _faits := {}
var _ia: GDScript = null
var _journal: PackedStringArray = []
var _etapes: Array = []
var _ei := 0
var _et_t := 0.0
var _chemin := PackedVector3Array()
var _ci := 0
var _bloque_pos := Vector3.ZERO
var _bloque_t := 0.0
var _replans := 0
var _restaure_n := 0
var _perf_zones := {}
var _perf: MesurePerf
var _t0 := 0


# ================================================================ à remplir par le niveau

func construire() -> void:
	pass


## Autoloads lus par chemin (les scripts restent compilables dans les tests « -s »).
func _reg() -> Node:
	return get_node("/root/Reglages")


func lignes_intro() -> Array:
	return []


func cadrages() -> Dictionary:
	return {}


func etapes_parcours() -> Array:
	return []


func apres_restauration() -> void:
	pass


# ================================================================ chargement

## Chargement en plusieurs images derrière un écran animé (la fenêtre ne gèle jamais longtemps) :
## 1. préchargement en parallèle (fils) des ressources notées au chargement précédent
##    (user://cache/precharge_niveau<N>.txt) ; 2. construction ; 3. éclairage global : chaque zone
##    VoxelGI est relue depuis le cache (user://cache/gi/, clé = empreinte de la géométrie + version)
##    ou cuite puis enregistrée ; les petits objets (déchets, câbles, cartons…) ne sont pas voxélisés
##    (ils reçoivent quand même l'éclairage global) ; 4. navigation, joueur, gardes ; 5. préchauffage
##    des écrans (polices, styles) ; puis `pret`. En mode test et vidéo, tout se fait dans _ready.
func _ready() -> void:
	_t0 = Time.get_ticks_msec()
	process_physics_priority = -10
	set_process(false)
	set_physics_process(false)
	set_process_unhandled_input(false)
	var a := OS.get_cmdline_user_args()
	if a.size() > 0 and a[0].begins_with("niveau"):    # « -- niveau<N> … » lu par l'écran-titre
		a = a.slice(1)
	if a.size() > 0:
		mode = a[0]
	if a.size() > 1:
		sortie = a[1]
	if a.size() > 2:
		vue = a[2]
	if mode_force != "":
		mode = mode_force
	_synchrone = mode == "test" or mode == "video" or DisplayServer.get_name() == "headless"
	var jeu := get_node("/root/Jeu")
	if mode != "jeu":
		jeu.sans_disque = true
	if mode == "perf" and sortie != "":
		_reg().valeurs["qualite"] = int(sortie)
	if mode != "jeu" or jeu.niveau_actuel != numero or jeu.point_controle.is_empty():
		jeu.commencer_niveau(numero)
	if ResourceLoader.exists(IA):
		_ia = load(IA) as GDScript
	get_viewport().use_occlusion_culling = true
	# au tout début du niveau (jeu réel), le carton d'introduction est opaque : la première image 3D
	# (compilation des pipelines, ~1,5 s) se fait derrière lui plutôt que sous l'écran de chargement
	var chauffe_3d := not (mode == "jeu" and str(jeu.point_controle.get("id", "debut")) == "debut")
	if OS.get_environment("DM_CHAUFFE_3D") == "0":     # mesure du chargement vu en jeu réel
		chauffe_3d = false
	if not _synchrone:
		get_viewport().disable_3d = true
		chargement = EcranChargement.new()
		add_child(chargement)
		await _image()
		await _image()
	var t_pre := Time.get_ticks_msec()
	await _precharger()
	t_pre = Time.get_ticks_msec() - t_pre
	_avancer(0.15)

	rendu = RenduNiveau.new()
	rendu.name = "Rendu"
	rendu.zone = zone_rendu
	add_child(rendu)
	structure = _noeud("Structure")
	structure.add_to_group("nav_geo")
	decor = _noeud("Decor")
	lumieres = _noeud("Lumieres")
	gameplay = _noeud("Gameplay")
	kit_portes = KitDecor.new()
	kit_portes.name = "Portes"
	kit_portes.graine = 77
	kit_portes.add_to_group("nav_geo")    # les battants ouverts comptent comme obstacles
	decor.add_child(kit_portes)
	var t_construire := Time.get_ticks_msec()
	construire()
	t_construire = Time.get_ticks_msec() - t_construire
	_avancer(0.45)
	await _image()
	KitDecor.marquer(structure)
	KitDecor.marquer(decor)
	_fondu_lumieres()
	var t_gi := Time.get_ticks_msec()
	await _cuire_gi()
	t_gi = Time.get_ticks_msec() - t_gi
	_avancer(0.85)
	var t_nav := Time.get_ticks_msec()
	_cuire_nav()
	t_nav = Time.get_ticks_msec() - t_nav
	await _image()

	joueur = (load("res://scenes/joueur/joueur.tscn") as PackedScene).instantiate()
	joueur.pilote_auto = mode != "jeu"
	add_child(joueur)
	joueur.effet.saccades = mode == "jeu" or mode == "video"
	joueur.mort.connect(_sur_mort)
	gardes_noeud = _noeud("Gardes")
	ecrans = EcransNiveau.new()
	ecrans.auto = mode != "jeu"
	if mode == "photo":
		ecrans.auto_lecture = 60.0      # la capture montre l'écran de lecture
	add_child(ecrans)
	ecrans.reprendre_point.connect(_recharger_point)
	ecrans.menu_principal.connect(_vers_menu)
	ecrans.fin_continuer.connect(_vers_menu)
	ecrans.ouvert_change.connect(_sur_ecran)
	radio = RadioFaucon.new()
	radio.name = "Radio"
	radio.effet = joueur.effet
	add_child(radio)
	for d in documents:
		d.ramasse.connect(_sur_document)
	for o in otages:
		o.libere.connect(_sur_otage_libere)
		o.tue.connect(_sur_otage_tue)
	var t_gardes := Time.get_ticks_msec()
	_restaurer(jeu.point_controle)
	t_gardes = Time.get_ticks_msec() - t_gardes
	FxSang.prechauffer(self, joueur.global_position + Vector3(0, 1.4, -0.6))
	if chauffe_3d:
		get_viewport().disable_3d = false
	if not _synchrone and OS.get_environment("DM_SANS_PRECHAUFFE") == "":
		# écrans (pause, options, documents, mort, score) dessinés une image sous le rideau :
		# polices rastérisées et styles compilés avant le jeu (sinon à-coup à la 1re ouverture)
		ecrans.prechauffer(documents.map(func(d: DocumentNiveau) -> String: return tr(d.cle_texte)))
		var echantillon := "ABCDEFGHIJKLMNOPQRSTUVWXYZ abcdefghijklmnopqrstuvwxyz 0123456789 àâçéèêëîïôùûœ ÀÉÈÇ «»…’'-:;,.!?()"
		joueur.effet.sous_titre(echantillon, 1.0)
		joueur.effet.aide(echantillon)
		await _image()
		await _image()
		ecrans.fin_prechauffage()
		joueur.effet.sous_titre("")
		joueur.effet.aide(joueur._texte_aide)
		await _image()
	_ecrire_manifeste()
	temps_chargement = (Time.get_ticks_msec() - _t0) / 1000.0
	_noter("chargement %.2f s (préchargement %d ms, %d ressources ; construction %d ms ; VoxelGI %d ms, %s ; navigation %d ms ; %d gardes en %d ms, %d lumières)" % [temps_chargement, t_pre, _precharges.size(), t_construire, t_gi, _info_gi, t_nav, gardes.size(), t_gardes, lumieres.find_children("*", "Light3D", true, false).size()])
	est_pret = true
	get_viewport().disable_3d = false
	set_process(true)
	set_physics_process(true)
	set_process_unhandled_input(true)
	if chargement:
		chargement.fermer()
		chargement = null
	if OS.get_environment("TRACE_IMAGES") != "":
		var tr_i: Node = load("res://scripts/test/trace_images.gd").new()
		tr_i.name = "TraceImages"
		add_child(tr_i)
	pret.emit()

	match mode:
		"jeu":
			if str(jeu.point_controle.get("id", "debut")) == "debut":
				joueur.pilote_auto = true
				ecrans.intro(lignes_intro())
				ecrans.intro_finie.connect(_debut_jeu, CONNECT_ONE_SHOT)
			else:
				_debut_jeu()
		"parcours", "perf":
			_etapes = etapes_parcours()
			if mode == "perf":
				_perf = MesurePerf.new()
				_perf.etiquette = "niveau_%d parcours" % numero
				_perf.fichier = "res://logs/perf_niveau%d.txt" % numero
				add_child(_perf)
		"video":
			_etapes = etapes_video()
			joueur.effet.saccades = true
	if mode == "perf" and vue == "menus":
		_tester_menus()


## Laisse passer une image (écran de chargement animé) ; rien en mode synchrone.
func _image() -> void:
	if _synchrone:
		return
	await get_tree().process_frame


func _avancer(f: float) -> void:
	if chargement:
		chargement.avancer(f)


## Cache livré avec le jeu (res://data/cache/) : écrit quand la variable d'environnement
## DM_CACHE_RES est définie (hors jeu exporté), à faire juste avant un export pour que le premier
## lancement soit rapide lui aussi. Sinon tout vit dans user://cache/.
const CACHE_LIVRE := "res://data/cache/"


func _fichier_manifeste(livre := false) -> String:
	return (CACHE_LIVRE if livre else CACHE) + "precharge_niveau%d.txt" % numero


static func _ecrire_cache_livre() -> bool:
	return OS.get_environment("DM_CACHE_RES") != "" and not OS.has_feature("template")


## Lance en parallèle (fils) le chargement des ressources notées au chargement précédent, puis les
## garde en mémoire : construire() les retrouve dans le cache de ressources de Godot.
func _precharger() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var fichier := _fichier_manifeste()
	if not FileAccess.file_exists(fichier):
		fichier = _fichier_manifeste(true)
		if not FileAccess.file_exists(fichier):
			return
	var f := FileAccess.open(fichier, FileAccess.READ)
	if f == null:
		return
	var chemins: PackedStringArray = []
	while not f.eof_reached():
		var c := f.get_line().strip_edges()
		if c != "" and ResourceLoader.exists(c):
			if ResourceLoader.load_threaded_request(c, "", true) == OK:
				chemins.append(c)
	var restants := chemins.duplicate()
	var n := float(maxi(1, chemins.size()))
	while not restants.is_empty():
		var suivants: PackedStringArray = []
		for c in restants:
			var st := ResourceLoader.load_threaded_get_status(c)
			if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				suivants.append(c)
			elif st == ResourceLoader.THREAD_LOAD_LOADED:
				var r := ResourceLoader.load_threaded_get(c)
				if r:
					_precharges.append(r)
		restants = suivants
		_avancer(0.15 * (1.0 - restants.size() / n))
		if not restants.is_empty():
			if _synchrone:
				OS.delay_msec(2)
			else:
				await get_tree().process_frame


## Note les ressources (scènes, textures, shaders, sons) utilisées par le niveau, pour les précharger
## en parallèle la fois suivante.
func _ecrire_manifeste() -> void:
	if DisplayServer.get_name() == "headless" or mode == "test":
		return
	var vus := {}
	var ajouter := func(r: Resource) -> void:
		if r == null:
			return
		var p := r.resource_path
		if p.begins_with("res://") and not p.contains("::"):
			vus[p] = true
	var matieres: Array[Material] = []
	for n in find_children("*", "", true, false):
		if n.scene_file_path != "":
			vus[n.scene_file_path] = true
		if n is GeometryInstance3D:
			var gi := n as GeometryInstance3D
			matieres.append(gi.material_override)
			matieres.append(gi.material_overlay)
			if n is MeshInstance3D and (n as MeshInstance3D).mesh:
				var mi := n as MeshInstance3D
				ajouter.call(mi.mesh)
				for s in mi.mesh.get_surface_count():
					matieres.append(mi.get_surface_override_material(s))
					matieres.append(mi.mesh.surface_get_material(s))
		elif n is Decal:
			for k in Decal.TEXTURE_MAX:
				ajouter.call((n as Decal).get_texture(k))
		elif n is AudioStreamPlayer3D:
			ajouter.call((n as AudioStreamPlayer3D).stream)
		elif n is AudioStreamPlayer:
			ajouter.call((n as AudioStreamPlayer).stream)
	var faits := {}
	while not matieres.is_empty():
		var m: Material = matieres.pop_back()
		if m == null or faits.has(m):
			continue
		faits[m] = true
		ajouter.call(m)
		matieres.append(m.next_pass)
		if m is BaseMaterial3D:
			for k in BaseMaterial3D.TEXTURE_MAX:
				ajouter.call((m as BaseMaterial3D).get_texture(k))
		elif m is ShaderMaterial and (m as ShaderMaterial).shader:
			var sm := m as ShaderMaterial
			ajouter.call(sm.shader)
			for u in sm.shader.get_shader_uniform_list():
				var v = sm.get_shader_parameter(u["name"])
				if v is Resource:
					ajouter.call(v)
	DirAccess.make_dir_recursive_absolute(CACHE)
	var cibles := [_fichier_manifeste()]
	if _ecrire_cache_livre():
		DirAccess.make_dir_recursive_absolute(CACHE_LIVRE)
		cibles.append(_fichier_manifeste(true))
	for c in cibles:
		var f := FileAccess.open(c, FileAccess.WRITE)
		if f:
			for p in vus:
				f.store_line(p)


func _noeud(nom: String) -> Node3D:
	var n := Node3D.new()
	n.name = nom
	add_child(n)
	return n


func _debut_jeu() -> void:
	if mode == "jeu":
		joueur.pilote_auto = false
		joueur.capturer_souris(true)
	debut_niveau()


## Appelé quand le joueur prend la main (après le carton d'introduction) : première réplique, etc.
func debut_niveau() -> void:
	pass


func _noter(s: String) -> void:
	var ligne := "[%6.2f s] %s" % [t, s]
	_journal.append(ligne)
	if mode != "jeu":
		print(ligne)


# ================================================================ construction : pièces

func mat(cle: String, tex: String, echelle := 0.4, teinte := Color.WHITE, o := {}) -> Material:
	if not _mats.has(cle):
		_mats[cle] = KitDecor.materiau(tex, echelle, teinte, o)
	return _mats[cle]


## Pavé statique (collision couche 1, méta « materiau »).
func boite(parent: Node3D, taille: Vector3, pos: Vector3, m: Material, materiau := "beton", ombre := true) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.collision_layer = COUCHE_MONDE
	sb.collision_mask = 0
	sb.set_meta("materiau", materiau)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = taille
	mi.mesh = bm
	mi.material_override = m
	if not ombre:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sb.add_child(mi)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = taille
	cs.shape = sh
	sb.add_child(cs)
	sb.position = pos
	parent.add_child(sb)
	return sb


func _occulteur(parent: Node3D, taille: Vector3, pos: Vector3) -> void:
	if taille.x < 0.6 and taille.z < 0.6:
		return
	var oi := OccluderInstance3D.new()
	var bo := BoxOccluder3D.new()
	bo.size = taille * Vector3(1, 0.98, 1)
	oi.occluder = bo
	oi.position = pos
	parent.add_child(oi)


## Pièce dont `b` est l'intérieur (sol à b.position.y). Murs, sol et plafond sont À L'EXTÉRIEUR de la
## boîte (épaisseur EP) : deux pièces séparées de 2 × EP partagent un mur double sans recouvrement.
## o : ouvertures [{cote: "n" (z min) | "s" (z max) | "e" (x max) | "o" (x min), c: position le long du
## mur (monde), l: largeur, h: hauteur}], sol, mur, plafond (Material ; plafond null = à ciel ouvert),
## soubassement (Material, hauteur « soub_h »), materiau_sol, reverb (bus), ambiance (nom de son),
## ambiance_db, murs_absents (côtés sans mur).
func piece(nom: String, b: AABB, o := {}) -> Node3D:
	var n := Node3D.new()
	n.name = nom
	structure.add_child(n)
	var y0 := b.position.y
	var h := b.size.y
	var cx := b.get_center().x
	var cz := b.get_center().z
	var sol: Material = o.get("sol")
	var mur: Material = o.get("mur")
	var g := hash(nom) % 997
	boite(n, Vector3(b.size.x + 2 * EP, 0.2, b.size.z + 2 * EP), Vector3(cx, y0 - 0.1, cz), sol, o.get("materiau_sol", "beton"))
	if o.has("plafond") and o["plafond"] != null:
		boite(n, Vector3(b.size.x + 2 * EP, 0.2, b.size.z + 2 * EP), Vector3(cx, y0 + h + 0.1, cz), o["plafond"])
	var ouv: Array = o.get("ouvertures", [])
	var absents: Array = o.get("murs_absents", [])
	for cote in ["n", "s", "e", "o"]:
		if cote in absents:
			continue
		var liste: Array = []
		for op in ouv:
			if op["cote"] == cote:
				liste.append(op)
		var mv := KitDecor.varier(mur, g + ["n", "s", "e", "o"].find(cote) * 13)
		if cote == "n" or cote == "s":
			var z := b.position.z - EP / 2 if cote == "n" else b.end.z + EP / 2
			_mur(n, "x", z, b.position.x - EP, b.end.x + EP, y0, h, liste, mv, o)
		else:
			var x := b.end.x + EP / 2 if cote == "e" else b.position.x - EP / 2
			_mur(n, "z", x, b.position.z, b.end.z, y0, h, liste, mv, o)
	if o.has("reverb"):
		zone_reverb(nom, b, o["reverb"])
	if o.has("ambiance"):
		ambiance(o["ambiance"], b.get_center() + Vector3(0, h * 0.3, 0), o.get("ambiance_db", -14.0), max(b.size.x, b.size.z) * 0.9)
	return n


## Mur le long d'un axe (« x » : mur à z fixe ; « z » : mur à x fixe), découpé autour des ouvertures.
func _mur(n: Node3D, axe: String, fixe: float, debut: float, fin: float, y0: float, h: float, ouv: Array, m: Material, o: Dictionary) -> void:
	ouv.sort_custom(func(a, b2) -> bool: return a["c"] < b2["c"])
	var segs: Array = []   # [début, fin, bas, haut]
	var cur := debut
	for op in ouv:
		var l: float = op.get("l", 1.0)
		var hh: float = op.get("h", 2.1)
		var a0: float = op["c"] - l / 2.0
		var a1: float = op["c"] + l / 2.0
		if a0 > cur:
			segs.append([cur, a0, 0.0, h])
		if hh < h:
			segs.append([a0, a1, hh, h])
		cur = a1
	if fin > cur:
		segs.append([cur, fin, 0.0, h])
	for s in segs:
		var lg: float = s[1] - s[0]
		var hy: float = s[3] - s[2]
		if lg < 0.01 or hy < 0.01:
			continue
		var milieu: float = (s[0] + s[1]) / 2.0
		var taille := Vector3(lg, hy, EP) if axe == "x" else Vector3(EP, hy, lg)
		var pos := Vector3(milieu, y0 + s[2] + hy / 2.0, fixe) if axe == "x" else Vector3(fixe, y0 + s[2] + hy / 2.0, milieu)
		boite(n, taille, pos, m)
		_occulteur(n, taille, pos)
		# soubassement peint (côté intérieur), pas sur les linteaux
		if o.has("soubassement") and s[2] == 0.0:
			var sh: float = o.get("soub_h", 1.15)
			var interieur := 1.0
			var b: AABB = o.get("_aabb", AABB())
			var t2 := Vector3(lg, sh, 0.03) if axe == "x" else Vector3(0.03, sh, lg)
			var dec := Vector3.ZERO
			# le soubassement se colle à la face intérieure : on cherche le côté vers le centre de la pièce
			if o.has("_centre"):
				var c: Vector3 = o["_centre"]
				interieur = sign((c.z if axe == "x" else c.x) - fixe)
			dec = Vector3(0, 0, interieur * (EP / 2 + 0.015)) if axe == "x" else Vector3(interieur * (EP / 2 + 0.015), 0, 0)
			boite(n, t2, Vector3(pos.x, y0 + sh / 2.0, pos.z) + dec, o["soubassement"])


## Ajoute le centre de la pièce aux options (soubassement du bon côté) puis construit.
func salle(nom: String, b: AABB, o := {}) -> Node3D:
	o["_centre"] = b.get_center()
	o["_aabb"] = b
	return piece(nom, b, o)


## Ouverture standard (porte : 1 × 2,1 m ; passage : 1,6 × 2,4 m).
static func ouv(cote: String, c: float, l := 1.0, h := 2.1) -> Dictionary:
	return {"cote": cote, "c": c, "l": l, "h": h}


# ================================================================ construction : objets

## Modèle Poly Haven (gltf) avec boîte de collision ; `enfant` garde une seule variante des modèles
## modulaires. La zone au sol est réservée (l'habillage n'y pose rien).
func modele(nom: String, pos: Vector3, rot_y := 0.0, enfant := "", collision := true, materiau := "bois", echelle := 1.0, parent: Node3D = null) -> Node3D:
	var chemin := "res://assets/decor/models/%s/%s.gltf" % [nom, nom]
	if not ResourceLoader.exists(chemin):
		chemin = chemin.replace(".gltf", ".glb")
	var n: Node3D = (load(chemin) as PackedScene).instantiate()
	(parent if parent else structure).add_child(n)
	if enfant != "":
		for c in n.get_children():
			if c is Node3D:
				if c.name == enfant:
					(c as Node3D).position = Vector3.ZERO
				else:
					c.free()
	n.position = pos
	n.rotation_degrees.y = rot_y
	n.scale = Vector3.ONE * echelle
	var boite_l := AABB()
	var premier := true
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var bb: AABB = n.global_transform.affine_inverse() * (mi as MeshInstance3D).global_transform * (mi as MeshInstance3D).get_aabb()
		boite_l = bb if premier else boite_l.merge(bb)
		premier = false
	if collision and not premier:
		var sb := StaticBody3D.new()
		sb.collision_layer = COUCHE_MONDE
		sb.set_meta("materiau", materiau)
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = boite_l.size
		cs.shape = sh
		cs.position = boite_l.get_center()
		sb.add_child(cs)
		n.add_child(sb)
	if not premier:
		occupe.append((n.global_transform * boite_l).grow(0.15))
	return n


## Conteneur maritime 20 pieds (6,06 × 2,59 × 2,44 m), longueur selon Z local. `ouvert` : creux, portes
## grandes ouvertes côté +Z (le joueur en sort au début du niveau).
func conteneur(pos: Vector3, rot_y: float, teinte: Color, ouvert := false) -> Node3D:
	var n := Node3D.new()
	n.name = "Conteneur"
	n.position = pos
	n.rotation_degrees.y = rot_y
	structure.add_child(n)
	var m := KitDecor.varier(mat("conteneur", "container_side", 0.55, Color.WHITE, {"tex2": "rusty_painted_metal", "echelle2": 0.6, "part_second": 0.28, "salete": 0.6, "variation": 0.2, "relief": 1.6}), int(pos.x * 7 + pos.z * 3), 0.0)
	if m is ShaderMaterial:
		(m as ShaderMaterial).set_shader_parameter("teinte", teinte)
	const L := 6.06
	const HC := 2.59
	const LA := 2.44
	if not ouvert:
		boite(n, Vector3(LA, HC, L), Vector3(0, HC / 2, 0), m, "metal")
	else:
		var e := 0.05
		boite(n, Vector3(LA, e, L), Vector3(0, e / 2, 0), m, "metal")                    # plancher
		boite(n, Vector3(LA, e, L), Vector3(0, HC - e / 2, 0), m, "metal")               # toit
		boite(n, Vector3(e, HC, L), Vector3(-LA / 2 + e / 2, HC / 2, 0), m, "metal")
		boite(n, Vector3(e, HC, L), Vector3(LA / 2 - e / 2, HC / 2, 0), m, "metal")
		boite(n, Vector3(LA, HC, e), Vector3(0, HC / 2, -L / 2 + e / 2), m, "metal")      # fond
		# portes ouvertes à plat contre les côtés
		for s in [-1.0, 1.0]:
			var p := boite(n, Vector3(e, HC - 0.1, LA / 2), Vector3(s * (LA / 2 + 0.08), HC / 2, L / 2 + LA / 4), m, "metal")
			p.rotation_degrees.y = 0.0
	var g := n.global_transform
	occupe.append(AABB(g * Vector3(-LA / 2, 0, -L / 2), Vector3.ZERO).expand(g * Vector3(LA / 2, HC, L / 2)).grow(0.2))
	return n


## Carton ondulé (texture du modèle Poly Haven « Cardboard Box 01 », plaquée en triplanaire), 3 teintes.
func _carton(k: int) -> Material:
	var cle := "carton_%d" % (k % 3)
	if not _mats.has(cle):
		var m := StandardMaterial3D.new()
		var base := "res://assets/decor/models/cardboard_box_01/textures/cardboard_box_01_"
		m.albedo_texture = load(base + "diff_1k.jpg")
		m.albedo_color = [Color(0.85, 0.8, 0.72), Color(0.7, 0.62, 0.52), Color(0.95, 0.9, 0.82)][k % 3]
		m.normal_enabled = true
		m.normal_texture = load(base + "nor_gl_1k.jpg")
		m.roughness = 0.9
		m.uv1_triplanar = true
		m.uv1_scale = Vector3.ONE * 1.6
		m.uv1_offset = Vector3(0.13 * k, 0.37 * k, 0.0)
		_mats[cle] = m
	return _mats[cle]


## Palette chargée (palette en contreplaqué + cartons ou caisses), obstacle bas : bon couvert.
func palette(pos: Vector3, rot_y := 0.0, charge := "cartons", hauteur := 2) -> Node3D:
	var n := Node3D.new()
	n.name = "Palette"
	n.position = pos
	n.rotation_degrees.y = rot_y
	structure.add_child(n)
	var bois := mat("palette", "plywood", 1.2, Color(0.62, 0.55, 0.45), {"salete": 0.1, "variation": 0.3})
	boite(n, Vector3(1.2, 0.14, 1.0), Vector3(0, 0.07, 0), bois, "bois")
	var y := 0.14
	if charge == "cartons":
		for i in hauteur:
			boite(n, Vector3(1.16, 0.5, 0.96), Vector3(0, y + 0.25, 0), _carton(i + int(absf(pos.x) * 3.0)), "carton")
			y += 0.5
		# film étirable, un peu brillant
		var film := StandardMaterial3D.new()
		film.albedo_color = Color(0.8, 0.82, 0.85, 0.18)
		film.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		film.roughness = 0.15
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(1.19, y - 0.14, 0.99)
		mi.mesh = bm
		mi.material_override = film
		mi.position = Vector3(0, 0.14 + (y - 0.14) / 2, 0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(mi)
	elif charge == "caisses":
		modele("wooden_military_crate", Vector3.ZERO, 0, "", true, "bois", 1.0, n).position = Vector3(0, y, 0)
	var g := n.global_transform
	occupe.append(AABB(g * Vector3(-0.6, 0, -0.5), Vector3.ZERO).expand(g * Vector3(0.6, y, 0.5)).grow(0.15))
	return n


func lampe(type: String, pos: Vector3, panne := "aucune", rot_y := 0.0, energie := 1.0, portee := 0.0, ombres := true) -> Lampe:
	var l := Lampe.new()
	l.type = type
	l.panne = panne
	l.energie = energie
	l.portee = portee
	l.ombres = ombres
	l.position = pos
	l.rotation_degrees.y = rot_y
	l.graine = int(abs(pos.x) * 37 + abs(pos.z) * 101) + 7
	lumieres.add_child(l)
	occupe_murs.append(AABB(pos - Vector3(0.7, 0.7, 0.7), Vector3(1.4, 1.4, 1.4)))
	return l


## Porte abîmée du kit dans une ouverture (centre de l'ouverture au sol, axe du mur : « x » = mur à z
## fixe, « z » = mur à x fixe). ouverture en degrés (0 fermée, ~90 grande ouverte).
func porte(centre: Vector3, axe: String, ouverture := 88.0, teinte := Color(0.6, 0.66, 0.62)) -> Node3D:
	var p: Node3D
	if axe == "x":
		p = kit_portes.porte(centre + Vector3(-0.46, 0, 0), 0.0, ouverture, teinte)
	else:
		p = kit_portes.porte(centre + Vector3(0, 0, 0.46), 90.0, ouverture, teinte)
	occupe_murs.append(AABB(centre - Vector3(0.8, 0, 0.8), Vector3(1.6, 2.6, 1.6)))
	occupe.append(AABB(centre - Vector3(1.1, 0, 1.1), Vector3(2.2, 2.5, 2.2)))
	return p


## Habille une pièce (KitDecor) : AABB monde ; `tourne` = couloir selon X (le kit travaille selon Z).
func habiller(b: AABB, graine: int, o := {}, tourne := false) -> KitDecor:
	var k := KitDecor.new()
	k.graine = graine
	k.name = "Kit_%d" % graine
	if tourne:
		k.rotation_degrees.y = 90.0
	var vers_local := func(a: AABB) -> AABB:
		if not tourne:
			return a
		# rotation de 90° : x_monde = z_local, z_monde = -x_local
		return AABB(Vector3(-a.end.z, a.position.y, a.position.x), Vector3(a.size.z, a.size.y, a.size.x))
	for a in occupe:
		if a.intersects(b.grow(0.5)):
			k.evite.append(vers_local.call(a))
	for a in occupe_murs:
		if a.intersects(b.grow(0.8)):
			k.evite_murs.append(vers_local.call(a))
	decor.add_child(k)
	k.couloir(vers_local.call(b), o)
	return k


## Brume et rebonds : relais vers RenduNiveau (aucune modification du module de rendu).
func brume(b: AABB, densite := 0.06, couleur := Color(0.7, 0.7, 0.68)) -> void:
	rendu.brume(b, densite, couleur)


func rebond(pos: Vector3, couleur: Color, energie := 0.12, portee := 3.0) -> void:
	rendu.rebond(pos, couleur, energie, portee)


# ================================================================ zones

func zone(nom: String, b: AABB, rappel: Callable) -> Area3D:
	var a := Area3D.new()
	a.name = nom
	a.collision_layer = 0
	a.collision_mask = COUCHE_JOUEUR
	a.monitorable = false
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = b.size
	cs.shape = sh
	a.add_child(cs)
	a.position = b.get_center()
	a.body_entered.connect(func(corps: Node3D) -> void:
		if corps is Joueur:
			rappel.call())
	gameplay.add_child(a)
	return a


## Zone déclenchée une seule fois (mémorisée dans les points de contrôle).
func zone_unique(nom: String, b: AABB, rappel: Callable) -> Area3D:
	return zone(nom, b, func() -> void:
		if nom in zones_faites:
			return
		zones_faites.append(nom)
		rappel.call())


func zone_reverb(nom: String, b: AABB, bus: String) -> void:
	zone("Rev_" + nom, b, func() -> void:
		zone_actuelle = nom
		if joueur:
			joueur.bus_reverb = bus)


func point_controle(id: String, b: AABB) -> void:
	zone("PC_" + id, b, func() -> void:
		if id in points_faits or fini or joueur.est_mort:
			return
		points_faits.append(id)
		get_node("/root/Jeu").enregistrer_point(id, joueur.vers_dict(), etat_monde())
		ecrans.notifier(tr("PC_ATTEINT"))
		_noter("point de contrôle " + id))


## Réplique radio déclenchée une fois en entrant dans une zone.
func zone_radio(cle: String, b: AABB, touches: Array = []) -> void:
	zone_unique("Radio_" + cle, b, func() -> void: radio.dire(cle, touches))


func ambiance(nom: String, pos: Vector3, volume_db: float, portee: float) -> void:
	var s0 := load("res://assets/sons/%s.wav" % nom) as AudioStreamWAV
	if s0 == null:
		return
	var s: AudioStreamWAV = s0.duplicate()
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_begin = 0
	s.loop_end = int(s.get_length() * s.mix_rate)
	var p := AudioStreamPlayer3D.new()
	p.stream = s
	p.volume_db = volume_db
	p.unit_size = portee * 0.35
	p.max_distance = portee
	p.bus = "Ambiance"
	p.autoplay = true
	p.position = pos
	gameplay.add_child(p)


# ================================================================ gameplay : objets

func point_garde(nom: String, pos: Vector3, rot_y: float, variante: int, animation := "Pistol_Idle", patrouille: Array = []) -> Marker3D:
	var m := Marker3D.new()
	m.name = nom
	m.position = pos
	m.rotation_degrees.y = rot_y
	m.set_meta("variante", variante)
	m.set_meta("animation", animation)
	m.set_meta("patrouille", patrouille)
	m.add_to_group("spawn_garde")
	gameplay.add_child(m)
	occupe.append(AABB(pos - Vector3(0.5, 0, 0.5), Vector3(1, 2, 1)))
	return m


func couvert(pos: Vector3) -> Marker3D:
	var m := Marker3D.new()
	m.name = "Couvert"
	m.position = pos
	m.add_to_group("couvert")
	gameplay.add_child(m)
	return m


func otage(id: String, pos: Vector3, rot_y: float, fuite: Array[Vector3]) -> Otage:
	var o := Otage.new()
	o.id = id
	o.name = id
	o.position = pos
	o.rotation_degrees.y = rot_y
	o.fuite = fuite
	gameplay.add_child(o)
	otages.append(o)
	occupe.append(AABB(pos - Vector3(0.6, 0, 0.6), Vector3(1.2, 1.5, 1.2)))
	return o


func document(id: String, forme: String, pos: Vector3, rot_y: float, cle_titre: String, cle_texte: String) -> DocumentNiveau:
	var d := DocumentNiveau.new()
	d.id = id
	d.name = id
	d.forme = forme
	d.cle_titre = cle_titre
	d.cle_texte = cle_texte
	d.position = pos
	d.rotation_degrees.y = rot_y
	gameplay.add_child(d)
	documents.append(d)
	return d


# ================================================================ lumière, navigation

## Les lampes lointaines s'éteignent en fondu (performances : peu d'ombres à calculer à la fois).
func _fondu_lumieres() -> void:
	for l in find_children("*", "Light3D", true, false):
		var li := l as Light3D
		li.distance_fade_enabled = true
		li.distance_fade_begin = 26.0
		li.distance_fade_shadow = 15.0
		li.distance_fade_length = 6.0


## Petits objets hors voxélisation (voir TAILLE_GI_MIN) ; renvoie les maillages qui restent voxélisés
## avec leur boîte monde.
func _maillages_gi() -> Array:
	var garde: Array = []
	for n in find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or mi.gi_mode != GeometryInstance3D.GI_MODE_STATIC or not mi.is_visible_in_tree():
			continue
		var bb: AABB = mi.global_transform * mi.get_aabb()
		var t := [bb.size.x, bb.size.y, bb.size.z]
		t.sort()
		if t[2] < TAILLE_GI_MIN or t[1] < EPAISSEUR_GI_MIN:
			mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			continue
		garde.append([mi, bb])
	# MultiMesh (décor regroupé : fret, habillage) : comptent aussi dans la cuisson, donc dans la clé du cache
	for n in find_children("*", "MultiMeshInstance3D", true, false):
		var mmi := n as MultiMeshInstance3D
		if mmi.multimesh == null or mmi.multimesh.mesh == null or mmi.gi_mode != GeometryInstance3D.GI_MODE_STATIC or not mmi.is_visible_in_tree():
			continue
		garde.append([mmi, mmi.global_transform * mmi.multimesh.get_aabb()])
	return garde


## Empreinte de ce qui compte pour une zone VoxelGI : forme, place, couleur et émission des maillages.
func _cle_gi(b: AABB, subdiv: int, maillages: Array) -> String:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_MD5)
	h.update(var_to_bytes([VERSION_GI, numero, b, subdiv, Engine.get_version_info()["hex"]]))
	for e in maillages:
		var bb: AABB = e[1]
		if not bb.intersects(b):
			continue
		var gi_n: GeometryInstance3D = e[0]
		var mesh: Mesh
		var info: Array
		if gi_n is MultiMeshInstance3D:
			var mm := (gi_n as MultiMeshInstance3D).multimesh
			mesh = mm.mesh
			info = [gi_n.global_transform, mm.instance_count, mesh.get_aabb(), mesh.get_surface_count(), hash(mm.buffer)]
		else:
			mesh = (gi_n as MeshInstance3D).mesh
			info = [gi_n.global_transform, (gi_n as MeshInstance3D).get_aabb(), mesh.get_surface_count()]
		for s in mesh.get_surface_count():
			info.append(mesh.surface_get_array_len(s) if mesh is ArrayMesh else 0)
			var m: Material = gi_n.material_override if gi_n.material_override else (mesh.surface_get_material(s) if gi_n is MultiMeshInstance3D else (gi_n as MeshInstance3D).get_active_material(s))
			if m is BaseMaterial3D:
				var bm := m as BaseMaterial3D
				var tex := bm.albedo_texture
				info.append([bm.albedo_color, tex.resource_path if tex else "", bm.emission_enabled, bm.emission if bm.emission_enabled else Color.BLACK])
			elif m is ShaderMaterial:
				info.append((m as ShaderMaterial).shader.resource_path if (m as ShaderMaterial).shader else "")
		h.update(var_to_bytes(info))
	return h.finish().hex_encode()


func _cuire_gi() -> void:
	if DisplayServer.get_name() == "headless" or int(_reg().get_v("qualite")) == 0:
		return
	var maillages := _maillages_gi()
	DirAccess.make_dir_recursive_absolute(CACHE + "gi")
	var relues := 0
	var cuites := 0
	var i := 0
	for b in zones_gi:
		var gi := VoxelGI.new()
		gi.name = "VoxelGI_%d" % _gi.size()
		gi.size = b.size + Vector3(0.4, 0.4, 0.4)
		gi.subdiv = VoxelGI.SUBDIV_128 if max(b.size.x, b.size.z) > 35.0 else VoxelGI.SUBDIV_64
		add_child(gi)
		gi.global_position = b.get_center()
		var prefixe := "n%d_z%d_" % [numero, i]
		var cle := prefixe + _cle_gi(AABB(gi.global_position - gi.size / 2.0, gi.size), gi.subdiv, maillages)
		var chemins := [CACHE + "gi/" + cle + ".res", CACHE_LIVRE + "gi/" + cle + ".res"]
		var d: VoxelGIData = null
		for c in chemins:
			if ResourceLoader.exists(c):
				d = ResourceLoader.load(c, "VoxelGIData", ResourceLoader.CACHE_MODE_IGNORE) as VoxelGIData
				if d:
					break
		if d:
			relues += 1
			gi.data = d
		else:
			cuites += 1
			d = VoxelGIData.new()
			gi.data = d
			_regler_gi(d)
			gi.bake(self)
			_regler_gi(gi.data)
			_nettoyer_cache_gi(prefixe)
			ResourceSaver.save(gi.data, chemins[0], ResourceSaver.FLAG_COMPRESS)
			if _ecrire_cache_livre():
				_nettoyer_cache_gi(prefixe, CACHE_LIVRE + "gi")
				DirAccess.make_dir_recursive_absolute(CACHE_LIVRE + "gi")
				ResourceSaver.save(gi.data, chemins[1], ResourceSaver.FLAG_COMPRESS)
		_regler_gi(gi.data)
		_gi.append(gi)
		i += 1
		_avancer(0.45 + 0.4 * i / float(zones_gi.size()))
		await _image()
	_info_gi = "%d zones relues du cache, %d cuites, %d maillages voxélisés" % [relues, cuites, maillages.size()]
	_reg().change.connect(func() -> void:
		for g in _gi:
			g.visible = int(_reg().get_v("qualite")) >= 1)


func _regler_gi(d: VoxelGIData) -> void:
	d.energy = rendu.gi_energie
	d.propagation = 0.75
	d.bias = 1.5
	d.normal_bias = 0.0
	d.dynamic_range = 4.0
	d.interior = true
	d.use_two_bounces = true


## Efface les anciennes cuissons d'une zone (géométrie changée) : le cache ne grossit pas.
func _nettoyer_cache_gi(prefixe: String, dossier := CACHE + "gi") -> void:
	var dir := DirAccess.open(dossier)
	if dir == null:
		return
	for f in dir.get_files():
		if f.begins_with(prefixe):
			dir.remove(f)


func _cuire_nav() -> void:
	nav = NavigationRegion3D.new()
	nav.name = "Navigation"
	var nm := NavigationMesh.new()
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = COUCHE_MONDE
	nm.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_GROUPS_WITH_CHILDREN
	nm.geometry_source_group_name = &"nav_geo"
	nm.cell_size = 0.1
	nm.cell_height = 0.1
	nm.agent_radius = 0.3
	nm.agent_height = 1.75
	nm.agent_max_climb = 0.3
	nm.agent_max_slope = 40.0
	# seule la tranche basse compte (pas de navigation sur les toits des conteneurs ni les plafonds)
	nm.filter_baking_aabb = AABB(Vector3(zone_rendu.position.x - 1.0, -0.5, zone_rendu.position.z - 1.0), Vector3(zone_rendu.size.x + 2.0, 2.4, zone_rendu.size.z + 2.0))
	nav.navigation_mesh = nm
	add_child(nav)
	var carte := get_world_3d().navigation_map
	NavigationServer3D.map_set_cell_size(carte, 0.1)
	NavigationServer3D.map_set_cell_height(carte, 0.1)
	nav.bake_navigation_mesh(false)


# ================================================================ gardes et état du monde

func _faire_garde(m: Marker3D) -> CorpsGarde:
	var g := CorpsGarde.new()
	g.name = "Garde_" + m.name
	g.variante = "garde_%d" % clampi(int(m.get_meta("variante", 1)), 1, 4)
	g.animation = str(m.get_meta("animation", "Pistol_Idle"))
	g.arme = true
	g.graine = (hash(m.name) & 0xffff) + 1
	g.transform = m.global_transform
	gardes_noeud.add_child(g)
	g.mort.connect(func(_g: CorpsGarde) -> void: _sur_garde_mort(m.name))
	if _ia != null and (mode == "jeu"):
		var patrouille: Array = []
		for p in m.get_meta("patrouille", []):
			patrouille.append(p)
		_ia.call("equiper", g, patrouille)
	return g


func _sur_garde_mort(id: String) -> void:
	if not id in tues:
		tues.append(id)
	_noter("garde %s tué" % id)
	garde_tue(id)


func garde_tue(_id: String) -> void:
	pass


func etat_monde() -> Dictionary:
	return {"tues": tues.duplicate(), "points": points_faits.duplicate(), "zones": zones_faites.duplicate()}


## Remet le monde dans l'état d'un point de contrôle (ou du début) : gardes, otages, documents, joueur.
func _restaurer(p: Dictionary) -> void:
	_restaure_n += 1
	var jeu := get_node("/root/Jeu")
	var monde: Dictionary = p.get("monde", {})
	tues.clear()
	for s in monde.get("tues", []):
		tues.append(str(s))
	points_faits.clear()
	for s in monde.get("points", []):
		points_faits.append(str(s))
	zones_faites.clear()
	for s in monde.get("zones", []):
		zones_faites.append(str(s))
	# gardes : ceux tués avant le point restent à terre (ou absents), les autres repartent de zéro
	for m in get_tree().get_nodes_in_group("spawn_garde"):
		var id := String((m as Node).name)
		var g: CorpsGarde = gardes.get(id)
		if id in tues:
			if g != null and is_instance_valid(g) and g.vivant:
				g.queue_free()
				gardes.erase(id)
			continue
		if g != null and is_instance_valid(g):
			gardes_noeud.remove_child(g)
			g.queue_free()
		gardes[id] = _faire_garde(m as Marker3D)
	var score: Score = jeu.score
	for o in otages:
		o.reinitialiser(score.otages_liberes.has(o.id))
	for d in documents:
		d.reinitialiser(score.documents.has(d.id))
	if ecrans:
		ecrans.oublier_documents(score.documents)
	var jd: Dictionary = p.get("joueur", {})
	if jd.is_empty():
		joueur.depuis_dict({"pos": [depart.origin.x, depart.origin.y, depart.origin.z], "lacet": rad_to_deg(depart.basis.get_euler().y), "tangage": -4.0})
	else:
		joueur.depuis_dict(jd)
		# on ne repart jamais à court : au moins les munitions de départ (avis du propriétaire, 30/11)
		joueur.arme.garantir_minimum(2)
		joueur._emettre_munitions()
	if radio:
		radio.vider()
	echoue = false
	apres_restauration()


func _sur_mort() -> void:
	_noter("joueur mort")
	get_tree().create_timer(2.2).timeout.connect(func() -> void:
		joueur.capturer_souris(false)
		ecrans.mort(tr("MORT_TITRE"), tr("MORT_TEXTE")))


func _sur_otage_tue(o: Otage) -> void:
	if echoue or fini:
		return
	echoue = true
	_noter("otage %s tué : échec" % o.id)
	joueur.pilote_auto = true
	joueur.capturer_souris(false)
	get_tree().create_timer(1.6).timeout.connect(func() -> void:
		ecrans.mort(tr("ECHEC_TITRE"), tr("ECHEC_OTAGE")))


func _recharger_point() -> void:
	var jeu := get_node("/root/Jeu")
	if echoue:
		var morts: int = jeu.score.morts_joueur
		jeu.score.depuis_dict(jeu.point_controle.get("score", {}))   # pas une mort du joueur
		jeu.score.morts_joueur = morts
	else:
		jeu.joueur_mort()
	# les gardes sont recréés : on le fait derrière un rideau noir, l'à-coup ne se voit pas
	var rideau: EcranChargement = null
	if not _synchrone:
		rideau = EcranChargement.new()
		add_child(rideau)
		rideau.rideau()
		await _image()
	_restaurer(jeu.point_controle)
	_noter("rechargement au point « %s »" % str(jeu.point_controle.get("id", "?")))
	if rideau:
		await _image()
		await _image()
		rideau.fermer(0.5)
	if mode == "jeu":
		joueur.pilote_auto = false
		if not ecrans.ouvert():
			joueur.capturer_souris(true)


func _sur_otage_libere(o: Otage) -> void:
	get_node("/root/Jeu").otage_libere(o.id)
	var s: Score = get_node("/root/Jeu").score
	ecrans.notifier(tr("OTAGE_LIBERE") % [s.otages_liberes.size(), s.otages_total])
	_noter("otage %s libéré" % o.id)
	otage_libere(o)


func otage_libere(_o: Otage) -> void:
	pass


func _sur_document(d: DocumentNiveau) -> void:
	var s: Score = get_node("/root/Jeu").score
	ecrans.ajouter_document(d.id, tr(d.cle_titre), tr(d.cle_texte))
	ecrans.notifier(tr("DOC_TROUVE") % [s.documents.size(), s.documents_total])
	_noter("document %s trouvé" % d.id)
	document_lu(d)
	ecrans.lire(tr(d.cle_titre), tr(d.cle_texte))


func document_lu(_d: DocumentNiveau) -> void:
	pass


## Fin du niveau (voiture, sortie…) : score, campagne, niveau suivant débloqué.
func terminer() -> void:
	if fini or joueur.est_mort:
		return
	fini = true
	var jeu := get_node("/root/Jeu")
	var s: Score = jeu.score
	jeu.terminer_niveau()
	_noter("fin du niveau : %d points, note %s, %d tués, %d/%d otages, %d/%d documents, %.0f s" % [s.points(), s.note(), s.tues, s.otages_liberes.size(), s.otages_total, s.documents.size(), s.documents_total, s.temps])
	joueur.pilote_auto = true
	joueur.capturer_souris(false)
	radio.vider()
	ecrans.fin(lignes_score(s), tr("SCORE_NOTE") % s.note())


static func lignes_score(s: Score) -> Array:
	var tm := int(s.temps)
	return [
		[TranslationServer.translate("SCORE_PRECISION"), "%d %%  (%d / %d)" % [roundi(s.precision() * 100.0), s.touches, s.tirs]],
		[TranslationServer.translate("SCORE_TUES"), str(s.tues)],
		[TranslationServer.translate("SCORE_TEMPS"), "%d:%02d" % [tm / 60, tm % 60]],
		[TranslationServer.translate("SCORE_OTAGES"), "%d / %d" % [s.otages_liberes.size(), s.otages_total]],
		[TranslationServer.translate("SCORE_DOCUMENTS"), "%d / %d" % [s.documents.size(), s.documents_total]],
		[TranslationServer.translate("SCORE_MORTS"), str(s.morts_joueur)],
		[TranslationServer.translate("SCORE_POINTS"), str(s.points())],
	]


func _vers_menu() -> void:
	get_tree().paused = false
	joueur.capturer_souris(false)
	get_tree().change_scene_to_file("res://scenes/menus/titre.tscn")


func _sur_ecran(ouvert: bool) -> void:
	if mode != "jeu":
		return
	if ouvert:
		joueur.capturer_souris(false)
	elif not fini and not joueur.est_mort and not echoue:
		joueur.capturer_souris(true)


func _unhandled_input(ev: InputEvent) -> void:
	if mode != "jeu" or fini or ecrans.intro_en_cours():
		return
	if ev.is_action_pressed("pause"):
		ecrans.ouvrir_pause()
		get_viewport().set_input_as_handled()
	elif ev.is_action_pressed("documents") and not joueur.est_mort:
		ecrans.liste_documents()
		get_viewport().set_input_as_handled()
	elif ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not ecrans.ouvert():
		joueur.capturer_souris(true)


# ================================================================ boucle

func _process(delta: float) -> void:
	if not fini and not joueur.est_mort and not echoue and not ecrans.intro_en_cours():
		get_node("/root/Jeu").score.temps += delta
	if _perf and zone_actuelle != "":
		if not _perf_zones.has(zone_actuelle):
			_perf_zones[zone_actuelle] = []
		if t > 2.0:
			(_perf_zones[zone_actuelle] as Array).append(delta)      # Array : référence (un Packed serait copié)
		if mode == "perf":
			joueur.sante.pv = SanteJoueur.PV_MAX


func _physics_process(delta: float) -> void:
	t += delta
	match mode:
		"photo":
			_photo()
		"parcours", "perf", "video":
			_suivre_etapes(delta)


func _une_fois(cle: String) -> bool:
	if _faits.has(cle):
		return false
	_faits[cle] = true
	return true


# ================================================================ captures et parcours automatique

## Oriente le regard vers un point, à vitesse limitée (degrés par pas physique).
func viser_vers(p: Vector3, vitesse := 3.0) -> float:
	var d := p - joueur.camera.global_position
	var lacet_v := atan2(-d.x, -d.z)
	var tangage_v := atan2(d.y, Vector2(d.x, d.z).length())
	var dx := rad_to_deg(wrapf(joueur.lacet - lacet_v, -PI, PI))
	var dy := rad_to_deg(joueur.tangage - tangage_v)
	joueur.tourner(clamp(dx, -vitesse, vitesse), clamp(dy, -vitesse, vitesse))
	return absf(dx) + absf(dy)


func placer_joueur(pos: Vector3, lacet_deg: float, tangage_deg := -4.0) -> void:
	joueur.global_position = pos
	joueur.velocity = Vector3.ZERO
	joueur.lacet = deg_to_rad(lacet_deg)
	joueur.tangage = deg_to_rad(tangage_deg)
	joueur.rotation.y = joueur.lacet


func _photo() -> void:
	var c: Dictionary = cadrages().get(vue, {})
	if c.is_empty() and vue.begins_with("pos="):
		c = _cadrage_libre(vue)
	if c.is_empty():
		if _une_fois("inconnu"):
			push_error("cadrage inconnu : " + vue + " (connus : " + ", ".join(cadrages().keys()) + ")")
			get_tree().quit(1)
		return
	joueur.auto_axes = Vector2.ZERO
	joueur.auto_tenu.clear()
	if _une_fois("place"):
		placer_joueur(c["pos"], c.get("lacet", 0.0), c.get("tangage", -4.0))
		if c.has("prep"):
			(c["prep"] as Callable).call()
	if c.has("regard"):
		viser_vers(c["regard"], 4.0)
	if c.has("chaque"):
		(c["chaque"] as Callable).call()
	# minuterie qui tourne aussi jeu en pause : la capture d'un écran de lecture (qui met en pause)
	# se fait quand même à l'heure
	if _une_fois("minuterie_capture"):
		get_tree().create_timer(maxf(0.1, float(c.get("attente", 3.0)) - t), true).timeout.connect(func() -> void:
			if _une_fois("capture"):
				_capturer())


## Cadrage donné en argument : « pos=x,y,z:regard=x,y,z[:attente=s] » (contrôles ponctuels).
static func _cadrage_libre(v: String) -> Dictionary:
	var c := {"attente": 3.5}
	for morceau in v.split(":"):
		var kv := morceau.split("=")
		if kv.size() != 2:
			continue
		var n := kv[1].split_floats(",")
		if kv[0] == "attente":
			c["attente"] = float(kv[1])
		elif n.size() == 3:
			c[kv[0]] = Vector3(n[0], n[1], n[2])
	return c if c.has("pos") else {}


## Mode « perf <q> menus » : ouvre et ferme pause, options, liste et lecture de document (à-coups).
func _tester_menus() -> void:
	var attendre := func(s: float) -> void:
		await get_tree().create_timer(s, true).timeout
	await attendre.call(2.5)
	_noter("menus : pause")
	ecrans.ouvrir_pause()
	await attendre.call(0.6)
	_noter("menus : options")
	ecrans.ouvrir_options()
	await attendre.call(0.6)
	ecrans.fermer_pause()
	await attendre.call(0.6)
	_noter("menus : documents")
	ecrans.liste_documents()
	await attendre.call(0.6)
	ecrans.fermer_liste()
	await attendre.call(0.6)
	_noter("menus : lecture")
	if not documents.is_empty():
		ecrans.lire(tr(documents[0].cle_titre), tr(documents[0].cle_texte))
	await attendre.call(1.5)
	ecrans.fermer_lecture()
	_noter("menus : fin")


func _capturer() -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(sortie)
	print("CAPTURE ", sortie, "  joueur ", joueur.global_position.snapped(Vector3.ONE * 0.01), " lacet %.0f° tangage %.0f°" % [rad_to_deg(joueur.lacet), rad_to_deg(joueur.tangage)])
	_quitter()


## Étapes : {aller: Vector3, courir: bool} · {interagir: Node} · {attendre: s} · {regarder: Vector3, duree}
## · {mourir: true} · {teleporter: Vector3, lacet} · {tirer: Node3D (point visé)} · {appel: Callable}
## · {verifier: Callable → "" si bon, sinon le problème} · {fin: true}
func _suivre_etapes(delta: float) -> void:
	var j := joueur
	j.auto_axes = Vector2.ZERO
	j.auto_tenu.clear()
	if _ei >= _etapes.size():
		if _une_fois("fin_etapes"):
			_finir_parcours(true, "")
		return
	if get_tree().paused:
		return
	var e: Dictionary = _etapes[_ei]
	_et_t += delta
	var suivante := false
	if e.has("aller"):
		suivante = _aller(e["aller"], e.get("courir", true), float(e.get("rayon", 0.6)))
	elif e.has("interagir"):
		var cible: Node3D = e["interagir"]
		var point: Vector3 = cible.global_position + Vector3(0, float(e.get("haut", 0.1)), 0)
		viser_vers(point, 5.0)
		if j.cible_interaction() == cible:
			j.auto_appui["interagir"] = true
			_noter("interaction avec %s" % cible.name)
			suivante = true
		elif _et_t > 5.0:
			_finir_parcours(false, "interaction impossible avec %s (cible vue : %s)" % [cible.name, str(j.cible_interaction())])
			return
	elif e.has("attendre"):
		suivante = _et_t >= float(e["attendre"])
	elif e.has("regarder"):
		viser_vers(e["regarder"], float(e.get("vitesse", 3.0)))
		if e.has("viser"):
			j.auto_tenu["viser"] = true
		suivante = _et_t >= float(e.get("duree", 1.0))
	elif e.has("tirer"):
		var cible3: Vector3 = e["tirer"]
		j.auto_tenu["viser"] = true
		var ecart := viser_vers(cible3, 2.5)
		if (_et_t > 0.5 and ecart < 0.8) or _et_t > 1.6:
			j.auto_appui["tirer"] = true
			suivante = true
	elif e.has("mourir"):
		if not e.has("_avant"):
			_noter("test : le joueur meurt (rechargement attendu)")
			var avant := _restaure_n
			e["_avant"] = avant
			j.recevoir_degats(999.0)
		elif _restaure_n > int(e.get("_avant", 0)) and not j.est_mort:
			_noter("rechargé : joueur en %s" % str(j.global_position.snapped(Vector3.ONE * 0.1)))
			suivante = true
		elif _et_t > 8.0:
			_finir_parcours(false, "pas de rechargement après la mort")
			return
	elif e.has("teleporter"):
		placer_joueur(e["teleporter"], float(e.get("lacet", 0.0)), float(e.get("tangage", -4.0)))
		suivante = true
	elif e.has("appel"):
		(e["appel"] as Callable).call()
		suivante = true
	elif e.has("verifier"):
		var pb: String = (e["verifier"] as Callable).call()
		if pb != "":
			_finir_parcours(false, pb)
			return
		_noter("vérifié : " + str(e.get("nom", "")))
		suivante = true
	elif e.has("fin"):
		suivante = true
	if suivante:
		_ei += 1
		_et_t = 0.0
		_chemin = PackedVector3Array()
		_replans = 0


func _aller(but: Vector3, courir: bool, rayon: float) -> bool:
	var j := joueur
	var pos := j.global_position
	if Vector2(pos.x - but.x, pos.z - but.z).length() < rayon:
		return true
	var carte := get_world_3d().navigation_map
	if _chemin.is_empty():
		_chemin = NavigationServer3D.map_get_path(carte, pos, but, true)
		_ci = 0
		_bloque_pos = pos
		_bloque_t = 0.0
		if _chemin.is_empty():
			if _et_t > 3.0:
				_finir_parcours(false, "aucun chemin de %s vers %s" % [str(pos.snapped(Vector3.ONE * 0.1)), str(but)])
			return false
	while _ci < _chemin.size() - 1 and Vector2(_chemin[_ci].x - pos.x, _chemin[_ci].z - pos.z).length() < 0.35:
		_ci += 1
	var p := _chemin[_ci]
	var d := p - pos
	d.y = 0
	if d.length() < 0.05:
		d = but - pos
		d.y = 0
	var lacet_v := atan2(-d.x, -d.z)
	var dx := rad_to_deg(wrapf(j.lacet - lacet_v, -PI, PI))
	j.tourner(clamp(dx, -7.0, 7.0), clamp((rad_to_deg(j.tangage) + 4.0), -2.0, 2.0))
	if absf(dx) < 40.0:
		j.auto_axes = Vector2(0, 1)
		if courir:
			j.auto_tenu["courir"] = true
	# blocage : moins de 0,4 m en 2,5 s → nouveau chemin ; trois fois → échec
	_bloque_t += get_physics_process_delta_time()
	if _bloque_t > 2.5:
		if pos.distance_to(_bloque_pos) < 0.4:
			_replans += 1
			_noter("bloqué en %s, nouveau chemin (%d) ; chemin %s, point %d, lacet %.0f°" % [str(pos.snapped(Vector3.ONE * 0.1)), _replans, str(Array(_chemin).map(func(v: Vector3) -> Vector3: return v.snapped(Vector3.ONE * 0.1))), _ci, rad_to_deg(j.lacet)])
			if _replans >= 3:
				_finir_parcours(false, "bloqué en %s vers %s" % [str(pos.snapped(Vector3.ONE * 0.1)), str(but)])
				return false
			_chemin = PackedVector3Array()
		_bloque_pos = pos
		_bloque_t = 0.0
	return false


func _finir_parcours(reussi: bool, probleme: String) -> void:
	if _faits.has("parcours_fini"):
		return
	_faits["parcours_fini"] = true
	if mode == "video":
		_quitter()
		return
	_noter(("PARCOURS RÉUSSI" if reussi else "PARCOURS ÉCHOUÉ : " + probleme) + " — étape %d / %d" % [_ei, _etapes.size()])
	var nom := "res://logs/%s_niveau%d.txt" % [mode, numero]
	if mode == "perf":
		_ecrire_perf()
	var f := FileAccess.open(nom if mode == "parcours" else "res://logs/parcours_perf_niveau%d.txt" % numero, FileAccess.WRITE)
	if f:
		f.store_string("\n".join(_journal) + "\n")
		f.close()
	if not reussi:
		push_error("parcours échoué : " + probleme)
		# diagnostic : ce qui touche le joueur
		var q := PhysicsShapeQueryParameters3D.new()
		var sp := SphereShape3D.new()
		sp.radius = 0.7
		q.shape = sp
		q.transform = Transform3D(Basis.IDENTITY, joueur.global_position + Vector3(0, 0.9, 0))
		q.collision_mask = COUCHE_MONDE
		for r in get_world_3d().direct_space_state.intersect_shape(q, 16):
			var c: Node = r["collider"]
			print("  obstacle proche : ", c.get_path(), "  ", (c as Node3D).global_position if c is Node3D else "")
	_quitter(0 if reussi else 1)


func _ecrire_perf() -> void:
	_perf.ecrire()
	var lignes: PackedStringArray = []
	for z in _perf_zones:
		var arr: Array = _perf_zones[z]
		if arr.size() < 20:
			continue
		var tri := PackedFloat32Array(arr)
		tri.sort()
		var somme := 0.0
		for x in tri:
			somme += x
		var n1 := maxi(1, tri.size() / 100)
		var lent := 0.0
		for i in n1:
			lent += tri[tri.size() - 1 - i]
		lignes.append("  zone %-14s images=%5d  moyenne=%6.1f i/s  1%%bas=%6.1f i/s" % [z, tri.size(), tri.size() / somme, n1 / lent])
	var f := FileAccess.open(_perf.fichier, FileAccess.READ_WRITE if FileAccess.file_exists(_perf.fichier) else FileAccess.WRITE)
	if f:
		f.seek_end()
		f.store_line("  chargement %.2f s" % temps_chargement)
		for l in lignes:
			f.store_line(l)
	for l in lignes:
		print(l)


## Étapes de la vidéo (extraits) : par défaut, celles du parcours.
func etapes_video() -> Array:
	return etapes_parcours()


func _quitter(code := 0) -> void:
	set_physics_process(false)
	get_tree().paused = false
	joueur.set_process(false)
	joueur.set_physics_process(false)
	for n in get_tree().root.find_children("*", "", true, false):
		if n is AudioStreamPlayer or n is AudioStreamPlayer3D:
			n.stop()
			n.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().quit(code)
