shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;

// Bocanadas de humo, polvo y fogonazos. Todas son instancias de UN MultiMesh de cuadrados que miran
// a la cámara (una sola llamada de dibujo); la animación la calcula la GPU a partir de lo que cada
// instancia lleva dentro, sin tocar la CPU por bocanada:
//   INSTANCE_CUSTOM = (instante de nacimiento, duración, tamaño, tipo)  tipo: 0 fogonazo, 1 humo, 2 polvo, 3 tiza, 4 cortina
//   la base de la transformación guarda (ascenso total, deriva x, deriva z) en sus primeras filas.
// Las instancias fuera de su vida colapsan a un punto: no dibujan nada.

uniform float now = 0.0;

varying float v_age;
varying float v_kind;

void vertex() {
	float spawn = INSTANCE_CUSTOM.x;
	float life = max(INSTANCE_CUSTOM.y, 0.001);
	float size = INSTANCE_CUSTOM.z;
	float kind = INSTANCE_CUSTOM.w;
	float age = (now - spawn) / life;
	v_age = age;
	v_kind = kind;
	if (age < 0.0 || age > 1.0) {
		VERTEX = vec3(0.0);
	} else {
		float rise = MODEL_MATRIX[0][0];
		vec2 drift = vec2(MODEL_MATRIX[1][0], MODEL_MATRIX[2][0]);
		float ease = 1.0 - (1.0 - age) * (1.0 - age);  // sube rápido y se frena
		vec3 origin = MODEL_MATRIX[3].xyz + vec3(drift.x, rise, drift.y) * ease;
		float grow = kind < 0.5 ? (1.0 + age * 0.6) : (0.35 + 0.65 * sqrt(age));
		if (kind > 3.5) {
			// Cortina: nube ancha y baja, con la base por encima del suelo (sin el corte recto del terreno)
			VERTEX.y *= 0.5;
			origin.y += size * grow * 0.28;
		}
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], vec4(origin, 1.0));
		VERTEX *= size * grow;
	}
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r2 = dot(p, p);
	if (r2 > 1.0 || v_age < 0.0 || v_age > 1.0) {
		discard;
	}
	float soft = pow(1.0 - r2, 0.9);  // borde suave pero núcleo denso
	vec3 col;
	float a;
	if (v_kind < 0.5) {  // fogonazo
		col = mix(vec3(1.0, 0.92, 0.65), vec3(1.0, 0.5, 0.15), v_age);
		a = soft * pow(1.0 - v_age, 2.0);
	} else if (v_kind < 1.5) {  // humo
		col = mix(vec3(0.09, 0.085, 0.08), vec3(0.40, 0.39, 0.37), v_age);
		a = soft * 0.95 * smoothstep(0.0, 0.08, v_age) * (1.0 - v_age);
	} else if (v_kind > 3.5) {  // cortina de humo: blanca y espesa, entra despacio y se deshace despacio
		col = mix(vec3(0.80, 0.79, 0.75), vec3(0.66, 0.65, 0.62), v_age);
		a = soft * 0.9 * smoothstep(0.0, 0.15, v_age) * (1.0 - v_age * v_age);
	} else if (v_kind > 2.5) {  // tiza: la columna blanca de una mina
		col = mix(vec3(0.86, 0.83, 0.76), vec3(0.62, 0.59, 0.53), v_age);
		a = soft * 0.97 * (1.0 - v_age * v_age);
	} else {  // polvo y tierra
		col = mix(vec3(0.27, 0.21, 0.15), vec3(0.44, 0.39, 0.32), v_age);
		a = soft * 0.95 * (1.0 - v_age * v_age);
	}
	ALBEDO = col;
	ALPHA = a;
}
