# Iteración 5 — El frente real, rutas a dedo y soldados con vida

Respuesta a la segunda prueba: «los soldados se hunden», «el frente es muy pequeño», «la disposición no tiene
sentido: apégate a lo real», «quiero trazar a dedo cómo avanza cada batallón», «agonizando», «el movimiento se ve charcha».

## Los soldados se hundían

Dos causas: los cráteres y caminos se levantaban según la distancia más de lo que se levantaban los soldados y les tapaban
las piernas, y la malla del terreno lejano es más gruesa que la textura de alturas. Ahora soldados, objetos, cráteres y
calcos suben lo mismo (`min(d·0,0016; 1,2)` m) y los cráteres siguen el relieve vértice a vértice.

## El frente real (`sim/somme_map.gd`)

VIII Cuerpo, 1 de julio de 1916, de Serre a Hawthorn Ridge: **3,3 km de frente** y un mapa de 3 × 4 km (antes 0,5 km).

| Sector | División | Batallón que ataca | Apoyo | Alemanes | Alambrada | Nota |
|---|---|---|---|---|---|---|
| 1 Serre | 31.ª | 11th E.Lancs | 12th York&Lanc | I.R. 169 | 80 % | tierra de nadie de 490 m |
| 2 Pendant Copse | 31.ª | 12th E.Yorks | 10th E.Yorks | R.I.R. 99 | 70 % | reserva: 1st R.Warwicks |
| 3 Redan Ridge | 4.ª | 1st Somerset | 1st Hampshire | R.I.R. 55 | 65 % | 5 ametralladoras |
| 4 Y Ravine | 29.ª | 1st KOSB | 1st Border | R.I.R. 121 | 60 % | reserva: 1st Newfoundland |
| 5 Hawthorn Ridge | 29.ª | 2nd R.Fusiliers | 16th Middlesex | R.I.R. 119 | 50 % | **la mina**, 170 m de tierra de nadie |

Doce batallones británicos y cinco regimientos alemanes. El frente baja escalonado hacia el suroeste, con segundas
líneas (apoyo británico, segunda línea alemana) y trincheras de comunicación; Auchonvillers, Colincamps y Mailly-Maillet
detrás de las líneas británicas; Beaumont-Hamel, Serre y Beaucourt, arrasados, detrás de las alemanas; caminos de tiza
que los unen. **Los nombres de los regimientos alemanes y qué batallón cae en qué sector están simplificados**; las
divisiones, el relieve general y la mina sí son reales.

El puesto de mando está en (640, −900): las órdenes a Serre tardan casi veinte minutos si van a pie.
El mapa pequeño de antes se conserva para las pruebas (`DemoScenario.build_battle`).

## Órdenes en el mapa

En el plan, **«Trazar rutas»** abre el mapa entero con las líneas de fuego (azul: británica; rojo: alemana) y los huecos
de la alambrada (marcas amarillas). Se elige un batallón y se **traza con el dedo** el camino: se simplifica a ≤ 8 puntos
y el último es dónde se posiciona. Un toque suelto = ir derecho a ese punto. «Mover mapa» devuelve el dedo a la cámara.
A la hora cero cada batallón sigue su ruta (`plan_route` entra en el replay). Sin ruta, va derecho al objetivo.

## IA de los hombres sobre el terreno

Cada sector tiene tres huecos abiertos en la alambrada (los dibuja el mapa y los encuentra la vista). Un batallón al
ataque que se acerca a la alambrada **se desvía solo hacia el hueco más cercano**, y por el hueco pasa mucho más deprisa
(la alambrada frena un 30 % de lo normal). Eso cuesta tiempo en tierra de nadie: el jugador decide con sus rutas si los
manda a un hueco concreto. Es el primer paso; la IA de sección (buscar cráteres, tirarse al suelo bajo el fuego por
iniciativa) queda pendiente.

## Furor y movimiento

- **Agonizantes** (`view/dying_view.gd`, `dying.gdshader`): el que cae a la vista se desploma, y según el caso se
  retuerce, se arrastra hacia su trinchera (hasta 4 m) o queda quieto; a los 4–40 s se convierte en cuerpo fijo.
  Todo en la GPU; hasta 90 a la vez por bando.
- **Marcha**: piernas que se levantan, brazos contrarios, torso inclinado (más al cargar) y balanceo; cada soldado a su
  ritmo y zancada. Parados, respiran y miran a los lados. Clavados, **se tiran cuerpo a tierra** (el 75 %; el resto,
  de rodillas) en lugar de encogerse.
- Se corrigió un `smoothstep` con los bordes al revés (indefinido en GLSL: en la Pi podía dar otra cosa).

## Después de la primera prueba

- **Fuera el polvo** (era barro). **Barro** de trinchera a trinchera, con charcos grisáceos en las hondonadas y en los cráteres.
- **Humo** de los pueblos arrasados, **trazadoras** de las ametralladoras hacia los que avanzan, **cuervos** sobre tierra
  de nadie cuando ya hay muertos, y **gritos** de los heridos (voz sintetizada; sin oír en los altavoces reales).
- **Camilleros** (Logística): sacan a los heridos del campo (55 % de las bajas), suben la moral hasta 25 puntos y tienen
  alguna baja; solo con el batallón quieto o clavado, y cada 15 min.
- Equilibrio del frente completo (3 partidas de prueba, semilla 1916): con el plan por defecto se rechaza el ataque en
  los cinco sectores (24 % de bajas); con humo, fuego a la alambrada, saltos y los apoyos también al ataque se toma un
  sector (41 % de bajas). Es duro, como fue.

## Rendimiento

El frente es mucho más grande. En el nivel «Batalla» (Linux x86, Mesa): 186 llamadas de dibujo y 95 k triángulos en
calidad Alta; **146 y 63 k en calidad Baja**, que ahora acorta el alcance de los objetos (55 % en Baja, 80 % en Media).
**Sin medir en la Pi.** Si va justo, el primer ajuste es `PROP_RANGE_SCALE` en `ui/demo.gd`.

## Pendiente

- Medir en la Pi (el coste de 12 batallones y el nuevo mapa).
- IA de sección: buscar cráteres, tirarse al suelo por iniciativa, relevos entre olas.
- (Hecho) Rutas durante la batalla: Unidad → «Trazar ruta (orden)»; viajan por línea o corredor y pueden perderse.

## Relevos y pulido de UI
- Al capturar una trinchera, los batallones de apoyo del mismo sector que sigan en posición avanzan hacia su objetivo (`support_up`).
- Los nombres de los cinco sectores están traducidos (Serre … Hawthorn Ridge) y las pestañas Unidad y Plan se desplazan con el dedo.
- Visual: las secciones al ataque que reciben bajas se tiran a tierra ~14 s y luego siguen (solo cosmético, no altera la sim).
- Los hombres aprovechan los cráteres al avanzar: exposición 0.8 dentro de uno (el demo pasa los cráteres del mapa a la sim).
- El relevo sale 15 min después de la captura (SUPPORT_DELAY). Balance (semilla 1916, sin cráteres): plan por defecto toma 2 sectores con 31 % de bajas; con todo el plan y apoyos, 1 sector con 41 %.
- Aclaración: el plan sin tocar nada (semillas 1916, 7 y 42) no toma ningún sector (24 % de bajas); la fila "defecto" de arriba ya levanta la barrera en 5550 s en todos los sectores, de ahí que tome 2.
- El avance del relevo llega al jugador como informe (`support_up`), con su retraso de comunicaciones.
- Modelos: Brodie con ala, cantimplora y pala (británicos); visera del Stahlhelm, bolsa de pan y estuche antigás (alemanes). Presupuesto LOD0 190 -> 230 triángulos (218 y 214 usados).
- Marcas de impacto: cada obús cerca de la cámara deja una mancha oscura persistente (ScorchView, 260 en anillo, un solo MultiMesh).

## Tablero de guerra e interfaz mínima
- La fase de plan es ahora un **tablero de guerra** a pantalla completa (`ui/war_board.gd`): mapa esquemático visto desde arriba, con la línea de frente en horizontal (norte a la izquierda, británicos abajo, alemanes arriba), trincheras, alambrada con sus huecos, pueblos y caminos.
- Cada batallón es una **pieza** (símbolo de infantería). La artillería de cada sector es otra pieza abajo (y la banda roja sobre la trinchera alemana es su zona de fuego), y la mina también. Se toca una pieza y aparece a su lado un panel pequeño: salir al ataque, a saltos, salir antes, **trazar ruta** (se dibuja con el dedo sobre el tablero), hora de levantar la barrera, **humo**, fuego sobre la alambrada y hora de la mina.
- Las órdenes son las mismas `plan_*` de siempre, así que la simulación no cambia.
- Todo lo global sale del **menú radial** (pulsación larga o botón ☰): empezar, tiempo, borrar rutas, ver en 3D, ajustes. En batalla el radial trae además Unidades y Ver (reportes, unidad, frentes, ajustes, canal, vista general, tablero). Ya no se muestran siempre la barra de batallones, los cajones, los botones de zoom ni el joystick (`--fullhud=1` los devuelve).
- Mientras el tablero está abierto se apaga el dibujado 3D (menos carga en la Pi). Se cierra solo con la mina (07:20/07:28) y con la hora cero.
- La ruta se dibuja con eventos de toque propios y la cámara 3D no recibe entrada mientras tanto (antes el dedo también movía la cámara y el trazo salía mal).
- Artillería en batalla: «Levantar barrera» y «Misión de fuego» actúan sobre el sector bajo el dedo (o el de la unidad elegida), el centro del radial lo dice y sale un aviso con el sector.
