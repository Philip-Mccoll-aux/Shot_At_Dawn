# Iteración 1 — Mundo 3D mínimo y mensajes

## Qué hay

- **Comunicaciones (`sim/comms.gd`)**: puesto de mando, dos batallones, órdenes y reportes como mensajes con canal y retardo.
  - Línea (telégrafo/teléfono): 4 s. Si está cortada, el mensaje se pierde **en silencio**.
  - Corredor: distancia / 1,5 m/s (mínimo 60 s), con probabilidad de perderse que crece con la distancia.
  - Informes rutinarios cada 5 min **solo por línea**. Con la línea cortada no se envían; lo importante (acuses, bajas, llegada) sale por corredor.
  - Patrulla de línea: camina hasta la rotura, repara en 10 min y avisa por la línea reparada. Puede perderse.
  - El jugador solo conoce `belief` (último reporte) y lo que él mismo envió (`sent_orders`).
- **Replay**: las órdenes del jugador se registran (`commands`) y reproducirlas en una sim nueva da el mismo hash de eventos y el mismo estado.
- **Mundo 3D (`view/`)**: terreno por chunks con dos LOD y faldas, multitud instanciada con los pies posados en la GPU, cámara táctil, tres niveles de calidad.
- **Demo (`scenes/main.tscn`)**: bn1 a la vista del puesto de observación (anillo de 1000 m), bn2 fuera de vista y conocido solo por reportes; bandeja de reportes; ficha de unidad con "último contacto" y "orden sin acuse"; ES/EN.
- **Spike de rendimiento (`scenes/perf_spike.tscn`)**: terreno de 2750×2000 m, hasta 2000 soldados, recorrido de cámara automático.

## Cómo probar

```bash
godot --path .                                   # demo jugable
godot --headless --path . --script res://tests/run_tests.gd   # pruebas del núcleo
godot --path . res://scenes/perf_spike.tscn      # spike interactivo (botones Low/Medium/High)
```

### Medir en la Raspberry Pi 4B

```bash
godot --path . res://scenes/perf_spike.tscn -- --perf-run=30 --tier=0
```

Escribe `user://perf_report.json` e imprime una línea `PERF {...}` con fps medios, p95 y peor
frame, llamadas de dibujo, primitivas y memoria. Criterio de aceptación: **≥ 30 fps en calidad Baja**.
Repetir con `--tier=1` para ver el margen.

Opciones de la demo para pruebas automáticas: `--script="1000,order,bn2,advance,wire"`,
`--simto=3000`, `--select=bn2`, `--lang=en`, `--shot=ruta.png`.

## Resultados

- Pruebas del núcleo: 27 verificaciones pasan, **tanto en x86 (contenedor) como en la Raspberry Pi 4B (ARM)** con resultados idénticos: la simulación es determinista entre arquitecturas.
- **Rendimiento medido en la Pi 4B 8 GB** (GPU V3D 4.2, renderizador de compatibilidad, 30 s de recorrido de cámara):

| Nivel | Soldados | fps medios | p95 frame | Peor frame |
|---|---|---|---|---|
| Low | 800 | 49,3 | 26 ms | 35 ms |
| Medium | 1400 | 35,7 | 33 ms | 50 ms |
| High | 2000 | 15,0 | 87 ms | 100 ms |

  **Low cumple los 30 fps** y es el nivel base de la Pi. Medium queda en el límite. High es solo para PC.
  El spike es la versión más barata del juego (sin humo, efectos ni interfaz completa); la holgura de Low se irá gastando.
- El cuello de botella es la GPU (relleno y soldados), no el lenguaje: ~40 mil triángulos y 35 llamadas de dibujo en Low.
- `scaling_3d_scale` sí funciona con el renderizador de compatibilidad en Godot 4.3 (comprobado con llvmpipe: escala 0,4 sube los fps de 38 a 51).
- Se elige el nivel automáticamente según la GPU (`WorldView.auto_tier()`); `--tier=N` lo fuerza.

### Aislar qué pesa más

```bash
tools/perf_matrix.sh ~/Godot_v4.3-stable_linux.arm64 20
```

Mide Low con una sola variante a la vez (sombras, escala 1,0 y 0,5, 2000 y 0 soldados, distancia
de detalle, horizonte, niebla). Tarda unos 4 minutos. Hay que ejecutarlo en el escritorio de la Pi.

## Cosas a vigilar

- **Dibujo del terreno**: 88 chunks × 2 LOD son muchas llamadas de dibujo cuando se ve todo el mapa desde lejos (~120 medidas con la demo). Si pesa en la Pi, fusionar chunks lejanos.
- **Soldados**: 60 triángulos cada uno es mucho para el presupuesto; se bajará con un modelo más simple o impostores.
- **Tedio de la bandeja**: los informes rutinarios cada 5 min llenan la bandeja. Hay que agrupar o filtrar los rutinarios (Iteración 2).
- El terreno es de relieve procedural y color plano; el arte llega en la Iteración 8.

## Para decidir tras jugarlo

1. ¿Genera tensión el silencio de bn2 o solo frustra? Es lo que esta iteración debía validar.
2. ¿Los tiempos de corredor (≈20 min para 1,8 km) se sienten bien con el avance 10x/60x?
3. ¿Hace falta algún aviso (sutil) cuando una orden lleva demasiado sin acuse?
