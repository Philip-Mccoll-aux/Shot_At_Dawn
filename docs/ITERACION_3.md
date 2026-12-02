# Iteración 3 — La batalla jugable (1 de julio de 1916, VIII Cuerpo)

La demo pasa de ser un escenario que se mira a ser una partida con principio, decisiones y final.

## El ciclo de una partida

1. **Orden de operaciones** (06:00, en pausa): qué va a pasar y qué decide el jugador.
2. **Plan** (pestaña «Plan», solo antes de la hora cero):
   - a qué hora se levanta la barrera en cada sector (07:25 a 07:37:30);
   - qué batallones salen con el silbato (la reserva, el 3rd Bn, se queda si no se marca);
   - misiones de fuego que quedan y estado estimado de la alambrada.
   Después de la hora cero el plan queda bloqueado. Se puede también mandar unidades a tierra de nadie antes
   de la hora cero con «Avanzar aquí» (pulsación larga en el mapa).
3. **Hora cero (07:30)**: aviso en pantalla y la velocidad baja a 1x para verla. Los batallones del plan salen
   sin mensajes (lo acordado de antemano no depende de las líneas).
4. **La batalla** (`sim/battle.gd`), toda determinista y reproducible desde las órdenes grabadas:
   - la barrera mantiene a los alemanes en los refugios; al levantarse tardan 60–200 s (azar) en montar las
     ametralladoras; si la infantería llega antes, toma la trinchera;
   - ametralladoras de flanco que la barrera no cubre; la alambrada frena y expone;
   - moral: bajo fuego se tiran al suelo (clavados), por debajo de 15 huyen y hay hombres **detenidos**;
     clavados 40 min, vuelven a rastras;
   - fuego propio si la barrera sigue cayendo con los hombres junto a la trinchera alemana;
   - contrabatería alemana fuerte los primeros 40 min, que además corta líneas;
   - una trinchera tomada recibe un contraataque a la hora: hacen falta ~300 hombres para sostenerla.
   - Órdenes durante la batalla (menú radial): Al objetivo, Avanzar aquí, Mantener, Retirar, Levantar barrera,
     Misión de fuego (10 min, munición limitada), Patrulla de línea.
5. **Fin del ataque** (11:30, o «Suspender el ataque»): resultado (victoria, pírrica, parcial, desastre,
   rechazados), bajas propias y alemanas, fuego propio y detenidos.
6. **Consejos de guerra** (`sim/discipline.gd`): uno por cada ~6 detenidos (1 a 4). Absolver, castigo de
   campaña o fusilar al amanecer. Cada veredicto mueve moral, presión del alto mando, riesgo de motín y de
   deserción; el contexto (neurosis de guerra, voluntario veterano…) cambia el peso. Al final, cómo queda el
   cuerpo de ejército, y «Empezar de nuevo».

## Lo que se ve

- El fuego sale del estado de la batalla (`view/battle_fire.gd`, sustituye al bombardeo cosmético): impactos de
  la barrera en la trinchera alemana mientras está activa, contrabatería en tierra de nadie, fogonazos de las
  ametralladoras cuando disparan. Al levantar la barrera, silencio.
- Los alemanes están agachados tras el parapeto; bajo la barrera no se ven (están en los refugios). Los
  británicos clavados están pegados al suelo.
- Del enemigo nunca se muestra la fuerza: solo «(estimado)». Solo se pueden seleccionar unidades propias.
- Niebla de guerra: un puesto de observación (OP1) domina el sector 1; el sector 2 solo existe en los reportes.
  Los cuerpos solo se dibujan si se ven.

## Refinamiento (segunda pasada)

- **Sonido sintetizado** al arrancar (`view/battle_audio.gd`, sin archivos; ~50 ms en PC): impactos y disparos
  en 3D (se apagan y pierden agudos con la distancia), ráfagas de ametralladora cuando disparan, silbatos a la
  hora cero, retumbar de fondo según el bombardeo y viento. Se apaga en Ajustes.
- **Los mensajes caminan** (`view/messengers_view.gd`): corredores con órdenes e informes y patrullas (dos
  hombres) que revisan la línea y se quedan reparando en la rotura. Solo se ven dentro de la vista de los
  observadores; un corredor que cae deja su cuerpo. La sim registra el trayecto (`Comms.transit`) sin gastar azar.
- **«Lo que de verdad pasó»** (`sim/after_action.gd`), tras el resultado: hora real de cada hecho y cuándo se
  enteró el mando, por qué medio y con cuánto retraso, o «nunca lo supiste»; y cuántos mensajes se perdieron.
- **Salir antes** en el plan: a las 07:15 los batallones marcados cruzan el 45 % de tierra de nadie y se tumban.
  Con barrera a las 07:35, salir antes con el 1st Bn y la reserva al silbato, el plan solo (sin más órdenes)
  sostiene el sector 1 en 4 de 4 semillas.
- **Noticias graves**: los informes importantes salen en pantalla; los graves (clavados, huida, trinchera
  tomada, fuego propio…) bajan de 60x a 10x para que haya tiempo de reaccionar (se desactiva en Ajustes).
- Un segundo corte en una línea ya cortada ya no mueve la rotura (la patrulla va adonde se cortó primero).

## Equilibrio (pruebas en `tests/battle_tests.gd`)

- El plan por defecto (barrera a las 07:30, salir al silbato) repite el desastre histórico: 0 trincheras y
  ~67 % de bajas de los batallones atacantes.
- Un plan inteligente (barrera a las 07:35, salir antes a tierra de nadie, mandar la reserva al sector 1)
  sostiene el sector 1 en 4 de 4 semillas, a alto coste.

## Datos históricos por verificar

La pantalla final dice que el VIII Cuerpo no conservó ninguno de sus objetivos el 1 de julio; la nota de los
fusilamientos cita la cifra de 306 soldados británicos y de la Commonwealth ejecutados en toda la guerra. Las
dos son cifras muy citadas, pero conviene contrastarlas con una fuente antes de una versión pública. Las
unidades alemanas (R.I.R. 119, I.R. 169) se usan como nombres plausibles del sector, sin ubicación exacta.

## Límites conocidos

- **No probado en la Pi ni con pantalla táctil** desde estos cambios. El fuego de ametralladora añade fogonazos
  diminutos; las capas de humo eran ya las mismas. Conviene repetir `tools/perf_levels.sh`.
- El día de batalla termina a las 11:30 (4 h de ataque) para que una partida a 60x dure unos minutos.
- La campaña (julio a noviembre) y el mapa real llegan en iteraciones posteriores; las consecuencias del consejo
  de guerra todavía no se arrastran a una batalla siguiente.
