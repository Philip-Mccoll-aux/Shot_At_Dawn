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
run "base Low (2000 sold.)"   --tier=0
run "Low + sombras reales"    --tier=0 --shadows=1
run "Low + escala 1.0"        --tier=0 --scale=1.0
run "Low + escala 0.5"        --tier=0 --scale=0.5
run "Low + sin sombras falsas" --tier=0 --blob=0
run "Low + 0 soldados"        --tier=0 --soldiers=0
run "Low + 1000 soldados"     --tier=0 --soldiers=1000
run "Low + 3000 soldados"     --tier=0 --soldiers=3000
run "Low + cambio LOD a 80 m" --tier=0 --lodsw=80
run "Low + cambio LOD a 30 m" --tier=0 --lodsw=30
run "Low + sin leer altura"   --tier=0 --flat=1
run "Low + terreno 900 m"     --tier=0 --lod0=900
