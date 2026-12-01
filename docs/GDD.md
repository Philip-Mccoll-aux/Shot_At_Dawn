# Shot at Dawn — Documento de diseño (v0.1)

RTS de la Primera Guerra Mundial para Linux, jugable solo con pantalla táctil.
El jugador es un general con las restricciones de mando de la época. Tono lúgubre.
El título alude a los fusilamientos por cobardía o deserción.

## 1. Idea central

Un simulador de la **niebla de mando**. El jugador no ve el campo de batalla: ve los
reportes que le llegan con retraso. No controla unidades: emite órdenes que viajan
físicamente y pueden tardar, perderse o llegar obsoletas.

## 2. Pilares

1. **Las órdenes son objetos físicos.** Telégrafo, teléfono, corredor, paloma, bengala, silbato.
2. **Niebla de información.** El mapa muestra lo último reportado, con su antigüedad.
3. **Planificar antes, ejecutar después.** Fase previa con horarios, objetivos, artillería, logística.
4. **Sin canal no hay control.** Un batallón fuera de alcance o con la línea cortada actúa solo (IA del líder de pelotón).
5. **El costo humano es la mecánica central.** Moral, fatiga, bajas, reemplazos, disciplina, ejecuciones con costo político y moral.

## 3. Decisiones tomadas

| Tema | Decisión |
|---|---|
| Tiempo | Tiempo real con pausa y planificación previa. Ataques enemigos intempestivos. |
| Unidad mínima | Compañía o batallón. Líderes de pelotón con IA. |
| Ambientación | Punto de partida histórico real; el desenlace depende del jugador. Otros generales son IA. |
| Narrativa | Peso medio: cartas, informes, dilemas morales sin frenar el juego. |
| Idiomas | Interfaz EN/ES. Cada facción habla su idioma original en reportes y diálogos. |
| Motor | Godot 4 (GDScript). |
| Arquitectura | Simulación determinista separada del render, basada en cola de eventos con retardos. |

## 4. Escenario inicial: primer día del Somme (1 de julio de 1916)

Frente británico. Elegido por ser el caso de libro de la niebla de mando:

- **Comunicaciones rotas**: los cables enterrados y de superficie quedan cortados por la contrabatería alemana; el avance depende de corredores y palomas.
- **Barrera rodante adelantada a la infantería** y preparación de artillería de ~7 días que no destruyó toda la alambrada ni los refugios profundos.
- **Información retrasada**: los reportes del frente llegan horas tarde y contradictorios; los altos mandos deciden a ciegas.
- **Minas** (Hawthorn Ridge, Lochnagar) detonadas minutos antes de la hora cero.
- **Costo humano**: ~57 000 bajas británicas en un día.

> Cifras y horas de esta sección son de memoria y deben verificarse con fuentes antes de
> fijarlas en `data/`. Ver `docs/SOMME_1916.md`.

### Rol del jugador (decidido)

Comandante del **VIII Cuerpo** (Serre / Beaumont-Hamel). La unidad mínima es el batallón: el
jugador ve varias divisiones pero da órdenes a nivel brigada/batallón. Los demás cuerpos y el
Estado Mayor del ejército son IA. El mapa estratégico se divide en frentes por sector.
La tragedia del 1 de julio en este sector es el punto de partida; lo que viene después depende del jugador.

### Alcance: campaña completa (julio–noviembre 1916)

El juego cubre la ofensiva entera como campaña, no solo el primer día. Una partida puede
durar días de juego real. Consecuencias de diseño:

1. **Guardado en cualquier momento** y autoguardado frecuente. Guardar = semilla + escenario + comandos (ver §6), con instantáneas periódicas para cargar rápido.
2. **Escala de tiempo variable**: pausa, 1x, y avance acelerado en periodos tranquilos (retaguardia, lluvia, reorganización). Las alertas interrumpen el avance acelerado (ataque enemigo, línea cortada).
3. **Ritmo de campaña**: ciclos de ofensiva → reorganización/reemplazos → nueva ofensiva. Fase de planificación por cada operación, con plantillas para no repetir trabajo (riesgo de tedio).
4. **Persistencia de costo humano**: bajas, veteranos perdidos, moral y política acumulan entre operaciones.
5. **Continuidad histórica**: el calendario real (batallas de Albert, Bazentin, Pozières, Flers-Courcelette, Ancre) marca objetivos y presión del alto mando; el resultado puede divergir.

## 5. Interfaz táctil (Linux)

- Mapa estratégico por frentes; se selecciona uno para entrar a su batalla.
- Joystick virtual para navegar, más arrastre con el dedo.
- Menú táctil expandible: Comunicación, Artillería, Infantería, Logística, Disciplina.
- Línea de tiempo inferior estilo Gantt para programar ataques y cañoneos por hora.
- Botones ≥ 48 px. Gestos: tocar, mantener, arrastrar, pellizcar. Sin hover ni clic derecho.
- Para desarrollo en escritorio, Godot emula toque desde el ratón (`emulate_touch_from_mouse`).

## 6. Arquitectura de simulación

Objetivo: lógica testeable sin interfaz, partidas guardables y reproducibles.

```
sim/    núcleo determinista (sin Nodes, sin escenas, sin tiempo real)
ui/     vistas y entrada táctil; solo leen estado y emiten comandos
scenes/ composición de Godot
data/   escenarios, órdenes de batalla, tablas (JSON)
tests/  pruebas headless del núcleo
```

Reglas:

1. **Tiempo de simulación entero** (segundos). El render nunca modifica estado; la UI avanza la simulación con `run_until(t)`.
2. **Cola de eventos** ordenada por `(tiempo, secuencia)`. Mismo tiempo ⇒ orden de inserción ⇒ determinismo.
3. **Todo efecto con retardo es un evento**: una orden despachada genera `order_arrived` en `now + retardo(canal, distancia)`, o `order_lost`.
4. **Un único RNG con semilla** (`SimRng`) dentro de la simulación. Prohibido `randf()` global.
5. **Entrada = comandos** (`issue_order`, ...) registrados con su tiempo. Estado final = semilla + escenario + lista de comandos ⇒ guardado y replay. En campañas largas se añaden instantáneas del estado (`get_state`/`set_state`) para no reproducir toda la historia al cargar.
6. **Hash del registro de eventos** (`log_hash`) para detectar divergencias en tests.

## 7. Modelo de información (clave del juego)

Cada unidad tiene dos estados: **verdad** (la sim) y **creencia del jugador** (último reporte
con `reported_at`). La UI solo dibuja creencias, con su antigüedad. Los reportes son eventos
que viajan por canales igual que las órdenes.

## 8. Plan de iteraciones

| # | Iteración | Entregable |
|---|---|---|
| 0 | Diseño y base | Este documento, repo, proyecto Godot, núcleo de simulación con tests |
| 1 | Prototipo de mensajes | Mapa simple, puesto de mando, dos unidades; orden con retardo (corredor) y reporte con antigüedad |
| 2 | Interfaz táctil base | Joystick, selector de frentes, menú expandible |
| 3 | Telégrafo y comunicaciones | Líneas físicas, cortes, reparación, silbato con alcance |
| 4 | Combate y artillería | Combate básico, horarios, barrera rodante, línea de tiempo |
| 5 | Factor humano | Moral, fatiga, bajas, reemplazos, disciplina, fusilamientos |
| 6 | Logística y terreno | Munición, ferrocarril, clima, barro, alambradas |
| 7 | Campaña y narrativa | Varios frentes, objetivos, tono |
| 8 | Pulido y contenido | Gas, tanques, aviones, balance, sonido, empaquetado Linux |

**Riesgo principal**: que la planificación resulte tediosa. Validar en las iteraciones 1 y 4.

## 9. Criterios de hecho de la Iteración 0

- [x] GDD
- [x] Estructura del repo
- [x] Núcleo de simulación con cola de eventos, RNG y hash de registro
- [x] Tests headless de determinismo y de orden con retardo
- [x] Proyecto abre y corre en Godot 4.3 en Linux (headless)
- [x] Repo remoto: Philip-Mccoll-aux/Shot_At_Dawn
