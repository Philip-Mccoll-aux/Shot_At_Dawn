#!/usr/bin/env bash
# Mide la DEMO COMPLETA (terreno, soldados, trincheras, alambradas, cráteres, baterías, interfaz) en cada
# nivel de zoom y desde varios puntos, con la cámara quieta. Ejecutar en el escritorio de la Pi:
#   tools/perf_levels.sh ~/Godot_v4.3-stable_linux.arm64 [segundos]
GODOT="${1:?uso: perf_levels.sh RUTA_A_GODOT [segundos]}"
SECS="${2:-15}"
echo "Importando el proyecto..."
"$GODOT" --headless --path . --import >/dev/null 2>&1
run() {
  local label="$1"; shift
  printf '%-34s ' "$label"
  local out rc line
  out=$(timeout --signal=KILL $((SECS + 90)) "$GODOT" --path . -- --simto=1000 --perf-run="$SECS" "$@" 2>&1); rc=$?
  line=$(echo "$out" | grep '^PERF' | sed -E 's/.*"avg_fps":([0-9.]+).*"draw_calls":([0-9]+).*"p95_frame_ms":([0-9.]+).*"primitives":([0-9]+).*"worst_frame_ms":([0-9.]+).*/fps \1  p95 \3 ms  peor \5 ms  dibujos \2  triángulos \4/')
  if [ -n "$line" ]; then echo "$line"; else echo "SIN RESULTADO (código $rc)"; echo "$out" | grep -iE "error|shader" | head -5 | sed 's/^/    /'; fi
}
run "Mapa"                             --level=0
run "Batalla, sector 1 (trincheras)"   --level=1 --front=s1
run "Batalla, sector 2"                --level=1 --front=s2
run "Batalla, puesto de mando"         --level=1 --front=hq
run "Escaramuza, trincheras"           --level=2 --focus=1000,200,140 --pitch=34
run "Escaramuza, baterías"             --level=2 --focus=220,-130,140 --pitch=34
run "Batalla s1, sin objetos de campo" --level=1 --front=s1 --noprops=1
run "Batalla s1, sin humo ni fogonazos" --level=1 --front=s1 --nofx=1
run "Escaramuza baterías, sin humo"   --level=2 --focus=220,-130,140 --pitch=34 --nofx=1
