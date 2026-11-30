class_name EcransNiveau
extends CanvasLayer
## Écrans d'un niveau, au-dessus de la couche caméra-piéton : carton d'introduction, pause, documents
## (lecture et liste, Tab), mort, échec, fin de niveau avec score, notifications discrètes.
## Fonctionne jeu en pause (process_mode ALWAYS). Le niveau écoute les signaux.

signal intro_finie
signal reprendre_point        # mort ou échec : retour au dernier point de contrôle
signal menu_principal
signal fin_continuer
signal ouvert_change(ouvert: bool)   # un écran qui libère la souris est ouvert / fermé

var auto := false             # captures et parcours : aucun bouton à cliquer, rien n'attend l'entrée
var auto_lecture := 1.2       # en automatique : durée d'affichage d'un document
var _intro: Control
var _intro_t := -1.0
var _intro_duree := 7.0
var _intro_labels: Array[Label] = []
var _pause: Control
var _options: PanneauOptions
var _lecture: Control
var _lecture_titre: Label
var _lecture_texte: RichTextLabel
var _liste: Control
var _liste_boite: VBoxContainer
var _mort: Control
var _mort_titre: Label
var _mort_texte: Label
var _fin: Control
var _fin_grille: GridContainer
var _fin_note: Label
var _notif: Label
var _notif_t := 0.0
var _docs: Array = []          # [id, titre, texte] des documents trouvés, dans l'ordre
var _lecture_pause := false


func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	var racine := Control.new()
	racine.set_anchors_preset(Control.PRESET_FULL_RECT)
	racine.mouse_filter = Control.MOUSE_FILTER_IGNORE
	racine.theme = StyleMenus.theme()
	add_child(racine)
	_notif = StyleMenus.texte("", 24, Color(0.9, 0.9, 0.85, 0.9))
	_notif.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_notif.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_notif.offset_left = -700
	_notif.offset_right = -60
	_notif.offset_top = 50
	_notif.offset_bottom = 90
	_notif.autowrap_mode = TextServer.AUTOWRAP_OFF
	_notif.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_notif.modulate.a = 0.0
	racine.add_child(_notif)
	_construire_intro(racine)
	_construire_pause(racine)
	_construire_lecture(racine)
	_construire_liste(racine)
	_construire_mort(racine)
	_construire_fin(racine)


func ouvert() -> bool:
	return _pause.visible or _lecture.visible or _liste.visible or _mort.visible or _fin.visible


# ================================================================ construction

func _plein(racine: Control, opacite: float) -> Control:
	var c := Control.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_STOP
	c.add_child(StyleMenus.fond(opacite))
	c.visible = false
	racine.add_child(c)
	return c


func _construire_intro(racine: Control) -> void:
	_intro = _plein(racine, 1.0)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 22)
	v.custom_minimum_size = Vector2(1100, 0)
	_intro.add_child(StyleMenus.centre(v))
	for i in 5:
		var l := StyleMenus.texte("", 34 if i == 0 else 28, Color(0.93, 0.93, 0.9))
		if i == 0:
			l.add_theme_font_override("font", StyleMenus.mono())
		l.modulate.a = 0.0
		v.add_child(l)
		_intro_labels.append(l)


func _construire_pause(racine: Control) -> void:
	_pause = _plein(racine, 0.72)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	v.custom_minimum_size = Vector2(520, 0)
	v.add_child(StyleMenus.titre(tr("MENU_PAUSE"), 52))
	v.add_child(HSeparator.new())
	v.add_child(StyleMenus.bouton(tr("MENU_REPRENDRE"), fermer_pause))
	v.add_child(StyleMenus.bouton(tr("MENU_DOCUMENTS"), func() -> void: liste_documents()))
	v.add_child(StyleMenus.bouton(tr("MENU_OPTIONS"), func() -> void:
		_options.visible = true
		v.visible = false))
	v.add_child(StyleMenus.bouton(tr("MENU_DERNIER_POINT"), func() -> void:
		fermer_pause()
		reprendre_point.emit()))
	v.add_child(StyleMenus.bouton(tr("MENU_PRINCIPAL"), func() -> void:
		fermer_pause()
		menu_principal.emit()))
	v.add_child(StyleMenus.bouton(tr("MENU_QUITTER"), func() -> void: get_tree().quit()))
	_pause.add_child(StyleMenus.centre(v))
	_options = PanneauOptions.new()
	_options.visible = false
	_options.ferme.connect(func() -> void:
		_options.visible = false
		v.visible = true)
	_pause.add_child(StyleMenus.centre(_options))


func _construire_lecture(racine: Control) -> void:
	_lecture = _plein(racine, 0.8)
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(1000, 640)
	var feuille := StyleBoxFlat.new()
	feuille.bg_color = Color(0.86, 0.84, 0.78)
	feuille.set_content_margin_all(48)
	feuille.shadow_color = Color(0, 0, 0, 0.6)
	feuille.shadow_size = 18
	p.add_theme_stylebox_override("panel", feuille)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 18)
	p.add_child(v)
	_lecture_titre = StyleMenus.texte("", 32, Color(0.1, 0.1, 0.1))
	v.add_child(_lecture_titre)
	_lecture_texte = RichTextLabel.new()
	_lecture_texte.bbcode_enabled = true
	_lecture_texte.fit_content = true
	_lecture_texte.custom_minimum_size = Vector2(900, 420)
	_lecture_texte.add_theme_font_override("normal_font", StyleMenus.mono())
	_lecture_texte.add_theme_font_size_override("normal_font_size", 23)
	_lecture_texte.add_theme_color_override("default_color", Color(0.12, 0.12, 0.13))
	v.add_child(_lecture_texte)
	var aide := StyleMenus.texte(tr("DOC_FERMER"), 20, Color(0.3, 0.3, 0.3))
	v.add_child(aide)
	_lecture.add_child(StyleMenus.centre(p))
	_lecture.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed:
			fermer_lecture())


func _construire_liste(racine: Control) -> void:
	_liste = _plein(racine, 0.8)
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(800, 0)
	v.add_theme_constant_override("separation", 8)
	v.add_child(StyleMenus.titre(tr("MENU_DOCUMENTS"), 46))
	v.add_child(HSeparator.new())
	_liste_boite = VBoxContainer.new()
	v.add_child(_liste_boite)
	v.add_child(HSeparator.new())
	v.add_child(StyleMenus.bouton(tr("MENU_RETOUR"), fermer_liste))
	_liste.add_child(StyleMenus.centre(v))


func _construire_mort(racine: Control) -> void:
	_mort = _plein(racine, 0.0)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 18)
	v.custom_minimum_size = Vector2(900, 0)
	_mort_titre = StyleMenus.titre("", 64)
	_mort_titre.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_mort_titre)
	_mort_texte = StyleMenus.texte("", 26)
	_mort_texte.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_mort_texte)
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(StyleMenus.bouton(tr("MENU_DERNIER_POINT"), func() -> void:
		_mort.visible = false
		ouvert_change.emit(false)
		reprendre_point.emit()))
	h.add_child(StyleMenus.bouton(tr("MENU_PRINCIPAL"), func() -> void:
		_mort.visible = false
		menu_principal.emit()))
	v.add_child(h)
	_mort.add_child(StyleMenus.centre(v))


func _construire_fin(racine: Control) -> void:
	_fin = _plein(racine, 0.94)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 16)
	v.custom_minimum_size = Vector2(900, 0)
	var t := StyleMenus.titre(tr("FIN_TITRE"), 30)
	t.add_theme_font_override("font", StyleMenus.mono())
	v.add_child(t)
	v.add_child(StyleMenus.titre(tr("NIV1_TITRE"), 56))
	v.add_child(HSeparator.new())
	_fin_grille = GridContainer.new()
	_fin_grille.columns = 2
	_fin_grille.add_theme_constant_override("h_separation", 80)
	_fin_grille.add_theme_constant_override("v_separation", 10)
	v.add_child(_fin_grille)
	v.add_child(HSeparator.new())
	_fin_note = StyleMenus.titre("", 50)
	v.add_child(_fin_note)
	var h := HBoxContainer.new()
	h.add_child(StyleMenus.bouton(tr("MENU_CONTINUER"), func() -> void: fin_continuer.emit()))
	h.add_child(StyleMenus.bouton(tr("MENU_PRINCIPAL"), func() -> void: menu_principal.emit()))
	v.add_child(h)
	_fin.add_child(StyleMenus.centre(v))


# ================================================================ intro

## Carton d'introduction (lignes déjà traduites) : apparition ligne à ligne, puis fondu.
func intro(lignes: Array, duree := 9.0) -> void:
	_intro_duree = duree
	for i in _intro_labels.size():
		_intro_labels[i].text = lignes[i] if i < lignes.size() else ""
		_intro_labels[i].modulate.a = 0.0
	_intro.modulate.a = 1.0
	_intro.visible = true
	_intro_t = 0.0


func intro_en_cours() -> bool:
	return _intro_t >= 0.0


func passer_intro() -> void:
	if _intro_t >= 0.0 and _intro_t < _intro_duree - 1.0:
		_intro_t = _intro_duree - 1.0


func _maj_intro(delta: float) -> void:
	if _intro_t < 0.0:
		return
	_intro_t += delta
	for i in _intro_labels.size():
		var debut := 0.4 + i * 1.1
		_intro_labels[i].modulate.a = clamp((_intro_t - debut) / 0.8, 0.0, 1.0)
	if _intro_t > _intro_duree - 1.0:
		_intro.modulate.a = clamp(_intro_duree - _intro_t, 0.0, 1.0)
	if _intro_t >= _intro_duree:
		_intro_t = -1.0
		_intro.visible = false
		intro_finie.emit()


# ================================================================ pause

func ouvrir_pause() -> void:
	if ouvert():
		return
	_pause.visible = true
	_options.visible = false
	(_pause.get_child(1).get_child(0) as Control).visible = true
	get_tree().paused = true
	ouvert_change.emit(true)


func fermer_pause() -> void:
	_pause.visible = false
	_options.visible = false
	get_tree().paused = false
	ouvert_change.emit(false)


func en_pause() -> bool:
	return _pause.visible


func ouvrir_options() -> void:
	if not _pause.visible:
		ouvrir_pause()
	_options.visible = true
	(_pause.get_child(1).get_child(0) as Control).visible = false


## Préchauffage (sous l'écran de chargement) : chaque écran est dessiné une image avec des textes
## représentatifs, pour rastériser les glyphes des polices et compiler les styles avant le jeu.
## Ni pause ni signal. `textes` : textes des documents du niveau (déjà traduits).
func prechauffer(textes: Array) -> void:
	var tous := "ABCDEFGHIJKLMNOPQRSTUVWXYZ abcdefghijklmnopqrstuvwxyz 0123456789 àâäçéèêëîïôöùûüÿœæ ÀÂÇÉÈÊÎÔÙÛŒ ¿¡ñÑáíóú «»…’'\"-–—:;,.!?/()%#@"
	_lecture_titre.text = tous
	_lecture_texte.text = tous + "\n" + "\n".join(textes)
	_mort_titre.text = tous
	_mort_texte.text = tous
	_notif.text = tous
	_notif.modulate.a = 0.01
	if _docs.is_empty():
		_liste_boite.add_child(StyleMenus.texte(tous, 24))
	for c in [_pause, _lecture, _liste, _mort, _fin]:
		(c as Control).visible = true
	_options.visible = true


func fin_prechauffage() -> void:
	for c in [_pause, _lecture, _liste, _mort, _fin]:
		(c as Control).visible = false
	_options.visible = false
	(_pause.get_child(1).get_child(0) as Control).visible = true
	_notif.text = ""
	_notif.modulate.a = 0.0
	for c in _liste_boite.get_children():
		c.queue_free()


# ================================================================ documents

func ajouter_document(id: String, titre: String, texte: String) -> void:
	for d in _docs:
		if d[0] == id:
			return
	_docs.append([id, titre, texte])


func oublier_documents(garder: Array) -> void:
	_docs = _docs.filter(func(d) -> bool: return garder.has(d[0]))


func lire(titre: String, texte: String) -> void:
	_lecture_titre.text = titre
	_lecture_texte.text = texte
	_lecture.visible = true
	_lecture_pause = not get_tree().paused
	get_tree().paused = true
	ouvert_change.emit(true)
	if auto:
		get_tree().create_timer(auto_lecture).timeout.connect(fermer_lecture)


func fermer_lecture() -> void:
	if not _lecture.visible:
		return
	_lecture.visible = false
	if _lecture_pause and not _pause.visible and not _liste.visible:
		get_tree().paused = false
	ouvert_change.emit(ouvert())


func liste_documents() -> void:
	for c in _liste_boite.get_children():
		c.queue_free()
	if _docs.is_empty():
		_liste_boite.add_child(StyleMenus.texte(tr("DOC_AUCUN"), 24))
	for d in _docs:
		var titre: String = d[1]
		var texte: String = d[2]
		_liste_boite.add_child(StyleMenus.bouton(titre, func() -> void: lire(titre, texte), 26))
	_liste.visible = true
	if not get_tree().paused:
		get_tree().paused = true
	ouvert_change.emit(true)


func fermer_liste() -> void:
	_liste.visible = false
	if not _pause.visible:
		get_tree().paused = false
	ouvert_change.emit(ouvert())


# ================================================================ mort, échec, fin

func mort(titre: String, texte: String) -> void:
	_mort_titre.text = titre
	_mort_texte.text = texte
	_mort.visible = true
	(_mort.get_child(0) as ColorRect).color = Color(0, 0, 0, 0.0)
	create_tween().tween_property(_mort.get_child(0), "color", Color(0, 0, 0, 0.75), 1.2)
	ouvert_change.emit(true)
	if auto:
		get_tree().create_timer(1.5).timeout.connect(func() -> void:
			if _mort.visible:
				_mort.visible = false
				reprendre_point.emit())


func fin(lignes: Array, note: String) -> void:
	for c in _fin_grille.get_children():
		c.queue_free()
	for l in lignes:
		var cle := StyleMenus.texte(l[0], 28, Color(0.7, 0.7, 0.67))
		cle.autowrap_mode = TextServer.AUTOWRAP_OFF
		_fin_grille.add_child(cle)
		var val := StyleMenus.texte(l[1], 28, Color(0.95, 0.95, 0.92))
		val.autowrap_mode = TextServer.AUTOWRAP_OFF
		val.add_theme_font_override("font", StyleMenus.mono())
		_fin_grille.add_child(val)
	_fin_note.text = note
	_fin.visible = true
	ouvert_change.emit(true)


func notifier(texte: String, duree := 3.5) -> void:
	_notif.text = texte
	_notif_t = duree


func _process(delta: float) -> void:
	_maj_intro(delta)
	if _notif_t > 0.0:
		_notif_t -= delta
		_notif.modulate.a = clamp(_notif_t * 2.0, 0.0, 1.0)
	else:
		_notif.modulate.a = 0.0
	# une saccade d'image en cours au moment de la pause gèlerait l'écran : on relance le rendu
	if get_tree().paused and not RenderingServer.render_loop_enabled:
		RenderingServer.render_loop_enabled = true


func _unhandled_input(ev: InputEvent) -> void:
	if auto:
		return
	if _intro_t >= 0.0 and (ev is InputEventKey or ev is InputEventMouseButton) and ev.is_pressed():
		passer_intro()
		get_viewport().set_input_as_handled()
		return
	if _lecture.visible and (ev.is_action_pressed("interagir") or ev.is_action_pressed("pause") or ev.is_action_pressed("documents")):
		fermer_lecture()
		get_viewport().set_input_as_handled()
		return
	if _liste.visible and (ev.is_action_pressed("pause") or ev.is_action_pressed("documents")):
		fermer_liste()
		get_viewport().set_input_as_handled()
		return
	if _pause.visible and ev.is_action_pressed("pause"):
		if _options.visible:
			_options.visible = false
			(_pause.get_child(1).get_child(0) as Control).visible = true
		else:
			fermer_pause()
		get_viewport().set_input_as_handled()
