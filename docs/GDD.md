# Shot at Dawn — Documento de diseño (v0.2)

RTS 3D de la Primera Guerra Mundial para Linux, jugable solo con pantalla táctil.
El jugador es un general con las restricciones de mando de la época. Tono lúgubre.
El título alude a los fusilamientos por cobardía o deserción.

## 1. Idea central

Ves morir a tus hombres y, por las restricciones de las comunicaciones con el frente,
no puedes hacer nada. El jugador observa un campo de batalla 3D inmersivo, pero no controla
unidades: emite órdenes por canales físicos que tardan, se cortan o se pierden. Lo que queda
fuera de su vista (otros sectores, detrás de una loma, humo, lluvia, trincheras) lo conoce
solo por reportes, y puede cambiar la cámara al área de un reporte.

Entre batallas, el jugador juzga a los desertores. Fusilarlos al amanecer es un recurso
sensible: demasiado y hay motín; nada y la tropa deserta o se retira.

Referencia de experiencia: la cámara y la escala de *Napoleon: Total War*, con mecánicas
distintas y mucho menos control directo del jugador.

## 2. Pilares

1. **Las órdenes son objetos físicos.** Telégrafo, teléfono, corredor, paloma, bengala, silbato. Se ven viajar en el mundo.
2. **Ves, pero no puedes actuar.** Ver la matanza sin poder intervenir por falta de canal. Impotencia como mecánica.
3. **Niebla parcial.** Se ve lo que está en línea de visión. El resto llega por reportes.
4. **Las líneas de comunicación son el recurso vital.** Se tienden, se protegen, se reparan; si se cortan y no las reparaste, estás ciego y mudo (ver §7).
5. **Planificar antes, ejecutar después.** Fase previa con horarios, objetivos, artillería, logística.
6. **Sin canal no hay control.** Un batallón fuera de alcance o con la línea cortada actúa solo (IA del líder de pelotón).
7. **El costo humano es la mecánica central.** Moral, fatiga, bajas, reemplazos, disciplina y consejos de guerra tras cada batalla.
8. **Inmersión sensorial.** Humo, barro, lluvia, luz de bengalas, sonido y atmósfera por sector.

## 3. Decisiones tomadas

| Tema | Decisión |
|---|---|
| Tiempo | Tiempo real con pausa y planificación previa. Ataques enemigos intempestivos. |
| Unidad mínima | Compañía o batallón. Líderes de pelotón con IA. |
| Ambientación | Punto de partida histórico real; el desenlace depende del jugador. Otros generales son IA. |
| Narrativa | Peso medio: cartas, informes, dilemas morales sin frenar el juego. |
| Idiomas | Interfaz EN/ES. Cada facción habla su idioma original en reportes y diálogos. |
| Motor | Godot 4.3+ (GDScript), renderizador de compatibilidad (OpenGL ES) en todos los niveles. |
| Presentación | **3D** con **tres niveles de zoom** (mapa de frentes, batalla, escaramuza) para tener un presupuesto de dibujo predecible. |
| Visibilidad | Línea de visión; el resto por reportes. Se puede saltar la cámara al área de un reporte. |
| Hardware | Objetivo mínimo: **Raspberry Pi 4B 8 GB a 30 fps**; debe escalar a PC. |
| Assets | Diseño agnóstico de modelos: los reales entran después, con primitivas como sustituto. |
| Arquitectura | Simulación determinista separada del render, basada en cola de eventos con retardos. |

## 4. Escenario inicial: primer día del Somme (1 de julio de 1916)

Frente británico. Elegido por ser el caso de libro del mando con información retrasada:

- **Comunicaciones rotas**: cables cortados por la contrabatería alemana; el avance depende de corredores y palomas.
- **Barrera rodante adelantada a la infantería** y preparación de artillería de ~7 días que no destruyó toda la alambrada ni los refugios profundos.
- **Información retrasada**: los reportes llegan horas tarde y contradictorios.
- **Minas** (Hawthorn Ridge, Lochnagar) detonadas minutos antes de la hora cero.
- **Costo humano**: ~57 000 bajas británicas en un día.

> Cifras y horas de esta sección son de memoria y deben verificarse con fuentes antes de
> fijarlas en `data/`. Ver `docs/SOMME_1916.md`.

### Rol del jugador (decidido)

Comandante del **VIII Cuerpo** (Serre / Beaumont-Hamel). La unidad mínima es el batallón: el
jugador da órdenes a nivel brigada/batallón. Los demás cuerpos y el Estado Mayor del ejército
son IA. El mapa se divide en frentes por sector. La tragedia del 1 de julio en este sector es
el punto de partida; lo que viene después depende del jugador.

### Alcance: campaña completa (julio–noviembre 1916)

La ofensiva entera como campaña; una partida puede durar días de juego real.

1. **Guardado en cualquier momento** y autoguardado frecuente (semilla + escenario + comandos, con instantáneas).
2. **Escala de tiempo variable**: pausa, 1x y avance acelerado en periodos tranquilos. Las alertas interrumpen el avance acelerado.
3. **Ritmo de campaña**: ofensiva → reorganización/reemplazos → nueva ofensiva, con plantillas de planificación (riesgo de tedio).
4. **Persistencia del costo humano** entre operaciones.
5. **Continuidad histórica**: el calendario real marca objetivos y presión del alto mando; el resultado puede divergir.

## 5. Interfaz y cámara (táctil, Linux)

- **Cámara con tres niveles de zoom** (mapa de frentes, batalla, escaramuza). Pellizcar ajusta al nivel más cercano, arrastrar mueve, dos dedos giran e inclinan un poco.
- **Menú radial con pulsación larga** sobre el mapa: las categorías aparecen alrededor del dedo y se navega moviéndolo hacia ellas hasta la opción final.
- **Interfaz mínima**: HUD pequeño y cajones laterales que se abren solo cuando se necesitan.
- Joystick virtual opcional además del arrastre.
- **Bandeja de reportes**: lista de reportes con antigüedad; tocar uno lleva la cámara a su área.
- Menú táctil expandible: Comunicación, Artillería, Infantería, Logística, Disciplina.
- Línea de tiempo inferior estilo Gantt para programar ataques y cañoneos por hora.
- Botones ≥ 48 px. Gestos: tocar, mantener, arrastrar, pellizcar. Sin hover ni clic derecho.
- Desarrollo en escritorio: Godot emula toque desde el ratón.

## 6. Arquitectura

Objetivo: lógica testeable sin interfaz, partidas guardables y reproducibles. 2D/3D es solo la capa de vista.

```
sim/      núcleo determinista (sin Nodes, sin escenas, sin tiempo real)
view/     render 3D: terreno, multitudes, efectos, cámara; solo lee estado de sim/
ui/       interfaz táctil; emite comandos hacia sim/
scenes/   composición de Godot
data/     escenarios, órdenes de batalla, tablas, registro de assets (JSON)
assets/   modelos, texturas, audio (llegan después)
tests/    pruebas headless del núcleo
```

Reglas de la simulación:

1. **Tiempo de simulación entero** (segundos). El render nunca modifica estado; avanza la sim con `run_until(t)`.
2. **Cola de eventos** ordenada por `(tiempo, secuencia)` ⇒ determinismo.
3. **Todo efecto con retardo es un evento**: una orden despachada genera `order_arrived` o `order_lost`.
4. **Un único RNG con semilla** (`SimRng`). Prohibido `randf()` global dentro de `sim/`.
5. **Entrada = comandos** registrados con su tiempo ⇒ guardado y replay, con instantáneas del estado.
6. **Hash del registro de eventos** (`log_hash`) para detectar divergencias.
7. **Lo visual no afecta la simulación.** Soldados individuales, animaciones y partículas usan su propio RNG no determinista.

## 7. Comunicaciones e información

La sim guarda la **verdad**. El jugador percibe por dos vías:

- **Visión directa**: unidades y terreno dentro de línea de visión desde puestos de observación o la posición de cámara, atenuada por distancia, humo, lluvia, noche y relieve.
- **Reportes**: llegan por canales con propiedades distintas.

### Canales (la antigüedad depende del canal)

| Canal | Retardo | Fallos |
|---|---|---|
| Telégrafo / teléfono (línea intacta) | casi instantáneo | línea cortada por artillería, sabotaje o desgaste |
| Corredor | minutos a horas según distancia y terreno | muere, se pierde, llega tarde |
| Paloma | demorada (ej. tanques hacia el mando) | derribada, extraviada, clima |
| Bengala / silbato | inmediato pero muy corto alcance y código limitado | visibilidad, ruido, alcance |
| Aviación (más adelante) | por vuelo | derribo, clima |

Con la línea intacta el reporte llega sin retraso. El retraso aparece cuando se pierde el cable y hay que recurrir a corredores y palomas.

### Línea cortada vs. falta de noticias

**El juego no avisa que una línea está cortada.** Una línea cortada y un frente sin novedades
se ven igual: silencio. El jugador debe discernir, y cada unidad muestra "último contacto hace X"
en lugar de un estado inventado. Para salir de la duda hay costos reales:

- enviar un corredor o paloma a preguntar (lento, arriesgado)
- probar la línea con una señal (la falta de respuesta sigue siendo ambigua)
- mandar una patrulla de reparación a revisar el tendido

### Mantener las líneas

Mecánica central: tender, enterrar, duplicar rutas, proteger tramos y reparar bajo fuego.
Los equipos de telegrafistas y reparadores son un recurso limitado con bajas propias. La artillería
enemiga corta líneas, sobre todo en preparación y contrabatería, y un jugador descuidado queda
ciego y sin mando.

Lo no visible se dibuja como último estado conocido con su antigüedad.

## 7b. Disciplina y consejos de guerra

Después de cada batalla, el jugador juzga a los desertores y cobardes detenidos. Sus opciones:
absolver, castigar de otra forma o **fusilar al amanecer**.

- **Fusilar mucho** → motín, caída de moral en la unidad y en las vecinas, presión política.
- **No fusilar** → deserciones y retiradas sin orden en la siguiente batalla.
- Cada caso trae contexto (historia del soldado, shell shock, rango, compañeros) con consecuencias narrativas y sistémicas.
- El umbral exacto se equilibra en la Iteración 5.

## 8. Rendering y rendimiento (resumen; detalle en `docs/RENDERING.md`)

- **Multitudes**: la sim sigue batallones; los soldados visibles son instancias baratas (MultiMesh, impostores a distancia) cuyo número, formación y bajas dependen del estado del batallón.
- **Terreno por chunks con LOD**, heightmap modificable (cráteres, trincheras).
- **Tres niveles de calidad** (bajo/medio/alto) ajustan distancia de dibujado, densidad de soldados, sombras, partículas y escala de render.
- **Spike en la Iteración 1**: terreno + multitud instanciada en la Pi 4B; si no llega a 30 fps se ajusta el diseño antes de seguir.

## 9. Pipeline de assets

- Formato de entrega: **glTF/GLB**. Las mallas STL son útiles para objetos estáticos (cañones, tanques, edificios) tras convertirlas en Blender (reducir polígonos, UV, texturas); no sirven directas para soldados animados. Revisar licencias.
- **Registro por datos** (`data/assets.json`): tipo de unidad/objeto → modelo con 3 LOD; si falta, se dibuja una primitiva reconocible.
- Convención fija de escala (1 unidad = 1 m), orientación y origen.

## 10. Plan de iteraciones

| # | Iteración | Entregable |
|---|---|---|
| 0 | Diseño y base | GDD, repo, proyecto Godot, núcleo de simulación con tests ✅ |
| 1 | Mundo 3D mínimo y mensajes (construida; falta medir en la Pi, ver `docs/ITERACION_1.md`) | Terreno chunked, cámara táctil, multitud instanciada, spike de rendimiento en Pi 4B, puesto de mando, dos unidades, orden con retardo (corredor) y reporte con antigüedad |
| 2 | Interfaz táctil base (construida; falta probar con pantalla táctil real, ver `docs/ITERACION_2.md`) | Joystick, bandeja de reportes, menú expandible, selector de frentes |
| 3 | Comunicaciones | Telégrafo físico, cortes, ambigüedad línea-cortada vs. sin-noticias, equipos de reparación, palomas, silbato con alcance |
| 4 | Combate y artillería | Combate, horarios, barrera rodante, línea de tiempo, cráteres |
| 5 | Factor humano | Moral, fatiga, bajas, reemplazos, consejos de guerra tras la batalla, fusilamientos, motín y deserción |
| 6 | Logística y terreno | Munición, ferrocarril, clima, barro, alambradas |
| 7 | Campaña y narrativa | Varios frentes, objetivos, tono |
| 8 | Pulido y contenido | Gas, tanques, aviones, assets finales, audio, balance, empaquetado Linux |

**Riesgos principales**
1. Rendimiento en Pi 4B (validar en la Iteración 1).
2. Planificación tediosa (validar en las iteraciones 1 y 4).
3. Alcance: 3D inmersivo + campaña larga es mucho contenido; priorizar un sector bien hecho antes que varios flojos.
