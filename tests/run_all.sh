#!/usr/bin/env bash
# Ejecuta todas las pruebas: núcleo/interfaz (sin pantalla) y prueba de humo de la demo.
#   tests/run_all.sh [RUTA_A_GODOT]
# En modo sin pantalla, ImmediateMesh (cables y anillos) provoca un error ruidoso del
# renderizador falso ("mesh_get_surface_count"): se filtra esa línea exacta y nada más.
GODOT="${1:-godot}"
NOISE='mesh_get_surface_count|Parameter "m" is null|^   at: mesh_get_surface_count'
rc=0
"$GODOT" --headless --path . --import >/dev/null 2>&1
echo "== Pruebas del núcleo y la interfaz"
out=$("$GODOT" --headless --path . --script res://tests/run_tests.gd 2>&1)
echo "$out" | grep -vE "$NOISE" | grep -E "FAIL|SCRIPT ERROR|TODO OK|FALLARON"
echo "$out" | grep -q "TODO OK" || rc=1
echo "== Prueba de humo de la demo"
out=$("$GODOT" --headless --path . --script res://tests/ui_smoke.gd 2>&1)
echo "$out" | grep -vE "$NOISE" | grep -E "FAIL|SCRIPT ERROR|TODO OK|FALLARON"
echo "$out" | grep -q "TODO OK" || rc=1
[ $rc -eq 0 ] && echo "RESULTADO: todo bien" || echo "RESULTADO: HAY FALLOS"
exit $rc
