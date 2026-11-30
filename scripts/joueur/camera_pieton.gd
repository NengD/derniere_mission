class_name CameraPieton
extends CanvasLayer
## Couche d'image « caméra-piéton » réutilisable : shader plein écran (direction A), incrustation
## REC + horodatage + identifiant de la caméra, sous-titres, texte d'aide d'interaction et HUD
## optionnel (munitions, point de visée), invisible par défaut.
## Le joueur pilote : motion (flou d'après la rotation), flash, sang, blessure.

## heure affichée au départ (secondes depuis minuit) et date de l'horodatage
var heure_depart := 3 * 3600 + 14 * 60 + 27
var date := "14/03/2027"

var post: ShaderMaterial
var _ecran: ColorRect
var _rec: Label
var _point_rec: ColorRect
var _id: Label
var _sous_titre: Label
var _aide: Label
var _munitions: Label
var _viseur: ColorRect
var _t := 0.0
var _sous_titre_reste := 0.0
var _flash := 0.0
var _sang := 0.0
var _blessure := 0.0
var _motion := Vector2.ZERO
## petites saccades d'image (images répétées, comme une caméra qui perd des images) ;
## coupées par l'option « mal des transports » et dosées par « effet_camera »
var saccades := true
var _saccades_ok := true
var _intensite := 1.0
var _proch_saccade := 3.0
var _gel := 0
var _rng := RandomNumberGenerator.new()
var _image := 0


func _ready() -> void:
	layer = 10
	_ecran = ColorRect.new()
	_ecran.name = "effet"
	_ecran.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ecran.mouse_filter = Control.MOUSE_FILTER_IGNORE
	post = ShaderMaterial.new()
	post.shader = load("res://shaders/camera_pieton.gdshader")
	_ecran.material = post
	add_child(_ecran)
	# l'étalonnage (direction A, réglé d'après des images de vraies caméras-piétons et
	# de Better Than Dead / Unrecord) est dans les valeurs par défaut du shader

	_point_rec = ColorRect.new()
	_point_rec.color = Color(0.95, 0.08, 0.05)
	_point_rec.size = Vector2(16, 16)
	_point_rec.position = Vector2(40, 56)
	_point_rec.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_point_rec)
	_rec = _label(Vector2(64, 46), 26, Color(0.92, 0.92, 0.9, 0.85))
	_id = _label(Vector2(64, 80), 18, Color(0.85, 0.85, 0.82, 0.6))
	_id.text = tr("CAM_ID")

	# sous-titre : largeur relative à l'écran (12 % de marge de chaque côté), collé en bas, il grandit
	# vers le haut s'il passe sur plusieurs lignes ; l'interface entière est mise à l'échelle
	# (project.godot : stretch canvas_items, base 1920 × 1080, aspect expand)
	_sous_titre = _label(Vector2.ZERO, 30, Color(0.95, 0.95, 0.92))
	_sous_titre.anchor_left = 0.12
	_sous_titre.anchor_right = 0.88
	_sous_titre.anchor_top = 1.0
	_sous_titre.anchor_bottom = 1.0
	_sous_titre.offset_left = 0
	_sous_titre.offset_right = 0
	_sous_titre.offset_top = -90
	_sous_titre.offset_bottom = -90
	_sous_titre.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_sous_titre.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sous_titre.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_sous_titre.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sous_titre.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.75))
	_sous_titre.add_theme_constant_override("outline_size", 6)
	_sous_titre.visible = false

	_aide = _label(Vector2.ZERO, 22, Color(0.9, 0.9, 0.86, 0.8))
	_aide.set_anchors_preset(Control.PRESET_CENTER)
	_aide.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_aide.offset_left = -400
	_aide.offset_right = 400
	_aide.offset_top = 70
	_aide.offset_bottom = 110
	_aide.visible = false

	_munitions = _label(Vector2.ZERO, 24, Color(0.9, 0.9, 0.86, 0.75))
	_munitions.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_munitions.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_munitions.offset_left = -300
	_munitions.offset_right = -60
	_munitions.offset_top = -90
	_munitions.offset_bottom = -50

	_viseur = ColorRect.new()
	_viseur.color = Color(0.95, 0.95, 0.9, 0.7)
	_viseur.size = Vector2(4, 4)
	_viseur.set_anchors_preset(Control.PRESET_CENTER)
	_viseur.offset_left = -2
	_viseur.offset_top = -2
	_viseur.offset_right = 2
	_viseur.offset_bottom = 2
	_viseur.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_viseur)

	if has_node("/root/Reglages"):
		get_node("/root/Reglages").connect("change", appliquer_reglages)
	appliquer_reglages()
	_maj_rec()


func _label(pos: Vector2, taille: int, couleur: Color) -> Label:
	var l := Label.new()
	l.position = pos
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", taille)
	l.add_theme_color_override("font_color", couleur)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 2)
	add_child(l)
	return l


func _reglage(cle: String, defaut):
	if has_node("/root/Reglages"):
		var v = get_node("/root/Reglages").call("get_v", cle)
		return defaut if v == null else v
	return defaut


func appliquer_reglages() -> void:
	_intensite = float(_reglage("effet_camera", 1.0))
	post.set_shader_parameter("intensity", _intensite)
	var mal: bool = _reglage("mal_des_transports", false)
	_saccades_ok = not mal
	post.set_shader_parameter("distortion", 0.0 if mal else 0.42)
	post.set_shader_parameter("zoom_fit", 1.0 if mal else 0.72)
	post.set_shader_parameter("motion_blur", 0.25 if mal else 0.7)
	_munitions.visible = bool(_reglage("afficher_munitions", false))
	_viseur.visible = bool(_reglage("afficher_point", false))


func _process(delta: float) -> void:
	_t += delta
	_image += 1
	post.set_shader_parameter("frame_seed", float(_image % 9973))
	_saccade(delta)
	_maj_rec()
	_flash = max(0.0, _flash - delta * 2.5)
	post.set_shader_parameter("flash", _flash)
	post.set_shader_parameter("motion", _motion)
	post.set_shader_parameter("blood", _sang)
	post.set_shader_parameter("hurt", _blessure)
	if _sous_titre_reste > 0.0:
		_sous_titre_reste -= delta
		if _sous_titre_reste <= 0.0:
			_sous_titre.visible = false


## Image répétée : on suspend le dessin 1 à 3 images (le jeu continue), l'écran garde la
## dernière image puis « saute » — plus fréquent quand la caméra bouge vite.
func _saccade(delta: float) -> void:
	if _gel > 0:
		_gel -= 1
		if _gel == 0:
			RenderingServer.render_loop_enabled = true
		return
	if not (saccades and _saccades_ok) or _intensite <= 0.05:
		return
	_proch_saccade -= delta * (1.0 + clamp(_motion.length() * 4.0, 0.0, 4.0))
	if _proch_saccade <= 0.0:
		_proch_saccade = _rng.randf_range(2.0, 7.0) / _intensite
		_gel = _rng.randi_range(1, 2 if _intensite < 0.6 else 3)
		RenderingServer.render_loop_enabled = false


func _exit_tree() -> void:
	RenderingServer.render_loop_enabled = true


func _maj_rec() -> void:
	var s := heure_depart + int(_t)
	_rec.text = "%s   %s   %02d:%02d:%02d" % [tr("CAM_REC"), date, (s / 3600) % 24, (s / 60) % 60, s % 60]
	_point_rec.visible = fmod(_t, 1.0) < 0.6


# ---------------------------------------------------------------- API

## Déplacement apparent de l'image (UV/s), d'après la rotation de la caméra.
func regler_mouvement(v: Vector2) -> void:
	_motion = v


func eblouir(v: float) -> void:
	_flash = max(_flash, v)


## Sang sur l'objectif (0 à 1) et vision trouble (0 à 1).
func regler_blessure(sang: float, trouble: float) -> void:
	_sang = clamp(sang, 0.0, 1.0)
	_blessure = clamp(trouble, 0.0, 1.0)


## Sous-titre (texte déjà traduit) affiché `duree` secondes ; texte vide = efface.
## Une nouvelle réplique remplace l'ancienne.
func sous_titre(texte: String, duree := 4.0) -> void:
	_sous_titre.text = texte
	_sous_titre.visible = texte != ""
	_sous_titre_reste = duree if texte != "" else 0.0


## Texte du sous-titre affiché ("" si aucun) : pour les tests.
func sous_titre_affiche() -> String:
	return _sous_titre.text if _sous_titre.visible else ""


func sous_titre_controle() -> Label:
	return _sous_titre


## Texte d'aide d'interaction (déjà traduit) ; vide = masqué.
func aide(texte: String) -> void:
	_aide.text = texte
	_aide.visible = texte != ""


func munitions(dans_arme: int, reserve: int) -> void:
	_munitions.text = tr("HUD_MUNITIONS") % [dans_arme, reserve]
