// Avance desigual: al caminar, cada soldado se queda atrás de su puesto según su propio paso y según
// lo que pisa (las cuestas y los cráteres frenan). La línea deja de ser una regla y se ondula con el
// terreno. Es solo visual; CrowdView.lag_offset hace la misma cuenta en CPU para dejar los cuerpos
// donde se ve caer a cada uno.
//   ragged:   0 en formación cerrada, 1 avanzando (la demo lo sube y baja poco a poco)
//   move_dir: hacia dónde avanza la formación (xz del mundo, normalizado)

uniform float ragged = 0.0;
uniform vec2 move_dir = vec2(1.0, 0.0);
uniform float lag_pace = 3.5;  // metros de atraso máximo por el paso de cada uno
uniform float lag_terrain = 7.0;  // metros de atraso máximo por el terreno

float crowd_hash(float id) {
	return fract(id * 0.7548777 + 0.31);
}

// Desplazamiento en el mundo (xz) del soldado `id` cuyo puesto está en `p`.
vec2 crowd_lag(vec2 p, float id, sampler2D htex, vec2 t_origin, vec2 t_size) {
	if (ragged <= 0.001) {
		return vec2(0.0);
	}
	vec2 e = vec2(6.0) / t_size;
	vec2 uv = (p - t_origin) / t_size;
	float hx = textureLod(htex, uv + vec2(e.x, 0.0), 0.0).r - textureLod(htex, uv - vec2(e.x, 0.0), 0.0).r;
	float hz = textureLod(htex, uv + vec2(0.0, e.y), 0.0).r - textureLod(htex, uv - vec2(0.0, e.y), 0.0).r;
	float slope = length(vec2(hx, hz)) / 12.0;  // metros de subida por metro
	float slow = clamp(slope * 5.0, 0.0, 1.0);
	float r = crowd_hash(id);
	float lag = ragged * (r * lag_pace + slow * lag_terrain);
	vec2 side = vec2(-move_dir.y, move_dir.x);
	float sway = ragged * (crowd_hash(id + 17.0) - 0.5) * 2.0;  // y se abren un poco a los lados
	return -move_dir * lag + side * sway;
}

// Aplica el desplazamiento a un vértice de la instancia: devuelve el nuevo origen en el mundo y mueve
// VERTEX (en espacio de la instancia, que solo gira sobre Y).
vec3 crowd_apply_lag(inout vec3 vertex, mat4 model, float id, sampler2D htex, vec2 t_origin, vec2 t_size) {
	vec3 origin = model[3].xyz;
	vec2 off = crowd_lag(origin.xz, id, htex, t_origin, t_size);
	if (off != vec2(0.0)) {
		vertex += transpose(mat3(model)) * vec3(off.x, 0.0, off.y);
	}
	return origin + vec3(off.x, 0.0, off.y);
}

// Lectura a distancia: lejos, un soldado de 1,8 m es un punto. Se agranda poco a poco con la distancia
// a la cámara (de tamaño real hasta `grow_from` metros, hasta `grow_max` veces), como en los RTS.
uniform float grow_from = 90.0;
uniform float grow_max = 2.4;

float crowd_grow(vec3 origin, vec3 cam) {
	return clamp(distance(origin, cam) / grow_from, 1.0, grow_max);
}

// Igual que en prop.gdshader: un poco más arriba cuanto más lejos, por la malla gruesa del terreno lejano.
float crowd_lift(vec3 origin, vec3 cam) {
	return min(distance(origin, cam) * 0.0016, 1.2);
}
