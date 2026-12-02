#!/usr/bin/env bash
# Actualiza el repo y reimporta el proyecto. Hay que reimportar tras cada `git pull` porque Godot
# solo registra las clases nuevas (class_name) al importar; sin eso aparecen errores como
# "Identifier ... not declared" y el juego no arranca.
#   tools/update.sh RUTA_A_GODOT
set -e
GODOT="${1:?uso: tools/update.sh RUTA_A_GODOT}"
git pull
"$GODOT" --headless --path . --import 2>&1 | grep -iE "error|parse" || true
echo "listo: proyecto actualizado e importado"
