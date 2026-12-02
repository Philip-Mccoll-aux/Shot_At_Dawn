# Música

Pon aquí la música del juego. **Esta carpeta no se sube a GitHub** (solo este archivo): la música de
Pixabay se puede usar dentro del juego, pero no distribuir los archivos sueltos en un repositorio público.

## Nombres

El nombre del archivo dice cuándo suena. Formatos: **.mp3** u **.ogg**.

| Empieza por | Cuándo suena |
|---|---|
| `plan` | antes de la hora cero: orden de operaciones y plan |
| `batalla` | desde la hora cero hasta que termina el ataque |
| `final` | pantalla final y consejos de guerra |

Puede haber varias por momento: `batalla1.mp3`, `batalla2.mp3`... Se tocan una tras otra, en bucle.
Lo que va después del prefijo da igual (`batalla_tambores.mp3` también vale). Si falta algún momento,
en ese momento no suena música.

Ejemplo:

```
music/
  plan.mp3
  batalla1.mp3
  batalla2.ogg
  final.mp3
```

La música se lee al arrancar el juego: si agregas archivos, ciérralo y ábrelo de nuevo.
Se apaga en Ajustes → Música. El archivo `.gdignore` evita que Godot intente importar la carpeta: no lo borres.
