extends Control
## Écran-titre : Nouvelle partie, Continuer (si une partie est en cours), Options, Quitter.
## Fond : image « morte » de caméra-piéton (bruit numérique, horodatage) ; avertissement 18+.
## Argument « -- photo <png> [options] » : capture de l'écran (sans entrée réelle) puis quitte.

const SHADER_FOND := """
shader_type canvas_item;
uniform float t = 0.0;
float h(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void fragment() {
	vec2 uv = UV;
	float n = h(floor(uv * vec2(480.0, 270.0)) + floor(t * 24.0));
	float ligne = 0.5 + 0.5 * sin(uv.y * 900.0 + t * 3.0);
	float v = 0.035 + n * 0.05 * (0.7 + 0.3 * ligne);
	float vign = smoothstep(1.15, 0.3, length((uv - 0.5) * vec2(1.6, 1.0)));
	COLOR = vec4(vec3(v * 0.9, v, v * 0.95) * vign, 1.0);
}
"""

var _menu: VBoxContainer
var _options: PanneauOptions
var _chargement: Label
var _fond: ColorRect
var _rec: Label
var _t := 0.0
var _mode := ""
var _sortie := ""


func _jeu() -> Node:
	return get_node("/root/Jeu")


func _ready() -> void:
	theme = StyleMenus.theme()
	var a := OS.get_cmdline_user_args()
	# « -- niveau<N> [mode sortie vue] » : ouvre directement le niveau N (le jeu exporté refuse un
	# chemin de scène sur la ligne de commande) ; le niveau ignore ce premier argument.
	if a.size() >= 1 and a[0].begins_with("niveau") and a[0].substr(6).is_valid_int():
		var n := a[0].substr(6).to_int()
		var scene := str(_jeu().info_niveau(n).get("scene", ""))
		if scene == "":
			scene = "res://scenes/niveaux/niveau_%d.tscn" % n
		if a.size() == 1:
			_jeu().commencer_niveau(n)
		set_process(false)
		get_tree().change_scene_to_file.call_deferred(scene)
		return
	if a.size() >= 2 and a[0] == "photo":
		_mode = "photo"
		_sortie = a[1]
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_fond = ColorRect.new()
	_fond.set_anchors_preset(Control.PRESET_FULL_RECT)
	var sm := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = SHADER_FOND
	sm.shader = sh
	_fond.material = sm
	add_child(_fond)
	_rec = StyleMenus.texte("", 24, Color(0.9, 0.9, 0.86, 0.7))
	_rec.add_theme_font_override("font", StyleMenus.mono())
	_rec.autowrap_mode = TextServer.AUTOWRAP_OFF
	_rec.position = Vector2(64, 46)
	add_child(_rec)

	var marge := MarginContainer.new()
	marge.set_anchors_preset(Control.PRESET_FULL_RECT)
	marge.add_theme_constant_override("margin_left", 140)
	marge.add_theme_constant_override("margin_top", 220)
	add_child(marge)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	marge.add_child(v)
	var titre := StyleMenus.titre(tr("JEU_TITRE"), 96)
	v.add_child(titre)
	v.add_child(StyleMenus.texte(tr("JEU_SOUS_TITRE"), 28, Color(0.65, 0.65, 0.62)))
	var esp := Control.new()
	esp.custom_minimum_size.y = 50
	v.add_child(esp)
	_menu = VBoxContainer.new()
	_menu.add_theme_constant_override("separation", 4)
	v.add_child(_menu)
	var continuer := StyleMenus.bouton(tr("MENU_CONTINUER"), _continuer, 34)
	continuer.disabled = not _jeu().a_une_partie()
	_menu.add_child(StyleMenus.bouton(tr("MENU_NOUVELLE"), _nouvelle, 34))
	_menu.add_child(continuer)
	_menu.add_child(StyleMenus.bouton(tr("MENU_OPTIONS"), func() -> void:
		_menu.visible = false
		_options.visible = true, 34))
	_menu.add_child(StyleMenus.bouton(tr("MENU_QUITTER"), func() -> void: get_tree().quit(), 34))
	_chargement = StyleMenus.texte(tr("CHARGEMENT"), 30)
	_chargement.add_theme_font_override("font", StyleMenus.mono())
	_chargement.visible = false
	v.add_child(_chargement)

	var avert := StyleMenus.texte(tr("JEU_AVERTISSEMENT"), 20, Color(0.85, 0.3, 0.22, 0.9))
	avert.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	avert.offset_left = 140
	avert.offset_top = -90
	avert.offset_right = 1500
	avert.offset_bottom = -50
	add_child(avert)

	_options = PanneauOptions.new()
	_options.visible = false
	_options.ferme.connect(func() -> void:
		_options.visible = false
		_menu.visible = true)
	add_child(StyleMenus.centre(_options))
	if _mode == "photo" and a.size() > 2 and a[2] == "options":
		_menu.visible = false
		_options.visible = true
	(_menu.get_child(1 if not continuer.disabled else 0) as Control).grab_focus.call_deferred()


func _process(delta: float) -> void:
	_t += delta
	(_fond.material as ShaderMaterial).set_shader_parameter("t", _t)
	var s := 3 * 3600 + 14 * 60 + int(_t)
	_rec.text = "%s   14/03/2027   %02d:%02d:%02d   %s" % [tr("CAM_REC") if fmod(_t, 1.0) < 0.6 else "   ", (s / 3600) % 24, (s / 60) % 60, s % 60, tr("CAM_ID")]
	if _mode == "photo" and _t > 0.8:
		_mode = "fait"
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_sortie)
		print("CAPTURE ", _sortie)
		get_tree().quit()


func _nouvelle() -> void:
	_jeu().commencer_niveau(1)
	_lancer(1)


func _continuer() -> void:
	_lancer(_jeu().continuer())


## Le chargement d'un niveau (cuisson de la lumière, navigation) prend quelques secondes : on affiche
## « Chargement… » d'abord.
func _lancer(n: int) -> void:
	var scene := str(_jeu().info_niveau(n).get("scene", ""))
	if scene == "":
		scene = "res://scenes/niveaux/niveau_1.tscn"
	_menu.visible = false
	_chargement.visible = true
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().change_scene_to_file(scene)
