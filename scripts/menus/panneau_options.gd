class_name PanneauOptions
extends PanelContainer
## Options (écran-titre et pause) : sensibilité, champ de vision, effet caméra-piéton, mal des
## transports, violence, qualité, volumes, touches réassignables (Commandes). Enregistrées tout de suite
## (Reglages et Commandes écrivent dans user://).

signal ferme

const ACTIONS := ["avancer", "reculer", "gauche", "droite", "courir", "accroupi", "pencher_gauche",
	"pencher_droite", "sauter", "tirer", "viser", "recharger", "interagir", "soigner", "documents", "pause"]

var _attente := ""          # action en attente d'une nouvelle touche
var _boutons_touches := {}


func _reg() -> Node:
	return get_node("/root/Reglages")


func _cmd() -> Node:
	return get_node("/root/Commandes")


func _ready() -> void:
	theme = StyleMenus.theme()
	custom_minimum_size = Vector2(980, 760)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	add_child(v)
	v.add_child(StyleMenus.titre(tr("MENU_OPTIONS"), 40))
	var onglets := TabContainer.new()
	onglets.size_flags_vertical = Control.SIZE_EXPAND_FILL
	onglets.add_theme_font_size_override("font_size", 24)
	v.add_child(onglets)
	onglets.add_child(_page_jeu())
	onglets.add_child(_page_son())
	onglets.add_child(_page_touches())
	for i in onglets.get_tab_count():
		onglets.set_tab_title(i, tr(["OPT_ONGLET_JEU", "OPT_ONGLET_SON", "OPT_ONGLET_TOUCHES"][i]))
	var bas := HBoxContainer.new()
	bas.add_child(StyleMenus.bouton(tr("MENU_RETOUR"), func() -> void: ferme.emit()))
	v.add_child(bas)


func _r(cle: String):
	return _reg().get_v(cle)


func _grille() -> GridContainer:
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 30)
	g.add_theme_constant_override("v_separation", 12)
	return g


func _ligne(g: GridContainer, cle_texte: String, c: Control) -> void:
	var l := StyleMenus.texte(tr(cle_texte), 24)
	l.custom_minimum_size.x = 380
	g.add_child(l)
	c.custom_minimum_size.x = 420
	g.add_child(c)


func _curseur(g: GridContainer, cle_texte: String, cle: String, mini: float, maxi: float, pas: float, format := "%.2f") -> void:
	var h := HBoxContainer.new()
	var s := HSlider.new()
	s.min_value = mini
	s.max_value = maxi
	s.step = pas
	s.value = float(_r(cle))
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var val := StyleMenus.texte(format % s.value, 22)
	val.custom_minimum_size.x = 70
	s.value_changed.connect(func(x: float) -> void:
		val.text = format % x
		_reg().set_v(cle, x))
	h.add_child(s)
	h.add_child(val)
	_ligne(g, cle_texte, h)


func _case(g: GridContainer, cle_texte: String, cle: String) -> void:
	var c := CheckBox.new()
	c.button_pressed = bool(_r(cle))
	c.toggled.connect(func(oui: bool) -> void: _reg().set_v(cle, oui))
	_ligne(g, cle_texte, c)


func _choix(g: GridContainer, cle_texte: String, cle: String, choix: Array) -> void:
	var o := OptionButton.new()
	for i in choix.size():
		o.add_item(tr(choix[i]), i)
	o.selected = int(_r(cle))
	o.item_selected.connect(func(i: int) -> void: _reg().set_v(cle, i))
	_ligne(g, cle_texte, o)


func _page_jeu() -> Control:
	var g := _grille()
	g.name = "Jeu"
	_curseur(g, "OPT_SENSIBILITE", "sensibilite", 0.03, 0.4, 0.01)
	_curseur(g, "OPT_FOV", "fov", 65.0, 100.0, 1.0, "%.0f°")
	_curseur(g, "OPT_EFFET", "effet_camera", 0.0, 1.0, 0.05)
	_case(g, "OPT_MAL", "mal_des_transports")
	_choix(g, "OPT_VIOLENCE", "violence", ["OPT_VIOLENCE_0", "OPT_VIOLENCE_1", "OPT_VIOLENCE_2"])
	_choix(g, "OPT_QUALITE", "qualite", ["OPT_QUALITE_0", "OPT_QUALITE_1", "OPT_QUALITE_2"])
	_case(g, "OPT_MUNITIONS", "afficher_munitions")
	_case(g, "OPT_POINT", "afficher_point")
	return g


func _page_son() -> Control:
	var g := _grille()
	g.name = "Son"
	_curseur(g, "OPT_VOL_EFFETS", "volume_effets", 0.0, 1.0, 0.05)
	_curseur(g, "OPT_VOL_AMBIANCE", "volume_ambiance", 0.0, 1.0, 0.05)
	_curseur(g, "OPT_VOL_VOIX", "volume_voix", 0.0, 1.0, 0.05)
	_curseur(g, "OPT_VOL_MUSIQUE", "volume_musique", 0.0, 1.0, 0.05)
	return g


func _page_touches() -> Control:
	var sc := ScrollContainer.new()
	sc.name = "Touches"
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(v)
	var g := _grille()
	v.add_child(g)
	for a in ACTIONS:
		var b := Button.new()
		b.add_theme_font_size_override("font_size", 22)
		b.pressed.connect(func() -> void: _attendre(a))
		_boutons_touches[a] = b
		_ligne(g, "ACTION_" + a.to_upper(), b)
	v.add_child(StyleMenus.texte(tr("OPT_TOUCHES_AIDE"), 20, Color(0.6, 0.6, 0.58)))
	v.add_child(StyleMenus.bouton(tr("OPT_TOUCHES_DEFAUT"), func() -> void:
		_cmd().appliquer_defauts()
		_cmd().sauver()
		_maj_touches(), 24))
	_maj_touches()
	return sc


func _maj_touches() -> void:
	for a in _boutons_touches:
		var b: Button = _boutons_touches[a]
		b.text = tr("OPT_TOUCHE_ATTENTE") if a == _attente else RadioFaucon.nom_touche(a)


func _attendre(action: String) -> void:
	_attente = action
	_maj_touches()


func _input(ev: InputEvent) -> void:
	if _attente == "" or not visible:
		return
	if ev is InputEventKey and (ev as InputEventKey).pressed and not (ev as InputEventKey).echo:
		var k := ev as InputEventKey
		if k.physical_keycode != KEY_ESCAPE or _attente == "pause":
			_cmd().reassigner(_attente, "touche", k.physical_keycode)
		_attente = ""
		_maj_touches()
		get_viewport().set_input_as_handled()
	elif ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed:
		var mb := ev as InputEventMouseButton
		if mb.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_XBUTTON1, MOUSE_BUTTON_XBUTTON2]:
			_cmd().reassigner(_attente, "souris", mb.button_index)
			_attente = ""
			_maj_touches()
			get_viewport().set_input_as_handled()
