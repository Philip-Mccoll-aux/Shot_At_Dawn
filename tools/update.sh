#!/usr/bin/env bash
# Actualiza el juego: baja lo último de GitHub y reimporta el proyecto (Godot solo registra las clases
# nuevas al importar; sin eso aparecen errores como "Identifier ... not declared").
#
#   tools/update.sh                 # busca Godot solo
#   tools/update.sh RUTA_A_GODOT    # o se le indica
#
# Funciona desde cualquier carpeta. Si en la Pi cambiaron archivos del repo (Godot reescribe los .import al
# importar), los .import se descartan (se regeneran) y cualquier otro cambio se guarda con `git stash`.
set -u
cd "$(dirname "$0")/.." || exit 1

find_godot() {
	if [ -n "${1:-}" ]; then echo "$1"; return; fi
	if [ -n "${GODOT:-}" ]; then echo "$GODOT"; return; fi
	for c in "$HOME"/Godot_v4.3-stable_linux.arm64 "$HOME"/Godot_v4.3-stable_linux.x86_64 \
		"$HOME"/godot/Godot_v4.3-stable_linux.* "$HOME"/Descargas/Godot_v4.3-stable_linux.* \
		"$HOME"/Downloads/Godot_v4.3-stable_linux.* /opt/godot/Godot_v4.3-stable_linux.*; do
		if [ -x "$c" ]; then echo "$c"; return; fi
	done
	for c in godot4 godot; do
		if command -v "$c" >/dev/null 2>&1; then command -v "$c"; return; fi
	done
}

GODOT_BIN="$(find_godot "${1:-}")"
if [ -z "$GODOT_BIN" ] || [ ! -x "$GODOT_BIN" ]; then
	echo "No encuentro Godot 4.3. Pásale la ruta:  tools/update.sh ~/Godot_v4.3-stable_linux.arm64"
	echo "(si el archivo existe pero no es ejecutable:  chmod +x RUTA_A_GODOT)"
	exit 1
fi
echo "Godot: $GODOT_BIN"

# 1) Cambios locales: los .import los regenera Godot; lo demás se aparta sin perderse.
git checkout -- $(git ls-files -m | grep '\.import$') 2>/dev/null
if [ -n "$(git status --porcelain --untracked-files=no)" ]; then
	echo "Hay cambios locales en el repo; los guardo aparte (git stash) para poder actualizar:"
	git status --short --untracked-files=no
	git stash push -m "update.sh $(date +%F_%T)" || { echo "No pude apartar los cambios."; exit 1; }
	echo "(se recuperan con:  git stash pop)"
fi

# 2) Bajar lo último
if ! git pull --ff-only; then
	echo
	echo "git pull falló. Si dice algo de red o de credenciales, revisa la conexión; si dice"
	echo "'divergent' o 'not possible to fast-forward', ejecuta:  git fetch && git reset --hard origin/main"
	echo "(eso descarta los commits locales de la Pi, que no deberían existir)"
	exit 1
fi

# 3) Reimportar (con límite de tiempo por si se cuelga)
echo "Importando el proyecto (puede tardar un par de minutos en la Pi)..."
timeout 600 "$GODOT_BIN" --headless --path . --import > /tmp/shot_at_dawn_import.log 2>&1
status=$?
# El renderizador falso de --headless se queja de ImmediateMesh; no es un error del juego.
errors="$(grep -iE 'SCRIPT ERROR|Parse Error|not declared' /tmp/shot_at_dawn_import.log | grep -v mesh_get_surface_count | head -20)"
if [ -n "$errors" ]; then
	echo "$errors"
	echo "Hubo errores al importar (registro completo: /tmp/shot_at_dawn_import.log)"
	exit 1
fi
if [ $status -eq 124 ]; then
	echo "La importación tardó más de 10 minutos y la corté. Registro: /tmp/shot_at_dawn_import.log"
	exit 1
fi
git checkout -- $(git ls-files -m | grep '\.import$') 2>/dev/null  # que la próxima vez no estorben
echo "Listo: juego actualizado ($(git log -1 --format='%h %s' | cut -c1-70))"
echo "Para jugar:  $GODOT_BIN --path $(pwd)"
