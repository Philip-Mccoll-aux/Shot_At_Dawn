# Iteración 2 — Interfaz táctil base

## Qué hay (refinado tras probar en la Pi)

La interfaz ya no ocupa la pantalla: solo hay un reloj pequeño arriba, una fila compacta abajo y las pestañas
del borde derecho. Todo lo demás se despliega cuando se necesita.

- **Tres niveles de zoom** (mapa, batalla, escaramuza) en vez de zoom continuo. Pellizcar acerca o aleja y al
  soltar se ajusta al nivel más cercano; la rueda del ratón y los botones **+ / −** dan un paso. En el mapa solo hay
  símbolos y una etiqueta por frente; tocar un frente vuela a él. Ver `docs/RENDERING.md` para el presupuesto de cada nivel.
- **Menú radial con pulsación larga.** Mantener pulsado un punto del mapa hace aparecer las categorías alrededor
  del dedo (Comunicación, Artillería, Infantería, Logística, Disciplina). Mover el dedo hacia una y llegar al borde
  del anillo **entra en su submenú, que se recentra bajo el dedo**, y así hasta las opciones finales; soltar sobre
  una opción la ejecuta. Soltar sobre una categoría deja el menú abierto para tocar sus opciones (el centro vuelve
  atrás; tocar fuera cierra); soltar en el centro cancela. Si la pulsación cae sobre una unidad, la selecciona. El
  botón **Órdenes** abre el mismo menú en modo toque. Los datos siguen en `data/menu.json`.
- **Cajones laterales**: cuatro pestañas pequeñas en el borde derecho — Reportes (con contador de nuevos), Unidad,
  Frentes y Ajustes (idioma, joystick, calidad, depuración). Solo hay una abierta y tocar el mapa la cierra.
- **Fila inferior compacta**: botón de órdenes, canal (línea/corredor) y la unidad seleccionada con su último contacto
  (o «orden sin acuse» si lleva una pendiente).
- **Joystick** pequeño y translúcido, que se puede desactivar en Ajustes.
- **Selección tocando el mapa** (anillo dorado que escala con el zoom), bandeja de reportes con rutinarios agrupados,
  español e inglés, botones ≥ 56 px.

## Pruebas

```bash
tests/run_all.sh ~/Godot_v4.3-stable_linux.arm64
```

Ejecuta las pruebas del núcleo y la interfaz (sin pantalla) y una **prueba de humo** que arma la demo completa y
la maneja como lo haría un dedo: menú, órdenes, selección por toque (proyectando la unidad a pantalla y tocando
ahí), vuelo entre frentes, vista general, idioma, paso del tiempo y agrupación de la bandeja.

El runner exige que cada suite termine y que no aparezca ningún `SCRIPT ERROR`; la prueba de humo tiene un vigilante
que la hace fallar (en vez de colgarse) si un error de script la aborta a mitad. Se comprobó inyectando errores a propósito. En modo sin pantalla, `ImmediateMesh` provoca un error ruidoso del renderizador falso
(`mesh_get_surface_count`); el script filtra esa línea exacta y nada más.

## Límites conocidos

- **No probado con una pantalla táctil real.** Los gestos se prueban con eventos sintéticos y la emulación del
  ratón. Joystick, pellizco y toque corto necesitan una prueba en la Pi.
- Los frentes son sectores genéricos dentro del terreno de la demo (2,75 × 2 km). Los nombres y la geografía
  reales del Somme llegan con el mapa de la campaña (Iteración 7).
- Los tamaños de fuente y botones se eligieron para 1280×720; en pantallas mayores escalan con el modo de
  estiramiento, pero no se han revisado en la Pi.
- Artillería, Logística y Disciplina son marcadores: el menú los muestra pero no hacen nada todavía.
