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
tools/update.sh                                     # git pull + importar (busca Godot solo)
```

(`tools/perf_matrix.sh` ya importa por su cuenta.)

## Medir rendimiento (en la Raspberry Pi, desde el escritorio)

```bash
tools/perf_levels.sh ~/Godot_v4.3-stable_linux.arm64     # la demo completa, por nivel de zoom
tools/perf_matrix.sh ~/Godot_v4.3-stable_linux.arm64     # el spike (soldados y terreno), variante a variante
```

## Ejecutar

```bash
godot --path .                  # la batalla del 1 de julio de 1916
```

La batalla jugable está en [docs/ITERACION_3.md](docs/ITERACION_3.md); lo último (olas, paisaje, mina, humo,
palomas, bengalas, refuerzos...) en [docs/ITERACION_4.md](docs/ITERACION_4.md); el frente real del VIII Cuerpo, las rutas trazadas a dedo y los
soldados que agonizan en [docs/ITERACION_5.md](docs/ITERACION_5.md).

Detalles de la interfaz en [docs/ITERACION_2.md](docs/ITERACION_2.md). Controles: un dedo (o ratón) arrastra, dos dedos pellizcan/giran, rueda del ratón = zoom,
WASD/QE como atajos de desarrollo. Detalles y medición de rendimiento en [docs/ITERACION_1.md](docs/ITERACION_1.md).

## Pruebas (núcleo, interfaz y prueba de humo de la demo, sin pantalla)

```bash
tests/run_all.sh ~/Godot_v4.3-stable_linux.arm64
```

## Solo las pruebas del núcleo

```bash
godot --headless --path . --script res://tests/run_tests.gd
```

## Estructura

`sim/` núcleo determinista · `view/` render 3D · `ui/` interfaz táctil · `scenes/` · `data/` escenarios · `tests/`
