class_name RadioFaucon
extends Node
## Radio de Vincent « Faucon » : bip d'ouverture, grésillement, sous-titre dans la couche caméra-piéton,
## bip de fin (bus « Radio »). Pas de voix enregistrée.
## Une nouvelle réplique REMPLACE celle en cours (le sous-titre change aussitôt) ; chaque réplique
## disparaît après sa durée de lecture (duree_pour). La radio tient elle-même le compte du temps et
## efface le sous-titre à la fin : rien ne peut rester affiché.
## Les clés de traduction peuvent contenir %s : remplacés par les noms des touches (actions) donnés.

signal replique_finie(cle: String)

var effet: CameraPieton
var _en_cours := ""
var _reste := 0.0
var _gresil: AudioStreamPlayer
var _bip: AudioStream
var _bruit: AudioStream
var _bips: Array[AudioStreamPlayer] = []    ## deux lecteurs réutilisés (aucun nœud créé en jeu)
var _bip_i := 0


func _ready() -> void:
	_bip = load("res://assets/sons/radio_bip.wav")
	var g := load("res://assets/sons/radio_gresil.wav") as AudioStreamWAV
	if g:
		_bruit = g.duplicate()
		(_bruit as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD
		(_bruit as AudioStreamWAV).loop_begin = 0
		(_bruit as AudioStreamWAV).loop_end = int(g.get_length() * g.mix_rate)
	_gresil = AudioStreamPlayer.new()
	_gresil.stream = _bruit
	_gresil.bus = "Radio" if AudioServer.get_bus_index("Radio") >= 0 else "Master"
	_gresil.volume_db = -20.0
	add_child(_gresil)
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.stream = _bip
		p.volume_db = -8.0
		p.bus = _gresil.bus
		add_child(p)
		_bips.append(p)


## Dit une réplique tout de suite (remplace celle en cours). `touches` : actions dont le nom de
## touche remplace les %s du texte.
func dire(cle: String, touches: Array = []) -> void:
	var noms: Array = []
	for a in touches:
		noms.append(nom_touche(str(a)))
	var texte := tr(cle)
	if not noms.is_empty() and texte.count("%s") == noms.size():
		texte = texte % noms
	var ligne := tr("RADIO_FAUCON") % texte
	if _en_cours != "":
		replique_finie.emit(_en_cours)
	_en_cours = cle
	_reste = duree_pour(texte)
	_jouer_bip(1.0)
	if _gresil.stream and not _gresil.playing:
		_gresil.play()
	if effet:
		effet.sous_titre(ligne, _reste)


func en_cours() -> String:
	return _en_cours


func reste() -> float:
	return _reste


func vider() -> void:
	_en_cours = ""
	_reste = 0.0
	if _gresil:
		_gresil.stop()
	if effet:
		effet.sous_titre("")


static func nom_touche(action: String) -> String:
	if not InputMap.has_action(action):
		return "?"
	for e in InputMap.action_get_events(action):
		if e is InputEventKey:
			var k := (e as InputEventKey).physical_keycode
			return OS.get_keycode_string(DisplayServer.keyboard_get_keycode_from_physical(k))
		if e is InputEventMouseButton:
			return TranslationServer.translate("TOUCHE_SOURIS") % (e as InputEventMouseButton).button_index
	return "?"


## Durée de lecture d'une réplique : 2 s + 0,06 s par caractère, au moins 2,5 s.
static func duree_pour(texte: String) -> float:
	return maxf(2.5, 2.0 + 0.06 * texte.length())


func _process(delta: float) -> void:
	if _en_cours == "":
		return
	_reste -= delta
	if _reste <= 0.0:
		var fini := _en_cours
		_en_cours = ""
		_reste = 0.0
		_gresil.stop()
		_jouer_bip(0.8)
		if effet:
			effet.sous_titre("")
		replique_finie.emit(fini)


func _jouer_bip(hauteur: float) -> void:
	if _bip == null or _bips.is_empty():
		return
	var p := _bips[_bip_i]
	_bip_i = (_bip_i + 1) % _bips.size()
	p.pitch_scale = hauteur
	p.play()
