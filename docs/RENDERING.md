# Rendering y rendimiento

Objetivo: **30 fps mínimos en Raspberry Pi 4B (8 GB)**, escalando a PC.

> Los presupuestos son hipótesis iniciales para validar con el spike de la Iteración 1.
> Se ajustan con mediciones reales en la Pi.

## Plataforma

- Pi 4B: GPU VideoCore VI, OpenGL ES 3.1. El cuello de botella suele ser GPU (relleno y ancho de banda) y llamadas de dibujo, no la RAM.
- Godot 4.3+, renderizador **Compatibility** en todos los niveles para un único camino de código.

## Niveles de calidad (hipótesis)

| | Bajo (Pi) | Medio | Alto (PC) |
|---|---|---|---|
| Escala de render | 0.6–0.75 | 0.85–1.0 | 1.0 |
| Soldados visibles | ~800 | ~2000 | ~5000 |
| Distancia de dibujado | corta, niebla densa | media | larga |
| Sombras | desactivadas / blob | 1 cascada | 2–3 cascadas |
| Partículas (humo/polvo) | pocas, billboards | medias | muchas |
| Posproceso | ninguno | color grading | color grading + extras |

La niebla densa y el humo no son solo estética: reducen lo que hay que dibujar y refuerzan la visibilidad parcial.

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
