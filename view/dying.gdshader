shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled;

// Soldados que acaban de caer. El modelo es el del caído (tumbado de espaldas, cabeza hacia -Z); aquí se
// anima en la GPU: primero se desploma (gira alrededor de los pies), luego se retuerce o se arrastra hacia
// donde mira, y poco a poco se queda quieto. INSTANCE_CUSTOM = (nacimiento, duración, tipo 0..1, semilla).
//   tipo < 0,2: cae y no se mueve · < 0,65: se retuerce · el resto: se arrastra.
// `now` es el reloj (s) que lleva la vista; al acabar la duración la instancia desaparece y la vista
// deja en su lugar un cuerpo fijo.

uniform float now = 0.0;
uniform float gain = 1.7;
uniform float crawl_speed = 0.25; // m/s (la vista usa el mismo valor para dejar el cuerpo)

varying vec3 v_color;

void vertex() {
	vec4 cd = INSTANCE_CUSTOM;
	float age = now - cd.x;
	if (age < 0.0 || age > cd.y) {
		VERTEX = vec3(0.0);
	} else {
		vec3 v = VERTEX;
		float calm = 1.0 - smoothstep(cd.y * 0.55, cd.y, age); // 1 al principio, 0 al final
		float fall = clamp(age / 0.75, 0.0, 1.0);
		float e = fall * fall * (3.0 - 2.0 * fall);
		float th = (1.0 - e) * 1.5708;
		vec3 pivot = vec3(0.0, 0.0, 0.9);
		vec3 r = v - pivot;
		float c = cos(th);
		float s = sin(th);
		v = pivot + vec3(r.x, r.y * c - r.z * s, r.y * s + r.z * c);
		// un golpe hacia atrás al caer
		v.z += (1.0 - e) * 0.5;
		float t = max(age - 0.75, 0.0);
		float seed = cd.w * 6.2832;
		if (cd.z >= 0.2 && cd.z < 0.65) {
			// retorcerse: se mece sobre el eje largo, levanta el pecho y la cabeza
			float roll = sin(t * 2.3 + seed) * 0.45 * calm;
			float lift = max(-v.z - 0.1, 0.0) * (0.18 + 0.22 * sin(t * 3.1 + seed * 2.0)) * calm;
			float cr = cos(roll);
			float sr = sin(roll);
			v = vec3(v.x * cr - v.y * sr, v.x * sr + v.y * cr, v.z);
			v.y += lift;
			v.x += sin(t * 2.0 + seed) * 0.05 * calm * max(-v.z, 0.0);
		} else if (cd.z >= 0.65) {
			// arrastrarse: avanza con la cabeza (la vista deja el cuerpo `crawl_distance` más allá),
			// balanceando el cuerpo y levantando el pecho a cada tirón
			float dist = min(t, cd.y * 0.7) * crawl_speed;
			float jerk = 0.5 + 0.5 * sin(t * 4.8 + seed);
			v.z -= dist;
			v.x += sin(t * 2.4 + seed) * 0.12 * calm * (0.5 + max(-r.z, 0.0) * 0.4);
			v.y += max(-r.z - 0.2, 0.0) * 0.12 * jerk * calm;
		}
		VERTEX = v;
	}
	// Como en los objetos del campo: un poco más arriba con la distancia (la malla lejana del terreno es gruesa)
	vec3 origin = MODEL_MATRIX[3].xyz;
	float lift2 = min(distance(origin, CAMERA_POSITION_WORLD) * 0.0016, 1.2);
	VERTEX.y += lift2;
	v_color = COLOR.rgb * (0.88 + 0.24 * fract(cd.w * 7.31));
}

void fragment() {
	ALBEDO = v_color * gain;
	ROUGHNESS = 1.0;
}
