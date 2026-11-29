class_name EtatGarde
extends RefCounted
## État mental d'un garde (logique pure, sans scène : testée dans tests/tests_ia.gd).
## Phases : CALME → SUSPICION → ALERTE → COMBAT → RECHERCHE → RETOUR → CALME.
## Contient aussi les petits calculs de perception et de tir (cône de vue, portée selon la lumière,
## temps de réaction, dispersion qui s'améliore, otages jamais visés).

enum Phase { CALME, SUSPICION, ALERTE, COMBAT, RECHERCHE, RETOUR }

# ---------------------------------------------------------------- difficulté (réglages simples)
const ANGLE_VUE := 110.0            # degrés (cône complet)
const PORTEE_VUE := 26.0            # m, en pleine lumière, cible debout immobile
const PORTEE_PROCHE := 1.8          # m : sentie même hors du cône
const VITESSE_DETECTION := 2.6      # gain de suspicion par seconde à bout portant
const SEUIL_SUSPICION := 0.3
const OUBLI_SUSPICION := 0.12       # baisse de suspicion par seconde sans rien voir
const T_PERTE := 4.0                # s sans voir la cible en combat → recherche
const T_RECHERCHE := 9.0            # s de fouille autour de la dernière position
const T_ALERTE := 1.5               # s d'alerte sans rien voir avant d'aller voir
const T_VIGILANCE := 30.0           # s de vigilance accrue après une alerte
const REACTION_MIN := 0.4
const REACTION_MAX := 0.8
const REACTION_SURPRIS := 1.4       # multiplicateur si le garde était calme
const DISPERSION_DEBUT := 8.0       # degrés au premier tir
const DISPERSION_MIN := 2.2         # degrés après une visée prolongée
const T_AJUSTEMENT := 2.4           # s pour réduire la dispersion d'environ 63 %
const FACTEUR_BRAS := 1.9
const FACTEUR_SOL := 1.4
const FACTEUR_CIBLE_BOUGE := 1.35

var phase: Phase = Phase.CALME
var suspicion := 0.0
var derniere_pos := Vector3.ZERO
var connait_pos := false
var t_phase := 0.0                  # temps passé dans la phase
var t_sans_voir := 0.0
var vigilance := 0.0                # > 0 : portée de vue accrue (après une alerte)
var voit := false
var surpris := false                # l'alerte est venue d'un état calme (réaction plus lente)


func changer(p: Phase) -> void:
	if p == phase:
		return
	surpris = phase == Phase.CALME or phase == Phase.SUSPICION
	phase = p
	t_phase = 0.0
	if p == Phase.ALERTE or p == Phase.COMBAT or p == Phase.RECHERCHE:
		vigilance = T_VIGILANCE


func en_alerte() -> bool:
	return phase == Phase.ALERTE or phase == Phase.COMBAT or phase == Phase.RECHERCHE


## Une image de perception visuelle : `gain` = 0 (rien) .. 1 (cible proche bien visible).
func percevoir(delta: float, gain: float, pos_cible: Vector3) -> void:
	t_phase += delta
	vigilance = max(0.0, vigilance - delta)
	voit = gain > 0.0
	if voit:
		var acc := 4.0 if en_alerte() else 1.0
		suspicion = min(1.0, suspicion + gain * VITESSE_DETECTION * acc * delta)
		if suspicion >= SEUIL_SUSPICION:
			derniere_pos = pos_cible
			connait_pos = true
	else:
		if not en_alerte():
			suspicion = max(0.0, suspicion - OUBLI_SUSPICION * delta)
	match phase:
		Phase.CALME, Phase.RETOUR:
			if suspicion >= 1.0:
				changer(Phase.COMBAT)
			elif suspicion >= SEUIL_SUSPICION:
				changer(Phase.SUSPICION)
		Phase.SUSPICION:
			if suspicion >= 1.0:
				changer(Phase.COMBAT)
			elif suspicion <= 0.05:
				changer(Phase.CALME)
		Phase.ALERTE:
			if voit and suspicion >= 0.6:
				changer(Phase.COMBAT)
			elif t_phase > T_ALERTE and connait_pos:
				changer(Phase.RECHERCHE)
		Phase.COMBAT:
			if voit:
				t_sans_voir = 0.0
			else:
				t_sans_voir += delta
				if t_sans_voir > T_PERTE:
					changer(Phase.RECHERCHE)
		Phase.RECHERCHE:
			if voit and suspicion >= 0.5:
				changer(Phase.COMBAT)
	if phase != Phase.COMBAT:
		t_sans_voir = 0.0 if voit else t_sans_voir


## Un bruit : `force` 1 = coup de feu (alerte), 0,5 = pas de course, 0,3 = bruit léger.
func entendre(pos: Vector3, force: float) -> void:
	if phase == Phase.COMBAT:
		if not voit:
			derniere_pos = pos
			connait_pos = true
		return
	derniere_pos = pos
	connait_pos = true
	if phase == Phase.RECHERCHE:
		suspicion = max(suspicion, 0.5)
		return
	if force >= 0.9:
		suspicion = max(suspicion, 0.6)
		changer(Phase.ALERTE)
	else:
		suspicion = max(suspicion, SEUIL_SUSPICION + force * 0.4)
		if not en_alerte():
			changer(Phase.SUSPICION)


## Un garde voisin crie : il donne la position de la cible.
func alerter(pos: Vector3) -> void:
	if phase == Phase.COMBAT:
		return
	derniere_pos = pos
	connait_pos = true
	if phase == Phase.RECHERCHE:
		return
	suspicion = max(suspicion, 0.7)
	changer(Phase.ALERTE)


## Touché sans avoir vu le tireur : combat immédiat, la menace vient de `pos`.
func touche(pos: Vector3) -> void:
	derniere_pos = pos
	connait_pos = true
	suspicion = 1.0
	changer(Phase.COMBAT)


## Fouille terminée sans rien trouver : retour lent au poste.
func fin_recherche() -> void:
	if phase == Phase.RECHERCHE or phase == Phase.ALERTE:
		suspicion = 0.2
		changer(Phase.RETOUR)


func arrive_au_poste() -> void:
	if phase == Phase.RETOUR:
		suspicion = 0.0
		changer(Phase.CALME)


# ---------------------------------------------------------------- calculs purs

## La cible est-elle dans le cône de vue (angle complet en degrés) ? Plan horizontal + marge verticale.
static func dans_cone(origine: Vector3, avant: Vector3, cible: Vector3, angle := ANGLE_VUE) -> bool:
	var d := cible - origine
	var h := Vector2(d.x, d.z)
	var a := Vector2(avant.x, avant.z)
	if h.length() < 0.01:
		return true
	if a.length() < 0.01:
		return false
	var ang := rad_to_deg(absf(a.angle_to(h)))
	if ang > angle * 0.5:
		return false
	# vertical : pas plus de 60° au-dessus ou en dessous
	return abs(rad_to_deg(atan2(d.y, h.length()))) < 60.0


## Portée de vue selon la lumière (0..1) au niveau de la cible, sa posture et son mouvement.
static func portee_vue(lumiere: float, accroupi: bool, vitesse: float, vigilant := false) -> float:
	var p := PORTEE_VUE * (0.3 + 0.7 * clampf(lumiere, 0.0, 1.0))
	if accroupi:
		p *= 0.65
	if vitesse > 3.5:
		p *= 1.3
	elif vitesse < 0.3:
		p *= 0.85
	if vigilant:
		p *= 1.25
	return p


## Gain de détection (0..1) : rapide de près, nul au-delà de la portée ; hors du cône seulement tout près.
static func gain_vue(distance: float, portee: float, cone: bool, ligne_de_vue: bool) -> float:
	if not ligne_de_vue:
		return 0.0
	if not cone:
		return 0.6 if distance < PORTEE_PROCHE else 0.0
	if distance >= portee:
		return 0.0
	var t := 1.0 - distance / portee
	return clamp(0.08 + t * t * 1.4, 0.0, 1.0)


## Temps de réaction avant le premier tir (`alea` dans [0, 1]).
static func temps_reaction(alea: float, surpris_ := false) -> float:
	var t: float = lerp(REACTION_MIN, REACTION_MAX, clamp(alea, 0.0, 1.0))
	return t * (REACTION_SURPRIS if surpris_ else 1.0)


## Dispersion du tir en degrés : diminue avec le temps passé à viser la cible.
static func dispersion(t_visee: float, bras_blesse: bool, a_terre: bool, cible_bouge: bool) -> float:
	var d: float = DISPERSION_MIN + (DISPERSION_DEBUT - DISPERSION_MIN) * exp(-max(t_visee, 0.0) / T_AJUSTEMENT)
	if bras_blesse:
		d *= FACTEUR_BRAS
	if a_terre:
		d *= FACTEUR_SOL
	if cible_bouge:
		d *= FACTEUR_CIBLE_BOUGE
	return d


## Le nœud (ou un de ses 4 premiers parents) est-il un otage ? Les otages ne sont jamais visés.
static func est_otage(n: Object) -> bool:
	var x := n as Node
	var i := 0
	while x != null and i < 5:
		if x.is_in_group("otages") or x.is_in_group("civils"):
			return true
		x = x.get_parent()
		i += 1
	return false


## Nom (clé de traduction) d'une phase, pour l'affichage de mise au point.
static func nom_phase(p: int) -> String:
	return ["IA_CALME", "IA_SUSPICION", "IA_ALERTE", "IA_COMBAT", "IA_RECHERCHE", "IA_RETOUR"][p]
