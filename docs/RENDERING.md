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

### Ajustes hechos tras la medición

- Low sube de 800 a 2000 soldados (cuesta ~4 fps).
- Terreno cercano con 30 segmentos por chunk en vez de 40 (44 % menos triángulos cerca).
- Sombras falsas por soldado (hexágono difuminado) en lugar de reales.
- **Reserva:** hay que llegar a las iteraciones con humo, partículas e interfaz completa con al menos
  40 fps en Low; el humo y las partículas son relleno de píxeles, que es lo caro.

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
