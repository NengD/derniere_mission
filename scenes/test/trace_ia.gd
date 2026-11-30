extends Node
## Diagnostic des à-coups de l'arène d'IA (mode « perf » avec la variable TRACE_IMAGES) : pour chaque
## image lente (> 25 ms), écrit le détail (traitement, physique, navigation, rendu CPU/GPU,
## compilations de pipelines, temps passé dans l'IA et les effets des gardes) dans logs/trace_ia.txt.

const SEUIL := 0.025
var _t := 0.0
var _compil_prec := 0
var _lignes: PackedStringArray = []


func _ready() -> void:
	process_priority = 2000
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	IaGarde.profil = true


func _compil() -> int:
	var s := 0
	for k in [RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_CANVAS, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH,
			RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW,
			RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION]:
		s += RenderingServer.get_rendering_info(k)
	return s


func _process(delta: float) -> void:
	_t += delta
	var c := _compil()
	var vp := get_viewport().get_viewport_rid()
	if delta > SEUIL and _t > 0.5:
		var prof := ""
		for k in IaGarde.prof:
			prof += " %s=%.1f" % [k, IaGarde.prof[k] / 1000.0]
		_lignes.append("t=%.2f  image=%.0f ms  process=%.1f  physique=%.1f  nav=%.1f  rendu_cpu=%.1f gpu=%.1f  compil+%d  objets=%d |%s" % [
			_t, delta * 1000.0, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
			Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
			Performance.get_monitor(Performance.TIME_NAVIGATION_PROCESS) * 1000.0,
			RenderingServer.viewport_get_measured_render_time_cpu(vp), RenderingServer.viewport_get_measured_render_time_gpu(vp),
			c - _compil_prec, Performance.get_monitor(Performance.OBJECT_COUNT), prof])
	_compil_prec = c
	IaGarde.prof.clear()


func _exit_tree() -> void:
	var f := FileAccess.open("res://logs/trace_ia.txt", FileAccess.WRITE)
	if f:
		f.store_string("\n".join(_lignes) + "\n")
