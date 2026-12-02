# Shot at Dawn

RTS 3D de la Primera Guerra Mundial para Linux, solo táctil. Simulador de la niebla de mando:
no ves el campo de batalla, ves reportes con retraso; no controlas unidades, emites órdenes que viajan.

- Diseño: [docs/GDD.md](docs/GDD.md)
- Escenario inicial (Somme, 1-jul-1916): [docs/SOMME_1916.md](docs/SOMME_1916.md)

## Requisitos

Godot 4.3+ (estándar, no .NET).

## Actualizar tras un `git pull`

Godot solo registra las clases nuevas (`class_name`) al importar el proyecto. Si no se reimporta, el
juego falla con errores como `Identifier "X" not declared` y el mundo 3D no se construye. Usa:

```bash
tools/update.sh ~/Godot_v4.3-stable_linux.arm64     # git pull + importar
```

(`tools/perf_matrix.sh` ya importa por su cuenta.)

## Ejecutar

```bash
godot --path .                  # demo de la Iteración 1
```

Controles: un dedo (o ratón) arrastra, dos dedos pellizcan/giran, rueda del ratón = zoom,
WASD/QE como atajos de desarrollo. Detalles y medición de rendimiento en [docs/ITERACION_1.md](docs/ITERACION_1.md).

## Pruebas del núcleo (sin interfaz)

```bash
godot --headless --path . --script res://tests/run_tests.gd
```

## Estructura

`sim/` núcleo determinista · `view/` render 3D · `ui/` interfaz táctil · `scenes/` · `data/` escenarios · `tests/`
