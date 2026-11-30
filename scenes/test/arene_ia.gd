extends Node3D
## Arène de test de l'IA des gardes : caisses-couverts, mur, navmesh cuit à l'exécution, 3 gardes
## (un posté, deux en patrouille) et un « joueur fantôme » scripté qui se montre, tire, se cache.
## Vue de dessus fixe, étiquettes de phase au-dessus des gardes, traçantes des tirs.
##   godot --path . res://scenes/test/arene_ia.tscn                   (scénario en boucle)
##   … -- video        (15 s puis quitte ; avec --write-movie x.avi --fixed-fps 30)
##   … -- perf         (6 gardes actifs, 12 s, résultat dans logs/ia_perf.txt)
##   … -- sol <png>    (garde touché à la jambe qui tire assis : capture au 2e tir, vue de côté)

const DUREE_VIDEO := 15.0
const CACHETTE := Vector3(-6.0, 0.0, 2.0)
const EXPOSE := Vector3(-6.0, 0.0, -3.6)

var mode := ""
var t := 0.0
var gardes: Array[CorpsGarde] = []
var ias: Array[IaGarde] = []
var etiquettes := {}
var fantome: CharacterBody3D
var nav: NavigationRegion3D
var perf: MesurePerf
var _traits: Array = []
var _evts_faits := {}


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	mode = args[0] if args.size() > 0 else ""
	set_meta("lumiere_ambiante", 0.6)
	_environnement()
	_construire_decor()
	nav.bake_navigation_mesh(false)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_fantome()
	if mode == "sol":
		_mode_sol()
		return
	_ajouter_garde("garde_2", Vector3(4.0, 0, -3.0), -PI / 2, [])
	_ajouter_garde("garde_1", Vector3(1.0, 0, 3.5), PI / 2, [Vector3(1.0, 0, 3.5), Vector3(6.0, 0, 3.5), Vector3(6.0, 0, 6.0)])
	_ajouter_garde("garde_3", Vector3(0.0, 0, -7.0), PI / 2, [Vector3(0.0, 0, -7.0), Vector3(6.5, 0, -7.0)])
	if mode == "perf":
		_ajouter_garde("garde_4", Vector3(7.0, 0, -1.0), -PI / 2, [])
		_ajouter_garde("garde_1", Vector3(8.5, 0, -4.0), PI, [Vector3(8.5, 0, -4.0), Vector3(8.5, 0, 5.0)])
		_ajouter_garde("garde_3", Vector3(-1.0, 0, 6.5), PI, [Vector3(-1.0, 0, 6.5), Vector3(4.0, 0, 6.5)])
		_trait(Vector3(0, 0.5, 0), Vector3(0.5, 0.5, 0))   # traçante de l'arène compilée d'avance (outil, pas le jeu)
		perf = MesurePerf.new()
		perf.fichier = "res://logs/ia_perf.txt"
		perf.etiquette = "arene_ia 6 gardes"
		add_child(perf)
		if OS.has_environment("TRACE_IMAGES"):
			add_child(load("res://scenes/test/trace_ia.gd").new())


func _environnement() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.08, 0.08, 0.09)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.56, 0.6)
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	we.environment = env
	add_child(we)
	var soleil := DirectionalLight3D.new()
	soleil.rotation_degrees = Vector3(-62, 30, 0)
	soleil.light_energy = 1.1
	soleil.shadow_enabled = true
	add_child(soleil)
	var cam := Camera3D.new()
	cam.fov = 50.0
	add_child(cam)
	cam.global_position = Vector3(0.5, 10.5, 7.0)
	cam.look_at(Vector3(0.5, 0.0, -1.8))
	cam.current = true


func _materiau(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.9
	return m


func _boite(parent: Node, taille: Vector3, pos: Vector3, mat: Material) -> void:
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	sb.collision_mask = 0
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = taille
	cs.shape = b
	sb.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = taille
	mi.mesh = bm
	mi.material_override = mat
	sb.add_child(mi)
	parent.add_child(sb)
	sb.position = pos + Vector3.UP * taille.y * 0.5


func _construire_decor() -> void:
	nav = NavigationRegion3D.new()
	var nm := NavigationMesh.new()
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = 1
	nm.agent_radius = 0.35
	nm.agent_height = 1.75
	nm.agent_max_climb = 0.25
	nm.cell_size = 0.25
	nm.cell_height = 0.25
	nav.navigation_mesh = nm
	add_child(nav)
	var sol := _materiau(Color(0.32, 0.31, 0.29))
	var mur := _materiau(Color(0.45, 0.43, 0.4))
	var caisse := _materiau(Color(0.42, 0.3, 0.18))
	_boite(nav, Vector3(24, 0.2, 20), Vector3(1, -0.2, -0.5), sol)
	# murs extérieurs bas (lisibles de dessus)
	_boite(nav, Vector3(24, 1.0, 0.3), Vector3(1, 0, -10.5), mur)
	_boite(nav, Vector3(24, 1.0, 0.3), Vector3(1, 0, 9.5), mur)
	_boite(nav, Vector3(0.3, 1.0, 20), Vector3(-11, 0, -0.5), mur)
	_boite(nav, Vector3(0.3, 1.0, 20), Vector3(13, 0, -0.5), mur)
	# mur derrière lequel se cache le fantôme
	_boite(nav, Vector3(0.4, 2.6, 6.0), Vector3(-4.3, 0, 1.0), mur)
	_boite(nav, Vector3(3.6, 2.6, 0.4), Vector3(-6.3, 0, 3.8), mur)
	# caisses-couverts (1,15 m)
	for p in [Vector3(1.5, 0, -2.5), Vector3(3.0, 0, 1.2), Vector3(-0.5, 0, 5.5), Vector3(5.5, 0, -0.8),
			Vector3(-1.5, 0, -0.5), Vector3(3.5, 0, -5.8), Vector3(7.5, 0, 2.0)]:
		_boite(nav, Vector3(1.2, 1.15, 1.2), p, caisse)


func _fantome() -> void:
	fantome = FantomeIa.new()
	fantome.name = "Fantome"
	add_child(fantome)
	(fantome as FantomeIa).a_tire.connect(_trait)
	fantome.global_position = CACHETTE


func _ajouter_garde(variante: String, pos: Vector3, rot: float, ronde: Array) -> void:
	var g := CorpsGarde.new()
	g.variante = variante
	g.animation = "Cmu_Attente"
	g.graine = 100 + gardes.size()
	add_child(g)
	g.global_position = pos
	g.rotation.y = rot
	var ia := IaGarde.equiper(g, ronde)
	ia.a_tire.connect(_trait)
	var nom := "%s#%d" % [variante, gardes.size()]
	# print_verbose : un print() par changement de phase coûtait jusqu'à 250 ms (console Windows)
	ia.phase_changee.connect(func(a: int, n: int) -> void:
		print_verbose("t=%5.2f  %s  %s -> %s  [%s]" % [t, nom, a, n, ia.chemin]))
	g.touche.connect(func(_g, zone: int, deg: float, r: int) -> void:
		print_verbose("t=%5.2f  %s  touché zone %d (%.0f) réaction %d" % [t, nom, zone, deg, r]))
	gardes.append(g)
	ias.append(ia)
	if mode == "perf":
		return   # mesure de l'IA seule : pas d'étiquettes (le tracé des glyphes à la volée fausse la mesure)
	var l := Label3D.new()
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.font_size = 72
	l.outline_size = 18
	l.pixel_size = 0.006
	l.no_depth_test = true
	l.fixed_size = false
	add_child(l)
	etiquettes[g] = l


func _trait(depart: Vector3, arrivee: Vector3, couleur := Color(1.0, 0.85, 0.3)) -> void:
	var mi := MeshInstance3D.new()
	var im := ImmediateMesh.new()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = couleur
	im.surface_begin(Mesh.PRIMITIVE_LINES, m)
	im.surface_add_vertex(depart)
	im.surface_add_vertex(arrivee)
	im.surface_end()
	mi.mesh = im
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_traits.append([mi, 0.18])


func _process(delta: float) -> void:
	t += delta
	for e in _traits.duplicate():
		e[1] -= delta
		if e[1] <= 0.0:
			(e[0] as Node).queue_free()
			_traits.erase(e)
	for i in gardes.size():
		var g := gardes[i]
		if not is_instance_valid(g):
			continue
		if not etiquettes.has(g):
			continue
		var l: Label3D = etiquettes[g]
		var cle := EtatGarde.nom_phase(ias[i].etat.phase)
		if not g.vivant:
			cle = "IA_MORT"
		elif g.a_terre:
			cle = "IA_A_TERRE"
		l.text = tr(cle)
		l.modulate = [Color(0.7, 1, 0.7), Color(1, 1, 0.4), Color(1, 0.7, 0.3), Color(1, 0.3, 0.25), Color(0.5, 0.8, 1), Color(0.8, 0.8, 0.8)][ias[i].etat.phase]
		if not g.vivant:
			l.modulate = Color(0.6, 0.6, 0.6)
		l.global_position = g.global_position + Vector3.UP * 2.3
	_scenario()
	if OS.has_environment("IA_TRACE") and int(t * 30.0) % 30 == 0:
		var l := "t=%.1f" % t
		for i in gardes.size():
			var g := gardes[i]
			l += "  [%s %s v=%.2f %s]" % [ias[i].chemin, str(g.global_position.snapped(Vector3(0.1, 0.1, 0.1))), g.velocity.length(), g.anim.current_animation]
		print(l)
	if mode == "video" and t >= DUREE_VIDEO:
		var bilan := "bilan : fantôme touché %d fois ; tirs" % (fantome as FantomeIa).touches
		for ia in ias:
			bilan += " %d" % ia.tirs
		print(bilan)
		get_tree().quit()
	if mode == "perf" and t >= 12.0:
		perf.ecrire()
		get_tree().quit()


var _sol_tirs := 0


func _mode_sol() -> void:
	fantome.global_position = Vector3(-6.0, 0, -3.6)
	fantome.aller(Vector3(-6.0, 0, -3.6))
	_ajouter_garde("garde_2", Vector3(0.5, 0, -2.2), -PI / 2 - 0.25, [])
	var g := gardes[0]
	var cam := get_viewport().get_camera_3d()
	cam.fov = 40.0
	cam.global_position = Vector3(1.0, 1.0, 1.2)
	cam.look_at(Vector3(-0.4, 0.5, -2.4))
	(etiquettes[g] as Node).queue_free()
	etiquettes.erase(g)
	await get_tree().create_timer(1.0).timeout
	(fantome as FantomeIa).tirer_sur(g, "thigh_l")
	ias[0].a_tire.connect(func(_a, _b) -> void:
		_sol_tirs += 1
		if _sol_tirs == 2:
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			var sortie := OS.get_cmdline_user_args()[1] if OS.get_cmdline_user_args().size() > 1 else "res://captures/ia/sol.png"
			img.save_png(sortie)
			print("CAPTURE ", sortie, " t=%.2f" % t)
			get_tree().quit())
	await get_tree().create_timer(15.0).timeout
	get_tree().quit()


## Script du fantôme : se montre, tire (une balle dans la jambe d'un garde en vue), se cache.
func _scenario() -> void:
	var f := fantome as FantomeIa
	if f == null or mode == "sol":
		return
	var tt := fmod(t, 30.0) if mode == "" else t
	if mode == "perf":
		# va-et-vient permanent entre cachette et découvert, tirs réguliers
		var phase := fmod(t, 6.0)
		f.aller(EXPOSE if phase < 3.0 else CACHETTE)
		if phase > 1.8 and phase < 2.0 and not _evts_faits.has(int(t / 6.0)):
			_evts_faits[int(t / 6.0)] = true
			f.tirer_sur(_garde_visible(), "spine_02")
		return
	if tt < 1.5:
		f.aller(CACHETTE)
	elif tt < 8.3:
		f.aller(EXPOSE)
	else:
		f.aller(CACHETTE)
	if tt > 4.8 and not _evts_faits.has("jambe"):
		_evts_faits["jambe"] = true
		f.tirer_sur(_garde_visible(), "thigh_l")
	if tt > 6.6 and not _evts_faits.has("rate"):
		_evts_faits["rate"] = true
		f.tirer_sur(_garde_visible(), "")
	if mode == "" and tt < 0.1 and _evts_faits.size() > 0:
		_evts_faits.clear()


func _garde_visible() -> CorpsGarde:
	var meilleur: CorpsGarde = null
	var dmin := INF
	for g in gardes:
		if not is_instance_valid(g) or not g.vivant or g.a_terre:
			continue
		var de := fantome.global_position + Vector3.UP * 1.5
		var q := PhysicsRayQueryParameters3D.create(de, g.global_position + Vector3.UP * 1.0, 1)
		if not get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			continue
		var d := de.distance_to(g.global_position)
		if d < dmin:
			dmin = d
			meilleur = g
	return meilleur
