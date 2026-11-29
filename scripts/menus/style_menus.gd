class_name StyleMenus
extends RefCounted
## Thème commun des menus et écrans (sobre : texte clair sur noir, survol discret, comme l'interface
## d'un lecteur de vidéos de caméra-piéton). Polices du système seulement (rien n'est distribué).

static var _theme: Theme
static var _mono: SystemFont


static func police() -> Font:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Bahnschrift", "Roboto Condensed", "DejaVu Sans Condensed", "Liberation Sans Narrow", "Arial Narrow", "sans-serif"])
	f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	return f


static func mono() -> Font:
	if _mono == null:
		_mono = SystemFont.new()
		_mono.font_names = PackedStringArray(["Consolas", "DejaVu Sans Mono", "Liberation Mono", "Courier New", "monospace"])
	return _mono


static func theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	t.default_font = police()
	t.default_font_size = 26
	var clair := Color(0.9, 0.9, 0.86)
	var gris := Color(0.55, 0.56, 0.54)
	t.set_color("font_color", "Label", clair)
	t.set_color("font_color", "Button", Color(0.78, 0.78, 0.75))
	t.set_color("font_hover_color", "Button", Color(1, 1, 1))
	t.set_color("font_focus_color", "Button", Color(1, 1, 1))
	t.set_color("font_pressed_color", "Button", Color(0.95, 0.35, 0.25))
	t.set_color("font_disabled_color", "Button", Color(0.35, 0.35, 0.34))
	var vide := StyleBoxEmpty.new()
	vide.content_margin_left = 18
	vide.content_margin_right = 18
	vide.content_margin_top = 6
	vide.content_margin_bottom = 6
	var survol := StyleBoxFlat.new()
	survol.bg_color = Color(1, 1, 1, 0.07)
	survol.border_color = Color(0.95, 0.2, 0.12)
	survol.border_width_left = 4
	survol.content_margin_left = 18
	survol.content_margin_right = 18
	survol.content_margin_top = 6
	survol.content_margin_bottom = 6
	for etat in ["normal", "disabled"]:
		t.set_stylebox(etat, "Button", vide)
	for etat in ["hover", "focus", "pressed"]:
		t.set_stylebox(etat, "Button", survol)
	t.set_constant("h_separation", "Button", 10)
	var panneau := StyleBoxFlat.new()
	panneau.bg_color = Color(0.02, 0.02, 0.02, 0.9)
	panneau.border_color = Color(0.3, 0.3, 0.29, 0.6)
	panneau.set_border_width_all(1)
	panneau.set_content_margin_all(28)
	t.set_stylebox("panel", "PanelContainer", panneau)
	t.set_stylebox("panel", "Panel", panneau)
	t.set_color("font_color", "CheckBox", clair)
	t.set_color("font_hover_color", "CheckBox", Color.WHITE)
	t.set_stylebox("normal", "CheckBox", vide)
	t.set_stylebox("hover", "CheckBox", survol)
	t.set_stylebox("focus", "CheckBox", survol)
	t.set_stylebox("pressed", "CheckBox", vide)
	t.set_stylebox("hover_pressed", "CheckBox", survol)
	t.set_color("font_color", "OptionButton", clair)
	var cadre := StyleBoxFlat.new()
	cadre.bg_color = Color(1, 1, 1, 0.05)
	cadre.set_content_margin_all(6)
	cadre.content_margin_left = 12
	t.set_stylebox("normal", "OptionButton", cadre)
	t.set_stylebox("hover", "OptionButton", survol)
	t.set_stylebox("focus", "OptionButton", survol)
	t.set_stylebox("pressed", "OptionButton", survol)
	# curseurs : fin rail gris, poignée claire
	var rail := StyleBoxFlat.new()
	rail.bg_color = Color(1, 1, 1, 0.15)
	rail.content_margin_top = 2
	rail.content_margin_bottom = 2
	t.set_stylebox("slider", "HSlider", rail)
	var plein := StyleBoxFlat.new()
	plein.bg_color = Color(0.85, 0.3, 0.2, 0.8)
	plein.content_margin_top = 2
	plein.content_margin_bottom = 2
	t.set_stylebox("grabber_area", "HSlider", plein)
	t.set_stylebox("grabber_area_highlight", "HSlider", plein)
	t.set_color("font_color", "RichTextLabel", clair)
	t.set_color("default_color", "RichTextLabel", clair)
	t.set_color("font_color", "LineEdit", clair)
	t.set_stylebox("panel", "TabContainer", panneau)
	t.set_color("font_selected_color", "TabContainer", Color.WHITE)
	t.set_color("font_unselected_color", "TabContainer", gris)
	_theme = t
	return t


static func titre(texte: String, taille := 44) -> Label:
	var l := Label.new()
	l.text = texte
	l.add_theme_font_size_override("font_size", taille)
	l.add_theme_color_override("font_color", Color(0.94, 0.94, 0.9))
	return l


static func texte(t: String, taille := 24, couleur := Color(0.82, 0.82, 0.78)) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", taille)
	l.add_theme_color_override("font_color", couleur)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


static func bouton(t: String, action: Callable, taille := 30) -> Button:
	var b := Button.new()
	b.text = t
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_size_override("font_size", taille)
	b.pressed.connect(action)
	b.focus_mode = Control.FOCUS_ALL
	return b


## Fond noir plein écran (bloque la souris).
static func fond(opacite := 1.0) -> ColorRect:
	var c := ColorRect.new()
	c.color = Color(0, 0, 0, opacite)
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_STOP
	return c


static func centre(enfant: Control) -> CenterContainer:
	var c := CenterContainer.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(enfant)
	return c
