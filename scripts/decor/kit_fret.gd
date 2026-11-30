class_name KitFret
extends Node3D
## Objets de fret pour les niveaux (aéroport, entrepôts) : conteneurs maritimes et aériens, palettes
## chargées (cartons étiquetés, film, sangles, filets, sacs), rayonnages chargés, chariots, barrières,
## bureaux encombrés, panneaux muraux et marquages au sol en espagnol.
##
## Les maillages répétés sont regroupés en MultiMesh par tranche de 12 m (frustum et occlusion) ; les
## collisions sont de simples boîtes ajoutées à `niveau.structure` (navigation cuite à l'exécution),
## et les zones au sol sont réservées dans `niveau.occupe` (l'habillage KitDecor les évite).
## Modèles : tools/blender/build_fret.py ; textures : tools/make_panneaux_fret.py.
##
## Usage (dans construire(), avant l'habillage) : `var f := KitFret.new(); f.niveau = self;
## decor.add_child(f)` puis `f.conteneur(...)`, `f.palette(...)`… et `f.finir()` à la fin.

const MOD := "res://assets/decor/models/"
const FRET := "res://assets/decor/gen/fret/"
const GEN := "res://assets/decor/gen/"
const TEX := "res://assets/decor/tex/"
const TRANCHE := 12.0
const GROS := ["rayonnage", "uld_ake", "chariot_colis", "big_bag"]

var niveau: NiveauBase
var rnd := RandomNumberGenerator.new()
var decals: KitDecor                ## décalques au sol (marquages) : kit sans habillage
var _pieces_cache := {}
var _lots := {}
var _mats := {}


func _ready() -> void:
	rnd.seed = 4217
	decals = KitDecor.new()
	decals.name = "Marquages"
	add_child(decals)


# ================================================================ matériaux

func _tex_mat(cle: String, tex: String, teinte: Color, echelle := 1.0, metal := -1.0, rug := 1.0, res := "2k") -> Material:
	if _mats.has(cle):
		return _mats[cle]
	var m := ORMMaterial3D.new()
	var base := TEX + "%s/%s_" % [tex, tex]
	m.albedo_texture = load(base + "diff_%s.jpg" % res)
	m.albedo_color = teinte
	m.orm_texture = load(base + "arm_%s.jpg" % res)
	m.normal_enabled = true
	m.normal_texture = load(base + "nor_gl_%s.jpg" % res)
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * echelle
	m.roughness = rug
	if metal >= 0.0:
		m.metallic = metal
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_mats[cle] = m
	return m


func _uni(cle: String, c: Color, rug := 0.7, metal := 0.0, emission := 0.0) -> Material:
	if _mats.has(cle):
		return _mats[cle]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rug
	m.metallic = metal
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = emission
	_mats[cle] = m
	return m


func _image(cle: String, tex: String, alpha := false, rug := 0.75, double := false) -> Material:
	if _mats.has(cle):
		return _mats[cle]
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(tex)
	m.roughness = rug
	if alpha:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.35
	if double:
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_mats[cle] = m
	return m


## Matériaux des modèles générés (tools/blender/build_fret.py), par nom de matériau.
func mat_fret(nom: String) -> Material:
	match nom:
		"acier":
			return _tex_mat("f_acier", "rusty_painted_metal", Color(0.42, 0.42, 0.43), 0.8, 0.5)
		"bois":
			return _tex_mat("f_bois", "plywood", Color(0.72, 0.64, 0.52), 1.4)
		"joint", "noir":
			return _uni("f_noir", Color(0.035, 0.035, 0.035), 0.85)
		"alu":
			var m := _tex_mat("f_alu", "rusty_painted_metal", Color(0.78, 0.79, 0.8), 0.6, 0.75, 0.8)
			(m as BaseMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED
			return m
		"rail":
			return _tex_mat("f_rail", "rusty_painted_metal", Color(0.3, 0.31, 0.32), 1.0, 0.7)
		"bache":
			var m := _tex_mat("f_bache", "hessian_230", Color(0.75, 0.32, 0.1), 2.0, 0.0, 1.0, "1k")
			(m as BaseMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED
			return m
		"bache_bleue":
			var m := _tex_mat("f_bache_b", "hessian_230", Color(0.12, 0.2, 0.36), 2.0, 0.0, 1.0, "1k")
			(m as BaseMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED
			return m
		"plaque":
			return _image("f_plaque", FRET + "plaque_uld.png")
		"montant":
			return _tex_mat("f_montant", "rusty_painted_metal", Color(0.2, 0.34, 0.6), 1.2, 0.4)
		"lisse":
			return _tex_mat("f_lisse", "rusty_painted_metal", Color(0.95, 0.42, 0.1), 1.2, 0.4)
		"galva":
			return _tex_mat("f_galva", "rusty_painted_metal", Color(0.62, 0.63, 0.62), 1.5, 0.8, 0.7)
		"toile":
			return _tex_mat("f_toile", "hessian_230", Color(0.5, 0.48, 0.43), 3.0, 0.0, 1.0, "1k")
		"toile_grise":
			return _tex_mat("f_toile_g", "hessian_230", Color(0.45, 0.48, 0.5), 3.0, 0.0, 1.0, "1k")
		"sangle":
			return _uni("f_sangle", Color(0.06, 0.08, 0.06), 0.8)
		"plastique":
			return _uni("f_plast", Color(0.36, 0.34, 0.29), 0.6)
		"ecran":
			return _image("f_ecran", FRET + "ecran_terminal.png", false, 0.15)
		"ceramique":
			return _uni("f_ceram", Color(0.85, 0.84, 0.8), 0.25)
		"cafe":
			return _uni("f_cafe", Color(0.05, 0.025, 0.01), 0.05)
		"verre":
			return _uni("f_verre", Color(0.35, 0.4, 0.38), 0.1, 0.2)
		"cendre":
			return _uni("f_cendre", Color(0.25, 0.24, 0.23), 1.0)
		"megot":
			return _uni("f_megot", Color(0.85, 0.6, 0.35), 0.9)
		"encreur":
			return _uni("f_encre", Color(0.1, 0.1, 0.25), 0.3)
		"touche":
			return _uni("f_touche", Color(0.3, 0.29, 0.26), 0.6)
		"plateau":
			return _tex_mat("f_plateau", "plywood", Color(0.38, 0.34, 0.3), 1.0)
	return null


# ================================================================ maillages et lots

## Pièces d'un modèle : [[Mesh (matériaux remplacés), Transform3D relatif, nom du nœud, noms des matériaux]].
func pieces(nom: String, remap := {}) -> Array:
	var cle := nom + str(remap)
	if _pieces_cache.has(cle):
		return _pieces_cache[cle]
	var chemin := MOD + "%s/%s.glb" % [nom, nom]
	if not ResourceLoader.exists(chemin):
		chemin = MOD + "%s/%s.gltf" % [nom, nom]
	var sc: Node3D = (load(chemin) as PackedScene).instantiate()
	var res := []
	for n in sc.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var xf := Transform3D.IDENTITY
		var p: Node = mi
		while p != sc:
			xf = (p as Node3D).transform * xf
			p = p.get_parent()
		var m: Mesh = mi.mesh
		var noms := PackedStringArray()
		var copie: Mesh = m
		var change := false
		for s in m.get_surface_count():
			var sm := m.surface_get_material(s)
			var nm := sm.resource_name if sm else ""
			noms.append(nm)
			if mat_fret(remap.get(nm, nm)) != null:
				change = true
		if change:
			copie = m.duplicate() as Mesh
			for s in copie.get_surface_count():
				var r := mat_fret(remap.get(noms[s], noms[s]))
				if r:
					copie.surface_set_material(s, r)
		res.append([copie, xf, String(mi.name), noms])
	sc.free()
	_pieces_cache[cle] = res
	return res


## Boîte englobante (repère du modèle) de toutes ses pièces.
func boite_modele(nom: String) -> AABB:
	var b := AABB()
	var premier := true
	for p in pieces(nom):
		var bb: AABB = (p[1] as Transform3D) * (p[0] as Mesh).get_aabb()
		b = bb if premier else b.merge(bb)
		premier = false
	return b


## Ajoute une instance d'un modèle aux lots (MultiMesh) : rien n'est créé avant finir().
func poser(nom: String, xf: Transform3D, ombre := true, remap := {}) -> void:
	var tr := int(floor(xf.origin.z / TRANCHE)) * 1000 + int(floor(xf.origin.x / TRANCHE))
	for p in pieces(nom, remap):
		var cle := "%s|%s|%s|%s|%d" % [nom, str(remap), p[2], ombre, tr]
		if not _lots.has(cle):
			_lots[cle] = [p[0], [], ombre]
		(_lots[cle][1] as Array).append(xf * (p[1] as Transform3D))


## Lot d'un maillage quelconque (quads d'étiquettes, boîtes…).
func poser_maillage(cle_m: String, m: Mesh, xf: Transform3D, ombre := true) -> void:
	var tr := int(floor(xf.origin.z / TRANCHE)) * 1000 + int(floor(xf.origin.x / TRANCHE))
	var cle := "m|%s|%s|%d" % [cle_m, ombre, tr]
	if not _lots.has(cle):
		_lots[cle] = [m, [], ombre]
	(_lots[cle][1] as Array).append(xf)


## Transformation qui pose la boîte `b` (repère du maillage) avec son centre-bas en `pos`, taille `taille`.
func xf_boite(b: AABB, taille: Vector3, pos: Vector3, rot_y: float) -> Transform3D:
	var k := Vector3(taille.x / b.size.x, taille.y / b.size.y, taille.z / b.size.z)
	var bas := b.position + Vector3(b.size.x / 2.0, 0.0, b.size.z / 2.0)
	var basis := Basis(Vector3.UP, deg_to_rad(rot_y)) * Basis.from_scale(k)
	return Transform3D(basis, pos - basis * bas)


func finir() -> void:
	for cle in _lots:
		var l: Array = _lots[cle]
		var xfs: Array = l[1]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = l[0]
		mm.instance_count = xfs.size()
		for i in xfs.size():
			mm.set_instance_transform(i, xfs[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		if not l[2]:
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# seuls les gros volumes comptent pour l'éclairage global (cuisson VoxelGI plus courte)
		if not (str(cle).get_slice("|", 0) in GROS):
			mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		add_child(mmi)
	_lots.clear()


# ================================================================ collisions

## Bloc de collision (base au sol en `pos`, tourné de rot_y) ; réserve la zone au sol.
func bloc(pos: Vector3, taille: Vector3, rot_y := 0.0, materiau := "bois", reserver := true) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.collision_layer = NiveauBase.COUCHE_MONDE
	sb.collision_mask = 0
	sb.set_meta("materiau", materiau)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = taille
	cs.shape = sh
	cs.position = Vector3(0, taille.y / 2.0, 0)
	sb.add_child(cs)
	sb.position = pos
	sb.rotation_degrees.y = rot_y
	niveau.structure.add_child(sb)
	if reserver:
		reserver_zone(pos, taille, rot_y)
	return sb


func reserver_zone(pos: Vector3, taille: Vector3, rot_y := 0.0) -> void:
	var b := Basis(Vector3.UP, deg_to_rad(rot_y))
	var a := AABB(pos, Vector3.ZERO)
	for sx in [-0.5, 0.5]:
		for sz in [-0.5, 0.5]:
			a = a.expand(pos + b * Vector3(taille.x * sx, 0, taille.z * sz))
	a = a.expand(pos + Vector3(0, taille.y, 0))
	niveau.occupe.append(a.grow(0.15))


# ================================================================ conteneur maritime

## Conteneur 20 pieds (6,06 × 2,59 × 2,44 m, longueur selon Z local, portes côté +Z). `ouvert` : portes
## rabattues contre les flancs, intérieur praticable.
func conteneur(pos: Vector3, rot_y: float, teinte: Color, ouvert := false, marque := true) -> Node3D:
	var n := Node3D.new()
	n.name = "Conteneur"
	n.position = pos
	n.rotation_degrees.y = rot_y
	niveau.structure.add_child(n)
	var peinture := KitDecor.varier(niveau.mat("conteneur", "container_side", 0.55, Color.WHITE, {"tex2": "rusty_painted_metal", "echelle2": 0.6, "part_second": 0.28, "salete": 0.6, "variation": 0.2, "relief": 1.6}), int(pos.x * 7 + pos.z * 3 + pos.y * 11), 0.0)
	if peinture is ShaderMaterial:
		(peinture as ShaderMaterial).set_shader_parameter("teinte", teinte)
	for p in pieces("conteneur_20"):
		var mi := MeshInstance3D.new()
		mi.mesh = p[0]
		mi.transform = p[1]
		var noms: PackedStringArray = p[3]
		for s in noms.size():
			if noms[s] == "peinture":
				mi.set_surface_override_material(s, peinture)
		if ouvert and p[2] == "PorteG":
			mi.rotation_degrees.y = 97.0
		elif ouvert and p[2] == "PorteD":
			mi.rotation_degrees.y = -97.0
		elif p[2] == "PorteD" and rnd.randf() < 0.25:
			mi.rotation_degrees.y = -rnd.randf_range(4.0, 25.0)    # porte entrebâillée
		n.add_child(mi)
	const L := 6.06
	const HC := 2.59
	const LA := 2.44
	var sb := StaticBody3D.new()
	sb.collision_layer = NiveauBase.COUCHE_MONDE
	sb.collision_mask = 0
	sb.set_meta("materiau", "metal")
	n.add_child(sb)
	var formes: Array = []
	if not ouvert:
		formes.append([Vector3(LA, HC, L), Vector3(0, HC / 2, 0)])
	else:
		var e := 0.08
		formes.append([Vector3(LA, 0.16, L), Vector3(0, 0.08, 0)])
		formes.append([Vector3(LA, e, L), Vector3(0, HC - e / 2, 0)])
		formes.append([Vector3(e, HC, L), Vector3(-LA / 2 + e / 2, HC / 2, 0)])
		formes.append([Vector3(e, HC, L), Vector3(LA / 2 - e / 2, HC / 2, 0)])
		formes.append([Vector3(LA, HC, e), Vector3(0, HC / 2, -L / 2 + e / 2)])
		for s in [-1.0, 1.0]:
			formes.append([Vector3(0.1, HC - 0.2, LA / 2), Vector3(s * (LA / 2 + 0.1), HC / 2, L / 2 + LA / 4 - 0.05)])
	for f in formes:
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = f[0]
		cs.shape = sh
		cs.position = f[1]
		sb.add_child(cs)
	if marque:
		var q := QuadMesh.new()
		q.size = Vector2(1.9, 0.95)
		var mq := _image("f_marque", FRET + "marquage_conteneur.png", true, 0.8)
		var mi := MeshInstance3D.new()
		mi.mesh = q
		mi.material_override = mq
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if not ouvert:
			mi.position = Vector3(0.52, 1.78, L / 2 + 0.06)
			n.add_child(mi)
		var mi2 := mi.duplicate() as MeshInstance3D
		mi2.position = Vector3(LA / 2 + 0.04, 2.0, -1.6)
		mi2.rotation_degrees.y = 90.0
		mi2.scale = Vector3.ONE * 0.8
		n.add_child(mi2)
	var g := n.global_transform
	niveau.occupe.append(AABB(g * Vector3(-LA / 2, 0, -L / 2), Vector3.ZERO).expand(g * Vector3(LA / 2, HC, L / 2)).grow(0.2))
	return n


# ================================================================ palettes chargées

## Palette Europe (1,2 × 0,8 m) chargée : « cartons » (étiquetés, filmés, sanglés), « filet » (cartons
## sous filet de fret), « sacs » (sacs postaux), « caisses » (caisses en bois), « vide ».
## hauteur : nombre de rangs de cartons (≈ 0,5 m chacun). Collision et zone réservée.
func palette(pos: Vector3, rot_y := 0.0, charge := "cartons", hauteur := 2, collision := true) -> float:
	var b := Basis(Vector3.UP, deg_to_rad(rot_y))
	poser("palette_euro", Transform3D(b, pos))
	var y := 0.144
	match charge:
		"cartons", "filet":
			y = _cartons(pos, b, y, hauteur, charge == "cartons")
			if charge == "filet":
				poser("filet_fret", Transform3D(b * Basis.from_scale(Vector3(0.99, (y - 0.144) / 1.25 + 0.03, 0.8 / 1.04 * 1.02)), pos + Vector3(0, 0.144, 0)), false)
		"sacs":
			for i in 3 + hauteur * 2:
				var p := Vector3(rnd.randf_range(-0.3, 0.3), y + 0.05 + int(i / 3) * 0.22, rnd.randf_range(-0.2, 0.2))
				var r := Basis(Vector3.UP, rnd.randf_range(0, TAU)) * Basis(Vector3.RIGHT, rnd.randf_range(-0.15, 0.15))
				poser("sac_postal", Transform3D(b * r, pos + b * p), true, {"toile": "toile_grise"} if i % 3 == 0 else {})
			y += 0.3 + hauteur * 0.2
		"caisses":
			var bb := boite_modele("wooden_military_crate")
			poser("wooden_military_crate", Transform3D(b, pos + Vector3(0, y - bb.position.y, 0)))
			y += bb.size.y
			if hauteur > 1:
				var b2 := Basis(Vector3.UP, deg_to_rad(rot_y + rnd.randf_range(-8, 8)))
				poser("wooden_military_crate", Transform3D(b2, pos + Vector3(0, y - bb.position.y, 0)))
				y += bb.size.y
		"bigbag":
			poser("big_bag", Transform3D(b * Basis(Vector3.UP, rnd.randf_range(-0.2, 0.2)), pos + Vector3(0, y, 0)))
			y += 1.0
	if collision and charge != "vide":
		bloc(pos, Vector3(1.2, y, 0.8 if charge != "bigbag" else 0.95), rot_y, "carton" if charge in ["cartons", "filet"] else "bois")
	elif collision:
		bloc(pos, Vector3(1.2, y, 0.8), rot_y, "bois")
	return y


## Pile de cartons sur une palette : rangs de 3 × 2 cartons de tailles variées, étiquettes, film, sangles.
func _cartons(pos: Vector3, b: Basis, y0: float, rangs: int, film := true) -> float:
	var bb := boite_modele("cardboard_box_01")
	var y := y0
	var lot := rnd.randi() % 3
	for r in rangs:
		var h := rnd.randf_range(0.36, 0.5)
		var manque := rnd.randi_range(0, 5) if r == rangs - 1 and rnd.randf() < 0.5 else -1
		for i in 3:
			for j in 2:
				if i * 2 + j == manque:
					continue
				var t := Vector3(0.39, h - rnd.randf_range(0.0, 0.03), 0.39)
				var c := Vector3(-0.4 + i * 0.4 + rnd.randf_range(-0.01, 0.01), y, -0.2 + j * 0.4 + rnd.randf_range(-0.01, 0.01))
				var rot := rad_to_deg(b.get_euler().y) + rnd.randf_range(-2.5, 2.5) + (90.0 if (i + j + r) % 2 == 0 else 0.0)
				var xf := xf_boite(bb, t if (i + j + r) % 2 else Vector3(t.z, t.y, t.x), pos + b * c, rot)
				poser_maillage("carton_%d" % ((lot + i + r) % 3), _carton_mesh((lot + i + r) % 3), xf)
				# étiquette sur les faces extérieures
				if j == 0 and rnd.randf() < 0.7:
					_etiquette(pos + b * (c + Vector3(rnd.randf_range(-0.06, 0.06), h * rnd.randf_range(0.45, 0.7), -0.197)), b * Basis(Vector3.UP, PI), rnd.randi() % 5)
				elif j == 1 and rnd.randf() < 0.5:
					_etiquette(pos + b * (c + Vector3(rnd.randf_range(-0.06, 0.06), h * rnd.randf_range(0.45, 0.7), 0.197)), b, rnd.randi() % 5)
		y += h
	if film and rnd.randf() < 0.75:
		var fm := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(1.22, (y - y0) * rnd.randf_range(0.75, 1.0), 0.82)
		fm.mesh = bm
		fm.material_override = _film()
		fm.position = pos + Vector3(0, y0 + bm.size.y / 2 + 0.01, 0)
		fm.basis = b
		fm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(fm)
	# sangles (deux, par-dessus)
	if rnd.randf() < 0.6:
		var couleur: Color = [Color(0.85, 0.45, 0.08), Color(0.08, 0.08, 0.08), Color(0.12, 0.25, 0.5)][rnd.randi() % 3]
		for sx in [-0.3, 0.3]:
			_sangle(pos, b, sx, y0 - 0.1, y + 0.006, couleur)
	return y


var _cartons_m := {}


func _carton_mesh(k: int) -> Mesh:
	if _cartons_m.has(k):
		return _cartons_m[k]
	var p: Array = pieces("cardboard_box_01")[0]
	var m := (p[0] as Mesh).duplicate() as Mesh
	for s in m.get_surface_count():
		var sm := m.surface_get_material(s)
		if sm is BaseMaterial3D:
			var c := (sm as BaseMaterial3D).duplicate() as BaseMaterial3D
			c.albedo_color = [Color(0.85, 0.82, 0.76), Color(0.7, 0.62, 0.52), Color(0.92, 0.86, 0.76)][k]
			m.surface_set_material(s, c)
	_cartons_m[k] = m
	return m


func _film() -> Material:
	if not _mats.has("f_film"):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.82, 0.84, 0.88, 0.16)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.roughness = 0.12
		m.metallic_specular = 0.8
		_mats["f_film"] = m
	return _mats["f_film"]


func _etiquette(p: Vector3, b: Basis, k: int) -> void:
	var q := QuadMesh.new()
	if k < 4:
		q.size = Vector2(0.15, 0.11)
		q.material = _image("f_etiq_%d" % k, FRET + "etiquette_%d.png" % (k + 1), false, 0.6)
	else:
		q.size = Vector2(0.26, 0.13)
		q.material = _image("f_fragil", FRET + "carton_fragil.png", true, 0.9)
	poser_maillage("etiq_%d" % k, q, Transform3D(b, p), false)


func _sangle(pos: Vector3, b: Basis, sx: float, y0: float, y1: float, couleur: Color) -> void:
	var m := _uni("f_sangle_%s" % couleur.to_html(), couleur, 0.75)
	var bm := BoxMesh.new()
	bm.size = Vector3(0.05, 0.004, 0.84)
	bm.material = m
	poser_maillage("sangle_h_%s" % couleur.to_html(), bm, Transform3D(b, pos + b * Vector3(sx, y1, 0)), false)
	var bv := BoxMesh.new()
	bv.size = Vector3(0.05, 1.0, 0.004)
	bv.material = m
	for sz in [-0.414, 0.414]:
		var h := y1 - y0
		poser_maillage("sangle_v_%s" % couleur.to_html(), bv, Transform3D(b * Basis.from_scale(Vector3(1, h, 1)), pos + b * Vector3(sx, y0 + h / 2, sz)), false)


# ================================================================ autres objets

## Rayonnage à palettes de `baies` travées (2,8 m chacune) selon X local, chargé au hasard.
func rayonnage(pos: Vector3, rot_y: float, baies: int, plein := 0.75) -> void:
	var b := Basis(Vector3.UP, deg_to_rad(rot_y))
	for i in baies:
		var c := pos + b * Vector3((i - (baies - 1) / 2.0) * 2.8, 0, 0)
		poser("rayonnage", Transform3D(b, c))
		for niv in [0.0, 1.645, 3.145]:
			for k in [-0.68, 0.68]:
				if rnd.randf() > plein:
					continue
				var p := c + b * Vector3(k, niv, 0)
				var r := rnd.randf()
				var rot := rot_y + 90.0 + rnd.randf_range(-3, 3)
				var bp := Basis(Vector3.UP, deg_to_rad(rot))
				poser("palette_euro", Transform3D(bp, p))
				var y := 0.144
				if r < 0.6:
					y = _cartons(p, bp, y, 2 if niv < 3.0 else 1, rnd.randf() < 0.6)
				elif r < 0.8:
					poser("big_bag", Transform3D(bp, p + Vector3(0, y, 0)))
				else:
					var bb := boite_modele("wooden_military_crate")
					poser("wooden_military_crate", Transform3D(bp, p + Vector3(0, y - bb.position.y, 0)))
	bloc(pos, Vector3(baies * 2.8 + 0.1, 1.55, 1.15), rot_y, "metal")


## Conteneur aérien LD3 (2,01 × 1,63 × 1,53 m), rideau orange ou bleu.
func uld(pos: Vector3, rot_y: float, bleu := false) -> void:
	poser("uld_ake", Transform3D(Basis(Vector3.UP, deg_to_rad(rot_y)), pos), true, {"bache": "bache_bleue"} if bleu else {})
	bloc(pos, Vector3(2.05, 1.65, 1.6), rot_y, "metal")


## Chariot à colis de piste (2,4 × 1,2 m) chargé de sacs et cartons.
func chariot_colis(pos: Vector3, rot_y: float, charge := true) -> void:
	var b := Basis(Vector3.UP, deg_to_rad(rot_y))
	poser("chariot_colis", Transform3D(b, pos))
	if charge:
		var bb := boite_modele("cardboard_box_01")
		for i in 7:
			var p := Vector3(rnd.randf_range(-0.9, 0.9), 0.44, rnd.randf_range(-0.4, 0.4))
			if i < 4:
				var r := Basis(Vector3.UP, rnd.randf_range(0, TAU))
				poser("sac_postal", Transform3D(b * r, pos + b * p + Vector3(0, int(i / 2) * 0.12, 0)), true, {"toile": "toile_grise"} if i % 2 else {})
			else:
				var t := Vector3(rnd.randf_range(0.3, 0.5), rnd.randf_range(0.25, 0.45), rnd.randf_range(0.3, 0.5))
				poser_maillage("carton_%d" % (i % 3), _carton_mesh(i % 3), xf_boite(bb, t, pos + b * p + Vector3(0, 0.0, 0), rot_y + rnd.randf_range(-20, 20)))
	bloc(pos, Vector3(2.4, 1.5, 1.25), rot_y, "metal")


func barriere(pos: Vector3, rot_y: float) -> void:
	poser("barriere", Transform3D(Basis(Vector3.UP, deg_to_rad(rot_y)), pos))
	bloc(pos, Vector3(2.2, 1.1, 0.12), rot_y, "metal")


func sac_gros(pos: Vector3, rot_y: float) -> void:
	poser("big_bag", Transform3D(Basis(Vector3.UP, deg_to_rad(rot_y)), pos))
	bloc(pos, Vector3(0.95, 1.0, 0.95), rot_y, "bois")


## Objet décoratif sans collision, posé tel quel (modèle Poly Haven ou généré).
func objet(nom: String, pos: Vector3, rot_y := 0.0, echelle := 1.0, ombre := true) -> void:
	poser(nom, Transform3D(Basis(Vector3.UP, deg_to_rad(rot_y)) * Basis.from_scale(Vector3.ONE * echelle), pos), ombre)


## Feuilles de papier à plat (bureaux, sol) : quads texturés.
func papiers(centre: Vector3, rayon: float, nb: int, rot_y := 0.0) -> void:
	for i in nb:
		var k := 1 + rnd.randi() % 4
		var q := QuadMesh.new()
		q.size = Vector2(0.21, 0.297)
		q.orientation = PlaneMesh.FACE_Y
		q.material = _image("f_papier_%d" % k, GEN + "papier_%d.png" % k, true, 0.85, true)
		var a := deg_to_rad(rot_y + rnd.randf_range(-35, 35))
		var p := centre + Vector3(rnd.randf_range(-rayon, rayon), 0.002 + i * 0.0015, rnd.randf_range(-rayon, rayon))
		poser_maillage("papier_%d" % k, q, Transform3D(Basis(Vector3.UP, a), p), false)


## Encombre le dessus d'un bureau (nœud du modèle « metal_office_desk ») : écran, clavier, téléphone,
## tasse, cendrier, tampon, papiers, classeur… `libres` : points (monde) à laisser dégagés (documents).
func encombrer_bureau(bureau: Node3D, cote := 1.0, libres: Array = [], ecran := true) -> void:
	var bb := AABB()
	var premier := true
	var inv := bureau.global_transform.affine_inverse()
	for n in bureau.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var a: AABB = inv * mi.global_transform * mi.get_aabb()
		bb = a if premier else bb.merge(a)
		premier = false
	var g := bureau.global_transform
	var haut := bb.end.y
	var dx := bb.size.x / 2.0 - 0.12
	var dz := bb.size.z / 2.0 - 0.1
	var cx := bb.get_center().x
	var cz := bb.get_center().z
	var rot := rad_to_deg(bureau.global_rotation.y)
	# l'agent est assis côté +Z * cote : l'écran au fond, tourné vers lui
	var places := []
	var fond := -cote * (dz - 0.05)
	var face := 0.0 if cote > 0 else 180.0
	if ecran:
		places.append(["ecran_crt", Vector3(cx + rnd.randf_range(-0.15, 0.15), haut, cz + fond), face + rnd.randf_range(-15, 15)])
		places.append(["clavier", Vector3(cx + rnd.randf_range(-0.1, 0.1), haut, cz + cote * 0.08), face + rnd.randf_range(-8, 8)])
	places.append(["telephone_bureau", Vector3(cx + dx * 0.85, haut, cz + fond * 0.6), face + rnd.randf_range(-30, 10)])
	places.append(["tasse", Vector3(cx - dx * 0.7, haut, cz + cote * dz * 0.5), rnd.randf_range(0, 360)])
	places.append(["cendrier", Vector3(cx + dx * 0.55, haut, cz + cote * dz * 0.55), rnd.randf_range(0, 360)])
	places.append(["tampon", Vector3(cx - dx * 0.35, haut, cz + cote * dz * 0.2), rnd.randf_range(-40, 40)])
	if rnd.randf() < 0.6:
		places.append(["binder_notebook", Vector3(cx - dx * 0.85, haut, cz + fond * 0.5), rnd.randf_range(-20, 20)])
	if rnd.randf() < 0.5:
		places.append(["vintage_stapler", Vector3(cx + dx * 0.3, haut, cz + cote * dz * 0.75), rnd.randf_range(0, 360)])
	if rnd.randf() < 0.4:
		places.append(["desk_lamp_arm_01", Vector3(cx - dx * 0.95, haut, cz + fond * 0.8), face + 150.0])
	for p in places:
		var monde: Vector3 = g * (p[1] as Vector3)
		var ok := true
		for l in libres:
			if Vector2(monde.x, monde.z).distance_to(Vector2((l as Vector3).x, (l as Vector3).z)) < 0.32:
				ok = false
		if ok:
			objet(p[0], monde, rot + p[2], 1.0, p[0] in ["ecran_crt", "desk_lamp_arm_01"])
	for i in rnd.randi_range(2, 5):
		var c: Vector3 = g * Vector3(cx + rnd.randf_range(-dx, dx) * 0.8, haut, cz + rnd.randf_range(-dz, dz) * 0.6)
		var ok := true
		for l in libres:
			if Vector2(c.x, c.z).distance_to(Vector2((l as Vector3).x, (l as Vector3).z)) < 0.35:
				ok = false
		if ok:
			papiers(c, 0.04, rnd.randi_range(1, 3), rot)


## Panneau mural (tôle vissée, image peinte) : centre, normale (vers la pièce), largeur, hauteur.
func panneau(tex: String, centre: Vector3, nrm: Vector3, largeur: float, hauteur: float, penche := 0.0) -> void:
	var y := nrm.normalized()
	var x := Vector3.UP.cross(y).normalized()
	var b := Basis(x, Vector3.UP, y).rotated(y, deg_to_rad(penche))
	var q := QuadMesh.new()
	q.size = Vector2(largeur, hauteur)
	q.material = _image("f_pan_" + tex, FRET + tex + ".png", true, 0.55)
	var cle := "%s_%.2f_%.2f" % [tex, largeur, hauteur]
	poser_maillage("pan_" + cle, q, Transform3D(b, centre + y * 0.012), false)
	var bm := BoxMesh.new()
	bm.size = Vector3(largeur + 0.01, hauteur + 0.01, 0.008)
	bm.material = _tex_mat("f_tole_pan", "rusty_painted_metal", Color(0.5, 0.5, 0.5), 2.0, 0.5)
	poser_maillage("pan_fond_" + cle, bm, Transform3D(b, centre + y * 0.004), false)
	niveau.occupe_murs.append(AABB(centre - Vector3(largeur, hauteur, largeur) * 0.6, Vector3(largeur, hauteur, largeur) * 1.2))


## Marquage au sol (décalque) : texture de gen/fret, centre au sol, dimensions, angle (degrés, 0 = selon X).
func sol(tex: String, p: Vector3, longueur: float, largeur: float, angle := 0.0, teinte := Color.WHITE) -> void:
	decals.decal(FRET + tex + ".png", Vector3(p.x, p.y, p.z), Vector3.UP, longueur, largeur, angle,
		{"relief": false, "profondeur": 0.3, "modulate": teinte, "loin": 30.0, "normal_fade": 0.5})


## Ligne de sol continue de a à b (morceaux de 4 m).
func ligne(tex: String, a: Vector3, b: Vector3, largeur := 0.12, teinte := Color.WHITE) -> void:
	var d := b - a
	var n := maxi(1, int(ceil(d.length() / 4.0)))
	var ang := rad_to_deg(atan2(-d.z, d.x))
	for i in n:
		var p := a + d * ((i + 0.5) / n)
		sol(tex, p, d.length() / n + 0.02, largeur, ang, teinte)
