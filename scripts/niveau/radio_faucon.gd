class_name RadioFaucon
extends Node
## Radio de Vincent « Faucon » : bip d'ouverture, grésillement, sous-titre dans la couche caméra-piéton,
## bip de fin (bus « Radio »). Pas de voix enregistrée. Les répliques attendent leur tour (file).
## Les clés de traduction peuvent contenir %s : remplacés par les noms des touches (actions) donnés.

signal replique_finie(cle: String)

var effet: CameraPieton
var _file: Array = []
var _en_cours := ""
var _reste := 0.0
var _gresil: AudioStreamPlayer
var _bip: AudioStream
var _bruit: AudioStream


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


## Met une réplique en file. `touches` : actions dont le nom de touche remplace les %s du texte.
func dire(cle: String, touches: Array = []) -> void:
	_file.append([cle, touches])


func en_cours() -> String:
	return _en_cours


func vider() -> void:
	_file.clear()
	_en_cours = ""
	_reste = 0.0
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


## Durée de lecture d'une réplique : ~15 caractères par seconde, au moins 3,5 s.
static func duree_pour(texte: String) -> float:
	return clamp(1.2 + texte.length() / 15.0, 3.5, 11.0)


func _process(delta: float) -> void:
	if _en_cours != "":
		_reste -= delta
		if _reste <= 0.0:
			var fini := _en_cours
			_en_cours = ""
			_gresil.stop()
			_jouer_bip(0.8)
			replique_finie.emit(fini)
		return
	if _file.is_empty():
		return
	var r: Array = _file.pop_front()
	var cle: String = r[0]
	var noms: Array = []
	for a in r[1]:
		noms.append(nom_touche(str(a)))
	var texte := tr(cle)
	if not noms.is_empty():
		texte = texte % noms
	var ligne := tr("RADIO_FAUCON") % texte
	_en_cours = cle
	_reste = duree_pour(texte) + 0.3
	_jouer_bip(1.0)
	if _gresil.stream:
		_gresil.play()
	if effet:
		effet.sous_titre(ligne, _reste)


func _jouer_bip(hauteur: float) -> void:
	if _bip == null:
		return
	var p := AudioStreamPlayer.new()
	p.stream = _bip
	p.pitch_scale = hauteur
	p.volume_db = -8.0
	p.bus = _gresil.bus
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()
