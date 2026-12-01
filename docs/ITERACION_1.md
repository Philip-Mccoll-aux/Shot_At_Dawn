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

- Pruebas del núcleo: 27 verificaciones pasan (cola, determinismo, canales, corte silencioso, patrulla, replay).
- Probado con renderizado por software (llvmpipe, Mesa) en el contenedor: carga sin errores y las capturas muestran terreno, soldados sobre el relieve, interfaz y niebla.
  **Eso no mide la Pi.** Los fps de llvmpipe no significan nada para tu hardware.
- Pendiente: la medición real en la Pi 4B con el comando de arriba.

## Cosas a vigilar

- **Pi**: no he podido comprobar que el escalado 3D (`scaling_3d_scale`) funcione con el renderizador de compatibilidad en la 4.3. Si no tiene efecto, la calidad Baja no baja la resolución y habrá que usar otra vía.
- **Dibujo del terreno**: 88 chunks × 2 LOD son muchas llamadas de dibujo cuando se ve todo el mapa desde lejos (~120 medidas con la demo). Si pesa en la Pi, fusionar chunks lejanos.
- **Soldados**: 60 triángulos cada uno es mucho para el presupuesto; se bajará con un modelo más simple o impostores.
- **Tedio de la bandeja**: los informes rutinarios cada 5 min llenan la bandeja. Hay que agrupar o filtrar los rutinarios (Iteración 2).
- El terreno es de relieve procedural y color plano; el arte llega en la Iteración 8.

## Para decidir tras jugarlo

1. ¿Genera tensión el silencio de bn2 o solo frustra? Es lo que esta iteración debía validar.
2. ¿Los tiempos de corredor (≈20 min para 1,8 km) se sienten bien con el avance 10x/60x?
3. ¿Hace falta algún aviso (sutil) cuando una orden lleva demasiado sin acuse?
