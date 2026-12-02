# Assets y modelos

## Convención de modelos

1 unidad = 1 m · +Y arriba · el modelo mira hacia **-Z** · pies en y = 0 · color por vértice (una sola
malla y un solo material por modelo) · sombreado plano (low-poly limpio).

## Registro (`data/assets.json`)

Cada entrada lista un origen por nivel de detalle:

- `procedural:british` → se construye por código (`view/soldier_models.gd`).
- `res://assets/models/archivo.glb` → se usa el primer `MeshInstance3D` del archivo.

Si un GLB falta o no tiene malla, se usa el procedural de respaldo. **Cambiar un modelo es cambiar una
línea del JSON.** Los modelos reales (por ejemplo desde STL convertidos a glTF) deben seguir la
convención de arriba; el color de facción se aplica con `tint` en el shader.

## Infantería británica (procedural)

| LOD | Uso | Triángulos | Contenido |
|---|---|---|---|
| 0 | a menos de 160 m | 154 (presupuesto 160) | botas, polainas, muslos, tronco, mochila, brazos, cabeza, casco Brodie, fusil |
| 1 | más lejos | 38 (presupuesto 48) | piernas, tronco con mochila, cabeza con casco |

Pendiente: manos, culata del fusil más larga, variantes (oficial, ametrallador, camillero).

## Herramientas

```bash
godot --path . res://scenes/model_viewer.tscn                       # visor con recuento de triángulos
godot --headless --path . --script res://tools/export_models.gd     # exporta a assets/models/*.glb
```

Las pruebas (`tests/model_tests.gd`) vigilan el presupuesto de triángulos, la altura real (1,74 m),
los pies en el suelo y la orientación coherente de las caras.

## Rendimiento

Comparado con el cilindro provisional (60 triángulos), la escena de calidad Baja bajó de ~40 mil a
~30 mil triángulos, porque a distancia el modelo simple (38) cuesta menos. Falta medirlo en la Pi.

## Notas visuales

- El shader de la multitud aplica una ganancia (`gain`) porque la escena tiene poca luz; sin ella el
  caqui se veía casi negro.
- El terreno aún usa colores de vértice sin convertir de sRGB a lineal y es muy uniforme: a 120 m el
  caqui tiene poco contraste con él. Se corrige con el arte del terreno.
