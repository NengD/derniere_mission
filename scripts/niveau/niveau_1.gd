extends NiveauBase
## Niveau 1 — L'aéroport de fret (nuit) · « Arrivée » (docs/CONCEPTION.md).
## 14 mars 2027, 03 h 14. Marc sort d'un conteneur dans le hangar de fret, traverse les couloirs
## techniques, les bureaux de la douane (otage, bordereau), la zone de tri (téléphone d'un garde),
## puis rejoint la voiture laissée par Vincent au parking P3.
##
## Plan (vue de dessus, X vers la droite, on avance vers -Z) :
##   hangar (24 × 30 m, 8 m de haut, conteneurs, palettes)  z 0 → -30
##   couloir technique (porte nord-est) → local électrique à l'est      z -30 → -44
##   couloir de service vers l'ouest → bureaux de la douane              z -44 → -56
##     bureau de l'otage, bureau du chef (bordereau) à l'ouest
##   couloir → zone de tri (24 × 26 m, 7 m, tapis, étagères, coin pause) z -56 → -92
##   couloir de sortie → parking P3 (à ciel ouvert, voiture de Vincent)   z -92 → -124
## Points de contrôle : bureaux de la douane, zone de tri. 10 gardes.

const HANGAR := AABB(Vector3(-12, 0, -30), Vector3(24, 8, 30))
const COULOIR1 := AABB(Vector3(7.1, 0, -44), Vector3(1.8, 3, 13.8))
const LOCAL_ELEC := AABB(Vector3(9.1, 0, -38.5), Vector3(3.4, 2.8, 4.5))
const COULOIR2 := AABB(Vector3(-9, 0, -44), Vector3(15.9, 3, 2))
const DOUANE := AABB(Vector3(-8, 0, -56), Vector3(12, 3.2, 11.8))
const BUREAU_OTAGE := AABB(Vector3(-14, 0, -49.5), Vector3(5.8, 3, 5.1))
const BUREAU_CHEF := AABB(Vector3(-14, 0, -56), Vector3(5.8, 3, 6.3))
const COULOIR3 := AABB(Vector3(1, 0, -66), Vector3(2, 3, 9.8))
const TRI := AABB(Vector3(-10, 0, -92), Vector3(24, 7, 25.8))
const SORTIE := AABB(Vector3(9, 0, -100), Vector3(2, 3, 7.8))
const PARKING := AABB(Vector3(0, 0, -124), Vector3(22, 3, 23.8))

const VOITURE := Vector3(16.0, 0.0, -117.0)

var voiture: ObjetInteractif
var fret: KitFret                  ## objets de fret (conteneurs, palettes, rayonnages, bureaux, panneaux)
var _sodium := Color(1.0, 0.55, 0.18)


func _init() -> void:
	numero = 1
	zone_rendu = AABB(Vector3(-14, 0, -124), Vector3(36, 8, 124))
	depart = Transform3D(Basis.IDENTITY, Vector3(-8.0, 0.06, -2.7))
	zones_gi = [
		AABB(Vector3(-12.2, 0, -30.2), Vector3(24.4, 8.2, 30.4)),     # hangar
		AABB(Vector3(-9.2, 0, -44.2), Vector3(21.9, 3.2, 14.2)),      # couloirs techniques + local
		AABB(Vector3(-14.2, 0, -56.2), Vector3(18.4, 3.4, 12.2)),     # douane et bureaux
		AABB(Vector3(-10.2, 0, -92.2), Vector3(24.4, 7.2, 36.2)),     # couloir 3 + zone de tri
		AABB(Vector3(-0.2, 0, -124.2), Vector3(22.4, 4.0, 32.2)),     # sortie + parking
	]


# ================================================================ construction

func construire() -> void:
	var sol_hangar := mat("sol_hangar", "hangar_concrete_floor", 0.3, Color.WHITE, {"tex2": "concrete_floor_worn_001", "echelle2": 0.22, "part_second": 0.5, "variation": 0.25})
	var tole := mat("tole", "rusty_corrugated_iron", 0.33, Color(0.5, 0.53, 0.55), {"tex2": "rusty_painted_metal", "echelle2": 0.4, "part_second": 0.3, "salete": 1.2, "suie": 2.5, "plafond_y": 8.0, "variation": 0.2})
	var toit := mat("toit", "rusty_corrugated_iron", 0.25, Color(0.28, 0.28, 0.28), {"variation": 0.3})
	var sol := mat("sol_beton", "hangar_concrete_floor", 0.35, Color.WHITE, {"tex2": "concrete_floor_worn_001", "echelle2": 0.3, "part_second": 0.45, "variation": 0.25})
	var mur := mat("mur_beton", "concrete_wall_008", 0.4, Color(0.8, 0.8, 0.78), {"suie": 0.6, "plafond_y": 3.0, "variation": 0.18})
	var soub := mat("soub_vert", "painted_concrete", 0.5, Color(0.42, 0.5, 0.46), {"tex2": "peeling_painted_wall", "echelle2": 0.5, "part_second": 0.3, "salete": 0.45, "humidite": 0.7, "variation": 0.2})
	var plafond := mat("plafond", "concrete_panels", 0.4, Color(0.6, 0.6, 0.6), {"variation": 0.3})
	var lino := mat("lino", "old_linoleum_flooring_01", 0.55, Color(0.8, 0.8, 0.76), {"variation": 0.2, "salete": 0.2})
	var mur_bureau := mat("mur_bureau", "painted_concrete", 0.45, Color(0.72, 0.72, 0.66), {"suie": 0.4, "plafond_y": 3.2, "variation": 0.15, "humidite": 0.3})
	var soub_bureau := mat("soub_bureau", "peeling_painted_wall", 0.5, Color(0.45, 0.5, 0.58), {"salete": 0.3, "variation": 0.2})
	var asphalte := mat("asphalte", "asphalt_02", 0.22, Color(0.75, 0.75, 0.75), {"variation": 0.25, "humidite": 0.4})
	var enceinte := mat("enceinte", "concrete_wall_008", 0.35, Color(0.6, 0.6, 0.58), {"salete": 0.8, "variation": 0.25})

	salle("hangar", HANGAR, {"sol": sol_hangar, "mur": tole, "plafond": toit, "materiau_sol": "beton",
		"ouvertures": [ouv("n", 8.0, 1.2, 2.2)], "reverb": "Rev_Hangar", "ambiance": "amb_hangar", "ambiance_db": -10.0})
	salle("couloir_technique", COULOIR1, {"sol": sol, "mur": mur, "plafond": plafond, "soubassement": soub,
		"ouvertures": [ouv("s", 8.0, 1.2, 2.2), ouv("o", -43.0, 1.2, 2.2), ouv("e", -36.25, 1.0)], "reverb": "Rev_Couloir"})
	salle("local_electrique", LOCAL_ELEC, {"sol": sol, "mur": mur, "plafond": plafond,
		"ouvertures": [ouv("o", -36.25, 1.0)], "reverb": "Rev_Petite", "ambiance": "amb_machines", "ambiance_db": -18.0})
	salle("couloir_service", COULOIR2, {"sol": sol, "mur": mur, "plafond": plafond, "soubassement": soub,
		"ouvertures": [ouv("e", -43.0, 1.2, 2.2), ouv("n", -2.0, 1.6, 2.4)], "reverb": "Rev_Couloir"})
	salle("douane", DOUANE, {"sol": lino, "mur": mur_bureau, "plafond": plafond, "soubassement": soub_bureau, "materiau_sol": "beton",
		"ouvertures": [ouv("s", -2.0, 1.6, 2.4), ouv("o", -47.0, 1.0), ouv("o", -53.0, 1.0), ouv("n", 2.0, 1.6, 2.4)], "reverb": "Rev_Petite"})
	salle("bureau_otage", BUREAU_OTAGE, {"sol": lino, "mur": mur_bureau, "plafond": plafond, "soubassement": soub_bureau,
		"ouvertures": [ouv("e", -47.0, 1.0)], "reverb": "Rev_Petite"})
	salle("bureau_chef", BUREAU_CHEF, {"sol": lino, "mur": mur_bureau, "plafond": plafond, "soubassement": soub_bureau,
		"ouvertures": [ouv("e", -53.0, 1.0)], "reverb": "Rev_Petite"})
	salle("couloir_tri", COULOIR3, {"sol": sol, "mur": mur, "plafond": plafond, "soubassement": soub,
		"ouvertures": [ouv("s", 2.0, 1.6, 2.4), ouv("n", 2.0, 1.6, 2.4)], "reverb": "Rev_Couloir"})
	salle("tri", TRI, {"sol": sol_hangar, "mur": tole, "plafond": toit,
		"ouvertures": [ouv("s", 2.0, 1.6, 2.4), ouv("n", 10.0, 1.2, 2.2)], "reverb": "Rev_Hangar", "ambiance": "amb_machines", "ambiance_db": -9.0})
	salle("sortie", SORTIE, {"sol": sol, "mur": mur, "plafond": plafond, "soubassement": soub,
		"ouvertures": [ouv("s", 10.0, 1.2, 2.2), ouv("n", 10.0, 1.2, 2.2)], "reverb": "Rev_Couloir"})
	salle("parking", PARKING, {"sol": asphalte, "mur": enceinte, "plafond": null,
		"ouvertures": [ouv("s", 10.0, 1.2, 2.2)], "reverb": "Rev_Exterieur", "ambiance": "amb_grillons", "ambiance_db": -12.0})

	var t0 := Time.get_ticks_msec()
	fret = KitFret.new()
	fret.name = "Fret"
	fret.niveau = self
	decor.add_child(fret)
	_hangar()
	_couloirs()
	_douane()
	_tri()
	_parking()
	_gameplay()
	fret.finir()
	var t1 := Time.get_ticks_msec()
	# habillage (après les meubles : il évite les zones occupées)
	habiller(HANGAR, 101, {"gaine": 0, "cables": 1, "tuyaux": -1, "dechets": 2.0, "affiches": 4, "tags": 4, "flaques": 0,
		"flaques_pos": [Vector3(-1.5, 0, -15.5), Vector3(6.5, 0, -27.0), Vector3(-6.4, 0, -21.0), Vector3(3.2, 0, -6.2)]})
	habiller(COULOIR1, 102, {"gaine": 1, "cables": -1, "tuyaux": -1, "fuite": Vector3(7.55, 0, -39.0), "dechets": 1.6, "affiches": 2, "tags": 2, "flaques": 0})
	habiller(LOCAL_ELEC, 103, {"gaine": 0, "cables": 1, "tuyaux": 0, "dechets": 1.0, "affiches": 1, "tags": 0, "flaques": 0})
	habiller(COULOIR2, 104, {"gaine": 1, "cables": -1, "tuyaux": 0, "dechets": 1.2, "affiches": 3, "tags": 2, "flaques": 1}, true)
	habiller(DOUANE, 105, {"gaine": 0, "cables": 0, "tuyaux": 0, "dechets": 0.5, "affiches": 3, "tags": 1, "flaques": 0, "sol_tex": "old_linoleum_flooring_01"})
	habiller(BUREAU_OTAGE, 106, {"gaine": 0, "cables": 0, "tuyaux": 0, "dechets": 0.9, "affiches": 1, "tags": 1, "flaques": 0})
	habiller(BUREAU_CHEF, 107, {"gaine": 0, "cables": 0, "tuyaux": 0, "dechets": 0.6, "affiches": 2, "tags": 0, "flaques": 0})
	habiller(COULOIR3, 108, {"gaine": -1, "cables": 1, "tuyaux": 1, "dechets": 1.5, "affiches": 2, "tags": 3, "flaques_pos": [Vector3(2.3, 0, -59.0)], "flaques": 0})
	habiller(TRI, 109, {"gaine": 1, "cables": -1, "tuyaux": -1, "dechets": 2.0, "affiches": 4, "tags": 3, "flaques": 0,
		"flaques_pos": [Vector3(4.0, 0, -86.0), Vector3(-7.5, 0, -70.0), Vector3(8.6, 0, -77.4), Vector3(-2.0, 0, -86.8)]})
	habiller(SORTIE, 110, {"gaine": 0, "cables": 1, "tuyaux": -1, "dechets": 1.8, "affiches": 2, "tags": 4, "flaques": 1})
	_habiller_exterieur(PARKING, 111)
	_noter("construction : pièces %d ms, objets %d ms, habillage %d ms" % [t0 - _t0, t1 - t0, Time.get_ticks_msec() - t1])


func _habiller_exterieur(b: AABB, graine: int) -> void:
	var k := KitDecor.new()
	k.graine = graine
	k.name = "Kit_%d" % graine
	for a in occupe:
		if a.intersects(b.grow(0.5)):
			k.evite.append(a)
	decor.add_child(k)
	k.zone = b
	k.rnd.seed = graine
	var o := {"dechets": 1.6, "flaques": 0, "sol_tex": "asphalt_02",
		"flaques_pos": [Vector3(9.0, 0, -104.0), Vector3(13.5, 0, -111.0), Vector3(4.5, 0, -118.0)]}
	k.salete(o)
	k.flaques(o)
	k.dechets(o)


func _hangar() -> void:
	# conteneurs : celui de l'arrivée (ouvert vers le nord), piles, allées ; on lit le chemin vers la porte
	# du nord-est grâce au projecteur au sodium qui l'éclaire
	var f := fret
	f.conteneur(Vector3(-8.0, 0, -5.0), 180.0, Color(0.13, 0.27, 0.5), true)
	f.conteneur(Vector3(-4.6, 0, -5.0), 0.0, Color(0.55, 0.13, 0.08))
	f.conteneur(Vector3(-4.6, 2.59, -5.0), 0.0, Color(0.16, 0.36, 0.2))
	f.conteneur(Vector3(-10.4, 0, -13.5), 0.0, Color(0.12, 0.3, 0.42))
	f.conteneur(Vector3(-10.4, 2.59, -13.5), 0.0, Color(0.72, 0.7, 0.64))
	f.conteneur(Vector3(1.5, 0, -12.0), 90.0, Color(0.62, 0.2, 0.06))
	f.conteneur(Vector3(8.5, 0, -6.0), 0.0, Color(0.2, 0.4, 0.3))
	f.conteneur(Vector3(8.5, 2.59, -6.0), 0.0, Color(0.45, 0.1, 0.09))
	f.conteneur(Vector3(-3.5, 0, -22.0), 90.0, Color(0.16, 0.22, 0.45))
	f.conteneur(Vector3(9.5, 0, -18.0), 0.0, Color(0.58, 0.16, 0.08))
	# palettes chargées (couverts bas) : cartons étiquetés filmés, filets, caisses
	f.palette(Vector3(-6.4, 0, -11.5), 15.0, "cartons", 2)
	f.palette(Vector3(3.8, 0, -16.5), -10.0, "filet", 1)
	f.palette(Vector3(5.2, 0, -25.5), 80.0, "caisses")
	f.palette(Vector3(-8.5, 0, -25.0), 5.0, "filet", 2)
	f.palette(Vector3(-0.5, 0, -6.8), 30.0, "cartons", 1)
	f.palette(Vector3(-7.9, 0, -26.3), 0.0, "vide")
	modele("wooden_military_crate", Vector3(-1.2, 0, -26.5), 20.0)
	modele("wooden_military_crate", Vector3(-1.9, 0, -27.4), 70.0)
	modele("wooden_crate_02", Vector3(-0.4, 0, -27.6), 95.0)
	modele("hand_truck", Vector3(6.2, 0, -14.0), 40.0, "", true, "metal")
	modele("barrel_03", Vector3(7.4, 0, -0.9), 0.0, "", true, "metal")
	modele("barrel_03", Vector3(8.3, 0, -1.1), 40.0, "", true, "metal")
	f.objet("metal_jerrycan", Vector3(10.9, 0, -10.0), 75.0)
	f.objet("metal_jerrycan", Vector3(10.6, 0, -9.7), 40.0)
	# rayonnage chargé le long du mur ouest, conteneurs aériens au nord, matériel de piste
	f.rayonnage(Vector3(-11.35, 0, -22.6), 90.0, 4)
	f.uld(Vector3(-9.0, 0, -29.05), 0.0)
	f.uld(Vector3(-6.75, 0, -29.05), 0.0, true)
	f.uld(Vector3(-4.4, 0, -29.15), 4.0)
	modele("chariot_elevateur", Vector3(10.9, 0, -23.2), 180.0, "", true, "metal")
	modele("transpalette", Vector3(5.2, 0, -18.4), 35.0, "", true, "metal")
	modele("tool_cart", Vector3(10.7, 0, -8.6), -90.0, "", true, "metal")
	modele("ladder_sectioned_01", Vector3(-11.6, 0, -29.55), 0.0, "", true, "metal")
	f.chariot_colis(Vector3(2.4, 0, -2.2), 0.0)
	f.uld(Vector3(-1.4, 0, -1.3), 180.0, true)
	f.sac_gros(Vector3(5.2, 0, -1.3), 10.0)
	f.sac_gros(Vector3(6.3, 0, -1.5), -5.0)
	f.sac_gros(Vector3(5.8, 0, -2.55), 30.0)
	f.objet("old_tyre", Vector3(-11.5, 0.08, -18.2), 0.0)
	for i in 4:
		f.palette(Vector3(-3.2, 0.144 * i, -15.6), 12.0 + 5.0 * (i % 2), "vide", 0, false)
	f.bloc(Vector3(-3.2, 0, -15.6), Vector3(1.3, 0.6, 0.95), 12.0, "bois")
	f.sac_gros(Vector3(0.6, 0, -24.6), 15.0)
	f.palette(Vector3(-4.4, 0, -1.2), 90.0, "sacs", 1)
	# marquages au sol : allée vers la porte nord-est, bandes devant le rideau, quai de chargement
	f.ligne("sol_ligne", Vector3(4.6, 0, -1.0), Vector3(4.6, 0, -9.6))
	f.ligne("sol_ligne", Vector3(6.9, 0, -10.5), Vector3(6.9, 0, -28.6))
	f.ligne("sol_ligne", Vector3(-10.2, 0, -27.9), Vector3(-3.2, 0, -27.9))
	f.ligne("sol_hachures", Vector3(10.6, 0, -10.2), Vector3(10.6, 0, -14.8), 0.5)
	f.ligne("sol_hachures", Vector3(6.8, 0, -29.55), Vector3(9.2, 0, -29.55), 0.45)
	f.sol("sol_zona_carga", Vector3(9.0, 0, -12.5), 3.2, 0.75, 90.0)
	f.sol("sol_fleche", Vector3(8.0, 0, -26.8), 0.5, 1.0, 0.0)
	f.sol("sol_fleche", Vector3(8.0, 0, -21.5), 0.5, 1.0, 0.0)
	f.sol("sol_peligro", Vector3(9.2, 0, -23.2), 1.8, 0.5, 90.0)
	f.sol("sol_alto", Vector3(-2.0, 0, -9.3), 1.4, 0.55, 180.0, Color(1, 1, 1, 0.8))
	# panneaux muraux
	f.panneau("panneau_salida", Vector3(8.0, 3.05, -29.98), Vector3(0, 0, 1), 0.75, 0.25)
	f.panneau("panneau_zona_carga", Vector3(11.97, 3.7, -9.2), Vector3(-1, 0, 0), 1.6, 0.6)
	f.panneau("panneau_quai_1", Vector3(11.97, 4.65, -12.5), Vector3(-1, 0, 0), 1.5, 0.5)
	f.panneau("panneau_peligro", Vector3(11.97, 1.8, -20.6), Vector3(-1, 0, 0), 0.5, 0.62)
	f.panneau("panneau_prohibido_fumar", Vector3(0.6, 1.8, -0.02), Vector3(0, 0, -1), 0.4, 0.5)
	f.panneau("panneau_chaleco", Vector3(-11.97, 1.7, -8.4), Vector3(1, 0, 0), 0.4, 0.5)
	f.panneau("panneau_velocidad", Vector3(-2.4, 2.2, -29.98), Vector3(0, 0, 1), 0.45, 0.45)
	# grand rideau métallique fermé à l'est : le sodium de la piste filtre dessous (contre-jour)
	var rideau := modele("rollershutter_door", Vector3(11.95, 0, -12.5), -90.0, "rollershutter_door_graffiti", false)
	rideau.scale = Vector3(4.5 / 1.08, 4.2 / 2.4, 1.0)
	var fuite := SpotLight3D.new()
	fuite.position = Vector3(11.8, 0.1, -12.5)
	fuite.rotation_degrees = Vector3(-3, 90, 0)
	fuite.spot_angle = 60
	fuite.spot_angle_attenuation = 0.8
	fuite.spot_range = 13
	fuite.spot_attenuation = 1.1
	fuite.light_energy = 4.0
	fuite.light_color = _sodium
	fuite.light_volumetric_fog_energy = 4.0
	fuite.shadow_enabled = true
	fuite.shadow_blur = 1.5
	lumieres.add_child(fuite)
	brume(AABB(Vector3(7.5, 0, -16), Vector3(4.5, 1.8, 7)), 0.06, Color(0.75, 0.72, 0.66))
	# éclairage : néons pendus très haut (un qui grésille, un mort), projecteur sur la porte de sortie
	lampe("neon", Vector3(-6.0, 7.9, -12.0), "gresille", 0.0, 1.9, 12.0)
	lampe("neon", Vector3(4.0, 7.9, -7.0), "aucune", 0.0, 1.6, 12.0, false)
	lampe("neon", Vector3(3.5, 7.9, -23.0), "morte", 0.0, 1.8, 12.0)
	lampe("neon", Vector3(-7.0, 7.9, -25.5), "aucune", 0.0, 1.4, 12.0, false)
	lampe("sodium", Vector3(6.2, 5.2, -29.85), "aucune", 180.0, 1.3, 16.0)
	lampe("securite_verte", Vector3(8.0, 2.5, -29.88), "aucune", 180.0)
	lampe("securite_rouge", Vector3(-11.9, 3.0, -6.0), "aucune", -90.0)
	# intérieur du conteneur d'arrivée : presque noir, juste une lueur par l'ouverture
	rebond(Vector3(-8.0, 1.2, -8.5), Color(0.8, 0.85, 0.8), 0.05, 4.0)
	rebond(Vector3(8.0, 0.4, -27.0), _sodium.lerp(Color.WHITE, 0.3), 0.1, 3.5)
	# brume réduite comme dans la zone de tri : on lit le fond, il reste un voile près des lampes
	_eclaircir(HANGAR, -0.029)
	porte(Vector3(8.0, 0, -30.1), "x", 92.0)
	_hangar_2e_passe()


## Hangar, 2e passe : charpente, éclairage qui rase les conteneurs, rayonnages le long des murs, sol encombré.
func _hangar_2e_passe() -> void:
	var f := fret
	# charpente : fermes en treillis, pannes, chemin de câbles et gaine sous le toit
	for z in [-4.5, -10.5, -16.5, -22.5, -28.5]:
		f.ferme(Vector3(0, 6.85, z), 23.8)
	for x in [-9.0, -4.5, 0.0, 4.5, 9.0]:
		f.pannes(x, 7.92, -29.9, -0.1)
	f.chemin_cables(Vector3(-5.5, 6.3, -1.0), Vector3(-5.5, 6.3, -29.0))
	f.gaine_ronde(Vector3(9.8, 6.2, -1.0), Vector3(9.8, 6.2, -29.0), 0.32, 6.85)
	# poteaux contre les murs (bandes jaunes et noires)
	for p in [Vector3(-11.78, 0, -7.5), Vector3(11.78, 0, -7.5), Vector3(11.78, 0, -4.5)]:
		f.poteau(p, 8.0)
	# rayonnages hauts chargés contre les murs nord et est, piles de palettes vides
	f.rayonnage(Vector3(1.6, 0, -29.35), 0.0, 2)
	f.rayonnage(Vector3(11.35, 0, -27.6), -90.0, 1)
	f.rayonnage(Vector3(11.35, 0, -1.8), -90.0, 1)
	f.pile_palettes(Vector3(-11.2, 0, -1.0), 90.0, 7)
	f.pile_palettes(Vector3(-11.2, 0, -2.4), 85.0, 4)
	f.pile_palettes(Vector3(5.6, 0, -29.3), 0.0, 5)
	f.palette(Vector3(-2.2, 0, -8.2), 70.0, "vide")
	f.palette(Vector3(6.7, 0, -22.6), 10.0, "vide")
	f.palette(Vector3(-9.3, 0, -27.0), -20.0, "cartons", 1)
	# matériel garé
	modele("transpalette", Vector3(5.6, 0, -3.6), 100.0, "", true, "metal")
	modele("industrial_storage_cart", Vector3(-0.2, 0, -16.6), 30.0, "", true, "metal")
	modele("metal_trash_can", Vector3(10.8, 0, -4.2), 0.0, "", true, "metal")
	modele("metal_trash_can", Vector3(-3.0, 0, -28.7), 0.0, "", true, "metal")
	for e in [[Vector3(11.75, 0, -20.0), -90.0], [Vector3(-11.75, 0, -9.4), 90.0], [Vector3(-0.5, 0, -0.3), 180.0]]:
		modele("korean_fire_extinguisher_01", e[0], e[1], "", false)
	# au sol : cartons tombés, sacs, taches d'huile, film, sangles, câbles
	var k := 0
	for p in [Vector3(-6.0, 0, -15.4), Vector3(-5.3, 0, -15.9), Vector3(4.9, 0, -14.6), Vector3(0.8, 0, -8.3),
			Vector3(-9.7, 0, -24.4), Vector3(10.2, 0, -21.7), Vector3(2.8, 0, -24.1), Vector3(-2.6, 0, -8.8), Vector3(3.6, 0, -3.4)]:
		f.carton_tombe(p, f.rnd.randf_range(0, 360), k)
		k += 1
	for p in [Vector3(-3.0, 0, -9.3), Vector3(5.6, 0, -27.6), Vector3(-6.8, 0, -24.3)]:
		f.poser("sac_postal", Transform3D(Basis(Vector3.UP, f.rnd.randf_range(0, TAU)) * Basis(Vector3.FORWARD, PI / 2.0), p + Vector3(0, 0.22, 0)))
	var t := 0
	for p in [Vector3(10.4, 0, -22.4), Vector3(6.0, 0, -19.5), Vector3(-2.0, 0, -17.2), Vector3(3.0, 0, -5.4), Vector3(8.0, 0, -24.4),
			Vector3(-8.6, 0, -21.0), Vector3(1.2, 0, -26.0), Vector3(-5.0, 0, -11.8)]:
		f.tache("tache_huile_%d" % (t % 3 + 1), p, f.rnd.randf_range(0.8, 1.8), f.rnd.randf_range(0.7, 1.5), f.rnd.randf_range(0, 360), 0.85)
		t += 1
	for p in [Vector3(-5.8, 0, -14.8), Vector3(4.2, 0, -23.4), Vector3(-1.0, 0, -3.6)]:
		f.tache("film_sol", p, 0.9, 0.8, f.rnd.randf_range(0, 360), 0.18)
	for p in [Vector3(0.2, 0, -18.0), Vector3(-8.4, 0, -10.0), Vector3(6.4, 0, -27.8), Vector3(-0.6, 0, -6.3)]:
		f.tache("sangle_sol", p, 1.6, 0.15, f.rnd.randf_range(0, 360))
	# éclairage : projecteurs de chantier sur trépied qui rasent les flancs des conteneurs, appliques
	# murales blanches, néons pendus plus bas (un éteint), rebonds chauds
	f.projecteur(Vector3(5.0, 0, -20.6), Vector3(-6.0, 1.2, -20.3), 2.8, 15.0, 30.0)
	f.projecteur(Vector3(-9.6, 0, -19.6), Vector3(-10.6, 2.0, -9.0), 2.4, 14.0, 26.0)
	f.cable_sol([Vector3(5.0, 0, -20.6), Vector3(6.4, 0, -21.0), Vector3(8.0, 0, -21.3), Vector3(10.2, 0, -21.2), Vector3(11.95, 0, -21.4)])
	f.cable_sol([Vector3(-9.6, 0, -19.6), Vector3(-10.5, 0, -19.1), Vector3(-11.1, 0, -19.5), Vector3(-11.95, 0, -19.3)])
	f.applique(Vector3(11.9, 4.3, -24.5), Vector3(-1, 0, 0), Vector3(10.6, 0.4, -15.0), 2.0, 14.0, 40.0)
	f.applique(Vector3(-11.9, 4.4, -8.6), Vector3(1, 0, 0), Vector3(-9.6, 0.4, -16.0), 1.8, 13.0, 45.0)
	f.applique(Vector3(-0.5, 4.6, -29.9), Vector3(0, 0, 1), Vector3(-3.5, 0.4, -22.0), 1.8, 13.0, 50.0)
	for n in [[Vector3(-2.0, 5.2, -16.5), "aucune"], [Vector3(6.0, 5.2, -16.0), "aucune"], [Vector3(-8.0, 5.2, -20.5), "morte"], [Vector3(0.5, 5.2, -27.0), "gresille"]]:
		lampe("neon", n[0], n[1], 0.0, 0.8, 8.0, false)
		f.suspentes(n[0], 7.9)
	rebond(Vector3(-3.5, 1.6, -19.2), Color(1.0, 0.86, 0.7), 0.12, 4.5)
	# allées délimitées
	f.ligne("sol_ligne", Vector3(-6.2, 0, -16.6), Vector3(5.6, 0, -16.6))
	f.ligne("sol_ligne", Vector3(-1.0, 0, -25.4), Vector3(6.2, 0, -25.4))
	f.ligne("sol_hachures", Vector3(-0.6, 0, -28.4), Vector3(4.0, 0, -28.4), 0.35)


## Zone de tri, 2e passe : charpente lisible (fermes, pannes, chemins de câbles, gaine, rangées de néons),
## portes de quai numérotées, murs éclairés, sol encombré.
func _tri_2e_passe() -> void:
	var f := fret
	for z in [-71.0, -77.0, -83.0, -89.0]:
		f.ferme(Vector3(2.0, 5.85, z), 23.8)
	for x in [-8.0, -4.0, 0.0, 4.0, 8.0, 12.0]:
		f.pannes(x, 6.9, -91.9, -66.3)
	f.chemin_cables(Vector3(-3.0, 5.4, -67.0), Vector3(-3.0, 5.4, -91.0))
	f.chemin_cables(Vector3(8.0, 5.4, -67.0), Vector3(8.0, 5.4, -91.0))
	f.gaine_ronde(Vector3(11.2, 5.25, -67.0), Vector3(11.2, 5.25, -91.0), 0.35, 6.95)
	f.gaine_ronde(Vector3(-7.0, 5.3, -67.0), Vector3(-7.0, 5.3, -80.0), 0.25, 6.95)
	# portes sectionnelles de quai numérotées (mur nord et mur sud)
	f.porte_quai(Vector3(-7.0, 0, -92.0), Vector3(0, 0, 1), 3)
	f.porte_quai(Vector3(-2.5, 0, -92.0), Vector3(0, 0, 1), 4)
	f.porte_quai(Vector3(1.5, 0, -92.0), Vector3(0, 0, 1), 5)
	f.porte_quai(Vector3(7.0, 0, -66.2), Vector3(0, 0, -1), 6)
	f.panneau("panneau_zona_carga", Vector3(-9.98, 5.2, -75.0), Vector3(1, 0, 0), 2.4, 0.9)
	f.panneau("panneau_peligro", Vector3(13.98, 2.0, -72.0), Vector3(-1, 0, 0), 0.5, 0.62)
	# poteaux (bandes jaunes et noires), rayonnage de l'est prolongé, palettes vides contre les murs
	for p in [Vector3(8.0, 0, -75.0), Vector3(-7.0, 0, -82.5), Vector3(11.8, 0, -82.5), Vector3(13.78, 0, -72.6)]:
		f.poteau(p, 7.0)
	f.rayonnage(Vector3(13.35, 0, -89.0), -90.0, 2)
	f.pile_palettes(Vector3(3.55, 0, -66.9), 90.0, 5)
	f.palette(Vector3(3.6, 0, -88.6), 30.0, "vide")
	f.palette(Vector3(10.6, 0, -73.0), -15.0, "sacs", 1)
	modele("metal_trash_can", Vector3(-9.4, 0, -66.8), 0.0, "", true, "metal")
	modele("metal_trash_can", Vector3(13.4, 0, -84.3), 0.0, "", true, "metal")
	for e in [[Vector3(13.75, 0, -85.6), -90.0], [Vector3(-9.75, 0, -76.2), 90.0], [Vector3(8.4, 0, -91.75), 0.0]]:
		modele("korean_fire_extinguisher_01", e[0], e[1], "", false)
	var k := 0
	for p in [Vector3(-3.4, 0, -77.3), Vector3(5.2, 0, -80.6), Vector3(-6.4, 0, -84.4), Vector3(7.6, 0, -84.9), Vector3(1.4, 0, -77.6),
			Vector3(-1.6, 0, -89.8), Vector3(12.0, 0, -77.8), Vector3(-5.6, 0, -70.2)]:
		f.carton_tombe(p, f.rnd.randf_range(0, 360), k)
		k += 1
	for p in [Vector3(0.6, 0, -80.9), Vector3(-7.8, 0, -86.4), Vector3(6.0, 0, -73.9)]:
		f.poser("sac_postal", Transform3D(Basis(Vector3.UP, f.rnd.randf_range(0, TAU)) * Basis(Vector3.FORWARD, PI / 2.0), p + Vector3(0, 0.22, 0)))
	var t := 0
	for p in [Vector3(5.0, 0, -89.6), Vector3(9.6, 0, -76.2), Vector3(-2.6, 0, -84.6), Vector3(3.0, 0, -79.2), Vector3(-6.0, 0, -73.0),
			Vector3(11.0, 0, -88.0), Vector3(0.0, 0, -69.6)]:
		f.tache("tache_huile_%d" % (t % 3 + 1), p, f.rnd.randf_range(0.8, 1.8), f.rnd.randf_range(0.7, 1.5), f.rnd.randf_range(0, 360), 0.85)
		t += 1
	for p in [Vector3(-2.2, 0, -73.2), Vector3(6.8, 0, -86.9), Vector3(-6.8, 0, -80.6)]:
		f.tache("film_sol", p, 0.9, 0.8, f.rnd.randf_range(0, 360), 0.18)
	for p in [Vector3(2.6, 0, -84.9), Vector3(-4.0, 0, -73.1), Vector3(10.4, 0, -80.0)]:
		f.tache("sangle_sol", p, 1.6, 0.15, f.rnd.randf_range(0, 360))
	f.cable_sol([Vector3(-8.0, 0, -75.0), Vector3(-8.6, 0, -75.6), Vector3(-9.2, 0, -75.2), Vector3(-9.95, 0, -75.4)])
	f.cable_sol([Vector3(10.0, 0, -82.5), Vector3(10.7, 0, -82.9), Vector3(11.3, 0, -83.6), Vector3(12.6, 0, -83.4), Vector3(13.95, 0, -83.6)])
	# éclairage : rangées de néons pendus (deux éteints), appliques qui lavent les murs et le toit
	var rangees := [[Vector3(-6.0, 4.9, -79.0), "aucune"], [Vector3(-1.0, 4.9, -79.0), "morte"], [Vector3(4.0, 4.9, -79.0), "aucune"],
		[Vector3(9.0, 4.9, -79.0), "gresille"], [Vector3(0.0, 4.9, -86.0), "aucune"], [Vector3(6.0, 4.9, -86.0), "morte"],
		[Vector3(11.0, 4.9, -86.0), "aucune"], [Vector3(-4.0, 4.9, -70.5), "aucune"], [Vector3(5.0, 4.9, -70.5), "aucune"]]
	for n in rangees:
		lampe("neon", n[0], n[1], 0.0, 1.25, 8.5, false)
		f.suspentes(n[0], 6.95)
	f.applique(Vector3(-9.9, 5.6, -71.0), Vector3(1, 0, 0), Vector3(-9.0, 1.5, -86.0), 2.4, 18.0, 35.0)
	f.applique(Vector3(13.9, 5.6, -80.0), Vector3(-1, 0, 0), Vector3(2.0, 6.5, -80.0), 2.0, 16.0, 60.0)
	f.applique(Vector3(-1.0, 5.6, -66.3), Vector3(0, 0, -1), Vector3(-6.0, 2.0, -70.0), 2.2, 14.0, 55.0)
	f.applique(Vector3(-4.75, 5.6, -91.9), Vector3(0, 0, 1), Vector3(-4.75, 0.5, -86.0), 2.2, 14.0, 60.0)
	rebond(Vector3(-8.5, 4.5, -78.0), Color(0.85, 0.92, 1.0), 0.2, 7.0)
	rebond(Vector3(2.0, 6.2, -78.0), Color(0.85, 0.92, 1.0), 0.18, 9.0)
	rebond(Vector3(-4.0, 4.0, -67.5), Color(0.85, 0.92, 1.0), 0.15, 6.0)
	# léger voile au-dessus des tapis (lisible dans les faisceaux)
	brume(AABB(Vector3(-8, 3.5, -88), Vector3(18, 3.0, 18)), 0.0045, Color(0.72, 0.74, 0.72))


func _couloirs() -> void:
	# couloir technique : néons, l'un mort ; lampe verte de sortie ; porte ouverte sur le local électrique
	lampe("neon", Vector3(8.0, 2.98, -32.5), "aucune")
	lampe("neon", Vector3(8.0, 2.98, -37.5), "gresille")
	lampe("neon", Vector3(8.0, 2.98, -42.0), "morte")
	lampe("securite_rouge", Vector3(8.88, 2.3, -40.5), "aucune", 90.0)
	porte(Vector3(9.0, 0, -36.25), "z", 80.0)
	# local électrique : coffrets, étagères, faible lueur rouge
	modele("power_box_01", Vector3(12.25, 1.2, -35.0), -90.0, "", false, "metal")
	modele("steel_frame_shelves_01", Vector3(11.9, 0, -37.6), -90.0, "", true, "metal", 0.1)
	modele("cardboard_box_01", Vector3(10.0, 0, -38.0), 20.0, "", true, "carton")
	lampe("securite_rouge", Vector3(9.12, 2.2, -34.6), "aucune", -90.0, 0.8)
	lampe("ampoule", Vector3(11.0, 2.8, -36.5), "aucune", 0.0, 0.7)
	# couloir de service (vers l'ouest) : porte fermée des vestiaires au bout
	lampe("neon", Vector3(4.0, 2.98, -43.0), "aucune")
	lampe("neon", Vector3(-4.5, 2.98, -43.0), "gresille")
	var vestiaire := porte(Vector3(-7.5, 0, -44.05), "x", 0.0, Color(0.55, 0.58, 0.62))
	vestiaire.position.z += 0.02
	modele("metal_trash_can", Vector3(-8.5, 0, -42.4), 0.0, "", true, "metal")
	modele("korean_fire_extinguisher_01", Vector3(6.6, 0, -42.25), 180.0, "", false)
	# couloir vers la zone de tri : chariot abandonné, ampoule
	lampe("neon", Vector3(2.0, 2.98, -58.5), "morte")
	lampe("ampoule", Vector3(2.0, 3.0, -62.5), "aucune", 0.0, 1.0)
	lampe("securite_verte", Vector3(2.0, 2.7, -65.88), "aucune", 180.0)
	modele("metal_trash_can", Vector3(1.3, 0, -64.6), 0.0, "", true, "metal")
	# sortie : couloir étroit, néon qui grésille, lumière orange du parking au bout
	lampe("neon", Vector3(10.0, 2.98, -95.0), "gresille")
	lampe("securite_verte", Vector3(10.0, 2.7, -99.88), "aucune", 180.0)
	porte(Vector3(10.0, 0, -92.1), "x", 95.0)
	porte(Vector3(10.0, 0, -100.1), "x", 90.0, Color(0.5, 0.52, 0.5))


func _bureau(pos: Vector3, rot_y: float, fauteuil := true, cote := 1.0, libres: Array = [], ecran := true, cote_poste := 0.0) -> Node3D:
	var d := modele("metal_office_desk", pos, rot_y, "", true, "metal")
	if fauteuil:
		var avant := Basis(Vector3.UP, deg_to_rad(rot_y)) * Vector3(0, 0, 0.75 * cote)
		var biais := fmod(absf(pos.x * 37.0 + pos.z * 11.0), 50.0) - 25.0
		modele("modern_arm_chair_01", pos + avant, rot_y + (180.0 if cote > 0 else 0.0) + biais, "", true, "plastique")
	if fret:
		fret.encombrer_bureau(d, cote_poste if cote_poste != 0.0 else cote, libres, ecran)
	return d


## Hauteur du dessus d'un meuble (dernière zone occupée enregistrée).
func _dessus() -> float:
	return occupe.back().end.y - 0.15


func _douane() -> void:
	# comptoir d'accueil en face de l'entrée, bureaux paysagers, cloisons basses, armoires
	var bois := mat("comptoir", "plywood", 0.9, Color(0.4, 0.36, 0.32), {"salete": 0.3, "variation": 0.2})
	var cloison := mat("cloison", "painted_concrete", 0.6, Color(0.55, 0.57, 0.6), {"variation": 0.2})
	boite(structure, Vector3(3.2, 1.05, 0.6), Vector3(-4.6, 0.525, -47.0), bois, "bois")
	boite(structure, Vector3(0.6, 1.05, 2.0), Vector3(-6.5, 0.525, -47.7), bois, "bois")
	occupe.append(AABB(Vector3(-7.0, 0, -48.9), Vector3(4.2, 1.2, 2.3)))
	boite(structure, Vector3(3.6, 1.5, 0.08), Vector3(1.2, 0.75, -50.0), cloison)
	boite(structure, Vector3(0.08, 1.5, 3.0), Vector3(-0.6, 0.75, -51.5), cloison)
	occupe.append(AABB(Vector3(-0.8, 0, -53.1), Vector3(3.8, 1.6, 3.3)))
	_bureau(Vector3(2.4, 0, -48.2), 180.0)
	_bureau(Vector3(-0.3, 0, -48.6), 170.0)
	_bureau(Vector3(1.8, 0, -52.4), 0.0)
	_bureau(Vector3(-3.5, 0, -53.6), 90.0)
	modele("drawer_cabinet", Vector3(3.6, 0, -55.6), 180.0, "", true, "metal")
	modele("drawer_cabinet", Vector3(-7.6, 0, -55.2), 90.0, "", true, "metal")
	modele("drawer_cabinet", Vector3(-4.6, 0, -55.65), 180.0, "", true, "metal")
	modele("worn_metal_rack", Vector3(-3.3, 0, -55.6), 180.0, "", true, "metal")
	modele("cardboard_box_01", Vector3(3.5, 0, -45.0), 40.0, "", true, "carton")
	modele("cardboard_box_01", Vector3(3.45, 0.42, -45.05), 10.0, "", true, "carton")
	modele("cardboard_box_01", Vector3(3.55, 0, -45.75), -15.0, "", true, "carton")
	modele("metal_trash_can", Vector3(-1.0, 0, -55.4), 0.0, "", true, "metal")
	var f := fret
	# comptoir : terminal, téléphone, tampons, liasses
	f.objet("ecran_crt", Vector3(-4.3, 1.05, -47.05), 190.0)
	f.objet("telephone_bureau", Vector3(-3.35, 1.05, -47.1), 160.0, 1.0, false)
	f.objet("tampon", Vector3(-5.3, 1.05, -46.95), 20.0, 1.0, false)
	f.objet("cendrier", Vector3(-6.45, 1.05, -47.3), 0.0, 1.0, false)
	f.objet("tasse", Vector3(-6.5, 1.05, -48.1), 60.0, 1.0, false)
	f.papiers(Vector3(-5.8, 1.05, -47.0), 0.12, 4)
	f.papiers(Vector3(-6.45, 1.05, -48.4), 0.1, 3, 90.0)
	f.objet("binder_notebook", Vector3(-4.9, 1.05, -47.1), 175.0, 1.0, false)
	# archives, papiers au sol, horloge, panneaux
	for i in 4:
		f.objet("binder_notebook", Vector3(-4.6, 1.88, -55.7 + i * 0.0) + Vector3(-0.35 + i * 0.2, 0, 0), 180.0 + i * 7.0, 1.0, false)
	f.papiers(Vector3(-2.2, 0, -50.2), 0.6, 5)
	f.papiers(Vector3(0.6, 0, -54.0), 0.4, 3)
	f.papiers(Vector3(2.9, 0, -46.0), 0.3, 2)
	modele("wall_clock", Vector3(-1.6, 2.35, -55.95), 0.0, "", false)
	f.panneau("panneau_aduana", Vector3(0.4, 2.3, -43.97), Vector3(0, 0, 1), 1.0, 0.5)
	f.panneau("panneau_prohibido_fumar", Vector3(3.97, 1.75, -50.0), Vector3(-1, 0, 0), 0.36, 0.45)
	f.panneau("panneau_aduana", Vector3(-7.97, 2.2, -50.0), Vector3(1, 0, 0), 0.8, 0.4)
	lampe("neon", Vector3(-4.5, 3.18, -47.5), "aucune")
	lampe("neon", Vector3(1.0, 3.18, -49.5), "gresille")
	lampe("neon", Vector3(-3.0, 3.18, -53.5), "morte")
	lampe("neon", Vector3(2.0, 3.18, -54.6), "aucune", 0.0, 0.8)
	porte(Vector3(-8.1, 0, -47.0), "z", -88.0)
	porte(Vector3(-8.1, 0, -53.0), "z", -88.0)
	# bureau de l'otage : néon qui grésille (une ampoule nue dans le champ éblouissait l'exposition auto), chaise renversée, cartons
	lampe("neon", Vector3(-11.2, 2.98, -47.0), "gresille", 90.0, 0.8)
	modele("modern_arm_chair_01", Vector3(-12.9, 0, -48.6), 120.0, "", true, "plastique")
	modele("cardboard_box_01", Vector3(-13.4, 0, -44.9), 15.0, "", true, "carton")
	modele("drawer_cabinet", Vector3(-9.0, 0, -49.0), 0.0, "", true, "metal")
	modele("worn_metal_rack", Vector3(-13.65, 0, -45.3), 90.0, "", true, "metal")
	modele("cardboard_box_01", Vector3(-9.3, 0, -44.95), 5.0, "", true, "carton")
	modele("cardboard_box_01", Vector3(-9.35, 0.42, -44.9), 30.0, "", true, "carton")
	modele("cardboard_box_01", Vector3(-9.9, 0, -44.9), -10.0, "", true, "carton")
	f.objet("cendrier", Vector3(-9.2, 1.88, -49.1), 0.0, 1.0, false)
	f.objet("tasse", Vector3(-8.8, 1.88, -48.95), 0.0, 1.0, false)
	f.objet("metal_toolbox", Vector3(-13.6, 0.0, -48.9), 70.0)
	f.papiers(Vector3(-11.6, 0, -47.9), 0.5, 4)
	f.panneau("panneau_prohibido_fumar", Vector3(-11.0, 1.8, -49.48), Vector3(0, 0, 1), 0.36, 0.45)
	# bureau du chef de la douane : bureau, armoire, néon en panne, lueur de la lampe de sécurité
	_bureau(Vector3(-12.0, 0, -53.2), 90.0, true, -1.0, [Vector3(-12.05, 0, -53.0)], true, 1.0)
	modele("drawer_cabinet", Vector3(-13.5, 0, -55.4), 90.0, "", true, "metal")
	modele("drawer_cabinet", Vector3(-13.5, 0, -54.2), 90.0, "", true, "metal")
	modele("plastic_crate_02", Vector3(-9.0, 0, -55.4), 0.0, "", true, "plastique")
	modele("cardboard_box_01", Vector3(-9.2, 0, -50.3), 12.0, "", true, "carton")
	modele("cardboard_box_01", Vector3(-9.25, 0.42, -50.3), -8.0, "", true, "carton")
	modele("wall_clock", Vector3(-11.2, 2.3, -55.95), 0.0, "", false)
	f.objet("binder_notebook", Vector3(-13.5, 1.88, -55.3), 90.0, 1.0, false)
	f.objet("binder_notebook", Vector3(-13.5, 1.88, -54.0), 80.0, 1.0, false)
	f.papiers(Vector3(-10.6, 0, -54.6), 0.5, 4)
	f.panneau("panneau_aduana", Vector3(-13.97, 1.95, -51.2), Vector3(1, 0, 0), 0.8, 0.4)
	lampe("neon", Vector3(-11.0, 2.98, -52.8), "gresille", 0.0, 0.9)
	lampe("securite_rouge", Vector3(-13.95, 2.2, -51.0), "aucune", -90.0, 0.7)


## Tapis roulant selon X (bâti métallique, bande en caoutchouc, colis posés dessus).
func _tapis(x0: float, x1: float, z: float) -> void:
	var metal := mat("bati", "rusty_painted_metal", 0.8, Color(0.4, 0.42, 0.45), {"variation": 0.2})
	var bande := StandardMaterial3D.new()
	bande.albedo_color = Color(0.05, 0.05, 0.05)
	bande.roughness = 0.85
	var l := x1 - x0
	var cx := (x0 + x1) / 2.0
	boite(structure, Vector3(l, 0.12, 0.9), Vector3(cx, 0.82, z), metal, "metal")
	boite(structure, Vector3(l, 0.02, 0.8), Vector3(cx, 0.89, z), bande, "metal")
	boite(structure, Vector3(l, 0.12, 0.06), Vector3(cx, 0.95, z - 0.45), metal, "metal")
	boite(structure, Vector3(l, 0.12, 0.06), Vector3(cx, 0.95, z + 0.45), metal, "metal")
	var x := x0 + 0.2
	while x < x1:
		boite(structure, Vector3(0.08, 0.76, 0.8), Vector3(x, 0.38, z), metal, "metal")
		x += 2.2
	occupe.append(AABB(Vector3(x0 - 0.2, 0, z - 0.65), Vector3(l + 0.4, 1.1, 1.3)))
	var r := RandomNumberGenerator.new()
	r.seed = int(z * 10)
	x = x0 + 0.8
	while x < x1 - 0.5:
		var t := r.randf()
		if t < 0.4:
			fret.objet("cardboard_box_01", Vector3(x, 0.9 + 0.2 * 0.75, z + r.randf_range(-0.15, 0.15)), r.randf_range(-30, 30), r.randf_range(0.6, 0.9))
		elif t < 0.7:
			fret.poser("sac_postal", Transform3D(Basis(Vector3.UP, r.randf_range(-0.5, 0.5)), Vector3(x, 0.9, z + r.randf_range(-0.12, 0.12))), true, {"toile": "toile_grise"} if t < 0.55 else {})
		x += r.randf_range(0.8, 1.6)


func _tri() -> void:
	var f := fret
	_tapis(-8.0, 6.0, -75.0)
	_tapis(-5.0, 10.0, -82.5)
	# rayonnages chargés le long des murs ouest et est (allée laissée entre les deux travées de l'ouest)
	f.rayonnage(Vector3(-9.35, 0, -69.8), 90.0, 2)
	f.rayonnage(Vector3(-9.35, 0, -84.0), 90.0, 5)
	f.rayonnage(Vector3(13.35, 0, -78.0), -90.0, 3)
	modele("industrial_storage_cart", Vector3(8.5, 0, -77.5), 20.0, "", true, "metal")
	modele("industrial_storage_cart", Vector3(-2.0, 0, -88.5), -15.0, "", true, "metal")
	f.palette(Vector3(12.0, 0, -86.0), 0.0, "cartons", 2)
	f.palette(Vector3(12.2, 0, -84.6), 10.0, "filet", 1)
	f.palette(Vector3(-6.5, 0, -89.5), 45.0, "caisses")
	f.palette(Vector3(4.0, 0, -71.0), -20.0, "cartons", 1)
	f.palette(Vector3(-1.0, 0, -79.0), 0.0, "filet", 2)
	f.palette(Vector3(-4.6, 0, -79.2), 80.0, "sacs", 1)
	modele("hand_truck", Vector3(11.3, 0, -79.8), 120.0, "", true, "metal")
	modele("chariot_elevateur", Vector3(5.6, 0, -90.4), 90.0, "", true, "metal")
	modele("transpalette", Vector3(11.4, 0, -75.3), -60.0, "", true, "metal")
	f.uld(Vector3(-7.0, 0, -67.1), 0.0)
	f.uld(Vector3(-4.75, 0, -67.1), 0.0, true)
	f.chariot_colis(Vector3(-2.3, 0, -69.2), 0.0)
	f.sac_gros(Vector3(6.9, 0, -71.0), 0.0)
	f.sac_gros(Vector3(7.95, 0, -71.25), 20.0)
	f.sac_gros(Vector3(7.35, 0, -72.25), -10.0)
	f.barriere(Vector3(-0.4, 0, -72.4), 0.0)
	f.barriere(Vector3(-2.7, 0, -72.4), 0.0)
	# coin pause du nord-est : table, chaise, bidon ; le téléphone d'un garde sur la table
	_bureau(Vector3(10.8, 0, -69.2), 0.0, true, -1.0, [Vector3(10.55, 0, -69.25)], false)
	modele("barrel_03", Vector3(12.8, 0, -68.0), 30.0, "", true, "metal")
	modele("plastic_crate_02", Vector3(13.2, 0, -69.6), 0.0, "", true, "plastique")
	f.objet("metal_jerrycan", Vector3(13.3, 0, -71.2), 15.0)
	# marquages au sol : allées, bandes le long des tapis, sortie
	f.ligne("sol_ligne", Vector3(-8.0, 0, -66.8), Vector3(-8.0, 0, -91.5))
	f.ligne("sol_ligne", Vector3(-7.6, 0, -73.7), Vector3(6.4, 0, -73.7))
	f.ligne("sol_ligne", Vector3(-4.6, 0, -84.0), Vector3(10.4, 0, -84.0))
	f.ligne("sol_ligne", Vector3(12.2, 0, -73.0), Vector3(12.2, 0, -83.0))
	f.ligne("sol_hachures", Vector3(-8.4, 0, -76.1), Vector3(6.4, 0, -76.1), 0.35)
	f.ligne("sol_hachures", Vector3(8.8, 0, -91.55), Vector3(11.2, 0, -91.55), 0.45)
	f.sol("sol_zona_carga", Vector3(2.0, 0, -86.9), 3.2, 0.75, 0.0)
	f.sol("sol_fleche", Vector3(10.0, 0, -88.2), 0.5, 1.0, 0.0)
	f.sol("sol_fleche", Vector3(2.0, 0, -70.0), 0.5, 1.0, 180.0)
	f.sol("sol_peligro", Vector3(5.6, 0, -88.6), 1.8, 0.5, 0.0)
	# panneaux muraux
	f.panneau("panneau_peligro", Vector3(-1.4, 2.0, -66.22), Vector3(0, 0, -1), 0.5, 0.62)
	f.panneau("panneau_chaleco", Vector3(4.2, 1.9, -66.22), Vector3(0, 0, -1), 0.4, 0.5)
	f.panneau("panneau_salida", Vector3(10.0, 2.95, -91.98), Vector3(0, 0, 1), 0.75, 0.25)
	f.panneau("panneau_velocidad", Vector3(-4.5, 2.2, -91.98), Vector3(0, 0, 1), 0.45, 0.45)
	f.panneau("panneau_zona_carga", Vector3(13.98, 3.9, -86.5), Vector3(-1, 0, 0), 2.0, 0.75)
	f.panneau("panneau_prohibido_fumar", Vector3(-9.98, 2.0, -74.9), Vector3(1, 0, 0), 0.4, 0.5)
	# lumière : néons à 7 m (alignés au-dessus des tapis), projecteur sodium vers la sortie, coin pause
	lampe("neon", Vector3(-2.0, 6.9, -75.0), "aucune", 0.0, 1.7, 11.0)
	lampe("neon", Vector3(6.0, 6.9, -75.0), "gresille", 0.0, 1.7, 11.0)
	lampe("neon", Vector3(0.0, 6.9, -82.5), "morte", 0.0, 1.7, 11.0)
	lampe("neon", Vector3(7.5, 6.9, -82.5), "aucune", 0.0, 1.5, 11.0, false)
	lampe("neon", Vector3(-6.0, 6.9, -88.0), "aucune", 0.0, 1.2, 11.0, false)
	lampe("sodium", Vector3(10.0, 4.8, -91.85), "aucune", 180.0, 1.2, 15.0)
	lampe("ampoule", Vector3(10.8, 3.2, -69.5), "aucune", 0.0, 1.2, 7.0)
	lampe("securite_verte", Vector3(10.0, 2.5, -91.88), "aucune", 180.0)
	lampe("securite_rouge", Vector3(-9.9, 3.0, -82.0), "aucune", -90.0)
	# brume nettement réduite : un volume de densité négative retire l'essentiel du brouillard global
	# (on lit la profondeur, les rayonnages du fond), quelques nappes restent dans les faisceaux
	_eclaircir(AABB(Vector3(-10, 0, -92), Vector3(24, 7, 25.8)), -0.03)
	brume(AABB(Vector3(7, 0, -92), Vector3(6, 2.5, 4)), 0.05, Color(0.75, 0.7, 0.62))
	rebond(Vector3(10.0, 0.4, -90.0), _sodium.lerp(Color.WHITE, 0.3), 0.1, 3.0)
	_tri_2e_passe()


## Volume de brouillard de densité négative, uniforme : retire une part du brouillard global.
func _eclaircir(b: AABB, densite: float) -> void:
	var f := FogVolume.new()
	f.size = b.size
	f.shape = RenderingServer.FOG_VOLUME_SHAPE_BOX
	var m := FogMaterial.new()
	m.density = densite
	m.edge_fade = 0.15
	f.material = m
	rendu.add_child(f)
	f.global_position = b.get_center()


func _parking() -> void:
	# lampadaires au sodium (poteau + projecteur), voitures bâchées, blocs de béton, la berline grise
	var poteau := mat("poteau", "rusty_painted_metal", 1.0, Color(0.35, 0.36, 0.37))
	for p in [Vector3(2.0, 0, -106.0), Vector3(20.0, 0, -112.0), Vector3(9.0, 0, -122.5)]:
		boite(structure, Vector3(0.18, 5.6, 0.18), p + Vector3(0, 2.8, 0), poteau, "metal")
		var vers: Vector3 = Vector3(11.0, 0, -112.0) - p
		var rot := rad_to_deg(atan2(-vers.x, -vers.z))
		lampe("sodium", p + Vector3(0, 5.5, 0) + vers.normalized() * 0.25, "aucune", rot, 1.4, 18.0)
		occupe.append(AABB(p - Vector3(0.4, 0, 0.4), Vector3(0.8, 6, 0.8)))
	modele("covered_car", Vector3(5.0, 0, -112.0), 90.0, "", true, "metal")
	modele("covered_car", Vector3(5.2, 0, -118.5), 85.0, "", true, "metal")
	modele("concrete_road_barrier_02", Vector3(14.0, 0, -103.5), 0.0, "", true, "beton")
	modele("concrete_road_barrier_02", Vector3(18.5, 0, -104.0), 10.0, "", true, "beton")
	modele("concrete_road_barrier_02", Vector3(1.5, 0, -101.8), 90.0, "", true, "beton")
	modele("barrel_03", Vector3(21.2, 0, -122.8), 0.0, "", true, "metal")
	var f := fret
	f.barriere(Vector3(21.3, 0, -110.0), 90.0)
	f.barriere(Vector3(21.3, 0, -112.4), 92.0)
	f.barriere(Vector3(0.9, 0, -106.5), 85.0)
	for i in 4:
		f.palette(Vector3(20.6, 0.144 * i, -101.6), 4.0 * i, "vide", 0, false)
	for i in 2:
		f.palette(Vector3(20.7, 0.144 * i, -103.3), -6.0 * i, "vide", 0, false)
	f.bloc(Vector3(20.6, 0, -101.6), Vector3(1.3, 0.6, 0.9), 0.0, "bois")
	f.bloc(Vector3(20.7, 0, -103.3), Vector3(1.3, 0.3, 0.9), 0.0, "bois")
	f.uld(Vector3(18.6, 0, -123.0), 0.0)
	f.objet("old_tyre", Vector3(1.1, 0.08, -121.6), 0.0)
	f.poser("old_tyre", Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(1.4, 0.3, -122.9)))
	f.objet("metal_jerrycan", Vector3(21.0, 0, -121.7), 50.0)
	for i in 3:
		f.palette(Vector3(19.8, 0.144 * i, -114.4), 85.0 + 6.0 * i, "vide", 0, false)
	f.bloc(Vector3(19.8, 0, -114.4), Vector3(0.95, 0.45, 1.3), 85.0, "bois")
	f.palette(Vector3(19.7, 0, -116.4), 90.0, "filet", 2)
	f.sac_gros(Vector3(20.9, 0, -118.6), 10.0)
	# emplacements peints (lignes blanches usées), flèche vers la sortie
	for z in [-108.8, -115.3, -121.6]:
		f.ligne("sol_ligne", Vector3(2.4, 0, z), Vector3(7.8, 0, z), 0.12, Color(1.6, 1.6, 1.6, 0.9))
	f.sol("sol_alto", Vector3(10.0, 0, -102.6), 1.4, 0.55, 180.0, Color(1, 1, 1, 0.8))
	_berline(VOITURE, 0.0)
	brume(AABB(Vector3(0, 0, -124), Vector3(22, 3, 23.8)), 0.02, Color(0.7, 0.66, 0.6))


## Berline grise laissée par Vincent : carrosserie en blocs (de nuit, sous le sodium), feux de position
## allumés. F sur la portière : fin du niveau.
func _berline(pos: Vector3, rot_y: float) -> void:
	voiture = ObjetInteractif.new()
	voiture.name = "Voiture"
	voiture.cle_aide = "AIDE_VOITURE"
	voiture.action = func(_j: Node) -> void: terminer()
	voiture.position = pos
	voiture.rotation_degrees.y = rot_y
	structure.add_child(voiture)
	var tole_v := StandardMaterial3D.new()
	tole_v.albedo_color = Color(0.32, 0.33, 0.34)
	tole_v.metallic = 0.6
	tole_v.roughness = 0.35
	var vitre := StandardMaterial3D.new()
	vitre.albedo_color = Color(0.02, 0.025, 0.03)
	vitre.metallic = 0.2
	vitre.roughness = 0.05
	var pneu := StandardMaterial3D.new()
	pneu.albedo_color = Color(0.03, 0.03, 0.03)
	pneu.roughness = 0.9
	var pieces := [
		[Vector3(1.8, 0.62, 4.6), Vector3(0, 0.58, 0), tole_v],
		[Vector3(1.6, 0.5, 2.4), Vector3(0, 1.14, 0.25), vitre],
		[Vector3(1.62, 0.06, 2.1), Vector3(0, 1.42, 0.3), tole_v],
	]
	for p in pieces:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = p[0]
		mi.mesh = bm
		mi.material_override = p[2]
		mi.position = p[1]
		voiture.add_child(mi)
	for w in [Vector3(-0.85, 0.33, 1.45), Vector3(0.85, 0.33, 1.45), Vector3(-0.85, 0.33, -1.45), Vector3(0.85, 0.33, -1.45)]:
		var mi := MeshInstance3D.new()
		var cy := CylinderMesh.new()
		cy.top_radius = 0.33
		cy.bottom_radius = 0.33
		cy.height = 0.22
		mi.mesh = cy
		mi.material_override = pneu
		mi.rotation_degrees.z = 90
		mi.position = w
		voiture.add_child(mi)
	# feux arrière (côté +Z) et veilleuses avant
	for s in [-0.7, 0.7]:
		for avant in [false, true]:
			var mi := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.28, 0.08, 0.03)
			mi.mesh = bm
			var e := StandardMaterial3D.new()
			e.albedo_color = Color(1, 0.1, 0.05) if not avant else Color(1, 0.75, 0.4)
			e.emission_enabled = true
			e.emission = e.albedo_color
			e.emission_energy_multiplier = 3.0
			mi.material_override = e
			mi.position = Vector3(s, 0.72, -2.31 if avant else 2.31)
			voiture.add_child(mi)
	var rouge := OmniLight3D.new()
	rouge.light_color = Color(1, 0.12, 0.05)
	rouge.light_energy = 0.5
	rouge.omni_range = 2.5
	rouge.position = Vector3(0, 0.7, 2.6)
	voiture.add_child(rouge)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(1.85, 1.45, 4.65)
	cs.shape = sh
	cs.position = Vector3(0, 0.73, 0)
	voiture.add_child(cs)
	occupe.append(AABB(pos - Vector3(1.4, 0, 2.8), Vector3(2.8, 1.6, 5.6)))


# ================================================================ gameplay

func _gameplay() -> void:
	# gardes (10) : patrouilles en monde, animations UAL / CMU
	point_garde("hangar_1", Vector3(2.0, 0, -19.5), 90.0, 1, "Pistol_Idle", [Vector3(2.0, 0, -19.5), Vector3(-7.0, 0, -18.0), Vector3(-7.5, 0, -27.0), Vector3(3.0, 0, -27.5)])
	point_garde("hangar_2", Vector3(9.0, 0, -26.5), -60.0, 2, "Cmu_Attente")
	point_garde("technique", Vector3(8.0, 0, -40.5), 0.0, 3, "Pistol_Idle", [Vector3(8.0, 0, -40.5), Vector3(8.0, 0, -32.0)])
	point_garde("douane_1", Vector3(-2.5, 0, -51.0), 30.0, 2, "Cmu_Attente")
	point_garde("douane_2", Vector3(2.5, 0, -54.5), 180.0, 1, "Pistol_Idle", [Vector3(2.5, 0, -54.5), Vector3(-6.0, 0, -50.5), Vector3(-6.0, 0, -54.5)])
	point_garde("geolier", Vector3(-10.0, 0, -48.6), 60.0, 4, "Pistol_Aim_Neutral")
	point_garde("tri_pause", Vector3(9.8, 0, -70.6), -30.0, 3, "Cmu_Attente")
	point_garde("tri_ronde", Vector3(-6.0, 0, -78.8), -90.0, 2, "Pistol_Idle", [Vector3(-6.0, 0, -78.8), Vector3(9.0, 0, -78.8), Vector3(9.0, 0, -86.5), Vector3(-4.0, 0, -86.5)])
	point_garde("tri_fond", Vector3(1.0, 0, -88.0), 10.0, 1, "Cmu_Regard")
	point_garde("parking", Vector3(8.0, 0, -108.5), 120.0, 4, "Pistol_Idle", [Vector3(8.0, 0, -108.5), Vector3(18.0, 0, -107.0), Vector3(12.0, 0, -121.0)])
	# couverts (IA) : derrière conteneurs, palettes, comptoir, tapis, blocs de béton
	for p in [Vector3(-6.6, 0, -9.4), Vector3(-1.2, 0, -10.0), Vector3(3.8, 0, -15.2), Vector3(-1.0, 0, -20.0), Vector3(6.4, 0, -25.5),
			Vector3(-8.5, 0, -23.6), Vector3(8.0, 0, -15.0), Vector3(7.6, 0, -34.0), Vector3(-4.6, 0, -46.0), Vector3(1.0, 0, -49.2),
			Vector3(-0.1, 0, -51.5), Vector3(-2.0, 0, -76.3), Vector3(4.0, 0, -76.3), Vector3(2.0, 0, -81.2), Vector3(-1.0, 0, -80.4),
			Vector3(11.0, 0, -87.3), Vector3(-6.5, 0, -88.2), Vector3(14.0, 0, -104.6), Vector3(5.0, 0, -110.0), Vector3(5.2, 0, -116.5)]:
		couvert(p)
	# otage : le manutentionnaire ligoté dans le bureau du fond ; il s'enfuit vers le hangar
	otage("otage_manutentionnaire", Vector3(-12.6, 0, -46.2), 90.0, [Vector3(-9.6, 0, -47.0), Vector3(-6.0, 0, -45.6), Vector3(-2.0, 0, -45.0), Vector3(-2.0, 0, -43.0), Vector3(5.0, 0, -43.0)])
	# documents : bordereau (bureau du chef), téléphone (coin pause de la zone de tri)
	var hauteur_chef := _hauteur_bureau(Vector3(-12.0, 0, -53.2))
	document("doc_bordereau", "bordereau", Vector3(-12.05, hauteur_chef, -53.0), 75.0, "DOC1_TITRE", "DOC1_TEXTE")
	var hauteur_pause := _hauteur_bureau(Vector3(10.8, 0, -69.2))
	document("doc_telephone", "telephone", Vector3(10.55, hauteur_pause, -69.25), 20.0, "DOC2_TITRE", "DOC2_TEXTE")
	# trousse de soin dans le local électrique, chargeur dans le couloir de tri
	_ramassable("trousse", Vector3(10.0, 0.42, -38.0))
	_ramassable("chargeur", Vector3(2.6, 0.0, -60.8))
	# points de contrôle
	point_controle("douane", AABB(Vector3(-3.0, 0, -46.6), Vector3(2.0, 2.4, 1.6)))
	point_controle("tri", AABB(Vector3(1.0, 0, -69.0), Vector3(2.0, 2.4, 2.4)))
	# radio de Faucon (sous-titres) : apprentissage discret des commandes, et deux ou trois indices
	zone_radio("RADIO_N1_02", AABB(Vector3(-9.2, 0, -12.0), Vector3(2.6, 2.5, 2.5)), ["accroupi"])
	zone_radio("RADIO_N1_03", AABB(Vector3(7.1, 0, -33.5), Vector3(1.8, 2.5, 2.5)), ["pencher_gauche", "pencher_droite"])
	zone_radio("RADIO_N1_04", AABB(Vector3(-3.5, 0, -44.0), Vector3(3.0, 2.5, 2.0)))
	zone_radio("RADIO_N1_06", AABB(Vector3(1.0, 0, -62.0), Vector3(2.0, 2.5, 2.0)), ["recharger", "interagir"])
	zone_radio("RADIO_N1_08", AABB(Vector3(9.0, 0, -97.5), Vector3(2.0, 2.5, 2.0)))
	zone_radio("RADIO_N1_09", AABB(Vector3(11.0, 0, -115.0), Vector3(6.0, 2.5, 4.0)))


## Hauteur du plateau du bureau placé en `pos` (zone occupée la plus proche), à défaut 0,76 m.
func _hauteur_bureau(pos: Vector3) -> float:
	for a in occupe:
		if a.has_point(pos + Vector3(0, 0.3, 0)) and a.size.y < 1.4 and a.size.x < 3.0:
			return a.end.y - 0.15
	return 0.76


func _ramassable(type: String, pos: Vector3) -> void:
	var o := StaticBody3D.new()
	o.set_script(load("res://scripts/test/objet_test.gd"))
	o.set("type", type)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	var m := StandardMaterial3D.new()
	if type == "trousse":
		bm.size = Vector3(0.22, 0.08, 0.15)
		m.albedo_color = Color(0.5, 0.08, 0.06)
	else:
		bm.size = Vector3(0.03, 0.12, 0.035)
		m.albedo_color = Color(0.04, 0.04, 0.045)
	mi.mesh = bm
	mi.material_override = m
	o.add_child(mi)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = bm.size + Vector3.ONE * 0.06
	cs.shape = sh
	o.add_child(cs)
	o.position = pos + Vector3(0, bm.size.y / 2.0, 0)
	gameplay.add_child(o)


# ================================================================ narration

func lignes_intro() -> Array:
	return [tr("NIV1_INTRO_1"), tr("NIV1_INTRO_2"), tr("NIV1_INTRO_3"), tr("NIV1_INTRO_4"), tr("NIV1_INTRO_5")]


func debut_niveau() -> void:
	radio.dire("RADIO_N1_01")


func otage_libere(_o: Otage) -> void:
	radio.dire("RADIO_N1_05")


func document_lu(d: DocumentNiveau) -> void:
	if d.id == "doc_bordereau":
		radio.dire("RADIO_N1_07")
	elif d.id == "doc_telephone":
		radio.dire("RADIO_N1_10")


# ================================================================ captures, parcours, vidéo

func cadrages() -> Dictionary:
	return {
		"arrivee": {"pos": Vector3(-7.7, 0.06, -3.6), "regard": Vector3(-6.0, 1.6, -18.0), "attente": 3.5},
		"hangar": {"pos": Vector3(-7.0, 0.06, -10.6), "regard": Vector3(4.0, 1.4, -24.0), "attente": 3.5},
		"douane": {"pos": Vector3(-1.4, 0.06, -45.0), "regard": Vector3(-6.0, 1.0, -53.0), "attente": 3.5},
		"tri_large": {"pos": Vector3(11.5, 0.06, -88.5), "regard": Vector3(-6.0, 1.6, -70.0), "attente": 3.5},
		"bureau_document": {"pos": Vector3(-10.4, 0.06, -53.0), "regard": Vector3(-12.05, 0.8, -53.0), "attente": 3.0},
		"controle_rayon": {"pos": Vector3(10.2, 0.06, -79.5), "regard": Vector3(13.3, 1.4, -78.0), "attente": 3.0},
		"controle_fret": {"pos": Vector3(3.0, 0.06, -20.5), "regard": Vector3(10.0, 1.0, -24.0), "attente": 3.0},
		"tri": {"pos": Vector3(2.4, 0.06, -68.2), "regard": Vector3(0.0, 1.5, -80.0), "attente": 3.5},
		"otage": {"pos": Vector3(-9.4, 0.06, -47.4), "regard": Vector3(-12.6, 1.3, -46.4), "attente": 4.0},
		"document": {"pos": Vector3(-10.4, 0.06, -53.0), "regard": Vector3(-12.05, 0.8, -53.0), "attente": 3.0,
			"prep": func() -> void: get_tree().create_timer(1.8).timeout.connect(func() -> void: documents[0].interagir(joueur))},
		"telephone": {"pos": Vector3(10.6, 0.06, -67.6), "regard": Vector3(10.55, 0.8, -69.25), "attente": 3.0,
			"prep": func() -> void: get_tree().create_timer(1.8).timeout.connect(func() -> void: documents[1].interagir(joueur))},
		"parking": {"pos": Vector3(10.0, 0.06, -101.6), "regard": Vector3(16.0, 1.0, -117.0), "attente": 3.5},
		"score": {"pos": Vector3(14.5, 0.06, -113.5), "regard": Vector3(16.0, 1.0, -117.0), "attente": 3.0,
			"prep": func() -> void: get_tree().create_timer(1.5).timeout.connect(_score_exemple)},
	}


## Score d'exemple pour la capture de l'écran de fin (une partie plausible).
func _score_exemple() -> void:
	var s: Score = get_node("/root/Jeu").score
	s.tirs = 41
	s.touches = 27
	s.tues = 9
	s.temps = 563.0
	s.morts_joueur = 1
	s.otages_liberes = ["otage_manutentionnaire"]
	s.documents = ["doc_bordereau", "doc_telephone"]
	terminer()


## Neutralise tous les gardes d'entrée (balle dans la tête « du joueur ») : le parcours ne vérifie que
## le chemin, les points de contrôle, la mort, l'otage, les documents et la fin.
func _neutraliser_gardes() -> void:
	for id in gardes:
		var g: CorpsGarde = gardes[id]
		if is_instance_valid(g) and g.vivant:
			g.recevoir_tir(80.0, "Head", g.global_position + Vector3(0, 1.62, 0), Vector3.ZERO, Vector3(0.2, -0.1, -1).normalized(), joueur)


func etapes_parcours() -> Array:
	var jeu := get_node("/root/Jeu")
	var o: Otage = otages[0]
	return [
		{"appel": _neutraliser_gardes},
		{"attendre": 0.5},
		{"aller": Vector3(-8.0, 0, -10.5)},
		{"aller": Vector3(8.0, 0, -28.8)},
		{"aller": Vector3(8.0, 0, -31.5)},
		{"aller": Vector3(8.0, 0, -42.8)},
		{"aller": Vector3(-2.0, 0, -43.0)},
		{"aller": Vector3(-2.0, 0, -45.8)},
		{"verifier": func() -> String: return "" if "douane" in points_faits else "point de contrôle douane non atteint", "nom": "point de contrôle douane"},
		{"aller": Vector3(-7.4, 0, -47.0)},
		{"aller": Vector3(-11.1, 0, -46.9)},
		{"interagir": o, "haut": 0.8},
		{"attendre": 1.0},
		{"verifier": func() -> String: return "" if jeu.score.otages_liberes.size() == 1 else "otage non compté", "nom": "otage libéré et compté"},
		{"aller": Vector3(-7.4, 0, -47.0)},
		{"aller": Vector3(-7.4, 0, -53.0)},
		{"aller": Vector3(-11.0, 0, -53.0)},
		{"interagir": documents[0], "haut": 0.02},
		{"attendre": 1.0},
		{"aller": Vector3(2.0, 0, -55.0)},
		{"aller": Vector3(2.0, 0, -62.0)},
		{"aller": Vector3(2.0, 0, -68.0)},
		{"verifier": func() -> String: return "" if "tri" in points_faits else "point de contrôle tri non atteint", "nom": "point de contrôle tri"},
		{"aller": Vector3(3.0, 0, -73.0)},
		{"mourir": true},
		{"verifier": func() -> String:
			if joueur.global_position.distance_to(Vector3(2.0, 0, -68.0)) > 2.5:
				return "rechargé loin du point de contrôle : %s" % str(joueur.global_position)
			if jeu.score.documents.size() != 1 or jeu.score.otages_liberes.size() != 1:
				return "documents ou otage perdus au rechargement"
			if jeu.score.morts_joueur != 1:
				return "mort non comptée"
			for id in gardes:
				if is_instance_valid(gardes[id]) and (gardes[id] as CorpsGarde).vivant:
					return "garde %s revenu à la vie" % id
			return "", "nom": "rechargement au point de contrôle (joueur, otage, document, gardes, mort comptée)"},
		{"aller": Vector3(10.6, 0, -67.7)},
		{"interagir": documents[1], "haut": 0.01},
		{"attendre": 1.0},
		{"verifier": func() -> String: return "" if jeu.score.documents.size() == 2 else "téléphone non compté", "nom": "deux documents"},
		{"aller": Vector3(10.0, 0, -90.5)},
		{"aller": Vector3(10.0, 0, -93.0)},
		{"aller": Vector3(10.0, 0, -101.5)},
		{"aller": Vector3(14.3, 0, -116.4)},
		{"interagir": voiture, "haut": 0.9},
		{"attendre": 1.0},
		{"verifier": func() -> String:
			if not fini:
				return "fin non déclenchée"
			if not (jeu.donnees["niveaux_debloques"] as Array).has(2):
				return "niveau 2 non débloqué"
			return "", "nom": "fin du niveau, niveau 2 débloqué"},
	]


func etapes_video() -> Array:
	ecrans.auto_lecture = 1.9
	var o: Otage = otages[0]
	var cible := func(id: String, os: String) -> Vector3:
		var g: CorpsGarde = gardes.get(id)
		if g == null or not is_instance_valid(g):
			return Vector3.ZERO
		var hb := g.get_node_or_null("hb_" + os) as Node3D
		return hb.global_position if hb else g.global_position + Vector3(0, 1.4, 0)
	return [
		# 1. sortie du conteneur, dans le noir du hangar
		{"teleporter": Vector3(-8.0, 0.06, -3.0), "lacet": 0.0, "tangage": -6.0},
		{"aller": Vector3(-7.6, 0, -9.6), "courir": false, "rayon": 0.3},
		{"regarder": Vector3(-1.0, 1.4, -19.0), "duree": 1.0, "vitesse": 1.2},
		# 2. bureaux de la douane
		{"teleporter": Vector3(-2.0, 0.06, -44.6), "lacet": 0.0},
		{"aller": Vector3(-2.2, 0, -48.6), "courir": false, "rayon": 0.3},
		{"regarder": Vector3(-6.0, 1.0, -53.0), "duree": 1.0, "vitesse": 1.4},
		# 3. l'otage
		{"teleporter": Vector3(-10.7, 0.06, -47.3), "lacet": 75.0, "tangage": -15.0},
		{"interagir": o, "haut": 0.8},
		{"regarder": Vector3(-12.6, 1.3, -46.2), "duree": 1.8, "vitesse": 0.8},
		# 4. le bordereau
		{"teleporter": Vector3(-10.4, 0.06, -53.0), "lacet": 90.0, "tangage": -40.0},
		{"interagir": documents[0], "haut": 0.02},
		{"attendre": 0.8},
		# 5. zone de tri : un garde abattu au bout des tapis
		{"teleporter": Vector3(-9.4, 0.06, -73.6), "lacet": -25.0},
		{"aller": Vector3(-9.4, 0, -76.0), "courir": false, "rayon": 0.3},
		{"regarder": cible.call("tri_ronde", "spine_03"), "duree": 1.2, "vitesse": 2.0, "viser": true},
		{"tirer": cible.call("tri_ronde", "spine_03")},
		{"attendre": 0.35},
		{"tirer": cible.call("tri_ronde", "Head")},
		{"attendre": 1.6},
		# 6. score
		{"appel": _score_exemple},
		{"attendre": 2.2},
	]
