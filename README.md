# Shot at Dawn

RTS de la Primera Guerra Mundial para Linux, solo táctil. Simulador de la niebla de mando:
no ves el campo de batalla, ves reportes con retraso; no controlas unidades, emites órdenes que viajan.

- Diseño: [docs/GDD.md](docs/GDD.md)
- Escenario inicial (Somme, 1-jul-1916): [docs/SOMME_1916.md](docs/SOMME_1916.md)

## Requisitos

Godot 4.3+ (estándar, no .NET).

## Ejecutar

```bash
godot --path .
```

## Pruebas del núcleo (sin interfaz)

```bash
godot --headless --path . --script res://tests/run_tests.gd
```

## Estructura

`sim/` núcleo determinista · `ui/` vistas y entrada táctil · `scenes/` · `data/` escenarios · `tests/`
