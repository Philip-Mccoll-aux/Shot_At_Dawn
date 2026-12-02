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

Presupuestos: LOD0 ≤ 190 (con manos), LOD1 ≤ 48, impostor ≤ 12. Las pruebas comprueban presupuesto, altura (~1,75 m), pies en el suelo,
orientación de caras, que los dos ejércitos se distingan por color a distancia (LOD1) y que el casco alemán
tenga más silueta hacia atrás que el británico.

Dentro del juego el feldgrau se ve más verde y oscuro que en el visor (la luz de la escena es tenue), y por
eso contrasta bien con el terreno.

Pendiente: manos, culata del Lee-Enfield más larga, variantes (oficial, ametrallador, camillero), banda de
facción o insignia visible a distancia.

## Objetos del campo de batalla (procedurales)

| Modelo | LOD0 / LOD1 (presupuesto) | Rasgos |
|---|---|---|
| `field_gun` | 260 / 80 | cañón de campaña con escudo, ruedas de madera, tubo, freno de retroceso y cola |
| `howitzer` | 300 / 100 | obús pesado: ruedas más anchas, tubo corto y grueso elevado |
| `machine_gun` | 100 / 30 | ametralladora de agua sobre trípode, con camisa y caja de munición |
| `tank_mk1` | 160 / 70 | Mark I romboidal: orugas extruidas, casco, puesto de mando, sponsons con cañones, viga de desatasco |
| `lorry` | 240 / 90 | camión de carga con lona |
| `telegraph_pole` | 70 | poste de 6 m con travesaño y aisladores: **es la línea de comunicación** |
| `barbed_wire` | 140 / 60 | tramo de 6 m: postes, hilos y alambre en zigzag |
| `sandbags` | 150 | muro de sacos en tres hiladas desfasadas |
| `trench` | 130 / 30 | módulo de 6 m: pasillo entre dos taludes, pasarelas, parapeto de sacos y banqueta |
| `dead_tree` | 80 | tocón de árbol destrozado con ramas |
| `crates` | 50 | pila de cajas de munición |

Las trincheras no excavan el terreno: son un pasillo entre dos taludes sobre la malla, porque el terreno tiene
una rejilla de ~8 m y no resolvería una zanja. Los cráteres tampoco son geometría: son manchas sobre el suelo
(`ground_decal.gdshader`) con un disco de cinco anillos (centro de barro, pared húmeda, labio claro).

## Soldados caídos

`british_fallen` / `german_fallen`: tumbados boca arriba con los brazos abiertos, casco y fusil a su lado
(134 triángulos de cerca, 38 de lejos). Cuando una unidad pierde hombres, **los soldados dibujados caen de a
poco** (30 por segundo de tiempo real, no de golpe) y cada uno deja un cuerpo con su mancha oscura en el sitio
donde estaba (`BodiesView`). Los cuerpos persisten (hasta 1500; luego se olvidan los más antiguos) y se agrupan en
celdas de 250 m, igual que los objetos del campo.

**Niebla de guerra:** los cuerpos se calculan con la verdad de la simulación, pero solo se DIBUJAN los que están
dentro del alcance de la vista del jugador. Una unidad masacrada fuera de su vista no delata su suerte con un
campo de cadáveres; si el jugador llega a mirar ese lugar, los verá.

Límite conocido: los cuerpos son cosméticos (posiciones tomadas de los puestos de la formación en el momento de
caer); no se guardan con la partida. Cuando haya combate de verdad (Iteración 4) deberán salir de los eventos de
la simulación para poder guardarse y reproducirse.

## Humo, polvo y fogonazos

`FxView`: un único MultiMesh de cuadrados que miran a la cámara (**una sola llamada de dibujo**) usado como buffer
circular. La animación de cada bocanada (crecer, subir, derivar con el viento, desvanecerse) la calcula la GPU
(`fx_puff.gdshader`) a partir de lo que cada instancia lleva dentro; la CPU solo escribe una instancia al crearla.

| Efecto | Qué lleva |
|---|---|
| Disparo (`muzzle_blast`) | 1 fogonazo de ~0,15 s y 5 bocanadas de humo que suben y derivan; el obús lleva 1,6× |
| Impacto (`shell_burst`) | 1 fogonazo, 6 de tierra (1,8–3,2 s) y una columna de 8 bocanadas de humo (20–32 s) |

La calidad lo escala: Low cabe 90 bocanadas a la vez con densidad 0,6; Medium 140 con 0,85; High 200 con 1,0.

`BattleFire` dibuja lo que pasa en la simulación: impactos de la barrera (o de una misión de fuego) en la
trinchera alemana y disparos de las baterías mientras está activa, contrabatería alemana en tierra de nadie
(intensa la primera media hora) y fogonazos de ametralladora cuando las alemanas disparan. Las posiciones exactas
son cosméticas; qué ocurre y cuándo lo decide la sim. No genera nada en pausa, en el nivel de mapa ni a más de
1800 m de la cámara.

**Riesgo conocido:** son cuadrados transparentes grandes y eso es relleno de píxeles, lo más caro en la Pi.
`tools/perf_levels.sh` incluye filas «sin humo ni fogonazos» para medir cuánto pesa.

## Cielo y paisaje

- **Cielo** (`sky.gdshader`): degradado sucio del horizonte al cénit con nubes de ruido que se desplazan
  despacio. Godot solo ejecuta un shader de cielo en los píxeles sin geometría, y la cámara casi siempre mira
  hacia abajo, así que cuesta muy poco. Las nubes se pueden apagar (`clouds` en el nivel de calidad).
- **Paisaje** alrededor del mapa jugable, hasta 3 km, con una rejilla irregular cuyos bordes coinciden con los del
  mapa (~2 mil triángulos, una llamada de dibujo). Sin él el mapa flotaba en un vacío gris. El color usa solo
  variaciones de gran escala: con celdas de cientos de metros, el ruido fino se veía como vetas.
- **Límite de la zona de operaciones**: una línea fina que marca dónde acaba lo jugable.

## Trucos de arte (todos gratis o casi en ejecución)

- **Oclusión pintada en los vértices** (`LowPoly.ao_min/ao_height`): la base de cada modelo se oscurece y la parte
  alta se aclara, como una sombra de contacto. Las caras que miran al cielo reciben un 12 % más de luz (`top_boost`).
  Las pruebas lo vigilan en todos los modelos.
- **Sol bajo y cálido contra un ambiente frío**: el contraste de temperatura de color hace que el relieve y los
  volúmenes se lean mejor con modelos sencillos.
- **Terreno con color por vértice**: oclusión falsa por concavidad (hondonadas oscuras, crestas claras), creta en
  las pendientes, barro y algo de hierba en lo bajo, manchas de tierra quemada y paleta poco saturada.
- **Niebla cálida y sucia** que baja con la altura de la cámara.
- **Corrección de color y viñeta** (solo calidad Media/Alta: la corrección es una pasada de pantalla completa).
- **Variación por instancia**: cada soldado y cada objeto varía un poco de tono para que las repeticiones no se noten.
- **Manos, culatas y detalles** en los soldados de cerca.

## Distribución del campo (`sim/map_layout.gd`)

Dato del mundo, determinista (semilla): dos sectores con trinchera británica y alemana en zigzag, dos filas de
alambrada rota delante de la alemana, cráteres más densos hacia la alambrada, nidos de ametralladora con sacos,
batería de campaña y obuses detrás del puesto de mando, camión y cajas, árboles muertos y **un poste de telégrafo
cada ~70 m a lo largo de cada línea**. El poste de la rotura se ve caído (solo si el corte está a la vista).

## Rangos de visibilidad: cada tipo se parte en celdas

Godot mide el rango de visibilidad **por objeto entero**, no por instancia. Un único objeto con todas las
trincheras tiene su centro lejos de la cámara y el motor lo oculta todo. Por eso `PropsView` reparte cada tipo en
celdas de 250 m (como los trozos del terreno); la prueba «todo objeto tiene alcance» y «cada tipo se parte en
celdas» lo vigilan. Los soldados no lo sufren: cada formación ya es un objeto pequeño.

## Herramientas

```bash
godot --path . res://scenes/model_viewer.tscn -- --assets=british_infantry,german_infantry   # visor con recuento de triángulos
godot --headless --path . --script res://tools/export_models.gd     # exporta a assets/models/*.glb
godot --path . res://scenes/model_viewer.tscn -- --assets=field_gun,tank_mk1,trench   # cualquier modelo del registro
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
