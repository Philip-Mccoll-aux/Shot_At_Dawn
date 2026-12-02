# Rendering y rendimiento

Objetivo: **30 fps mínimos en Raspberry Pi 4B (8 GB)**, escalando a PC.

> Los presupuestos son hipótesis iniciales para validar con el spike de la Iteración 1.
> Se ajustan con mediciones reales en la Pi.

## Plataforma

- Pi 4B: GPU VideoCore VI, OpenGL ES 3.1. El cuello de botella suele ser GPU (relleno y ancho de banda) y llamadas de dibujo, no la RAM.
- Godot 4.3+, renderizador **Compatibility** en todos los niveles para un único camino de código.

## Mediciones en la Raspberry Pi 4B (8 GB, V3D 4.2, renderizador de compatibilidad)

Spike a calidad Baja (base: 49,9 fps, p95 25 ms), cambiando un factor cada vez:

| Factor | fps | Efecto |
|---|---|---|
| Sombras reales activadas | 22 | **−28** |
| Escala de render 0,5 / 1,0 (base 0,75) | 59,6 / 40,3 | +10 / −10 |
| Distancia de detalle del terreno 900 m (base 350 m) | 41,5 | −8 |
| 2000 soldados (base 800) | 45,9 | −4 |
| 0 soldados | 53,8 | +4 |
| Horizonte a 3500 m, sin niebla | 49,9 / 50 | 0 |

**Conclusión:** el coste es el relleno de píxeles y el terreno cercano. Los soldados son lo más barato
de gastar; las sombras reales no caben en la Pi.

## Niveles de calidad (actuales)

| | Low (Pi) | Medium | High (PC) |
|---|---|---|---|
| Escala de render | 0,75 | 0,9 | 1,0 |
| Soldados visibles (spike) | 2000 | 2000 | 2000 |
| Detalle de terreno hasta | 350 m | 500 m | 900 m |
| Horizonte | 2500 m | 3000 m | 3500 m |
| Sombras reales | no | no | sí |
| Sombras falsas (manchas) | sí | sí | sí |

La selección es automática según la GPU (`WorldView.tier_for_gpu`) y se puede forzar con `--tier=N`.

### Ajustes hechos tras la primera medición

- Low sube de 800 a 2000 soldados.
- Terreno cercano con 30 segmentos por chunk en vez de 40: el detalle de 900 m pasó de costar −8 a −2,6 fps.
- Sombras falsas por soldado en lugar de reales: coste ≈ 0 (39,3 fps sin ellas contra 39,9 con ellas).
- **Reserva:** hay que llegar a las iteraciones con humo, partículas e interfaz completa con al menos
  40 fps en Low; el humo y las partículas son relleno de píxeles, que es lo caro.

### Segunda medición (con el soldado detallado, 2000 soldados en Low)

| Variante | fps | Conclusión |
|---|---|---|
| base | 39,9 (p95 29,5 ms) | en el límite de la reserva |
| 0 / 1000 / 2000 / 3000 soldados | 54,4 / 46,7 / 39,9 / 33,0 | **el coste es el número de soldados** (~3,5–5 ms por millar) |
| cambio al modelo simple a 80 m / 30 m | 41 / 41 | el modelo cercano **no** es el problema |
| sin leer la textura de alturas | 39,7 | la lectura de altura **no** cuesta |
| sombras reales | 19,8 | −20, inviables en la Pi |
| escala 1,0 / 0,5 | 34,1 / 49,3 | la resolución sigue siendo la gran palanca |

Hipótesis para el coste por soldado: los modelos de caras planas no comparten vértices (el LOD1 tiene 114) y la
GPU de la Pi ejecuta el shader de vértices dos veces por vértice, con un `pow` y un `sin` en cada uno.

### Tercer nivel de detalle (impostor) — pendiente de medir en la Pi

A partir de `lod2_switch` metros cada soldado es un impostor de 8 triángulos y 12 vértices (9,5 veces menos
que el LOD1), con un shader que solo lee la altura. También se eliminó el `pow` del shader (los modelos guardan
el color ya en lineal, como exige glTF) y la animación solo se calcula si la formación camina. Desactivado por
defecto hasta que `tools/perf_matrix.sh` confirme la ganancia; se prueba con `--lod2=DISTANCIA`.

## Técnicas

- **Multitudes**: `MultiMeshInstance3D` por tipo. Cerca, malla simple con animación por shader (sin esqueletos). A distancia, impostores/billboards. Cada batallón controla cuántas instancias están vivas, su formación y su ritmo.
- **Terreno**: chunks de heightmap con LOD y culling. Modificable: cráteres y trincheras alteran el heightmap y regeneran solo el chunk afectado.
- **Materiales**: pocos, atlas de texturas, sin transparencias costosas.
- **Objetos estáticos** (alambradas, ruinas): instanciados y fusionados por chunk.
- **Cámara**: zoom continuo con LOD ligado a la altura.

## Spike de la Iteración 1 (criterio de aceptación)

Escena con terreno de ~2×2 km por chunks, 2000 soldados instanciados en movimiento, humo básico y cámara táctil. Medir en la Pi 4B con calidad Baja:

- ≥ 30 fps sostenidos
- tiempo de frame, llamadas de dibujo y uso de memoria registrados

Si no se cumple: bajar densidad, usar más impostores, reducir escala de render, o replantear el nivel de detalle antes de construir más encima.
