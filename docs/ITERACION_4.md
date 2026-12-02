# Iteración 4 — Lo que pidió la primera partida en la Pi

Respuesta a la primera prueba jugada: «confuso y aburrido», «todo muy cuadrado», «muchos ratos muertos»,
«el mapa es penca», «faltan opciones», «faltan bajos», «nunca pude ver al escuadrón 2». Se hizo en cuatro
bloques, cada uno con sus pruebas (`tests/run_all.sh`).

## A. Claridad

- **Barra de batallones** arriba: un toque selecciona el batallón y lleva la cámara hasta él. El color y el
  texto dicen su estado (en posición, avanzando, clavados, huyendo...), con «?» si es lo último que se supo.
- **Estandarte** con nombre y estado sobre cada formación a la vista.
- **Segundo puesto de observación** en el sector 2: el 2nd Bn se puede ver (era el «escuadrón 2»).
- **Cuarto zoom, a ras de suelo** (45 m, 22°).

## B. Ritmo e intensidad

- **Mina** bajo la trinchera alemana del sector 1 (plan: 07:20 como en Hawthorn Ridge, 07:28 o no volarla).
  Mata al 12 % de la guarnición y la aturde, pero la pone en guardia (salen antes a los parapetos), sobre todo
  si estalla temprano. Se ve una columna de tiza de más de 200 m, una nube que tarda un minuto en irse, un
  cráter blanco, y la cámara tiembla.
- **«Saltar »»** (600x): corre hasta la próxima noticia y baja solo a 10x.
- **Estancamiento**: desde las 08:30, si el frente lleva 15 min sin nada (nadie avanza ni está clavado, sin
  contraataques, misiones, mensajes en camino ni órdenes recientes), el ataque termina.
- **Sonido con graves**: el golpe de cada impacto baja de 60 a 30 Hz con su armónico (los altavoces pequeños
  no dan 30 Hz; el armónico hace que se «oiga» igual) y saturación suave. Fusilería suelta mientras se combate.
- **Niebla** mucho más baja en los zooms de batalla: lavaba todo el campo y borraba el humo.
- **Humo**: las bocanadas nuevas ocupan ranuras libres (o la que antes iba a acabar), así el humo largo de la
  mina o de una cortina no lo pisan los fogonazos de la barrera. Más capacidad en cada nivel de calidad.

## C. Olas y vida en el mapa

- **Olas**: cada batallón forma en 4 olas de ~160 m (50 hombres dibujados por ola, 25 m entre olas).
- **Avance desigual** (`view/crowd_lag.gdshaderinc`): al avanzar, cada soldado se atrasa a su propio paso
  (hasta 3,5 m) y según lo que pisa: las cuestas y los cráteres lo frenan (hasta 7 m más). La línea se ondula
  con el terreno. Se calcula en el vertex shader (cero CPU) y la misma cuenta en CPU
  (`CrowdView.lag_offset`) deja cada cuerpo donde se vio caer al soldado. En la trinchera la ola se recompone;
  clavados, se quedan donde estaban.
- **Soldados legibles de lejos**: se agrandan con la distancia a la cámara (tamaño real hasta 90 m, hasta 2,4×).
- **Paisaje** (`sim/map_layout.gd`): 14 bosquecillos (vivos en la retaguardia británica; tocones y troncos
  pelados cerca del frente y detrás de las líneas alemanas), setos a lo largo de los caminos y en las lindes,
  tres pueblos en ruinas, caminos blancos que siguen el relieve (`view/ground_drape.gdshader`: cada vértice lee
  la altura) y lomos de tiza a ambos lados de cada trinchera. Detrás de las líneas británicas, parcelas de
  trigo, pasto y barbecho; el frente queda marrón y removido: se distingue a simple vista dónde se combate.
- Coste medido (zoom de batalla, Linux x86 con Mesa): de 141 a 163 llamadas de dibujo y de 28 k a 39 k
  triángulos. El paisaje usa celdas de 560 m. **Sin medir en la Pi.**

## D. Más opciones

### En el plan (antes de la hora cero; el plan ahora se desplaza con el dedo)

| Opción | Efecto | Precio |
|---|---|---|
| **Humo** (por sector) | De 07:27 a 07:45 el fuego alemán a más de 150 m baja al 45 % y el de flanco al 30 % | Anuncia el ataque: los alemanes salen de los refugios un 25 % antes |
| **Más fuego a la alambrada** (por sector) | La alambrada pierde 30 puntos (el plan muestra «80 % → ~50 %») | Gasta una de las misiones de fuego del sector |
| **A saltos** (por batallón) | Exposición 0,6 en campo abierto | Velocidad 0,7: más tiempo en tierra de nadie |

### En el menú radial (durante la batalla)

- **Infantería → A saltos / al paso**: cambia el modo (es una orden: viaja por línea o corredor).
- **Infantería → Consolidar**: paran y fortifican. Tras 15 min, en una trinchera tomada la exposición baja
  a la mitad y basta con el 60 % de la guarnición para rechazar el contraataque (180 hombres en vez de 300).
- **Infantería → Bombarderos**: a menos de 170 m de la trinchera alemana, 30 hombres con granadas atacan por
  los ramales (la defensa cuenta un 45 % menos). Desde más lejos, el batallón contesta que no puede.
- **Logística → Refuerzos**: una de las dos compañías de la reserva de brigada (150 hombres) sale del puesto
  de mando y camina hasta donde está el batallón (a 0,9 m/s: unos 15 min hasta el frente). Se la ve en el campo.
- **Comunicación → Soltar paloma**: cada batallón lleva 2. El informe completo llega en 8 min aunque la línea
  esté cortada (1 de cada 10 se pierde).
- **Comunicación → Bengala**: cada batallón lleva 3. Si un observador está a menos de 1,5 km, se sabe al
  momento dónde está y qué hace, pero no cuántos quedan.

Todo pasa por la simulación determinista y entra en el replay. Las pruebas comprueban el efecto de cada
opción (por ejemplo: con humo el 1st Bn pierde un 30 % menos de hombres cruzando, en 3 partidas).

## Pendiente

- Medir en la Pi el coste del paisaje y del shader de avance desigual (4 lecturas de textura más por vértice
  de soldado, solo mientras avanzan).
- Oír el sonido nuevo en altavoces reales (aquí no se puede escuchar).
