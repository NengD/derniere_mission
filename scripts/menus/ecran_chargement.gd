class_name EcranChargement
extends CanvasLayer
## Écran de chargement d'un niveau (au-dessus de tout) : fond noir, « Chargement… » en police
## mono, point REC qui clignote et barre de progression fine. Le niveau se construit en plusieurs
## images derrière lui (la fenêtre ne gèle pas). `avancer(fraction)` ; `fermer()` fond puis libère.
## Sert aussi de rideau noir pendant une reprise au point de contrôle (`rideau()`).

var _fond: ColorRect
var _texte: Label
var _point: ColorRect
var _barre: ColorRect
var _rail: ColorRect
var _t := 0.0
var _cible := 0.0
var _fraction := 0.0
var _ferme := false


func _ready() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	var racine := Control.new()
	racine.set_anchors_preset(Control.PRESET_FULL_RECT)
	racine.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(racine)
	_fond = ColorRect.new()
	_fond.color = Color.BLACK
	_fond.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fond.mouse_filter = Control.MOUSE_FILTER_IGNORE
	racine.add_child(_fond)
	_texte = StyleMenus.texte(tr("CHARGEMENT"), 30, Color(0.85, 0.85, 0.82))
	_texte.add_theme_font_override("font", StyleMenus.mono())
	_texte.autowrap_mode = TextServer.AUTOWRAP_OFF
	_texte.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_texte.offset_left = 140
	_texte.offset_top = -170
	_texte.offset_right = 900
	_texte.offset_bottom = -126
	_texte.mouse_filter = Control.MOUSE_FILTER_IGNORE
	racine.add_child(_texte)
	_point = ColorRect.new()
	_point.color = Color(0.95, 0.08, 0.05)
	_point.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_point.offset_left = 108
	_point.offset_top = -157
	_point.offset_right = 124
	_point.offset_bottom = -141
	_point.mouse_filter = Control.MOUSE_FILTER_IGNORE
	racine.add_child(_point)
	_rail = ColorRect.new()
	_rail.color = Color(1, 1, 1, 0.12)
	_rail.anchor_left = 0.0
	_rail.anchor_right = 1.0
	_rail.anchor_top = 1.0
	_rail.anchor_bottom = 1.0
	_rail.offset_left = 140
	_rail.offset_right = -140
	_rail.offset_top = -112
	_rail.offset_bottom = -109
	_rail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	racine.add_child(_rail)
	_barre = ColorRect.new()
	_barre.color = Color(0.85, 0.3, 0.2, 0.85)
	_barre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rail.add_child(_barre)
	_maj()


## Rideau noir sans texte ni barre (reprise au point de contrôle).
func rideau() -> void:
	_texte.visible = false
	_rail.visible = false
	_point.visible = false


func avancer(fraction: float) -> void:
	_cible = clampf(maxf(_cible, fraction), 0.0, 1.0)


func fermer(duree := 0.35) -> void:
	if _ferme:
		return
	_ferme = true
	_cible = 1.0
	var tw := create_tween()
	tw.tween_property(get_child(0), "modulate:a", 0.0, duree)
	tw.tween_callback(queue_free)


func _process(delta: float) -> void:
	_t += delta
	_fraction = move_toward(_fraction, _cible, delta * 1.5)
	_maj()


func _maj() -> void:
	_point.modulate.a = 1.0 if fmod(_t, 1.0) < 0.6 else 0.0
	var points := int(_t * 2.0) % 4
	_texte.text = tr("CHARGEMENT").trim_suffix("…").trim_suffix("...") + ".".repeat(points)
	_barre.size = Vector2(_rail.size.x * _fraction, _rail.size.y)
