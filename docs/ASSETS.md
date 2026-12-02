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

## Infantería (procedural)

| Modelo | LOD0 (< 160 m) | LOD1 (más lejos) | Rasgos |
|---|---|---|---|
| `british_infantry` | 154 tris | 38 tris | caqui, casco Brodie (plato bajo), polainas, mochila, Lee-Enfield |
| `german_infantry` | 164 tris | 38 tris | feldgrau, Stahlhelm con cubrenucas, botas altas negras, cartuchera y Tornister de cuero con capote enrollado, Gewehr 98 (más largo) |

Presupuestos: LOD0 ≤ 170, LOD1 ≤ 48. Las pruebas comprueban presupuesto, altura (~1,75 m), pies en el suelo,
orientación de caras, que los dos ejércitos se distingan por color a distancia (LOD1) y que el casco alemán
tenga más silueta hacia atrás que el británico.

Dentro del juego el feldgrau se ve más verde y oscuro que en el visor (la luz de la escena es tenue), y por
eso contrasta bien con el terreno.

Pendiente: manos, culata del Lee-Enfield más larga, variantes (oficial, ametrallador, camillero), banda de
facción o insignia visible a distancia.

## Herramientas

```bash
godot --path . res://scenes/model_viewer.tscn -- --assets=british_infantry,german_infantry   # visor con recuento de triángulos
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
