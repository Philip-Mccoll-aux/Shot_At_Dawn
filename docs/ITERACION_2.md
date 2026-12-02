# Iteración 2 — Interfaz táctil base

## Qué hay

- **Zoom continuo del frente completo a un batallón** con la misma cámara 3D (sin pantallas aparte).
  - Pellizcar = zoom, dos dedos girar/inclinar, un dedo arrastra, rueda del ratón en escritorio.
  - Botones **+ / −** para hacer zoom sin gestos.
  - Inclinación limitada a 25°–75° (nunca se ve el horizonte) y horizonte que crece con la altura.
  - Por encima de 1400 m aparece la **capa estratégica**: una etiqueta por frente con el último contacto de
    sus unidades. La niebla se reduce con el zoom para no tapar el mapa.
- **Selector de frentes** (arriba): «Vista general» y un botón por frente. La cámara vuela con una
  interpolación suave (el zoom en escala logarítmica). Tocar un frente en la vista general también vuela a él.
- **Joystick virtual** (abajo a la izquierda) además del arrastre con el dedo; con zona muerta y un solo
  dedo activo.
- **Menú expandible por categorías** (izquierda): Comunicación, Artillería, Infantería, Logística, Disciplina.
  Datos en `data/menu.json`; lo que aún no existe aparece en gris con «próximamente · Iteración N».
- **Selección tocando el mapa**: un toque corto sobre una unidad la selecciona (anillo dorado que escala con
  el zoom). También hay botones de unidad en la barra inferior.
- **Bandeja de reportes** plegable: los informes rutinarios se agrupan por unidad («8 informes rutinarios»),
  los importantes salen uno a uno, hay contador de nuevos y tocar una fila vuela a su zona.
- **Canal** (Línea / Corredor) siempre a mano en la barra inferior.
- Panel **Debug** (botón en la barra): rendimiento, niveles de calidad y «cortar línea 2».
- Español e inglés; todos los botones ≥ 56 px.

## Pruebas

```bash
tests/run_all.sh ~/Godot_v4.3-stable_linux.arm64
```

Ejecuta las pruebas del núcleo y la interfaz (sin pantalla) y una **prueba de humo** que arma la demo completa y
la maneja como lo haría un dedo: menú, órdenes, selección por toque (proyectando la unidad a pantalla y tocando
ahí), vuelo entre frentes, vista general, idioma, paso del tiempo y agrupación de la bandeja.

El runner exige que cada suite termine: un error de script a mitad de una prueba cuenta como fallo (antes pasaba
desapercibido). En modo sin pantalla, `ImmediateMesh` provoca un error ruidoso del renderizador falso
(`mesh_get_surface_count`); el script filtra esa línea exacta y nada más.

## Límites conocidos

- **No probado con una pantalla táctil real.** Los gestos se prueban con eventos sintéticos y la emulación del
  ratón. Joystick, pellizco y toque corto necesitan una prueba en la Pi.
- Los frentes son sectores genéricos dentro del terreno de la demo (2,75 × 2 km). Los nombres y la geografía
  reales del Somme llegan con el mapa de la campaña (Iteración 7).
- Los tamaños de fuente y botones se eligieron para 1280×720; en pantallas mayores escalan con el modo de
  estiramiento, pero no se han revisado en la Pi.
- Artillería, Logística y Disciplina son marcadores: el menú los muestra pero no hacen nada todavía.
