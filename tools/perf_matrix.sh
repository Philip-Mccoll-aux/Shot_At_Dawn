#!/usr/bin/env bash
# Mide el spike con una variante a la vez para aislar qué factor pesa más.
# Uso (desde la carpeta del repo, en el escritorio de la Pi):
#   tools/perf_matrix.sh ~/Godot_v4.3-stable_linux.arm64 [segundos]
GODOT="${1:?uso: perf_matrix.sh RUTA_A_GODOT [segundos]}"
SECS="${2:-20}"
# Reimporta primero: tras un `git pull`, Godot no conoce las clases nuevas hasta importar.
echo "Importando el proyecto..."
"$GODOT" --headless --path . --import >/dev/null 2>&1
run() {
  local label="$1"; shift
  printf '%-28s ' "$label"
  # Límite duro: si algo se cuelga, se mata el proceso en vez de esperar para siempre.
  local out
  out=$(timeout --signal=KILL $((SECS + 60)) "$GODOT" --path . res://scenes/perf_spike.tscn -- --perf-run="$SECS" "$@" 2>&1)
  local rc=$?
  local line
  line=$(echo "$out" | grep '^PERF' | sed -E 's/.*"avg_fps":([0-9.]+).*"p95_frame_ms":([0-9.]+).*"scale_applied":([0-9.]+).*"worst_frame_ms":([0-9.]+).*/fps \1  p95 \2 ms  peor \4 ms  (escala \3)/')
  if [ -n "$line" ]; then
    echo "$line"
  else
    echo "SIN RESULTADO (código $rc$([ $rc -eq 137 ] && echo ', colgado: se mató'))"
    echo "$out" | grep -iE "error|shader" | head -5 | sed 's/^/    /'
  fi
}
run "base Low (2000 sold.)"    --tier=0
run "Low + 0 soldados"         --tier=0 --soldiers=0
run "Low + sin animar piernas" --tier=0 --walk=0
run "Low + impostor desde 250" --tier=0 --lod2=250
run "Low + impostor desde 120" --tier=0 --lod2=120
run "Low + impostor desde 60"  --tier=0 --lod2=60
run "Low + 3000 sold. (LOD1)"  --tier=0 --soldiers=3000
run "Low + 3000 sold. imp.120" --tier=0 --soldiers=3000 --lod2=120
run "Low + 5000 sold. imp.120" --tier=0 --soldiers=5000 --lod2=120
run "Low + escala 0.85 imp.120" --tier=0 --scale=0.85 --lod2=120
