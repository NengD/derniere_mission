#!/bin/sh
# Captures du niveau 1 (mode photo), mêmes cadrages avant / après une passe de décor.
# sh tools/captures_niveau1.sh <dossier> [vue ...]   (chemin de Godot : variable GODOT)
GODOT="${GODOT:-godot}"
DOSSIER="$1"; shift
VUES="${*:-arrivee hangar douane tri tri_large otage document parking}"
mkdir -p "$DOSSIER" logs
for v in $VUES; do
	"$GODOT" --path . --resolution 1920x1080 --position 6000,3000 scenes/niveaux/niveau_1.tscn -- photo "$DOSSIER/$v.png" "$v" > "logs/capture_$v.txt" 2>&1
	grep -E "CAPTURE|ERROR|chargement" "logs/capture_$v.txt" | head -5
done
